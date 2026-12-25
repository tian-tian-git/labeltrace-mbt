///|
fn gif_test_label() -> AigcLabel {
  AigcLabel::new("1", "producer", "produce-1", "producer", "produce-1")
}

///|
fn gif_test_other_label() -> AigcLabel {
  AigcLabel::new("3", "other", "produce-3", "other", "produce-3")
}

///|
fn gif_test_append(output : Array[Byte], bytes : Bytes) -> Unit {
  for byte in bytes {
    output.push(byte)
  }
}

///|
fn gif_test_container(
  version : String,
  body : Bytes,
  packed~ : Int32 = 0,
  color_table~ : Bytes = b"",
) -> Bytes {
  let output : Array[Byte] = []
  gif_test_append(output, @utf8.encode(version))
  output.push(b'\x01')
  output.push(b'\x00')
  output.push(b'\x01')
  output.push(b'\x00')
  output.push(packed.to_byte())
  output.push(b'\x00')
  output.push(b'\x00')
  gif_test_append(output, color_table)
  gif_test_append(output, body)
  output.push(b'\x3b')
  Bytes::from_array(output)
}

///|
fn gif_test_application(
  identifier : Bytes,
  payload : Bytes,
  first_size~ : Int32 = 255,
  magic~ : Bool = false,
) -> Bytes {
  let output : Array[Byte] = [b'\x21', b'\xff', identifier.length().to_byte()]
  gif_test_append(output, identifier)
  let mut offset = 0
  let mut first = true
  while offset < payload.length() {
    let limit = if first { first_size } else { 255 }
    let remaining = payload.length() - offset
    let size = if remaining < limit { remaining } else { limit }
    output.push(size.to_byte())
    gif_test_append(output, payload[offset:offset + size].to_owned())
    offset += size
    first = false
  }
  if magic {
    output.push(b'\x01')
    for value in 0..<256 {
      output.push((255 - value).to_byte())
    }
  }
  output.push(b'\x00')
  Bytes::from_array(output)
}

///|
fn gif_test_xmp(
  label : AigcLabel,
  first_size~ : Int32 = 255,
  magic~ : Bool = false,
) -> Bytes {
  gif_test_application(
    b"XMP DataXMP",
    @utf8.encode(make_xmp_packet(label)),
    first_size~,
    magic~,
  )
}

///|
fn gif_test_comment(payload : Bytes) -> Bytes {
  let output : Array[Byte] = [b'\x21', b'\xfe', payload.length().to_byte()]
  gif_test_append(output, payload)
  output.push(b'\x00')
  Bytes::from_array(output)
}

///|
fn gif_test_image(local_table~ : Bytes = b"") -> Bytes {
  let packed = if local_table.is_empty() { b'\x00' } else { b'\x80' }
  let output : Array[Byte] = [b'\x2c', 0, 0, 0, 0, 1, 0, 1, 0, packed, b'\x02']
  // The local color table belongs between the descriptor and LZW code size.
  if !local_table.is_empty() {
    let reordered : Array[Byte] = []
    gif_test_append(reordered, Bytes::from_array(output[:10]))
    gif_test_append(reordered, local_table)
    reordered.push(b'\x02')
    reordered.push(b'\x00')
    return Bytes::from_array(reordered)
  }
  output.push(b'\x00')
  Bytes::from_array(output)
}

///|
test "gif minimal GIF89a has no label or issue" {
  let data = gif_test_container("GIF89a", b"")
  let (occurrences, issues) = inspect_gif_occurrences(data, Producer)
  assert_eq(occurrences.length(), 0)
  assert_eq(issues.length(), 0)
}

///|
test "gif minimal GIF87a is accepted" {
  let data = gif_test_container("GIF87a", b"")
  let (occurrences, issues) = inspect_gif_occurrences(data, Producer)
  assert_eq(occurrences.length(), 0)
  assert_eq(issues.length(), 0)
}

///|
test "gif parses an XMP application extension" {
  let data = gif_test_container("GIF89a", gif_test_xmp(gif_test_label()))
  let (occurrences, issues) = inspect_gif_occurrences(data, Producer)
  assert_eq(occurrences.length(), 1)
  assert_true(occurrences[0].profile is GifXmp)
  assert_true(occurrences[0].label == Some(gif_test_label()))
  assert_eq(issues.length(), 0)
}

///|
test "gif joins XMP split across many subblocks" {
  let data = gif_test_container(
    "GIF89a",
    gif_test_xmp(gif_test_label(), first_size=1),
  )
  let (occurrences, issues) = inspect_gif_occurrences(data, Producer)
  assert_eq(occurrences.length(), 1)
  assert_true(occurrences[0].label == Some(gif_test_label()))
  assert_eq(issues.length(), 0)
}

///|
test "gif skips a global color table before XMP" {
  let data = gif_test_container(
    "GIF89a",
    gif_test_xmp(gif_test_label()),
    packed=0x80,
    color_table=b"\x01\x02\x03\x04\x05\x06",
  )
  let (occurrences, issues) = inspect_gif_occurrences(data, Producer)
  assert_eq(occurrences.length(), 1)
  assert_eq(issues.length(), 0)
}

///|
test "gif skips non-XMP application and comment extensions" {
  let body : Array[Byte] = []
  gif_test_append(body, gif_test_application(b"NETSCAPE2.0", b"\x01\x02\x03"))
  gif_test_append(body, gif_test_comment(b"ordinary comment"))
  gif_test_append(body, gif_test_xmp(gif_test_label()))
  let data = gif_test_container("GIF89a", Bytes::from_array(body))
  let (occurrences, issues) = inspect_gif_occurrences(data, Producer)
  assert_eq(occurrences.length(), 1)
  assert_eq(issues.length(), 0)
}

///|
test "gif handles an empty comment extension" {
  let body : Array[Byte] = [b'\x21', b'\xfe', b'\x00']
  gif_test_append(body, gif_test_xmp(gif_test_label()))
  let data = gif_test_container("GIF89a", Bytes::from_array(body))
  let (occurrences, issues) = inspect_gif_occurrences(data, Producer)
  assert_eq(occurrences.length(), 1)
  assert_eq(issues.length(), 0)
}

///|
test "gif handles an empty unknown extension without looping" {
  let body : Array[Byte] = [b'\x21', b'\x99', b'\x00']
  gif_test_append(body, gif_test_xmp(gif_test_label()))
  let data = gif_test_container("GIF89a", Bytes::from_array(body))
  let (occurrences, issues) = inspect_gif_occurrences(data, Producer)
  assert_eq(occurrences.length(), 1)
  assert_eq(issues.length(), 0)
}

///|
test "gif reports multiple XMP extension occurrences independently" {
  let body : Array[Byte] = []
  gif_test_append(body, gif_test_xmp(gif_test_label()))
  gif_test_append(body, gif_test_xmp(gif_test_other_label()))
  let data = gif_test_container("GIF89a", Bytes::from_array(body))
  let (occurrences, issues) = inspect_gif_occurrences(data, Producer)
  assert_eq(occurrences.length(), 2)
  assert_true(occurrences[1].label == Some(gif_test_other_label()))
  assert_eq(issues.length(), 0)
}

///|
test "gif accepts XMP in a GIF87a container" {
  let data = gif_test_container("GIF87a", gif_test_xmp(gif_test_label()))
  let (occurrences, issues) = inspect_gif_occurrences(data, Producer)
  assert_eq(occurrences.length(), 1)
  assert_eq(issues.length(), 0)
}

///|
test "gif skips an image descriptor and compressed data" {
  let body : Array[Byte] = []
  gif_test_append(body, gif_test_image())
  gif_test_append(body, gif_test_xmp(gif_test_label()))
  let data = gif_test_container("GIF89a", Bytes::from_array(body))
  let (occurrences, issues) = inspect_gif_occurrences(data, Producer)
  assert_eq(occurrences.length(), 1)
  assert_eq(issues.length(), 0)
}

///|
test "gif skips a local color table in an image" {
  let body : Array[Byte] = []
  gif_test_append(body, gif_test_image(local_table=b"\x01\x02\x03\x04\x05\x06"))
  gif_test_append(body, gif_test_xmp(gif_test_label()))
  let data = gif_test_container("GIF89a", Bytes::from_array(body))
  let (occurrences, issues) = inspect_gif_occurrences(data, Producer)
  assert_eq(occurrences.length(), 1)
  assert_eq(issues.length(), 0)
}

///|
test "gif skips a plain text extension fixed header and subblocks" {
  let body : Array[Byte] = [b'\x21', b'\x01', b'\x0c']
  for _ in 0..<12 {
    body.push(b'\x00')
  }
  body.push(b'\x03')
  gif_test_append(body, b"abc")
  body.push(b'\x00')
  gif_test_append(body, gif_test_xmp(gif_test_label()))
  let data = gif_test_container("GIF89a", Bytes::from_array(body))
  let (occurrences, issues) = inspect_gif_occurrences(data, Producer)
  assert_eq(occurrences.length(), 1)
  assert_eq(issues.length(), 0)
}

///|
test "gif excludes the common 01 descending magic trailer" {
  let body : Array[Byte] = []
  gif_test_append(body, gif_test_xmp(gif_test_label(), magic=true))
  gif_test_append(body, gif_test_xmp(gif_test_other_label()))
  let data = gif_test_container("GIF89a", Bytes::from_array(body))
  let (occurrences, issues) = inspect_gif_occurrences(data, Producer)
  assert_eq(occurrences.length(), 2)
  assert_true(occurrences[0].label == Some(gif_test_label()))
  assert_eq(issues.length(), 0)
}

///|
test "gif rejects an invalid signature" {
  let (occurrences, issues) = inspect_gif_occurrences(
    b"NOTGIF\x01\x00\x01\x00\x00\x00\x00\x3b",
    Producer,
  )
  assert_eq(occurrences.length(), 0)
  assert_true(has_error_severity(issues))
}

///|
test "gif reports a truncated logical screen descriptor" {
  let (_, issues) = inspect_gif_occurrences(b"GIF89a\x01\x00", Producer)
  assert_true(has_error_severity(issues))
}

///|
test "gif reports a truncated global color table" {
  let data = Bytes::from_array([
    b'G', b'I', b'F', b'8', b'9', b'a', 1, 0, 1, 0, b'\x80', 0, 0, 1, 2, 3, b'\x3b',
  ])
  let (_, issues) = inspect_gif_occurrences(data, Producer)
  assert_true(has_error_severity(issues))
  assert_true(issues[0].message.find("global color table") is Some(_))
}

///|
test "gif reports a truncated XMP data subblock" {
  let body : Array[Byte] = [b'\x21', b'\xff', b'\x0b']
  gif_test_append(body, b"XMP DataXMP")
  body.push(b'\x05')
  body.push(b'a')
  let data = gif_test_container("GIF89a", Bytes::from_array(body))
  let (occurrences, issues) = inspect_gif_occurrences(data, Producer)
  assert_eq(occurrences.length(), 0)
  assert_true(has_error_severity(issues))
}

///|
test "gif reports a truncated image descriptor" {
  let data = gif_test_container("GIF89a", b"\x2c\x00\x00")
  let (_, issues) = inspect_gif_occurrences(data, Producer)
  assert_true(has_error_severity(issues))
  assert_true(issues[0].message.find("image descriptor") is Some(_))
}

///|
test "gif reports a missing trailer" {
  let data = b"GIF89a\x01\x00\x01\x00\x00\x00\x00"
  let (_, issues) = inspect_gif_occurrences(data, Producer)
  assert_true(has_error_severity(issues))
  assert_true(issues[0].message.find("trailer") is Some(_))
}

///|
test "gif validates fields after parsing XMP" {
  let invalid = AigcLabel::new("0", "", "", "", "")
  let data = gif_test_container("GIF89a", gif_test_xmp(invalid))
  let (occurrences, _) = inspect_gif_occurrences(data, Propagator)
  assert_eq(occurrences.length(), 1)
  assert_true(has_error_severity(occurrences[0].issues))
}

///|
fn gif_test_count_identifier(data : Bytes) -> Int32 {
  let needle = b"XMP DataXMP"
  if data.length() < needle.length() {
    return 0
  }
  let mut count = 0
  for offset in 0..<(data.length() - needle.length() + 1) {
    let mut matches = true
    for index in 0..<needle.length() {
      if data[offset + index] != needle[index] {
        matches = false
        break
      }
    }
    if matches {
      count += 1
    }
  }
  count
}

///|
fn gif_test_subblock_max(data : Bytes) -> Int32 {
  let mut cursor = 0
  let mut max_size = 0
  while cursor + 14 <= data.length() {
    if data[cursor] == b'\x21' &&
      data[cursor + 1] == b'\xff' &&
      data[cursor + 2] == b'\x0b' &&
      gif_is_xmp_identifier(data, cursor + 3) {
      let mut pos = cursor + 14
      while pos < data.length() {
        let size = data[pos].to_int()
        pos += 1
        if size == 0 {
          break
        }
        if size > max_size {
          max_size = size
        }
        pos += size
      }
      cursor = pos
    } else {
      cursor += 1
    }
  }
  max_size
}

///|
fn gif_test_with_title(label : AigcLabel, title : String) -> Bytes {
  let xml = make_xmp_packet(label)
  let closing = "</rdf:Description>"
  let pos = xml.find(closing).unwrap()
  let with_title = xml[:pos].to_owned() +
    "<dc:title xmlns:dc=\"http://purl.org/dc/elements/1.1/\">" +
    title +
    "</dc:title>" +
    xml[pos:].to_owned()
  gif_test_application(b"XMP DataXMP", @utf8.encode(with_title))
}

///|
test "gif write adds XMP in 255-byte subblocks and preserves trailer" {
  let body : Array[Byte] = []
  gif_test_append(body, gif_test_comment(b"keep-comment"))
  gif_test_append(body, gif_test_image())
  let data = gif_test_container("GIF89a", Bytes::from_array(body))
  guard write_xmp_label(data, gif_test_label(), false) is Ok(written) else {
    fail("GIF XMP write failed")
  }
  assert_eq(written[0], b'G')
  assert_eq(written[written.length() - 1], b'\x3b')
  assert_eq(gif_test_count_identifier(written), 1)
  assert_eq(gif_test_subblock_max(written), 255)
  assert_true(written.find(b"keep-comment") is Some(_))
  assert_true(written.find(gif_test_image()) is Some(_))
  let report = inspect_bytes(written, role=Propagator)
  assert_eq(report.file_format, "gif")
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.occurrences[0].label == Some(gif_test_label()))
  assert_eq(report.error_count, 0)
}

///|
test "gif repeated writes keep exactly one XMP extension and label" {
  let clean = gif_test_container("GIF89a", gif_test_image())
  guard write_xmp_label(clean, gif_test_label(), false) is Ok(first) else {
    fail("initial GIF write failed")
  }
  let updated_label = AigcLabel::new(
    "3", "producer", "produce-9", "producer", "produce-9",
  )
  let second = match write_xmp_label(first, updated_label, false) {
    Ok(value) => value
    Err(error) =>
      fail("repeated GIF write failed: " + write_error_message(error))
  }
  assert_eq(gif_test_count_identifier(second), 1)
  assert_eq(second[second.length() - 1], b'\x3b')
  let report = inspect_bytes(second)
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.occurrences[0].label == Some(updated_label))
  assert_eq(report.error_count, 0)
  guard write_gif_xmp(second, gif_test_label(), true) is Ok(third) else {
    fail("direct GIF dedupe rewrite failed")
  }
  assert_eq(gif_test_count_identifier(third), 1)
}

///|
test "gif dedupe consolidates conflicting XMP blocks and keeps title" {
  let body : Array[Byte] = []
  gif_test_append(body, gif_test_image())
  gif_test_append(body, gif_test_with_title(gif_test_label(), "Keep me"))
  gif_test_append(body, gif_test_xmp(gif_test_other_label()))
  let data = gif_test_container("GIF89a", Bytes::from_array(body))
  assert_true(
    write_xmp_label(data, gif_test_label(), false) is Err(DuplicateLabel(_)),
  )
  let replacement = AigcLabel::new(
    "2", "producer", "produce-dedupe", "producer", "produce-dedupe",
  )
  guard write_xmp_label(data, replacement, true) is Ok(written) else {
    fail("GIF explicit dedupe failed")
  }
  assert_eq(written[written.length() - 1], b'\x3b')
  assert_true(written.find(@utf8.encode("Keep me")) is Some(_))
  let report = inspect_bytes(written)
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.occurrences[0].label == Some(replacement))
  assert_eq(report.error_count, 0)
}

///|
test "gif writer converts magic trailer input and preserves color tables" {
  let global_table = b"\x11\x22\x33\x44\x55\x66"
  let local_table = b"\x0a\x0b\x0c\x0d\x0e\x0f"
  let body : Array[Byte] = []
  gif_test_append(
    body,
    gif_test_xmp(gif_test_label(), first_size=255, magic=true),
  )
  gif_test_append(body, gif_test_image(local_table~))
  let data = gif_test_container(
    "GIF89a",
    Bytes::from_array(body),
    packed=0x80,
    color_table=global_table,
  )
  let updated = AigcLabel::new("1", "producer", "new-id", "producer", "new-id")
  guard write_xmp_label(data, updated, false) is Ok(written) else {
    fail("GIF magic trailer rewrite failed")
  }
  assert_eq(written[written.length() - 1], b'\x3b')
  for index in 0..<6 {
    assert_eq(written[13 + index], global_table[index])
  }
  assert_true(
    written.find(local_table) is Some(_),
    msg="missing local color table",
  )
  let report = inspect_bytes(written)
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.occurrences[0].label == Some(updated))
  assert_eq(report.error_count, 0)
}

///|
test "gif writer handles GIF87a and rejects malformed trailing bytes" {
  let gif87 = gif_test_container("GIF87a", gif_test_image())
  guard write_xmp_label(gif87, gif_test_label(), false) is Ok(written87) else {
    fail("GIF87a write failed")
  }
  assert_eq(written87[3], b'8')
  assert_eq(written87[4], b'7')
  assert_eq(inspect_bytes(written87).occurrences.length(), 1)
  assert_true(
    write_xmp_label(
      b"GIF89a\x01\x00\x01\x00\x00\x00\x00",
      gif_test_label(),
      false,
    )
    is Err(InvalidFormat(_)),
  )
  assert_true(
    write_xmp_label(
      b"GIF89a\x01\x00\x01\x00\x00\x00\x00\x3b\x00",
      gif_test_label(),
      false,
    )
    is Err(InvalidFormat(_)),
  )
  assert_true(
    parse_cli([
      "label", "in.gif", "out.gif", "--producer", "P", "--produce-id", "ID",
    ])
    is Ok(Label(_)),
  )
}

///|
test "gif writer preserves GCE and NETSCAPE extension bytes verbatim" {
  let gce = Bytes::from_array([
    b'\x21', b'\xf9', b'\x04', b'\x01', b'\x00', b'\x00', b'\x00', b'\x00',
  ])
  let netscape = gif_test_application(b"NETSCAPE2.0", b"\x01\x00\x00")
  let body : Array[Byte] = []
  gif_test_append(body, gce)
  gif_test_append(body, netscape)
  gif_test_append(body, gif_test_image())
  let data = gif_test_container("GIF89a", Bytes::from_array(body))
  guard write_xmp_label(data, gif_test_label(), false) is Ok(written) else {
    fail("GIF write with GCE/NETSCAPE failed")
  }
  assert_true(written.find(gce) is Some(_))
  assert_true(written.find(netscape) is Some(_))
  assert_eq(written[written.length() - 1], b'\x3b')
  assert_eq(inspect_bytes(written).occurrences.length(), 1)
}
