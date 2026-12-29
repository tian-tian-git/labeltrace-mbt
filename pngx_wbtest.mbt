///|
fn pngtest_label() -> AigcLabel {
  AigcLabel::new(
    "2",
    "producer-code",
    "produce-7",
    "propagator-code",
    "propagate-9",
    reserved_code1="reserved-one",
    reserved_code2="reserved-two",
  )
}

///|
fn pngtest_producer_label() -> AigcLabel {
  AigcLabel::new("1", "producer", "produce-1", "producer", "produce-1")
}

///|
fn pngtest_ihdr() -> Bytes {
  b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"
}

///|
fn pngtest_idat() -> Bytes {
  b"\x78\x01\x01\x05\x00\xfa\xff\x00\x00\x00\x00\x00\x00\x05\x00\x01"
}

///|
fn pngtest_png(extra : Array[(String, Bytes)]) -> Bytes {
  let chunks : Array[(String, Bytes)] = [
    ("IHDR", pngtest_ihdr()),
    ("IDAT", pngtest_idat()),
  ]
  for chunk in extra {
    chunks.push(chunk)
  }
  chunks.push(("IEND", b""))
  build_png(chunks)
}

///|
fn pngtest_text(keyword : String, value : String) -> Bytes {
  @utf8.encode(keyword) + b"\x00" + @utf8.encode(value)
}

///|
fn pngtest_itxt(
  keyword : String,
  flag : Int32,
  compression_method : Int32,
  language : String,
  translated : String,
  text : Bytes,
) -> Bytes {
  @utf8.encode(keyword) +
  b"\x00" +
  Bytes::from_array([flag.to_byte(), compression_method.to_byte()]) +
  @utf8.encode(language) +
  b"\x00" +
  @utf8.encode(translated) +
  b"\x00" +
  text
}

///|
fn pngtest_xmp(value : String) -> String {
  "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:TC260=\"" +
  tc260_namespace +
  "\"><rdf:Description rdf:about=\"\"><TC260:AIGC>" +
  xml_escape(value) +
  "</TC260:AIGC><TC260:Other>preserve</TC260:Other></rdf:Description></rdf:RDF></x:xmpmeta>"
}

///|
fn pngtest_titled_xmp(value : String) -> String {
  "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\" xmlns:TC260=\"" +
  tc260_namespace +
  "\"><rdf:Description rdf:about=\"\" dc:title=\"Keep this title\"><TC260:AIGC>" +
  xml_escape(value) +
  "</TC260:AIGC><TC260:Custom>keep-custom</TC260:Custom></rdf:Description></rdf:RDF></x:xmpmeta>"
}

///|
fn pngtest_xmp_without_label() -> String {
  "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><rdf:Description rdf:about=\"\" dc:title=\"Untouched title\"></rdf:Description></rdf:RDF></x:xmpmeta>"
}

///|
fn pngtest_two_value_xmp() -> String {
  let first = xml_escape(label_to_json(pngtest_producer_label()))
  let second = xml_escape(label_to_json(pngtest_label()))
  "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\" xmlns:TC260=\"" +
  tc260_namespace +
  "\"><rdf:Description><TC260:AIGC>" +
  first +
  "</TC260:AIGC></rdf:Description><rdf:Description dc:title=\"Second title\"><TC260:AIGC>" +
  second +
  "</TC260:AIGC></rdf:Description></rdf:RDF></x:xmpmeta>"
}

///|
fn pngtest_stored_zlib(data : Bytes) -> Bytes {
  let length = data.length()
  let complement = length ^ 0xffff
  let output : Array[Byte] = [0x78, 0x01, 0x01]
  output.push(length.to_byte())
  output.push((length >> 8).to_byte())
  output.push(complement.to_byte())
  output.push((complement >> 8).to_byte())
  for byte in data {
    output.push(byte)
  }
  let checksum = adler32(data)
  output.push((checksum >> 24).to_byte())
  output.push((checksum >> 16).to_byte())
  output.push((checksum >> 8).to_byte())
  output.push(checksum.to_byte())
  Bytes::from_array(output)
}

///|
fn[T : Eq] pngtest_assert_eq(actual : T, expected : T) -> Unit {
  if actual != expected {
    abort("PNG test values are not equal")
  }
}

///|
fn pngtest_chunks(data : Bytes) -> Array[PngChunk] {
  match parse_png(data) {
    Ok(chunks) => chunks
    Err(message) => abort(message)
  }
}

///|
fn pngtest_written(data : Bytes, dedupe : Bool) -> Bytes {
  match write_png_xmp(data, pngtest_label(), dedupe) {
    Ok(bytes) => bytes
    Err(message) => abort(message)
  }
}

///|
fn pngtest_has_severity(issues : Array[Issue], severity : Severity) -> Bool {
  for issue in issues {
    if issue.severity == severity {
      return true
    }
  }
  false
}

///|
fn pngtest_raw_chunk(data : Bytes, index : Int32) -> Bytes {
  let chunk = pngtest_chunks(data)[index]
  data[chunk.offset:chunk.offset + chunk.data.length() + 12].to_owned()
}

///|
fn pngtest_xml_from_chunk(chunk : PngChunk) -> String {
  match png_parse_itxt(chunk.data) {
    Ok(itxt) =>
      match png_utf8(itxt.text) {
        Ok(xml) => xml
        Err(message) => abort(message)
      }
    Err(message) => abort(message)
  }
}

///|
test "PNG signature is the exact eight byte vector" {
  pngtest_assert_eq(png_signature(), b"\x89PNG\x0d\x0a\x1a\x0a")
}

///|
test "CRC32 matches the 123456789 standard vector" {
  pngtest_assert_eq(crc32(b"123456789"), 0xCBF43926U)
}

///|
test "IEND chunk has its standard CRC" {
  pngtest_assert_eq(
    make_png_chunk("IEND", b""),
    b"\x00\x00\x00\x00IEND\xae\x42\x60\x82",
  )
}

///|
test "minimal PNG parses with three valid CRCs" {
  let chunks = pngtest_chunks(minimal_png())
  pngtest_assert_eq(chunks.length(), 3)
  pngtest_assert_eq(chunks[0].chunk_type, "IHDR")
  pngtest_assert_eq(chunks[1].chunk_type, "IDAT")
  pngtest_assert_eq(chunks[2].chunk_type, "IEND")
  for chunk in chunks {
    assert_true(chunk.crc_valid)
  }
}

///|
test "parser rejects a bad signature" {
  assert_true(parse_png(b"not a png") is Err(_))
}

///|
test "parser rejects a truncated IEND checksum" {
  let source = minimal_png()
  assert_true(parse_png(source[:source.length() - 1].to_owned()) is Err(_))
}

///|
test "parser rejects a declared length beyond the file" {
  let source = png_signature() + b"\x00\x00\x00\x7fIHDR\x00\x00\x00\x00"
  assert_true(parse_png(source) is Err(_))
}

///|
test "parser rejects a missing IEND" {
  let source = build_png([("IHDR", pngtest_ihdr())])
  assert_true(parse_png(source) is Err(_))
}

///|
test "parser rejects trailing bytes after IEND" {
  assert_true(parse_png(minimal_png() + b"\x00") is Err(_))
}

///|
test "parser rejects nonempty IEND data" {
  let source = build_png([("IHDR", pngtest_ihdr()), ("IEND", b"x")])
  assert_true(parse_png(source) is Err(_))
}

///|
test "bad CRC is reported on the parsed chunk" {
  let bytes = minimal_png().to_array()
  bytes[bytes.length() - 1] = bytes[bytes.length() - 1] ^ 1
  let chunks = pngtest_chunks(Bytes::from_array(bytes))
  assert_true(!chunks[2].crc_valid)
}

///|
test "tEXt AIGC roundtrips all seven fields" {
  let label = pngtest_label()
  let source = pngtest_png([
    ("tEXt", pngtest_text("AIGC", label_to_json(label, outer=true))),
  ])
  let (occurrences, issues) = inspect_png_occurrences(source, Propagator)
  pngtest_assert_eq(occurrences.length(), 1)
  pngtest_assert_eq(occurrences[0].profile, PngTextKeyword)
  pngtest_assert_eq(occurrences[0].encoding, GbOuterJson)
  pngtest_assert_eq(occurrences[0].label, Some(label))
  assert_true(occurrences[0].issues.is_empty())
  assert_true(issues.is_empty())
}

///|
test "lowercase tEXt aigc emits a compatibility warning" {
  let source = pngtest_png([
    (
      "tEXt",
      pngtest_text("aigc", label_to_json(pngtest_producer_label(), outer=true)),
    ),
  ])
  let (occurrences, _) = inspect_png_occurrences(source, Producer)
  pngtest_assert_eq(occurrences.length(), 1)
  assert_true(pngtest_has_severity(occurrences[0].issues, Warning))
}

///|
test "unrelated tEXt is not reported as an AIGC label" {
  let source = pngtest_png([("tEXt", pngtest_text("Description", "AIGC"))])
  let (occurrences, issues) = inspect_png_occurrences(source, Producer)
  assert_true(occurrences.is_empty())
  assert_true(issues.is_empty())
}

///|
test "uncompressed iTXt XMP roundtrips a label" {
  let label = pngtest_label()
  let xml = pngtest_xmp(label_to_json(label))
  let source = pngtest_png([
    ("iTXt", pngtest_itxt("XML:com.adobe.xmp", 0, 0, "", "", @utf8.encode(xml))),
  ])
  let (occurrences, issues) = inspect_png_occurrences(source, Propagator)
  pngtest_assert_eq(occurrences.length(), 1)
  pngtest_assert_eq(occurrences[0].profile, Tc260Xmp)
  pngtest_assert_eq(occurrences[0].encoding, XmpInnerJson)
  pngtest_assert_eq(occurrences[0].label, Some(label))
  assert_true(issues.is_empty())
}

///|
test "iTXt language and translated keyword fields are parsed" {
  let data = pngtest_itxt(
    "XML:com.adobe.xmp", 0, 0, "zh-CN", "XML 标题", b"packet",
  )
  match png_parse_itxt(data) {
    Ok(itxt) => {
      pngtest_assert_eq(itxt.language_tag, "zh-CN")
      pngtest_assert_eq(itxt.translated_keyword, "XML 标题")
      pngtest_assert_eq(itxt.text, b"packet")
    }
    Err(message) => fail(message)
  }
}

///|
test "compressed iTXt XMP is decompressed and inspected" {
  let label = pngtest_label()
  let xml = pngtest_xmp(label_to_json(label))
  let compressed = pngtest_stored_zlib(@utf8.encode(xml))
  let source = pngtest_png([
    ("iTXt", pngtest_itxt("XML:com.adobe.xmp", 1, 0, "en", "Label", compressed)),
  ])
  let (occurrences, issues) = inspect_png_occurrences(source, Propagator)
  pngtest_assert_eq(occurrences.length(), 1)
  pngtest_assert_eq(occurrences[0].label, Some(label))
  assert_true(occurrences[0].needs_decompression)
  assert_true(issues.is_empty())
}

///|
test "invalid compressed XMP is explicit and needs decompression" {
  let source = pngtest_png([
    ("iTXt", pngtest_itxt("XML:com.adobe.xmp", 1, 0, "", "", b"not zlib")),
  ])
  let (occurrences, _) = inspect_png_occurrences(source, Producer)
  pngtest_assert_eq(occurrences.length(), 1)
  assert_true(occurrences[0].label is None)
  assert_true(occurrences[0].needs_decompression)
  assert_true(pngtest_has_severity(occurrences[0].issues, Error))
  assert_true(pngtest_has_severity(occurrences[0].issues, Info))
}

///|
test "invalid iTXt compression flag is not silent" {
  let source = pngtest_png([
    ("iTXt", pngtest_itxt("XML:com.adobe.xmp", 2, 0, "", "", b"packet")),
  ])
  let (occurrences, issues) = inspect_png_occurrences(source, Producer)
  assert_true(occurrences.is_empty())
  assert_true(pngtest_has_severity(issues, Error))
}

///|
test "invalid iTXt compression method is not silent" {
  let source = pngtest_png([
    ("iTXt", pngtest_itxt("XML:com.adobe.xmp", 1, 1, "", "", b"packet")),
  ])
  let (_, issues) = inspect_png_occurrences(source, Producer)
  assert_true(pngtest_has_severity(issues, Error))
}

///|
test "XMP without the TC260 namespace is not a false positive" {
  let xml = "<rdf:RDF><rdf:Description><TC260:AIGC>{}</TC260:AIGC></rdf:Description></rdf:RDF>"
  let source = pngtest_png([
    ("iTXt", pngtest_itxt("XML:com.adobe.xmp", 0, 0, "", "", @utf8.encode(xml))),
  ])
  let (occurrences, issues) = inspect_png_occurrences(source, Producer)
  assert_true(occurrences.is_empty())
  assert_true(issues.is_empty())
}

///|
test "each TC260 value in one XMP packet gets an occurrence" {
  let source = pngtest_png([
    (
      "iTXt",
      pngtest_itxt(
        "XML:com.adobe.xmp",
        0,
        0,
        "",
        "",
        @utf8.encode(pngtest_two_value_xmp()),
      ),
    ),
  ])
  let (occurrences, _) = inspect_png_occurrences(source, Propagator)
  pngtest_assert_eq(occurrences.length(), 2)
  pngtest_assert_eq(occurrences[0].label, Some(pngtest_producer_label()))
  pngtest_assert_eq(occurrences[1].label, Some(pngtest_label()))
}

///|
test "metadata CRC errors become file issues" {
  let source = pngtest_png([
    (
      "tEXt",
      pngtest_text("AIGC", label_to_json(pngtest_producer_label(), outer=true)),
    ),
  ]).to_array()
  let iend_offset = source.length() - 12
  source[iend_offset - 1] = source[iend_offset - 1] ^ 1
  let (_, issues) = inspect_png_occurrences(Bytes::from_array(source), Producer)
  assert_true(pngtest_has_severity(issues, Error))
}

///|
test "new XMP is inserted after every IDAT and before IEND" {
  let source = build_png([
    ("IHDR", pngtest_ihdr()),
    ("IDAT", b"first"),
    ("IDAT", b"second"),
    ("IEND", b""),
  ])
  let written = pngtest_written(source, false)
  let chunks = pngtest_chunks(written)
  pngtest_assert_eq(chunks.length(), 5)
  pngtest_assert_eq(chunks[1].data, b"first")
  pngtest_assert_eq(chunks[2].data, b"second")
  pngtest_assert_eq(chunks[3].chunk_type, "iTXt")
  pngtest_assert_eq(chunks[4].chunk_type, "IEND")
}

///|
test "construct write reread preserves all seven fields" {
  let written = pngtest_written(minimal_png(), false)
  let (occurrences, issues) = inspect_png_occurrences(written, Propagator)
  pngtest_assert_eq(occurrences.length(), 1)
  pngtest_assert_eq(occurrences[0].label, Some(pngtest_label()))
  pngtest_assert_eq(occurrences[0].profile, Tc260Xmp)
  assert_true(issues.is_empty())
}

///|
test "writing leaves the original IDAT bytes untouched" {
  let before = pngtest_raw_chunk(minimal_png(), 1)
  let written = pngtest_written(minimal_png(), false)
  pngtest_assert_eq(pngtest_raw_chunk(written, 1), before)
}

///|
test "writing preserves unrelated chunk bytes exactly" {
  let source = build_png([
    ("IHDR", pngtest_ihdr()),
    ("vpAg", b"\x00\xffopaque"),
    ("IDAT", pngtest_idat()),
    ("IEND", b""),
  ])
  let original = pngtest_raw_chunk(source, 1)
  let written = pngtest_written(source, false)
  pngtest_assert_eq(pngtest_raw_chunk(written, 1), original)
}

///|
test "updating XMP preserves dc title and custom TC260 content" {
  let old = pngtest_producer_label()
  let source = pngtest_png([
    (
      "iTXt",
      pngtest_itxt(
        "XML:com.adobe.xmp",
        0,
        0,
        "",
        "",
        @utf8.encode(pngtest_titled_xmp(label_to_json(old))),
      ),
    ),
  ])
  let written = pngtest_written(source, false)
  let chunks = pngtest_chunks(written)
  pngtest_assert_eq(chunks.length(), 4)
  let xml = pngtest_xml_from_chunk(chunks[2])
  assert_true(xml.contains("dc:title=\"Keep this title\""))
  assert_true(xml.contains("<TC260:Custom>keep-custom</TC260:Custom>"))
  pngtest_assert_eq(xmp_label_values(xml).length(), 1)
  let (occurrences, _) = inspect_png_occurrences(written, Propagator)
  pngtest_assert_eq(occurrences[0].label, Some(pngtest_label()))
}

///|
test "non dedupe rejects a conflicting tEXt AIGC carrier" {
  let source = pngtest_png([
    (
      "tEXt",
      pngtest_text("AIGC", label_to_json(pngtest_producer_label(), outer=true)),
    ),
  ])
  match write_png_xmp(source, pngtest_label(), false) {
    Err(message) => assert_true(message.contains("dedupe=true"))
    Ok(_) => fail("expected a duplicate-carrier error")
  }
}

///|
test "dedupe consolidates tEXt and XMP into one occurrence" {
  let source = pngtest_png([
    (
      "tEXt",
      pngtest_text("AIGC", label_to_json(pngtest_producer_label(), outer=true)),
    ),
    (
      "iTXt",
      pngtest_itxt(
        "XML:com.adobe.xmp",
        0,
        0,
        "",
        "",
        @utf8.encode(pngtest_xmp(label_to_json(pngtest_producer_label()))),
      ),
    ),
  ])
  let written = pngtest_written(source, true)
  let (occurrences, _) = inspect_png_occurrences(written, Propagator)
  pngtest_assert_eq(occurrences.length(), 1)
  pngtest_assert_eq(occurrences[0].label, Some(pngtest_label()))
  for chunk in pngtest_chunks(written) {
    assert_true(chunk.chunk_type != "tEXt")
  }
}

///|
test "non dedupe rejects two XMP AIGC packets" {
  let packet = pngtest_xmp(label_to_json(pngtest_producer_label()))
  let source = pngtest_png([
    (
      "iTXt",
      pngtest_itxt("XML:com.adobe.xmp", 0, 0, "", "", @utf8.encode(packet)),
    ),
    (
      "iTXt",
      pngtest_itxt("XML:com.adobe.xmp", 0, 0, "", "", @utf8.encode(packet)),
    ),
  ])
  assert_true(write_png_xmp(source, pngtest_label(), false) is Err(_))
}

///|
test "dedupe removes only the duplicate XMP AIGC element" {
  let first = pngtest_xmp(label_to_json(pngtest_producer_label()))
  let second = pngtest_titled_xmp(label_to_json(pngtest_producer_label()))
  let source = pngtest_png([
    (
      "iTXt",
      pngtest_itxt("XML:com.adobe.xmp", 0, 0, "", "", @utf8.encode(first)),
    ),
    (
      "iTXt",
      pngtest_itxt("XML:com.adobe.xmp", 0, 0, "", "", @utf8.encode(second)),
    ),
  ])
  let written = pngtest_written(source, true)
  let chunks = pngtest_chunks(written)
  let second_xml = pngtest_xml_from_chunk(chunks[3])
  assert_true(xmp_label_values(second_xml).is_empty())
  assert_true(second_xml.contains("dc:title=\"Keep this title\""))
  assert_true(second_xml.contains("keep-custom"))
  let (occurrences, _) = inspect_png_occurrences(written, Propagator)
  pngtest_assert_eq(occurrences.length(), 1)
}

///|
test "dedupe removes a duplicate XMP attribute but keeps its title" {
  let first = pngtest_xmp(label_to_json(pngtest_producer_label()))
  let second = "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\" xmlns:TC260=\"" +
    tc260_namespace +
    "\"><rdf:Description dc:title=\"Attribute title\" TC260:AIGC=\"" +
    xml_escape(label_to_json(pngtest_producer_label())) +
    "\"></rdf:Description></rdf:RDF>"
  let source = pngtest_png([
    (
      "iTXt",
      pngtest_itxt("XML:com.adobe.xmp", 0, 0, "", "", @utf8.encode(first)),
    ),
    (
      "iTXt",
      pngtest_itxt("XML:com.adobe.xmp", 0, 0, "", "", @utf8.encode(second)),
    ),
  ])
  let written = pngtest_written(source, true)
  let second_xml = pngtest_xml_from_chunk(pngtest_chunks(written)[3])
  assert_true(xmp_label_values(second_xml).is_empty())
  assert_true(second_xml.contains("dc:title=\"Attribute title\""))
}

///|
test "compressed XMP label conflict returns an explicit write error" {
  let packet = pngtest_xmp(label_to_json(pngtest_producer_label()))
  let compressed = pngtest_stored_zlib(@utf8.encode(packet))
  let source = pngtest_png([
    ("iTXt", pngtest_itxt("XML:com.adobe.xmp", 1, 0, "", "", compressed)),
  ])
  match write_png_xmp(source, pngtest_label(), true) {
    Err(message) => assert_true(message.contains("Compressed XMP"))
    Ok(_) => fail("compressed conflicts must not be silently discarded")
  }
}

///|
test "IEND remains last with a valid CRC after insertion" {
  let written = pngtest_written(minimal_png(), false)
  let chunks = pngtest_chunks(written)
  pngtest_assert_eq(chunks[chunks.length() - 1].chunk_type, "IEND")
  assert_true(chunks[chunks.length() - 1].crc_valid)
  pngtest_assert_eq(written[:8], png_signature()[:])
}

///|
test "non dedupe rejects multiple values inside one XMP packet" {
  let source = pngtest_png([
    (
      "iTXt",
      pngtest_itxt(
        "XML:com.adobe.xmp",
        0,
        0,
        "",
        "",
        @utf8.encode(pngtest_two_value_xmp()),
      ),
    ),
  ])
  assert_true(write_png_xmp(source, pngtest_label(), false) is Err(_))
}

///|
test "dedupe consolidates multiple values inside one XMP packet" {
  let source = pngtest_png([
    (
      "iTXt",
      pngtest_itxt(
        "XML:com.adobe.xmp",
        0,
        0,
        "",
        "",
        @utf8.encode(pngtest_two_value_xmp()),
      ),
    ),
  ])
  let written = pngtest_written(source, true)
  let xml = pngtest_xml_from_chunk(pngtest_chunks(written)[2])
  pngtest_assert_eq(xmp_label_values(xml).length(), 1)
  assert_true(xml.contains("dc:title=\"Second title\""))
  let (occurrences, _) = inspect_png_occurrences(written, Propagator)
  pngtest_assert_eq(occurrences.length(), 1)
}

///|
test "writer updates an existing XMP packet without adding a chunk" {
  let source = pngtest_png([
    (
      "iTXt",
      pngtest_itxt(
        "XML:com.adobe.xmp",
        0,
        0,
        "en-GB",
        "Original metadata",
        @utf8.encode(pngtest_xmp_without_label()),
      ),
    ),
  ])
  let written = pngtest_written(source, false)
  let chunks = pngtest_chunks(written)
  pngtest_assert_eq(chunks.length(), 4)
  match png_parse_itxt(chunks[2].data) {
    Ok(itxt) => {
      pngtest_assert_eq(itxt.language_tag, "en-GB")
      pngtest_assert_eq(itxt.translated_keyword, "Original metadata")
      pngtest_assert_eq(itxt.compression_flag, 0)
    }
    Err(message) => fail(message)
  }
  let xml = pngtest_xml_from_chunk(chunks[2])
  assert_true(xml.contains("dc:title=\"Untouched title\""))
  pngtest_assert_eq(xmp_label_values(xml).length(), 1)
}

///|
test "writer rejects corrupt compressed XMP instead of adding a duplicate" {
  let source = pngtest_png([
    ("iTXt", pngtest_itxt("XML:com.adobe.xmp", 1, 0, "", "", b"broken")),
  ])
  assert_true(write_png_xmp(source, pngtest_label(), true) is Err(_))
}

///|
test "build_png retains caller chunk order and data" {
  let source = build_png([
    ("IHDR", b"header"),
    ("IDAT", b"image"),
    ("IEND", b""),
  ])
  let chunks = pngtest_chunks(source)
  pngtest_assert_eq(chunks[0].data, b"header")
  pngtest_assert_eq(chunks[1].data, b"image")
  pngtest_assert_eq(chunks[2].offset, 8 + 12 + 6 + 12 + 5)
}
