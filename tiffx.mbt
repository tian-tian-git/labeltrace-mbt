///|
let tiffx_type_byte : Int32 = 1

///|
let tiffx_type_long : Int32 = 4

///|
let tiffx_type_ifd : Int32 = 13

///|
let tiffx_tag_sub_ifds : Int32 = 330

///|
let tiffx_tag_exif_ifd : Int32 = 0x8769

///|
let tiffx_tag_xmp : Int32 = 700

///|
let tiffx_max_depth : Int32 = 16

///|
let tiffx_max_sub_ifds : Int32 = 1024

///|
let tiffx_max_ifds : Int32 = 4096

///|
fn tiffx_issue(
  severity : Severity,
  message : String,
  location : String,
) -> Issue {
  { severity, clause: "TIFF XMP tag 700", message, location, }
}

///|
pub fn tiff_has_magic(data : Bytes) -> Bool {
  if data.length() < 4 {
    return false
  }
  if data[0] == b'I' && data[1] == b'I' {
    data[2] == b'\x2a' && data[3] == b'\x00'
  } else if data[0] == b'M' && data[1] == b'M' {
    data[2] == b'\x00' && data[3] == b'\x2a'
  } else {
    false
  }
}

///|
pub fn tiff_source_has_extension(source : String) -> Bool {
  let lower = source.to_lower()
  lower.has_suffix(".tif") || lower.has_suffix(".tiff")
}

///|
fn tiffx_u16(data : Bytes, offset : Int32, little : Bool) -> Int32? {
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
fn tiffx_u32(data : Bytes, offset : Int32, little : Bool) -> Int64? {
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
fn tiffx_seen_offset(seen : Array[Int64], offset : Int64) -> Bool {
  for value in seen {
    if value == offset {
      return true
    }
  }
  false
}

///|
fn tiffx_enqueue(
  queue : Array[(Int64, Int32)],
  seen : Array[Int64],
  offset : Int64,
  depth : Int32,
  max_depth~ : Int32 = tiffx_max_depth,
  max_ifds~ : Int32 = tiffx_max_ifds,
) -> Result[Unit, String] {
  if offset == 0L || tiffx_seen_offset(seen, offset) {
    return Ok(())
  }
  if depth > max_depth {
    return Err(
      "TIFF IFD traversal exceeded maximum SubIFD depth of " +
      max_depth.to_string() +
      ".",
    )
  }
  if seen.length() >= max_ifds {
    return Err(
      "TIFF IFD traversal exceeded maximum IFD count of " +
      max_ifds.to_string() +
      ".",
    )
  }
  seen.push(offset)
  queue.push((offset, depth))
  Ok(())
}

///|
fn tiffx_child_ifd_offsets(
  data : Bytes,
  entry : Int32,
  field_type : Int32,
  count : Int64,
  little : Bool,
) -> Result[Array[Int64], String] {
  let offsets : Array[Int64] = []
  if count == 0L {
    return Ok(offsets)
  }
  if field_type != tiffx_type_long && field_type != tiffx_type_ifd {
    return Err("TIFF SubIFD pointer tag must use LONG (4) or IFD (13) type.")
  }
  if count < 0L || count > tiffx_max_sub_ifds.to_int64() {
    return Err("TIFF SubIFD pointer count exceeds the traversal limit.")
  }
  let byte_count = count * 4L
  let start64 = if byte_count <= 4L {
    entry.to_int64() + 8L
  } else {
    match tiffx_u32(data, entry + 8, little) {
      Some(value) => value
      None => return Err("Truncated TIFF SubIFD offset array pointer.")
    }
  }
  let end64 = start64 + byte_count
  if start64 < 0L || end64 < start64 || end64 > data.length().to_int64() {
    return Err("TIFF SubIFD offset array exceeds the input bounds.")
  }
  let start = start64.to_int()
  for index in 0..<count.to_int() {
    match tiffx_u32(data, start + index * 4, little) {
      Some(value) => offsets.push(value)
      None => return Err("Truncated TIFF SubIFD offset value.")
    }
  }
  Ok(offsets)
}

///|
fn tiffx_xmp_entry_bytes(
  data : Bytes,
  entry : Int32,
  field_type : Int32,
  count : Int64,
  little : Bool,
) -> Result[Bytes, String] {
  if field_type != tiffx_type_byte {
    return Err("TIFF XMP tag 700 must use type BYTE (1).")
  }
  let start64 = if count <= 4L {
    entry.to_int64() + 8L
  } else {
    match tiffx_u32(data, entry + 8, little) {
      Some(value) => value
      None => return Err("Truncated TIFF XMP value offset.")
    }
  }
  let end64 = start64 + count
  if count < 0L ||
    start64 < 0L ||
    end64 < start64 ||
    end64 > data.length().to_int64() {
    return Err("TIFF XMP value exceeds the input bounds.")
  }
  let mut end = end64.to_int()
  let start = start64.to_int()
  while end > start && data[end - 1] == b'\x00' {
    end -= 1
  }
  Ok(data[start:end].to_owned())
}

///|
fn tiffx_scan_xmp(
  data : Bytes,
  max_depth~ : Int32 = tiffx_max_depth,
  max_ifds~ : Int32 = tiffx_max_ifds,
) -> (Array[(Bytes, String)], Array[Issue]) {
  let packets : Array[(Bytes, String)] = []
  let issues : Array[Issue] = []
  if data.length() < 8 {
    issues.push(tiffx_issue(Error, "Truncated TIFF header.", "TIFF header"))
    return (packets, issues)
  }
  let little = if data[0] == b'I' && data[1] == b'I' {
    true
  } else if data[0] == b'M' && data[1] == b'M' {
    false
  } else {
    issues.push(
      tiffx_issue(
        Error,
        "Invalid TIFF byte-order signature; expected II or MM.",
        "TIFF byte order",
      ),
    )
    return (packets, issues)
  }
  match tiffx_u16(data, 2, little) {
    Some(42) => ()
    _ => {
      issues.push(
        tiffx_issue(
          Error,
          "Invalid TIFF magic value; expected 42 (BigTIFF is unsupported).",
          "TIFF magic",
        ),
      )
      return (packets, issues)
    }
  }
  let first_ifd = match tiffx_u32(data, 4, little) {
    Some(value) => value
    None => {
      issues.push(
        tiffx_issue(Error, "Truncated TIFF IFD0 offset.", "TIFF IFD0 offset"),
      )
      return (packets, issues)
    }
  }
  if first_ifd == 0L {
    return (packets, issues)
  }
  let queue : Array[(Int64, Int32)] = []
  let seen : Array[Int64] = []
  match tiffx_enqueue(queue, seen, first_ifd, 0, max_depth~, max_ifds~) {
    Err(message) => {
      issues.push(tiffx_issue(Error, message, "TIFF IFD0"))
      return (packets, issues)
    }
    Ok(_) => ()
  }
  let mut queue_index = 0
  while queue_index < queue.length() {
    let current = queue[queue_index]
    queue_index += 1
    let ifd64 = current.0
    let depth = current.1
    if ifd64 < 0L || ifd64 + 6L > data.length().to_int64() {
      issues.push(
        tiffx_issue(
          Error,
          "TIFF IFD offset exceeds the input bounds: " + ifd64.to_string() + ".",
          "TIFF IFD pointer",
        ),
      )
      continue
    }
    let ifd_offset = ifd64.to_int()
    let entry_count = match tiffx_u16(data, ifd_offset, little) {
      Some(value) => value
      None => continue
    }
    let next_pointer_offset64 = ifd64 + 2L + entry_count.to_int64() * 12L
    let table_end64 = next_pointer_offset64 + 4L
    if next_pointer_offset64 > data.length().to_int64() ||
      table_end64 > data.length().to_int64() {
      issues.push(
        tiffx_issue(
          Error,
          "Truncated TIFF IFD entry table.",
          "TIFF IFD at byte " + ifd_offset.to_string(),
        ),
      )
      continue
    }
    let next_pointer_offset = next_pointer_offset64.to_int()
    for index in 0..<entry_count {
      let entry = ifd_offset + 2 + index * 12
      let tag = match tiffx_u16(data, entry, little) {
        Some(value) => value
        None => continue
      }
      let field_type = match tiffx_u16(data, entry + 2, little) {
        Some(value) => value
        None => continue
      }
      let count = match tiffx_u32(data, entry + 4, little) {
        Some(value) => value
        None => continue
      }
      let entry_location = "TIFF IFD at byte " +
        ifd_offset.to_string() +
        ", entry " +
        (index + 1).to_string()
      if tag == tiffx_tag_xmp {
        match tiffx_xmp_entry_bytes(data, entry, field_type, count, little) {
          Ok(bytes) => packets.push((bytes, entry_location))
          Err(message) =>
            issues.push(tiffx_issue(Error, message, entry_location))
        }
      } else if tag == tiffx_tag_sub_ifds || tag == tiffx_tag_exif_ifd {
        match tiffx_child_ifd_offsets(data, entry, field_type, count, little) {
          Ok(children) =>
            for child in children {
              match
                tiffx_enqueue(
                  queue,
                  seen,
                  child,
                  depth + 1,
                  max_depth~,
                  max_ifds~,
                ) {
                Ok(_) => ()
                Err(message) =>
                  issues.push(tiffx_issue(Error, message, entry_location))
              }
            }
          Err(message) =>
            issues.push(tiffx_issue(Error, message, entry_location))
        }
      }
    }
    let next_ifd = match tiffx_u32(data, next_pointer_offset, little) {
      Some(value) => value
      None => 0L
    }
    match tiffx_enqueue(queue, seen, next_ifd, depth, max_depth~, max_ifds~) {
      Ok(_) => ()
      Err(message) =>
        issues.push(
          tiffx_issue(
            Error,
            message,
            "Next IFD pointer at byte " + next_pointer_offset.to_string(),
          ),
        )
    }
  }
  (packets, issues)
}

///|
/// Extracts raw XMP packets from tag 700 (type BYTE) across IFD0, linked IFDs,
/// SubIFDs (tag 330), and ExifIFD pointers, with bounded cycle-safe traversal.
/// If any visited IFD structure is malformed, returns the first error.
pub fn extract_tiff_xmp(data : Bytes) -> Result[Array[Bytes], String] {
  let (found, issues) = tiffx_scan_xmp(data)
  if !issues.is_empty() {
    return Err(issues[0].message)
  }
  let packets : Array[Bytes] = []
  for item in found {
    packets.push(item.0)
  }
  Ok(packets)
}

///|
fn tiffx_occurrence(
  json : String,
  location : String,
  role : Role,
) -> LabelOccurrence {
  let parsed = parse_aigc_json(json)
  let issues = parsed.issues.copy()
  if parsed.label is Some(label) {
    for issue in validate_aigc_label(label, role) {
      issues.push(issue)
    }
  }
  {
    profile: TiffXmp,
    location,
    encoding: parsed.encoding,
    label: parsed.label,
    issues,
    needs_decompression: false,
  }
}

///|
fn tiffx_decode_xml(data : Bytes) -> Result[String, String] {
  try @utf8.decode(data) catch {
    _ => Err("TIFF XMP packet is not valid UTF-8.")
  } noraise {
    text => Ok(text)
  }
}

///|
/// Inspects all TC260 AIGC values in TIFF/DNG XMP tag 700 packets.
pub fn inspect_tiff_occurrences(
  data : Bytes,
  role : Role,
  limits~ : ResourceLimits = ResourceLimits::default(),
) -> (Array[LabelOccurrence], Array[Issue]) {
  let occurrences : Array[LabelOccurrence] = []
  let (packets, issues) = tiffx_scan_xmp(
    data,
    max_depth=min_int32(tiffx_max_depth, limits.max_container_depth),
    max_ifds=min_int32(tiffx_max_ifds, limits.max_container_items),
  )
  for index in 0..<packets.length() {
    let location = packets[index].1 + ", XMP packet " + (index + 1).to_string()
    let xml = match tiffx_decode_xml(packets[index].0) {
      Ok(value) => value
      Err(message) => {
        issues.push(tiffx_issue(Error, message, location))
        continue
      }
    }
    match xmp_values_for_limits(xml, limits) {
      Err(message) =>
        issues.push(tiffx_issue(Error, "XMP limit: " + message, location))
      Ok(values) =>
        for value_index in 0..<values.length() {
          occurrences.push(
            tiffx_occurrence(
              values[value_index],
              location + ", TC260 value " + (value_index + 1).to_string(),
              role,
            ),
          )
        }
    }
  }
  (occurrences, issues)
}
