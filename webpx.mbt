///|
priv struct WebpChunk {
  data : Bytes
  raw : Bytes
  offset : Int32
  is_xmp : Bool
}

///|
fn webp_issue(
  severity : Severity,
  clause : String,
  message : String,
  location : String,
) -> Issue {
  { severity, clause, message, location, }
}

///|
fn webp_u32le(data : Bytes, offset : Int32) -> Int64 {
  data[offset].to_int().to_int64() |
  (data[offset + 1].to_int().to_int64() << 8) |
  (data[offset + 2].to_int().to_int64() << 16) |
  (data[offset + 3].to_int().to_int64() << 24)
}

///|
fn webp_push_u32le(output : Array[Byte], value : Int32) -> Unit {
  output.push((value & 0xff).to_byte())
  output.push(((value >> 8) & 0xff).to_byte())
  output.push(((value >> 16) & 0xff).to_byte())
  output.push(((value >> 24) & 0xff).to_byte())
}

///|
fn webp_set_u32le(output : Array[Byte], offset : Int32, value : Int32) -> Unit {
  output[offset] = (value & 0xff).to_byte()
  output[offset + 1] = ((value >> 8) & 0xff).to_byte()
  output[offset + 2] = ((value >> 16) & 0xff).to_byte()
  output[offset + 3] = ((value >> 24) & 0xff).to_byte()
}

///|
fn webp_append(output : Array[Byte], bytes : Bytes) -> Unit {
  for byte in bytes {
    output.push(byte)
  }
}

///|
fn webp_is_riff_header(data : Bytes) -> Bool {
  data.length() >= 12 &&
  data[0] == b'R' &&
  data[1] == b'I' &&
  data[2] == b'F' &&
  data[3] == b'F' &&
  data[8] == b'W' &&
  data[9] == b'E' &&
  data[10] == b'B' &&
  data[11] == b'P'
}

///|
fn webp_scan(
  data : Bytes,
  max_chunks~ : Int32 = 65536,
) -> (Array[WebpChunk], Array[Issue], Bool) {
  let chunks : Array[WebpChunk] = []
  let issues : Array[Issue] = []
  if data.length() < 12 || !webp_is_riff_header(data) {
    issues.push(
      webp_issue(
        Error,
        "WebP RIFF",
        "Expected a complete RIFF....WEBP header.",
        "WebP header",
      ),
    )
    return (chunks, issues, false)
  }
  let riff_size = webp_u32le(data, 4)
  if riff_size < 4L {
    issues.push(
      webp_issue(
        Error,
        "WebP RIFF",
        "RIFF size must include at least the four-byte WEBP form type.",
        "RIFF size",
      ),
    )
    return (chunks, issues, false)
  }
  let declared_end64 = riff_size + 8L
  if declared_end64 > data.length().to_int64() {
    issues.push(
      webp_issue(
        Error,
        "WebP RIFF",
        "RIFF size extends beyond the available input bytes.",
        "RIFF size",
      ),
    )
    return (chunks, issues, false)
  }
  if declared_end64 < data.length().to_int64() {
    issues.push(
      webp_issue(
        Error,
        "WebP RIFF",
        "Trailing bytes lie outside the declared RIFF container.",
        "RIFF size",
      ),
    )
    return (chunks, issues, false)
  }
  let declared_end = declared_end64.to_int()
  let mut offset = 12
  let mut valid = true
  while offset < declared_end {
    if chunks.length() >= max_chunks {
      issues.push(
        webp_issue(
          Error,
          "LabelTrace resource limits",
          "WebP chunk count exceeds configured limit of " +
          max_chunks.to_string() +
          ".",
          "WebP chunk",
        ),
      )
      valid = false
      break
    }
    if offset + 8 > declared_end {
      issues.push(
        webp_issue(
          Error,
          "WebP RIFF",
          "Truncated chunk header at byte " + offset.to_string() + ".",
          "WebP chunk",
        ),
      )
      valid = false
      break
    }
    let size64 = webp_u32le(data, offset + 4)
    let data_start = offset + 8
    let data_end64 = data_start.to_int64() + size64
    let padded_end64 = data_end64 + (size64 & 1L)
    if data_end64 > declared_end.to_int64() {
      issues.push(
        webp_issue(
          Error,
          "WebP RIFF",
          "Chunk payload extends beyond the RIFF container at byte " +
          offset.to_string() +
          ".",
          "WebP chunk",
        ),
      )
      valid = false
      break
    }
    if padded_end64 > declared_end.to_int64() {
      issues.push(
        webp_issue(
          Error,
          "WebP RIFF",
          "Odd-sized chunk is missing its padding byte at byte " +
          offset.to_string() +
          ".",
          "WebP chunk padding",
        ),
      )
      valid = false
      break
    }
    let data_end = data_end64.to_int()
    let padded_end = padded_end64.to_int()
    let is_xmp = data[offset] == b'X' &&
      data[offset + 1] == b'M' &&
      data[offset + 2] == b'P' &&
      data[offset + 3] == b' '
    chunks.push({
      data: data[data_start:data_end].to_owned(),
      raw: data[offset:padded_end].to_owned(),
      offset,
      is_xmp,
    })
    offset = padded_end
  }
  (chunks, issues, valid)
}

///|
fn webp_decode_xml(data : Bytes) -> Result[String, String] {
  try @utf8.decode(data) catch {
    _ => Err("WebP XMP chunk is not valid UTF-8.")
  } noraise {
    text => Ok(text)
  }
}

///|
fn webp_occurrence(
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
    profile: WebpXmp,
    location,
    encoding: parsed.encoding,
    label: parsed.label,
    issues,
    needs_decompression: false,
  }
}

///|
/// Inspects every TC260 value in every WebP `XMP ` chunk.
///
/// RIFF chunk sizes are little-endian and odd payloads are advanced past their
/// padding byte. Structural failures are returned as explicit error issues.
pub fn inspect_webp_occurrences(
  data : Bytes,
  role : Role,
  limits~ : ResourceLimits = ResourceLimits::default(),
) -> (Array[LabelOccurrence], Array[Issue]) {
  let (chunks, issues, _) = webp_scan(
    data,
    max_chunks=limits.max_container_items,
  )
  let occurrences : Array[LabelOccurrence] = []
  for chunk in chunks {
    if chunk.is_xmp {
      match webp_decode_xml(chunk.data) {
        Err(message) =>
          issues.push(
            webp_issue(
              Error,
              "TC260-PG-20259A 6.b",
              message,
              "WebP XMP chunk at byte " + chunk.offset.to_string(),
            ),
          )
        Ok(xml) =>
          match xmp_values_for_limits(xml, limits) {
            Err(message) =>
              issues.push(
                webp_issue(
                  Error,
                  "LabelTrace resource limits",
                  message,
                  "WebP XMP chunk at byte " + chunk.offset.to_string(),
                ),
              )
            Ok(values) =>
              for index in 0..<values.length() {
                occurrences.push(
                  webp_occurrence(
                    values[index],
                    "WebP XMP chunk at byte " +
                    chunk.offset.to_string() +
                    ", TC260 value " +
                    (index + 1).to_string(),
                    role,
                  ),
                )
              }
          }
      }
    }
  }
  (occurrences, issues)
}

///|
fn webp_render_chunk(fourcc : String, payload : Bytes) -> Bytes {
  let identifier = @utf8.encode(fourcc)
  if identifier.length() != 4 {
    panic()
  }
  let output : Array[Byte] = []
  webp_append(output, identifier)
  webp_push_u32le(output, payload.length())
  webp_append(output, payload)
  if payload.length() % 2 == 1 {
    output.push(b'\x00')
  }
  Bytes::from_array(output)
}

///|
/// Builds a WebP RIFF container from `(FourCC, payload)` pairs.
///
/// This helper is intended for tests and demonstrations. FourCC strings must
/// encode to exactly four bytes; odd payloads receive a zero padding byte.
pub fn build_webp_container(chunks : Array[(String, Bytes)]) -> Bytes {
  let output : Array[Byte] = [b'R', b'I', b'F', b'F', 0, 0, 0, 0]
  webp_append(output, b"WEBP")
  for chunk in chunks {
    webp_append(output, webp_render_chunk(chunk.0, chunk.1))
  }
  webp_set_u32le(output, 4, output.length() - 8)
  Bytes::from_array(output)
}

///|
fn webp_valid_tag_boundary(xml : String, index : Int32) -> Bool {
  if index >= xml.length() {
    return true
  }
  match xml.unsafe_get(index) {
    '>' | '/' | ' ' | '\t' | '\r' | '\n' => true
    _ => false
  }
}

///|
fn webp_without_one_element(xml : String) -> String? {
  let token = "<TC260:AIGC"
  let closing = "</TC260:AIGC>"
  let mut search = 0
  while search < xml.length() {
    match xml[search:].find(token) {
      None => return None
      Some(relative) => {
        let start = search + relative
        let after_token = start + token.length()
        if webp_valid_tag_boundary(xml, after_token) {
          match xml[after_token:].find(">") {
            Some(close_relative) => {
              let open_end = after_token + close_relative
              if xml.unsafe_get(open_end - 1) == '/' {
                return Some(
                  xml[:start].to_owned() + xml[open_end + 1:].to_owned(),
                )
              }
              match xml[open_end + 1:].find(closing) {
                Some(end_relative) => {
                  let end = open_end + 1 + end_relative + closing.length()
                  return Some(xml[:start].to_owned() + xml[end:].to_owned())
                }
                None => return None
              }
            }
            None => return None
          }
        }
        search = start + 1
      }
    }
  }
  None
}

///|
fn webp_without_one_attribute(xml : String) -> String? {
  let token = "TC260:AIGC"
  let mut search = 0
  while search < xml.length() {
    match xml[search:].find(token) {
      None => return None
      Some(relative) => {
        let start = search + relative
        let before_ok = start > 0 &&
          (
            xml.unsafe_get(start - 1) == ' ' ||
            xml.unsafe_get(start - 1) == '\t' ||
            xml.unsafe_get(start - 1) == '\r' ||
            xml.unsafe_get(start - 1) == '\n'
          )
        let mut cursor = start + token.length()
        while cursor < xml.length() &&
              (
                xml.unsafe_get(cursor) == ' ' ||
                xml.unsafe_get(cursor) == '\t' ||
                xml.unsafe_get(cursor) == '\r' ||
                xml.unsafe_get(cursor) == '\n'
              ) {
          cursor += 1
        }
        if before_ok && cursor < xml.length() && xml.unsafe_get(cursor) == '=' {
          cursor += 1
          while cursor < xml.length() &&
                (
                  xml.unsafe_get(cursor) == ' ' ||
                  xml.unsafe_get(cursor) == '\t' ||
                  xml.unsafe_get(cursor) == '\r' ||
                  xml.unsafe_get(cursor) == '\n'
                ) {
            cursor += 1
          }
          if cursor < xml.length() &&
            (xml.unsafe_get(cursor) == '"' || xml.unsafe_get(cursor) == '\'') {
            let quote = xml.unsafe_get(cursor)
            let value_start = cursor + 1
            match xml[value_start:].find_code_unit(quote) {
              Some(end_relative) => {
                let end = value_start + end_relative + 1
                return Some(xml[:start].to_owned() + xml[end:].to_owned())
              }
              None => return None
            }
          }
        }
        search = start + 1
      }
    }
  }
  None
}

///|
fn webp_without_aigc_values(xml : String) -> Result[String, String] {
  let mut result = xml
  let mut changed = true
  while changed {
    changed = false
    match webp_without_one_element(result) {
      Some(next) => {
        result = next
        changed = true
      }
      None =>
        match webp_without_one_attribute(result) {
          Some(next) => {
            result = next
            changed = true
          }
          None => ()
        }
    }
  }
  match xmp_values_for_limits(result, ResourceLimits::default()) {
    Ok(remaining) =>
      if remaining.is_empty() {
        Ok(result)
      } else {
        Err(
          "Could not deduplicate every TC260:AIGC value in a later XMP chunk.",
        )
      }
    Err(message) => Err(message)
  }
}

///|
/// Adds or minimally updates the TC260 label in a WebP `XMP ` chunk.
///
/// All non-XMP chunks are copied byte-for-byte. Without `dedupe`, multiple
/// existing values are rejected. With `dedupe`, only the first labelled XMP
/// chunk retains one value; later chunks retain their non-AIGC XML.
pub fn write_webp_xmp(
  data : Bytes,
  label : AigcLabel,
  dedupe : Bool,
) -> Result[Bytes, String] {
  let (chunks, issues, valid) = webp_scan(data)
  if !valid {
    if issues.length() > 0 {
      return Err(issues[0].message)
    }
    return Err("Invalid WebP RIFF container.")
  }
  let xml_values : Array[String] = []
  let labels_per_chunk : Array[Int32] = []
  let mut total = 0
  let mut target = -1
  for chunk in chunks {
    if chunk.is_xmp {
      match webp_decode_xml(chunk.data) {
        Err(message) => return Err(message)
        Ok(xml) =>
          match xmp_values_for_limits(xml, ResourceLimits::default()) {
            Err(message) => return Err(message)
            Ok(values) => {
              let count = values.length()
              xml_values.push(xml)
              labels_per_chunk.push(count)
              total += count
              if target < 0 && count > 0 {
                target = xml_values.length() - 1
              }
            }
          }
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
  let updated : Array[Bytes] = []
  let mut xmp_index = 0
  for chunk in chunks {
    if chunk.is_xmp {
      if xmp_index == target {
        match update_xmp_label(xml_values[xmp_index], label, dedupe) {
          Err(message) => return Err(message)
          Ok(xml) => updated.push(webp_render_chunk("XMP ", @utf8.encode(xml)))
        }
      } else if dedupe && labels_per_chunk[xmp_index] > 0 {
        match webp_without_aigc_values(xml_values[xmp_index]) {
          Err(message) => return Err(message)
          Ok(xml) => updated.push(webp_render_chunk("XMP ", @utf8.encode(xml)))
        }
      } else {
        updated.push(chunk.raw)
      }
      xmp_index += 1
    }
  }
  if target < 0 {
    let packet = make_xmp_packet(label)
    updated.push(webp_render_chunk("XMP ", @utf8.encode(packet)))
  }
  let output : Array[Byte] = [b'R', b'I', b'F', b'F', 0, 0, 0, 0]
  webp_append(output, b"WEBP")
  xmp_index = 0
  for chunk in chunks {
    if chunk.is_xmp {
      webp_append(output, updated[xmp_index])
      xmp_index += 1
    } else {
      webp_append(output, chunk.raw)
    }
  }
  if target < 0 {
    webp_append(output, updated[updated.length() - 1])
  }
  webp_set_u32le(output, 4, output.length() - 8)
  Ok(Bytes::from_array(output))
}
