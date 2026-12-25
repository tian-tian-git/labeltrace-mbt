///|
fn html_pad2(value : Int64) -> String {
  if value < 10L {
    "0" + value.to_string()
  } else {
    value.to_string()
  }
}

///|
fn html_pad4(value : Int64) -> String {
  if value >= 100000L {
    return "+" + value.to_string()
  }
  if value >= 10000L {
    return "+0" + value.to_string()
  }
  if value >= 1000L {
    return value.to_string()
  }
  if value >= 100L {
    return "0" + value.to_string()
  }
  if value >= 10L {
    return "00" + value.to_string()
  }
  "000" + value.to_string()
}

///|
/// Formats non-negative Unix-epoch milliseconds (`UInt64`) as UTC ISO-8601.
///
/// Years beyond 9999 use the extended `+YYYYYY` prefix, matching ISO-8601.
pub fn epoch_ms_to_iso8601(ms : UInt64) -> String {
  let total_seconds = (ms / 1000UL).reinterpret_as_int64()
  let days = total_seconds / 86400L
  let seconds_of_day = total_seconds % 86400L
  let z = days + 719468L
  let era = (if z >= 0L { z } else { z - 146096L }) / 146097L
  let doe = z - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let day = doy - (153L * mp + 2L) / 5L + 1L
  let month = mp + (if mp < 10L { 3L } else { -9L })
  let year = y + (if month <= 2L { 1L } else { 0L })
  let hour = seconds_of_day / 3600L
  let minute = seconds_of_day % 3600L / 60L
  let second = seconds_of_day % 60L
  let millis = (ms % 1000UL).reinterpret_as_int64()
  let millis_text = if millis < 100L {
    if millis < 10L {
      "00" + millis.to_string()
    } else {
      "0" + millis.to_string()
    }
  } else {
    millis.to_string()
  }
  html_pad4(year) +
  "-" +
  html_pad2(month) +
  "-" +
  html_pad2(day) +
  "T" +
  html_pad2(hour) +
  ":" +
  html_pad2(minute) +
  ":" +
  html_pad2(second) +
  "." +
  millis_text +
  "Z"
}

///|
fn html_report_label_values(report : FileReport) -> String {
  let values : Array[String] = []
  for occurrence in report.occurrences {
    match occurrence.label {
      Some(label) => values.push(label.label)
      None => ()
    }
  }
  if values.is_empty() {
    return "无"
  }
  let joined = StringBuilder(capacity=32)
  for index in 0..<values.length() {
    if index > 0 {
      joined.write_string("; ")
    }
    joined.write_string(values[index])
  }
  joined.to_string()
}

///|
fn html_report_compliance_issues(
  output : StringBuilder,
  result : ComplianceResult,
) -> Unit {
  if result.issues.is_empty() {
    output.write_string(
      "<p>未发现合规 Issue（无字段或载体错误）。</p>",
    )
    return
  }
  output.write_string(
    "<table class=\"compliance-issues\"><thead><tr><th>代码</th><th>级别</th><th>字段</th><th>说明</th></tr></thead><tbody>",
  )
  for issue in result.issues {
    output.write_string("<tr class=\"")
    output.write_string(compliance_severity_name(issue.severity))
    output.write_string("\"><td><code>")
    output.write_string(report_html_escape(issue.code))
    output.write_string("</code></td><td>")
    output.write_string(
      report_html_escape(compliance_severity_name(issue.severity)),
    )
    output.write_string("</td><td>")
    output.write_string(report_html_escape(issue.field))
    output.write_string("</td><td>")
    output.write_string(report_html_escape(issue.message))
    output.write_string("</td></tr>")
  }
  output.write_string("</tbody></table>")
}

///|
fn compliance_html_file_section(
  output : StringBuilder,
  report : FileReport,
  file_hash : String,
  role : Role,
) -> Unit {
  let compliance = validate_report_compliance(report, role~)
  output.write_string(
    "<section class=\"file-report\"><h2>文件概览</h2><table><tbody>",
  )
  let rows = [
    ("来源文件", report.source),
    ("文件格式", report.file_format),
    ("文件大小（字节）", report.file_size.to_string()),
    (
      "文件哈希（SHA-256）",
      if file_hash.is_empty() {
        "未提供"
      } else {
        file_hash
      },
    ),
    ("标识出现次数", report.occurrences.length().to_string()),
    ("Label 值", html_report_label_values(report)),
    (
      "综合合规结论",
      if compliance.passed {
        "通过"
      } else {
        "未通过"
      },
    ),
    ("文件报告错误诊断数", report.error_count.to_string()),
    ("文件报告警告诊断数", report.warning_count.to_string()),
  ]
  for row in rows {
    output.write_string("<tr><th>")
    output.write_string(report_html_escape(row.0))
    output.write_string("</th><td>")
    output.write_string(report_html_escape(row.1))
    output.write_string("</td></tr>")
  }
  output.write_string(
    "</tbody></table><h2>合规 Issue 列表</h2><p>共 " +
    compliance.issues.length().to_string() +
    " 条合规 issue（Error " +
    compliance.error_count.to_string() +
    " / Warning " +
    compliance.warning_count.to_string() +
    "）。</p>",
  )
  html_report_compliance_issues(output, compliance)
  output.write_string("<h2>标识载体与七字段</h2>")
  if report.occurrences.is_empty() {
    output.write_string("<p>未检出隐式 AIGC 标识载体。</p>")
  }
  for index in 0..<report.occurrences.length() {
    let occurrence = report.occurrences[index]
    output.write_string("<article><h3>标识 ")
    output.write_string((index + 1).to_string())
    output.write_string("</h3><p>载体：")
    output.write_string(report_html_escape(report_profile(occurrence.profile)))
    output.write_string("<br>位置：")
    output.write_string(report_html_escape(occurrence.location))
    output.write_string("</p>")
    match occurrence.label {
      Some(label) => report_html_label(output, label)
      None => output.write_string("<p>未能恢复七字段标签。</p>")
    }
    if !occurrence.issues.is_empty() {
      output.write_string("<h4>载体原始诊断</h4><ul>")
      for issue in occurrence.issues {
        report_html_issue(output, issue)
      }
      output.write_string("</ul>")
    }
    output.write_string("</article>")
  }
  if !report.issues.is_empty() {
    output.write_string("<h2>文件原始诊断明细</h2><ul>")
    for issue in report.issues {
      report_html_issue(output, issue)
    }
    output.write_string("</ul>")
  }
  output.write_string("</section>")
}

///|
fn compliance_html_head(title : String) -> String {
  "<!doctype html><html lang=\"zh-CN\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; style-src 'unsafe-inline'\"><title>" +
  report_html_escape(title) +
  "</title><style>body{font-family:system-ui,-apple-system,sans-serif;max-width:1120px;margin:1.5rem auto;padding:0 1rem;color:#182230;background:#f5f7fa;line-height:1.55}section{background:#fff;border:1px solid #d5dde8;border-radius:8px;padding:1rem 1.25rem;margin:1rem 0}table{border-collapse:collapse;width:100%;margin:.5rem 0 1rem}th,td{border:1px solid #d5dde8;padding:.45rem .6rem;text-align:left;vertical-align:top;overflow-wrap:anywhere}th{background:#edf2f8}article{border-top:1px dashed #c5cfdd;padding-top:.5rem}tr.error td{border-left:3px solid #b42318}tr.warning td{border-left:3px solid #b54708}code{font-family:ui-monospace,monospace}footer{color:#4a5568;font-size:.92rem}</style></head><body>"
}

///|
/// Renders one self-contained Chinese HTML compliance report as a pure function.
///
/// Uses inline CSS only, includes a restrictive CSP (no external network or
/// script execution), escapes every dynamic field, and lists SHA-256 (when
/// supplied), size, format, occurrence count, Label values, generation time,
/// and structured compliance issues.
pub fn report_to_compliance_html(
  report : FileReport,
  file_hash~ : String = "",
  generated_at~ : String = "",
  role~ : Role = Producer,
) -> String {
  let output = StringBuilder(capacity=8192)
  output.write_string(
    compliance_html_head("LabelTrace 合规报告 - " + report.source),
  )
  output.write_string(
    "<h1>LabelTrace AIGC 隐式标识合规报告</h1><p>生成时间（UTC）：<time>",
  )
  output.write_string(
    report_html_escape(
      if generated_at.is_empty() {
        "未指定"
      } else {
        generated_at
      },
    ),
  )
  output.write_string("</time></p>")
  compliance_html_file_section(output, report, file_hash, role)
  output.write_string(
    "<footer><h2>合规提示</h2><p>本报告依据 GB 45438—2025 与 TC260 图片文件实践指南提供工程辅助检查，不构成执法认证结论。请保留法定 AI 标识，切勿删除、清除或隐匿法定 AI 标识。</p></footer></body></html>",
  )
  output.to_string()
}

///|
/// Renders multiple file reports into one self-contained Chinese HTML document.
///
/// `hashes[i]` (when present) is the SHA-256 hex of `reports[i]`'s input bytes.
pub fn reports_to_compliance_html(
  reports : Array[FileReport],
  hashes~ : Array[String] = [],
  generated_at~ : String = "",
  role~ : Role = Producer,
) -> String {
  let output = StringBuilder(capacity=8192 * (reports.length() + 1))
  output.write_string(compliance_html_head("LabelTrace 合规汇总报告"))
  output.write_string(
    "<h1>LabelTrace AIGC 隐式标识合规汇总报告</h1><p>生成时间（UTC）：<time>",
  )
  output.write_string(
    report_html_escape(
      if generated_at.is_empty() {
        "未指定"
      } else {
        generated_at
      },
    ),
  )
  output.write_string(
    "</time></p><p>文件总数：<strong>" +
    reports.length().to_string() +
    "</strong></p>",
  )
  for index in 0..<reports.length() {
    let hash = if index < hashes.length() { hashes[index] } else { "" }
    compliance_html_file_section(output, reports[index], hash, role)
  }
  output.write_string(
    "<footer><h2>合规提示</h2><p>本报告依据 GB 45438—2025 与 TC260 图片文件实践指南提供工程辅助检查，不构成执法认证结论。请保留法定 AI 标识，切勿删除、清除或隐匿法定 AI 标识。</p></footer></body></html>",
  )
  output.to_string()
}
