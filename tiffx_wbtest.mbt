///|
priv struct TiffTestEntry {
  tag : Int32
  field_type : Int32
  count : Int32
  value : Int32
}

///|
fn tiff_test_u16(output : Array[Byte], value : Int32, little : Bool) -> Unit {
  if little {
    output.push((value & 0xff).to_byte())
    output.push(((value >> 8) & 0xff).to_byte())
  } else {
    output.push(((value >> 8) & 0xff).to_byte())
    output.push((value & 0xff).to_byte())
  }
}

///|
fn tiff_test_u32(output : Array[Byte], value : Int32, little : Bool) -> Unit {
  if little {
    output.push((value & 0xff).to_byte())
    output.push(((value >> 8) & 0xff).to_byte())
    output.push(((value >> 16) & 0xff).to_byte())
    output.push(((value >> 24) & 0xff).to_byte())
  } else {
    output.push(((value >> 24) & 0xff).to_byte())
    output.push(((value >> 16) & 0xff).to_byte())
    output.push(((value >> 8) & 0xff).to_byte())
    output.push((value & 0xff).to_byte())
  }
}

///|
fn tiff_test_append(output : Array[Byte], bytes : Bytes) -> Unit {
  for byte in bytes {
    output.push(byte)
  }
}

///|
fn tiff_test_ifd_bytes(
  entries : Array[TiffTestEntry],
  next_ifd : Int32,
  little : Bool,
) -> Bytes {
  let output : Array[Byte] = []
  tiff_test_u16(output, entries.length(), little)
  for entry in entries {
    tiff_test_u16(output, entry.tag, little)
    tiff_test_u16(output, entry.field_type, little)
    tiff_test_u32(output, entry.count, little)
    tiff_test_u32(output, entry.value, little)
  }
  tiff_test_u32(output, next_ifd, little)
  Bytes::from_array(output)
}

///|
fn tiff_test_place(output : Array[Byte], offset : Int32, bytes : Bytes) -> Unit {
  for index in 0..<bytes.length() {
    output[offset + index] = bytes[index]
  }
}

///|
fn tiff_test_container(
  little : Bool,
  ifds : Array[(Int32, Bytes)],
  header_ifd : Int32,
  extra_offset : Int32,
  extra : Bytes,
) -> Bytes {
  let mut size = if extra_offset > 0 {
    extra_offset + extra.length()
  } else {
    8
  }
  for ifd in ifds {
    if ifd.0 + ifd.1.length() > size {
      size = ifd.0 + ifd.1.length()
    }
  }
  let output : Array[Byte] = []
  for _ in 0..<size {
    output.push(b'\x00')
  }
  let header : Array[Byte] = []
  if little {
    tiff_test_append(header, b"II")
  } else {
    tiff_test_append(header, b"MM")
  }
  tiff_test_u16(header, 42, little)
  tiff_test_u32(header, header_ifd, little)
  tiff_test_place(output, 0, Bytes::from_array(header))
  for ifd in ifds {
    tiff_test_place(output, ifd.0, ifd.1)
  }
  if extra_offset > 0 {
    tiff_test_place(output, extra_offset, extra)
  }
  Bytes::from_array(output)
}

///|
fn tiff_test_sample(
  little : Bool,
  xmp : Bytes?,
  sub_ifd : Int32,
  next_ifd : Int32,
) -> Bytes {
  let xmp_offset = 180
  let entries : Array[TiffTestEntry] = [
    { tag: 256, field_type: 4, count: 1, value: 1, },
  ]
  if xmp is Some(packet) {
    entries.push({
      tag: 700,
      field_type: 1,
      count: packet.length(),
      value: xmp_offset,
    })
  }
  if sub_ifd != -1 {
    entries.push({ tag: 330, field_type: 4, count: 1, value: sub_ifd, })
  }
  entries.push({ tag: 50706, field_type: 1, count: 4, value: 0x01040000, })
  let extra = match xmp {
    Some(packet) => packet
    None => b""
  }
  tiff_test_container(
    little,
    [(64, tiff_test_ifd_bytes(entries, next_ifd, little))],
    64,
    xmp_offset,
    extra,
  )
}

///|
test "tiff detects II and MM magic" {
  assert_true(tiff_has_magic(b"II\x2a\x00\x08\x00\x00\x00"))
  assert_true(tiff_has_magic(b"MM\x00\x2a\x00\x00\x00\x08"))
  assert_true(!tiff_has_magic(b"II\x2b\x00\x08\x00\x00\x00"))
  assert_eq(detect_file_format(b"MM\x00\x2a\x00\x00\x00\x08"), "tiff")
}

///|
test "tiff extracts IFD0 XMP in little and big endian" {
  let label = AigcLabel::new("1", "producer", "id-1", "producer", "id-1")
  for little in [true, false] {
    let packet = @utf8.encode(make_xmp_packet(label) + "\u{0000}")
    let data = tiff_test_sample(little, Some(packet), -1, 0)
    let extracted = extract_tiff_xmp(data)
    assert_true(extracted is Ok(_))
    let (occurrences, issues) = inspect_tiff_occurrences(data, Producer)
    assert_eq(issues.length(), 0)
    assert_eq(occurrences.length(), 1)
    assert_true(occurrences[0].profile is TiffXmp)
    assert_true(occurrences[0].label == Some(label))
    let report = inspect_bytes(data, source="sample.TIFF")
    assert_eq(report.file_format, "tiff")
    assert_eq(report.occurrences.length(), 1)
    assert_eq(report.error_count, 0)
  }
}

///|
test "tiff without XMP has no label info rather than parse error" {
  let data = tiff_test_sample(true, None, -1, 0)
  assert_eq(extract_tiff_xmp(data), Ok([]))
  let report = inspect_bytes(data)
  assert_eq(report.file_format, "tiff")
  assert_eq(report.occurrences.length(), 0)
  assert_eq(report.error_count, 0)
  assert_eq(report.issues.length(), 1)
  assert_true(report.issues[0].severity is Info)
}

///|
test "tiff reads inline XMP bytes" {
  let inline_ifd = tiff_test_ifd_bytes(
    [{ tag: 700, field_type: 1, count: 4, value: 0x3e3c783e, }],
    0,
    true,
  )
  let data = tiff_test_container(true, [(64, inline_ifd)], 64, 0, b"")
  assert_eq(extract_tiff_xmp(data), Ok([b">x<>"]))
}

///|
test "tiff follows SubIFD XMP and tolerates reference cycles" {
  let label = AigcLabel::new("2", "producer", "id-2", "producer", "id-2")
  let packet = @utf8.encode(make_xmp_packet(label))
  let sub_ifd = tiff_test_ifd_bytes(
    [{ tag: 700, field_type: 1, count: packet.length(), value: 400, }],
    64,
    true,
  )
  let ifd0 = tiff_test_ifd_bytes(
    [{ tag: 330, field_type: 4, count: 1, value: 200, }],
    64,
    true,
  )
  let data = tiff_test_container(
    true,
    [(64, ifd0), (200, sub_ifd)],
    64,
    400,
    packet,
  )
  let extracted = extract_tiff_xmp(data)
  assert_eq(extracted, Ok([packet]))
  let (occurrences, issues) = inspect_tiff_occurrences(data, Producer)
  assert_eq(issues.length(), 0)
  assert_eq(occurrences.length(), 1)
  assert_true(occurrences[0].label == Some(label))
}

///|
test "tiff rejects SubIFD depth overflow instead of recursing forever" {
  let ifds : Array[(Int32, Bytes)] = []
  for index in 0..<20 {
    let offset = 64 + index * 20
    ifds.push(
      (
        offset,
        tiff_test_ifd_bytes(
          [{ tag: 330, field_type: 4, count: 1, value: offset + 20, }],
          0,
          true,
        ),
      ),
    )
  }
  let data = tiff_test_container(true, ifds, 64, 0, b"")
  match extract_tiff_xmp(data) {
    Err(message) => assert_true(message.contains("maximum SubIFD depth"))
    Ok(_) => fail("SubIFD depth overflow must be rejected")
  }
}

///|
test "tiff rejects wrong XMP type and out-of-bounds value offset" {
  let wrong_type = tiff_test_container(
    true,
    [
      (
        64,
        tiff_test_ifd_bytes(
          [{ tag: 700, field_type: 7, count: 10, value: 100, }],
          0,
          true,
        ),
      ),
    ],
    64,
    0,
    b"",
  )
  assert_true(extract_tiff_xmp(wrong_type) is Err(_))
  let bad_offset = tiff_test_container(
    true,
    [
      (
        64,
        tiff_test_ifd_bytes(
          [{ tag: 700, field_type: 1, count: 20, value: 500, }],
          0,
          true,
        ),
      ),
    ],
    64,
    0,
    b"",
  )
  let report = inspect_bytes(bad_offset)
  assert_true(report.has_errors())
  assert_eq(report.occurrences.length(), 0)
}

///|
test "tiff source extension routes non-magic input through TIFF parser" {
  let data = @utf8.encode("not a tiff or utf8 label document? plain words")
  let report = inspect_bytes(data, source="broken.tiff")
  assert_eq(report.file_format, "tiff")
  assert_true(report.has_errors())
  assert_true(report.issues[0].message.contains("byte-order"))
  assert_eq(extract_tiff_xmp(b"II\x2b\x00\x08\x00\x00\x00") is Err(_), true)
}

///|
fn tiff_test_merge(base : Bytes, regions : Array[(Int32, Bytes)]) -> Bytes {
  let mut size = base.length()
  for region in regions {
    if region.0 + region.1.length() > size {
      size = region.0 + region.1.length()
    }
  }
  let output : Array[Byte] = []
  for _ in 0..<size {
    output.push(b'\x00')
  }
  tiff_test_place(output, 0, base)
  for region in regions {
    tiff_test_place(output, region.0, region.1)
  }
  Bytes::from_array(output)
}

///|
test "tiff reads big-endian SubIFD pointer array and ExifIFD" {
  let first = AigcLabel::new("1", "p1", "id1", "p1", "id1")
  let second = AigcLabel::new("2", "p2", "id2", "p2", "id2")
  let third = AigcLabel::new("3", "p3", "id3", "p3", "id3")
  let packet1 = @utf8.encode(make_xmp_packet(first))
  let packet2 = @utf8.encode(make_xmp_packet(second))
  let packet3 = @utf8.encode(make_xmp_packet(third))
  let ifd0 = tiff_test_ifd_bytes(
    [
      { tag: 330, field_type: 4, count: 2, value: 160, },
      { tag: 0x8769, field_type: 4, count: 1, value: 320, },
    ],
    0,
    false,
  )
  let child1 = tiff_test_ifd_bytes(
    [{ tag: 700, field_type: 1, count: packet1.length(), value: 2000, }],
    0,
    false,
  )
  let child2 = tiff_test_ifd_bytes(
    [{ tag: 700, field_type: 1, count: packet2.length(), value: 5000, }],
    0,
    false,
  )
  let exif = tiff_test_ifd_bytes(
    [{ tag: 700, field_type: 1, count: packet3.length(), value: 8000, }],
    0,
    false,
  )
  let array : Array[Byte] = []
  tiff_test_u32(array, 200, false)
  tiff_test_u32(array, 240, false)
  let base = tiff_test_container(
    false,
    [(64, ifd0), (200, child1), (240, child2), (320, exif)],
    64,
    0,
    b"",
  )
  let data = tiff_test_merge(base, [
    (160, Bytes::from_array(array)),
    (2000, packet1),
    (5000, packet2),
    (8000, packet3),
  ])
  assert_eq(extract_tiff_xmp(data), Ok([packet1, packet2, packet3]))
  let (occurrences, issues) = inspect_tiff_occurrences(data, Propagator)
  assert_eq(issues.length(), 0)
  assert_eq(occurrences.length(), 3)
  assert_true(occurrences[0].label == Some(first))
  assert_true(occurrences[1].label == Some(second))
  assert_true(occurrences[2].label == Some(third))
}

///|
test "tiff preserves valid IFD0 XMP when a SubIFD pointer is out of bounds" {
  let label = AigcLabel::new("1", "producer", "id-1", "producer", "id-1")
  let packet = @utf8.encode(make_xmp_packet(label))
  let ifd0 = tiff_test_ifd_bytes(
    [
      { tag: 700, field_type: 1, count: packet.length(), value: 500, },
      { tag: 330, field_type: 4, count: 1, value: 0x7ffffff0, },
    ],
    0,
    true,
  )
  let base = tiff_test_container(true, [(64, ifd0)], 64, 0, b"")
  let data = tiff_test_merge(base, [(500, packet)])
  assert_true(extract_tiff_xmp(data) is Err(_))
  let report = inspect_bytes(data)
  assert_eq(report.file_format, "tiff")
  assert_true(report.has_errors())
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.occurrences[0].label == Some(label))
  for issue in report.issues {
    assert_true(!(issue.severity is Info))
  }
  let bad_only_ifd = tiff_test_ifd_bytes(
    [{ tag: 330, field_type: 4, count: 1, value: 0x7ffffff0, }],
    0,
    true,
  )
  let bad_only = tiff_test_container(true, [(64, bad_only_ifd)], 64, 0, b"")
  let bad_report = inspect_bytes(bad_only)
  assert_true(bad_report.has_errors())
  assert_eq(bad_report.occurrences.length(), 0)
}

///|
test "tiff handles 150 linked pages and big-endian inline bytes" {
  let pages : Array[(Int32, Bytes)] = []
  for index in 0..<150 {
    let offset = 64 + index * 18
    pages.push((offset, tiff_test_ifd_bytes([], offset + 18, false)))
  }
  pages[149] = (64 + 149 * 18, tiff_test_ifd_bytes([], 0, false))
  let multipage = tiff_test_container(false, pages, 64, 0, b"")
  assert_eq(extract_tiff_xmp(multipage), Ok([]))
  let inline_mm = tiff_test_container(
    false,
    [
      (
        64,
        tiff_test_ifd_bytes(
          [{ tag: 700, field_type: 1, count: 2, value: 0x3c3e0000, }],
          0,
          false,
        ),
      ),
    ],
    64,
    0,
    b"",
  )
  assert_eq(extract_tiff_xmp(inline_mm), Ok([b"<>"]))
}

///|
test "tiff IFD count and SubIFD array budgets are directly enforced" {
  let queue : Array[(Int64, Int32)] = []
  let seen : Array[Int64] = []
  for index in 0..<tiffx_max_ifds {
    seen.push(index.to_int64() + 100L)
  }
  match tiffx_enqueue(queue, seen, 999999L, 0) {
    Err(message) => assert_true(message.contains("maximum IFD count"))
    Ok(_) => fail("global IFD budget must be enforced")
  }
  match tiffx_child_ifd_offsets(b"", 0, 4, 1025L, true) {
    Err(message) => assert_true(message.contains("SubIFD pointer count"))
    Ok(_) => fail("SubIFD array budget must be enforced")
  }
}

///|
test "tiff label writing returns UnsupportedWriteMode" {
  let data = tiff_test_sample(true, None, -1, 0)
  assert_true(
    write_xmp_label(data, AigcLabel::new("1", "p", "i", "p", "i"), false)
    is Err(UnsupportedWriteMode(_)),
  )
}
