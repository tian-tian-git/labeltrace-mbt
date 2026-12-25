///|
fn xmp_test_label() -> AigcLabel {
  AigcLabel::new("1", "producer", "produce-1", "producer", "produce-1")
}

///|
fn xmp_other_label() -> AigcLabel {
  AigcLabel::new(
    "2",
    "new-producer",
    "new-produce-id",
    "new-propagator",
    "new-propagate-id",
    reserved_code1="reserved-1",
    reserved_code2="reserved-2",
  )
}

///|
fn xmp_update_or_empty(
  xml : String,
  label : AigcLabel,
  dedupe : Bool,
) -> String {
  match update_xmp_label(xml, label, dedupe) {
    Ok(updated) => updated
    Err(_) => ""
  }
}

///|
fn xmp_token_count(text : String, token : String) -> Int32 {
  let mut count = 0
  let mut pos = 0
  while pos + token.length() <= text.length() {
    if xmp_has_at(text, pos, token) {
      count += 1
      pos += token.length()
    } else {
      pos += 1
    }
  }
  count
}

///|
test "XML escape covers all five predefined entities" {
  assert_eq(xml_escape("\"&<>'"), "&quot;&amp;&lt;&gt;&apos;")
}

///|
test "XML unescape covers all five predefined entities" {
  assert_eq(xml_unescape("&quot;&amp;&lt;&gt;&apos;"), "\"&<>'")
}

///|
test "XML unescape preserves unknown and malformed entities" {
  assert_eq(
    xml_unescape("&unknown; &#34; &amp &amp;quot;"),
    "&unknown; &#34; &amp &quot;",
  )
}

///|
test "read inner JSON from an AIGC element" {
  let xml = "<rdf:Description><TC260:AIGC>{&quot;Label&quot;:&quot;1&quot;}</TC260:AIGC></rdf:Description>"
  assert_eq(xmp_label_values(xml), ["{\"Label\":\"1\"}"])
}

///|
test "read AIGC element with attributes on its opening tag" {
  let xml = "<TC260:AIGC xml:lang=\"zh\">{&quot;Label&quot;:&quot;2&quot;}</TC260:AIGC>"
  assert_eq(xmp_label_values(xml), ["{\"Label\":\"2\"}"])
}

///|
test "read double quoted AIGC attribute" {
  let xml = "<rdf:Description TC260:AIGC=\"{&quot;Label&quot;:&quot;1&quot;}\"/>"
  assert_eq(xmp_label_values(xml), ["{\"Label\":\"1\"}"])
}

///|
test "read single quoted AIGC attribute" {
  let xml = "<rdf:Description TC260:AIGC='{&quot;Label&quot;:&quot;3&quot;}'/>"
  assert_eq(xmp_label_values(xml), ["{\"Label\":\"3\"}"])
}

///|
test "tolerate self closing AIGC element" {
  assert_eq(
    xmp_label_values("<rdf:Description><TC260:AIGC/></rdf:Description>"),
    [],
  )
  assert_false(xmp_has_label("<TC260:AIGC />"))
}

///|
test "read values from multiple descriptions in document order" {
  let xml = "<rdf:RDF><rdf:Description TC260:AIGC='&quot;first&quot;'/><rdf:Description><TC260:AIGC>&quot;second&quot;</TC260:AIGC></rdf:Description></rdf:RDF>"
  assert_eq(xmp_label_values(xml), ["\"first\"", "\"second\""])
}

///|
test "ignore other prefixes and longer element names" {
  let xml = "<rdf:Description other:AIGC=\"wrong\" TC260:AIGCExtra=\"wrong\"><other:AIGC>wrong</other:AIGC><TC260:AIGCExtra>wrong</TC260:AIGCExtra><TC260:AIGC>right</TC260:AIGC></rdf:Description>"
  assert_eq(xmp_label_values(xml), ["right"])
}

///|
test "ignore AIGC-like text in comments and CDATA" {
  let xml = "<rdf:RDF><!-- <TC260:AIGC>wrong</TC260:AIGC> --><rdf:Description><![CDATA[<TC260:AIGC>wrong</TC260:AIGC>]]></rdf:Description></rdf:RDF>"
  assert_eq(xmp_label_values(xml), [])
}

///|
test "has label distinguishes present and absent values" {
  assert_true(xmp_has_label("<rdf:Description TC260:AIGC=\"{}\"/>"))
  assert_false(xmp_has_label("<rdf:Description dc:title=\"plain\"/>"))
}

///|
test "generated packet has standard structure and inner JSON" {
  let packet = make_xmp_packet(xmp_test_label())
  assert_true(xmp_token_count(packet, "<x:xmpmeta") == 1)
  assert_true(xmp_token_count(packet, "<rdf:RDF") == 1)
  assert_true(xmp_token_count(packet, "<rdf:Description") == 1)
  assert_true(xmp_token_count(packet, tc260_namespace) == 1)
  let values = xmp_label_values(packet)
  assert_eq(values.length(), 1)
  let parsed = parse_aigc_json(values[0])
  assert_true(parsed.encoding == XmpInnerJson)
  assert_true(parsed.label == Some(xmp_test_label()))
}

///|
test "reader accepts GB outer JSON for compatibility" {
  let outer = label_to_json(xmp_test_label(), outer=true)
  let xml = "<rdf:Description><TC260:AIGC>" +
    xml_escape(outer) +
    "</TC260:AIGC></rdf:Description>"
  let values = xmp_label_values(xml)
  assert_eq(values, [outer])
  let parsed = parse_aigc_json(values[0])
  assert_true(parsed.encoding == GbOuterJson)
  assert_true(parsed.label == Some(xmp_test_label()))
}

///|
test "update preserves element form and parses new inner JSON" {
  let xml = "<rdf:RDF xmlns:TC260=\"" +
    tc260_namespace +
    "\"><rdf:Description><TC260:AIGC>old</TC260:AIGC></rdf:Description></rdf:RDF>"
  let updated = xmp_update_or_empty(xml, xmp_other_label(), false)
  assert_eq(xmp_token_count(updated, "<TC260:AIGC>"), 1)
  assert_false(xmp_token_count(updated, "TC260:AIGC=\"") > 0)
  let values = xmp_label_values(updated)
  assert_eq(values, [label_to_json(xmp_other_label(), outer=false)])
  assert_true(parse_aigc_json(values[0]).label == Some(xmp_other_label()))
}

///|
test "update preserves double quoted attribute form" {
  let xml = "<rdf:RDF xmlns:TC260=\"" +
    tc260_namespace +
    "\"><rdf:Description TC260:AIGC=\"old\" dc:title=\"keep\"/></rdf:RDF>"
  let updated = xmp_update_or_empty(xml, xmp_other_label(), false)
  assert_true(xmp_token_count(updated, "TC260:AIGC=\"{&quot;Label&quot;") == 1)
  assert_eq(xmp_token_count(updated, "<TC260:AIGC>"), 0)
  assert_true(xmp_token_count(updated, "dc:title=\"keep\"") == 1)
}

///|
test "update preserves single quoted attribute form" {
  let xml = "<rdf:RDF xmlns:TC260=\"" +
    tc260_namespace +
    "\"><rdf:Description TC260:AIGC='old'/></rdf:RDF>"
  let updated = xmp_update_or_empty(xml, xmp_other_label(), false)
  assert_true(xmp_token_count(updated, "TC260:AIGC='{&quot;Label&quot;") == 1)
  assert_eq(xmp_label_values(updated), [
    label_to_json(xmp_other_label(), outer=false),
  ])
}

///|
test "multiple values require explicit dedupe" {
  let xml = "<rdf:RDF><rdf:Description TC260:AIGC=\"one\"/><rdf:Description><TC260:AIGC>two</TC260:AIGC></rdf:Description></rdf:RDF>"
  assert_eq(
    update_xmp_label(xml, xmp_other_label(), false),
    Err(
      "Multiple TC260:AIGC values found; set dedupe=true to keep the first value.",
    ),
  )
}

///|
test "dedupe leaves exactly one value and keeps the first form" {
  let xml = "<rdf:RDF><rdf:Description TC260:AIGC=\"one\"/><rdf:Description><TC260:AIGC>two</TC260:AIGC></rdf:Description><rdf:Description><TC260:AIGC>three</TC260:AIGC></rdf:Description></rdf:RDF>"
  let updated = xmp_update_or_empty(xml, xmp_other_label(), true)
  assert_eq(xmp_label_values(updated), [
    label_to_json(xmp_other_label(), outer=false),
  ])
  assert_eq(xmp_token_count(updated, "<TC260:AIGC>"), 0)
  assert_eq(xmp_token_count(updated, "TC260:AIGC=\""), 1)
}

///|
test "dedupe preserves dc title and TC260 custom attributes" {
  let xml = "<rdf:RDF><rdf:Description dc:title=\"Keep title\" TC260:Custom=\"keep-custom\" TC260:AIGC=\"one\"/><rdf:Description dc:title=\"Second title\"><TC260:AIGC>two</TC260:AIGC></rdf:Description></rdf:RDF>"
  let updated = xmp_update_or_empty(xml, xmp_other_label(), true)
  assert_true(xmp_token_count(updated, "dc:title=\"Keep title\"") == 1)
  assert_true(xmp_token_count(updated, "TC260:Custom=\"keep-custom\"") == 1)
  assert_true(xmp_token_count(updated, "dc:title=\"Second title\"") == 1)
  assert_eq(xmp_label_values(updated).length(), 1)
}

///|
test "dedupe preserves unrelated element text" {
  let xml = "<rdf:RDF><rdf:Description><TC260:AIGC>one</TC260:AIGC><dc:description>Unknown text stays</dc:description></rdf:Description><rdf:Description><TC260:AIGC>two</TC260:AIGC><xmp:CreatorTool>Keep Tool</xmp:CreatorTool></rdf:Description></rdf:RDF>"
  let updated = xmp_update_or_empty(xml, xmp_other_label(), true)
  assert_true(
    xmp_token_count(
      updated, "<dc:description>Unknown text stays</dc:description>",
    ) ==
    1,
  )
  assert_true(
    xmp_token_count(updated, "<xmp:CreatorTool>Keep Tool</xmp:CreatorTool>") ==
    1,
  )
  assert_eq(xmp_label_values(updated).length(), 1)
}

///|
test "missing value is added as an attribute to existing description" {
  let xml = "<rdf:RDF xmlns:TC260=\"" +
    tc260_namespace +
    "\"><rdf:Description rdf:about=\"\" dc:title=\"Keep\"><xmp:CreatorTool>Tool</xmp:CreatorTool></rdf:Description></rdf:RDF>"
  let updated = xmp_update_or_empty(xml, xmp_other_label(), false)
  assert_eq(xmp_token_count(updated, "TC260:AIGC=\""), 1)
  assert_eq(xmp_token_count(updated, "<TC260:AIGC>"), 0)
  assert_true(xmp_token_count(updated, "dc:title=\"Keep\"") == 1)
  assert_true(
    xmp_token_count(updated, "<xmp:CreatorTool>Tool</xmp:CreatorTool>") == 1,
  )
}

///|
test "self closing description receives a valid attribute" {
  let xml = "<rdf:RDF xmlns:TC260=\"" +
    tc260_namespace +
    "\"><rdf:Description rdf:about=\"\"/></rdf:RDF>"
  let updated = xmp_update_or_empty(xml, xmp_test_label(), false)
  assert_true(xmp_token_count(updated, "rdf:about=\"\" TC260:AIGC=\"") == 1)
  assert_true(xmp_token_count(updated, "/></rdf:RDF>") == 1)
  assert_eq(xmp_label_values(updated).length(), 1)
}

///|
test "namespace insertion is idempotent" {
  let xml = "<rdf:RDF><rdf:Description rdf:about=\"\"/></rdf:RDF>"
  let once = xmp_update_or_empty(xml, xmp_test_label(), false)
  let twice = xmp_update_or_empty(once, xmp_test_label(), false)
  assert_eq(xmp_token_count(once, "xmlns:TC260="), 1)
  assert_eq(twice, once)
}

///|
test "RDF without description receives one before RDF close" {
  let xml = "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"></rdf:RDF>"
  let updated = xmp_update_or_empty(xml, xmp_test_label(), false)
  assert_true(
    xmp_token_count(updated, "<rdf:Description rdf:about=\"\" TC260:AIGC=\"") ==
    1,
  )
  assert_true(xmp_token_count(updated, "</rdf:Description></rdf:RDF>") == 1)
  assert_eq(xmp_token_count(updated, "xmlns:TC260="), 1)
}

///|
test "empty input generates the standard packet" {
  assert_eq(
    update_xmp_label("", xmp_test_label(), false),
    Ok(make_xmp_packet(xmp_test_label())),
  )
}

///|
test "xmpmeta without RDF receives minimally inserted RDF" {
  let xml = "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><custom:Before>keep</custom:Before></x:xmpmeta>"
  let updated = xmp_update_or_empty(xml, xmp_test_label(), false)
  assert_true(
    xmp_token_count(updated, "<custom:Before>keep</custom:Before>") == 1,
  )
  assert_eq(xmp_token_count(updated, "<rdf:RDF"), 1)
  assert_eq(xmp_label_values(updated), [
    label_to_json(xmp_test_label(), outer=false),
  ])
}

///|
test "unsafe nonempty XML returns error instead of replacement" {
  let xml = "<custom:Document><custom:Data>keep</custom:Data></custom:Document>"
  match update_xmp_label(xml, xmp_test_label(), false) {
    Err(message) =>
      assert_true(xmp_token_count(message, "Cannot safely update XMP") == 1)
    Ok(_) => assert_false(true)
  }
}

///|
test "unknown prefix and suffix remain byte for byte unchanged" {
  let prefix = "<?xpacket begin=\"\"?><x:xmpmeta><rdf:RDF xmlns:TC260=\"" +
    tc260_namespace +
    "\"><rdf:Description><custom:Before>keep</custom:Before><TC260:AIGC>"
  let suffix = "</TC260:AIGC><custom:After>also keep</custom:After></rdf:Description></rdf:RDF></x:xmpmeta><?xpacket end=\"w\"?>"
  let updated = xmp_update_or_empty(
    prefix + "old" + suffix,
    xmp_other_label(),
    false,
  )
  let encoded = xml_escape(label_to_json(xmp_other_label(), outer=false))
  assert_eq(updated, prefix + encoded + suffix)
}

///|
test "unicode and XML-sensitive JSON values round trip" {
  let label = AigcLabel::new(
    "1",
    "生产者<&",
    "id-\"1\"",
    "生产者<&",
    "id-\"1\"",
    reserved_code1="single'quote",
  )
  let packet = make_xmp_packet(label)
  let values = xmp_label_values(packet)
  assert_eq(values, [label_to_json(label, outer=false)])
  assert_true(parse_aigc_json(values[0]).label == Some(label))
}

///|
test "malformed unclosed tags do not panic or fabricate values" {
  let malformed = "<rdf:RDF><rdf:Description TC260:AIGC=\"unterminated"
  assert_eq(xmp_label_values(malformed), [])
  assert_false(xmp_has_label(malformed))
  assert_true(update_xmp_label(malformed, xmp_test_label(), false) is Err(_))
}

///|
test "unclosed AIGC element is ignored safely" {
  let xml = "<rdf:RDF><rdf:Description><TC260:AIGC>{&quot;Label&quot;:&quot;1&quot;}</rdf:Description></rdf:RDF>"
  assert_eq(xmp_label_values(xml), [])
}
