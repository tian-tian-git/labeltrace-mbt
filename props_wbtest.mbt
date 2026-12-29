///|
/// Deterministic LCG (64-bit Numerical Recipes constants) for reproducible tests.
priv struct PropsLcg {
  mut state : UInt64
}

///|
fn PropsLcg::next_u64(self : PropsLcg) -> UInt64 {
  self.state = self.state * 6364136223846793005UL + 1442695040888963407UL
  self.state
}

///|
fn PropsLcg::next_below(self : PropsLcg, bound : Int32) -> Int32 {
  if bound <= 0 {
    0
  } else {
    (self.next_u64() % bound.to_uint64()).to_int()
  }
}

///|
fn PropsLcg::bytes(self : PropsLcg, length : Int32) -> Bytes {
  let out : Array[Byte] = []
  for _ in 0..<length {
    out.push((self.next_u64() & 0xffUL).to_byte())
  }
  Bytes::from_array(out)
}

///|
fn props_join_bytes(parts : Array[Bytes]) -> Bytes {
  let out : Array[Byte] = []
  for part in parts {
    for byte in part {
      out.push(byte)
    }
  }
  Bytes::from_array(out)
}

///|
fn props_count_subbytes(data : Bytes, needle : Bytes) -> Int32 {
  if needle.length() == 0 || data.length() < needle.length() {
    return 0
  }
  let mut count = 0
  for start in 0..<=(data.length() - needle.length()) {
    let mut matched = true
    for offset in 0..<needle.length() {
      if data[start + offset] != needle[offset] {
        matched = false
        break
      }
    }
    if matched {
      count += 1
    }
  }
  count
}

///|
fn props_jpeg_segment(marker : Int32, payload : Bytes) -> Bytes {
  let length = payload.length() + 2
  props_join_bytes([
    Bytes::from_array([
      b'\xff',
      marker.to_byte(),
      (length >> 8).to_byte(),
      length.to_byte(),
    ]),
    payload,
  ])
}

///|
fn props_clean_jpeg() -> Bytes {
  let app0 = props_jpeg_segment(
    0xe0, b"JFIF\x00\x01\x02\x00\x00\x01\x00\x01\x00\x00",
  )
  let dqt = props_jpeg_segment(0xdb, b"\x00\x10\x11\x12\x13\x14")
  let sos = props_jpeg_segment(0xda, b"\x01\x01\x00\x00\x3f\x00")
  b"\xff\xd8" + app0 + dqt + sos + b"\x11\x22\x33\xff\xd9"
}

///|
fn props_clean_gif() -> Bytes {
  b"GIF89a\x01\x00\x01\x00\x00\x00\x00\x2c\x00\x00\x00\x00\x01\x00\x01\x00\x00\x02\x00\x3b"
}

///|
fn props_clean_webp() -> Bytes {
  build_webp_container([("VP8L", b"\x01\x02\x03\x04")])
}

///|
fn props_valid_label(index : Int32) -> AigcLabel {
  let kind = (index % 3 + 1).to_string()
  AigcLabel::new(
    kind,
    "PROP-PRODUCER",
    "CONTENT-\{index}",
    "PROP-PRODUCER",
    "CONTENT-\{index}",
    reserved_code1="R1-\{index}",
    reserved_code2="R2",
  )
}

///|
fn props_ascii_token(lcg : PropsLcg) -> String {
  let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_"
  let length = 3 + lcg.next_below(12)
  let out = StringBuilder(capacity=length)
  for _ in 0..<length {
    out.write_char(
      alphabet.get_char(lcg.next_below(alphabet.length())).unwrap(),
    )
  }
  out.to_string()
}

///|
fn props_random_label(lcg : PropsLcg) -> AigcLabel {
  let kind = (1 + lcg.next_below(3)).to_string()
  AigcLabel::new(
    kind,
    "P-" + props_ascii_token(lcg),
    "ID-" + props_ascii_token(lcg),
    "P-" + props_ascii_token(lcg),
    "ID-" + props_ascii_token(lcg),
    reserved_code1=props_ascii_token(lcg),
    reserved_code2="",
  )
}

///|
fn props_fuzz_corpus() -> Array[Bytes] {
  let label = props_valid_label(1)
  let samples : Array[Bytes] = [
    minimal_png(),
    build_png([
      ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
      ("tEXt", b"AIGC\x00" + @utf8.encode(label_to_json(label, outer=true))),
      ("IEND", b""),
    ]),
    props_clean_jpeg(),
    props_clean_gif(),
    props_clean_webp(),
    b"II*\x00\x08\x00\x00\x00\x00\x00",
    b"MM\x00*\x00\x00\x00\x08\x00\x00",
    b"\x78\x9c\x03\x00\x00\x00\x00\x01",
    @utf8.encode(make_xmp_packet(label)),
    @utf8.encode(label_to_json(label, outer=true)),
    @utf8.encode(label_to_json(label, outer=false)),
  ]
  for
    base in [
      minimal_png(),
      props_clean_jpeg(),
      props_clean_gif(),
      props_clean_webp(),
    ] {
    match write_xmp_label(base, label, false) {
      Ok(written) => samples.push(written)
      Err(_) => ()
    }
  }
  samples
}

///|
fn props_fuzz_case(
  lcg : PropsLcg,
  index : Int32,
  corpus : Array[Bytes],
) -> Bytes {
  match index % 6 {
    0 => lcg.bytes(lcg.next_below(1024))
    1 => {
      // Seed-based mutation: truncation, bit flips, byte insertion, or splicing.
      let base = corpus[lcg.next_below(corpus.length())].to_array()
      let keep = if lcg.next_below(4) == 0 {
        lcg.next_below(base.length() + 1)
      } else {
        base.length()
      }
      let mutated : Array[Byte] = []
      for i in 0..<keep {
        mutated.push(base[i])
      }
      let flips = 1 + lcg.next_below(8)
      for _ in 0..<flips {
        if !mutated.is_empty() {
          let pos = lcg.next_below(mutated.length())
          mutated[pos] = (mutated[pos].to_int() ^ (1 + lcg.next_below(255))).to_byte()
        }
      }
      if lcg.next_below(2) == 0 {
        let extra = lcg.bytes(lcg.next_below(64)).to_array()
        for byte in extra {
          mutated.push(byte)
        }
      }
      Bytes::from_array(mutated)
    }
    2 => {
      // Forced container magic prefix plus random body.
      let prefixes = [
        b"\x89PNG\r\n\x1a\n", b"\xff\xd8\xff\xe1", b"GIF89a", b"RIFF\x24\x00\x00\x00WEBP",
        b"II*\x00", b"MM\x00*",
      ]
      props_join_bytes([
        prefixes[lcg.next_below(prefixes.length())],
        lcg.bytes(lcg.next_below(768)),
      ])
    }
    3 => {
      // Structured PNG with random chunks, lengths, or AIGC/XMP payloads.
      let chunks : Array[(String, Bytes)] = [
        ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
      ]
      let extra_count = lcg.next_below(5)
      for _ in 0..<extra_count {
        let kind = lcg.next_below(5)
        let chunk_type = match kind {
          0 => "tEXt"
          1 => "iTXt"
          2 => "IDAT"
          3 => "zTXt"
          _ => "tEXt"
        }
        let payload = if kind == 0 {
          b"AIGC\x00" + props_join_bytes([lcg.bytes(lcg.next_below(64))])
        } else if kind == 1 {
          b"XML:com.adobe.xmp\x00\x00\x00\x00\x00" +
          lcg.bytes(lcg.next_below(128))
        } else {
          lcg.bytes(lcg.next_below(128))
        }
        chunks.push((chunk_type, payload))
      }
      chunks.push(("IEND", b""))
      build_png(chunks)
    }
    4 => {
      // Semi-structured XML / JSON / RIFF length fields.
      let fragments = [
        "<x:xmpmeta>", "</x:xmpmeta>", "<rdf:Description", "TC260:AIGC", "</TC260:AIGC>",
        "<TC260:AIGC>", "xmlns:TC260=", "\"AIGC\"", "\"Label\":", "ContentProducer",
        "{\"AIGC\":{}}", "&lt;", "&#0;", "\u0000", "]]>",
      ]
      let sb = StringBuilder(capacity=256)
      let count = lcg.next_below(20)
      for _ in 0..<count {
        sb.write_string(fragments[lcg.next_below(fragments.length())])
      }
      @utf8.encode(sb.to_string())
    }
    _ => {
      // RIFF / TIFF with adversarial declared sizes.
      let raw = lcg.bytes(32 + lcg.next_below(128)).to_array()
      let big : Array[Byte] = [0xff, 0xff, 0xff, 0x7f]
      let at = lcg.next_below(8) * 3
      for i in 0..<4 {
        if at + i < raw.length() {
          raw[at + i] = big[i]
        }
      }
      if raw.length() >= 12 {
        raw[0] = b'R'
        raw[1] = b'I'
        raw[2] = b'F'
        raw[3] = b'F'
        raw[8] = b'W'
        raw[9] = b'E'
        raw[10] = b'B'
        raw[11] = b'P'
      }
      Bytes::from_array(raw)
    }
  }
}

///|
test "props fuzz inspect and container parsers never panic on 2500 cases" {
  let lcg = PropsLcg::{ state: 0x9e3779b97f4a7c15UL, }
  let corpus = props_fuzz_corpus()
  let safe_label = props_valid_label(7)
  let mut executed = 0
  for index in 0..<2500 {
    let bytes = props_fuzz_case(lcg, index, corpus)
    let role : Role = if index % 2 == 0 { Producer } else { Propagator }
    let source = if index % 7 == 0 { "fuzz.tiff" } else { "fuzz.bin" }
    let report = inspect_bytes(bytes, role~, source~)
    // Basic report invariants must hold for every non-panicking parse.
    assert_true(report.error_count >= 0)
    assert_eq(report.file_size, bytes.length())
    ignore(
      inspect_bytes_with_limits(
        bytes,
        ResourceLimits::default(),
        role~,
        source~,
      ),
    )
    ignore(inspect_png_occurrences(bytes, role))
    ignore(inspect_jpeg_occurrences(bytes, role))
    ignore(inspect_webp_occurrences(bytes, role))
    ignore(inspect_gif_occurrences(bytes, role))
    ignore(inspect_tiff_occurrences(bytes, role))
    ignore(extract_tiff_xmp(bytes))
    ignore(parse_png(bytes))
    ignore(zlib_decompress(bytes, max_output=262144))
    ignore(write_xmp_label(bytes, safe_label, index % 2 == 0))
    let text = @utf8.decode(bytes) catch { _ => "" }
    ignore(
      xmp_label_values_with_limits(
        text,
        max_input_chars=65536,
        max_values=64,
        max_depth=16,
      ),
    )
    ignore(parse_aigc_json(text))
    ignore(update_xmp_label(text, safe_label, index % 2 == 0))
    executed += 1
  }
  assert_true(executed >= 2000)
}

///|
fn props_assert_label_eq(
  actual : AigcLabel,
  expected : AigcLabel,
) -> Unit raise {
  assert_eq(actual.label, expected.label)
  assert_eq(actual.content_producer, expected.content_producer)
  assert_eq(actual.produce_id, expected.produce_id)
  assert_eq(actual.reserved_code1, expected.reserved_code1)
  assert_eq(actual.content_propagator, expected.content_propagator)
  assert_eq(actual.propagate_id, expected.propagate_id)
  assert_eq(actual.reserved_code2, expected.reserved_code2)
}

///|
fn props_check_roundtrip(
  sample : Bytes,
  lcg : PropsLcg,
  marker : Bytes,
) -> Unit raise {
  for round in 0..<24 {
    let label = if round == 0 {
      props_valid_label(round)
    } else {
      props_random_label(lcg)
    }
    let written = write_xmp_label(sample, label, false)
    guard written is Ok(first_bytes) else {
      fail("initial write_xmp_label failed on synthetic sample")
    }
    let report = inspect_bytes(first_bytes, role=Propagator)
    assert_eq(report.occurrences.length(), 1)
    assert_eq(report.error_count, 0)
    guard report.occurrences[0].label is Some(actual) else {
      fail("written label was not recovered on read-back")
    }
    props_assert_label_eq(actual, label)
    // Exactly one physical XMP packet/chunk/extension must exist in the output.
    assert_eq(props_count_subbytes(first_bytes, marker), 1)

    // Repeating the exact same write must be idempotent (byte-identical and 1 XMP).
    let repeated = write_xmp_label(first_bytes, label, false)
    guard repeated is Ok(second_bytes) else {
      fail("repeated write_xmp_label failed")
    }
    assert_eq(second_bytes, first_bytes)
    assert_eq(props_count_subbytes(second_bytes, marker), 1)
    let report2 = inspect_bytes(second_bytes, role=Propagator)
    assert_eq(report2.occurrences.length(), 1)
    guard report2.occurrences[0].label is Some(actual2) else {
      fail("repeated write lost label")
    }
    props_assert_label_eq(actual2, label)
  }
}

///|
test "props PNG/JPEG/GIF/WebP write-read roundtrip, single XMP, and idempotency" {
  let lcg = PropsLcg::{ state: 0x123456789abcdef0UL, }
  props_check_roundtrip(minimal_png(), lcg, b"XML:com.adobe.xmp")
  props_check_roundtrip(
    props_clean_jpeg(),
    lcg,
    b"http://ns.adobe.com/xap/1.0/\x00",
  )
  props_check_roundtrip(props_clean_gif(), lcg, b"XMP DataXMP")
  props_check_roundtrip(props_clean_webp(), lcg, b"XMP ")
}

///|
test "props explicit dedupe consolidates mutated multi-label containers to one XMP" {
  let lcg = PropsLcg::{ state: 0xdeadbeefcafebabeUL, }
  let label = props_valid_label(42)
  let png_base = minimal_png()
  let t1 = b"AIGC\x00" + @utf8.encode(label_to_json(label, outer=true))
  let t2 = b"AIGC\x00" +
    @utf8.encode(label_to_json(props_valid_label(43), outer=true))
  let duplicated_png = build_png([
    ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
    ("tEXt", t1),
    ("tEXt", t2),
    ("IEND", b""),
  ])
  let before = inspect_bytes(duplicated_png)
  assert_eq(before.occurrences.length(), 2)
  guard write_xmp_label(duplicated_png, label, true) is Ok(deduped) else {
    fail("expected dedupe write to succeed")
  }
  let after = inspect_bytes(deduped, role=Propagator)
  assert_eq(after.occurrences.length(), 1)
  assert_eq(props_count_subbytes(deduped, b"XML:com.adobe.xmp"), 1)
  // Random surrounding padding with valid inner containers still parses safely.
  for _ in 0..<64 {
    let pad = lcg.bytes(lcg.next_below(32))
    ignore(inspect_bytes(props_join_bytes([pad, png_base, pad])))
  }
}
