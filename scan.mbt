///|
/// Returns whether a filename has a scan-supported image extension.
pub fn is_scan_image_file(name : String) -> Bool {
  let lower = name.to_lower()
  for suffix in [".png", ".jpg", ".jpeg", ".webp", ".gif", ".tif", ".tiff"] {
    if lower.length() > suffix.length() && lower.has_suffix(suffix) {
      return true
    }
  }
  false
}

///|
/// Escapes one RFC 4180 CSV field, quoting commas, quotes, CR, and LF.
pub fn csv_escape_field(value : String) -> String {
  let mut needs_quotes = false
  for char in value {
    match char {
      ',' | '"' | '\r' | '\n' => {
        needs_quotes = true
        break
      }
      _ => ()
    }
  }
  if !needs_quotes {
    return value
  }
  let output = StringBuilder(capacity=value.length() + 2)
  output.write_char('"')
  for char in value {
    if char == '"' {
      output.write_string("\"\"")
    } else {
      output.write_char(char)
    }
  }
  output.write_char('"')
  output.to_string()
}

///|
fn scan_join_strings(values : Array[String], separator : String) -> String {
  let output = StringBuilder(capacity=64)
  for index in 0..<values.length() {
    if index > 0 {
      output.write_string(separator)
    }
    output.write_string(values[index])
  }
  output.to_string()
}

///|
fn scan_report_label_value(report : FileReport) -> String {
  let values : Array[String] = []
  for occurrence in report.occurrences {
    match occurrence.label {
      Some(label) => values.push(label.label)
      None => ()
    }
  }
  scan_join_strings(values, ";")
}

///|
fn scan_report_error_message(report : FileReport) -> String {
  let messages : Array[String] = []
  for issue in report.issues {
    if issue.severity is Error {
      messages.push(issue.message)
    }
  }
  for occurrence in report.occurrences {
    for issue in occurrence.issues {
      if issue.severity is Error {
        messages.push(issue.message)
      }
    }
  }
  scan_join_strings(messages, "; ")
}

///|
fn scan_csv_write_row(output : StringBuilder, fields : Array[String]) -> Unit {
  for index in 0..<fields.length() {
    if index > 0 {
      output.write_char(',')
    }
    output.write_string(csv_escape_field(fields[index]))
  }
  output.write_char('\n')
}

///|
fn scan_is_image_format(format : String) -> Bool {
  match format {
    "png" | "jpeg" | "webp" | "gif" | "tiff" => true
    _ => false
  }
}

///|
/// Inspects an extension-filtered scan file and rejects non-image text content.
///
/// A `.png` file containing plain UTF-8 text would otherwise be inspected as
/// standalone text with only an INFO no-label diagnostic. Scan marks that case
/// as an explicit image-format ERROR so CSV `compliant` reflects parsing.
pub fn inspect_scan_image(
  data : Bytes,
  relative_path : String,
  role : Role,
) -> FileReport {
  let report = inspect_bytes(data, role~, source=relative_path)
  if scan_is_image_format(report.file_format) || report.has_errors() {
    return report
  }
  let issues = report.issues.copy()
  issues.push(
    Issue::new(
      Error,
      "LabelTrace format detection",
      "Expected an image container for an image-extension scan entry, but detected " +
      report.file_format +
      ".",
      location=relative_path,
    ),
  )
  {
    source: report.source,
    file_format: report.file_format,
    file_size: report.file_size,
    occurrences: report.occurrences,
    issues,
    error_count: report.error_count + 1,
    warning_count: report.warning_count,
  }
}

///|
/// Serializes scan reports as CSV using `report.source` as the relative path.
///
/// `compliant` is true when the report has no ERROR diagnostic, matching the
/// CLI `verify` gate. The `label` column joins multiple recovered Label values
/// with `;`; `error` joins ERROR messages from file and occurrence issues.
pub fn reports_to_csv(reports : Array[FileReport]) -> String {
  let output = StringBuilder(capacity=128 + reports.length() * 128)
  output.write_string(
    "relative_path,format,occurrences,label,compliant,error\n",
  )
  for report in reports {
    scan_csv_write_row(output, [
      report.source,
      report.file_format,
      report.occurrences.length().to_string(),
      scan_report_label_value(report),
      if report.has_errors() {
        "false"
      } else {
        "true"
      },
      scan_report_error_message(report),
    ])
  }
  output.to_string()
}

///|
/// Serializes scan reports as a JSON array, including zero or one report.
pub fn scan_reports_to_json(
  reports : Array[FileReport],
  role~ : Role = Producer,
) -> String {
  let values : Array[JsonValue] = []
  for report in reports {
    values.push(report_to_json_value(report, role~))
  }
  json_stringify(Array(values))
}
