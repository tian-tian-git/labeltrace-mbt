///|
fn inspect_issue(
  severity : Severity,
  clause : String,
  message : String,
  location : String,
) -> Issue {
  { severity, clause, message, location, }
}

///|
fn inspect_has_prefix(data : Bytes, prefix : Bytes) -> Bool {
  if data.length() < prefix.length() {
    return false
  }
  for index in 0..<prefix.length() {
    if data[index] != prefix[index] {
      return false
    }
  }
  true
}

///|
/// Detects a supported container or UTF-8 text without inspecting metadata.
pub fn detect_file_format(data : Bytes) -> String {
  if inspect_has_prefix(data, png_signature()) {
    "png"
  } else if inspect_has_prefix(data, b"\xff\xd8") {
    "jpeg"
  } else if data.length() >= 12 &&
    inspect_has_prefix(data, b"RIFF") &&
    data[8:12].to_owned() == b"WEBP" {
    "webp"
  } else if inspect_has_prefix(data, b"GIF87a") ||
    inspect_has_prefix(data, b"GIF89a") {
    "gif"
  } else if tiff_has_magic(data) {
    "tiff"
  } else if data.is_empty() {
    "unknown"
  } else {
    try {
      ignore(@utf8.decode(data))
      "text"
    } catch {
      _ => "unknown"
    }
  }
}

///|
fn inspect_text_occurrence(
  profile : Profile,
  location : String,
  value : String,
  role : Role,
) -> LabelOccurrence {
  let parsed = parse_aigc_json(value)
  let issues = parsed.issues.copy()
  if parsed.label is Some(label) {
    issues.append(validate_aigc_label(label, role))
  }
  {
    profile,
    location,
    encoding: parsed.encoding,
    label: parsed.label,
    issues,
    needs_decompression: false,
  }
}

///|
fn inspect_count_severity(issues : Array[Issue], severity : Severity) -> Int32 {
  let mut count = 0
  for issue in issues {
    if issue.severity == severity {
      count += 1
    }
  }
  count
}

///|
fn inspect_occurrence_locations(occurrences : Array[LabelOccurrence]) -> String {
  let output = StringBuilder(capacity=64)
  for index in 0..<occurrences.length() {
    if index > 0 {
      output.write_string("; ")
    }
    output.write_string(
      (index + 1).to_string() + ". " + occurrences[index].location,
    )
  }
  output.to_string()
}

///|
fn inspect_finish_report(
  source : String,
  file_format : String,
  file_size : Int32,
  occurrences : Array[LabelOccurrence],
  issues : Array[Issue],
) -> FileReport {
  if occurrences.is_empty() {
    issues.push(
      inspect_issue(
        Info,
        "GB 45438-2025 6.1c",
        "No implicit AIGC label occurrence was found.",
        file_format,
      ),
    )
  } else if occurrences.length() > 1 {
    let locations = inspect_occurrence_locations(occurrences)
    issues.push(
      inspect_issue(
        Error,
        "GB 45438-2025 6.1c",
        "The file contains " +
        occurrences.length().to_string() +
        " implicit AIGC labels; exactly one is required. Locations: " +
        locations,
        locations,
      ),
    )
  }
  let mut error_count = inspect_count_severity(issues, Error)
  let mut warning_count = inspect_count_severity(issues, Warning)
  for occurrence in occurrences {
    error_count += inspect_count_severity(occurrence.issues, Error)
    warning_count += inspect_count_severity(occurrence.issues, Warning)
  }
  {
    source,
    file_format,
    file_size,
    occurrences,
    issues,
    error_count,
    warning_count,
  }
}

///|
/// Sniffs binary container formats purely from magic bytes (never filename).
pub fn sniff_container_format(data : Bytes) -> String {
  let format = detect_file_format(data)
  match format {
    "png" | "jpeg" | "webp" | "gif" | "tiff" => format
    _ => "unknown"
  }
}

///|
fn inspect_text_with_limits(
  data : Bytes,
  role : Role,
  file_issues : Array[Issue],
  limits : ResourceLimits,
) -> Array[LabelOccurrence] {
  let occurrences : Array[LabelOccurrence] = []
  let text = @utf8.decode(data) catch { _ => return occurrences }
  match xmp_values_for_limits(text, limits) {
    Err(message) =>
      if text.contains("TC260:AIGC") || text.contains(tc260_namespace) {
        file_issues.push(
          inspect_issue(
            Error,
            "LabelTrace resource limits",
            message,
            "UTF-8 text XMP",
          ),
        )
        return occurrences
      }
    Ok(values) =>
      if !values.is_empty() {
        for index in 0..<values.length() {
          occurrences.push(
            inspect_text_occurrence(
              Tc260Xmp,
              "UTF-8 text XMP value " + (index + 1).to_string(),
              values[index],
              role,
            ),
          )
        }
        return occurrences
      }
  }
  let trimmed = text.trim().to_owned()
  let looks_like_json = trimmed.length() > 0 && trimmed.unsafe_get(0) == '{'
  let looks_like_label = trimmed.contains("AIGC") ||
    (trimmed.contains("Label") && trimmed.contains("ContentProducer"))
  if looks_like_json && looks_like_label {
    if trimmed.length() > limits.max_xmp_input_chars {
      file_issues.push(
        inspect_issue(
          Error,
          "LabelTrace resource limits",
          "JSON label document exceeds configured input limit of " +
          limits.max_xmp_input_chars.to_string() +
          " code units.",
          "UTF-8 text JSON document",
        ),
      )
      return occurrences
    }
    occurrences.push(
      inspect_text_occurrence(
        TextJson,
        "UTF-8 text JSON document",
        trimmed,
        role,
      ),
    )
  }
  occurrences
}

///|
/// Inspects every supported AIGC carrier and aggregates all diagnostics.
///
/// UTF-8 text may contain either XMP or one inner/outer JSON label. Unknown
/// bytes produce an explicit file-level error rather than a no-label result.
pub fn inspect_bytes(
  data : Bytes,
  role~ : Role = Producer,
  source~ : String = "",
) -> FileReport {
  inspect_bytes_with_limits(data, ResourceLimits::default(), role~, source~)
}

///|
/// Inspects a file with explicit parser resource limits and magic-first routing.
///
/// Binary container magic always selects the parser even when `source` has a
/// misleading extension. The `.tif`/`.tiff` extension is only a legacy fallback
/// when magic is not a known binary image format.
pub fn inspect_bytes_with_limits(
  data : Bytes,
  limits : ResourceLimits,
  role~ : Role = Producer,
  source~ : String = "",
) -> FileReport {
  let detected_format = detect_file_format(data)
  let sniffed = match detected_format {
    "png" | "jpeg" | "webp" | "gif" | "tiff" => detected_format
    _ => "unknown"
  }
  let file_format = if sniffed != "unknown" {
    sniffed
  } else if tiff_source_has_extension(source) {
    "tiff"
  } else {
    detected_format
  }
  let occurrences : Array[LabelOccurrence] = []
  let issues : Array[Issue] = []
  match limits.validate() {
    Err(message) => {
      issues.push(
        inspect_issue(Error, "LabelTrace resource limits", message, "limits"),
      )
      return inspect_finish_report(
        source,
        file_format,
        data.length(),
        occurrences,
        issues,
      )
    }
    Ok(_) => ()
  }
  match file_format {
    "png" => {
      let result = inspect_png_occurrences(data, role, limits~)
      occurrences.append(result.0)
      issues.append(result.1)
    }
    "jpeg" => {
      let result = inspect_jpeg_occurrences(data, role, limits~)
      occurrences.append(result.0)
      issues.append(result.1)
    }
    "webp" => {
      let result = inspect_webp_occurrences(data, role, limits~)
      occurrences.append(result.0)
      issues.append(result.1)
    }
    "gif" => {
      let result = inspect_gif_occurrences(data, role, limits~)
      occurrences.append(result.0)
      issues.append(result.1)
    }
    "tiff" => {
      let result = inspect_tiff_occurrences(data, role, limits~)
      occurrences.append(result.0)
      issues.append(result.1)
    }
    "text" =>
      occurrences.append(inspect_text_with_limits(data, role, issues, limits))
    _ =>
      issues.push(
        inspect_issue(
          Error,
          "LabelTrace format detection",
          "Unknown file format; expected PNG, JPEG, WebP, GIF, TIFF/DNG, or valid UTF-8 text.",
          "file signature",
        ),
      )
  }
  inspect_finish_report(source, file_format, data.length(), occurrences, issues)
}

///|
/// Errors returned by the safe XMP writer facade.
#derive(Eq)
pub(all) enum WriteError {
  InvalidFormat(String)
  DuplicateLabel(String)
  UnsupportedWriteMode(String)
  InvalidLabel(String)
}

///|
/// Converts a write error into a human-readable diagnostic.
pub fn write_error_message(error : WriteError) -> String {
  match error {
    InvalidFormat(message) => "Invalid format: " + message
    DuplicateLabel(message) => "Duplicate label: " + message
    UnsupportedWriteMode(message) => "Unsupported write mode: " + message
    InvalidLabel(message) => "Invalid label: " + message
  }
}

///|
fn inspect_basic_write_error(label : AigcLabel, role : Role) -> String? {
  if LabelKind::from_string(label.label) is None {
    return Some("Label must be exactly \"1\", \"2\", or \"3\".")
  }
  let required = [
    ("ContentProducer", label.content_producer),
    ("ProduceID", label.produce_id),
    ("ContentPropagator", label.content_propagator),
    ("PropagateID", label.propagate_id),
  ]
  for field in required {
    if field.1.is_empty() {
      return Some(field.0 + " must not be empty.")
    }
  }
  if role is Producer {
    if label.content_propagator != label.content_producer {
      return Some(
        "On producer first write, ContentPropagator must equal ContentProducer (use role=Propagator or --role propagator for propagation writes).",
      )
    }
    if label.propagate_id != label.produce_id {
      return Some(
        "On producer first write, PropagateID must equal ProduceID (use role=Propagator or --role propagator for propagation writes).",
      )
    }
  }
  None
}

///|
fn inspect_write_error(message : String) -> WriteError {
  if message.contains("UnsupportedWriteMode") ||
    message.contains("Compressed XMP") ||
    message.contains("segment limit") {
    UnsupportedWriteMode(message)
  } else if message.contains("dedupe") ||
    message.contains("Duplicate") ||
    message.contains("duplicate") ||
    message.contains("Multiple") ||
    message.contains("multiple") {
    DuplicateLabel(message)
  } else if message.contains("Cannot safely") {
    UnsupportedWriteMode(message)
  } else {
    InvalidFormat(message)
  }
}

///|
fn inspect_contains_issue(issues : Array[Issue], expected : Issue) -> Bool {
  for issue in issues {
    if issue == expected {
      return true
    }
  }
  false
}

///|
fn inspect_issue_was_present(before : FileReport, expected : Issue) -> Bool {
  if inspect_contains_issue(before.issues, expected) {
    return true
  }
  for original in before.occurrences {
    if inspect_contains_issue(original.issues, expected) {
      return true
    }
  }
  false
}

///|
fn inspect_new_error(before : FileReport, after : FileReport) -> Issue? {
  for issue in after.issues {
    if issue.severity is Error && !inspect_issue_was_present(before, issue) {
      return Some(issue)
    }
  }
  for occurrence in after.occurrences {
    for issue in occurrence.issues {
      if issue.severity is Error && !inspect_issue_was_present(before, issue) {
        return Some(issue)
      }
    }
  }
  None
}

///|
/// Adds or minimally updates one XMP label in PNG, JPEG, WebP, or image-bearing GIF bytes.
///
/// The seven fields receive write-time validation under `role` (default
/// `Propagator` for backward compatibility with existing callers). With
/// `role=Producer`, Annex E Note 1 first-write equality between propagator and
/// producer fields is enforced before writing. Duplicate carriers are never
/// discarded implicitly: conflicting duplicates require `dedupe=true`.
/// A successful result is re-inspected under the same `role` and must contain
/// exactly one occurrence and no diagnostic error that was not already present
/// in the input.
pub fn write_xmp_label(
  data : Bytes,
  label : AigcLabel,
  dedupe : Bool,
  role~ : Role = Propagator,
) -> Result[Bytes, WriteError] {
  match inspect_basic_write_error(label, role) {
    Some(message) => return Err(InvalidLabel(message))
    None => ()
  }
  let file_format = detect_file_format(data)
  if file_format == "unknown" {
    return Err(InvalidFormat("Unknown input file format."))
  }
  if file_format == "tiff" {
    return Err(
      UnsupportedWriteMode(
        "TIFF XMP writing is not supported; inspection is available.",
      ),
    )
  }
  if file_format == "text" {
    return Err(
      UnsupportedWriteMode(
        "Standalone text and EXIF-only labels are not writable; use PNG, JPEG, WebP, or GIF XMP.",
      ),
    )
  }
  let before = inspect_bytes(data, role~)
  if !dedupe && before.occurrences.length() > 1 {
    return Err(
      DuplicateLabel(
        "Input contains multiple AIGC labels; set dedupe=true to consolidate them.",
      ),
    )
  }
  let written = match file_format {
    "png" => write_png_xmp(data, label, dedupe)
    "jpeg" => write_jpeg_xmp(data, label, dedupe)
    "webp" => write_webp_xmp(data, label, dedupe)
    "gif" => write_gif_xmp(data, label, dedupe)
    _ => return Err(InvalidFormat("Unsupported input file format."))
  }
  match written {
    Err(message) => Err(inspect_write_error(message))
    Ok(output) => {
      let after = inspect_bytes(output, role~)
      if after.occurrences.length() != 1 {
        return Err(
          InvalidFormat(
            "Write verification expected exactly one AIGC occurrence, found " +
            after.occurrences.length().to_string() +
            ".",
          ),
        )
      }
      match inspect_new_error(before, after) {
        Some(issue) =>
          Err(
            InvalidFormat(
              "Write verification found a new error: " + issue.message,
            ),
          )
        None => {
          for issue in after.issues {
            if issue.severity is Error &&
              issue.clause == "LabelTrace resource limits" {
              return Err(InvalidFormat(issue.message))
            }
          }
          Ok(output)
        }
      }
    }
  }
}

///|
/// Lists the intentionally safe capabilities exposed by this package.
pub fn safety_capabilities() -> Array[String] {
  ["read", "validate", "write_xmp", "dedupe_with_explicit_opt_in"]
}
