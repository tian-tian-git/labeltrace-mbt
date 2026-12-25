///|
/// The TC260 AIGC namespace URI used by the picture-file practice guide.
pub let tc260_namespace : String = "http://www.tc260.org.cn/ns/AIGC/1.0/"

///|
priv struct XmpValue {
  value_start : Int32
  value_end : Int32
  remove_start : Int32
  remove_end : Int32
}

///|
priv struct XmpTag {
  start : Int32
  end : Int32
  name_end : Int32
  self_closing : Bool
}

///|
priv struct XmpScan {
  values : Array[XmpValue]
  has_tc260_namespace : Bool
  rdf_open : XmpTag?
  rdf_close : Int32?
  description_open : XmpTag?
  xmpmeta_open : XmpTag?
  xmpmeta_close : Int32?
}

///|
priv struct XmpEdit {
  start : Int32
  end : Int32
  replacement : String
}

///|
fn xmp_has_at(xml : String, start : Int32, token : String) -> Bool {
  if start < 0 || start + token.length() > xml.length() {
    return false
  }
  for i in 0..<token.length() {
    if xml.unsafe_get(start + i) != token.unsafe_get(i) {
      return false
    }
  }
  true
}

///|
fn xmp_is_space(unit : UInt16) -> Bool {
  match unit {
    ' ' | '\t' | '\r' | '\n' => true
    _ => false
  }
}

///|
fn xmp_name_at(xml : String, start : Int32, name : String) -> Bool {
  if !xmp_has_at(xml, start, name) {
    return false
  }
  let next = start + name.length()
  if next >= xml.length() {
    return false
  }
  match xml.unsafe_get(next) {
    ' ' | '\t' | '\r' | '\n' | '/' | '>' => true
    _ => false
  }
}

///|
fn xmp_name_equals(
  xml : String,
  start : Int32,
  end : Int32,
  name : String,
) -> Bool {
  end - start == name.length() && xmp_has_at(xml, start, name)
}

///|
fn xmp_find_literal(xml : String, token : String, from : Int32) -> Int32? {
  let mut pos = from
  while pos + token.length() <= xml.length() {
    if xmp_has_at(xml, pos, token) {
      return Some(pos)
    }
    pos += 1
  }
  None
}

///|
fn xmp_tag_end(xml : String, from : Int32) -> Int32? {
  let mut pos = from
  let mut quote : UInt16 = 0
  while pos < xml.length() {
    let unit = xml.unsafe_get(pos)
    if quote == 0 {
      if unit == '"' || unit == '\'' {
        quote = unit
      } else if unit == '>' {
        return Some(pos)
      }
    } else if unit == quote {
      quote = 0
    }
    pos += 1
  }
  None
}

///|
fn xmp_is_self_closing(xml : String, tag_end : Int32) -> Bool {
  let mut pos = tag_end - 1
  while pos >= 0 && xmp_is_space(xml.unsafe_get(pos)) {
    pos -= 1
  }
  pos >= 0 && xml.unsafe_get(pos) == '/'
}

///|
fn xmp_insert_position(xml : String, tag : XmpTag) -> Int32 {
  if !tag.self_closing {
    return tag.end
  }
  let mut pos = tag.end - 1
  while pos > tag.start && xmp_is_space(xml.unsafe_get(pos)) {
    pos -= 1
  }
  if pos > tag.start && xml.unsafe_get(pos) == '/' {
    pos
  } else {
    tag.end
  }
}

///|
fn xmp_find_closing_tag(xml : String, name : String, from : Int32) -> XmpTag? {
  let mut pos = from
  while pos < xml.length() {
    if xml.unsafe_get(pos) != '<' {
      pos += 1
      continue
    }
    if xmp_has_at(xml, pos, "<!--") {
      match xmp_find_literal(xml, "-->", pos + 4) {
        Some(end) => {
          pos = end + 3
          continue
        }
        None => return None
      }
    }
    if xmp_has_at(xml, pos, "</") && xmp_name_at(xml, pos + 2, name) {
      match xmp_tag_end(xml, pos + 2 + name.length()) {
        Some(end) =>
          return Some({
            start: pos,
            end,
            name_end: pos + 2 + name.length(),
            self_closing: false,
          })
        None => return None
      }
    }
    pos += 1
  }
  None
}

///|
fn xmp_scan_attributes(
  xml : String,
  tag : XmpTag,
  values : Array[XmpValue],
) -> Bool {
  let mut has_namespace = false
  let mut pos = tag.name_end
  while pos < tag.end {
    while pos < tag.end && xmp_is_space(xml.unsafe_get(pos)) {
      pos += 1
    }
    if pos >= tag.end {
      break
    }
    if xml.unsafe_get(pos) == '/' {
      pos += 1
      continue
    }
    let name_start = pos
    while pos < tag.end {
      match xml.unsafe_get(pos) {
        ' ' | '\t' | '\r' | '\n' | '=' | '/' => break
        _ => pos += 1
      }
    }
    let name_end = pos
    if name_end == name_start {
      pos += 1
      continue
    }
    while pos < tag.end && xmp_is_space(xml.unsafe_get(pos)) {
      pos += 1
    }
    if pos >= tag.end || xml.unsafe_get(pos) != '=' {
      continue
    }
    pos += 1
    while pos < tag.end && xmp_is_space(xml.unsafe_get(pos)) {
      pos += 1
    }
    if pos >= tag.end {
      break
    }
    let quote = xml.unsafe_get(pos)
    if quote != '"' && quote != '\'' {
      while pos < tag.end && !xmp_is_space(xml.unsafe_get(pos)) {
        pos += 1
      }
      continue
    }
    let value_start = pos + 1
    pos = value_start
    while pos < tag.end && xml.unsafe_get(pos) != quote {
      pos += 1
    }
    if pos >= tag.end {
      break
    }
    let value_end = pos
    if xmp_name_equals(xml, name_start, name_end, "xmlns:TC260") {
      has_namespace = true
    }
    if xmp_name_equals(xml, name_start, name_end, "TC260:AIGC") {
      let remove_start = if name_start > tag.name_end &&
        xmp_is_space(xml.unsafe_get(name_start - 1)) {
        name_start - 1
      } else {
        name_start
      }
      values.push({
        value_start,
        value_end,
        remove_start,
        remove_end: value_end + 1,
      })
    }
    pos += 1
  }
  has_namespace
}

///|
fn xmp_scan(xml : String) -> XmpScan {
  let values : Array[XmpValue] = []
  let mut has_tc260_namespace = false
  let mut rdf_open : XmpTag? = None
  let mut rdf_close : Int32? = None
  let mut description_open : XmpTag? = None
  let mut xmpmeta_open : XmpTag? = None
  let mut xmpmeta_close : Int32? = None
  let mut pos = 0
  while pos < xml.length() {
    if xml.unsafe_get(pos) != '<' {
      pos += 1
      continue
    }
    if xmp_has_at(xml, pos, "<!--") {
      match xmp_find_literal(xml, "-->", pos + 4) {
        Some(end) => {
          pos = end + 3
          continue
        }
        None => break
      }
    }
    if xmp_has_at(xml, pos, "<![CDATA[") {
      match xmp_find_literal(xml, "]]>", pos + 9) {
        Some(end) => {
          pos = end + 3
          continue
        }
        None => break
      }
    }
    if xmp_has_at(xml, pos, "</") {
      match xmp_tag_end(xml, pos + 2) {
        Some(end) => {
          if xmp_name_at(xml, pos + 2, "rdf:RDF") && rdf_close is None {
            rdf_close = Some(pos)
          }
          if xmp_name_at(xml, pos + 2, "x:xmpmeta") && xmpmeta_close is None {
            xmpmeta_close = Some(pos)
          }
          pos = end + 1
        }
        None => break
      }
      continue
    }
    if xmp_has_at(xml, pos, "<!") || xmp_has_at(xml, pos, "<?") {
      match xmp_tag_end(xml, pos + 2) {
        Some(end) => pos = end + 1
        None => break
      }
      continue
    }
    match xmp_tag_end(xml, pos + 1) {
      Some(tag_end) => {
        let name_start = pos + 1
        let mut name_end = name_start
        while name_end < tag_end {
          match xml.unsafe_get(name_end) {
            ' ' | '\t' | '\r' | '\n' | '/' => break
            _ => name_end += 1
          }
        }
        if name_end == name_start {
          pos += 1
          continue
        }
        let tag = {
          start: pos,
          end: tag_end,
          name_end,
          self_closing: xmp_is_self_closing(xml, tag_end),
        }
        if xmp_scan_attributes(xml, tag, values) {
          has_tc260_namespace = true
        }
        if xmp_name_equals(xml, name_start, name_end, "rdf:RDF") &&
          rdf_open is None {
          rdf_open = Some(tag)
        }
        if xmp_name_equals(xml, name_start, name_end, "rdf:Description") &&
          description_open is None {
          description_open = Some(tag)
        }
        if xmp_name_equals(xml, name_start, name_end, "x:xmpmeta") &&
          xmpmeta_open is None {
          xmpmeta_open = Some(tag)
        }
        if xmp_name_equals(xml, name_start, name_end, "TC260:AIGC") &&
          !tag.self_closing {
          match xmp_find_closing_tag(xml, "TC260:AIGC", tag_end + 1) {
            Some(closing) => {
              values.push({
                value_start: tag_end + 1,
                value_end: closing.start,
                remove_start: tag.start,
                remove_end: closing.end + 1,
              })
              pos = closing.end + 1
              continue
            }
            None => ()
          }
        }
        pos = tag_end + 1
      }
      None => break
    }
  }
  {
    values,
    has_tc260_namespace,
    rdf_open,
    rdf_close,
    description_open,
    xmpmeta_open,
    xmpmeta_close,
  }
}

///|
fn xmp_replace_range(
  xml : String,
  start : Int32,
  end : Int32,
  replacement : String,
) -> String {
  xml.substring(start=0, end=start) +
  replacement +
  xml.substring(start=end, end=xml.length())
}

///|
fn xmp_apply_edits(xml : String, edits : Array[XmpEdit]) -> String {
  for i in 0..<edits.length() {
    for j in 0..<(edits.length() - i - 1) {
      if edits[j].start < edits[j + 1].start {
        let temporary = edits[j]
        edits[j] = edits[j + 1]
        edits[j + 1] = temporary
      }
    }
  }
  let mut result = xml
  for edit in edits {
    result = xmp_replace_range(result, edit.start, edit.end, edit.replacement)
  }
  result
}

///|
fn xmp_insertion(xml : String, position : Int32, text : String) -> String {
  if position > 0 && xmp_is_space(xml.unsafe_get(position - 1)) {
    text
  } else {
    " " + text
  }
}

///|
fn xmp_namespace_edit(xml : String, tag : XmpTag) -> XmpEdit {
  let position = xmp_insert_position(xml, tag)
  {
    start: position,
    end: position,
    replacement: xmp_insertion(
      xml,
      position,
      "xmlns:TC260=\"" + tc260_namespace + "\"",
    ),
  }
}

///|
fn xmp_rdf(label : AigcLabel) -> String {
  "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:TC260=\"" +
  tc260_namespace +
  "\">\n  <rdf:Description rdf:about=\"\">\n    <TC260:AIGC>" +
  xml_escape(label_to_json(label, outer=false)) +
  "</TC260:AIGC>\n  </rdf:Description>\n</rdf:RDF>"
}

///|
/// Escapes the five predefined XML entities in a string.
///
/// The result is suitable for both XML element text and quoted attribute values.
pub fn xml_escape(text : String) -> String {
  let output = StringBuilder(capacity=text.length())
  for c in text {
    match c {
      '&' => output.write_string("&amp;")
      '"' => output.write_string("&quot;")
      '<' => output.write_string("&lt;")
      '>' => output.write_string("&gt;")
      '\'' => output.write_string("&apos;")
      _ => output.write_char(c)
    }
  }
  output.to_string()
}

///|
/// Decodes the five predefined XML entities in a string.
///
/// Unknown entities, numeric entities, and malformed entity-like text are kept
/// verbatim. Decoding is single-pass, so `&amp;quot;` becomes `&quot;`.
pub fn xml_unescape(text : String) -> String {
  let output = StringBuilder(capacity=text.length())
  let mut pos = 0
  while pos < text.length() {
    if text.unsafe_get(pos) == '&' {
      if xmp_has_at(text, pos, "&quot;") {
        output.write_char('"')
        pos += 6
        continue
      }
      if xmp_has_at(text, pos, "&amp;") {
        output.write_char('&')
        pos += 5
        continue
      }
      if xmp_has_at(text, pos, "&lt;") {
        output.write_char('<')
        pos += 4
        continue
      }
      if xmp_has_at(text, pos, "&gt;") {
        output.write_char('>')
        pos += 4
        continue
      }
      if xmp_has_at(text, pos, "&apos;") {
        output.write_char('\'')
        pos += 6
        continue
      }
    }
    let c = text.unsafe_char_at(pos)
    output.write_char(c)
    pos += c.utf16_len()
  }
  output.to_string()
}

///|
/// Extracts XML-decoded JSON strings from TC260 AIGC elements and attributes.
///
/// Both `<TC260:AIGC>JSON</TC260:AIGC>` and `TC260:AIGC="JSON"` (or single
/// quotes) are recognized across multiple `rdf:Description` elements. Other
/// namespace prefixes, comments, CDATA sections, and incomplete elements are
/// ignored. Self-closing AIGC elements carry no value and are therefore skipped.
pub fn xmp_label_values(xml : String) -> Array[String] {
  let result : Array[String] = []
  for value in xmp_scan(xml).values {
    result.push(
      xml_unescape(xml.substring(start=value.value_start, end=value.value_end)),
    )
  }
  result
}

///|
/// Returns whether the XMP text contains at least one TC260 AIGC value.
pub fn xmp_has_label(xml : String) -> Bool {
  !xmp_scan(xml).values.is_empty()
}

///|
/// Creates a standard XMP packet containing the inner seven-field AIGC JSON.
///
/// The packet uses `x:xmpmeta`, `rdf:RDF`, and `rdf:Description`, declares the
/// TC260 namespace, and writes the label as a `TC260:AIGC` child element.
pub fn make_xmp_packet(label : AigcLabel) -> String {
  "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\">\n" + xmp_rdf(label) + "\n</x:xmpmeta>"
}

///|
/// Adds or updates a TC260 AIGC label using minimal string-range edits.
///
/// One existing value retains its element or attribute form. Multiple values
/// return an error unless `dedupe` is true; deduplication updates the first
/// value and removes only subsequent AIGC elements or attributes. Other XMP
/// content is preserved. Missing labels are added to an existing description,
/// an existing RDF element, or an existing `x:xmpmeta` container, in that order.
/// Empty input produces a standard packet. Unsafe non-empty containers return
/// an error instead of replacing the original XMP.
pub fn update_xmp_label(
  xml : String,
  label : AigcLabel,
  dedupe : Bool,
) -> Result[String, String] {
  if xml.is_empty() {
    return Ok(make_xmp_packet(label))
  }
  let scan = xmp_scan(xml)
  let encoded = xml_escape(label_to_json(label, outer=false))
  if scan.values.length() > 1 && !dedupe {
    return Err(
      "Multiple TC260:AIGC values found; set dedupe=true to keep the first value.",
    )
  }
  let edits : Array[XmpEdit] = []
  if !scan.values.is_empty() {
    let first = scan.values[0]
    edits.push({
      start: first.value_start,
      end: first.value_end,
      replacement: encoded,
    })
    if dedupe {
      for i in 1..<scan.values.length() {
        edits.push({
          start: scan.values[i].remove_start,
          end: scan.values[i].remove_end,
          replacement: "",
        })
      }
    }
    if !scan.has_tc260_namespace {
      match scan.rdf_open {
        Some(tag) => edits.push(xmp_namespace_edit(xml, tag))
        None => ()
      }
    }
    return Ok(xmp_apply_edits(xml, edits))
  }
  match scan.description_open {
    Some(description) =>
      match scan.rdf_open {
        Some(rdf) => {
          let position = xmp_insert_position(xml, description)
          edits.push({
            start: position,
            end: position,
            replacement: xmp_insertion(
              xml,
              position,
              "TC260:AIGC=\"" + encoded + "\"",
            ),
          })
          if !scan.has_tc260_namespace {
            edits.push(xmp_namespace_edit(xml, rdf))
          }
          Ok(xmp_apply_edits(xml, edits))
        }
        None =>
          Err(
            "Cannot safely update XMP: rdf:Description has no enclosing rdf:RDF element.",
          )
      }
    None =>
      match scan.rdf_open {
        Some(rdf) =>
          match scan.rdf_close {
            Some(close) if close > rdf.end => {
              if !scan.has_tc260_namespace {
                edits.push(xmp_namespace_edit(xml, rdf))
              }
              edits.push({
                start: close,
                end: close,
                replacement: "<rdf:Description rdf:about=\"\" TC260:AIGC=\"" +
                encoded +
                "\"></rdf:Description>",
              })
              Ok(xmp_apply_edits(xml, edits))
            }
            _ =>
              Err(
                "Cannot safely update XMP: rdf:RDF has no usable closing tag.",
              )
          }
        None =>
          match scan.xmpmeta_open {
            Some(xmpmeta) =>
              match scan.xmpmeta_close {
                Some(close) if close > xmpmeta.end =>
                  Ok(
                    xmp_replace_range(
                      xml,
                      close,
                      close,
                      "\n" + xmp_rdf(label) + "\n",
                    ),
                  )
                _ =>
                  Err(
                    "Cannot safely update XMP: x:xmpmeta has no usable closing tag.",
                  )
              }
            None =>
              Err(
                "Cannot safely update XMP: no rdf:RDF or usable x:xmpmeta container was found.",
              )
          }
      }
  }
}
