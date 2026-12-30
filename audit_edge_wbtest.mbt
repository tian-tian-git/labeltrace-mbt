// Additional boundary and robustness tests for the December official audit.

///|
fn audit_bytes_of_hex_len(length : Int32) -> Bytes {
  let out : Array[Byte] = []
  for _ in 0..<length {
    out.push(b'a')
  }
  Bytes::from_array(out)
}

///|
test "audit sha256 padding boundaries around 55 56 and 64 bytes" {
  assert_eq(
    sha256_hex(audit_bytes_of_hex_len(55)),
    "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318",
  )
  assert_eq(
    sha256_hex(audit_bytes_of_hex_len(56)),
    "b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a",
  )
  assert_eq(
    sha256_hex(audit_bytes_of_hex_len(63)),
    "7d3e74a05d7db15bce4ad9ec0658ea98e3f06eeecf16b4c6fff2da457ddc2f34",
  )
  assert_eq(
    sha256_hex(audit_bytes_of_hex_len(64)),
    "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb",
  )
}

///|
test "audit sha256 padding boundaries around 65 119 120 and 128 bytes" {
  assert_eq(
    sha256_hex(audit_bytes_of_hex_len(65)),
    "635361c48bb9eab14198e76ea8ab7f1a41685d6ad62aa9146d301d4f17eb0ae0",
  )
  assert_eq(
    sha256_hex(audit_bytes_of_hex_len(119)),
    "31eba51c313a5c08226adf18d4a359cfdfd8d2e816b13f4af952f7ea6584dcfb",
  )
  assert_eq(
    sha256_hex(audit_bytes_of_hex_len(120)),
    "2f3d335432c70b580af0e8e1b3674a7c020d683aa5f73aaaedfdc55af904c21c",
  )
  assert_eq(
    sha256_hex(audit_bytes_of_hex_len(128)),
    "6836cf13bac400e9105071cd6af47084dfacad4e5e302c94bfed24e013afb73e",
  )
}

///|
test "audit sha256 FIPS million-a vector and full binary byte range" {
  let million : Array[Byte] = Array::make(1000000, b'a')
  assert_eq(
    sha256_hex(Bytes::from_array(million)),
    "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0",
  )
  let all_bytes : Array[Byte] = []
  for i in 0..<256 {
    all_bytes.push(i.to_byte())
  }
  assert_eq(
    sha256_hex(Bytes::from_array(all_bytes)),
    "40aff2e9d2d8922e47afd4648e6967497158785fbd1da870e7110266bf944880",
  )
}

///|
test "audit empty input inspect produces valid JSON SARIF and HTML" {
  let report = inspect_bytes(b"", source="empty.png")
  assert_eq(report.file_size, 0)
  assert_eq(report.occurrences.length(), 0)
  assert_true(parse_json(report_to_json(report)) is Ok(_))
  assert_true(parse_json(report_to_sarif(report)) is Ok(_))
  let html = report_to_compliance_html(report, file_hash=sha256_hex(b""))
  assert_true(html.contains("default-src 'none'"))
}

///|
test "audit partial container magic prefixes never panic or break serializers" {
  let prefixes = [
    b"\x89", b"\x89PN", b"\x89PNG\r\n\x1a", b"\xff\xd8", b"\xff\xd8\xff\xe1\x00",
    b"RIFF", b"RIFF\x04\x00\x00\x00WE", b"GIF", b"GIF89a", b"II*", b"MM\x00*",
  ]
  for bytes in prefixes {
    let report = inspect_bytes(bytes, source="partial.bin")
    assert_eq(report.file_size, bytes.length())
    assert_true(parse_json(report_to_json(report)) is Ok(_))
    assert_true(parse_json(report_to_sarif(report)) is Ok(_))
  }
}

///|
test "audit partial magic writers never panic or emit unreadable labelled files" {
  let label = AigcLabel::new("1", "P", "ID1", "P", "ID1")
  let prefixes = [
    b"", b"\x89PNG", b"\xff\xd8\xff", b"RIFF\x00\x00\x00\x00", b"GIF89a", b"II*\x00\xff\xff\xff\xff",
  ]
  for bytes in prefixes {
    match write_xmp_label(bytes, label, false) {
      Ok(written) => {
        let report = inspect_bytes(written)
        assert_eq(report.occurrences.length(), 1)
      }
      Err(error) => assert_false(write_error_message(error).is_empty())
    }
  }
}

///|
test "audit parse_aigc_json over-deep nesting fails gracefully without stack overflow" {
  let builder = StringBuilder()
  builder.write_string("{\"AIGC\":")
  for _ in 0..<600 {
    builder.write_string("[")
  }
  builder.write_string("1")
  for _ in 0..<600 {
    builder.write_string("]")
  }
  builder.write_string("}")
  let result = parse_aigc_json(builder.to_string())
  assert_true(result.label is None)
  assert_true(has_error_severity(result.issues))
}

///|
test "audit parse_aigc_json nested AIGC wrapper inside array at depth 64" {
  let label = AigcLabel::new("1", "P", "ID64", "P", "ID64")
  let inner = label_to_json(label, outer=true)
  let builder = StringBuilder()
  for _ in 0..<64 {
    builder.write_string("{\"nested\":[")
  }
  builder.write_string(inner)
  for _ in 0..<64 {
    builder.write_string("]}")
  }
  let result = parse_aigc_json(builder.to_string())
  assert_true(result.label == Some(label))
  assert_true(result.encoding is GbOuterJson)
}

///|
test "audit parse_aigc_json non-string and null seven fields report errors safely" {
  let result = parse_aigc_json(
    "{\"Label\":null,\"ContentProducer\":42,\"ProduceID\":[\"x\"],\"ContentPropagator\":{},\"PropagateID\":true}",
  )
  assert_true(has_error_severity(result.issues))
}

///|
test "audit zlib_decompress rejects empty one-byte and header-only streams" {
  assert_true(zlib_decompress(b"") is Err(_))
  assert_true(zlib_decompress(b"\x78") is Err(_))
  assert_true(zlib_decompress(b"\x78\x9c") is Err(_))
}

///|
test "audit extract_tiff_xmp rejects BigTIFF and out-of-bounds IFD offsets" {
  let bigtiff = b"II+\x00\x08\x00\x00\x00\x10\x00\x00\x00\x00\x00\x00\x00"
  assert_true(extract_tiff_xmp(bigtiff) is Err(_))
  let oob_ifd = b"II*\x00\xff\xff\xff\x7f"
  assert_true(extract_tiff_xmp(oob_ifd) is Err(_))
}

///|
test "audit parse_exif_user_comments rejects bad byte order and bad magic" {
  assert_true(parse_exif_user_comments(b"ZZ*\x00\x08\x00\x00\x00") is Err(_))
  assert_true(parse_exif_user_comments(b"II+\x00\x08\x00\x00\x00") is Err(_))
  assert_true(parse_exif_user_comments(b"MM") is Err(_))
}

///|
test "audit update_xmp_label preserves shadowed non-TC260 inner alias attribute" {
  let inner_json = "{\"Label\":\"1\",\"ContentProducer\":\"OLD\",\"ProduceID\":\"OLD\",\"ContentPropagator\":\"OLD\",\"PropagateID\":\"OLD\"}"
  let inner_attr = xml_escape(inner_json)
  let xml = "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\" xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:tc=\"http://www.tc260.org.cn/ns/AIGC/1.0/\"><rdf:RDF><rdf:Description tc:AIGC=\"" +
    inner_attr +
    "\"><rdf:Description xmlns:tc=\"http://example.com/other\" tc:AIGC=\"keep-me\"/></rdf:Description></rdf:RDF></x:xmpmeta>"
  let next_label = AigcLabel::new("1", "NEW", "N1", "NEW", "N1")
  guard update_xmp_label(xml, next_label, false) is Ok(updated) else {
    fail("expected namespace-aware update to succeed")
  }
  assert_true(updated.contains("tc:AIGC=\"keep-me\""))
  assert_true(updated.contains("xmlns:tc=\"http://example.com/other\""))
  assert_eq(xmp_label_values(updated).length(), 1)
  assert_true(
    parse_aigc_json(xmp_label_values(updated)[0]).label == Some(next_label),
  )
}

///|
test "audit oversized 10000-char identifier roundtrips through JSON and XMP" {
  let builder = StringBuilder()
  for _ in 0..<10000 {
    builder.write_string("a")
  }
  let long_id = builder.to_string()
  let label = AigcLabel::new(
    "1", "producer_001", long_id, "producer_001", long_id,
  )
  let parsed = parse_aigc_json(label_to_json(label, outer=true))
  assert_true(parsed.label == Some(label))
  assert_false(has_error_severity(parsed.issues))
  guard write_xmp_label(minimal_png(), label, false, role=Role::Producer)
    is Ok(written) else {
    fail("expected oversized-but-legal identifier PNG write to succeed")
  }
  let report = inspect_bytes(written, role=Role::Producer)
  assert_eq(report.occurrences.length(), 1)
  guard report.occurrences[0].label is Some(found) else {
    fail("expected recovered label")
  }
  assert_eq(found.produce_id.length(), 10000)
}

///|
test "audit role roundtrip propagator label fails producer equality but passes propagator" {
  let label = AigcLabel::new("1", "ORIGIN_P", "PID_1", "FORWARD_G", "GID_2")
  guard write_xmp_label(minimal_png(), label, false, role=Role::Propagator)
    is Ok(written) else {
    fail("propagator role write should accept distinct propagator fields")
  }
  let producer_report = inspect_bytes(written, role=Role::Producer)
  assert_false(producer_report.compliance(role=Role::Producer).pass())
  let propagator_report = inspect_bytes(written, role=Role::Propagator)
  assert_true(propagator_report.compliance(role=Role::Propagator).pass())
}

///|
test "audit csv_escape_field handles leading quotes unicode and bare spaces exactly" {
  assert_eq(csv_escape_field("\"quoted\""), "\"\"\"quoted\"\"\"")
  assert_eq(csv_escape_field("中文,值"), "\"中文,值\"")
  assert_eq(csv_escape_field(" plain value "), " plain value ")
  assert_eq(csv_escape_field("line1\r\nline2"), "\"line1\r\nline2\"")
}

///|
test "audit scan_reports_to_json handles empty report list as valid array" {
  assert_eq(scan_reports_to_json([]), "[]")
  assert_true(parse_json(scan_reports_to_json([])) is Ok(_))
}

///|
test "audit update_xmp_label on empty XML synthesizes valid packet and rejects broken markup" {
  let label = AigcLabel::new("2", "P", "ID", "P", "ID")
  guard update_xmp_label("", label, false) is Ok(packet) else {
    fail("empty XML should synthesize a fresh XMP packet")
  }
  assert_eq(xmp_label_values(packet).length(), 1)
  assert_true(update_xmp_label("<x:xmpmeta><unclosed", label, false) is Err(_))
}

///|
test "audit xmp_label_values_with_limits enforces exact max_values boundary" {
  let xml = make_xmp_packet(AigcLabel::new("1", "P", "ID", "P", "ID"))
  match xmp_label_values_with_limits(xml, max_values=1) {
    Ok(values) => assert_eq(values.length(), 1)
    Err(message) => fail("unexpected limit error: " + message)
  }
  assert_true(xmp_label_values_with_limits(xml, max_values=0) is Err(_))
}

///|
test "audit sniff_container_format and detect_file_format never return empty names" {
  assert_eq(sniff_container_format(minimal_png()), "png")
  let samples = [b"PNG", b"ÿØÿ", b"GIF87a", b"", b" "]
  for bytes in samples {
    assert_false(sniff_container_format(bytes).is_empty())
    assert_false(detect_file_format(bytes).is_empty())
  }
}
