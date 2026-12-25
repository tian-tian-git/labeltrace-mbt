///|
priv struct JpegSegment {
  marker : Int32
  start : Int32
  payload_start : Int32
  payload_end : Int32
  end : Int32
}

///|
priv struct JpegScan {
  segments : Array[JpegSegment]
  tail_start : Int32
  error : String?
}

///|
let jpeg_xmp_identifier : Bytes = b"http://ns.adobe.com/xap/1.0/\x00"

///|
let jpeg_exif_identifier : Bytes = b"Exif\x00\x00"

///|
fn jpeg_issue(
  severity : Severity,
  clause : String,
  message : String,
  location : String,
) -> Issue {
  { severity, clause, message, location, }
}

///|
fn jpeg_has_no_length(marker : Int32) -> Bool {
  marker == 0x01 ||
  marker == 0xd8 ||
  marker == 0xd9 ||
  (marker >= 0xd0 && marker <= 0xd7)
}

///|
fn scan_jpeg(data : Bytes, max_segments~ : Int32 = 65536) -> JpegScan {
  let segments : Array[JpegSegment] = []
  if data.length() < 2 || data[0] != b'\xff' || data[1] != b'\xd8' {
    return {
      segments,
      tail_start: 0,
      error: Some("Invalid JPEG: missing FF D8 SOI signature."),
    }
  }
  let mut pos = 2
  while pos < data.length() {
    if pos + 2 > data.length() || data[pos] != b'\xff' {
      return {
        segments,
        tail_start: pos,
        error: Some(
          "Invalid JPEG marker at byte " +
          pos.to_string() +
          ": expected FF followed by a marker code.",
        ),
      }
    }
    let start = pos
    let mut marker_pos = pos + 1
    while marker_pos < data.length() && data[marker_pos] == b'\xff' {
      marker_pos += 1
    }
    if marker_pos >= data.length() {
      return {
        segments,
        tail_start: start,
        error: Some("Invalid JPEG: truncated marker at end of input."),
      }
    }
    let marker = data[marker_pos].to_int()
    if marker == 0x00 {
      return {
        segments,
        tail_start: start,
        error: Some(
          "Invalid JPEG: stuffed FF 00 byte outside entropy-coded data at byte " +
          start.to_string() +
          ".",
        ),
      }
    }
    pos = marker_pos + 1
    if segments.length() >= max_segments {
      return {
        segments,
        tail_start: start,
        error: Some(
          "JPEG marker segment count exceeds configured limit of " +
          max_segments.to_string() +
          ".",
        ),
      }
    }
    if jpeg_has_no_length(marker) {
      segments.push({
        marker,
        start,
        payload_start: pos,
        payload_end: pos,
        end: pos,
      })
      if marker == 0xd9 {
        return { segments, tail_start: pos, error: None, }
      }
      continue
    }
    if pos + 2 > data.length() {
      return {
        segments,
        tail_start: start,
        error: Some(
          "Invalid JPEG: truncated length for marker FF" +
          marker.to_string() +
          ".",
        ),
      }
    }
    let length = (data[pos].to_int() << 8) | data[pos + 1].to_int()
    if length < 2 {
      return {
        segments,
        tail_start: start,
        error: Some(
          "Invalid JPEG: marker length smaller than two at byte " +
          start.to_string() +
          ".",
        ),
      }
    }
    let end = pos + length
    if end < pos || end > data.length() {
      return {
        segments,
        tail_start: start,
        error: Some(
          "Invalid JPEG: marker segment exceeds input bounds at byte " +
          start.to_string() +
          ".",
        ),
      }
    }
    segments.push({
      marker,
      start,
      payload_start: pos + 2,
      payload_end: end,
      end,
    })
    pos = end
    if marker == 0xda {
      return { segments, tail_start: pos, error: None, }
    }
  }
  { segments, tail_start: pos, error: None, }
}

///|
fn jpeg_payload_has_prefix(
  data : Bytes,
  segment : JpegSegment,
  prefix : Bytes,
) -> Bool {
  if segment.payload_end - segment.payload_start < prefix.length() {
    return false
  }
  for i in 0..<prefix.length() {
    if data[segment.payload_start + i] != prefix[i] {
      return false
    }
  }
  true
}

///|
fn jpeg_decode_utf8(
  data : Bytes,
  start : Int32,
  end : Int32,
) -> Result[String, String] {
  if start < 0 || end < start || end > data.length() {
    return Err("UTF-8 byte range is outside the input.")
  }
  Ok(@utf8.decode(data[start:end])) catch {
    _ => Err("Invalid UTF-8 in JPEG metadata.")
  }
}

///|
fn jpeg_trim_trailing_nuls(
  data : Bytes,
  start : Int32,
  end : Int32,
) -> (Int32, Int32) {
  let mut trimmed_end = end
  while trimmed_end > start && data[trimmed_end - 1] == b'\x00' {
    trimmed_end -= 1
  }
  (start, trimmed_end)
}

///|
fn tiff_read_u16(data : Bytes, offset : Int32, little : Bool) -> Int32? {
  if offset < 0 || offset + 2 > data.length() {
    return None
  }
  if little {
    Some(data[offset].to_int() | (data[offset + 1].to_int() << 8))
  } else {
    Some((data[offset].to_int() << 8) | data[offset + 1].to_int())
  }
}

///|
fn tiff_read_u32(data : Bytes, offset : Int32, little : Bool) -> Int64? {
  if offset < 0 || offset + 4 > data.length() {
    return None
  }
  if little {
    Some(
      data[offset].to_int64() |
      (data[offset + 1].to_int64() << 8) |
      (data[offset + 2].to_int64() << 16) |
      (data[offset + 3].to_int64() << 24),
    )
  } else {
    Some(
      (data[offset].to_int64() << 24) |
      (data[offset + 1].to_int64() << 16) |
      (data[offset + 2].to_int64() << 8) |
      data[offset + 3].to_int64(),
    )
  }
}

///|
fn exif_decode_utf16(
  data : Bytes,
  start : Int32,
  end : Int32,
  little : Bool,
) -> Result[String, String] {
  if (end - start) % 2 != 0 {
    return Err("EXIF UNICODE UserComment has an odd byte count.")
  }
  let mut content_end = end
  while content_end >= start + 2 {
    let unit = if little {
      data[content_end - 2].to_int() | (data[content_end - 1].to_int() << 8)
    } else {
      (data[content_end - 2].to_int() << 8) | data[content_end - 1].to_int()
    }
    if unit != 0 {
      break
    }
    content_end -= 2
  }
  let output = StringBuilder(capacity=(content_end - start) / 2)
  let mut pos = start
  let mut first = true
  while pos < content_end {
    let unit = if little {
      data[pos].to_int() | (data[pos + 1].to_int() << 8)
    } else {
      (data[pos].to_int() << 8) | data[pos + 1].to_int()
    }
    pos += 2
    if first && unit == 0xfeff {
      first = false
      continue
    }
    first = false
    let code = if unit >= 0xd800 && unit <= 0xdbff {
      if pos + 2 > content_end {
        return Err("EXIF UNICODE UserComment has a truncated surrogate pair.")
      }
      let trailing = if little {
        data[pos].to_int() | (data[pos + 1].to_int() << 8)
      } else {
        (data[pos].to_int() << 8) | data[pos + 1].to_int()
      }
      if trailing < 0xdc00 || trailing > 0xdfff {
        return Err("EXIF UNICODE UserComment has an invalid surrogate pair.")
      }
      pos += 2
      0x10000 + (unit - 0xd800) * 0x400 + (trailing - 0xdc00)
    } else if unit >= 0xdc00 && unit <= 0xdfff {
      return Err("EXIF UNICODE UserComment has a lone trailing surrogate.")
    } else {
      unit
    }
    match code.to_char() {
      Some(c) => output.write_char(c)
      None => return Err("EXIF UNICODE UserComment has an invalid code point.")
    }
  }
  Ok(output.to_string())
}

///|
fn decode_exif_user_comment(
  data : Bytes,
  start : Int32,
  count : Int64,
  little : Bool,
) -> Result[String, String] {
  if count < 0L || count > data.length().to_int64() {
    return Err("EXIF UserComment byte count is outside the TIFF input.")
  }
  let end64 = start.to_int64() + count
  if start < 0 || end64 < start.to_int64() || end64 > data.length().to_int64() {
    return Err("EXIF UserComment value exceeds the TIFF input bounds.")
  }
  let end = end64.to_int()
  let size = end - start
  let ascii_header = b"ASCII\x00\x00\x00"
  let unicode_header = b"UNICODE\x00"
  let mut ascii = size >= 8
  let mut unicode = size >= 8
  for i in 0..<8 {
    if !ascii && !unicode {
      break
    }
    if ascii && data[start + i] != ascii_header[i] {
      ascii = false
    }
    if unicode && data[start + i] != unicode_header[i] {
      unicode = false
    }
  }
  if ascii {
    let range = jpeg_trim_trailing_nuls(data, start + 8, end)
    jpeg_decode_utf8(data, range.0, range.1)
  } else if unicode {
    exif_decode_utf16(data, start + 8, end, little)
  } else {
    let range = jpeg_trim_trailing_nuls(data, start, end)
    jpeg_decode_utf8(data, range.0, range.1)
  }
}

///|
fn exif_offset_in_range(offset : Int64, length : Int32) -> Int32? {
  if offset < 0L || offset > length.to_int64() {
    None
  } else {
    Some(offset.to_int())
  }
}

///|
/// Extracts all EXIF `UserComment` values from a TIFF byte stream.
///
/// Both TIFF byte orders are supported. The parser searches IFD0 directly and
/// follows `ExifIFDPointer` (`0x8769`) entries, including cycles safely through
/// bounded, visited-offset traversal. Values may be inline (at most four bytes)
/// or offset-based. `ASCII\0\0\0`, endian-aware `UNICODE\0` UTF-16, and raw UTF-8
/// comments are decoded without interpreting their JSON contents.
pub fn parse_exif_user_comments(tiff : Bytes) -> Result[Array[String], String] {
  if tiff.length() < 8 {
    return Err("Truncated TIFF header.")
  }
  let little = if tiff[0] == b'I' && tiff[1] == b'I' {
    true
  } else if tiff[0] == b'M' && tiff[1] == b'M' {
    false
  } else {
    return Err("Invalid TIFF byte-order signature; expected II or MM.")
  }
  match tiff_read_u16(tiff, 2, little) {
    Some(42) => ()
    _ => return Err("Invalid TIFF magic value; expected 42.")
  }
  let first_ifd = match tiff_read_u32(tiff, 4, little) {
    Some(offset) => offset
    None => return Err("Truncated TIFF IFD0 offset.")
  }
  let queue : Array[Int64] = [first_ifd]
  let visited : Array[Int64] = []
  let comments : Array[String] = []
  let mut queue_index = 0
  while queue_index < queue.length() && queue_index < 32 {
    let ifd_offset64 = queue[queue_index]
    queue_index += 1
    let mut already_seen = false
    for seen in visited {
      if seen == ifd_offset64 {
        already_seen = true
        break
      }
    }
    if already_seen {
      continue
    }
    visited.push(ifd_offset64)
    let ifd_offset = match exif_offset_in_range(ifd_offset64, tiff.length()) {
      Some(offset) => offset
      None => return Err("EXIF IFD offset exceeds the TIFF input bounds.")
    }
    let entry_count = match tiff_read_u16(tiff, ifd_offset, little) {
      Some(count) => count
      None => return Err("Truncated EXIF IFD entry count.")
    }
    let table_end = ifd_offset64 + 2L + entry_count.to_int64() * 12L + 4L
    if table_end < ifd_offset64 || table_end > tiff.length().to_int64() {
      return Err("Truncated EXIF IFD entry table.")
    }
    for index in 0..<entry_count {
      let entry = ifd_offset + 2 + index * 12
      let tag = match tiff_read_u16(tiff, entry, little) {
        Some(value) => value
        None => return Err("Truncated EXIF IFD tag.")
      }
      if tag != 0x9286 && tag != 0x8769 {
        continue
      }
      let count = match tiff_read_u32(tiff, entry + 4, little) {
        Some(value) => value
        None => return Err("Truncated EXIF IFD value count.")
      }
      if tag == 0x8769 {
        if count != 1L {
          return Err("EXIF ExifIFDPointer must contain exactly one offset.")
        }
        match tiff_read_u32(tiff, entry + 8, little) {
          Some(pointer) => queue.push(pointer)
          None => return Err("Truncated EXIF ExifIFDPointer value.")
        }
        continue
      }
      let value_start = if count <= 4L {
        entry + 8
      } else {
        let offset = match tiff_read_u32(tiff, entry + 8, little) {
          Some(value) => value
          None => return Err("Truncated EXIF UserComment offset.")
        }
        match exif_offset_in_range(offset, tiff.length()) {
          Some(value) => value
          None => return Err("EXIF UserComment offset exceeds TIFF bounds.")
        }
      }
      match decode_exif_user_comment(tiff, value_start, count, little) {
        Ok(comment) => comments.push(comment)
        Err(message) => return Err(message)
      }
    }
  }
  if queue_index >= 32 && queue_index < queue.length() {
    return Err("EXIF IFD traversal exceeded the safety limit.")
  }
  Ok(comments)
}

///|
fn jpeg_occurrence(
  profile : Profile,
  location : String,
  text : String,
  role : Role,
) -> LabelOccurrence {
  let parsed = parse_aigc_json(text)
  let issues = parsed.issues.copy()
  match parsed.label {
    Some(label) => issues.append(validate_aigc_label(label, role))
    None => ()
  }
  {
    profile,
    location,
    encoding: parsed.encoding,
    label: parsed.label,
    issues,
    needs_decompression: false,
  }
}

///|
fn jpeg_json_candidate(text : String) -> (String, Int32, Int32)? {
  let mut search = 0
  while search < text.length() {
    match text[search:].find("{") {
      Some(relative) => {
        let start = search + relative
        let mut pos = start
        let mut depth = 0
        let mut in_string = false
        let mut escaped = false
        while pos < text.length() {
          let unit = text.unsafe_get(pos)
          if in_string {
            if escaped {
              escaped = false
            } else if unit == '\\' {
              escaped = true
            } else if unit == '"' {
              in_string = false
            }
          } else if unit == '"' {
            in_string = true
          } else if unit == '{' {
            depth += 1
          } else if unit == '}' {
            depth -= 1
            if depth == 0 {
              let end = pos + 1
              let candidate = text[start:end].to_owned()
              if candidate.contains("AIGC") ||
                (
                  candidate.contains("Label") &&
                  candidate.contains("ContentProducer")
                ) {
                return Some((candidate, start, end))
              }
              break
            }
            if depth < 0 {
              break
            }
          }
          pos += 1
        }
        search = start + 1
      }
      None => break
    }
  }
  None
}

///|
fn inspect_jpeg_segments(
  data : Bytes,
  scan : JpegScan,
  role : Role,
  limits~ : ResourceLimits = ResourceLimits::default(),
) -> (Array[LabelOccurrence], Array[Issue]) {
  let occurrences : Array[LabelOccurrence] = []
  let issues : Array[Issue] = []
  match scan.error {
    Some(message) => {
      let clause = if message.contains("exceeds configured limit") {
        "LabelTrace resource limits"
      } else {
        "ISO/IEC 10918-1"
      }
      issues.push(jpeg_issue(Error, clause, message, "JPEG marker stream"))
    }
    None => ()
  }
  for segment in scan.segments {
    let location = "JPEG marker at byte " + segment.start.to_string()
    if segment.marker == 0xe1 &&
      jpeg_payload_has_prefix(data, segment, jpeg_xmp_identifier) {
      let xml_start = segment.payload_start + jpeg_xmp_identifier.length()
      match jpeg_decode_utf8(data, xml_start, segment.payload_end) {
        Err(message) =>
          issues.push(
            jpeg_issue(Error, "TC260-PG-20259A 6.b", message, location),
          )
        Ok(xml) =>
          match xmp_values_for_limits(xml, limits) {
            Err(message) =>
              issues.push(
                jpeg_issue(
                  Error,
                  "LabelTrace resource limits",
                  message,
                  location,
                ),
              )
            Ok(values) =>
              for index in 0..<values.length() {
                occurrences.push(
                  jpeg_occurrence(
                    Profile::Tc260Xmp,
                    location + ", XMP value " + (index + 1).to_string(),
                    values[index],
                    role,
                  ),
                )
              }
          }
      }
    } else if segment.marker == 0xe1 &&
      jpeg_payload_has_prefix(data, segment, jpeg_exif_identifier) {
      let tiff = data[segment.payload_start + jpeg_exif_identifier.length():segment.payload_end].to_owned()
      match parse_exif_user_comments(tiff) {
        Err(message) =>
          issues.push(
            jpeg_issue(
              Error,
              "TC260-PG-20259A B.1",
              message,
              location + ", EXIF TIFF",
            ),
          )
        Ok(comments) =>
          for index in 0..<comments.length() {
            if comments[index].contains("AIGC") {
              occurrences.push(
                jpeg_occurrence(
                  Profile::ExifUserComment,
                  location + ", UserComment " + (index + 1).to_string(),
                  comments[index],
                  role,
                ),
              )
            }
          }
      }
    } else if segment.marker == 0xfe ||
      (segment.marker >= 0xe0 && segment.marker <= 0xef) {
      match jpeg_decode_utf8(data, segment.payload_start, segment.payload_end) {
        Err(_) => ()
        Ok(text) => {
          let candidate = if segment.marker == 0xfe {
            if text.contains("AIGC") {
              jpeg_json_candidate(text)
            } else {
              None
            }
          } else if text.contains("Label") && text.contains("ContentProducer") {
            jpeg_json_candidate(text)
          } else {
            None
          }
          match candidate {
            Some((json, _, _)) =>
              occurrences.push(
                jpeg_occurrence(
                  if segment.marker == 0xfe {
                    Profile::JpegComment
                  } else {
                    Profile::Tc260Xmp
                  },
                  if segment.marker == 0xfe {
                    location + ", COM AIGC JSON"
                  } else {
                    location + ", APPn label candidate"
                  },
                  json,
                  role,
                ),
              )
            None => ()
          }
        }
      }
    }
  }
  if occurrences.length() > 1 {
    issues.push(
      jpeg_issue(
        Error,
        "GB 45438-2025 6.1c",
        "The JPEG contains more than one implicit AIGC label occurrence.",
        "JPEG metadata",
      ),
    )
  }
  (occurrences, issues)
}

///|
/// Inspects JPEG metadata and validates every recovered AIGC label for `role`.
///
/// The scanner validates SOI, marker lengths, stand-alone markers, DRI, SOS,
/// and EOI boundaries. Once SOS is reached, the entropy-coded tail is left
/// opaque. XMP packets may produce one occurrence per TC260 value. EXIF
/// UserComment, COM AIGC JSON, and plain-text APPn candidates are also reported.
pub fn inspect_jpeg_occurrences(
  data : Bytes,
  role : Role,
  limits~ : ResourceLimits = ResourceLimits::default(),
) -> (Array[LabelOccurrence], Array[Issue]) {
  inspect_jpeg_segments(
    data,
    scan_jpeg(data, max_segments=limits.max_container_items),
    role,
    limits~,
  )
}

///|
fn append_bytes(
  output : Array[Byte],
  data : Bytes,
  start : Int32,
  end : Int32,
) -> Unit {
  for i in start..<end {
    output.push(data[i])
  }
}

///|
fn make_xmp_jpeg_segment(xml : String) -> Result[Bytes, String] {
  let xml_bytes = @utf8.encode(xml)
  let payload_length = jpeg_xmp_identifier.length() + xml_bytes.length()
  if payload_length > 65533 {
    return Err("JPEG APP1 XMP payload exceeds the 65533-byte segment limit.")
  }
  let output : Array[Byte] = []
  output.push(b'\xff')
  output.push(b'\xe1')
  let length = payload_length + 2
  output.push((length >> 8).to_byte())
  output.push(length.to_byte())
  append_bytes(output, jpeg_xmp_identifier, 0, jpeg_xmp_identifier.length())
  append_bytes(output, xml_bytes, 0, xml_bytes.length())
  Ok(Bytes::from_array(output))
}

///|
fn jpeg_is_pure_json(text : String, start : Int32, end : Int32) -> Bool {
  text[:start].trim().is_empty() && text[end:].trim().is_empty()
}

///|
fn jpeg_xml_space(unit : UInt16) -> Bool {
  unit == ' ' || unit == '\t' || unit == '\r' || unit == '\n'
}

///|
fn remove_tc260_elements(xml : String) -> Result[String, String] {
  let mut result = xml
  let opening = "<TC260:AIGC"
  let mut search = 0
  while search < result.length() {
    match result[search:].find(opening) {
      None => return Ok(result)
      Some(relative) => {
        let start = search + relative
        let name_end = start + opening.length()
        if name_end >= result.length() {
          return Err("Malformed TC260:AIGC element in duplicate XMP.")
        }
        let next = result.unsafe_get(name_end)
        if !jpeg_xml_space(next) && next != '>' && next != '/' {
          search = name_end
          continue
        }
        let open_end = match result[name_end:].find(">") {
          Some(end_relative) => name_end + end_relative
          None => return Err("Malformed TC260:AIGC element in duplicate XMP.")
        }
        let mut before_end = open_end
        while before_end > start &&
              jpeg_xml_space(result.unsafe_get(before_end - 1)) {
          before_end -= 1
        }
        if before_end > start && result.unsafe_get(before_end - 1) == '/' {
          result = result[:start].to_owned() + result[open_end + 1:].to_owned()
        } else {
          let closing = "</TC260:AIGC>"
          match result[open_end + 1:].find(closing) {
            Some(close_relative) => {
              let end = open_end + 1 + close_relative + closing.length()
              result = result[:start].to_owned() + result[end:].to_owned()
            }
            None => return Err("Unclosed TC260:AIGC element in duplicate XMP.")
          }
        }
        search = start
      }
    }
  }
  Ok(result)
}

///|
fn remove_tc260_attributes(xml : String) -> Result[String, String] {
  let mut result = xml
  let token = "TC260:AIGC"
  let mut search = 0
  while search < result.length() {
    match result[search:].find(token) {
      None => return Ok(result)
      Some(relative) => {
        let found = search + relative
        let token_end = found + token.length()
        let valid_start = found > 0 &&
          jpeg_xml_space(result.unsafe_get(found - 1))
        if !valid_start {
          search = token_end
          continue
        }
        let mut equals = token_end
        while equals < result.length() &&
              jpeg_xml_space(result.unsafe_get(equals)) {
          equals += 1
        }
        if equals >= result.length() || result.unsafe_get(equals) != '=' {
          search = token_end
          continue
        }
        let mut quote_pos = equals + 1
        while quote_pos < result.length() &&
              jpeg_xml_space(result.unsafe_get(quote_pos)) {
          quote_pos += 1
        }
        if quote_pos >= result.length() ||
          (
            result.unsafe_get(quote_pos) != '"' &&
            result.unsafe_get(quote_pos) != '\''
          ) {
          return Err("Malformed TC260:AIGC attribute in duplicate XMP.")
        }
        let quote = result.unsafe_get(quote_pos)
        let mut value_end = quote_pos + 1
        while value_end < result.length() &&
              result.unsafe_get(value_end) != quote {
          value_end += 1
        }
        if value_end >= result.length() {
          return Err("Unclosed TC260:AIGC attribute in duplicate XMP.")
        }
        result = result[:found - 1].to_owned() +
          result[value_end + 1:].to_owned()
        search = found
      }
    }
  }
  Ok(result)
}

///|
fn dedupe_duplicate_xmp(xml : String) -> Result[String, String] {
  match remove_tc260_elements(xml) {
    Err(message) => Err(message)
    Ok(without_elements) => remove_tc260_attributes(without_elements)
  }
}

///|
fn xmp_segment_for_write(xml : String) -> Result[Bytes, String] {
  make_xmp_jpeg_segment(xml)
}

///|
fn write_jpeg_error(message : String) -> Result[Bytes, String] {
  Err(message)
}

///|
/// Adds or updates one TC260 XMP label without rewriting unrelated JPEG bytes.
///
/// The first XMP APP1 packet is updated in place. A new packet is inserted after
/// an initial JFIF APP0 segment, or directly after SOI otherwise, before other
/// APPn and DQT segments. Strict mode rejects multiple or cross-carrier labels.
/// With `dedupe=true`, later XMP packets lose only duplicate TC260:AIGC values,
/// pure AIGC COM/APPn JSON segments are merged, and unrelated XML is retained.
/// EXIF conflicts return an `UnsupportedWriteMode` error rather than deleting
/// or rewriting EXIF. APP1 payloads larger than 65533 bytes are rejected.
pub fn write_jpeg_xmp(
  data : Bytes,
  label : AigcLabel,
  dedupe : Bool,
) -> Result[Bytes, String] {
  let scan = scan_jpeg(data)
  match scan.error {
    Some(message) => return Err(message)
    None => ()
  }
  let (occurrences, _) = inspect_jpeg_segments(data, scan, Role::Propagator)
  let mut first_xmp : Int32? = None
  let mut exif_conflict = false
  for index in 0..<scan.segments.length() {
    let segment = scan.segments[index]
    if segment.marker == 0xe1 &&
      jpeg_payload_has_prefix(data, segment, jpeg_xmp_identifier) {
      let xml_start = segment.payload_start + jpeg_xmp_identifier.length()
      match jpeg_decode_utf8(data, xml_start, segment.payload_end) {
        Err(message) => return Err(message)
        Ok(xml) =>
          match xmp_values_for_limits(xml, ResourceLimits::default()) {
            Err(message) => return Err(message)
            Ok(_) => ()
          }
      }
      if first_xmp is None {
        first_xmp = Some(index)
      }
    } else if segment.marker == 0xe1 &&
      jpeg_payload_has_prefix(data, segment, jpeg_exif_identifier) {
      let tiff = data[segment.payload_start + jpeg_exif_identifier.length():segment.payload_end].to_owned()
      match parse_exif_user_comments(tiff) {
        Ok(comments) =>
          for comment in comments {
            if comment.contains("AIGC") {
              exif_conflict = true
            }
          }
        Err(_) =>
          match
            jpeg_decode_utf8(data, segment.payload_start, segment.payload_end) {
            Ok(text) => if text.contains("AIGC") { exif_conflict = true }
            Err(_) => ()
          }
      }
    }
  }
  if exif_conflict {
    return Err(
      "UnsupportedWriteMode: an EXIF UserComment AIGC label conflicts with XMP; safe field-only EXIF replacement is not supported.",
    )
  }
  let first_xmp_index = match first_xmp {
    Some(index) => index
    None => -1
  }
  if !dedupe {
    if first_xmp_index >= 0 {
      for occurrence in occurrences {
        if !(occurrence.profile is Profile::Tc260Xmp) ||
          !occurrence.location.contains(
            "byte " + scan.segments[first_xmp_index].start.to_string() + ",",
          ) {
          return Err(
            "Multiple or cross-carrier AIGC labels require explicit dedupe=true.",
          )
        }
      }
    } else if occurrences.length() > 0 {
      return Err(
        "Multiple or cross-carrier AIGC labels require explicit dedupe=true.",
      )
    }
    if occurrences.length() > 1 {
      return Err("Multiple AIGC labels require explicit dedupe=true.")
    }
  }
  let new_segment = if first_xmp_index >= 0 {
    let segment = scan.segments[first_xmp_index]
    let xml_start = segment.payload_start + jpeg_xmp_identifier.length()
    let xml = match jpeg_decode_utf8(data, xml_start, segment.payload_end) {
      Ok(value) => value
      Err(message) => return Err(message)
    }
    let updated = match update_xmp_label(xml, label, dedupe) {
      Ok(value) => value
      Err(message) => return Err(message)
    }
    match xmp_segment_for_write(updated) {
      Ok(value) => value
      Err(message) => return Err(message)
    }
  } else {
    match xmp_segment_for_write(make_xmp_packet(label)) {
      Ok(value) => value
      Err(message) => return Err(message)
    }
  }
  let insert_at = if first_xmp_index < 0 &&
    scan.segments.length() > 0 &&
    scan.segments[0].marker == 0xe0 &&
    scan.segments[0].payload_end - scan.segments[0].payload_start >= 5 &&
    data[scan.segments[0].payload_start] == b'J' &&
    data[scan.segments[0].payload_start + 1] == b'F' &&
    data[scan.segments[0].payload_start + 2] == b'I' &&
    data[scan.segments[0].payload_start + 3] == b'F' &&
    data[scan.segments[0].payload_start + 4] == b'\x00' {
    scan.segments[0].end
  } else {
    2
  }
  let output : Array[Byte] = []
  append_bytes(output, data, 0, 2)
  let mut inserted = false
  let mut copied_tail = false
  for index in 0..<scan.segments.length() {
    let segment = scan.segments[index]
    if first_xmp_index < 0 && !inserted && segment.start >= insert_at {
      append_bytes(output, new_segment, 0, new_segment.length())
      inserted = true
    }
    if index == first_xmp_index {
      append_bytes(output, new_segment, 0, new_segment.length())
    } else {
      let mut omit = false
      if dedupe && index != first_xmp_index {
        if segment.marker == 0xe1 &&
          jpeg_payload_has_prefix(data, segment, jpeg_xmp_identifier) {
          let xml_start = segment.payload_start + jpeg_xmp_identifier.length()
          match jpeg_decode_utf8(data, xml_start, segment.payload_end) {
            Err(message) => return Err(message)
            Ok(xml) =>
              if xmp_label_values(xml).length() > 0 {
                let reduced = match dedupe_duplicate_xmp(xml) {
                  Ok(value) => value
                  Err(message) => return Err(message)
                }
                match make_xmp_jpeg_segment(reduced) {
                  Err(message) => return Err(message)
                  Ok(reduced_segment) =>
                    append_bytes(
                      output,
                      reduced_segment,
                      0,
                      reduced_segment.length(),
                    )
                }
                if segment.marker == 0xda {
                  append_bytes(output, data, segment.end, data.length())
                  copied_tail = true
                  break
                }
                continue
              }
          }
        } else if segment.marker == 0xfe ||
          (segment.marker >= 0xe0 && segment.marker <= 0xef) {
          match
            jpeg_decode_utf8(data, segment.payload_start, segment.payload_end) {
            Err(_) => ()
            Ok(text) =>
              match jpeg_json_candidate(text) {
                Some((_, start, end)) =>
                  if (segment.marker == 0xfe && text.contains("AIGC")) ||
                    (
                      segment.marker != 0xfe &&
                      text.contains("Label") &&
                      text.contains("ContentProducer")
                    ) {
                    if jpeg_is_pure_json(text, start, end) {
                      omit = true
                    } else {
                      return Err(
                        "UnsupportedWriteMode: cannot safely dedupe a mixed-content COM/APPn segment.",
                      )
                    }
                  }
                None => ()
              }
          }
        }
      }
      if !omit {
        append_bytes(output, data, segment.start, segment.end)
      }
    }
    if segment.marker == 0xda || segment.marker == 0xd9 {
      append_bytes(output, data, segment.end, data.length())
      copied_tail = true
      break
    }
  }
  if first_xmp_index < 0 && !inserted {
    append_bytes(output, new_segment, 0, new_segment.length())
  }
  if !copied_tail && scan.tail_start < data.length() {
    append_bytes(output, data, scan.tail_start, data.length())
  }
  let result = Bytes::from_array(output)
  let (final_occurrences, final_issues) = inspect_jpeg_occurrences(
    result,
    Role::Propagator,
  )
  if final_occurrences.length() != 1 {
    return write_jpeg_error(
      "Write verification failed: expected exactly one readable AIGC label, found " +
      final_occurrences.length().to_string() +
      ".",
    )
  }
  for issue in final_issues {
    if issue.severity is Error &&
      (
        issue.clause == "ISO/IEC 10918-1" ||
        issue.clause == "LabelTrace resource limits"
      ) {
      return Err("Write verification failed: " + issue.message)
    }
  }
  Ok(result)
}
