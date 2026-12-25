///|
fn report_severity(severity : Severity) -> String {
  match severity {
    Error => "error"
    Warning => "warning"
    Info => "info"
  }
}

///|
fn report_profile(profile : Profile) -> String {
  match profile {
    Tc260Xmp => "Tc260Xmp"
    ExifUserComment => "ExifUserComment"
    PngTextKeyword => "PngTextKeyword"
    JpegComment => "JpegComment"
    WebpXmp => "WebpXmp"
    GifXmp => "GifXmp"
    TiffXmp => "TiffXmp"
    TextJson => "TextJson"
  }
}

///|
fn report_encoding(encoding : JsonEncoding) -> String {
  match encoding {
    XmpInnerJson => "XmpInnerJson"
    GbOuterJson => "GbOuterJson"
  }
}

///|
fn report_issue_json(issue : Issue) -> JsonValue {
  Object([
    ("severity", String(report_severity(issue.severity))),
    ("clause", String(issue.clause)),
    ("message", String(issue.message)),
    ("location", String(issue.location)),
  ])
}

///|
fn report_issues_json(issues : Array[Issue]) -> JsonValue {
  let values : Array[JsonValue] = []
  for issue in issues {
    values.push(report_issue_json(issue))
  }
  Array(values)
}

///|
fn report_label_json(label : AigcLabel) -> JsonValue {
  Object([
    ("Label", String(label.label)),
    ("ContentProducer", String(label.content_producer)),
    ("ProduceID", String(label.produce_id)),
    ("ReservedCode1", String(label.reserved_code1)),
    ("ContentPropagator", String(label.content_propagator)),
    ("PropagateID", String(label.propagate_id)),
    ("ReservedCode2", String(label.reserved_code2)),
  ])
}

///|
fn report_occurrence_json(occurrence : LabelOccurrence) -> JsonValue {
  let label = match occurrence.label {
    Some(value) => report_label_json(value)
    None => Null
  }
  Object([
    ("profile", String(report_profile(occurrence.profile))),
    ("location", String(occurrence.location)),
    ("encoding", String(report_encoding(occurrence.encoding))),
    ("label", label),
    ("issues", report_issues_json(occurrence.issues)),
    ("needs_decompression", Bool(occurrence.needs_decompression)),
  ])
}

///|
/// Converts a complete inspection report to this package's own JSON value type.
///
/// When `include_compliance` is true, includes a `compliance` summary validated
/// under `role` alongside the standard report fields.
pub fn report_to_json_value(
  report : FileReport,
  role~ : Role = Producer,
  include_compliance~ : Bool = true,
) -> JsonValue {
  let occurrences : Array[JsonValue] = []
  for occurrence in report.occurrences {
    occurrences.push(report_occurrence_json(occurrence))
  }
  let members : Array[(String, JsonValue)] = [
    ("source", String(report.source)),
    ("format", String(report.file_format)),
    ("size", Number(report.file_size.to_double())),
    ("occurrence_count", Number(report.occurrences.length().to_double())),
    ("unique", Bool(report.occurrences.length() == 1)),
    ("has_errors", Bool(report.has_errors())),
    ("error_count", Number(report.error_count.to_double())),
    ("warning_count", Number(report.warning_count.to_double())),
    (
      "counts",
      Object([
        ("errors", Number(report.error_count.to_double())),
        ("warnings", Number(report.warning_count.to_double())),
        ("occurrences", Number(report.occurrences.length().to_double())),
      ]),
    ),
    ("occurrences", Array(occurrences)),
    ("issues", report_issues_json(report.issues)),
  ]
  if include_compliance {
    members.push(
      (
        "compliance",
        compliance_to_json(validate_report_compliance(report, role~)),
      ),
    )
  }
  Object(members)
}

///|
/// Serializes a complete inspection report as valid JSON.
pub fn report_to_json(
  report : FileReport,
  role~ : Role = Producer,
  include_compliance~ : Bool = true,
) -> String {
  json_stringify(report_to_json_value(report, role~, include_compliance~))
}

///|
fn report_html_escape(text : String) -> String {
  let output = StringBuilder(capacity=text.length() + 16)
  for c in text {
    match c {
      '&' => output.write_string("&amp;")
      '<' => output.write_string("&lt;")
      '>' => output.write_string("&gt;")
      '"' => output.write_string("&quot;")
      '\'' => output.write_string("&#39;")
      _ => output.write_char(c)
    }
  }
  output.to_string()
}

///|
fn report_html_issue(output : StringBuilder, issue : Issue) -> Unit {
  output.write_string("<li class=\"issue ")
  output.write_string(report_severity(issue.severity))
  output.write_string("\"><strong>")
  output.write_string(report_html_escape(issue.clause))
  output.write_string("</strong> <span>")
  output.write_string(report_html_escape(report_severity(issue.severity)))
  output.write_string("</span><p>")
  output.write_string(report_html_escape(issue.message))
  output.write_string("</p><small>")
  output.write_string(report_html_escape(issue.location))
  output.write_string("</small></li>")
}

///|
fn report_html_label(output : StringBuilder, label : AigcLabel) -> Unit {
  let fields = [
    ("Label", label.label),
    ("ContentProducer", label.content_producer),
    ("ProduceID", label.produce_id),
    ("ReservedCode1", label.reserved_code1),
    ("ContentPropagator", label.content_propagator),
    ("PropagateID", label.propagate_id),
    ("ReservedCode2", label.reserved_code2),
  ]
  output.write_string(
    "<table><thead><tr><th>字段</th><th>值</th></tr></thead><tbody>",
  )
  for field in fields {
    output.write_string("<tr><th>")
    output.write_string(report_html_escape(field.0))
    output.write_string("</th><td>")
    output.write_string(report_html_escape(field.1))
    output.write_string("</td></tr>")
  }
  output.write_string("</tbody></table>")
}

///|
/// Renders a self-contained offline HTML report with escaped dynamic content.
pub fn report_to_html(report : FileReport) -> String {
  let output = StringBuilder(capacity=4096)
  output.write_string(
    "<!doctype html><html lang=\"zh-CN\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>LabelTrace 报告 - ",
  )
  output.write_string(report_html_escape(report.source))
  output.write_string(
    "</title><style>body{font-family:system-ui,sans-serif;max-width:1100px;margin:2rem auto;padding:0 1rem;color:#172033;background:#f6f8fb}section{background:white;border:1px solid #d9e0ea;border-radius:10px;padding:1rem;margin:1rem 0}table{border-collapse:collapse;width:100%}th,td{border:1px solid #d9e0ea;padding:.45rem;text-align:left;overflow-wrap:anywhere}th{background:#eef3f8}.issue{border-left:4px solid #57708d;padding:.5rem;margin:.5rem 0;list-style:none}.issue.error{border-color:#bd2c2c}.issue.warning{border-color:#a66a00}.issue.info{border-color:#2876a8}.summary{display:flex;gap:1rem;flex-wrap:wrap}.compliance{background:#fff7df;border-color:#d9a928}small{overflow-wrap:anywhere}</style></head><body>",
  )
  output.write_string(
    "<h1>LabelTrace AIGC 隐式标识体检报告</h1><section><h2>中文摘要</h2><p>来源：",
  )
  output.write_string(report_html_escape(report.source))
  output.write_string("</p><div class=\"summary\"><span>格式：<strong>")
  output.write_string(report_html_escape(report.file_format))
  output.write_string("</strong></span><span>字节数：")
  output.write_string(report.file_size.to_string())
  output.write_string("</span><span>标识份数：")
  output.write_string(report.occurrences.length().to_string())
  output.write_string("</span><span>唯一标识：")
  output.write_string(
    if report.occurrences.length() == 1 {
      "是"
    } else {
      "否"
    },
  )
  output.write_string("</span><span>错误：")
  output.write_string(report.error_count.to_string())
  output.write_string("</span><span>警告：")
  output.write_string(report.warning_count.to_string())
  output.write_string(
    "</span></div></section><section><h2>文件级问题</h2><ul>",
  )
  for issue in report.issues {
    report_html_issue(output, issue)
  }
  output.write_string(
    "</ul></section><section><h2>标识载体与七字段</h2>",
  )
  for index in 0..<report.occurrences.length() {
    let occurrence = report.occurrences[index]
    output.write_string("<article><h3>标识 ")
    output.write_string((index + 1).to_string())
    output.write_string("</h3><p>Profile：")
    output.write_string(report_html_escape(report_profile(occurrence.profile)))
    output.write_string("<br>位置：")
    output.write_string(report_html_escape(occurrence.location))
    output.write_string("<br>Encoding：")
    output.write_string(
      report_html_escape(report_encoding(occurrence.encoding)),
    )
    output.write_string("<br>需要解压：")
    output.write_string(
      if occurrence.needs_decompression {
        "是"
      } else {
        "否"
      },
    )
    output.write_string("</p>")
    match occurrence.label {
      Some(label) => report_html_label(output, label)
      None => output.write_string("<p>未能恢复七字段标签。</p>")
    }
    output.write_string("<h4>字段与载体问题</h4><ul>")
    for issue in occurrence.issues {
      report_html_issue(output, issue)
    }
    output.write_string("</ul></article>")
  }
  output.write_string(
    "</section><section class=\"compliance\"><h2>合规提示</h2><p>本报告依据 GB 45438—2025 与 TC260 图片文件实践指南提供辅助检查，不构成执法认证结论。写入或去重应保留其他元数据；切勿删除、清除或隐匿法定 AI 标识。</p></section></body></html>",
  )
  output.to_string()
}

///|
fn report_sarif_level(severity : Severity) -> String {
  match severity {
    Error => "error"
    Warning => "warning"
    Info => "note"
  }
}

///|
fn report_contains_string(values : Array[String], expected : String) -> Bool {
  for value in values {
    if value == expected {
      return true
    }
  }
  false
}

///|
fn report_sarif_add_issue(
  issue : Issue,
  source : String,
  rule_ids : Array[String],
  rules : Array[JsonValue],
  results : Array[JsonValue],
) -> Unit {
  let rule_id = if issue.clause.is_empty() {
    "LabelTrace"
  } else {
    issue.clause
  }
  if !report_contains_string(rule_ids, rule_id) {
    rule_ids.push(rule_id)
    rules.push(
      Object([
        ("id", String(rule_id)),
        ("shortDescription", Object([("text", String(rule_id))])),
      ]),
    )
  }
  let message = if issue.location.is_empty() {
    issue.message
  } else {
    issue.message + " Location: " + issue.location
  }
  results.push(
    Object([
      ("ruleId", String(rule_id)),
      ("level", String(report_sarif_level(issue.severity))),
      ("message", Object([("text", String(message))])),
      (
        "locations",
        Array([
          Object([
            (
              "physicalLocation",
              Object([
                (
                  "artifactLocation",
                  Object([
                    (
                      "uri",
                      String(if source.is_empty() { "unknown" } else { source }),
                    ),
                  ]),
                ),
              ]),
            ),
          ]),
        ]),
      ),
    ]),
  )
}

///|
/// Serializes all file and occurrence diagnostics as SARIF 2.1.0.
pub fn report_to_sarif(report : FileReport) -> String {
  let rule_ids : Array[String] = []
  let rules : Array[JsonValue] = []
  let results : Array[JsonValue] = []
  for issue in report.issues {
    report_sarif_add_issue(issue, report.source, rule_ids, rules, results)
  }
  for occurrence in report.occurrences {
    for issue in occurrence.issues {
      report_sarif_add_issue(issue, report.source, rule_ids, rules, results)
    }
  }
  json_stringify(
    Object([
      ("$schema", String("https://json.schemastore.org/sarif-2.1.0.json")),
      ("version", String("2.1.0")),
      (
        "runs",
        Array([
          Object([
            (
              "tool",
              Object([
                (
                  "driver",
                  Object([
                    ("name", String("LabelTrace MBT")),
                    ("rules", Array(rules)),
                  ]),
                ),
              ]),
            ),
            ("results", Array(results)),
          ]),
        ]),
      ),
    ]),
  )
}

///|
fn report_human_issue(output : StringBuilder, issue : Issue) -> Unit {
  output.write_string("  [")
  output.write_string(report_severity(issue.severity))
  output.write_string("] ")
  output.write_string(issue.clause)
  output.write_string(": ")
  output.write_string(issue.message)
  if !issue.location.is_empty() {
    output.write_string(" (")
    output.write_string(issue.location)
    output.write_string(")")
  }
  output.write_string("\n")
}

///|
fn report_human_label(output : StringBuilder, label : AigcLabel) -> Unit {
  let fields = [
    ("Label", label.label),
    ("ContentProducer", label.content_producer),
    ("ProduceID", label.produce_id),
    ("ReservedCode1", label.reserved_code1),
    ("ContentPropagator", label.content_propagator),
    ("PropagateID", label.propagate_id),
    ("ReservedCode2", label.reserved_code2),
  ]
  for field in fields {
    output.write_string("    " + field.0 + ": " + field.1 + "\n")
  }
}

///|
/// Renders a CLI-readable report including every field and standards clause.
pub fn render_human_report(report : FileReport) -> String {
  let output = StringBuilder(capacity=1024)
  output.write_string("LabelTrace inspection report\n")
  output.write_string("Source: " + report.source + "\n")
  output.write_string("Format: " + report.file_format + "\n")
  output.write_string("Size: " + report.file_size.to_string() + " bytes\n")
  output.write_string(
    "Occurrences: " +
    report.occurrences.length().to_string() +
    "; unique: " +
    (if report.occurrences.length() == 1 { "yes" } else { "no" }) +
    "\n",
  )
  output.write_string(
    "Errors: " +
    report.error_count.to_string() +
    "; warnings: " +
    report.warning_count.to_string() +
    "\nFile issues:\n",
  )
  for issue in report.issues {
    report_human_issue(output, issue)
  }
  for index in 0..<report.occurrences.length() {
    let occurrence = report.occurrences[index]
    output.write_string("Occurrence " + (index + 1).to_string() + ":\n")
    output.write_string(
      "  Profile: " + report_profile(occurrence.profile) + "\n",
    )
    output.write_string("  Location: " + occurrence.location + "\n")
    output.write_string(
      "  Encoding: " + report_encoding(occurrence.encoding) + "\n",
    )
    output.write_string(
      "  Needs decompression: " +
      (if occurrence.needs_decompression { "yes" } else { "no" }) +
      "\n  Fields:\n",
    )
    match occurrence.label {
      Some(label) => report_human_label(output, label)
      None => output.write_string("    <unavailable>\n")
    }
    output.write_string("  Issues:\n")
    for issue in occurrence.issues {
      report_human_issue(output, issue)
    }
  }
  output.to_string()
}
