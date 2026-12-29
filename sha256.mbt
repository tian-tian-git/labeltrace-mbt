///|
let sha256_round_constants : FixedArray[UInt32] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U, 0x923f82a4U,
  0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U, 0x72be5d74U, 0x80deb1feU,
  0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU,
  0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU, 0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U,
  0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU,
  0x53380d13U, 0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U, 0x19a4c116U,
  0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
  0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U, 0x90befffaU, 0xa4506cebU, 0xbef9a3f7U,
  0xc67178f2U,
]

///|
let sha256_initial_state : FixedArray[UInt32] = [
  0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU, 0x510e527fU, 0x9b05688cU, 0x1f83d9abU,
  0x5be0cd19U,
]

///|
fn sha256_rotr(value : UInt32, bits : Int32) -> UInt32 {
  (value >> bits) | (value << (32 - bits))
}

///|
fn sha256_compress(state : Array[UInt32], block : Bytes, base : Int32) -> Unit {
  let w : Array[UInt32] = Array::make(64, 0U)
  for i in 0..<16 {
    let p = base + i * 4
    w[i] = (block[p].to_uint() << 24) |
      (block[p + 1].to_uint() << 16) |
      (block[p + 2].to_uint() << 8) |
      block[p + 3].to_uint()
  }
  for i in 16..<64 {
    let s0 = sha256_rotr(w[i - 15], 7) ^
      sha256_rotr(w[i - 15], 18) ^
      (w[i - 15] >> 3)
    let s1 = sha256_rotr(w[i - 2], 17) ^
      sha256_rotr(w[i - 2], 19) ^
      (w[i - 2] >> 10)
    w[i] = w[i - 16] + s0 + w[i - 7] + s1
  }
  let mut a = state[0]
  let mut b = state[1]
  let mut c = state[2]
  let mut d = state[3]
  let mut e = state[4]
  let mut f = state[5]
  let mut g = state[6]
  let mut h = state[7]
  for i in 0..<64 {
    let big_s1 = sha256_rotr(e, 6) ^ sha256_rotr(e, 11) ^ sha256_rotr(e, 25)
    let ch = (e & f) ^ ((e ^ 0xffffffffU) & g)
    let temp1 = h + big_s1 + ch + sha256_round_constants[i] + w[i]
    let big_s0 = sha256_rotr(a, 2) ^ sha256_rotr(a, 13) ^ sha256_rotr(a, 22)
    let maj = (a & b) ^ (a & c) ^ (b & c)
    let temp2 = big_s0 + maj
    h = g
    g = f
    f = e
    e = d + temp1
    d = c
    c = b
    b = a
    a = temp1 + temp2
  }
  state[0] = state[0] + a
  state[1] = state[1] + b
  state[2] = state[2] + c
  state[3] = state[3] + d
  state[4] = state[4] + e
  state[5] = state[5] + f
  state[6] = state[6] + g
  state[7] = state[7] + h
}

///|
/// Computes the lowercase hex SHA-256 digest (FIPS 180-4) in pure MoonBit.
///
/// Streams 64-byte blocks directly from `data` and only allocates a small
/// padding tail of at most 128 bytes.
pub fn sha256_hex(data : Bytes) -> String {
  let state : Array[UInt32] = []
  for value in sha256_initial_state {
    state.push(value)
  }
  let rem = data.length() % 64
  let aligned = data.length() - rem
  for offset in 0..<(aligned / 64) {
    sha256_compress(state, data, offset * 64)
  }
  let tail : Array[Byte] = []
  for index in aligned..<data.length() {
    tail.push(data[index])
  }
  tail.push(b'\x80')
  while tail.length() % 64 != 56 {
    tail.push(b'\x00')
  }
  let bit_length = data.length().to_uint64() * 8UL
  for shift in [56, 48, 40, 32, 24, 16, 8, 0] {
    tail.push(((bit_length >> shift) & 0xffUL).to_byte())
  }
  let tail_bytes = Bytes::from_array(tail)
  for offset in 0..<(tail_bytes.length() / 64) {
    sha256_compress(state, tail_bytes, offset * 64)
  }
  let hex = "0123456789abcdef"
  let output = StringBuilder(capacity=64)
  for word in state {
    for shift in [28, 24, 20, 16, 12, 8, 4, 0] {
      let nibble = ((word >> shift) & 0xfU).reinterpret_as_int()
      output.write_char(hex.get_char(nibble).unwrap())
    }
  }
  output.to_string()
}
