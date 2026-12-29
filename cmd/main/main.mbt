///|
fn cli_join_path(directory : String, name : String) -> String {
  if directory.has_suffix("/") || directory.has_suffix("\\") {
    directory + name
  } else {
    directory + "/" + name
  }
}

///|
fn cli_bench(command : @lib.CliBench) -> Int32 {
  match
    @lib.run_inspect_bench(command.iterations, fn() -> UInt64 { @env.now() }) {
    Ok(report) => {
      println(@lib.bench_report_to_json(report))
      0
    }
    Err(message) => {
      println(message)
      2
    }
  }
}

///|
fn cli_scan_join(directory : String, relative : String) -> String {
  if directory.is_empty() || directory.has_suffix("/") {
    directory + relative
  } else {
    directory + "/" + relative
  }
}

///|
fn cli_join_documents(documents : Array[String]) -> String {
  let output = StringBuilder(capacity=256)
  output.write_char('[')
  for index in 0..<documents.length() {
    if index > 0 {
      output.write_char(',')
    }
    output.write_string(documents[index])
  }
  output.write_char(']')
  output.to_string()
}

///|
fn cli_json_reports(
  reports : Array[@lib.FileReport],
  role : @lib.Role,
) -> String {
  if reports.length() == 1 {
    return @lib.report_to_json(reports[0], role~)
  }
  let documents : Array[String] = []
  for report in reports {
    documents.push(@lib.report_to_json(report, role~))
  }
  cli_join_documents(documents)
}

///|
fn cli_sarif_reports(reports : Array[@lib.FileReport]) -> String {
  if reports.length() == 1 {
    return @lib.report_to_sarif(reports[0])
  }
  let documents : Array[String] = []
  for report in reports {
    documents.push(@lib.report_to_sarif(report))
  }
  cli_join_documents(documents)
}

///|
fn cli_html_escape(text : String) -> String {
  let output = StringBuilder(capacity=text.length() + 16)
  for char in text {
    match char {
      '&' => output.write_string("&amp;")
      '<' => output.write_string("&lt;")
      '>' => output.write_string("&gt;")
      '"' => output.write_string("&quot;")
      '\'' => output.write_string("&#39;")
      _ => output.write_char(char)
    }
  }
  output.to_string()
}

///|
fn cli_html_reports(reports : Array[@lib.FileReport]) -> String {
  if reports.length() == 1 {
    return @lib.report_to_html(reports[0])
  }
  let output = StringBuilder(capacity=4096)
  output.write_string(
    "<!doctype html><html lang=\"zh-CN\"><head><meta charset=\"utf-8\"><title>LabelTrace reports</title><style>body{font-family:system-ui,sans-serif;max-width:1100px;margin:2rem auto;padding:0 1rem}section{margin:1rem 0;border:1px solid #ccd5df;border-radius:8px;padding:1rem}pre{white-space:pre-wrap;overflow-wrap:anywhere}</style></head><body><h1>LabelTrace AIGC 隐式标识体检报告</h1>",
  )
  for report in reports {
    output.write_string("<section><h2>")
    output.write_string(cli_html_escape(report.source))
    output.write_string("</h2><pre>")
    output.write_string(cli_html_escape(@lib.render_human_report(report)))
    output.write_string("</pre></section>")
  }
  output.write_string("</body></html>")
  output.to_string()
}

///|
fn cli_human_reports(reports : Array[@lib.FileReport]) -> String {
  let output = StringBuilder(capacity=2048)
  for index in 0..<reports.length() {
    if index > 0 {
      output.write_char('\n')
    }
    output.write_string(@lib.render_human_report(reports[index]))
  }
  output.to_string()
}

///|
fn cli_inspect_file(
  path : String,
  data : Bytes,
  role : @lib.Role,
) -> @lib.FileReport {
  @lib.inspect_bytes(data, role~, source=path)
}

///|
fn cli_scan_error_report(path : String, message : String) -> @lib.FileReport {
  {
    source: path,
    file_format: "unknown",
    file_size: 0,
    occurrences: [],
    issues: [
      @lib.Issue::new(
        @lib.Severity::Error,
        "LabelTrace I/O",
        message,
        location=path,
      ),
    ],
    error_count: 1,
    warning_count: 0,
  }
}

///|
fn cli_post_write_error(report : @lib.FileReport) -> String? {
  if report.occurrences.length() != 1 {
    return Some(
      "Post-write verification failed: expected exactly one AIGC label, found " +
      report.occurrences.length().to_string() +
      ".",
    )
  }
  if report.has_errors() {
    return Some(
      "Post-write verification failed: output contains " +
      report.error_count.to_string() +
      " ERROR diagnostic(s).",
    )
  }
  None
}

///|
fn cli_label_success_message(
  output : String,
  report : @lib.FileReport,
  dedupe : Bool,
  input_report : @lib.FileReport,
  label : @lib.AigcLabel,
  role : @lib.Role,
) -> String {
  let message = StringBuilder(capacity=512)
  message.write_string("Wrote and re-read: " + output + "\n")
  message.write_string(
    "Post-write verification: exactly 1 AIGC label; ERROR diagnostics: " +
    report.error_count.to_string() +
    ".\n",
  )
  let role_name = match role {
    @lib.Role::Producer => "producer"
    @lib.Role::Propagator => "propagator"
  }
  message.write_string("Validation role: " + role_name + ".\n")
  if dedupe {
    message.write_string(
      "Dedupe enabled: explicitly consolidated " +
      input_report.occurrences.length().to_string() +
      " input AIGC label occurrence(s) into one output label.\n",
    )
    message.write_string(
      @lib.render_dedupe_merge_log(
        @lib.summarize_dedupe_merge(input_report, label),
      ),
    )
  }
  message.to_string()
}
