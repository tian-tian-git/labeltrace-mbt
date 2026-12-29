///|
/// A JSON value represented without external dependencies.
#derive(Eq)
pub(all) enum JsonValue {
  Null
  Bool(Bool)
  Number(Double)
  String(String)
  Array(Array[JsonValue])
  Object(Array[(String, JsonValue)])
}

///|
priv suberror JsonParseFailure {
  JsonParseFailure(String)
}

///|
priv struct JsonParser {
  input : String
  mut pos : Int32
}

///|
fn JsonParser::failure(self : JsonParser, message : String) -> JsonParseFailure {
  JsonParseFailure(message + " at offset " + self.pos.to_string())
}

///|
fn JsonParser::skip_whitespace(self : JsonParser) -> Unit {
  while self.pos < self.input.length() {
    match self.input.unsafe_get(self.pos) {
      ' ' | '\t' | '\r' | '\n' => self.pos += 1
      _ => break
    }
  }
}

///|
fn JsonParser::consume_literal(
  self : JsonParser,
  literal : String,
) -> Unit raise JsonParseFailure {
  let end = self.pos + literal.length()
  if end > self.input.length() || self.input[self.pos:end].to_owned() != literal {
    raise self.failure("Invalid literal")
  }
  self.pos = end
}

///|
fn JsonParser::expect(
  self : JsonParser,
  expected : Char,
) -> Unit raise JsonParseFailure {
  if self.pos >= self.input.length() ||
    self.input.unsafe_get(self.pos) != expected.to_int().to_uint16() {
    raise self.failure("Expected '" + expected.to_string() + "'")
  }
  self.pos += 1
}

///|
fn hex_value(unit : UInt16) -> Int32? {
  match unit {
    '0'..<='9' => Some(unit.to_int() - '0'.to_int())
    'a'..<='f' => Some(unit.to_int() - 'a'.to_int() + 10)
    'A'..<='F' => Some(unit.to_int() - 'A'.to_int() + 10)
    _ => None
  }
}

///|
fn JsonParser::parse_hex4(self : JsonParser) -> Int32 raise JsonParseFailure {
  if self.pos + 4 > self.input.length() {
    raise self.failure("Incomplete Unicode escape")
  }
  let mut value = 0
  for _ in 0..<4 {
    match hex_value(self.input.unsafe_get(self.pos)) {
      Some(digit) => {
        value = value * 16 + digit
        self.pos += 1
      }
      None => raise self.failure("Invalid hexadecimal Unicode escape")
    }
  }
  value
}

///|
fn JsonParser::write_unicode_escape(
  self : JsonParser,
  output : StringBuilder,
) -> Unit raise JsonParseFailure {
  let first = self.parse_hex4()
  let code = if first >= 0xd800 && first <= 0xdbff {
    if self.pos + 2 > self.input.length() ||
      self.input.unsafe_get(self.pos) != '\\' ||
      self.input.unsafe_get(self.pos + 1) != 'u' {
      raise self.failure(
        "Leading surrogate must be followed by a trailing surrogate",
      )
    }
    self.pos += 2
    let second = self.parse_hex4()
    if second < 0xdc00 || second > 0xdfff {
      raise self.failure("Invalid trailing surrogate")
    }
    0x10000 + (first - 0xd800) * 0x400 + (second - 0xdc00)
  } else if first >= 0xdc00 && first <= 0xdfff {
    raise self.failure("Unexpected trailing surrogate")
  } else {
    first
  }
  match code.to_char() {
    Some(c) => output.write_char(c)
    None => raise self.failure("Invalid Unicode scalar value")
  }
}

///|
fn JsonParser::parse_string(self : JsonParser) -> String raise JsonParseFailure {
  self.expect('"')
  let output = StringBuilder(capacity=16)
  while self.pos < self.input.length() {
    let c = match self.input.get_char(self.pos) {
      Some(value) => value
      None => raise self.failure("Invalid UTF-16 surrogate in string")
    }
    self.pos += c.utf16_len()
    match c {
      '"' => return output.to_string()
      '\\' => {
        if self.pos >= self.input.length() {
          raise self.failure("Incomplete escape sequence")
        }
        let escaped = match self.input.get_char(self.pos) {
          Some(value) => value
          None => raise self.failure("Invalid character after escape")
        }
        self.pos += escaped.utf16_len()
        match escaped {
          '"' => output.write_char('"')
          '\\' => output.write_char('\\')
          '/' => output.write_char('/')
          'b' => output.write_char('\b')
          'f' => output.write_char('\f')
          'n' => output.write_char('\n')
          'r' => output.write_char('\r')
          't' => output.write_char('\t')
          'u' => self.write_unicode_escape(output)
          _ => raise self.failure("Invalid escape sequence")
        }
      }
      _ => {
        if c.to_int() < 0x20 {
          raise self.failure("Unescaped control character in string")
        }
        output.write_char(c)
      }
    }
  }
  raise self.failure("Unterminated string")
}

///|
fn JsonParser::parse_number(self : JsonParser) -> Double raise JsonParseFailure {
  let start = self.pos
  if self.input.unsafe_get(self.pos) == '-' {
    self.pos += 1
    if self.pos >= self.input.length() {
      raise self.failure("Incomplete number")
    }
  }
  match self.input.unsafe_get(self.pos) {
    '0' => self.pos += 1
    '1'..<='9' => {
      self.pos += 1
      while self.pos < self.input.length() &&
            self.input.unsafe_get(self.pos) is ('0'..<='9') {
        self.pos += 1
      }
    }
    _ => raise self.failure("Expected an integer part")
  }
  if self.pos < self.input.length() && self.input.unsafe_get(self.pos) == '.' {
    self.pos += 1
    let fraction_start = self.pos
    while self.pos < self.input.length() &&
          self.input.unsafe_get(self.pos) is ('0'..<='9') {
      self.pos += 1
    }
    if self.pos == fraction_start {
      raise self.failure("Expected a digit after the decimal point")
    }
  }
  if self.pos < self.input.length() &&
    (
      self.input.unsafe_get(self.pos) == 'e' ||
      self.input.unsafe_get(self.pos) == 'E'
    ) {
    self.pos += 1
    if self.pos < self.input.length() &&
      (
        self.input.unsafe_get(self.pos) == '+' ||
        self.input.unsafe_get(self.pos) == '-'
      ) {
      self.pos += 1
    }
    let exponent_start = self.pos
    while self.pos < self.input.length() &&
          self.input.unsafe_get(self.pos) is ('0'..<='9') {
      self.pos += 1
    }
    if self.pos == exponent_start {
      raise self.failure("Expected a digit in the exponent")
    }
  }
  let negative = self.input.unsafe_get(start) == '-'
  let mut mantissa = 0UL
  let mut retained_digits = 0
  let mut extra_integer_digits = 0
  let mut dropped_fraction_digits = 0
  let mut fractional_digits = 0
  let mut explicit_exponent = 0
  let mut exponent_negative = false
  let mut in_fraction = false
  let mut in_exponent = false
  for i in start..<self.pos {
    let unit = self.input.unsafe_get(i)
    match unit {
      'e' | 'E' => in_exponent = true
      '.' => in_fraction = true
      '+' | '-' => if in_exponent && unit == '-' { exponent_negative = true }
      '0'..<='9' => {
        let digit = unit.to_int() - '0'.to_int()
        if in_exponent {
          if explicit_exponent < 100000 {
            explicit_exponent = (explicit_exponent * 10 + digit).min(100000)
          }
        } else {
          if in_fraction {
            fractional_digits += 1
          }
          if digit != 0 || mantissa != 0UL {
            if retained_digits < 19 {
              mantissa = mantissa * 10UL + digit.to_uint64()
              retained_digits += 1
            } else if in_fraction {
              dropped_fraction_digits += 1
            } else {
              extra_integer_digits += 1
            }
          }
        }
      }
      _ => ()
    }
  }
  let exponent = (if exponent_negative {
      -explicit_exponent
    } else {
      explicit_exponent
    }) +
    extra_integer_digits +
    dropped_fraction_digits -
    fractional_digits
  let significand = mantissa.to_double()
  let magnitude = if significand == 0.0 {
    0.0
  } else if exponent >= 0 {
    significand * json_pow10(exponent)
  } else {
    let scale = -exponent
    if scale > 308 {
      significand * 1.0e-300 / json_pow10(scale - 300)
    } else {
      significand / json_pow10(scale)
    }
  }
  let number = if negative { -magnitude } else { magnitude }
  if number.is_finite() {
    number
  } else {
    raise JsonParseFailure(
      "Number is outside the finite Double range at offset " + start.to_string(),
    )
  }
}

///|
fn json_pow10(exponent : Int32) -> Double {
  let mut result = 1.0
  let mut base = 10.0
  let mut remaining = exponent
  while remaining > 0 {
    if remaining % 2 == 1 {
      result *= base
    }
    remaining /= 2
    if remaining > 0 {
      base *= base
    }
  }
  result
}

///|
fn JsonParser::parse_array(
  self : JsonParser,
  depth : Int32,
) -> JsonValue raise JsonParseFailure {
  self.expect('[')
  let values : Array[JsonValue] = []
  self.skip_whitespace()
  if self.pos < self.input.length() && self.input.unsafe_get(self.pos) == ']' {
    self.pos += 1
    return Array(values)
  }
  for ;; {
    values.push(self.parse_value(depth))
    self.skip_whitespace()
    if self.pos >= self.input.length() {
      raise self.failure("Unterminated array")
    }
    match self.input.unsafe_get(self.pos) {
      ']' => {
        self.pos += 1
        return Array(values)
      }
      ',' => self.pos += 1
      _ => raise self.failure("Expected ',' or ']' in array")
    }
  }
  panic()
}

///|
fn JsonParser::parse_object(
  self : JsonParser,
  depth : Int32,
) -> JsonValue raise JsonParseFailure {
  self.expect('{')
  let members : Array[(String, JsonValue)] = []
  self.skip_whitespace()
  if self.pos < self.input.length() && self.input.unsafe_get(self.pos) == '}' {
    self.pos += 1
    return Object(members)
  }
  for ;; {
    self.skip_whitespace()
    let key = self.parse_string()
    for entry in members {
      if entry.0 == key {
        raise self.failure("Duplicate object key: " + key)
      }
    }
    self.skip_whitespace()
    self.expect(':')
    let value = self.parse_value(depth)
    members.push((key, value))
    self.skip_whitespace()
    if self.pos >= self.input.length() {
      raise self.failure("Unterminated object")
    }
    match self.input.unsafe_get(self.pos) {
      '}' => {
        self.pos += 1
        return Object(members)
      }
      ',' => self.pos += 1
      _ => raise self.failure("Expected ',' or '}' in object")
    }
  }
  panic()
}

///|
fn JsonParser::parse_value(
  self : JsonParser,
  depth : Int32,
) -> JsonValue raise JsonParseFailure {
  if depth > 512 {
    raise self.failure("JSON nesting depth exceeds 512")
  }
  self.skip_whitespace()
  if self.pos >= self.input.length() {
    raise self.failure("Expected a JSON value")
  }
  match self.input.unsafe_get(self.pos) {
    'n' => {
      self.consume_literal("null")
      Null
    }
    't' => {
      self.consume_literal("true")
      Bool(true)
    }
    'f' => {
      self.consume_literal("false")
      Bool(false)
    }
    '"' => String(self.parse_string())
    '[' => self.parse_array(depth + 1)
    '{' => self.parse_object(depth + 1)
    '-' | '0'..<='9' => Number(self.parse_number())
    _ => raise self.failure("Unexpected character")
  }
}

///|
/// Parses one complete JSON document, rejecting malformed input and duplicates.
pub fn parse_json(text : String) -> Result[JsonValue, String] {
  let parser = JsonParser::{ input: text, pos: 0, }
  try {
    let value = parser.parse_value(0)
    parser.skip_whitespace()
    if parser.pos != text.length() {
      raise parser.failure("Trailing characters after JSON value")
    }
    value
  } catch {
    JsonParseFailure(message) => Err(message)
  } noraise {
    value => Ok(value)
  }
}

///|
fn write_json_string(output : StringBuilder, value : String) -> Unit {
  let hex = "0123456789abcdef"
  output.write_char('"')
  for c in value {
    match c {
      '"' => output.write_string("\\\"")
      '\\' => output.write_string("\\\\")
      '\b' => output.write_string("\\b")
      '\f' => output.write_string("\\f")
      '\n' => output.write_string("\\n")
      '\r' => output.write_string("\\r")
      '\t' => output.write_string("\\t")
      _ =>
        if c.to_int() < 0x20 {
          let code = c.to_int()
          output.write_string("\\u00")
          output.write_char(hex.get_char((code >> 4) & 0xf).unwrap())
          output.write_char(hex.get_char(code & 0xf).unwrap())
        } else {
          output.write_char(c)
        }
    }
  }
  output.write_char('"')
}

///|
fn write_json_value(output : StringBuilder, value : JsonValue) -> Unit {
  match value {
    Null => output.write_string("null")
    Bool(true) => output.write_string("true")
    Bool(false) => output.write_string("false")
    Number(number) =>
      if number.is_finite() {
        output.write_string(number.to_string())
      } else {
        output.write_string("null")
      }
    String(string) => write_json_string(output, string)
    Array(values) => {
      output.write_char('[')
      for i in 0..<values.length() {
        if i > 0 {
          output.write_char(',')
        }
        write_json_value(output, values[i])
      }
      output.write_char(']')
    }
    Object(members) => {
      output.write_char('{')
      for i in 0..<members.length() {
        if i > 0 {
          output.write_char(',')
        }
        write_json_string(output, members[i].0)
        output.write_char(':')
        write_json_value(output, members[i].1)
      }
      output.write_char('}')
    }
  }
}

///|
/// Serializes a JSON value with correct string escaping and stable member order.
pub fn json_stringify(value : JsonValue) -> String {
  let output = StringBuilder(capacity=64)
  write_json_value(output, value)
  output.to_string()
}

///|
/// Gets the first value for a key when the supplied JSON value is an object.
pub fn json_object_get(value : JsonValue, key : String) -> JsonValue? {
  match value {
    Object(members) => {
      for entry in members {
        if entry.0 == key {
          return Some(entry.1)
        }
      }
      None
    }
    _ => None
  }
}

///|
/// Serializes a label in stable seven-field order, optionally wrapped in `AIGC`.
pub fn label_to_json(label : AigcLabel, outer~ : Bool = false) -> String {
  let inner = Object([
    ("Label", String(label.label)),
    ("ContentProducer", String(label.content_producer)),
    ("ProduceID", String(label.produce_id)),
    ("ReservedCode1", String(label.reserved_code1)),
    ("ContentPropagator", String(label.content_propagator)),
    ("PropagateID", String(label.propagate_id)),
    ("ReservedCode2", String(label.reserved_code2)),
  ])
  if outer {
    json_stringify(Object([("AIGC", inner)]))
  } else {
    json_stringify(inner)
  }
}

///|
fn json_issue(
  severity : Severity,
  clause : String,
  message : String,
  location : String,
) -> Issue {
  { severity, clause, message, location, }
}

///|
fn find_aigc(value : JsonValue) -> (JsonValue, Bool)? {
  match value {
    Object(members) => {
      for entry in members {
        if entry.0 == "AIGC" {
          return Some((entry.1, false))
        }
        if entry.0 == "aigc" {
          return Some((entry.1, true))
        }
      }
      for entry in members {
        match find_aigc(entry.1) {
          Some(found) => return Some(found)
          None => ()
        }
      }
      None
    }
    Array(values) => {
      for child in values {
        match find_aigc(child) {
          Some(found) => return Some(found)
          None => ()
        }
      }
      None
    }
    _ => None
  }
}

///|
fn extract_label_field(
  object : JsonValue,
  name : String,
  issues : Array[Issue],
) -> String {
  match json_object_get(object, name) {
    Some(String(value)) => value
    Some(_) => {
      issues.push(
        json_issue(
          Error,
          "GB 45438-2025 Annex E b)",
          "Field must be a JSON string; an empty fallback is retained for reporting.",
          name,
        ),
      )
      ""
    }
    None => {
      issues.push(
        json_issue(
          Error,
          "GB 45438-2025 Annex E b)",
          "Required seven-field JSON member is missing; an empty fallback is retained.",
          name,
        ),
      )
      ""
    }
  }
}

///|
fn parse_label_object(object : JsonValue, issues : Array[Issue]) -> AigcLabel {
  let label = extract_label_field(object, "Label", issues)
  let content_producer = extract_label_field(object, "ContentProducer", issues)
  let produce_id = extract_label_field(object, "ProduceID", issues)
  let reserved_code1 = extract_label_field(object, "ReservedCode1", issues)
  let content_propagator = extract_label_field(
    object, "ContentPropagator", issues,
  )
  let propagate_id = extract_label_field(object, "PropagateID", issues)
  let reserved_code2 = extract_label_field(object, "ReservedCode2", issues)
  {
    label,
    content_producer,
    produce_id,
    reserved_code1,
    content_propagator,
    propagate_id,
    reserved_code2,
  }
}

///|
/// Parses GB outer `AIGC` JSON or the TC260 XMP inner seven-field JSON form.
///
/// Outer wrappers are searched recursively. Lowercase `aigc` is accepted with a
/// warning. Recoverable field errors retain a best-effort label for reporting.
pub fn parse_aigc_json(text : String) -> LabelParseResult {
  match parse_json(text) {
    Err(message) =>
      {
        label: None,
        issues: [
          json_issue(Error, "RFC 8259", "Invalid AIGC JSON: " + message, "$"),
        ],
        encoding: XmpInnerJson,
      }
    Ok(root) => {
      let issues : Array[Issue] = []
      let mut encoding = XmpInnerJson
      let mut object = root
      match find_aigc(root) {
        Some((found, lowercase)) => {
          encoding = GbOuterJson
          object = found
          if lowercase {
            issues.push(
              json_issue(
                Warning,
                "GB 45438-2025 Annex E b)",
                "Lowercase aigc is accepted for compatibility, but the standard key is AIGC.",
                "aigc",
              ),
            )
          }
        }
        None => ()
      }
      match object {
        Object(_) =>
          { label: Some(parse_label_object(object, issues)), issues, encoding, }
        _ => {
          issues.push(
            json_issue(
              Error,
              "GB 45438-2025 Annex E b)",
              "The AIGC value must be an object containing seven string fields.",
              if encoding is GbOuterJson {
                "AIGC"
              } else {
                "$"
              },
            ),
          )
          { label: None, issues, encoding, }
        }
      }
    }
  }
}
