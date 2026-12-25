///|
priv struct GifReader {
  data : Bytes
  mut pos : Int32
  mut failed : Bool
  issues : Array[Issue]
}

///|
fn gif_issue(message : String, location : String) -> Issue {
  { severity: Error, clause: "GIF89a", message, location, }
}

///|
fn GifReader::fail(self : GifReader, message : String) -> Unit {
  self.issues.push(gif_issue(message, "GIF byte " + self.pos.to_string()))
  self.failed = true
  self.pos = self.data.length()
}

///|
fn gif_has_prefix(data : Bytes, text : String) -> Bool {
  let expected = @utf8.encode(text)
  if data.length() < expected.length() {
    return false
  }
  for index in 0..<expected.length() {
    if data[index] != expected[index] {
      return false
    }
  }
  true
}

///|
fn gif_decode_xml(data : Bytes) -> Result[String, String] {
  try @utf8.decode(data) catch {
    _ => Err("GIF XMP packet is not valid UTF-8.")
  } noraise {
    text => Ok(text)
  }
}

///|
fn gif_occurrence(
  json : String,
  location : String,
  role : Role,
) -> LabelOccurrence {
  let parsed = parse_aigc_json(json)
  let issues = parsed.issues
  if parsed.label is Some(label) {
    for issue in validate_aigc_label(label, role) {
      issues.push(issue)
    }
  }
  {
    profile: GifXmp,
    location,
    encoding: parsed.encoding,
    label: parsed.label,
    issues,
    needs_decompression: false,
  }
}

///|
fn gif_skip_subblocks(reader : GifReader) -> Unit {
  while reader.pos < reader.data.length() {
    let size = reader.data[reader.pos].to_int()
    reader.pos += 1
    if size == 0 {
      return
    }
    if reader.pos + size > reader.data.length() {
      reader.fail("Truncated GIF data sub-block.")
      return
    }
    reader.pos += size
  }
  reader.fail("GIF ended before a zero sub-block terminator.")
}

///|
fn gif_is_xmp_identifier(data : Bytes, offset : Int32) -> Bool {
  let identifier = b"XMP DataXMP"
  if offset + identifier.length() > data.length() {
    return false
  }
  for index in 0..<identifier.length() {
    if data[offset + index] != identifier[index] {
      return false
    }
  }
  true
}

///|
fn gif_complete_magic_trailer(data : Bytes, offset : Int32) -> Bool {
  if offset + 258 > data.length() || data[offset] != b'\x01' {
    return false
  }
  for index in 0..<256 {
    if data[offset + 1 + index].to_int() != 255 - index {
      return false
    }
  }
  data[offset + 257] == b'\x00'
}

///|
fn gif_read_xmp_packet(reader : GifReader) -> Bytes? {
  let packet : Array[Byte] = []
  while reader.pos < reader.data.length() {
    if reader.data[reader.pos] == b'\x00' {
      reader.pos += 1
      return Some(Bytes::from_array(packet))
    }
    if gif_complete_magic_trailer(reader.data, reader.pos) {
      reader.pos += 258
      return Some(Bytes::from_array(packet))
    }
    if reader.data[reader.pos] == b'\x01' &&
      reader.pos + 1 < reader.data.length() &&
      reader.data[reader.pos + 1] == b'\xff' {
      reader.fail("Truncated or malformed GIF XMP magic trailer.")
      return None
    }
    let size = reader.data[reader.pos].to_int()
    reader.pos += 1
    if reader.pos + size > reader.data.length() {
      reader.fail("Truncated GIF XMP data sub-block.")
      return None
    }
    for index in 0..<size {
      packet.push(reader.data[reader.pos + index])
    }
    reader.pos += size
  }
  reader.fail("GIF ended before the XMP application extension terminator.")
  None
}

///|
fn gif_read_extension(
  reader : GifReader,
  extension_offset : Int32,
  role : Role,
  occurrences : Array[LabelOccurrence],
) -> Unit {
  if reader.pos >= reader.data.length() {
    reader.fail("Truncated GIF extension label.")
    return
  }
  let label = reader.data[reader.pos]
  reader.pos += 1
  if label != b'\xff' && label != b'\x01' && label != b'\xf9' {
    gif_skip_subblocks(reader)
    return
  }
  if reader.pos >= reader.data.length() {
    reader.fail("Truncated GIF extension header.")
    return
  }
  let header_size = reader.data[reader.pos].to_int()
  reader.pos += 1
  if reader.pos + header_size > reader.data.length() {
    reader.fail("Truncated GIF extension fixed header.")
    return
  }
  let is_xmp = label == b'\xff' &&
    header_size == 11 &&
    gif_is_xmp_identifier(reader.data, reader.pos)
  reader.pos += header_size
  if is_xmp {
    match gif_read_xmp_packet(reader) {
      None => ()
      Some(packet) =>
        match gif_decode_xml(packet) {
          Err(message) =>
            reader.issues.push({
              severity: Error,
              clause: "TC260-PG-20259A 6.b",
              message,
              location: "GIF XMP extension at byte " +
              extension_offset.to_string(),
            })
          Ok(xml) => {
            let values = xmp_label_values(xml)
            for index in 0..<values.length() {
              occurrences.push(
                gif_occurrence(
                  values[index],
                  "GIF XMP extension at byte " +
                  extension_offset.to_string() +
                  ", TC260 value " +
                  (index + 1).to_string(),
                  role,
                ),
              )
            }
          }
        }
    }
  } else {
    gif_skip_subblocks(reader)
  }
}

///|
fn gif_read_image(reader : GifReader) -> Unit {
  if reader.pos + 9 > reader.data.length() {
    reader.fail("Truncated GIF image descriptor.")
    return
  }
  let packed = reader.data[reader.pos + 8].to_int()
  reader.pos += 9
  if (packed & 0x80) != 0 {
    let table_size = 3 * (1 << ((packed & 0x07) + 1))
    if reader.pos + table_size > reader.data.length() {
      reader.fail("Truncated GIF local color table.")
      return
    }
    reader.pos += table_size
  }
  if reader.pos >= reader.data.length() {
    reader.fail("Truncated GIF image data: missing LZW minimum code size.")
    return
  }
  reader.pos += 1
  gif_skip_subblocks(reader)
}

///|
/// Inspects all TC260 values carried by GIF XMP application extensions.
///
/// Both GIF87a and GIF89a headers are accepted. Global/local color tables,
/// image data, plain-text blocks, comments, and unknown extensions are skipped
/// by their actual lengths; malformed boundaries produce errors and terminate.
pub fn inspect_gif_occurrences(
  data : Bytes,
  role : Role,
) -> (Array[LabelOccurrence], Array[Issue]) {
  let occurrences : Array[LabelOccurrence] = []
  let reader = GifReader::{ data, pos: 0, failed: false, issues: [], }
  if !gif_has_prefix(data, "GIF87a") && !gif_has_prefix(data, "GIF89a") {
    reader.fail("Expected a GIF87a or GIF89a signature.")
    return (occurrences, reader.issues)
  }
  reader.pos = 6
  if data.length() < 13 {
    reader.fail("Truncated GIF logical screen descriptor.")
    return (occurrences, reader.issues)
  }
  let packed = data[10].to_int()
  reader.pos = 13
  if (packed & 0x80) != 0 {
    let table_size = 3 * (1 << ((packed & 0x07) + 1))
    if reader.pos + table_size > data.length() {
      reader.fail("Truncated GIF global color table.")
      return (occurrences, reader.issues)
    }
    reader.pos += table_size
  }
  let mut terminated = false
  while reader.pos < data.length() {
    let block_offset = reader.pos
    let introducer = reader.data[reader.pos]
    reader.pos += 1
    match introducer {
      b'\x3b' => {
        terminated = true
        break
      }
      b'\x21' => gif_read_extension(reader, block_offset, role, occurrences)
      b'\x2c' => gif_read_image(reader)
      _ =>
        reader.fail(
          "Unknown or misplaced GIF block introducer 0x" +
          introducer.to_int().to_string() +
          ".",
        )
    }
  }
  if !terminated && !reader.failed {
    reader.fail("GIF ended without a trailer byte.")
  }
  (occurrences, reader.issues)
}
