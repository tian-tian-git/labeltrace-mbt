///|
fn webp_test_label() -> AigcLabel {
  AigcLabel::new("1", "producer", "produce-1", "producer", "produce-1")
}

///|
fn webp_test_other_label() -> AigcLabel {
  AigcLabel::new(
    "2", "other-producer", "produce-2", "other-producer", "produce-2",
  )
}

///|
fn webp_test_xml_with_other(label : AigcLabel, title : String) -> String {
  "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:TC260=\"http://www.tc260.org.cn/ns/AIGC/1.0/\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><rdf:Description rdf:about=\"\" dc:title=\"" +
  title +
  "\" TC260:Custom=\"keep\"><TC260:AIGC>" +
  xml_escape(label_to_json(label)) +
  "</TC260:AIGC></rdf:Description></rdf:RDF></x:xmpmeta>"
}

///|
fn webp_test_xmls(data : Bytes) -> Array[String] {
  let result : Array[String] = []
  let (chunks, _, _) = webp_scan(data)
  for chunk in chunks {
    if chunk.is_xmp {
      match webp_decode_xml(chunk.data) {
        Ok(xml) => result.push(xml)
        Err(_) => result.push("<invalid utf8>")
      }
    }
  }
  result
}

///|
test "webp even chunk has exact RIFF length" {
  let data = build_webp_container([("VP8L", b"\x01\x02\x03\x04")])
  assert_eq(data.length(), 24)
  assert_eq(webp_u32le(data, 4), 16L)
}

///|
test "webp odd chunk receives one zero pad" {
  let data = build_webp_container([("ALPH", b"\x01\x02\x03")])
  assert_eq(data.length(), 24)
  assert_eq(data[data.length() - 1], b'\x00')
  assert_eq(webp_u32le(data, 4), 16L)
}

///|
test "webp writes and reads a new XMP label" {
  let source = build_webp_container([("VP8L", b"\x01\x02")])
  guard write_webp_xmp(source, webp_test_label(), false) is Ok(written) else {
    fail("WebP write failed")
  }
  let (occurrences, issues) = inspect_webp_occurrences(written, Producer)
  assert_eq(occurrences.length(), 1)
  assert_true(occurrences[0].label == Some(webp_test_label()))
  assert_eq(issues.length(), 0)
}

///|
test "webp updates the existing value instead of appending another" {
  let source = build_webp_container([
    ("XMP ", @utf8.encode(make_xmp_packet(webp_test_label()))),
  ])
  guard write_webp_xmp(source, webp_test_other_label(), false) is Ok(written) else {
    fail("WebP update failed")
  }
  let (occurrences, _) = inspect_webp_occurrences(written, Producer)
  assert_eq(occurrences.length(), 1)
  assert_true(occurrences[0].label == Some(webp_test_other_label()))
}

///|
test "webp preserves VP8 ALPH EXIF and ICCP bytes" {
  let parts : Array[(String, Bytes)] = [
    ("VP8L", b"\x00\x01\x02"),
    ("ALPH", b"\x03\x04\x05\x06"),
    ("EXIF", b"\x07\x08\x09"),
    ("ICCP", b"\x0a\x0b"),
  ]
  let source = build_webp_container(parts)
  let (before, _, _) = webp_scan(source)
  guard write_webp_xmp(source, webp_test_label(), false) is Ok(written) else {
    fail("WebP write failed")
  }
  let (after, issues, valid) = webp_scan(written)
  assert_true(valid)
  assert_eq(issues.length(), 0)
  assert_eq(after.length(), before.length() + 1)
  for index in 0..<before.length() {
    assert_eq(after[index].raw, before[index].raw)
  }
}

///|
test "webp update preserves other namespaces and TC260 custom fields" {
  let xml = webp_test_xml_with_other(webp_test_label(), "retain-me")
  let source = build_webp_container([("XMP ", @utf8.encode(xml))])
  guard write_webp_xmp(source, webp_test_other_label(), false) is Ok(written) else {
    fail("WebP update failed")
  }
  let updated = webp_test_xmls(written)[0]
  assert_true(updated.find("dc:title=\"retain-me\"") is Some(_))
  assert_true(updated.find("TC260:Custom=\"keep\"") is Some(_))
}

///|
test "webp rejects multiple values without dedupe" {
  let source = build_webp_container([
    ("XMP ", @utf8.encode(make_xmp_packet(webp_test_label()))),
    ("XMP ", @utf8.encode(make_xmp_packet(webp_test_other_label()))),
  ])
  assert_true(write_webp_xmp(source, webp_test_label(), false) is Err(_))
}

///|
test "webp dedupe leaves exactly one value across chunks" {
  let source = build_webp_container([
    ("XMP ", @utf8.encode(make_xmp_packet(webp_test_label()))),
    ("XMP ", @utf8.encode(make_xmp_packet(webp_test_other_label()))),
  ])
  guard write_webp_xmp(source, webp_test_label(), true) is Ok(written) else {
    fail("WebP dedupe failed")
  }
  let (occurrences, issues) = inspect_webp_occurrences(written, Producer)
  assert_eq(occurrences.length(), 1)
  assert_eq(issues.length(), 0)
}

///|
test "webp dedupe preserves other XML in later XMP chunks" {
  let first = webp_test_xml_with_other(webp_test_label(), "first")
  let second = webp_test_xml_with_other(webp_test_other_label(), "second")
  let source = build_webp_container([
    ("XMP ", @utf8.encode(first)),
    ("XMP ", @utf8.encode(second)),
  ])
  guard write_webp_xmp(source, webp_test_label(), true) is Ok(written) else {
    fail("WebP dedupe failed")
  }
  let xmls = webp_test_xmls(written)
  assert_eq(xmls.length(), 2)
  assert_eq(xmp_label_values(xmls[0]).length(), 1)
  assert_eq(xmp_label_values(xmls[1]).length(), 0)
  assert_true(xmls[1].find("dc:title=\"second\"") is Some(_))
  assert_true(xmls[1].find("TC260:Custom=\"keep\"") is Some(_))
}

///|
test "webp chooses an existing later label when first XMP has none" {
  let plain = "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"><rdf:Description rdf:about=\"\" /></rdf:RDF></x:xmpmeta>"
  let source = build_webp_container([
    ("XMP ", @utf8.encode(plain)),
    ("XMP ", @utf8.encode(make_xmp_packet(webp_test_label()))),
  ])
  guard write_webp_xmp(source, webp_test_other_label(), false) is Ok(written) else {
    fail("WebP update failed")
  }
  let (occurrences, _) = inspect_webp_occurrences(written, Producer)
  assert_eq(occurrences.length(), 1)
  assert_true(occurrences[0].label == Some(webp_test_other_label()))
}

///|
test "webp rejects a bad RIFF WEBP signature" {
  let (occurrences, issues) = inspect_webp_occurrences(
    b"NOPE\x04\x00\x00\x00WEBP",
    Producer,
  )
  assert_eq(occurrences.length(), 0)
  assert_true(has_error_severity(issues))
}

///|
test "webp reports RIFF declared beyond input" {
  let source = build_webp_container([("VP8L", b"\x01\x02")])
  let truncated = source[:source.length() - 1].to_owned()
  let (_, issues) = inspect_webp_occurrences(truncated, Producer)
  assert_true(has_error_severity(issues))
  assert_true(write_webp_xmp(truncated, webp_test_label(), false) is Err(_))
}

///|
test "webp reports bytes trailing outside RIFF size" {
  let source = build_webp_container([("VP8L", b"\x01\x02")])
  let extended : Array[Byte] = []
  webp_append(extended, source)
  extended.push(b'\x00')
  let (_, issues) = inspect_webp_occurrences(
    Bytes::from_array(extended),
    Producer,
  )
  assert_true(has_error_severity(issues))
}

///|
test "webp reports an odd chunk without padding" {
  let malformed = Bytes::from_array([
    b'R', b'I', b'F', b'F', 15, 0, 0, 0, b'W', b'E', b'B', b'P', b'A', b'L', b'P',
    b'H', 3, 0, 0, 0, 1, 2, 3,
  ])
  let (_, issues) = inspect_webp_occurrences(malformed, Producer)
  assert_true(has_error_severity(issues))
  assert_true(issues[0].message.find("padding") is Some(_))
}

///|
test "webp FourCC requires the trailing space" {
  let data = build_webp_container([
    ("XMP\u0000", @utf8.encode(make_xmp_packet(webp_test_label()))),
  ])
  let (occurrences, issues) = inspect_webp_occurrences(data, Producer)
  assert_eq(occurrences.length(), 0)
  assert_eq(issues.length(), 0)
}

///|
test "webp validates label values with the requested role" {
  let invalid = AigcLabel::new("9", "producer", "id", "producer", "id")
  let data = build_webp_container([
    ("XMP ", @utf8.encode(make_xmp_packet(invalid))),
  ])
  let (occurrences, _) = inspect_webp_occurrences(data, Producer)
  assert_eq(occurrences.length(), 1)
  assert_true(has_error_severity(occurrences[0].issues))
}

///|
test "webp rejects invalid UTF8 in an XMP chunk" {
  let data = build_webp_container([("XMP ", b"\xff\xfe")])
  let (occurrences, issues) = inspect_webp_occurrences(data, Producer)
  assert_eq(occurrences.length(), 0)
  assert_true(has_error_severity(issues))
}

///|
test "webp copy retains a nonzero original pad byte" {
  let source = build_webp_container([("ALPH", b"\x01\x02\x03")])
  let changed = source.to_fixedarray()
  changed[changed.length() - 1] = b'\x7e'
  let original = Bytes::from_array(changed)
  guard write_webp_xmp(original, webp_test_label(), false) is Ok(written) else {
    fail("WebP write failed")
  }
  let (before, _, _) = webp_scan(original)
  let (after, _, _) = webp_scan(written)
  assert_eq(after[0].raw, before[0].raw)
  assert_eq(after[0].raw[after[0].raw.length() - 1], b'\x7e')
}

///|
test "webp dedupe removes a later attribute value but retains its neighbors" {
  let attribute_xml = "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:TC260=\"http://www.tc260.org.cn/ns/AIGC/1.0/\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><rdf:Description rdf:about=\"\" dc:title=\"attribute-other\" TC260:Custom=\"keep\" TC260:AIGC=\"" +
    xml_escape(label_to_json(webp_test_other_label())) +
    "\" /></rdf:RDF></x:xmpmeta>"
  let source = build_webp_container([
    ("XMP ", @utf8.encode(make_xmp_packet(webp_test_label()))),
    ("XMP ", @utf8.encode(attribute_xml)),
  ])
  guard write_webp_xmp(source, webp_test_label(), true) is Ok(written) else {
    fail("WebP attribute dedupe failed")
  }
  let xmls = webp_test_xmls(written)
  assert_eq(xmp_label_values(xmls[0]).length(), 1)
  assert_eq(xmp_label_values(xmls[1]).length(), 0)
  assert_true(xmls[1].find("dc:title=\"attribute-other\"") is Some(_))
  assert_true(xmls[1].find("TC260:Custom=\"keep\"") is Some(_))
}
