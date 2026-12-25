///|
fn stored_stream() -> Bytes {
  b"\x78\x01\x01\x35\x00\xca\xff\x73\x74\x6f\x72\x65\x64\x20\x62\x6c\x6f\x63\x6b\x3a\x20\x4d\x6f\x6f\x6e\x42\x69\x74\x20\x7a\x6c\x69\x62\x20\x69\x6e\x66\x6c\x61\x74\x65\x0a\x77\x69\x74\x68\x20\x62\x69\x6e\x61\x72\x79\x00\xff\x62\x79\x74\x65\x73\x13\x68\x14\x34"
}

///|
fn fixed_stream() -> Bytes {
  b"\x78\x01\x4b\xcb\xac\x48\x4d\x51\xf0\x28\x4d\x4b\xcb\x4d\xcc\xb3\x52\xc8\x48\xcd\xc9\xc9\xc7\x24\x15\x01\x1d\x54\x0e\x21"
}

///|
fn dynamic_stream() -> Bytes {
  b"\x78\xda\xed\xca\xcb\x11\x82\x30\x14\x00\xc0\x56\x5e\x05\x54\x93\x06\x40\x83\x7f\x03\xd1\xa8\x50\xbd\xb4\xc1\xcc\x9e\x77\xd3\x39\xc7\xdc\x2e\x87\x5b\x0c\xb5\x7c\x9f\x31\x96\x5f\x5c\xdb\x63\x7a\x45\xf9\xe4\x1a\xef\x8d\xef\xfd\xba\xc4\xb1\x9c\xba\x48\xb2" +
  b"\x2c\xcb\xb2\x2c\xcb\xb2\x2c\xcb\xb2\x2c\xcb\xb2" +
  b"\x2c\xcb\xb2\x2c\xcb\xb2\x2c\xcb\xb2\x2c\xcb\xb2\xbc\xcf\xfc\x07\x86\x41\x9f\x2d"
}

///|
fn long_match_stream() -> Bytes {
  b"\x78\xda\x33\x30\x34\x32\x36\x31\x35\x33\xb7\xb0\x4c\x4c\x4a\x4e\x49\x4d\x4b\xcf\xc8\xcc\xca\xce\xc9\xcd\xcb\x2f\x28\x2c\x2a\x2e\x29\x2d\x2b\xaf\xa8\xac\x32\x18\xc1\x6a\x74\x75\x83\x03\x7c\x3c\x43\x74\x75\x19\x18\x99\x98\x59\x58\xd9\xd8\x39\x38\xb9\xb8\x79\x78\xf9\xf8\x05\x04\x85\x84\x45\x44\xc5\xc4\x25\x24\xa5\xa4\x65\x64\xe5\xe4\x15\x14\x95\x94\x55\x54\xd5\xd4\x35\x34\xb5\xb4\x75\x74\xf5\xf4\x11\x86\x5b\x59\xdb\xd8\xda\xd9\x8f\xea\x1f\xda\xfa\x0d\x46\x33\xca\xa8\x9a\x51\x35\xa3\x6a\x46\xd5\x0c\x4a\x35\x00\xad\x17\xb9\x9f"
}

///|
test "crc32 matches the standard check vector" {
  assert_eq(crc32(b"123456789"), 0xCBF43926U)
}

///|
test "crc32 of empty input is zero" {
  assert_eq(crc32(b""), 0U)
}

///|
test "adler32 matches a known nonempty vector" {
  assert_eq(adler32(b"123456789"), 0x091E01DEU)
}

///|
test "adler32 of empty input is one" {
  assert_eq(adler32(b""), 1U)
}

///|
test "zlib decompresses an empty fixed block" {
  assert_eq(zlib_decompress(b"\x78\x9c\x03\x00\x00\x00\x00\x01"), Ok(b""))
}

///|
test "zlib roundtrips a stored block with binary bytes" {
  let expected = b"stored block: MoonBit zlib inflate\nwith binary\x00\xffbytes"
  assert_eq(zlib_decompress(stored_stream()), Ok(expected))
}

///|
test "zlib roundtrips a fixed Huffman block" {
  let expected = b"fixed Huffman: hello hello hello hello!"
  assert_eq(zlib_decompress(fixed_stream()), Ok(expected))
}

///|
test "zlib roundtrips a dynamic Huffman block" {
  let expected = Bytes::repeat(
    b"The quick brown fox jumps over the lazy dog. ", 200,
  )
  assert_eq(zlib_decompress(dynamic_stream()), Ok(expected))
}

///|
test "zlib copies repeated strings across long distances" {
  let phrase = b"0123456789abcdefghijklmnopqrstuvwxyz"
  let binary64 = b"\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f\x20\x21\x22\x23\x24\x25\x26\x27\x28\x29\x2a\x2b\x2c\x2d\x2e\x2f\x30\x31\x32\x33\x34\x35\x36\x37\x38\x39\x3a\x3b\x3c\x3d\x3e\x3f"
  let expected = Bytes::repeat(phrase, 8) +
    b"--SPLIT--" +
    Bytes::repeat(binary64, 8) +
    Bytes::repeat(phrase, 40)
  assert_eq(zlib_decompress(long_match_stream()), Ok(expected))
}

///|
test "zlib rejects a corrupted Adler-32 trailer" {
  let damaged = b"\x78\x01\x4b\xcb\xac\x48\x4d\x51\xf0\x28\x4d\x4b\xcb\x4d\xcc\xb3\x52\xc8\x48\xcd\xc9\xc9\xc7\x24\x15\x01\x1d\x54\x0e\x20"
  assert_true(zlib_decompress(damaged) is Err(_))
}

///|
test "zlib rejects truncation at header body and trailer boundaries" {
  for length in [0, 1, 2, 5, 10, 25, 29] {
    let truncated = Bytes::from_array(fixed_stream().to_array()[:length])
    assert_true(zlib_decompress(truncated) is Err(_))
  }
}

///|
test "zlib rejects an unsupported compression method" {
  let invalid = b"\x79\x9c\x03\x00\x00\x00\x00\x01"
  assert_true(zlib_decompress(invalid) is Err(_))
}

///|
test "zlib rejects invalid header check bits" {
  let invalid = b"\x78\x00\x03\x00\x00\x00\x00\x01"
  assert_true(zlib_decompress(invalid) is Err(_))
}

///|
test "zlib rejects an oversized declared window" {
  let invalid = b"\x88\x9c\x03\x00\x00\x00\x00\x01"
  assert_true(zlib_decompress(invalid) is Err(_))
}

///|
test "zlib reports preset dictionaries as unsupported" {
  let dictionary_stream = b"\x78\xf9\x7b\x59\x09\xc2\xf3\xc5\x25\xa1\x90\x92\x58\x92\x08\x00\xb0\xbf\x0b\x7c"
  assert_eq(
    zlib_decompress(dictionary_stream),
    Err("preset dictionary is not supported"),
  )
}

///|
test "deflate rejects the reserved block type" {
  let invalid = b"\x78\x01\x07\x00\x00\x00\x01"
  assert_true(zlib_decompress(invalid) is Err(_))
}

///|
test "deflate rejects a stored block length mismatch" {
  let invalid = b"\x78\x01\x01\x01\x00\x00\x00\x58\x00\x59\x00\x59"
  assert_true(zlib_decompress(invalid) is Err(_))
}

///|
test "deflate rejects too many dynamic literal codes" {
  let invalid = b"\x78\x01\xf5\x00\x00\x00\x01"
  assert_true(zlib_decompress(invalid) is Err(_))
}

///|
test "deflate rejects an empty dynamic code-length tree" {
  let invalid = b"\x78\x01\x05\xe0\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x01"
  assert_true(zlib_decompress(invalid) is Err(_))
}

///|
test "deflate rejects a distance before any output exists" {
  let invalid = b"\x78\x01\x03\x02\x00\x00\x00\x00\x01"
  assert_true(zlib_decompress(invalid) is Err(_))
}

///|
test "deflate rejects reserved literal length code 286" {
  let invalid = b"\x78\x01\x1b\x03\x00\x00\x00\x00\x01"
  assert_true(zlib_decompress(invalid) is Err(_))
}

///|
test "zlib rejects bytes trailing the final deflate block" {
  let invalid = b"\x78\x9c\x03\x00\x00\x00\x00\x00\x00\x01"
  assert_true(zlib_decompress(invalid) is Err(_))
}
