///|
fn limits_test_all_messages(report : FileReport) -> String {
  let output = StringBuilder(capacity=512)
  for issue in report.issues {
    output.write_string(issue.message)
    output.write_char('\n')
  }
  for occurrence in report.occurrences {
    for issue in occurrence.issues {
      output.write_string(issue.message)
      output.write_char('\n')
    }
  }
  output.to_string()
}

///|
fn limits_test_label_xml() -> String {
  make_xmp_packet(AigcLabel::new("1", "PRODUCER", "ID-1", "PRODUCER", "ID-1"))
}

///|
fn limits_test_compressed_png(xml : String) -> Bytes {
  let compressed = pngtest_stored_zlib(@utf8.encode(xml))
  let itxt = b"XML:com.adobe.xmp\x00\x01\x00\x00\x00" + compressed
  build_png([
    ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
    ("iTXt", itxt),
    ("IEND", b""),
  ])
}

///|
fn limits_test_uncompressed_png(xml : String) -> Bytes {
  build_png([
    ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
    ("iTXt", b"XML:com.adobe.xmp\x00\x00\x00\x00\x00" + @utf8.encode(xml)),
    ("IEND", b""),
  ])
}

///|
test "sniff_container_format uses magic bytes and magic beats extension" {
  assert_eq(sniff_container_format(minimal_png()), "png")
  assert_eq(sniff_container_format(b"\xff\xd8\xff\xd9"), "jpeg")
  assert_eq(
    sniff_container_format(b"GIF89a\x00\x00\x00\x00\x00\x00\x00\x00"),
    "gif",
  )
  assert_eq(sniff_container_format(@utf8.encode("<x/>")), "unknown")

  let png_as_tiff = inspect_bytes(minimal_png(), source="misleading.tiff")
  assert_eq(png_as_tiff.file_format, "png")
  assert_true(!png_as_tiff.has_errors())

  let tiff_data = tiff_test_container(true, [], 0, 0, b"")
  assert_eq(tiff_data[0], b'I')
  let tiff_as_png = inspect_bytes(tiff_data, source="misleading.png")
  assert_eq(tiff_as_png.file_format, "tiff")

  let text_tiff = inspect_bytes(
    @utf8.encode("plain words"),
    source="legacy.tiff",
  )
  assert_eq(text_tiff.file_format, "tiff")
}

///|
test "zlib_decompress enforces configurable max_output on stored fixed dynamic" {
  assert_true(zlib_decompress(stored_stream(), max_output=200) is Ok(_))
  let too_small = zlib_decompress(stored_stream(), max_output=49)
  assert_true(too_small is Err(_))
  if too_small is Err(message) {
    assert_true(message.contains("exceeds configured limit"))
  }
  assert_true(zlib_decompress(stored_stream(), max_output=0) is Err(_))
  assert_true(zlib_decompress(stored_stream(), max_output=-1) is Err(_))

  let fixed_expected = b"fixed Huffman: hello hello hello hello!"
  assert_true(
    zlib_decompress(fixed_stream(), max_output=fixed_expected.length()) is Ok(_),
  )
  assert_true(
    zlib_decompress(fixed_stream(), max_output=fixed_expected.length() - 1)
    is Err(_),
  )

  let match_full = Bytes::repeat(b"0123456789abcdefghijklmnopqrstuvwxyz", 8) +
    b"--SPLIT--" +
    Bytes::repeat(b"\x00", 512)
  let _ = match_full
  assert_true(zlib_decompress(long_match_stream(), max_output=100) is Err(_))
  assert_true(zlib_decompress(dynamic_stream(), max_output=8999) is Err(_))
  assert_true(zlib_decompress(dynamic_stream(), max_output=9000) is Ok(_))
}

///|
test "PNG compressed iTXt bomb returns structured error via limits" {
  let filler = StringBuilder(capacity=8000)
  for _ in 0..<200 {
    filler.write_string("<!-- padding padding padding -->")
  }
  let xml = "<x:xmpmeta xmlns:TC260=\"" +
    tc260_namespace +
    "\"><!--" +
    filler.to_string() +
    "-->" +
    limits_test_label_xml() +
    "</x:xmpmeta>"
  let png = limits_test_compressed_png(xml)
  let normal = inspect_bytes(png, role=Propagator)
  assert_eq(normal.occurrences.length(), 1)

  let limited = inspect_bytes_with_limits(
    png,
    ResourceLimits::new(max_inflate_output=2048),
    role=Propagator,
  )
  assert_true(limited.has_errors())
  assert_true(
    limits_test_all_messages(limited).contains("exceeds configured limit"),
  )
}

///|
test "XMP input size value count and depth limits return Err and inspect Error" {
  let xml = limits_test_label_xml()
  assert_true(xmp_label_values_with_limits(xml, max_values=1) is Ok(_))
  let count_err = xmp_label_values_with_limits(xml, max_values=0)
  assert_true(count_err is Err(_))
  assert_true(xmp_label_values_with_limits(xml, max_input_chars=50) is Err(_))

  let deep = "<a><a><a><a><a><a><a><a>".to_string() +
    "<TC260:AIGC>{\"Label\":\"1\"}</TC260:AIGC></a></a></a></a></a></a></a></a>"
  let depth_err = xmp_label_values_with_limits(deep, max_depth=4)
  assert_true(depth_err is Err(_))
  if depth_err is Err(message) {
    assert_true(message.contains("nesting depth"))
  }

  let png = limits_test_uncompressed_png(xml)
  let size_limited = inspect_bytes_with_limits(
    png,
    ResourceLimits::new(max_xmp_input_chars=100),
  )
  assert_true(size_limited.has_errors())
  assert_true(
    limits_test_all_messages(size_limited).contains("exceeds configured limit"),
  )
}

///|
test "many sibling AIGC elements do not leak open depth budget" {
  let output = StringBuilder(capacity=8192)
  output.write_string("<x:xmpmeta xmlns:TC260=\"" + tc260_namespace + "\">")
  for i in 0..<80 {
    let label = AigcLabel::new(
      "1",
      "PRODUCER",
      "ID-" + i.to_string(),
      "PRODUCER",
      "ID-" + i.to_string(),
    )
    output.write_string("<TC260:AIGC>" + label_to_json(label) + "</TC260:AIGC>")
  }
  output.write_string("</x:xmpmeta>")
  let values = xmp_label_values_with_limits(
    output.to_string(),
    max_values=100,
    max_depth=32,
  )
  assert_true(values is Ok(_))
  if values is Ok(list) {
    assert_eq(list.length(), 80)
  }
}

///|
test "malicious unclosed nested TC260 AIGC chain is bounded and rejected" {
  let output = StringBuilder(capacity=32768)
  for _ in 0..<3000 {
    output.write_string("<TC260:AIGC></other>")
  }
  let result = xmp_label_values_with_limits(output.to_string(), max_depth=64)
  assert_true(result is Err(_))
  if result is Err(message) {
    assert_true(message.contains("Unclosed") || message.contains("exceeds"))
  }
  let update = update_xmp_label(
    output.to_string(),
    AigcLabel::new("1", "P", "I", "P", "I"),
    false,
  )
  assert_true(update is Err(_))
}

///|
test "PNG JPEG WebP GIF container item budgets are enforced with Error issues" {
  let png_extra : Array[(String, Bytes)] = []
  for i in 0..<30 {
    png_extra.push(("tEXt", @utf8.encode("k" + i.to_string() + "\u{0}v")))
  }
  let png = build_png(
    [
      ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
      ..png_extra,
      ("IEND", b""),
    ],
  )
  assert_eq(inspect_bytes(png).file_format, "png")
  assert_true(!inspect_bytes(png).has_errors())
  let png_tight = inspect_bytes_with_limits(
    png,
    ResourceLimits::new(max_container_items=10),
  )
  assert_true(png_tight.has_errors())
  assert_true(
    limits_test_all_messages(png_tight).contains("PNG chunk count exceeds"),
  )

  let mut jpeg_body = b""
  for _ in 0..<30 {
    jpeg_body = jpeg_body + demo_jpeg_segment(0xe2, b"metadata")
  }
  let jpeg = b"\xff\xd8" +
    jpeg_body +
    demo_jpeg_segment(0xda, b"\x01\x01\x00\x00\x3f\x00") +
    b"\x11\xff\xd9"
  let jpeg_tight = inspect_bytes_with_limits(
    jpeg,
    ResourceLimits::new(max_container_items=10),
  )
  assert_true(jpeg_tight.has_errors())
  assert_true(
    limits_test_all_messages(jpeg_tight).contains("JPEG marker segment count"),
  )

  let webp_extra : Array[(String, Bytes)] = []
  for _ in 0..<30 {
    webp_extra.push(("JUNK", b"1234"))
  }
  let webp = build_webp_container(webp_extra)
  let webp_tight = inspect_bytes_with_limits(
    webp,
    ResourceLimits::new(max_container_items=10),
  )
  assert_true(webp_tight.has_errors())
  assert_true(
    limits_test_all_messages(webp_tight).contains("WebP chunk count exceeds"),
  )

  let gif_comment = b"\x21\xfe\x03abc\x00"
  let gif_blocks = Bytes::repeat(gif_comment, 30)
  let gif = b"GIF89a\x01\x00\x01\x00\x00\x00\x00" + gif_blocks + b"\x3b"
  let gif_tight = inspect_bytes_with_limits(
    gif,
    ResourceLimits::new(max_container_items=10),
  )
  assert_true(gif_tight.has_errors())
  assert_true(
    limits_test_all_messages(gif_tight).contains("GIF block count exceeds"),
  )
}

///|
test "TIFF depth budget and invalid negative limits are structured errors" {
  let ifd0 = tiff_test_ifd_bytes(
    [{ tag: tiffx_tag_sub_ifds, field_type: 4, count: 1, value: 64, }],
    0,
    true,
  )
  let ifd1 = tiff_test_ifd_bytes(
    [{ tag: tiffx_tag_sub_ifds, field_type: 4, count: 1, value: 112, }],
    0,
    true,
  )
  let ifd2 = tiff_test_ifd_bytes([], 0, true)
  let tiff = tiff_test_container(
    true,
    [(16, ifd0), (64, ifd1), (112, ifd2)],
    16,
    0,
    b"",
  )
  assert_true(!inspect_bytes(tiff).has_errors())
  let tight = inspect_bytes_with_limits(
    tiff,
    ResourceLimits::new(max_container_depth=1),
  )
  assert_true(tight.has_errors())
  assert_true(
    limits_test_all_messages(tight).contains("maximum SubIFD depth of 1"),
  )

  let invalid_limits = ResourceLimits::new(max_inflate_output=-5)
  let rejected = inspect_bytes_with_limits(minimal_png(), invalid_limits)
  assert_true(rejected.has_errors())
  assert_true(
    limits_test_all_messages(rejected).contains("must be non-negative"),
  )
}

///|
test "truncated and forged-length containers fail cleanly without panic" {
  let png = minimal_png()
  for cut in [1, 5, 9, 15, png.length() - 2] {
    let slice = png[:cut].to_owned()
    let report = inspect_bytes_with_limits(slice, ResourceLimits::default())
    assert_true(report.has_errors())
  }
  let forged_png = b"\x89PNG\r\n\x1a\n\x7f\xff\xff\xffIHDR"
  assert_true(inspect_bytes(forged_png, source="forged.tiff").has_errors())
  assert_true(
    inspect_bytes(b"\xff\xd8\xff\xe1\xff\xffabc", source="cut.jpg").has_errors(),
  )
}

///|
test "XMP depth limit rejects mismatched closings and deep AIGC interior" {
  let mismatched = StringBuilder(capacity=32768)
  for _ in 0..<2000 {
    mismatched.write_string("<a></b>")
  }
  mismatched.write_string("<TC260:AIGC>x</TC260:AIGC>")
  assert_true(
    xmp_label_values_with_limits(mismatched.to_string(), max_depth=64) is Err(_),
  )

  let inner = StringBuilder(capacity=32768)
  inner.write_string("<TC260:AIGC>")
  for _ in 0..<2000 {
    inner.write_string("<a>")
  }
  inner.write_string("</TC260:AIGC>")
  let result = xmp_label_values_with_limits(inner.to_string(), max_depth=64)
  assert_true(result is Err(_))
  if result is Err(message) {
    assert_true(message.contains("nesting depth"))
  }
}

///|
test "zlib max_output spans multiple stored blocks and allows empty at zero" {
  let block1 = b"\x00\x0a\x00\xf5\xff0123456789"
  let block2 = b"\x01\x0a\x00\xf5\xffabcdefghij"
  let sum = adler32(b"0123456789abcdefghij")
  let trailer = Bytes::from_array([
    (sum >> 24).to_byte(),
    (sum >> 16).to_byte(),
    (sum >> 8).to_byte(),
    sum.to_byte(),
  ])
  let stream = b"\x78\x01" + block1 + block2 + trailer
  assert_true(zlib_decompress(stream, max_output=20) is Ok(_))
  assert_true(zlib_decompress(stream, max_output=19) is Err(_))
  assert_eq(
    zlib_decompress(b"\x78\x9c\x03\x00\x00\x00\x00\x01", max_output=0),
    Ok(b""),
  )
}

///|
fn limits_test_overloaded_xmp() -> String {
  let output = StringBuilder(capacity=32768)
  output.write_string("<x:xmpmeta xmlns:TC260=\"" + tc260_namespace + "\">")
  for _ in 0..<1100 {
    output.write_string("<TC260:AIGC>x</TC260:AIGC>")
  }
  output.write_string("</x:xmpmeta>")
  output.to_string()
}

///|
test "writers refuse over-limit XMP carriers fail-closed for all formats" {
  let label = AigcLabel::new("1", "PRODUCER", "ID-1", "PRODUCER", "ID-1")
  let good_xml = make_xmp_packet(label)
  let bad_xml = limits_test_overloaded_xmp()

  let png = build_png([
    ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
    ("iTXt", b"XML:com.adobe.xmp\x00\x00\x00\x00\x00" + @utf8.encode(good_xml)),
    ("iTXt", b"XML:com.adobe.xmp\x00\x00\x00\x00\x00" + @utf8.encode(bad_xml)),
    ("IEND", b""),
  ])
  for dedupe in [false, true] {
    assert_true(write_png_xmp(png, label, dedupe) is Err(_))
    assert_true(write_xmp_label(png, label, dedupe) is Err(_))
    assert_true(
      write_webp_xmp(
        build_webp_container([
          ("XMP ", @utf8.encode(good_xml)),
          ("XMP ", @utf8.encode(bad_xml)),
        ]),
        label,
        dedupe,
      )
      is Err(_),
    )
  }
  let webp = build_webp_container([
    ("XMP ", @utf8.encode(good_xml)),
    ("XMP ", @utf8.encode(bad_xml)),
  ])
  assert_true(write_xmp_label(webp, label, true) is Err(_))

  let xmp_header = b"http://ns.adobe.com/xap/1.0/\x00"
  let jpeg = b"\xff\xd8" +
    demo_jpeg_segment(0xe1, xmp_header + @utf8.encode(good_xml)) +
    demo_jpeg_segment(0xe1, xmp_header + @utf8.encode(bad_xml)) +
    demo_jpeg_segment(0xda, b"\x01\x01\x00\x00\x3f\x00") +
    b"\x11\xff\xd9"
  for dedupe in [false, true] {
    assert_true(write_jpeg_xmp(jpeg, label, dedupe) is Err(_))
    assert_true(write_xmp_label(jpeg, label, dedupe) is Err(_))
  }
}

///|
test "xmp_has_label and xmp_label_values agree on over-limit input" {
  assert_false(xmp_has_label(limits_test_overloaded_xmp()))
  assert_true(xmp_label_values(limits_test_overloaded_xmp()).is_empty())
}
