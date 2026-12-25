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
