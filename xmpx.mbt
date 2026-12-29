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
  error : String?
  values : Array[XmpValue]
  has_tc260_namespace : Bool
  has_tc260_uri_decl : Bool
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
/// Collects `xmlns` / `xmlns:prefix` declarations of one tag in document order.
fn xmp_collect_ns_decls(xml : String, tag : XmpTag) -> Array[(String, String)] {
  let decls : Array[(String, String)] = []
  let mut pos = tag.name_end
  while pos < tag.end {
    while pos < tag.end && xmp_is_space(xml.unsafe_get(pos)) {
      pos += 1
    }
    if pos >= tag.end || xml.unsafe_get(pos) == '/' {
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
    if xmp_name_equals(xml, name_start, name_end, "xmlns") {
      decls.push(("", xml_unescape(xml[value_start:value_end].to_owned())))
    } else if name_end - name_start > 6 &&
      xmp_name_equals(xml, name_start, name_start + 6, "xmlns:") {
      decls.push(
        (
          xml[name_start + 6:name_end].to_owned(),
          xml_unescape(xml[value_start:value_end].to_owned()),
        ),
      )
    }
    pos += 1
  }
  decls
}

///|
/// Resolves an XML namespace prefix against innermost-to-outermost scopes.
///
/// Literal `TC260` is accepted even when undeclared to preserve compatibility
/// with bare `<TC260:AIGC>` fragments handled by existing callers; any other
/// prefix must be explicitly bound to `tc260_namespace` in scope.
fn xmp_prefix_is_tc260(
  prefix : String,
  ns_frames : Array[Array[(String, String)]],
) -> Bool {
  if prefix == "TC260" {
    return true
  }
  if prefix == "xmlns" || prefix.is_empty() {
    return false
  }
  let mut frame = ns_frames.length() - 1
  while frame >= 0 {
    let decls = ns_frames[frame]
    let mut index = decls.length() - 1
    while index >= 0 {
      if decls[index].0 == prefix {
        return decls[index].1 == tc260_namespace
      }
      index -= 1
    }
    frame -= 1
  }
  false
}

///|
fn xmp_prefixed_local_is_aigc(
  xml : String,
  name_start : Int32,
  name_end : Int32,
  ns_frames : Array[Array[(String, String)]],
) -> Bool {
  let mut colon = name_start
  while colon < name_end {
    if xml.unsafe_get(colon) == ':' {
      break
    }
    colon += 1
  }
  if colon >= name_end || colon == name_start || colon + 1 >= name_end {
    return false
  }
  if !xmp_name_equals(xml, colon + 1, name_end, "AIGC") {
    return false
  }
  xmp_prefix_is_tc260(xml[name_start:colon].to_owned(), ns_frames)
}

///|
fn xmp_scan_attributes(
  xml : String,
  tag : XmpTag,
  values : Array[XmpValue],
  max_values : Int32,
  ns_frames : Array[Array[(String, String)]],
) -> Result[Bool, String] {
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
    if xmp_prefixed_local_is_aigc(xml, name_start, name_end, ns_frames) {
      let remove_start = if name_start > tag.name_end &&
        xmp_is_space(xml.unsafe_get(name_start - 1)) {
        name_start - 1
      } else {
        name_start
      }
      if values.length() >= max_values {
        return Err(
          "XMP AIGC value count exceeds configured limit of " +
          max_values.to_string() +
          ".",
        )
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
  Ok(has_namespace)
}

///|
fn xmp_interior_max_depth(xml : String, start : Int32, end : Int32) -> Int32 {
  let mut pos = start
  let mut rel_depth = 0
  let mut max_rel = 0
  while pos < end {
    if xml.unsafe_get(pos) != '<' {
      pos += 1
      continue
    }
    if xmp_has_at(xml, pos, "<!--") {
      match xmp_find_literal(xml, "-->", pos + 4) {
        Some(comment_end) if comment_end + 3 <= end => {
          pos = comment_end + 3
          continue
        }
        _ => return max_rel
      }
    }
    if xmp_has_at(xml, pos, "<![CDATA[") {
      match xmp_find_literal(xml, "]]>", pos + 9) {
        Some(cdata_end) if cdata_end + 3 <= end => {
          pos = cdata_end + 3
          continue
        }
        _ => return max_rel
      }
    }
    match xmp_tag_end(xml, pos + 1) {
      Some(tag_end) if tag_end < end => {
        if xmp_has_at(xml, pos, "</") {
          if rel_depth > 0 {
            rel_depth -= 1
          }
        } else if xmp_has_at(xml, pos, "<!") || xmp_has_at(xml, pos, "<?") {
          ()
        } else if !xmp_is_self_closing(xml, tag_end) {
          rel_depth += 1
          if rel_depth > max_rel {
            max_rel = rel_depth
          }
        }
        pos = tag_end + 1
      }
      _ => return max_rel
    }
  }
  max_rel
}

///|
fn xmp_scan(
  xml : String,
  max_input_chars~ : Int32 = 8388608,
  max_values~ : Int32 = 1024,
  max_depth~ : Int32 = 64,
) -> XmpScan {
  let values : Array[XmpValue] = []
  let mut has_tc260_namespace = false
  let mut has_tc260_uri_decl = false
  let mut rdf_open : XmpTag? = None
  let mut rdf_close : Int32? = None
  let mut description_open : XmpTag? = None
  let mut xmpmeta_open : XmpTag? = None
  let mut xmpmeta_close : Int32? = None
  let mut scan_error : String? = None
  let open_tags : Array[String] = []
  let ns_frames : Array[Array[(String, String)]] = []
  let mut failed_aigc_closes = 0
  let aigc_close_budget = min_int32(max_depth, 64)
  if max_input_chars < 0 || xml.length() > max_input_chars {
    return {
      error: Some(
        "XMP input length " +
        xml.length().to_string() +
        " exceeds configured limit of " +
        max_input_chars.to_string() +
        " code units.",
      ),
      values,
      has_tc260_namespace,
      has_tc260_uri_decl,
      rdf_open,
      rdf_close,
      description_open,
      xmpmeta_open,
      xmpmeta_close,
    }
  }
  if max_values < 0 || max_depth < 0 {
    return {
      error: Some("XMP resource limits must be non-negative."),
      values,
      has_tc260_namespace,
      has_tc260_uri_decl,
      rdf_open,
      rdf_close,
      description_open,
      xmpmeta_open,
      xmpmeta_close,
    }
  }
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
          if open_tags.length() > 0 {
            let mut close_name_end = pos + 2
            while close_name_end < end {
              match xml.unsafe_get(close_name_end) {
                ' ' | '\t' | '\r' | '\n' | '/' | '>' => break
                _ => close_name_end += 1
              }
            }
            let close_name = xml[pos + 2:close_name_end].to_owned()
            if open_tags[open_tags.length() - 1] == close_name {
              ignore(open_tags.pop())
              ignore(ns_frames.pop())
            }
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
        let own_ns = xmp_collect_ns_decls(xml, tag)
        for decl in own_ns {
          if decl.1 == tc260_namespace {
            has_tc260_uri_decl = true
          }
        }
        if !tag.self_closing {
          open_tags.push(xml[name_start:name_end].to_owned())
          ns_frames.push(own_ns)
          if open_tags.length() > max_depth {
            scan_error = Some(
              "XMP XML nesting depth exceeds configured limit of " +
              max_depth.to_string() +
              ".",
            )
            break
          }
        } else {
          ns_frames.push(own_ns)
        }
        let attr_result = xmp_scan_attributes(
          xml, tag, values, max_values, ns_frames,
        )
        if tag.self_closing {
          ignore(ns_frames.pop())
        }
        match attr_result {
          Err(message) => {
            scan_error = Some(message)
            break
          }
          Ok(has_ns) => if has_ns { has_tc260_namespace = true }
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
        if xmp_prefixed_local_is_aigc(xml, name_start, name_end, ns_frames) &&
          !tag.self_closing {
          let aigc_tag_name = xml[name_start:name_end].to_owned()
          match xmp_find_closing_tag(xml, aigc_tag_name, tag_end + 1) {
            Some(closing) => {
              if values.length() >= max_values {
                scan_error = Some(
                  "XMP AIGC value count exceeds configured limit of " +
                  max_values.to_string() +
                  ".",
                )
                break
              }
              let inner_depth = xmp_interior_max_depth(
                xml,
                tag_end + 1,
                closing.start,
              )
              if open_tags.length() + inner_depth > max_depth {
                scan_error = Some(
                  "XMP XML nesting depth exceeds configured limit of " +
                  max_depth.to_string() +
                  " inside TC260:AIGC.",
                )
                break
              }
              values.push({
                value_start: tag_end + 1,
                value_end: closing.start,
                remove_start: tag.start,
                remove_end: closing.end + 1,
              })
              ignore(open_tags.pop())
              ignore(ns_frames.pop())
              pos = closing.end + 1
              continue
            }
            None => {
              failed_aigc_closes += 1
              if failed_aigc_closes > aigc_close_budget {
                scan_error = Some(
                  "Unclosed nested TC260:AIGC tags exceed configured limit of " +
                  aigc_close_budget.to_string() +
                  ".",
                )
                break
              }
            }
          }
        }
        pos = tag_end + 1
      }
      None => break
    }
  }
  {
    error: scan_error,
    values,
    has_tc260_namespace,
    has_tc260_uri_decl,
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
  xml[0:start].to_owned() + replacement + xml[end:xml.length()].to_owned()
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
    match text.get_char(pos) {
      Some(c) => {
        output.write_char(c)
        pos += c.utf16_len()
      }
      None => {
        output.write_string(text[pos:pos + 1].to_owned())
        pos += 1
      }
    }
  }
  output.to_string()
}

///|
/// Extracts XML-decoded JSON strings from TC260 AIGC elements and attributes.
///
/// Both element (`<TC260:AIGC>JSON</TC260:AIGC>`) and attribute
/// (`TC260:AIGC="JSON"`, single quotes allowed) forms are recognized across
/// multiple `rdf:Description` elements. Alternative prefixes bound to the TC260
/// namespace URI in the current XML scope (for example `xmlns:ns0` with
/// `<ns0:AIGC>` or `ns0:AIGC="..."`) are recognized as well; unrelated prefixes,
/// comments, CDATA sections, and self-closing elements carry no value.
pub fn xmp_label_values(xml : String) -> Array[String] {
  match xmp_label_values_with_limits(xml) {
    Ok(values) => values
    Err(_) => []
  }
}

///|
/// Extracts TC260 AIGC values with explicit resource budgets, returning a
/// structured `Err` when input length, value count, or nesting exceeds limits.
pub fn xmp_label_values_with_limits(
  xml : String,
  max_input_chars~ : Int32 = 8388608,
  max_values~ : Int32 = 1024,
  max_depth~ : Int32 = 64,
) -> Result[Array[String], String] {
  let scan = xmp_scan(xml, max_input_chars~, max_values~, max_depth~)
  if scan.error is Some(message) {
    return Err(message)
  }
  let result : Array[String] = []
  for value in scan.values {
    result.push(xml_unescape(xml[value.value_start:value.value_end].to_owned()))
  }
  Ok(result)
}

///|
fn xmp_values_for_limits(
  xml : String,
  limits : ResourceLimits,
) -> Result[Array[String], String] {
  xmp_label_values_with_limits(
    xml,
    max_input_chars=limits.max_xmp_input_chars,
    max_values=limits.max_xmp_values,
    max_depth=limits.max_xmp_depth,
  )
}

///|
/// Returns whether the XMP text contains at least one TC260 AIGC value.
pub fn xmp_has_label(xml : String) -> Bool {
  match xmp_label_values_with_limits(xml) {
    Ok(values) => !values.is_empty()
    Err(_) => false
  }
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
/// One existing value retains its element or attribute form and its original
/// prefix (including an alias prefix bound to the TC260 namespace URI). Multiple
/// values return an error unless `dedupe` is true; deduplication updates the
/// first value and removes only subsequent AIGC elements or attributes. Other XMP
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
  if scan.error is Some(message) {
    return Err(message)
  }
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
    if !scan.has_tc260_namespace && !scan.has_tc260_uri_decl {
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
