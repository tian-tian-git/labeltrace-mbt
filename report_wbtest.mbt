///|
fn report_test_label() -> AigcLabel {
  AigcLabel::new(
    "1",
    "producer<&\"'",
    "produce-1",
    "producer<&\"'",
    "produce-1",
    reserved_code1="reserved-one",
    reserved_code2="reserved-two",
  )
}

///|
fn report_test_real_report() -> FileReport {
  inspect_bytes(
    @utf8.encode(label_to_json(report_test_label(), outer=true)),
    source="source<&\"'.json",
  )
}

///|
fn report_test_child(value : JsonValue, key : String) -> JsonValue {
  match json_object_get(value, key) {
    Some(child) => child
    None => abort("Missing JSON member: " + key)
  }
}

///|
fn report_test_array(value : JsonValue) -> Array[JsonValue] {
  match value {
    Array(values) => values
    _ => abort("Expected JSON array")
  }
}

///|
fn report_test_string(value : JsonValue) -> String {
  match value {
    String(text) => text
    _ => abort("Expected JSON string")
  }
}

///|
fn report_test_number(value : JsonValue) -> Double {
  match value {
    Number(number) => number
    _ => abort("Expected JSON number")
  }
}

///|
fn report_test_bool(value : JsonValue) -> Bool {
  match value {
    Bool(result) => result
    _ => abort("Expected JSON boolean")
  }
}

///|
fn report_test_manual_report() -> FileReport {
  let issue1 = Issue::new(
    Error,
    "GB 45438-2025 test clause",
    "bad </div><script>alert('file')</script>",
    location="file <location>",
  )
  let issue2 = Issue::new(
    Error,
    "GB 45438-2025 test clause",
    "bad <img src=x onerror=alert(1)>",
    location="field <ContentProducer>",
  )
  {
    source: "evil</title><script>alert('source')</script>.png",
    file_format: "png",
    file_size: 123,
    occurrences: [
      {
        profile: Tc260Xmp,
        location: "XMP <first>",
        encoding: XmpInnerJson,
        label: Some(report_test_label()),
        issues: [issue2],
        needs_decompression: true,
      },
    ],
    issues: [issue1],
    error_count: 2,
    warning_count: 0,
  }
}

///|
fn report_test_sarif_root(report : FileReport) -> JsonValue {
  match parse_json(report_to_sarif(report)) {
    Ok(root) => root
    Err(message) => abort(message)
  }
}

///|
test "report JSON parses and preserves source format size and unique state" {
  let report = report_test_real_report()
  guard parse_json(report_to_json(report)) is Ok(root) else {
    fail("Report JSON did not parse")
  }
  assert_eq(
    report_test_string(report_test_child(root, "source")),
    report.source,
  )
  assert_eq(report_test_string(report_test_child(root, "format")), "text")
  assert_eq(
    report_test_number(report_test_child(root, "size")),
    report.file_size.to_double(),
  )
  assert_true(report_test_bool(report_test_child(root, "unique")))
  assert_true(!report_test_bool(report_test_child(root, "has_errors")))
}

///|
test "report JSON contains all seven fields and occurrence metadata" {
  guard parse_json(report_to_json(report_test_real_report())) is Ok(root) else {
    fail("Report JSON did not parse")
  }
  let occurrences = report_test_array(report_test_child(root, "occurrences"))
  assert_eq(occurrences.length(), 1)
  let occurrence = occurrences[0]
  assert_eq(
    report_test_string(report_test_child(occurrence, "profile")),
    "TextJson",
  )
  assert_eq(
    report_test_string(report_test_child(occurrence, "encoding")),
    "GbOuterJson",
  )
  assert_true(
    report_test_string(report_test_child(occurrence, "location")).contains(
      "JSON",
    ),
  )
  assert_true(
    !report_test_bool(report_test_child(occurrence, "needs_decompression")),
  )
  let label = report_test_child(occurrence, "label")
  assert_eq(report_test_string(report_test_child(label, "Label")), "1")
  assert_eq(
    report_test_string(report_test_child(label, "ContentProducer")),
    "producer<&\"'",
  )
  assert_eq(
    report_test_string(report_test_child(label, "ProduceID")),
    "produce-1",
  )
  assert_eq(
    report_test_string(report_test_child(label, "ReservedCode1")),
    "reserved-one",
  )
  assert_eq(
    report_test_string(report_test_child(label, "ContentPropagator")),
    "producer<&\"'",
  )
  assert_eq(
    report_test_string(report_test_child(label, "PropagateID")),
    "produce-1",
  )
  assert_eq(
    report_test_string(report_test_child(label, "ReservedCode2")),
    "reserved-two",
  )
}

///|
test "report JSON includes file issues and complete counts" {
  let report = report_test_manual_report()
  guard parse_json(report_to_json(report)) is Ok(root) else {
    fail("Report JSON did not parse")
  }
  assert_eq(report_test_number(report_test_child(root, "error_count")), 2.0)
  assert_eq(report_test_number(report_test_child(root, "warning_count")), 0.0)
  assert_eq(
    report_test_number(report_test_child(root, "occurrence_count")),
    1.0,
  )
  let counts = report_test_child(root, "counts")
  assert_eq(report_test_number(report_test_child(counts, "errors")), 2.0)
  assert_eq(report_test_number(report_test_child(counts, "warnings")), 0.0)
  assert_eq(report_test_number(report_test_child(counts, "occurrences")), 1.0)
  let issues = report_test_array(report_test_child(root, "issues"))
  assert_eq(issues.length(), 1)
  assert_eq(
    report_test_string(report_test_child(issues[0], "clause")),
    "GB 45438-2025 test clause",
  )
}

///|
test "report JSON represents an unavailable label as null" {
  let report = inspect_bytes(@utf8.encode("{\"AIGC\":"))
  guard parse_json(report_to_json(report)) is Ok(root) else {
    fail("Report JSON did not parse")
  }
  let occurrences = report_test_array(report_test_child(root, "occurrences"))
  assert_true(report_test_child(occurrences[0], "label") is Null)
}

///|
test "report JSON preserves malicious source through parse round trip" {
  let report = report_test_manual_report()
  let encoded = report_to_json(report)
  guard parse_json(encoded) is Ok(root) else {
    fail("Escaped report JSON did not parse")
  }
  assert_eq(
    report_test_string(report_test_child(root, "source")),
    report.source,
  )
}

///|
test "report HTML escapes malicious source everywhere" {
  let html = report_to_html(report_test_manual_report())
  assert_true(!html.contains("evil</title><script>"))
  assert_true(!html.contains("alert('source')</script>"))
  assert_true(html.contains("evil&lt;/title&gt;&lt;script&gt;"))
  assert_true(html.contains("source"))
}

///|
test "report HTML escapes every malicious field value" {
  let html = report_to_html(report_test_manual_report())
  assert_true(!html.contains("producer<&\"'"))
  assert_true(html.contains("producer&lt;&amp;&quot;&#39;"))
  assert_true(!html.contains("<ContentProducer>"))
  assert_true(html.contains("&lt;ContentProducer&gt;"))
}

///|
test "report HTML escapes issue messages and locations against XSS" {
  let html = report_to_html(report_test_manual_report())
  assert_true(!html.contains("<script>alert('file')</script>"))
  assert_true(!html.contains("<img src=x onerror=alert(1)>"))
  assert_true(
    html.contains("&lt;script&gt;alert(&#39;file&#39;)&lt;/script&gt;"),
  )
  assert_true(html.contains("&lt;img src=x onerror=alert(1)&gt;"))
  assert_true(html.contains("file &lt;location&gt;"))
}

///|
test "report HTML is complete offline and includes Chinese compliance notice" {
  let html = report_to_html(report_test_real_report())
  assert_true(html.contains("<!doctype html>"))
  assert_true(html.contains("<style>"))
  assert_true(html.contains("中文摘要"))
  assert_true(html.contains("合规提示"))
  assert_true(html.contains("不构成执法认证结论"))
  assert_true(html.contains("切勿删除、清除或隐匿法定 AI 标识"))
  assert_true(html.contains("</html>"))
}

///|
test "report SARIF parses with schema version and driver name" {
  let root = report_test_sarif_root(report_test_real_report())
  assert_eq(
    report_test_string(report_test_child(root, "$schema")),
    "https://json.schemastore.org/sarif-2.1.0.json",
  )
  assert_eq(report_test_string(report_test_child(root, "version")), "2.1.0")
  let runs = report_test_array(report_test_child(root, "runs"))
  assert_eq(runs.length(), 1)
  let tool = report_test_child(runs[0], "tool")
  let driver = report_test_child(tool, "driver")
  assert_eq(
    report_test_string(report_test_child(driver, "name")),
    "LabelTrace MBT",
  )
}

///|
test "report SARIF results have clause ruleId level and message" {
  let root = report_test_sarif_root(report_test_manual_report())
  let runs = report_test_array(report_test_child(root, "runs"))
  let results = report_test_array(report_test_child(runs[0], "results"))
  assert_eq(results.length(), 2)
  for result in results {
    assert_eq(
      report_test_string(report_test_child(result, "ruleId")),
      "GB 45438-2025 test clause",
    )
    assert_eq(report_test_string(report_test_child(result, "level")), "error")
    let message = report_test_string(
      report_test_child(report_test_child(result, "message"), "text"),
    )
    assert_true(message.contains("Location:"))
  }
}

///|
test "report SARIF deduplicates rule declarations" {
  let root = report_test_sarif_root(report_test_manual_report())
  let runs = report_test_array(report_test_child(root, "runs"))
  let driver = report_test_child(report_test_child(runs[0], "tool"), "driver")
  let rules = report_test_array(report_test_child(driver, "rules"))
  assert_eq(rules.length(), 1)
  assert_eq(
    report_test_string(report_test_child(rules[0], "id")),
    "GB 45438-2025 test clause",
  )
}

///|
test "report SARIF result has source artifactLocation" {
  let root = report_test_sarif_root(report_test_manual_report())
  let runs = report_test_array(report_test_child(root, "runs"))
  let results = report_test_array(report_test_child(runs[0], "results"))
  let locations = report_test_array(report_test_child(results[0], "locations"))
  let physical = report_test_child(locations[0], "physicalLocation")
  let artifact = report_test_child(physical, "artifactLocation")
  assert_eq(
    report_test_string(report_test_child(artifact, "uri")),
    report_test_manual_report().source,
  )
}

///|
test "report SARIF maps no-label info to note level" {
  let root = report_test_sarif_root(
    inspect_bytes(minimal_png(), source="clean.png"),
  )
  let runs = report_test_array(report_test_child(root, "runs"))
  let results = report_test_array(report_test_child(runs[0], "results"))
  assert_eq(results.length(), 1)
  assert_eq(report_test_string(report_test_child(results[0], "level")), "note")
  assert_eq(
    report_test_string(report_test_child(results[0], "ruleId")),
    "GB 45438-2025 6.1c",
  )
}

///|
test "human report includes every field and issue clause" {
  let text = render_human_report(report_test_manual_report())
  assert_true(text.contains("Source: " + report_test_manual_report().source))
  assert_true(text.contains("Label: 1"))
  assert_true(text.contains("ContentProducer: producer<&\"'"))
  assert_true(text.contains("ProduceID: produce-1"))
  assert_true(text.contains("ReservedCode1: reserved-one"))
  assert_true(text.contains("ContentPropagator: producer<&\"'"))
  assert_true(text.contains("PropagateID: produce-1"))
  assert_true(text.contains("ReservedCode2: reserved-two"))
  assert_true(text.contains("GB 45438-2025 test clause"))
  assert_true(text.contains("Needs decompression: yes"))
}

///|
test "report JSON retains unknown-format file error" {
  let report = inspect_bytes(b"\x00\x80\xff", source="bad.bin")
  guard parse_json(report_to_json(report)) is Ok(root) else {
    fail("Unknown-format report JSON did not parse")
  }
  assert_true(report_test_bool(report_test_child(root, "has_errors")))
  assert_true(!report_test_bool(report_test_child(root, "unique")))
  let issues = report_test_array(report_test_child(root, "issues"))
  assert_eq(issues.length(), 2)
  assert_eq(
    report_test_string(report_test_child(issues[0], "severity")),
    "error",
  )
  assert_eq(
    report_test_string(report_test_child(issues[1], "severity")),
    "info",
  )
}
