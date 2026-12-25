///|
priv suberror InflateError {
  InflateError(String)
}

///|
priv struct BitReader {
  data : Bytes
  limit : Int32
  mut pos : Int32
  mut bit_buffer : UInt32
  mut bit_count : Int32
}

///|
fn BitReader::new(data : Bytes, start : Int32, limit : Int32) -> BitReader {
  { data, limit, pos: start, bit_buffer: 0U, bit_count: 0, }
}

///|
fn BitReader::read_bits(
  self : BitReader,
  count : Int32,
) -> Int32 raise InflateError {
  guard count >= 0 && count <= 16 else {
    raise InflateError("invalid internal bit count")
  }
  let mut buffer = self.bit_buffer
  while self.bit_count < count {
    guard self.pos < self.limit else {
      raise InflateError("truncated deflate stream")
    }
    buffer = buffer | (self.data[self.pos].to_uint() << self.bit_count)
    self.pos += 1
    self.bit_count += 8
  }
  let mask = (1U << count) - 1U
  let value = buffer & mask
  self.bit_buffer = buffer >> count
  self.bit_count -= count
  value.reinterpret_as_int()
}

///|
fn BitReader::align_to_byte(self : BitReader) -> Unit {
  self.bit_buffer = 0U
  self.bit_count = 0
}

///|
priv struct Huffman {
  counts : FixedArray[Int32]
  symbols : FixedArray[Int32]
  empty : Bool
}

///|
fn Huffman::from_lengths(
  lengths : Array[Int32],
  allow_empty~ : Bool,
  allow_single~ : Bool,
) -> Huffman raise InflateError {
  let counts = FixedArray::make(16, 0)
  let mut used = 0
  for length in lengths {
    guard length >= 0 && length <= 15 else {
      raise InflateError("invalid Huffman code length")
    }
    if length > 0 {
      counts[length] += 1
      used += 1
    }
  }
  if used == 0 {
    guard allow_empty else { raise InflateError("empty Huffman tree") }
    return { counts, symbols: FixedArray::make(0, 0), empty: true, }
  }
  let mut left = 1
  for length in 1..<16 {
    left = (left << 1) - counts[length]
    guard left >= 0 else { raise InflateError("over-subscribed Huffman tree") }
  }
  let single = allow_single && used == 1 && counts[1] == 1
  guard left == 0 || single else {
    raise InflateError("incomplete Huffman tree")
  }
  let offsets = FixedArray::make(16, 0)
  for length in 1..<15 {
    offsets[length + 1] = offsets[length] + counts[length]
  }
  let symbols = FixedArray::make(used, 0)
  for symbol in 0..<lengths.length() {
    let length = lengths[symbol]
    if length > 0 {
      symbols[offsets[length]] = symbol
      offsets[length] += 1
    }
  }
  { counts, symbols, empty: false, }
}

///|
fn Huffman::decode(
  self : Huffman,
  reader : BitReader,
) -> Int32 raise InflateError {
  guard !self.empty else {
    raise InflateError("distance code used with an empty distance tree")
  }
  let mut code = 0
  let mut first = 0
  let mut index = 0
  for length in 1..<16 {
    code = code | reader.read_bits(1)
    let count = self.counts[length]
    if code >= first && code - first < count {
      let symbol_index = index + code - first
      guard symbol_index >= 0 && symbol_index < self.symbols.length() else {
        raise InflateError("invalid Huffman symbol index")
      }
      return self.symbols[symbol_index]
    }
    index += count
    first = (first + count) << 1
    code = code << 1
  }
  raise InflateError("invalid Huffman code")
}

///|
let length_bases : FixedArray[Int32] = [
  3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83,
  99, 115, 131, 163, 195, 227, 258,
]

///|
let length_extras : FixedArray[Int32] = [
  0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5,
  5, 0,
]

///|
let distance_bases : FixedArray[Int32] = [
  1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769,
  1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577,
]

///|
let distance_extras : FixedArray[Int32] = [
  0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11,
  12, 12, 13, 13,
]

///|
let code_length_order : FixedArray[Int32] = [
  16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15,
]

///|
fn fixed_trees() -> (Huffman, Huffman) raise InflateError {
  let literal_lengths = Array::make(288, 0)
  for i in 0..<144 {
    literal_lengths[i] = 8
  }
  for i in 144..<256 {
    literal_lengths[i] = 9
  }
  for i in 256..<280 {
    literal_lengths[i] = 7
  }
  for i in 280..<288 {
    literal_lengths[i] = 8
  }
  let distance_lengths = Array::make(32, 5)
  (
    Huffman::from_lengths(
      literal_lengths,
      allow_empty=false,
      allow_single=false,
    ),
    Huffman::from_lengths(
      distance_lengths,
      allow_empty=false,
      allow_single=false,
    ),
  )
}

///|
fn dynamic_trees(reader : BitReader) -> (Huffman, Huffman) raise InflateError {
  let literal_count = reader.read_bits(5) + 257
  let distance_count = reader.read_bits(5) + 1
  let code_count = reader.read_bits(4) + 4
  guard literal_count <= 286 && distance_count <= 30 else {
    raise InflateError("too many literal/length or distance codes")
  }
  let code_lengths = Array::make(19, 0)
  for i in 0..<code_count {
    code_lengths[code_length_order[i]] = reader.read_bits(3)
  }
  let code_tree = Huffman::from_lengths(
    code_lengths,
    allow_empty=false,
    allow_single=false,
  )
  let total = literal_count + distance_count
  let lengths = Array::make(total, 0)
  let mut index = 0
  while index < total {
    let symbol = code_tree.decode(reader)
    if symbol < 16 {
      lengths[index] = symbol
      index += 1
    } else {
      let mut value = 0
      let repeat = if symbol == 16 {
        guard index > 0 else {
          raise InflateError("code-length repeat has no previous value")
        }
        value = lengths[index - 1]
        3 + reader.read_bits(2)
      } else if symbol == 17 {
        3 + reader.read_bits(3)
      } else if symbol == 18 {
        11 + reader.read_bits(7)
      } else {
        raise InflateError("invalid code-length symbol")
      }
      guard repeat <= total - index else {
        raise InflateError("code-length repeat exceeds the declared trees")
      }
      for _ in 0..<repeat {
        lengths[index] = value
        index += 1
      }
    }
  }
  let literal_lengths = Array::make(literal_count, 0)
  let distance_lengths = Array::make(distance_count, 0)
  for i in 0..<literal_count {
    literal_lengths[i] = lengths[i]
  }
  for i in 0..<distance_count {
    distance_lengths[i] = lengths[literal_count + i]
  }
  guard literal_lengths[256] > 0 else {
    raise InflateError("dynamic literal tree has no end-of-block code")
  }
  (
    Huffman::from_lengths(literal_lengths, allow_empty=false, allow_single=true),
    Huffman::from_lengths(distance_lengths, allow_empty=true, allow_single=true),
  )
}

///|
fn inflate_stored(
  reader : BitReader,
  output : Array[Byte],
  max_output : Int32,
) -> Unit raise InflateError {
  reader.align_to_byte()
  let length = reader.read_bits(16)
  let complement = reader.read_bits(16)
  guard complement == (length ^ 0xFFFF) else {
    raise InflateError("stored block length complement mismatch")
  }
  guard length <= reader.limit - reader.pos else {
    raise InflateError("truncated stored block")
  }
  guard length <= max_output - output.length() else {
    raise InflateError(
      "decompressed output exceeds configured limit of " +
      max_output.to_string() +
      " bytes",
    )
  }
  for _ in 0..<length {
    output.push(reader.data[reader.pos])
    reader.pos += 1
  }
}

///|
fn inflate_huffman_block(
  reader : BitReader,
  output : Array[Byte],
  literal_tree : Huffman,
  distance_tree : Huffman,
  window_size : Int32,
  max_output : Int32,
) -> Unit raise InflateError {
  while true {
    let symbol = literal_tree.decode(reader)
    if symbol < 256 {
      guard output.length() < max_output else {
        raise InflateError(
          "decompressed output exceeds configured limit of " +
          max_output.to_string() +
          " bytes",
        )
      }
      output.push(symbol.to_byte())
    } else if symbol == 256 {
      return
    } else {
      guard symbol >= 257 && symbol <= 285 else {
        raise InflateError("reserved literal/length code")
      }
      let length_index = symbol - 257
      let length = length_bases[length_index] +
        reader.read_bits(length_extras[length_index])
      let distance_symbol = distance_tree.decode(reader)
      guard distance_symbol >= 0 && distance_symbol < 30 else {
        raise InflateError("reserved distance code")
      }
      let distance = distance_bases[distance_symbol] +
        reader.read_bits(distance_extras[distance_symbol])
      guard distance > 0 &&
        distance <= output.length() &&
        distance <= window_size else {
        raise InflateError("distance exceeds the available sliding window")
      }
      guard length <= max_output - output.length() else {
        raise InflateError(
          "decompressed output exceeds configured limit of " +
          max_output.to_string() +
          " bytes",
        )
      }
      for _ in 0..<length {
        let source = output.length() - distance
        output.push(output[source])
      }
    }
  }
}

///|
fn decode_zlib(data : Bytes, max_output : Int32) -> Bytes raise InflateError {
  guard max_output >= 0 else {
    raise InflateError("max_output must be non-negative")
  }
  guard data.length() >= 6 else {
    raise InflateError("zlib stream is shorter than its header and checksum")
  }
  let cmf = data[0].to_int()
  let flags = data[1].to_int()
  guard (cmf & 0x0F) == 8 else {
    raise InflateError("unsupported zlib compression method")
  }
  guard cmf >> 4 <= 7 else { raise InflateError("invalid zlib window size") }
  guard (cmf * 256 + flags) % 31 == 0 else {
    raise InflateError("invalid zlib header check bits")
  }
  guard (flags & 0x20) == 0 else {
    raise InflateError("preset dictionary is not supported")
  }
  let checksum_start = data.length() - 4
  let reader = BitReader::new(data, 2, checksum_start)
  let output : Array[Byte] = []
  let window_size = 1 << ((cmf >> 4) + 8)
  let mut final_block = false
  while !final_block {
    final_block = reader.read_bits(1) == 1
    let block_type = reader.read_bits(2)
    if block_type == 0 {
      inflate_stored(reader, output, max_output)
    } else if block_type == 1 {
      let (literal_tree, distance_tree) = fixed_trees()
      inflate_huffman_block(
        reader, output, literal_tree, distance_tree, window_size, max_output,
      )
    } else if block_type == 2 {
      let (literal_tree, distance_tree) = dynamic_trees(reader)
      inflate_huffman_block(
        reader, output, literal_tree, distance_tree, window_size, max_output,
      )
    } else {
      raise InflateError("reserved deflate block type")
    }
  }
  reader.align_to_byte()
  guard reader.pos == checksum_start else {
    raise InflateError("trailing bytes after the final deflate block")
  }
  let expected = (data[checksum_start].to_uint() << 24) |
    (data[checksum_start + 1].to_uint() << 16) |
    (data[checksum_start + 2].to_uint() << 8) |
    data[checksum_start + 3].to_uint()
  let decoded = Bytes::from_array(output)
  let actual = adler32(decoded)
  guard actual == expected else {
    raise InflateError(
      "zlib Adler-32 checksum mismatch: actual=" +
      actual.to_string(radix=16) +
      ", expected=" +
      expected.to_string(radix=16) +
      ", length=" +
      decoded.length().to_string(),
    )
  }
  decoded
}

///|
/// Compute the Adler-32 checksum used by zlib streams.
///
/// The checksum is returned as an unsigned 32-bit integer. For empty input,
/// the result is `1`.
pub fn adler32(data : Bytes) -> UInt32 {
  let mut a = 1U
  let mut b = 0U
  for i in 0..<data.length() {
    a = (a + data[i].to_uint()) % 65521U
    b = (b + a) % 65521U
  }
  (b << 16) | a
}

///|
/// Compute the IEEE CRC-32 checksum of a byte sequence.
///
/// This is the CRC-32 variant used by gzip, PNG, and many other formats. For
/// empty input, the result is `0`.
pub fn crc32(data : Bytes) -> UInt32 {
  let mut crc = 0xFFFFFFFFU
  for i in 0..<data.length() {
    crc = crc ^ data[i].to_uint()
    for _ in 0..<8 {
      crc = if (crc & 1U) != 0U { (crc >> 1) ^ 0xEDB88320U } else { crc >> 1 }
    }
  }
  crc ^ 0xFFFFFFFFU
}

///|
/// Decompress a complete zlib-wrapped DEFLATE stream.
///
/// Stored, fixed-Huffman, and dynamic-Huffman blocks are supported, including
/// overlapping back-references into the 32 KiB sliding window. The Adler-32
/// trailer is verified. Malformed, truncated, checksummed-invalid, and trailing
/// inputs return `Err` rather than panicking. Streams requiring a preset
/// dictionary also return an explicit `Err` because dictionaries are not
/// supported. Output growth stops as soon as it would exceed `max_output`
/// (default 16 MiB), returning `Err` before allocating beyond the budget.
pub fn zlib_decompress(
  data : Bytes,
  max_output~ : Int32 = 16777216,
) -> Result[Bytes, String] {
  Ok(decode_zlib(data, max_output)) catch {
    InflateError(message) => Err(message)
  }
}
