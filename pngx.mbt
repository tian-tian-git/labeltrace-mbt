///|
/// One PNG chunk, including its source offset and CRC verification result.
#derive(Eq)
pub(all) struct PngChunk {
  /// The four-character chunk type, such as `IHDR`, `iTXt`, or `IEND`.
  chunk_type : String
  /// The chunk data, excluding its length, type, and CRC fields.
  data : Bytes
  /// The byte offset of the chunk length field in the original PNG.
  offset : Int32
  /// Whether the stored checksum matches the IEEE CRC-32 of type and data.
  crc_valid : Bool
}

///|
priv struct PngItxt {
  keyword : String
  compression_flag : Int32
  compression_method : Int32
  language_tag : String
  translated_keyword : String
  text : Bytes
  text_start : Int32
}

///|
priv struct PngXmpCarrier {
  chunk_index : Int32
  compressed : Bool
  xml : String
  values : Array[String]
  text_start : Int32
}

///|
fn png_issue(
  severity : Severity,
  clause : String,
  message : String,
  location : String,
) -> Issue {
  { severity, clause, message, location, }
}

///|
fn png_latin1(data : BytesView) -> String {
  let output = StringBuilder(capacity=data.length())
  for byte in data {
    match byte.to_int().to_char() {
      Some(c) => output.write_char(c)
      None => ()
    }
  }
  output.to_string()
}

///|
fn png_utf8(data : Bytes) -> Result[String, String] {
  Ok(@utf8.decode(data)) catch {
    _ => Err("Invalid UTF-8 text in PNG iTXt chunk.")
  }
}

///|
fn png_read_be32(data : Bytes, offset : Int32) -> UInt32 {
  (data[offset].to_uint() << 24) |
  (data[offset + 1].to_uint() << 16) |
  (data[offset + 2].to_uint() << 8) |
  data[offset + 3].to_uint()
}

///|
fn png_push_be32(output : Array[Byte], value : UInt32) -> Unit {
  output.push((value >> 24).to_byte())
  output.push((value >> 16).to_byte())
  output.push((value >> 8).to_byte())
  output.push(value.to_byte())
}

///|
/// Returns the eight-byte PNG file signature.
pub fn png_signature() -> Bytes {
  b"\x89PNG\x0d\x0a\x1a\x0a"
}

///|
/// Builds one PNG chunk and calculates its IEEE CRC-32 checksum.
///
/// The supplied type should contain exactly four ASCII characters, as required
/// by PNG. The returned bytes include length, type, data, and checksum fields.
pub fn make_png_chunk(chunk_type : String, data : Bytes) -> Bytes {
  let output : Array[Byte] = []
  png_push_be32(output, data.length().reinterpret_as_uint())
  let type_bytes = @utf8.encode(chunk_type)
  for byte in type_bytes {
    output.push(byte)
  }
  for byte in data {
    output.push(byte)
  }
  png_push_be32(output, crc32(type_bytes + data))
  Bytes::from_array(output)
}

///|
/// Builds a complete PNG byte stream from chunk type/data pairs.
///
/// This low-level constructor adds the PNG signature and preserves the supplied
/// chunk order. It does not add or validate required PNG image chunks.
pub fn build_png(chunks : Array[(String, Bytes)]) -> Bytes {
  let mut output = png_signature()
  for chunk in chunks {
    output = output + make_png_chunk(chunk.0, chunk.1)
  }
  output
}

///|
/// Parses a complete PNG with strict length, boundary, and IEND checks.
///
/// Every chunk CRC is verified independently and reported through `crc_valid`;
/// a bad CRC does not discard the chunk. `IEND` must be empty and must be the
/// final chunk, with no trailing bytes. Structural failures return `Err`.
pub fn parse_png(
  data : Bytes,
  max_chunks~ : Int32 = 65536,
) -> Result[Array[PngChunk], String] {
  if data.length() < png_signature().length() || data[:8] != png_signature()[:] {
    return Err("Invalid or truncated PNG signature.")
  }
  let chunks : Array[PngChunk] = []
  let mut offset = 8
  let mut found_iend = false
  while offset < data.length() {
    if chunks.length() >= max_chunks {
      return Err(
        "PNG chunk count exceeds configured limit of " +
        max_chunks.to_string() +
        ".",
      )
    }
    if data.length() - offset < 12 {
      return Err(
        "Truncated PNG chunk header at offset " + offset.to_string() + ".",
      )
    }
    let declared = png_read_be32(data, offset)
    let available = data.length() - offset - 12
    if declared > available.reinterpret_as_uint() {
      return Err(
        "PNG chunk length exceeds the remaining file at offset " +
        offset.to_string() +
        ".",
      )
    }
    let length = declared.reinterpret_as_int()
    let data_start = offset + 8
    let data_end = data_start + length
    let chunk_end = data_end + 4
    let chunk_type = png_latin1(data[offset + 4:data_start])
    let chunk_data = data[data_start:data_end].to_owned()
    let expected_crc = png_read_be32(data, data_end)
    let actual_crc = crc32(data[offset + 4:data_end].to_owned())
    chunks.push({
      chunk_type,
      data: chunk_data,
      offset,
      crc_valid: expected_crc == actual_crc,
    })
    if chunk_type == "IEND" {
      if length != 0 {
        return Err("PNG IEND chunk must have zero length.")
      }
      if chunk_end != data.length() {
        return Err("PNG IEND must be the final chunk with no trailing bytes.")
      }
      found_iend = true
      offset = chunk_end
      break
    }
    offset = chunk_end
  }
  if !found_iend {
    return Err("PNG is missing its final IEND chunk.")
  }
  Ok(chunks)
}

///|
fn png_find_zero(data : Bytes, start : Int32) -> Int32? {
  let mut pos = start
  while pos < data.length() {
    if data[pos] == 0 {
      return Some(pos)
    }
    pos += 1
  }
  None
}

///|
fn png_parse_itxt(data : Bytes) -> Result[PngItxt, String] {
  match png_find_zero(data, 0) {
    None => Err("iTXt keyword is not null-terminated.")
    Some(keyword_end) => {
      if keyword_end + 2 >= data.length() {
        return Err("iTXt chunk is missing compression fields.")
      }
      let compression_flag = data[keyword_end + 1].to_int()
      let compression_method = data[keyword_end + 2].to_int()
      match png_find_zero(data, keyword_end + 3) {
        None => Err("iTXt language tag is not null-terminated.")
        Some(language_end) =>
          match png_find_zero(data, language_end + 1) {
            None => Err("iTXt translated keyword is not null-terminated.")
            Some(translated_end) => {
              let text_start = translated_end + 1
              let translated_keyword = match
                png_utf8(data[language_end + 1:translated_end].to_owned()) {
                Ok(value) => value
                Err(message) => return Err(message)
              }
              Ok({
                keyword: png_latin1(data[:keyword_end]),
                compression_flag,
                compression_method,
                language_tag: png_latin1(data[keyword_end + 3:language_end]),
                translated_keyword,
                text: data[text_start:].to_owned(),
                text_start,
              })
            }
          }
      }
    }
  }
}

///|
fn png_text_keyword(data : Bytes) -> (String, Bytes)? {
  match png_find_zero(data, 0) {
    Some(end) => Some((png_latin1(data[:end]), data[end + 1:].to_owned()))
    None => None
  }
}

///|
fn png_is_xmp_keyword(keyword : String) -> Bool {
  keyword == "XML:com.adobe.xmp" || keyword.contains("XMP")
}

///|
fn png_location(chunk : PngChunk, detail : String) -> String {
  "PNG " +
  chunk.chunk_type +
  "[" +
  detail +
  "] at byte " +
  chunk.offset.to_string()
}

///|
fn png_occurrence(
  profile : Profile,
  location : String,
  value : String,
  role : Role,
  needs_decompression : Bool,
) -> LabelOccurrence {
  let parsed = parse_aigc_json(value)
  let issues = parsed.issues
  match parsed.label {
    Some(label) =>
      for issue in validate_aigc_label(label, role) {
        issues.push(issue)
      }
    None => ()
  }
  {
    profile,
    location,
    encoding: parsed.encoding,
    label: parsed.label,
    issues,
    needs_decompression,
  }
}

///|
fn png_compressed_failure(
  chunk : PngChunk,
  keyword : String,
  message : String,
) -> LabelOccurrence {
  let location = png_location(chunk, keyword)
  {
    profile: Tc260Xmp,
    location,
    encoding: XmpInnerJson,
    label: None,
    issues: [
      png_issue(
        Error,
        "TC260-PG-20259A 6",
        "Cannot decompress XMP iTXt text: " + message,
        location,
      ),
      png_issue(
        Info,
        "TC260-PG-20259A 6",
        "This XMP carrier needs decompression before label presence can be determined.",
        location,
      ),
    ],
    needs_decompression: true,
  }
}

///|
/// Inspects PNG `tEXt` and `iTXt` carriers for AIGC implicit labels.
///
/// `AIGC` is matched exactly; lowercase `aigc` is accepted with a warning.
/// Uncompressed and zlib-compressed XMP are supported. Every TC260 value becomes
/// a separate occurrence, and each parsed label is validated for the given role.
/// CRC failures and malformed candidate carriers are returned as file issues.
pub fn inspect_png_occurrences(
  data : Bytes,
  role : Role,
  limits~ : ResourceLimits = ResourceLimits::default(),
) -> (Array[LabelOccurrence], Array[Issue]) {
  let occurrences : Array[LabelOccurrence] = []
  let issues : Array[Issue] = []
  let chunks = match parse_png(data, max_chunks=limits.max_container_items) {
    Ok(chunks) => chunks
    Err(message) => {
      let clause = if message.contains("exceeds configured limit") {
        "LabelTrace resource limits"
      } else {
        "PNG specification"
      }
      issues.push(png_issue(Error, clause, message, "PNG"))
      return (occurrences, issues)
    }
  }
  for chunk in chunks {
    if !chunk.crc_valid {
      issues.push(
        png_issue(
          Error,
          "PNG specification 5.5",
          "Chunk CRC-32 mismatch; metadata from this chunk is not trustworthy.",
          png_location(chunk, chunk.chunk_type),
        ),
      )
    }
    if chunk.chunk_type == "tEXt" {
      match png_text_keyword(chunk.data) {
        Some((keyword, text)) if keyword == "AIGC" || keyword == "aigc" => {
          let occurrence = png_occurrence(
            PngTextKeyword,
            png_location(chunk, keyword),
            png_latin1(text[:]),
            role,
            false,
          )
          if keyword == "aigc" {
            occurrence.issues.push(
              png_issue(
                Warning,
                "GB 45438-2025 Annex E b)",
                "Lowercase aigc is accepted for compatibility, but the standard keyword is AIGC.",
                png_location(chunk, keyword),
              ),
            )
          }
          occurrences.push(occurrence)
        }
        _ => ()
      }
    } else if chunk.chunk_type == "iTXt" {
      match png_parse_itxt(chunk.data) {
        Err(message) =>
          if chunk.data.find(b"XMP") is Some(_) {
            issues.push(
              png_issue(
                Error,
                "PNG specification 11.3.4.3",
                message,
                png_location(chunk, "XMP"),
              ),
            )
          }
        Ok(itxt) => {
          if !png_is_xmp_keyword(itxt.keyword) {
            // Language/translated keyword are parsed for PngItxt callers; XMP selection uses keyword.
            ignore((itxt.language_tag, itxt.translated_keyword))
            continue
          }
          let location = png_location(chunk, itxt.keyword)
          if itxt.compression_flag != 0 && itxt.compression_flag != 1 {
            issues.push(
              png_issue(
                Error,
                "PNG specification 11.3.4.3",
                "iTXt compression flag must be 0 or 1.",
                location,
              ),
            )
            continue
          }
          if itxt.compression_method != 0 {
            issues.push(
              png_issue(
                Error,
                "PNG specification 11.3.4.3",
                "iTXt compression method must be 0 (zlib DEFLATE).",
                location,
              ),
            )
            continue
          }
          let decoded = if itxt.compression_flag == 1 {
            match
              zlib_decompress(itxt.text, max_output=limits.max_inflate_output) {
              Ok(bytes) => bytes
              Err(message) => {
                occurrences.push(
                  png_compressed_failure(chunk, itxt.keyword, message),
                )
                continue
              }
            }
          } else {
            itxt.text
          }
          match png_utf8(decoded) {
            Err(message) =>
              issues.push(
                png_issue(
                  Error,
                  "PNG specification 11.3.4.3",
                  message,
                  location,
                ),
              )
            Ok(xml) => {
              if !xml.contains(tc260_namespace) {
                continue
              }
              match xmp_values_for_limits(xml, limits) {
                Err(message) =>
                  issues.push(
                    png_issue(
                      Error,
                      "LabelTrace resource limits",
                      message,
                      location,
                    ),
                  )
                Ok(values) =>
                  for value in values {
                    occurrences.push(
                      png_occurrence(
                        Tc260Xmp,
                        location,
                        value,
                        role,
                        itxt.compression_flag == 1,
                      ),
                    )
                  }
              }
            }
          }
        }
      }
    }
  }
  (occurrences, issues)
}

///|
fn png_read_xmp_carrier(
  chunk : PngChunk,
  chunk_index : Int32,
) -> Result[PngXmpCarrier?, String] {
  if chunk.chunk_type != "iTXt" {
    return Ok(None)
  }
  match png_parse_itxt(chunk.data) {
    Err(message) =>
      if chunk.data.find(b"XMP") is Some(_) {
        Err("Cannot safely update malformed XMP iTXt: " + message)
      } else {
        Ok(None)
      }
    Ok(itxt) => {
      if !png_is_xmp_keyword(itxt.keyword) {
        return Ok(None)
      }
      if (itxt.compression_flag != 0 && itxt.compression_flag != 1) ||
        itxt.compression_method != 0 {
        return Err(
          "Cannot safely update XMP iTXt with invalid compression fields at byte " +
          chunk.offset.to_string() +
          ".",
        )
      }
      let decoded = if itxt.compression_flag == 1 {
        match zlib_decompress(itxt.text) {
          Ok(bytes) => bytes
          Err(message) =>
            return Err(
              "Cannot safely inspect compressed XMP at byte " +
              chunk.offset.to_string() +
              ": " +
              message,
            )
        }
      } else {
        itxt.text
      }
      match png_utf8(decoded) {
        Err(message) => Err(message)
        Ok(xml) =>
          match xmp_values_for_limits(xml, ResourceLimits::default()) {
            Err(message) => Err(message)
            Ok(values) =>
              Ok(
                Some({
                  chunk_index,
                  compressed: itxt.compression_flag == 1,
                  xml,
                  values,
                  text_start: itxt.text_start,
                }),
              )
          }
      }
    }
  }
}

///|
fn png_xml_has_at(xml : String, start : Int32, token : String) -> Bool {
  if start < 0 || start + token.length() > xml.length() {
    return false
  }
  for i in 0..<token.length() {
    if xml.unsafe_get(start + i) != token.unsafe_get(i) {
      return false
    }
  }
  true
}

///|
fn png_xml_find(xml : String, token : String, from : Int32) -> Int32? {
  let mut pos = from
  while pos + token.length() <= xml.length() {
    if png_xml_has_at(xml, pos, token) {
      return Some(pos)
    }
    pos += 1
  }
  None
}

///|
fn png_xml_space(unit : UInt16) -> Bool {
  match unit {
    ' ' | '\t' | '\r' | '\n' => true
    _ => false
  }
}

///|
fn png_xml_tag_end(xml : String, from : Int32) -> Int32? {
  let mut pos = from
  let mut quote : UInt16 = 0
  while pos < xml.length() {
    let unit = xml.unsafe_get(pos)
    if quote == 0 {
      if unit == '"' || unit == '\'' {
        quote = unit
      } else if unit == '>' {
        return Some(pos)
      }
    } else if unit == quote {
      quote = 0
    }
    pos += 1
  }
  None
}

///|
fn png_remove_one_xmp_value(xml : String) -> String? {
  let token = "TC260:AIGC"
  let mut pos = 0
  while pos < xml.length() {
    if png_xml_has_at(xml, pos, "<!--") {
      match png_xml_find(xml, "-->", pos + 4) {
        Some(end) => {
          pos = end + 3
          continue
        }
        None => return None
      }
    }
    if png_xml_has_at(xml, pos, "<![CDATA[") {
      match png_xml_find(xml, "]]>", pos + 9) {
        Some(end) => {
          pos = end + 3
          continue
        }
        None => return None
      }
    }
    if png_xml_has_at(xml, pos, "<" + token) {
      let after_name = pos + token.length() + 1
      if after_name < xml.length() &&
        (
          png_xml_space(xml.unsafe_get(after_name)) ||
          xml.unsafe_get(after_name) == '>' ||
          xml.unsafe_get(after_name) == '/'
        ) {
        match png_xml_tag_end(xml, after_name) {
          None => return None
          Some(open_end) => {
            if xml.unsafe_get(open_end - 1) == '/' {
              return Some(
                xml[0:pos].to_owned() +
                xml[open_end + 1:xml.length()].to_owned(),
              )
            }
            match png_xml_find(xml, "</" + token + ">", open_end + 1) {
              None => return None
              Some(close) => {
                let close_end = close + token.length() + 3
                return Some(
                  xml[0:pos].to_owned() + xml[close_end:xml.length()].to_owned(),
                )
              }
            }
          }
        }
      }
    }
    if png_xml_has_at(xml, pos, token) &&
      pos > 0 &&
      png_xml_space(xml.unsafe_get(pos - 1)) {
      let after_name = pos + token.length()
      let mut cursor = after_name
      while cursor < xml.length() && png_xml_space(xml.unsafe_get(cursor)) {
        cursor += 1
      }
      if cursor < xml.length() && xml.unsafe_get(cursor) == '=' {
        cursor += 1
        while cursor < xml.length() && png_xml_space(xml.unsafe_get(cursor)) {
          cursor += 1
        }
        if cursor < xml.length() &&
          (xml.unsafe_get(cursor) == '"' || xml.unsafe_get(cursor) == '\'') {
          let quote = xml.unsafe_get(cursor)
          let value_start = cursor + 1
          cursor = value_start
          while cursor < xml.length() && xml.unsafe_get(cursor) != quote {
            cursor += 1
          }
          if cursor < xml.length() {
            return Some(
              xml[0:pos - 1].to_owned() +
              xml[cursor + 1:xml.length()].to_owned(),
            )
          }
        }
      }
    }
    pos += 1
  }
  None
}

///|
fn png_remove_all_xmp_values(xml : String) -> Result[String, String] {
  let mut result = xml
  while !xmp_label_values(result).is_empty() {
    match png_remove_one_xmp_value(result) {
      Some(next) => result = next
      None =>
        return Err(
          "Cannot safely remove a duplicate TC260:AIGC value while preserving other XMP.",
        )
    }
  }
  Ok(result)
}

///|
fn png_replacement(
  replacements : Array[(Int32, Bytes)],
  index : Int32,
) -> Bytes? {
  for replacement in replacements {
    if replacement.0 == index {
      return Some(replacement.1)
    }
  }
  None
}

///|
fn png_contains_index(indices : Array[Int32], index : Int32) -> Bool {
  for candidate in indices {
    if candidate == index {
      return true
    }
  }
  false
}

///|
fn png_new_itxt(xml : String) -> Bytes {
  make_png_chunk(
    "iTXt",
    b"XML:com.adobe.xmp\x00\x00\x00\x00\x00" + @utf8.encode(xml),
  )
}

///|
fn png_updated_itxt(
  chunk : PngChunk,
  text_start : Int32,
  xml : String,
) -> Bytes {
  make_png_chunk("iTXt", chunk.data[:text_start].to_owned() + @utf8.encode(xml))
}

///|
/// Adds or updates one TC260 XMP label without changing unrelated PNG bytes.
///
/// The first existing uncompressed XMP value is preferred. Otherwise the first
/// uncompressed XMP packet without a value is updated, or a new uncompressed
/// UTF-8 `XML:com.adobe.xmp` iTXt chunk is inserted after all IDAT chunks and
/// immediately before IEND. Only modified or inserted chunk CRCs are recalculated.
/// Conflicting `tEXt AIGC` or additional XMP values require `dedupe=true`.
/// Deduplication removes only duplicate AIGC carriers or TC260 values and keeps
/// all other XML. Compressed XMP conflicts return an explicit error because this
/// module does not silently recompress or discard them.
pub fn write_png_xmp(
  data : Bytes,
  label : AigcLabel,
  dedupe : Bool,
) -> Result[Bytes, String] {
  let chunks = match parse_png(data) {
    Ok(chunks) => chunks
    Err(message) => return Err(message)
  }
  let text_indices : Array[Int32] = []
  let carriers : Array[PngXmpCarrier] = []
  for i in 0..<chunks.length() {
    let chunk = chunks[i]
    if chunk.chunk_type == "tEXt" {
      match png_text_keyword(chunk.data) {
        Some((keyword, _)) if keyword == "AIGC" || keyword == "aigc" =>
          text_indices.push(i)
        _ => ()
      }
    } else if chunk.chunk_type == "iTXt" {
      match png_read_xmp_carrier(chunk, i) {
        Err(message) => return Err(message)
        Ok(Some(carrier)) => carriers.push(carrier)
        Ok(None) => ()
      }
    }
  }
  if !dedupe && !text_indices.is_empty() {
    return Err(
      "PNG contains a tEXt AIGC label; set dedupe=true to consolidate it into one XMP label.",
    )
  }
  for carrier in carriers {
    if carrier.compressed && !carrier.values.is_empty() {
      return Err(
        "Compressed XMP contains a conflicting AIGC value and cannot be safely updated; use an uncompressed XMP source.",
      )
    }
  }
  let mut primary = -1
  for i in 0..<carriers.length() {
    let carrier = carriers[i]
    if !carrier.compressed && !carrier.values.is_empty() {
      if primary < 0 {
        primary = i
      } else if !dedupe {
        return Err(
          "PNG contains multiple XMP AIGC values; set dedupe=true to keep exactly one.",
        )
      }
    }
  }
  if primary >= 0 && carriers[primary].values.length() > 1 && !dedupe {
    return Err(
      "The primary XMP packet contains multiple AIGC values; set dedupe=true to consolidate them.",
    )
  }
  if primary < 0 {
    for i in 0..<carriers.length() {
      if !carriers[i].compressed {
        primary = i
        break
      }
    }
  }
  let replacements : Array[(Int32, Bytes)] = []
  if primary >= 0 {
    let carrier = carriers[primary]
    match update_xmp_label(carrier.xml, label, dedupe) {
      Err(message) => return Err(message)
      Ok(updated) => {
        if xmp_label_values(updated).length() != 1 {
          return Err("XMP update did not produce exactly one TC260:AIGC value.")
        }
        replacements.push(
          (
            carrier.chunk_index,
            png_updated_itxt(
              chunks[carrier.chunk_index],
              carrier.text_start,
              updated,
            ),
          ),
        )
      }
    }
    if dedupe {
      for i in 0..<carriers.length() {
        let carrier = carriers[i]
        if i != primary && !carrier.compressed && !carrier.values.is_empty() {
          match png_remove_all_xmp_values(carrier.xml) {
            Err(message) => return Err(message)
            Ok(updated) =>
              replacements.push(
                (
                  carrier.chunk_index,
                  png_updated_itxt(
                    chunks[carrier.chunk_index],
                    carrier.text_start,
                    updated,
                  ),
                ),
              )
          }
        }
      }
    }
  }
  let removed : Array[Int32] = []
  if dedupe {
    for index in text_indices {
      removed.push(index)
    }
  }
  let inserted_xml = if primary < 0 { make_xmp_packet(label) } else { "" }
  let mut output = png_signature()
  for i in 0..<chunks.length() {
    let chunk = chunks[i]
    if chunk.chunk_type == "IEND" && primary < 0 {
      output = output + png_new_itxt(inserted_xml)
    }
    if png_contains_index(removed, i) {
      continue
    }
    match png_replacement(replacements, i) {
      Some(replacement) => output = output + replacement
      None => {
        let end = chunk.offset + chunk.data.length() + 12
        output = output + data[chunk.offset:end].to_owned()
      }
    }
  }
  let (occurrences, final_issues) = inspect_png_occurrences(output, Producer)
  if occurrences.length() != 1 {
    return Err(
      "PNG write safety check failed: expected exactly one AIGC occurrence, found " +
      occurrences.length().to_string() +
      ".",
    )
  }
  for issue in final_issues {
    if issue.severity is Error &&
      (
        issue.message.contains("Cannot decompress XMP") ||
        issue.clause == "LabelTrace resource limits"
      ) {
      return Err("PNG write safety check failed: " + issue.message)
    }
  }
  Ok(output)
}

///|
/// Returns a valid 1x1 RGBA PNG with IHDR, IDAT, and IEND chunks.
///
/// The transparent scanline uses a fixed zlib stored-block vector, so the demo
/// image does not depend on a DEFLATE compressor.
pub fn minimal_png() -> Bytes {
  build_png([
    ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
    (
      "IDAT", b"\x78\x01\x01\x05\x00\xfa\xff\x00\x00\x00\x00\x00\x00\x05\x00\x01",
    ),
    ("IEND", b""),
  ])
}
