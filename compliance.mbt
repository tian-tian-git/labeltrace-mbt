///|
/// A structured TC260/GB 45438 compliance diagnostic with a stable code.
#derive(Eq)
pub(all) struct ComplianceIssue {
  /// Stable machine-readable rule code, e.g. `TC260_E_LABEL_VALUE`.
  code : String
  /// Diagnostic severity; any `Error` makes the result fail.
  severity : Severity
  /// Logical seven-field name or `AIGC` for carrier-level rules.
  field : String
  /// Human-readable explanation of the violation.
  message : String
}

///|
/// Constructs a structured compliance issue.
pub fn ComplianceIssue::new(
  code : String,
  severity : Severity,
  field : String,
  message : String,
) -> ComplianceIssue {
  { code, severity, field, message, }
}

///|
/// Aggregated compliance conclusion over one label or a whole file report.
#derive(Eq)
pub(all) struct ComplianceResult {
  /// All compliance diagnostics in deterministic field/occurrence order.
  issues : Array[ComplianceIssue]
  /// `true` when no `Error`-severity compliance issue was produced.
  passed : Bool
  /// Number of `Error` issues in `issues`.
  error_count : Int32
  /// Number of `Warning` issues in `issues`.
  warning_count : Int32
}

///|
/// Returns the overall pass/fail conclusion (`true` means pass).
pub fn ComplianceResult::pass(self : ComplianceResult) -> Bool {
  self.passed
}

///|
fn compliance_finish(issues : Array[ComplianceIssue]) -> ComplianceResult {
  let mut errors = 0
  let mut warnings = 0
  for issue in issues {
    if issue.severity is Error {
      errors += 1
    } else if issue.severity is Warning {
      warnings += 1
    }
  }
  { issues, passed: errors == 0, error_count: errors, warning_count: warnings, }
}

///|
fn compliance_check_characters(
  field : String,
  value : String,
  is_reserved : Bool,
  issues : Array[ComplianceIssue],
) -> Unit {
  let mut has_control = false
  let mut has_space = false
  let mut has_non_ascii = false
  for c in value {
    let code = c.to_int()
    if code == 0x20 {
      has_space = true
    } else if code < 0x21 || code == 0x7f {
      has_control = true
    } else if code > 0x7e {
      has_non_ascii = true
    }
  }
  if has_control {
    issues.push(
      ComplianceIssue::new(
        if is_reserved {
          "TC260_E_RESERVED_FORMAT"
        } else {
          "TC260_E_FIELD_CHARSET"
        },
        Error,
        field,
        if is_reserved {
          "ReservedCode contains control characters; expected an empty string or printable ASCII token."
        } else {
          "Field contains control characters; expected printable ASCII or escaped ASCII token."
        },
      ),
    )
  } else if has_space || has_non_ascii {
    issues.push(
      ComplianceIssue::new(
        if is_reserved {
          "TC260_W_RESERVED_FORMAT"
        } else {
          "TC260_W_FIELD_CHARSET"
        },
        Warning,
        field,
        if is_reserved {
          "ReservedCode contains spaces or non-ASCII characters; prefer an empty string or printable ASCII token."
        } else {
          "Field contains spaces or non-ASCII characters outside the preferred code-point set."
        },
      ),
    )
  }
}

///|
/// Structurally validates the seven TC260/GB 45438 fields of a parsed label.
///
/// Checks Label (`"1"`/`"2"`/`"3"`), non-empty producer/propagator identifiers,
/// producer first-write propagation equality (`ContentPropagator ==
/// ContentProducer` and `PropagateID == ProduceID` when `role` is `Producer`),
/// and ReservedCode character format. Warnings do not fail the conclusion.
pub fn validate_label_compliance(
  label : AigcLabel,
  role~ : Role = Producer,
) -> ComplianceResult {
  let issues : Array[ComplianceIssue] = []
  if LabelKind::from_string(label.label) is None {
    issues.push(
      ComplianceIssue::new(
        "TC260_E_LABEL_VALUE",
        Error,
        "Label",
        "Label must be exactly \"1\", \"2\", or \"3\".",
      ),
    )
  }
  if label.content_producer.is_empty() {
    issues.push(
      ComplianceIssue::new(
        "TC260_E_PRODUCER_EMPTY",
        Error,
        "ContentProducer",
        "ContentProducer must not be empty.",
      ),
    )
  }
  if label.produce_id.is_empty() {
    issues.push(
      ComplianceIssue::new(
        "TC260_E_PRODUCE_ID_EMPTY",
        Error,
        "ProduceID",
        "ProduceID must not be empty.",
      ),
    )
  }
  if label.content_propagator.is_empty() {
    issues.push(
      ComplianceIssue::new(
        "TC260_E_PROPAGATOR_EMPTY",
        Error,
        "ContentPropagator",
        "ContentPropagator must not be empty.",
      ),
    )
  }
  if label.propagate_id.is_empty() {
    issues.push(
      ComplianceIssue::new(
        "TC260_E_PROPAGATE_ID_EMPTY",
        Error,
        "PropagateID",
        "PropagateID must not be empty.",
      ),
    )
  }
  if role is Producer {
    if !label.content_producer.is_empty() &&
      !label.content_propagator.is_empty() &&
      label.content_propagator != label.content_producer {
      issues.push(
        ComplianceIssue::new(
          "TC260_E_FIRST_WRITE_PROPAGATOR",
          Error,
          "ContentPropagator",
          "On producer first write, ContentPropagator must equal ContentProducer.",
        ),
      )
    }
    if !label.produce_id.is_empty() &&
      !label.propagate_id.is_empty() &&
      label.propagate_id != label.produce_id {
      issues.push(
        ComplianceIssue::new(
          "TC260_E_FIRST_WRITE_PROPAGATE_ID",
          Error,
          "PropagateID",
          "On producer first write, PropagateID must equal ProduceID.",
        ),
      )
    }
  }
  if LabelKind::from_string(label.label) is Some(_) {
    compliance_check_characters("Label", label.label, false, issues)
  }
  compliance_check_characters(
    "ContentProducer",
    label.content_producer,
    false,
    issues,
  )
  compliance_check_characters("ProduceID", label.produce_id, false, issues)
  compliance_check_characters(
    "ReservedCode1",
    label.reserved_code1,
    true,
    issues,
  )
  compliance_check_characters(
    "ContentPropagator",
    label.content_propagator,
    false,
    issues,
  )
  compliance_check_characters("PropagateID", label.propagate_id, false, issues)
  compliance_check_characters(
    "ReservedCode2",
    label.reserved_code2,
    true,
    issues,
  )
  compliance_finish(issues)
}

///|
fn compliance_has_field_error(
  issues : Array[ComplianceIssue],
  field : String,
) -> Bool {
  for issue in issues {
    if issue.severity is Error && issue.field == field {
      return true
    }
  }
  false
}

///|
/// Appends pre-existing parse/carrier `Error` diagnostics that were not already
/// represented by a label-field compliance error on the same field.
fn compliance_append_existing_errors(
  existing : Array[Issue],
  fallback_field : String,
  issues : Array[ComplianceIssue],
) -> Unit {
  for item in existing {
    if item.severity is Error {
      let field = if item.location.is_empty() {
        fallback_field
      } else {
        item.location
      }
      if !compliance_has_field_error(issues, field) {
        issues.push(
          ComplianceIssue::new(
            "TC260_E_REPORT_DIAGNOSTIC",
            Error,
            field,
            item.message,
          ),
        )
      }
    }
  }
}

///|
/// Validates a whole inspection report for label presence, uniqueness, and
/// each recovered label's TC260 field semantics. Pre-existing `Error`
/// diagnostics (e.g. CRC, decompression, or missing-key errors) also fail it.
pub fn validate_report_compliance(
  report : FileReport,
  role~ : Role = Producer,
) -> ComplianceResult {
  let issues : Array[ComplianceIssue] = []
  if report.occurrences.is_empty() {
    issues.push(
      ComplianceIssue::new(
        "TC260_E_NO_LABEL",
        Error,
        "AIGC",
        "No implicit AIGC label occurrence was found in the file.",
      ),
    )
  } else if report.occurrences.length() > 1 {
    issues.push(
      ComplianceIssue::new(
        "TC260_E_MULTIPLE_LABELS",
        Error,
        "AIGC",
        "File contains " +
        report.occurrences.length().to_string() +
        " implicit AIGC labels; GB 45438-2025 requires exactly one.",
      ),
    )
  }
  for occurrence in report.occurrences {
    match occurrence.label {
      Some(label) =>
        issues.append(validate_label_compliance(label, role~).issues)
      None =>
        issues.push(
          ComplianceIssue::new(
            "TC260_E_LABEL_UNPARSEABLE",
            Error,
            "AIGC",
            "AIGC label fields could not be parsed at " +
            occurrence.location +
            ".",
          ),
        )
    }
  }
  compliance_append_existing_errors(report.issues, "file", issues)
  for occurrence in report.occurrences {
    compliance_append_existing_errors(occurrence.issues, "AIGC", issues)
  }
  compliance_finish(issues)
}

///|
/// Returns the structured compliance result for an inspection report.
pub fn FileReport::compliance(
  self : FileReport,
  role~ : Role = Producer,
) -> ComplianceResult {
  validate_report_compliance(self, role~)
}

///|
fn compliance_severity_name(severity : Severity) -> String {
  match severity {
    Error => "error"
    Warning => "warning"
    Info => "info"
  }
}

///|
/// Converts a compliance result to a JSON value (`pass`, counts, `issues`).
pub fn compliance_to_json(result : ComplianceResult) -> JsonValue {
  let items : Array[JsonValue] = []
  for issue in result.issues {
    items.push(
      Object([
        ("code", String(issue.code)),
        ("severity", String(compliance_severity_name(issue.severity))),
        ("field", String(issue.field)),
        ("message", String(issue.message)),
      ]),
    )
  }
  Object([
    ("pass", Bool(result.passed)),
    ("error_count", Number(result.error_count.to_double())),
    ("warning_count", Number(result.warning_count.to_double())),
    ("issues", Array(items)),
  ])
}
