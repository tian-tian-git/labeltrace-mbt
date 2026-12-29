///|
fn adapter_hex_nibble(unit : UInt16) -> Int32? {
  match unit {
    '0'..<='9' => Some(unit.to_int() - '0'.to_int())
    'a'..<='f' => Some(unit.to_int() - 'a'.to_int() + 10)
    'A'..<='F' => Some(unit.to_int() - 'A'.to_int() + 10)
    _ => None
  }
}

///|
fn adapter_decode_hex(hex : String) -> Result[Bytes, String] {
  if hex.length() % 2 != 0 {
    return Err("Hex input must contain an even number of characters.")
  }
  let bytes : Array[Byte] = []
  let mut offset = 0
  while offset < hex.length() {
    let high = match adapter_hex_nibble(hex.unsafe_get(offset)) {
      Some(value) => value
      None => return Err("Invalid hexadecimal character at offset \{offset}.")
    }
    let low = match adapter_hex_nibble(hex.unsafe_get(offset + 1)) {
      Some(value) => value
      None =>
        return Err("Invalid hexadecimal character at offset \{offset + 1}.")
    }
    bytes.push((high * 16 + low).to_byte())
    offset += 2
  }
  Ok(Bytes::from_array(bytes))
}

///|
fn adapter_encode_hex(data : Bytes) -> String {
  let digits = "0123456789abcdef"
  let output = StringBuilder(capacity=data.length() * 2)
  for byte in data {
    let value = byte.to_int()
    output.write_char(digits.get_char((value >> 4) & 0xf).unwrap())
    output.write_char(digits.get_char(value & 0xf).unwrap())
  }
  output.to_string()
}

///|
fn adapter_error(message : String) -> String {
  @lib.json_stringify(
    @lib.JsonValue::Object([
      ("ok", @lib.JsonValue::Bool(false)),
      ("error", @lib.JsonValue::String(message)),
    ]),
  )
}

///|
fn adapter_severity(severity : @lib.Severity) -> String {
  match severity {
    @lib.Severity::Error => "error"
    @lib.Severity::Warning => "warning"
    @lib.Severity::Info => "info"
  }
}

///|
fn adapter_issues_value(issues : Array[@lib.Issue]) -> @lib.JsonValue {
  let values : Array[@lib.JsonValue] = []
  for issue in issues {
    values.push(
      @lib.JsonValue::Object([
        ("severity", @lib.JsonValue::String(adapter_severity(issue.severity))),
        ("clause", @lib.JsonValue::String(issue.clause)),
        ("message", @lib.JsonValue::String(issue.message)),
        ("location", @lib.JsonValue::String(issue.location)),
      ]),
    )
  }
  @lib.JsonValue::Array(values)
}

///|
fn adapter_inspect(hex : String, role_name : String) -> String {
  let role = match role_name {
    "producer" => @lib.Role::Producer
    "propagator" => @lib.Role::Propagator
    _ => return adapter_error("Role must be 'producer' or 'propagator'.")
  }
  match adapter_decode_hex(hex) {
    Err(message) => adapter_error(message)
    Ok(data) => {
      let report = @lib.inspect_bytes(data, role~)
      @lib.json_stringify(
        @lib.JsonValue::Object([
          ("ok", @lib.JsonValue::Bool(true)),
          ("error", @lib.JsonValue::String("")),
          ("report", @lib.report_to_json_value(report, role~)),
        ]),
      )
    }
  }
}

///|
fn adapter_write(
  hex : String,
  producer : String,
  produce_id : String,
  label_name : String,
  propagator : String,
  propagate_id : String,
  dedupe : Bool,
) -> String {
  let data = match adapter_decode_hex(hex) {
    Err(message) => return adapter_error(message)
    Ok(value) => value
  }
  let actual_propagator = if propagator.is_empty() {
    producer
  } else {
    propagator
  }
  let actual_propagate_id = if propagate_id.is_empty() {
    produce_id
  } else {
    propagate_id
  }
  let label = @lib.AigcLabel::new(
    label_name, producer, produce_id, actual_propagator, actual_propagate_id,
  )
  let role = if actual_propagator == producer &&
    actual_propagate_id == produce_id {
    @lib.Role::Producer
  } else {
    @lib.Role::Propagator
  }
  match @lib.write_xmp_label(data, label, dedupe, role~) {
    Err(error) => adapter_error(@lib.write_error_message(error))
    Ok(output) => {
      let report = @lib.inspect_bytes(output, role~)
      @lib.json_stringify(
        @lib.JsonValue::Object([
          ("ok", @lib.JsonValue::Bool(true)),
          ("hex", @lib.JsonValue::String(adapter_encode_hex(output))),
          ("error", @lib.JsonValue::String("")),
          ("report", @lib.report_to_json_value(report, role~)),
        ]),
      )
    }
  }
}

///|
fn adapter_string_member(
  value : @lib.JsonValue,
  key : String,
  default : String,
) -> Result[String, String] {
  match @lib.json_object_get(value, key) {
    None => Ok(default)
    Some(@lib.JsonValue::String(text)) => Ok(text)
    Some(_) => Err("Parameter '\{key}' must be a string.")
  }
}

///|
fn adapter_number_member(
  value : @lib.JsonValue,
  key : String,
) -> Result[Double, String] {
  match @lib.json_object_get(value, key) {
    Some(@lib.JsonValue::Number(number)) => Ok(number)
    Some(_) => Err("Parameter '\{key}' must be a number.")
    None => Err("Missing required parameter '\{key}'.")
  }
}

///|
fn adapter_optional_duration(value : @lib.JsonValue) -> Result[Double?, String] {
  match @lib.json_object_get(value, "duration_s") {
    None | Some(@lib.JsonValue::Null) => Ok(None)
    Some(@lib.JsonValue::Number(number)) => Ok(Some(number))
    Some(_) => Err("Parameter 'duration_s' must be a number or null.")
  }
}

///|
fn adapter_explicit(parameters : String) -> String {
  let value = match @lib.parse_json(parameters) {
    Err(message) => return adapter_error("Invalid JSON parameters: " + message)
    Ok(parsed) => parsed
  }
  if !(value is @lib.JsonValue::Object(_)) {
    return adapter_error("Explicit-check parameters must be a JSON object.")
  }
  let text = match adapter_string_member(value, "text", "") {
    Err(message) => return adapter_error(message)
    Ok(result) => result
  }
  let placement = match adapter_string_member(value, "placement", "start") {
    Err(message) => return adapter_error(message)
    Ok(result) => result
  }
  let edge = match adapter_string_member(value, "edge_or_corner", "corner") {
    Err(message) => return adapter_error(message)
    Ok(result) => result
  }
  let text_kind = match adapter_string_member(value, "text_kind", "text") {
    Err(message) => return adapter_error(message)
    Ok("corner") => @lib.TextLabelKind::Corner
    Ok("text") => @lib.TextLabelKind::Text
    Ok(_) =>
      return adapter_error("Parameter 'text_kind' must be 'text' or 'corner'.")
  }
  let kind = match adapter_string_member(value, "kind", "image") {
    Err(message) => return adapter_error(message)
    Ok("image") => @lib.VisualKind::Image
    Ok("video") => @lib.VisualKind::Video
    Ok("virtual_scene") => @lib.VisualKind::VirtualScene
    Ok(_) =>
      return adapter_error(
        "Parameter 'kind' must be 'image', 'video', or 'virtual_scene'.",
      )
  }
  let glyph_height = match adapter_number_member(value, "glyph_height_px") {
    Err(message) => return adapter_error(message)
    Ok(result) => result
  }
  let shortest_side = match adapter_number_member(value, "shortest_side_px") {
    Err(message) => return adapter_error(message)
    Ok(result) => result
  }
  let duration = match adapter_optional_duration(value) {
    Err(message) => return adapter_error(message)
    Ok(result) => result
  }
  let issues = @lib.check_text_label(text, placement, kind=text_kind)
  issues.append(
    @lib.check_visual_label(
      text,
      edge,
      glyph_height,
      shortest_side,
      duration,
      kind,
      placement~,
    ),
  )
  @lib.json_stringify(
    @lib.JsonValue::Object([
      ("ok", @lib.JsonValue::Bool(true)),
      ("error", @lib.JsonValue::String("")),
      ("issues", adapter_issues_value(issues)),
    ]),
  )
}

///|
extern "js" fn adapter_register(
  inspect : (String, String) -> String,
  write : (String, String, String, String, String, String, Bool) -> String,
  explicit_check : (String) -> String,
) -> Unit =
  #| function(inspect, write, explicitCheck) {
  #|   const failure = (error) => JSON.stringify({
  #|     ok: false,
  #|     error: error instanceof Error ? error.message : String(error)
  #|   });
  #|   globalThis.LabelTraceCore = Object.freeze({
  #|     inspect_hex(hex, role = "producer") {
  #|       try { return inspect(String(hex), String(role)); }
  #|       catch (error) { return failure(error); }
  #|     },
  #|     write_hex(hex, producer, produceId, label, propagator, propagateId, dedupe) {
  #|       try {
  #|         return write(String(hex), String(producer), String(produceId),
  #|           String(label), String(propagator), String(propagateId), dedupe === true);
  #|       } catch (error) { return failure(error); }
  #|     },
  #|     explicit_check_json(parameters) {
  #|       try { return explicitCheck(String(parameters)); }
  #|       catch (error) { return failure(error); }
  #|     }
  #|   });
  #| }

///|
fn main {
  adapter_register(adapter_inspect, adapter_write, adapter_explicit)
}
