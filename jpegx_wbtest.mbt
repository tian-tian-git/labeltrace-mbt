///|
fn jpeg_test_label() -> AigcLabel {
  AigcLabel::new("1", "producer", "id-1", "producer", "id-1")
}

///|
fn jpeg_test_segment(marker : Int32, payload : Bytes) -> Bytes {
  let length = payload.length() + 2
  let output = [
    b'\xff',
    marker.to_byte(),
    (length >> 8).to_byte(),
    length.to_byte(),
  ]
  for byte in payload {
    output.push(byte)
  }
  Bytes::from_array(output)
}

///|
fn jpeg_test_app0() -> Bytes {
  jpeg_test_segment(0xe0, b"JFIF\x00\x01\x02\x00\x00\x01\x00\x01\x00\x00")
}

///|
fn jpeg_test_dqt() -> Bytes {
  jpeg_test_segment(0xdb, b"\x00\x10\x11\x12\x13\x14")
}

///|
fn jpeg_test_sos_and_tail() -> Bytes {
  jpeg_test_segment(0xda, b"\x01\x01\x00\x00\x3f\x00") +
  b"\x11\xff\x00\x22\xff\xd0\x33\xff\xd8\xff\xfe\x00\x05AIGC\xff\xd9"
}

///|
fn build_jpeg_test_fixture(segments : Array[Bytes], tail : Bytes) -> Bytes {
  let mut assembled = b"\xff\xd8"
  for segment in segments {
    assembled = assembled + segment
  }
  assembled + tail
}

///|
fn jpeg_test_xmp_segment(xml : String) -> Bytes {
  jpeg_test_segment(0xe1, jpeg_xmp_identifier + @utf8.encode(xml))
}

///|
fn jpeg_test_com_segment(text : String) -> Bytes {
  jpeg_test_segment(0xfe, @utf8.encode(text))
}

///|
fn jpeg_test_xml(label : AigcLabel, extra : String) -> String {
  "<rdf:RDF xmlns:TC260=\"" +
  tc260_namespace +
  "\"><rdf:Description " +
  extra +
  "><TC260:AIGC>" +
  label_to_json(label) +
  "</TC260:AIGC></rdf:Description></rdf:RDF>"
}

///|
fn jpeg_test_xmp_xmls(data : Bytes) -> Array[String] {
  let result : Array[String] = []
  for segment in scan_jpeg(data).segments {
    if segment.marker == 0xe1 &&
      jpeg_payload_has_prefix(data, segment, jpeg_xmp_identifier) {
      match
        jpeg_decode_utf8(
          data,
          segment.payload_start + jpeg_xmp_identifier.length(),
          segment.payload_end,
        ) {
        Ok(xml) => result.push(xml)
        Err(_) => ()
      }
    }
  }
  result
}

///|
fn jpeg_test_marker_segments(data : Bytes, marker : Int32) -> Array[Bytes] {
  let result : Array[Bytes] = []
  for segment in scan_jpeg(data).segments {
    if segment.marker == marker {
      result.push(data[segment.start:segment.end].to_owned())
    }
  }
  result
}

///|
fn jpeg_test_scan_bytes(data : Bytes) -> Bytes {
  for segment in scan_jpeg(data).segments {
    if segment.marker == 0xda {
      return data[segment.start:].to_owned()
    }
  }
  b""
}

///|
fn jpeg_test_push_u16(
  output : Array[Byte],
  value : Int32,
  little : Bool,
) -> Unit {
  if little {
    output.push(value.to_byte())
    output.push((value >> 8).to_byte())
  } else {
    output.push((value >> 8).to_byte())
    output.push(value.to_byte())
  }
}

///|
fn jpeg_test_push_u32(
  output : Array[Byte],
  value : Int32,
  little : Bool,
) -> Unit {
  if little {
    output.push(value.to_byte())
    output.push((value >> 8).to_byte())
    output.push((value >> 16).to_byte())
    output.push((value >> 24).to_byte())
  } else {
    output.push((value >> 24).to_byte())
    output.push((value >> 16).to_byte())
    output.push((value >> 8).to_byte())
    output.push(value.to_byte())
  }
}

///|
fn jpeg_test_tiff_header(little : Bool) -> Array[Byte] {
  let output : Array[Byte] = []
  if little {
    output.push(b'I')
    output.push(b'I')
  } else {
    output.push(b'M')
    output.push(b'M')
  }
  jpeg_test_push_u16(output, 42, little)
  jpeg_test_push_u32(output, 8, little)
  output
}

///|
fn jpeg_test_push_entry(
  output : Array[Byte],
  tag : Int32,
  field_type : Int32,
  count : Int32,
  value : Int32,
  little : Bool,
) -> Unit {
  jpeg_test_push_u16(output, tag, little)
  jpeg_test_push_u16(output, field_type, little)
  jpeg_test_push_u32(output, count, little)
  jpeg_test_push_u32(output, value, little)
}

///|
fn jpeg_test_direct_exif(comment : Bytes, little : Bool) -> Bytes {
  let output = jpeg_test_tiff_header(little)
  jpeg_test_push_u16(output, 1, little)
  if comment.length() <= 4 {
    jpeg_test_push_u16(output, 0x9286, little)
    jpeg_test_push_u16(output, 7, little)
    jpeg_test_push_u32(output, comment.length(), little)
    for byte in comment {
      output.push(byte)
    }
    for _ in comment.length()..<4 {
      output.push(b'\x00')
    }
  } else {
    jpeg_test_push_entry(output, 0x9286, 7, comment.length(), 26, little)
  }
  jpeg_test_push_u32(output, 0, little)
  for byte in comment {
    output.push(byte)
  }
  Bytes::from_array(output)
}

///|
fn jpeg_test_indirect_exif(comment : Bytes, little : Bool) -> Bytes {
  let output = jpeg_test_tiff_header(little)
  jpeg_test_push_u16(output, 1, little)
  jpeg_test_push_entry(output, 0x8769, 4, 1, 26, little)
  jpeg_test_push_u32(output, 0, little)
  jpeg_test_push_u16(output, 1, little)
  jpeg_test_push_entry(output, 0x9286, 7, comment.length(), 44, little)
  jpeg_test_push_u32(output, 0, little)
  for byte in comment {
    output.push(byte)
  }
  Bytes::from_array(output)
}

///|
fn jpeg_test_ascii_comment(text : String) -> Bytes {
  b"ASCII\x00\x00\x00" + @utf8.encode(text) + b"\x00"
}

///|
fn jpeg_test_unicode_comment(text : String, little : Bool) -> Bytes {
  let output : Array[Byte] = []
  for byte in b"UNICODE\x00" {
    output.push(byte)
  }
  for c in text {
    let code = c.to_int()
    if code <= 0xffff {
      jpeg_test_push_u16(output, code, little)
    } else {
      let supplementary = code - 0x10000
      jpeg_test_push_u16(output, 0xd800 + (supplementary >> 10), little)
      jpeg_test_push_u16(output, 0xdc00 + (supplementary & 0x3ff), little)
    }
  }
  jpeg_test_push_u16(output, 0, little)
  Bytes::from_array(output)
}

///|
fn jpeg_test_outer_json() -> String {
  label_to_json(jpeg_test_label(), outer=true)
}

///|
fn jpeg_test_exif_segment(tiff : Bytes) -> Bytes {
  jpeg_test_segment(0xe1, jpeg_exif_identifier + tiff)
}

///|
test "JPEG rejects a missing SOI signature" {
  let (occurrences, issues) = inspect_jpeg_occurrences(
    b"not jpeg",
    Role::Producer,
  )
  assert_eq(occurrences.length(), 0)
  assert_true(issues.any(issue => issue.message.contains("SOI")))
}

///|
test "JPEG rejects a truncated marker length" {
  let (_, issues) = inspect_jpeg_occurrences(
    b"\xff\xd8\xff\xe1\x00",
    Role::Producer,
  )
  assert_true(issues.any(issue => issue.severity is Severity::Error))
}

///|
test "JPEG rejects a marker segment beyond input bounds" {
  let (_, issues) = inspect_jpeg_occurrences(
    b"\xff\xd8\xff\xe1\x00\x20short",
    Role::Producer,
  )
  assert_true(issues.any(issue => issue.message.contains("bounds")))
}

///|
test "JPEG rejects a marker length below two" {
  let (_, issues) = inspect_jpeg_occurrences(
    b"\xff\xd8\xff\xe1\x00\x01",
    Role::Producer,
  )
  assert_true(issues.any(issue => issue.message.contains("smaller than two")))
}

///|
test "JPEG rejects non-marker bytes before SOS" {
  let (_, issues) = inspect_jpeg_occurrences(
    b"\xff\xd8\x00\xe1\x00\x02",
    Role::Producer,
  )
  assert_true(issues.any(issue => issue.message.contains("expected FF")))
}

///|
test "JPEG handles RST TEM DRI and EOI without treating DRI as standalone" {
  let data = b"\xff\xd8\xff\xd0\xff\x01\xff\xdd\x00\x04\x12\x34\xff\xd9"
  let (_, issues) = inspect_jpeg_occurrences(data, Role::Producer)
  assert_eq(issues.length(), 0)
}

///|
test "JPEG entropy tail containing FF and fake COM bytes stays opaque" {
  let data = build_jpeg_test_fixture([], jpeg_test_sos_and_tail())
  let (occurrences, issues) = inspect_jpeg_occurrences(data, Role::Producer)
  assert_eq(occurrences.length(), 0)
  assert_eq(issues.length(), 0)
}

///|
test "JPEG reads an XMP APP1 occurrence" {
  let data = build_jpeg_test_fixture(
    [jpeg_test_xmp_segment(jpeg_test_xml(jpeg_test_label(), ""))],
    jpeg_test_sos_and_tail(),
  )
  let (occurrences, issues) = inspect_jpeg_occurrences(data, Role::Producer)
  assert_eq(occurrences.length(), 1)
  assert_true(occurrences[0].label == Some(jpeg_test_label()))
  assert_eq(issues.length(), 0)
}

///|
test "JPEG emits one occurrence for every XMP value" {
  let xml = "<rdf:RDF><rdf:Description TC260:AIGC='&quot;first&quot;'/><rdf:Description><TC260:AIGC>&quot;second&quot;</TC260:AIGC></rdf:Description></rdf:RDF>"
  assert_eq(xmp_label_values(xml).length(), 2)
  let data = build_jpeg_test_fixture([jpeg_test_xmp_segment(xml)], b"")
  let (occurrences, issues) = inspect_jpeg_occurrences(data, Role::Producer)
  assert_eq(jpeg_test_xmp_xmls(data).length(), 1)
  assert_eq(occurrences.length(), 2)
  assert_true(issues.any(issue => issue.clause == "GB 45438-2025 6.1c"))
}

///|
test "JPEG reads outer AIGC JSON from COM" {
  let data = build_jpeg_test_fixture(
    [jpeg_test_com_segment(jpeg_test_outer_json())],
    b"",
  )
  let (occurrences, _) = inspect_jpeg_occurrences(data, Role::Producer)
  assert_eq(occurrences.length(), 1)
  assert_true(occurrences[0].profile is Profile::JpegComment)
  assert_true(occurrences[0].encoding is JsonEncoding::GbOuterJson)
}

///|
test "JPEG detects a plain APP2 Label and ContentProducer candidate" {
  let data = build_jpeg_test_fixture(
    [jpeg_test_segment(0xe2, @utf8.encode(label_to_json(jpeg_test_label())))],
    b"",
  )
  let (occurrences, _) = inspect_jpeg_occurrences(data, Role::Producer)
  assert_eq(occurrences.length(), 1)
  assert_true(
    occurrences[0].location.contains("APP2") ||
    occurrences[0].location.contains("APPn"),
  )
}

///|
test "JPEG ignores an unrelated COM comment" {
  let data = build_jpeg_test_fixture(
    [jpeg_test_com_segment("ordinary comment")],
    b"",
  )
  let (occurrences, issues) = inspect_jpeg_occurrences(data, Role::Producer)
  assert_eq(occurrences.length(), 0)
  assert_eq(issues.length(), 0)
}

///|
test "JPEG applies producer role validation to recovered labels" {
  let label = { ..jpeg_test_label(), content_propagator: "other", }
  let data = build_jpeg_test_fixture(
    [jpeg_test_com_segment(label_to_json(label, outer=true))],
    b"",
  )
  let (occurrences, _) = inspect_jpeg_occurrences(data, Role::Producer)
  assert_true(
    occurrences[0].issues.any(issue => issue.location == "ContentPropagator"),
  )
}

///|
test "JPEG write inserts XMP after JFIF APP0 and before APP2 and DQT" {
  let data = build_jpeg_test_fixture(
    [jpeg_test_app0(), jpeg_test_segment(0xe2, b"keep"), jpeg_test_dqt()],
    jpeg_test_sos_and_tail(),
  )
  match write_jpeg_xmp(data, jpeg_test_label(), false) {
    Err(message) => assert_eq(message, "")
    Ok(written) => {
      let markers = scan_jpeg(written).segments.map(segment => segment.marker)
      assert_eq(markers, [0xe0, 0xe1, 0xe2, 0xdb, 0xda])
    }
  }
}

///|
test "JPEG write inserts directly after SOI without JFIF" {
  let data = build_jpeg_test_fixture(
    [jpeg_test_dqt()],
    jpeg_test_sos_and_tail(),
  )
  match write_jpeg_xmp(data, jpeg_test_label(), false) {
    Err(message) => assert_eq(message, "")
    Ok(written) => assert_eq(scan_jpeg(written).segments[0].marker, 0xe1)
  }
}

///|
test "JPEG XMP update preserves dc:title and TC260 custom metadata" {
  let xml = jpeg_test_xml(
    jpeg_test_label(),
    "dc:title=\"Keep title\" TC260:Custom=\"keep-custom\"",
  )
  let data = build_jpeg_test_fixture(
    [jpeg_test_xmp_segment(xml)],
    jpeg_test_sos_and_tail(),
  )
  let new_label = {
    ..jpeg_test_label(),
    produce_id: "new-id",
    propagate_id: "new-id",
  }
  match write_jpeg_xmp(data, new_label, false) {
    Err(message) => assert_eq(message, "")
    Ok(written) => {
      let updated = jpeg_test_xmp_xmls(written)[0]
      assert_true(updated.contains("dc:title=\"Keep title\""))
      assert_true(updated.contains("TC260:Custom=\"keep-custom\""))
      assert_true(updated.contains("new-id"))
    }
  }
}

///|
test "JPEG write preserves APP0 DQT SOS header and entropy bytes exactly" {
  let data = build_jpeg_test_fixture(
    [jpeg_test_app0(), jpeg_test_dqt()],
    jpeg_test_sos_and_tail(),
  )
  match write_jpeg_xmp(data, jpeg_test_label(), false) {
    Err(message) => assert_eq(message, "")
    Ok(written) => {
      assert_eq(
        jpeg_test_marker_segments(written, 0xe0),
        jpeg_test_marker_segments(data, 0xe0),
      )
      assert_eq(
        jpeg_test_marker_segments(written, 0xdb),
        jpeg_test_marker_segments(data, 0xdb),
      )
      assert_eq(jpeg_test_scan_bytes(written), jpeg_test_scan_bytes(data))
      assert_eq(written[:2].to_owned(), b"\xff\xd8")
    }
  }
}

///|
test "JPEG dedupe of double XMP retains later non-AIGC XML" {
  let first = jpeg_test_xmp_segment(
    jpeg_test_xml(jpeg_test_label(), "dc:title=\"First\""),
  )
  let second = jpeg_test_xmp_segment(
    jpeg_test_xml(jpeg_test_label(), "dc:description=\"Second stays\""),
  )
  let data = build_jpeg_test_fixture([first, second], jpeg_test_sos_and_tail())
  match write_jpeg_xmp(data, jpeg_test_label(), true) {
    Err(message) => assert_eq(message, "")
    Ok(written) => {
      let xmls = jpeg_test_xmp_xmls(written)
      assert_eq(xmls.length(), 2)
      assert_true(xmls[1].contains("dc:description=\"Second stays\""))
      assert_eq(xmp_label_values(xmls[1]).length(), 0)
      let (occurrences, _) = inspect_jpeg_occurrences(written, Role::Producer)
      assert_eq(occurrences.length(), 1)
    }
  }
}

///|
test "JPEG dedupe merges double XMP and pure COM into exactly one label" {
  let data = build_jpeg_test_fixture(
    [
      jpeg_test_xmp_segment(jpeg_test_xml(jpeg_test_label(), "")),
      jpeg_test_xmp_segment(
        jpeg_test_xml(jpeg_test_label(), "dc:title=\"Keep\""),
      ),
      jpeg_test_com_segment(jpeg_test_outer_json()),
    ],
    jpeg_test_sos_and_tail(),
  )
  match write_jpeg_xmp(data, jpeg_test_label(), true) {
    Err(message) => assert_eq(message, "")
    Ok(written) => {
      let (occurrences, _) = inspect_jpeg_occurrences(written, Role::Producer)
      assert_eq(occurrences.length(), 1)
      assert_eq(jpeg_test_marker_segments(written, 0xfe).length(), 0)
      assert_true(jpeg_test_xmp_xmls(written)[1].contains("dc:title=\"Keep\""))
    }
  }
}

///|
test "JPEG non-dedupe write rejects double XMP" {
  let data = build_jpeg_test_fixture(
    [
      jpeg_test_xmp_segment(jpeg_test_xml(jpeg_test_label(), "")),
      jpeg_test_xmp_segment(jpeg_test_xml(jpeg_test_label(), "")),
    ],
    b"",
  )
  assert_true(write_jpeg_xmp(data, jpeg_test_label(), false) is Err(_))
}

///|
test "JPEG non-dedupe write rejects a COM cross-carrier conflict" {
  let data = build_jpeg_test_fixture(
    [jpeg_test_com_segment(jpeg_test_outer_json())],
    b"",
  )
  assert_true(write_jpeg_xmp(data, jpeg_test_label(), false) is Err(_))
}

///|
test "JPEG dedupe removes only a pure AIGC COM carrier" {
  let data = build_jpeg_test_fixture(
    [jpeg_test_com_segment(jpeg_test_outer_json()), jpeg_test_dqt()],
    jpeg_test_sos_and_tail(),
  )
  match write_jpeg_xmp(data, jpeg_test_label(), true) {
    Err(message) => assert_eq(message, "")
    Ok(written) => {
      assert_eq(jpeg_test_marker_segments(written, 0xfe).length(), 0)
      assert_eq(jpeg_test_marker_segments(written, 0xdb), [jpeg_test_dqt()])
      let (occurrences, _) = inspect_jpeg_occurrences(written, Role::Producer)
      assert_eq(occurrences.length(), 1)
    }
  }
}

///|
test "JPEG dedupe rejects mixed-content COM instead of deleting comment text" {
  let data = build_jpeg_test_fixture(
    [jpeg_test_com_segment("keep this text " + jpeg_test_outer_json())],
    b"",
  )
  match write_jpeg_xmp(data, jpeg_test_label(), true) {
    Err(message) => assert_true(message.contains("UnsupportedWriteMode"))
    Ok(_) => assert_true(false)
  }
}

///|
test "JPEG EXIF conflict returns UnsupportedWriteMode" {
  let tiff = jpeg_test_direct_exif(
    jpeg_test_ascii_comment(jpeg_test_outer_json()),
    true,
  )
  let data = build_jpeg_test_fixture([jpeg_test_exif_segment(tiff)], b"")
  match write_jpeg_xmp(data, jpeg_test_label(), true) {
    Err(message) => assert_true(message.contains("UnsupportedWriteMode"))
    Ok(_) => assert_true(false)
  }
}

///|
test "EXIF little-endian IFD0 direct ASCII offset comment" {
  let tiff = jpeg_test_direct_exif(
    jpeg_test_ascii_comment(jpeg_test_outer_json()),
    true,
  )
  assert_eq(parse_exif_user_comments(tiff), Ok([jpeg_test_outer_json()]))
}

///|
test "EXIF big-endian IFD0 direct ASCII offset comment" {
  let tiff = jpeg_test_direct_exif(
    jpeg_test_ascii_comment(jpeg_test_outer_json()),
    false,
  )
  assert_eq(parse_exif_user_comments(tiff), Ok([jpeg_test_outer_json()]))
}

///|
test "EXIF little-endian ExifIFDPointer UNICODE comment" {
  let tiff = jpeg_test_indirect_exif(
    jpeg_test_unicode_comment(jpeg_test_outer_json(), true),
    true,
  )
  assert_eq(parse_exif_user_comments(tiff), Ok([jpeg_test_outer_json()]))
}

///|
test "EXIF big-endian ExifIFDPointer UNICODE comment" {
  let tiff = jpeg_test_indirect_exif(
    jpeg_test_unicode_comment(jpeg_test_outer_json(), false),
    false,
  )
  assert_eq(parse_exif_user_comments(tiff), Ok([jpeg_test_outer_json()]))
}

///|
test "EXIF raw UTF-8 outer JSON is returned verbatim" {
  let tiff = jpeg_test_direct_exif(@utf8.encode(jpeg_test_outer_json()), true)
  assert_eq(parse_exif_user_comments(tiff), Ok([jpeg_test_outer_json()]))
}

///|
test "EXIF inline value of at most four bytes is decoded" {
  let tiff = jpeg_test_direct_exif(b"{}\x00\x00", true)
  assert_eq(parse_exif_user_comments(tiff), Ok(["{}"]))
}

///|
test "EXIF UNICODE decodes a surrogate pair using TIFF endian" {
  let text = "{\"AIGC\":\"😀\"}"
  let little = jpeg_test_direct_exif(
    jpeg_test_unicode_comment(text, true),
    true,
  )
  let big = jpeg_test_direct_exif(jpeg_test_unicode_comment(text, false), false)
  assert_eq(parse_exif_user_comments(little), Ok([text]))
  assert_eq(parse_exif_user_comments(big), Ok([text]))
}

///|
test "EXIF rejects a UserComment offset beyond TIFF bounds" {
  let output = jpeg_test_tiff_header(true)
  jpeg_test_push_u16(output, 1, true)
  jpeg_test_push_entry(output, 0x9286, 7, 20, 9999, true)
  jpeg_test_push_u32(output, 0, true)
  assert_true(parse_exif_user_comments(Bytes::from_array(output)) is Err(_))
}

///|
test "EXIF rejects a truncated IFD table" {
  let tiff = b"II*\x00\x08\x00\x00\x00\x02\x00\x86\x92"
  assert_true(parse_exif_user_comments(tiff) is Err(_))
}

///|
test "EXIF rejects an invalid TIFF byte order" {
  assert_true(parse_exif_user_comments(b"ZZ*\x00\x08\x00\x00\x00") is Err(_))
}

///|
test "EXIF rejects an invalid TIFF magic value" {
  assert_true(parse_exif_user_comments(b"II+\x00\x08\x00\x00\x00") is Err(_))
}

///|
test "EXIF pointer cycle terminates without repeating comments" {
  let output = jpeg_test_tiff_header(true)
  jpeg_test_push_u16(output, 1, true)
  jpeg_test_push_entry(output, 0x8769, 4, 1, 8, true)
  jpeg_test_push_u32(output, 0, true)
  assert_eq(parse_exif_user_comments(Bytes::from_array(output)), Ok([]))
}

///|
test "EXIF rejects odd-length UNICODE data" {
  let tiff = jpeg_test_direct_exif(b"UNICODE\x00A", true)
  assert_true(parse_exif_user_comments(tiff) is Err(_))
}

///|
test "JPEG inspection surfaces EXIF UserComment through APP1" {
  let tiff = jpeg_test_direct_exif(
    jpeg_test_ascii_comment(jpeg_test_outer_json()),
    true,
  )
  let data = build_jpeg_test_fixture([jpeg_test_exif_segment(tiff)], b"")
  let (occurrences, issues) = inspect_jpeg_occurrences(data, Role::Producer)
  assert_eq(occurrences.length(), 1)
  assert_true(occurrences[0].profile is Profile::ExifUserComment)
  assert_eq(issues.length(), 0)
}

///|
test "JPEG write rejects an APP1 payload over 65533 bytes" {
  let label = { ..jpeg_test_label(), reserved_code2: "x".repeat(66000), }
  let data = build_jpeg_test_fixture(
    [jpeg_test_app0()],
    jpeg_test_sos_and_tail(),
  )
  match write_jpeg_xmp(data, label, false) {
    Err(message) => assert_true(message.contains("65533"))
    Ok(_) => assert_true(false)
  }
}

///|
test "JPEG write rejects malformed source segments" {
  assert_true(
    write_jpeg_xmp(b"\xff\xd8\xff\xe1\x00\x20bad", jpeg_test_label(), false)
    is Err(_),
  )
}

///|
test "JPEG dedupe removes later AIGC attribute but preserves its siblings" {
  let first = jpeg_test_xmp_segment(jpeg_test_xml(jpeg_test_label(), ""))
  let later_xml = "<rdf:RDF><rdf:Description dc:title=\"Keep\" TC260:AIGC=\"" +
    label_to_json(jpeg_test_label()).replace(old="\"", new="&quot;") +
    "\" xmp:CreatorTool=\"Tool\"/></rdf:RDF>"
  let data = build_jpeg_test_fixture(
    [first, jpeg_test_xmp_segment(later_xml)],
    jpeg_test_sos_and_tail(),
  )
  match write_jpeg_xmp(data, jpeg_test_label(), true) {
    Err(message) => assert_eq(message, "")
    Ok(written) => {
      let later = jpeg_test_xmp_xmls(written)[1]
      assert_eq(xmp_label_values(later).length(), 0)
      assert_true(later.contains("dc:title=\"Keep\""))
      assert_true(later.contains("xmp:CreatorTool=\"Tool\""))
    }
  }
}
