///|
fn ns_test_label() -> AigcLabel {
  AigcLabel::new(
    "1", "EXAMPLE-PRODUCER", "example_produce_001", "EXAMPLE-PRODUCER", "example_produce_001",
  )
}

///|
fn ns_test_xmp_with_alias(
  inner_xml : String,
  desc_attrs~ : String = "",
) -> String {
  "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:ns0=\"" +
  tc260_namespace +
  "\"><rdf:Description rdf:about=\"\"" +
  desc_attrs +
  ">" +
  inner_xml +
  "</rdf:Description></rdf:RDF></x:xmpmeta>"
}

///|
fn ns_test_png_with_xml(xml : String) -> Bytes {
  let itxt = b"XML:com.adobe.xmp\x00\x00\x00\x00\x00" + @utf8.encode(xml)
  build_png([
    ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
    ("iTXt", itxt),
    (
      "IDAT", b"\x78\x01\x01\x05\x00\xfa\xff\x00\x00\x00\x00\x00\x00\x05\x00\x01",
    ),
    ("IEND", b""),
  ])
}

///|
test "alias prefix element value is extracted" {
  let inner = label_to_json(ns_test_label())
  let xml = ns_test_xmp_with_alias(
    "<ns0:AIGC>" + xml_escape(inner) + "</ns0:AIGC>",
  )
  let values = xmp_label_values(xml)
  assert_eq(values.length(), 1)
  assert_eq(values[0], inner)
}

///|
test "alias prefix double-quoted attribute value is extracted" {
  let encoded = xml_escape(label_to_json(ns_test_label()))
  let xml = ns_test_xmp_with_alias(
    "",
    desc_attrs=" ns0:AIGC=\"" + encoded + "\"",
  )
  assert_eq(xmp_label_values(xml), [label_to_json(ns_test_label())])
}

///|
test "alias prefix single-quoted attribute value is extracted" {
  let encoded = xml_escape(label_to_json(ns_test_label()))
  let xml = ns_test_xmp_with_alias("", desc_attrs=" ns0:AIGC='" + encoded + "'")
  assert_true(xmp_has_label(xml))
  assert_eq(xmp_label_values(xml).length(), 1)
}

///|
test "alias prefix declared on the element itself resolves" {
  let inner = label_to_json(ns_test_label())
  let xml = "<ns0:AIGC xmlns:ns0=\"" +
    tc260_namespace +
    "\">" +
    xml_escape(inner) +
    "</ns0:AIGC>"
  assert_eq(xmp_label_values(xml), [inner])
}

///|
test "alias prefix declared on rdf:Description resolves its own attribute" {
  let encoded = xml_escape(label_to_json(ns_test_label()))
  let xml = "<rdf:Description xmlns:ns0=\"" +
    tc260_namespace +
    "\" ns0:AIGC=\"" +
    encoded +
    "\"/>"
  assert_eq(xmp_label_values(xml), [label_to_json(ns_test_label())])
}

///|
test "two distinct alias prefixes bound to TC260 URI are both counted" {
  let encoded = xml_escape(label_to_json(ns_test_label()))
  let xml = "<rdf:RDF xmlns:a=\"" +
    tc260_namespace +
    "\" xmlns:b=\"" +
    tc260_namespace +
    "\"><rdf:Description><a:AIGC>" +
    encoded +
    "</a:AIGC><b:AIGC>" +
    encoded +
    "</b:AIGC></rdf:Description></rdf:RDF>"
  assert_eq(xmp_label_values(xml).length(), 2)
}

///|
test "inner scope rebinding prefix to non-TC260 URI shadows outer TC260 binding" {
  let encoded = xml_escape(label_to_json(ns_test_label()))
  let xml = "<rdf:RDF xmlns:ns0=\"" +
    tc260_namespace +
    "\"><rdf:Description xmlns:ns0=\"http://example.com/other\"><ns0:AIGC>" +
    encoded +
    "</ns0:AIGC></rdf:Description></rdf:RDF>"
  assert_eq(xmp_label_values(xml), [])
  assert_false(xmp_has_label(xml))
}

///|
test "inner scope can rebind shadowed prefix back to TC260 URI" {
  let inner = label_to_json(ns_test_label())
  let encoded = xml_escape(inner)
  let xml = "<rdf:RDF xmlns:ns0=\"http://example.com/wrong\"><outer xmlns:ns0=\"" +
    tc260_namespace +
    "\"><ns0:AIGC>" +
    encoded +
    "</ns0:AIGC></outer></rdf:RDF>"
  assert_eq(xmp_label_values(xml), [inner])
}

///|
test "self-closing tag namespace declaration does not leak to later siblings" {
  let inner = label_to_json(ns_test_label())
  let encoded = xml_escape(inner)
  let xml = "<rdf:RDF><meta xmlns:ns0=\"" +
    tc260_namespace +
    "\"/><ns0:AIGC>" +
    encoded +
    "</ns0:AIGC></rdf:RDF>"
  assert_eq(xmp_label_values(xml), [])
}

///|
test "unbound non-TC260 alias prefix is not mistaken for a label" {
  let encoded = xml_escape(label_to_json(ns_test_label()))
  let xml = "<rdf:Description><ns9:AIGC>" +
    encoded +
    "</ns9:AIGC></rdf:Description>"
  assert_eq(xmp_label_values(xml), [])
}

///|
test "bare TC260 prefix remains accepted for legacy fragments" {
  let inner = label_to_json(ns_test_label())
  let xml = "<TC260:AIGC>" + xml_escape(inner) + "</TC260:AIGC>"
  assert_eq(xmp_label_values(xml), [inner])
}

///|
test "default namespace declaration does not apply to unprefixed attributes" {
  let encoded = xml_escape(label_to_json(ns_test_label()))
  let xml = "<rdf:Description xmlns=\"" +
    tc260_namespace +
    "\" AIGC=\"" +
    encoded +
    "\"/>"
  assert_eq(xmp_label_values(xml), [])
}

///|
test "similar local names and xmlns attributes are not AIGC values" {
  let encoded = xml_escape(label_to_json(ns_test_label()))
  let xml = "<rdf:Description xmlns:ns0=\"" +
    tc260_namespace +
    "\" ns0:AIGCExtra=\"" +
    encoded +
    "\" xmlns:AIGC=\"extra\"><ns0:AIGCExtra>bad</ns0:AIGCExtra><ns0:AIGC>good</ns0:AIGC></rdf:Description>"
  assert_eq(xmp_label_values(xml), ["good"])
}

///|
test "self-closing alias AIGC element carries no value" {
  let xml = "<rdf:Description xmlns:ns0=\"" +
    tc260_namespace +
    "\"><ns0:AIGC/></rdf:Description>"
  assert_eq(xmp_label_values(xml), [])
  assert_false(xmp_has_label(xml))
}

///|
test "alias AIGC element inside XML comment is ignored" {
  let encoded = xml_escape(label_to_json(ns_test_label()))
  let xml = "<rdf:RDF xmlns:ns0=\"" +
    tc260_namespace +
    "\"><!-- <ns0:AIGC>" +
    encoded +
    "</ns0:AIGC> --><rdf:Description/></rdf:RDF>"
  assert_eq(xmp_label_values(xml), [])
}

///|
test "update_xmp_label updates alias element in place preserving exact surrounding XML" {
  let xml = ns_test_xmp_with_alias("<ns0:AIGC>old</ns0:AIGC>")
  let updated = ns_test_label()
  let result = match update_xmp_label(xml, updated, false) {
    Ok(value) => value
    Err(message) => fail(message)
  }
  let expected = ns_test_xmp_with_alias(
    "<ns0:AIGC>" + xml_escape(label_to_json(updated)) + "</ns0:AIGC>",
  )
  assert_eq(result, expected)
  assert_false(result.contains("xmlns:TC260="))
  assert_true(result.contains("<ns0:AIGC>"))
}

///|
test "update_xmp_label updates alias attribute in place and keeps other attributes" {
  let xml = "<rdf:RDF xmlns:ns0=\"" +
    tc260_namespace +
    "\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><rdf:Description dc:title=\"keep\" ns0:AIGC='old' TC260:Custom='keep'/></rdf:RDF>"
  let updated = ns_test_label()
  let result = match update_xmp_label(xml, updated, false) {
    Ok(value) => value
    Err(message) => fail(message)
  }
  assert_true(result.contains("dc:title=\"keep\""))
  assert_true(result.contains("TC260:Custom='keep'"))
  assert_eq(xmp_label_values(result), [label_to_json(updated)])
  assert_true(result.contains("ns0:AIGC='"))
}

///|
test "update_xmp_label refuses mixed literal and alias values without dedupe" {
  let inner = label_to_json(ns_test_label())
  let xml = "<rdf:RDF xmlns:TC260=\"" +
    tc260_namespace +
    "\" xmlns:ns0=\"" +
    tc260_namespace +
    "\"><rdf:Description><TC260:AIGC>" +
    inner +
    "</TC260:AIGC><ns0:AIGC>" +
    inner +
    "</ns0:AIGC></rdf:Description></rdf:RDF>"
  assert_true(update_xmp_label(xml, ns_test_label(), false) is Err(_))
}

///|
test "update_xmp_label dedupe merges mixed prefixes into one value and keeps non-AIGC XML" {
  let xml = "<rdf:RDF xmlns:TC260=\"" +
    tc260_namespace +
    "\" xmlns:ns0=\"" +
    tc260_namespace +
    "\"><rdf:Description dc:title=\"keep-title\"><TC260:AIGC>old1</TC260:AIGC><ns0:AIGC>old2</ns0:AIGC><TC260:Custom>keep-custom</TC260:Custom></rdf:Description></rdf:RDF>"
  let updated = ns_test_label()
  let result = match update_xmp_label(xml, updated, true) {
    Ok(value) => value
    Err(message) => fail(message)
  }
  assert_eq(xmp_label_values(result), [label_to_json(updated)])
  assert_true(result.contains("dc:title=\"keep-title\""))
  assert_true(result.contains("TC260:Custom>keep-custom</TC260:Custom>"))
  assert_false(result.contains("<ns0:AIGC>"))
  assert_true(result.contains("<TC260:AIGC>"))
}

///|
test "make_xmp_packet roundtrips seven fields through xmp_label_values and parse_aigc_json" {
  let original = AigcLabel::new(
    "3",
    "example_producer_002",
    "produce/123",
    "example_producer_002",
    "produce/123",
    reserved_code1="r1",
    reserved_code2="r2",
  )
  let values = xmp_label_values(make_xmp_packet(original))
  assert_eq(values.length(), 1)
  let parsed = parse_aigc_json(values[0])
  assert_true(parsed.encoding == XmpInnerJson)
  assert_true(parsed.label == Some(original))
  assert_true(parsed.issues.is_empty())
}

///|
test "alias prefix value count obeys max_values budget" {
  let xml = "<rdf:RDF xmlns:ns0=\"" +
    tc260_namespace +
    "\"><ns0:AIGC>1</ns0:AIGC><ns0:AIGC>2</ns0:AIGC></rdf:RDF>"
  assert_true(xmp_label_values_with_limits(xml, max_values=1) is Err(_))
  assert_eq(xmp_label_values_with_limits(xml, max_values=2) is Ok(_), true)
}

///|
test "alias AIGC interior depth limit is enforced" {
  let xml = "<ns0:AIGC xmlns:ns0=\"" +
    tc260_namespace +
    "\"><a><b><c>deep</c></b></a></ns0:AIGC>"
  assert_true(xmp_label_values_with_limits(xml, max_depth=2) is Err(_))
  assert_eq(xmp_label_values_with_limits(xml, max_depth=5) is Ok(_), true)
}

///|
test "PNG iTXt carrying alias-prefixed XMP is inspected and updated to one label" {
  let xml = ns_test_xmp_with_alias("<ns0:AIGC>old</ns0:AIGC>")
  let png = ns_test_png_with_xml(xml)
  let report = inspect_bytes(png, role=Producer)
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.occurrences[0].profile == Tc260Xmp)
  let written = write_xmp_label(png, ns_test_label(), false, role=Producer)
  guard written is Ok(output) else {
    fail("Expected PNG alias XMP update to succeed")
  }
  let after = inspect_bytes(output, role=Producer)
  assert_eq(after.occurrences.length(), 1)
  assert_true(after.occurrences[0].label == Some(ns_test_label()))
  assert_false(after.has_errors())
  assert_true(after.compliance(role=Producer).pass())
}

///|
test "JPEG APP1 carrying alias-prefixed XMP is inspected and updated to one label" {
  let xml = ns_test_xmp_with_alias("<ns0:AIGC>old</ns0:AIGC>")
  let payload = b"http://ns.adobe.com/xap/1.0/\x00" + @utf8.encode(xml)
  let length = payload.length() + 2
  let app1 : Bytes = Bytes::from_array([
      b'\xff',
      b'\xe1',
      (length >> 8).to_byte(),
      length.to_byte(),
    ]) +
    payload
  let app0 = b"\xff\xe0\x00\x10JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00"
  let sos = b"\xff\xda\x00\x08\x01\x01\x00\x00\x3f\x00"
  let jpeg = b"\xff\xd8" + app0 + app1 + sos + b"\x12\xff\x00\x34" + b"\xff\xd9"
  let report = inspect_bytes(jpeg, role=Producer)
  assert_eq(report.occurrences.length(), 1)
  let written = write_xmp_label(jpeg, ns_test_label(), false, role=Producer)
  guard written is Ok(output) else {
    fail("Expected JPEG alias XMP update to succeed")
  }
  let after = inspect_bytes(output, role=Producer)
  assert_eq(after.occurrences.length(), 1)
  assert_true(after.occurrences[0].label == Some(ns_test_label()))
  assert_true(output.length() > 0 && output[output.length() - 1] == b'\xd9')
}

///|
test "WebP XMP chunk carrying alias-prefixed XMP is inspected and updated" {
  let xml = ns_test_xmp_with_alias("<ns0:AIGC>old</ns0:AIGC>")
  let webp = build_webp_container([("XMP ", @utf8.encode(xml))])
  let report = inspect_bytes(webp, role=Producer)
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.occurrences[0].profile == WebpXmp)
  let written = write_webp_xmp(webp, ns_test_label(), false)
  guard written is Ok(output) else {
    fail("Expected WebP alias XMP update to succeed")
  }
  let after = inspect_bytes(output, role=Producer)
  assert_eq(after.occurrences.length(), 1)
  assert_true(after.occurrences[0].label == Some(ns_test_label()))
}
