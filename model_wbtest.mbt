///|
fn valid_label() -> AigcLabel {
  AigcLabel::new("1", "producer", "produce-1", "producer", "produce-1")
}

///|
test "AigcLabel new defaults both reserved fields to empty" {
  let label = valid_label()
  assert_eq(label.reserved_code1, "")
  assert_eq(label.reserved_code2, "")
}

///|
test "AigcLabel new accepts explicit reserved fields" {
  let label = AigcLabel::new(
    "2",
    "p",
    "id",
    "p",
    "id",
    reserved_code1="r1",
    reserved_code2="r2",
  )
  assert_eq(label.reserved_code1, "r1")
  assert_eq(label.reserved_code2, "r2")
}

///|
test "LabelKind decodes belongs" {
  assert_true(LabelKind::from_string("1") is Some(LabelKind::Belongs))
}

///|
test "LabelKind decodes likely" {
  assert_true(LabelKind::from_string("2") is Some(LabelKind::Likely))
}

///|
test "LabelKind decodes suspected" {
  assert_true(LabelKind::from_string("3") is Some(LabelKind::Suspected))
}

///|
test "LabelKind rejects an unknown string" {
  assert_true(LabelKind::from_string("a") is None)
}

///|
test "LabelKind numeric conversions round trip" {
  assert_true(LabelKind::from_int(1) is Some(LabelKind::Belongs))
  assert_eq(LabelKind::Suspected.to_int(), 3)
  assert_eq(LabelKind::Likely.to_string(), "2")
}

///|
test "valid producer label has no issues" {
  assert_eq(validate_aigc_label(valid_label(), Role::Producer).length(), 0)
}

///|
test "Label zero is an error" {
  let label = { ..valid_label(), label: "0", }
  let issues = validate_aigc_label(label, Role::Producer)
  assert_true(has_error_severity(issues))
  assert_eq(issues[0].location, "Label")
}

///|
test "Label alphabetic value is an error" {
  let label = { ..valid_label(), label: "a", }
  let issues = validate_aigc_label(label, Role::Producer)
  assert_true(has_error_severity(issues))
  assert_eq(issues[0].clause, "GB 45438-2025 Annex E b)")
}

///|
test "empty ContentProducer is an error" {
  let label = { ..valid_label(), content_producer: "", }
  let issues = validate_aigc_label(label, Role::Propagator)
  assert_true(
    issues.any(issue => {
      issue.location == "ContentProducer" && issue.severity is Severity::Error
    }),
  )
}

///|
test "empty ProduceID is an error" {
  let label = { ..valid_label(), produce_id: "", }
  let issues = validate_aigc_label(label, Role::Propagator)
  assert_true(
    issues.any(issue => {
      issue.location == "ProduceID" && issue.severity is Severity::Error
    }),
  )
}

///|
test "empty ContentPropagator is an error" {
  let label = { ..valid_label(), content_propagator: "", }
  let issues = validate_aigc_label(label, Role::Propagator)
  assert_true(
    issues.any(issue => {
      issue.location == "ContentPropagator" && issue.severity is Severity::Error
    }),
  )
}

///|
test "empty PropagateID is an error" {
  let label = { ..valid_label(), propagate_id: "", }
  let issues = validate_aigc_label(label, Role::Propagator)
  assert_true(
    issues.any(issue => {
      issue.location == "PropagateID" && issue.severity is Severity::Error
    }),
  )
}

///|
test "producer first write requires matching ContentPropagator" {
  let label = { ..valid_label(), content_propagator: "other", }
  let issues = validate_aigc_label(label, Role::Producer)
  assert_true(
    issues.any(issue => {
      issue.location == "ContentPropagator" && issue.clause.contains("Note 1")
    }),
  )
}

///|
test "producer first write requires matching PropagateID" {
  let label = { ..valid_label(), propagate_id: "other-id", }
  let issues = validate_aigc_label(label, Role::Producer)
  assert_true(
    issues.any(issue => {
      issue.location == "PropagateID" && issue.clause.contains("Note 1")
    }),
  )
}

///|
test "propagator may update propagation fields" {
  let label = {
    ..valid_label(),
    content_propagator: "platform",
    propagate_id: "platform-id",
  }
  assert_eq(validate_aigc_label(label, Role::Propagator).length(), 0)
}

///|
test "non ASCII value produces warning without error" {
  let label = { ..valid_label(), content_producer: "生成服务", }
  let issues = validate_aigc_label(label, Role::Propagator)
  assert_true(issues.any(issue => issue.severity is Severity::Warning))
  assert_false(has_error_severity(issues))
}

///|
test "control character produces an error" {
  let label = { ..valid_label(), produce_id: "bad\nid", }
  let issues = validate_aigc_label(label, Role::Propagator)
  assert_true(
    issues.any(issue => {
      issue.location == "ProduceID" && issue.severity is Severity::Error
    }),
  )
}

///|
test "space produces a compatibility warning" {
  let label = { ..valid_label(), content_producer: "producer name", }
  let issues = validate_aigc_label(label, Role::Propagator)
  assert_true(issues.any(issue => issue.severity is Severity::Warning))
  assert_false(has_error_severity(issues))
}

///|
test "has_error_severity detects only errors" {
  let warning = Issue::new(Severity::Warning, "clause", "warning")
  assert_false(has_error_severity([warning]))
  let error = Issue::new(Severity::Error, "clause", "error")
  assert_true(has_error_severity([warning, error]))
}

///|
test "Issue new defaults location and accepts explicit location" {
  let issue = Issue::new(Severity::Info, "clause", "message")
  assert_eq(issue.location, "")
  let located = Issue::new(Severity::Info, "clause", "message", location="x")
  assert_eq(located.location, "x")
}

///|
test "LabelOccurrence retains carrier metadata" {
  let occurrence = LabelOccurrence::{
    profile: Profile::PngTextKeyword,
    location: "iTXt offset 33",
    encoding: JsonEncoding::XmpInnerJson,
    label: Some(valid_label()),
    issues: [],
    needs_decompression: true,
  }
  assert_true(occurrence.profile is Profile::PngTextKeyword)
  assert_true(occurrence.needs_decompression)
}

///|
test "FileReport has_errors follows error_count" {
  let report = FileReport::{
    source: "sample.png",
    file_format: "PNG",
    file_size: 42,
    occurrences: [],
    issues: [],
    error_count: 1,
    warning_count: 2,
  }
  assert_true(report.has_errors())
  assert_false({ ..report, error_count: 0, }.has_errors())
}
