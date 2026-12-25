///|
fn json_valid_label() -> AigcLabel {
  AigcLabel::new("1", "producer", "produce-1", "producer", "produce-1")
}

///|
fn decoded_string(text : String) -> String {
  match parse_json(text) {
    Ok(JsonValue::String(value)) => value
    _ => "<parse-error>"
  }
}

///|
fn decoded_number(text : String) -> Double {
  match parse_json(text) {
    Ok(JsonValue::Number(value)) => value
    _ => -999999.0
  }
}

///|
test "parse JSON null" {
  assert_true(parse_json("null") is Ok(JsonValue::Null))
}

///|
test "parse JSON true" {
  assert_true(parse_json("true") is Ok(JsonValue::Bool(true)))
}

///|
test "parse JSON false" {
  assert_true(parse_json("false") is Ok(JsonValue::Bool(false)))
}

///|
test "parse integer number" {
  assert_eq(decoded_number("123"), 123.0)
}

///|
test "parse negative fractional exponent number" {
  assert_eq(decoded_number("-1.25e2"), -125.0)
}

///|
test "parse small negative exponent number" {
  assert_eq(decoded_number("1e-3"), 0.001)
}

///|
test "parse tiny decimal with many leading fractional zeros" {
  assert_eq(decoded_number("0.00000000000000000001"), 1.0e-20)
}

///|
test "parse long decimal without losing integer magnitude" {
  assert_eq(decoded_number("1.2345678901234567890123"), 1.2345678901234567)
}

///|
test "parse extreme exponent without premature underflow" {
  assert_eq(decoded_number("1000000000000000000e-309"), 1.0e-291)
}

///|
test "parse zero with a huge exponent" {
  assert_eq(decoded_number("0e99999"), 0.0)
}

///|
test "reject leading zero number" {
  assert_true(parse_json("01") is Err(_))
}

///|
test "reject incomplete fraction" {
  assert_true(parse_json("1.") is Err(_))
}

///|
test "reject incomplete exponent" {
  assert_true(parse_json("1e+") is Err(_))
}

///|
test "parse an empty string" {
  assert_eq(decoded_string("\"\""), "")
}

///|
test "parse escaped quote" {
  assert_eq(decoded_string("\"\\\"\""), "\"")
}

///|
test "parse escaped backslash" {
  assert_eq(decoded_string("\"\\\\\""), "\\")
}

///|
test "parse escaped slash" {
  assert_eq(decoded_string("\"\\/\""), "/")
}

///|
test "parse backspace escape" {
  assert_eq(decoded_string("\"\\b\""), "\b")
}

///|
test "parse form feed escape" {
  assert_eq(decoded_string("\"\\f\""), "\f")
}

///|
test "parse newline escape" {
  assert_eq(decoded_string("\"\\n\""), "\n")
}

///|
test "parse carriage return escape" {
  assert_eq(decoded_string("\"\\r\""), "\r")
}

///|
test "parse tab escape" {
  assert_eq(decoded_string("\"\\t\""), "\t")
}

///|
test "parse BMP unicode escape" {
  assert_eq(decoded_string("\"\\u4f60\""), "你")
}

///|
test "parse unicode surrogate pair" {
  assert_eq(decoded_string("\"\\uD83D\\uDE00\""), "😀")
}

///|
test "reject lone leading surrogate" {
  assert_true(parse_json("\"\\uD83D\"") is Err(_))
}

///|
test "reject lone trailing surrogate" {
  assert_true(parse_json("\"\\uDE00\"") is Err(_))
}

///|
test "reject invalid unicode hexadecimal digit" {
  assert_true(parse_json("\"\\u12x4\"") is Err(_))
}

///|
test "parse nested arrays and objects" {
  let expected = JsonValue::Object([
    (
      "items",
      JsonValue::Array([
        JsonValue::Number(1.0),
        JsonValue::Object([("ok", JsonValue::Bool(true))]),
      ]),
    ),
  ])
  assert_true(parse_json("{\"items\":[1,{\"ok\":true}]}") == Ok(expected))
}

///|
test "parse empty array and object" {
  assert_true(
    parse_json("[[],{}]") ==
    Ok(JsonValue::Array([JsonValue::Array([]), JsonValue::Object([])])),
  )
}

///|
test "reject trailing JSON characters" {
  assert_true(parse_json("true false") is Err(_))
}

///|
test "reject raw control character in string" {
  assert_true(parse_json("\"bad\nvalue\"") is Err(_))
}

///|
test "reject duplicate object keys" {
  assert_true(parse_json("{\"a\":1,\"a\":2}") is Err(_))
}

///|
test "reject trailing array comma" {
  assert_true(parse_json("[1,]") is Err(_))
}

///|
test "reject trailing object comma" {
  assert_true(parse_json("{\"a\":1,}") is Err(_))
}

///|
test "stringify escapes every special character" {
  let text = "\"\\/\b\f\n\r\t"
  assert_eq(
    json_stringify(JsonValue::String(text)),
    "\"\\\"\\\\/\\b\\f\\n\\r\\t\"",
  )
}

///|
test "stringify escapes a remaining control code" {
  assert_eq(json_stringify(JsonValue::String("\u{0001}")), "\"\\u0001\"")
}

///|
test "JSON value stringify and parse round trip" {
  let value = JsonValue::Object([
    ("text", JsonValue::String("你好\n😀")),
    ("array", JsonValue::Array([JsonValue::Null, JsonValue::Bool(false)])),
  ])
  assert_true(parse_json(json_stringify(value)) == Ok(value))
}

///|
test "json_object_get finds a value" {
  let object = JsonValue::Object([("key", JsonValue::String("value"))])
  match json_object_get(object, "key") {
    Some(JsonValue::String(value)) => assert_eq(value, "value")
    _ => assert_true(false)
  }
}

///|
test "json_object_get rejects a missing key and non object" {
  assert_true(json_object_get(JsonValue::Object([]), "x") is None)
  assert_true(json_object_get(JsonValue::Null, "x") is None)
}

///|
test "label_to_json uses stable seven field order" {
  assert_eq(
    label_to_json(json_valid_label()),
    "{\"Label\":\"1\",\"ContentProducer\":\"producer\",\"ProduceID\":\"produce-1\",\"ReservedCode1\":\"\",\"ContentPropagator\":\"producer\",\"PropagateID\":\"produce-1\",\"ReservedCode2\":\"\"}",
  )
}

///|
test "label_to_json outer adds only the AIGC wrapper" {
  let outer = label_to_json(json_valid_label(), outer=true)
  assert_true(outer.has_prefix("{\"AIGC\":{\"Label\":\"1\""))
  assert_true(outer.has_suffix("}}"))
}

///|
test "parse XMP inner seven field JSON" {
  let result = parse_aigc_json(label_to_json(json_valid_label()))
  assert_true(result.encoding is JsonEncoding::XmpInnerJson)
  assert_eq(result.issues.length(), 0)
  assert_true(result.label == Some(json_valid_label()))
}

///|
test "parse GB outer seven field JSON" {
  let result = parse_aigc_json(label_to_json(json_valid_label(), outer=true))
  assert_true(result.encoding is JsonEncoding::GbOuterJson)
  assert_eq(result.issues.length(), 0)
  assert_true(result.label == Some(json_valid_label()))
}

///|
test "find AIGC recursively in nested objects and arrays" {
  let text = "{\"wrapper\":[{\"AIGC\":" +
    label_to_json(json_valid_label()) +
    "}]}"
  let result = parse_aigc_json(text)
  assert_true(result.encoding is JsonEncoding::GbOuterJson)
  assert_true(result.label == Some(json_valid_label()))
}

///|
test "lowercase aigc is compatible but warns" {
  let text = label_to_json(json_valid_label(), outer=true).replace(
    old="AIGC",
    new="aigc",
  )
  let result = parse_aigc_json(text)
  assert_true(result.label == Some(json_valid_label()))
  assert_true(
    result.issues.any(issue => {
      issue.severity is Severity::Warning && issue.location == "aigc"
    }),
  )
}

///|
test "missing fields retain a best effort label" {
  let result = parse_aigc_json("{\"Label\":\"1\"}")
  assert_true(result.label is Some(_))
  assert_eq(result.issues.length(), 6)
  assert_true(has_error_severity(result.issues))
}

///|
test "non string field reports an error and retains label" {
  let text = label_to_json(json_valid_label()).replace(
    old="\"ProduceID\":\"produce-1\"",
    new="\"ProduceID\":7",
  )
  let result = parse_aigc_json(text)
  assert_true(result.label is Some(_))
  assert_true(
    result.issues.any(issue => {
      issue.location == "ProduceID" && issue.severity is Severity::Error
    }),
  )
  match result.label {
    Some(label) => assert_eq(label.produce_id, "")
    None => assert_true(false)
  }
}

///|
test "invalid AIGC JSON returns an error result without panic" {
  let result = parse_aigc_json("{\"AIGC\":")
  assert_true(result.label is None)
  assert_true(has_error_severity(result.issues))
  assert_eq(result.issues[0].clause, "RFC 8259")
}

///|
test "non object AIGC wrapper reports an error" {
  let result = parse_aigc_json("{\"AIGC\":true}")
  assert_true(result.label is None)
  assert_true(result.encoding is JsonEncoding::GbOuterJson)
  assert_true(has_error_severity(result.issues))
}

///|
test "inner label JSON round trip preserves all fields" {
  let label = AigcLabel::new(
    "3",
    "producer\\\"😀",
    "id\n1",
    "producer\\\"😀",
    "id\n1",
    reserved_code1="保留",
    reserved_code2="\t",
  )
  let result = parse_aigc_json(label_to_json(label))
  assert_true(result.label == Some(label))
  assert_eq(result.issues.length(), 0)
}

///|
test "outer label JSON round trip preserves all fields" {
  let label = { ..json_valid_label(), label: "2", reserved_code2: "r2", }
  let result = parse_aigc_json(label_to_json(label, outer=true))
  assert_true(result.label == Some(label))
  assert_true(result.encoding is JsonEncoding::GbOuterJson)
}
