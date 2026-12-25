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
  limits : ResourceLimits,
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
          Ok(xml) =>
            match xmp_values_for_limits(xml, limits) {
              Err(message) =>
                reader.issues.push({
                  severity: Error,
                  clause: "LabelTrace resource limits",
                  message,
                  location: "GIF XMP extension at byte " +
                  extension_offset.to_string(),
                })
              Ok(values) =>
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
  limits~ : ResourceLimits = ResourceLimits::default(),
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
  let mut block_count = 0
  while reader.pos < data.length() {
    if block_count >= limits.max_container_items {
      reader.fail(
        "GIF block count exceeds configured limit of " +
        limits.max_container_items.to_string() +
        ".",
      )
      break
    }
    block_count += 1
    let block_offset = reader.pos
    let introducer = reader.data[reader.pos]
    reader.pos += 1
    match introducer {
      b'\x3b' => {
        terminated = true
        break
      }
      b'\x21' =>
        gif_read_extension(reader, block_offset, role, occurrences, limits)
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

///|
priv struct GifWriteItem {
  raw : Bytes
  xml : String?
}

///|
fn gif_write_append(output : Array[Byte], bytes : Bytes) -> Unit {
  for byte in bytes {
    output.push(byte)
  }
}

///|
fn gif_render_xmp_extension(xml : String) -> Bytes {
  let payload = @utf8.encode(xml)
  let output : Array[Byte] = [b'\x21', b'\xff', b'\x0b']
  gif_write_append(output, b"XMP DataXMP")
  let mut offset = 0
  while offset < payload.length() {
    let remaining = payload.length() - offset
    let size = if remaining < 255 { remaining } else { 255 }
    output.push(size.to_byte())
    for index in 0..<size {
      output.push(payload[offset + index])
    }
    offset += size
  }
  output.push(b'\x00')
  Bytes::from_array(output)
}

///|
fn gif_xmp_packet_from_raw(raw : Bytes) -> Result[Bytes, String] {
  if raw.length() < 14 ||
    raw[0] != b'\x21' ||
    raw[1] != b'\xff' ||
    raw[2] != b'\x0b' ||
    !gif_is_xmp_identifier(raw, 3) {
    return Err("Invalid GIF XMP application extension header.")
  }
  let reader = GifReader::{ data: raw, pos: 14, failed: false, issues: [], }
  match gif_read_xmp_packet(reader) {
    Some(packet) if !reader.failed => Ok(packet)
    _ =>
      if reader.issues.length() > 0 {
        Err(reader.issues[0].message)
      } else {
        Err("Malformed GIF XMP sub-block sequence.")
      }
  }
}

///|
fn gif_write_scan(data : Bytes) -> Result[(Bytes, Array[GifWriteItem]), String] {
  if !gif_has_prefix(data, "GIF87a") && !gif_has_prefix(data, "GIF89a") {
    return Err("Expected a GIF87a or GIF89a signature.")
  }
  if data.length() < 13 {
    return Err("Truncated GIF logical screen descriptor.")
  }
  let packed = data[10].to_int()
  let mut header_end = 13
  if (packed & 0x80) != 0 {
    header_end += 3 * (1 << ((packed & 0x07) + 1))
  }
  if header_end > data.length() {
    return Err("Truncated GIF global color table.")
  }
  let reader = GifReader::{ data, pos: header_end, failed: false, issues: [], }
  let scratch : Array[LabelOccurrence] = []
  let items : Array[GifWriteItem] = []
  let mut has_image = false
  let mut trailer_offset = -1
  while reader.pos < data.length() {
    let block_offset = reader.pos
    let introducer = data[reader.pos]
    reader.pos += 1
    match introducer {
      b'\x3b' => {
        trailer_offset = block_offset
        break
      }
      b'\x21' => {
        gif_read_extension(
          reader,
          block_offset,
          Producer,
          scratch,
          ResourceLimits::default(),
        )
        if reader.failed || reader.issues.length() > 0 {
          if reader.issues.length() > 0 {
            return Err(reader.issues[0].message)
          }
          return Err("Malformed GIF extension block.")
        }
        let raw = data[block_offset:reader.pos].to_owned()
        let is_xmp = block_offset + 14 <= data.length() &&
          data[block_offset + 1] == b'\xff' &&
          data[block_offset + 2] == b'\x0b' &&
          gif_is_xmp_identifier(data, block_offset + 3)
        if is_xmp {
          let packet = match gif_xmp_packet_from_raw(raw) {
            Ok(value) => value
            Err(message) => return Err(message)
          }
          match gif_decode_xml(packet) {
            Ok(xml) => items.push({ raw, xml: Some(xml), })
            Err(message) => return Err(message)
          }
        } else {
          items.push({ raw, xml: None, })
        }
      }
      b'\x2c' => {
        has_image = true
        gif_read_image(reader)
        if reader.failed {
          if reader.issues.length() > 0 {
            return Err(reader.issues[0].message)
          }
          return Err("Malformed GIF image block.")
        }
        items.push({ raw: data[block_offset:reader.pos].to_owned(), xml: None, })
      }
      _ =>
        return Err(
          "Unknown or misplaced GIF block introducer 0x" +
          introducer.to_int().to_string() +
          ".",
        )
    }
  }
  if trailer_offset < 0 {
    return Err("GIF ended without a trailer byte.")
  }
  if trailer_offset + 1 != data.length() {
    return Err("GIF has trailing bytes after the 0x3B trailer.")
  }
  if !has_image {
    return Err(
      "Cannot safely write XMP to a GIF container without an image descriptor; only image-bearing GIF files are writable.",
    )
  }
  Ok((data[0:header_end].to_owned(), items))
}

///|
/// Adds or minimally updates the TC260 label in a GIF XMP application extension.
///
/// Non-XMP blocks and non-AIGC XML values are preserved. XMP payloads are split
/// into sub-blocks of at most 255 bytes and terminated by a zero sub-block byte
/// before the intact GIF 0x3B trailer. Only GIFs containing an image descriptor
/// and no bytes after the trailer are writable. Without `dedupe`, conflicting
/// multiple AIGC values are rejected; with `dedupe`, later duplicate AIGC values
/// are removed while non-AIGC XML extensions are retained.
pub fn write_gif_xmp(
  data : Bytes,
  label : AigcLabel,
  dedupe : Bool,
) -> Result[Bytes, String] {
  let (header, items) = match gif_write_scan(data) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let xml_values : Array[String] = []
  let labels_per_block : Array[Int32] = []
  let mut total = 0
  let mut target = -1
  for item in items {
    if item.xml is Some(xml) {
      let count = xmp_label_values(xml).length()
      xml_values.push(xml)
      labels_per_block.push(count)
      total += count
      if target < 0 && count > 0 {
        target = xml_values.length() - 1
      }
    }
  }
  if total > 1 && !dedupe {
    return Err(
      "Multiple TC260 AIGC values found; enable dedupe to make the label unique.",
    )
  }
  if target < 0 && xml_values.length() > 0 {
    target = 0
  }
  let rendered : Array[Bytes] = []
  for xmp_index in 0..<xml_values.length() {
    if xmp_index == target {
      match update_xmp_label(xml_values[xmp_index], label, dedupe) {
        Err(message) => return Err(message)
        Ok(xml) => rendered.push(gif_render_xmp_extension(xml))
      }
    } else if dedupe && labels_per_block[xmp_index] > 0 {
      match webp_without_aigc_values(xml_values[xmp_index]) {
        Err(message) =>
          return Err("Duplicate AIGC deduplication failed: " + message)
        Ok(xml) => rendered.push(gif_render_xmp_extension(xml))
      }
    } else {
      rendered.push(gif_render_xmp_extension(xml_values[xmp_index]))
    }
  }
  let output : Array[Byte] = []
  gif_write_append(output, header)
  let mut xmp_index = 0
  for item in items {
    if item.xml is Some(_) {
      gif_write_append(output, rendered[xmp_index])
      xmp_index += 1
    } else {
      gif_write_append(output, item.raw)
    }
  }
  if target < 0 {
    gif_write_append(output, gif_render_xmp_extension(make_xmp_packet(label)))
  }
  output.push(b'\x3b')
  Ok(Bytes::from_array(output))
}
