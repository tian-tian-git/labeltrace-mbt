///|
/// The severity of a validation or inspection issue.
#derive(Eq)
pub(all) enum Severity {
  Error
  Warning
  Info
}

///|
/// A standards-referenced diagnostic produced while parsing or validating.
#derive(Eq)
pub(all) struct Issue {
  /// The severity of this diagnostic.
  severity : Severity
  /// The precise standard clause to which this diagnostic refers.
  clause : String
  /// A human-readable explanation of the problem.
  message : String
  /// The field, metadata carrier, or file location associated with the issue.
  location : String
}

///|
/// Constructs an issue, using an empty location when none is supplied.
pub fn Issue::new(
  severity : Severity,
  clause : String,
  message : String,
  location~ : String = "",
) -> Issue {
  { severity, clause, message, location, }
}

///|
/// The actor role used for role-specific AIGC label validation.
#derive(Eq)
pub(all) enum Role {
  Producer
  Propagator
}

///|
/// The semantic meaning of the GB 45438-2025 `Label` value.
#derive(Eq)
pub(all) enum LabelKind {
  Belongs
  Likely
  Suspected
}

///|
/// Decodes a GB 45438-2025 label string (`"1"`, `"2"`, or `"3"`).
pub fn LabelKind::from_string(value : String) -> LabelKind? {
  match value {
    "1" => Some(Belongs)
    "2" => Some(Likely)
    "3" => Some(Suspected)
    _ => None
  }
}

///|
/// Encodes a label kind as its GB 45438-2025 string value.
pub fn LabelKind::to_string(self : LabelKind) -> String {
  match self {
    Belongs => "1"
    Likely => "2"
    Suspected => "3"
  }
}

///|
/// Decodes a numeric GB 45438-2025 label value (`1`, `2`, or `3`).
pub fn LabelKind::from_int(value : Int32) -> LabelKind? {
  match value {
    1 => Some(Belongs)
    2 => Some(Likely)
    3 => Some(Suspected)
    _ => None
  }
}

///|
/// Encodes a label kind as its numeric value (`1`, `2`, or `3`).
pub fn LabelKind::to_int(self : LabelKind) -> Int32 {
  match self {
    Belongs => 1
    Likely => 2
    Suspected => 3
  }
}

///|
/// A supported file-metadata carrier for an AIGC implicit label.
#derive(Eq)
pub(all) enum Profile {
  Tc260Xmp
  ExifUserComment
  PngTextKeyword
  JpegComment
  WebpXmp
  GifXmp
  TiffXmp
  TextJson
}

///|
/// Distinguishes the XMP inner seven-field JSON form from the GB outer form.
#derive(Eq)
pub(all) enum JsonEncoding {
  XmpInnerJson
  GbOuterJson
}

///|
/// The seven string fields defined by GB 45438-2025 Annex E.
#derive(Eq)
pub(all) struct AigcLabel {
  /// The generation-synthesis classification: `"1"`, `"2"`, or `"3"`.
  label : String
  /// The code or name of the content generation service provider.
  content_producer : String
  /// The identifier assigned by the producer to the content.
  produce_id : String
  /// The first reserved extension field; an empty string is permitted.
  reserved_code1 : String
  /// The code or name of the content propagation service provider.
  content_propagator : String
  /// The identifier assigned by the propagator to the content.
  propagate_id : String
  /// The second reserved extension field; an empty string is permitted.
  reserved_code2 : String
}

///|
/// Constructs a label with empty reserved fields unless explicitly supplied.
pub fn AigcLabel::new(
  label : String,
  content_producer : String,
  produce_id : String,
  content_propagator : String,
  propagate_id : String,
  reserved_code1~ : String = "",
  reserved_code2~ : String = "",
) -> AigcLabel {
  {
    label,
    content_producer,
    produce_id,
    reserved_code1,
    content_propagator,
    propagate_id,
    reserved_code2,
  }
}

///|
/// The result of parsing either supported JSON representation of a label.
#derive(Eq)
pub(all) struct LabelParseResult {
  /// A best-effort seven-field label, retained when field errors are recoverable.
  label : AigcLabel?
  /// Syntax, encoding, and field diagnostics encountered during parsing.
  issues : Array[Issue]
  /// The JSON representation selected or inferred by the parser.
  encoding : JsonEncoding
}

///|
/// One physical or logical occurrence of an AIGC label in a file.
#derive(Eq)
pub(all) struct LabelOccurrence {
  /// The metadata carrier profile in which the occurrence was found.
  profile : Profile
  /// A human-readable location within the source file.
  location : String
  /// The inner-JSON or outer-JSON encoding used by this occurrence.
  encoding : JsonEncoding
  /// The parsed label, if one could be recovered.
  label : AigcLabel?
  /// Diagnostics specific to this occurrence.
  issues : Array[Issue]
  /// Whether reading the carrier requires decompression before parsing.
  needs_decompression : Bool
}

///|
/// Aggregated inspection results for one source file.
#derive(Eq)
pub(all) struct FileReport {
  /// The source name or path supplied by the caller.
  source : String
  /// The detected file format.
  file_format : String
  /// The source size in bytes.
  file_size : Int32
  /// All discovered label occurrences, including conflicting duplicates.
  occurrences : Array[LabelOccurrence]
  /// File-level diagnostics not attached to a single occurrence.
  issues : Array[Issue]
  /// The number of error-severity diagnostics in the report.
  error_count : Int32
  /// The number of warning-severity diagnostics in the report.
  warning_count : Int32
}

///|
/// Returns whether this report contains at least one error-severity issue.
pub fn FileReport::has_errors(self : FileReport) -> Bool {
  self.error_count > 0
}

///|
fn make_issue(
  severity : Severity,
  clause : String,
  message : String,
  location : String,
) -> Issue {
  { severity, clause, message, location, }
}

///|
fn validate_value_characters(
  field_name : String,
  value : String,
  issues : Array[Issue],
) -> Unit {
  let mut has_space = false
  let mut has_non_ascii = false
  let mut has_control = false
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
      make_issue(
        Error,
        "GB 45438-2025 Annex E b)",
        "Field contains a control character; use printable ASCII or a standards-compliant escaped value.",
        field_name,
      ),
    )
  }
  if has_non_ascii {
    issues.push(
      make_issue(
        Warning,
        "GB 45438-2025 Annex E b)",
        "Field contains non-ASCII characters; verify encoding and single-byte metadata compatibility.",
        field_name,
      ),
    )
  }
  if has_space {
    issues.push(
      make_issue(
        Warning,
        "GB 45438-2025 Annex E b)",
        "Field contains spaces, which are outside the preferred code-point set.",
        field_name,
      ),
    )
  }
}

///|
fn require_nonempty(
  field_name : String,
  value : String,
  issues : Array[Issue],
) -> Unit {
  if value.is_empty() {
    issues.push(
      make_issue(
        Error,
        "GB 45438-2025 Annex E b)",
        "This required identifier field must not be empty.",
        field_name,
      ),
    )
  }
}

///|
/// Validates all seven fields for a producer or propagator workflow.
///
/// The four producer/propagator code and identifier fields must be non-empty.
/// Producers must also satisfy the first-write equality rule from Annex E Note 1.
pub fn validate_aigc_label(label : AigcLabel, role : Role) -> Array[Issue] {
  let issues : Array[Issue] = []
  if LabelKind::from_string(label.label) is None {
    issues.push(
      make_issue(
        Error,
        "GB 45438-2025 Annex E b)",
        "Label must be exactly \"1\", \"2\", or \"3\".",
        "Label",
      ),
    )
  }
  require_nonempty("ContentProducer", label.content_producer, issues)
  require_nonempty("ProduceID", label.produce_id, issues)
  require_nonempty("ContentPropagator", label.content_propagator, issues)
  require_nonempty("PropagateID", label.propagate_id, issues)
  if role is Producer {
    if label.content_propagator != label.content_producer {
      issues.push(
        make_issue(
          Error,
          "GB 45438-2025 Annex E b) Note 1",
          "On first producer write, ContentPropagator must equal ContentProducer.",
          "ContentPropagator",
        ),
      )
    }
    if label.propagate_id != label.produce_id {
      issues.push(
        make_issue(
          Error,
          "GB 45438-2025 Annex E b) Note 1",
          "On first producer write, PropagateID must equal ProduceID.",
          "PropagateID",
        ),
      )
    }
  }
  validate_value_characters("Label", label.label, issues)
  validate_value_characters("ContentProducer", label.content_producer, issues)
  validate_value_characters("ProduceID", label.produce_id, issues)
  validate_value_characters("ReservedCode1", label.reserved_code1, issues)
  validate_value_characters(
    "ContentPropagator",
    label.content_propagator,
    issues,
  )
  validate_value_characters("PropagateID", label.propagate_id, issues)
  validate_value_characters("ReservedCode2", label.reserved_code2, issues)
  issues
}

///|
/// Returns whether an issue collection contains at least one error.
pub fn has_error_severity(issues : Array[Issue]) -> Bool {
  for issue in issues {
    if issue.severity is Error {
      return true
    }
  }
  false
}
