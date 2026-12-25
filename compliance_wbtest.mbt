///|
fn compliance_test_label() -> AigcLabel {
  AigcLabel::new("1", "PRODUCER-A", "PID-001", "PRODUCER-A", "PID-001")
}

///|
fn compliance_test_report(occurrences : Array[LabelOccurrence]) -> FileReport {
  {
    source: "sample.png",
    file_format: "png",
    file_size: 128,
    occurrences,
    issues: [],
    error_count: 0,
    warning_count: 0,
  }
}

///|
fn compliance_test_occurrence(label : AigcLabel?) -> LabelOccurrence {
  {
    profile: Tc260Xmp,
    location: "PNG iTXt",
    encoding: XmpInnerJson,
    label,
    issues: [],
    needs_decompression: false,
  }
}

///|
fn compliance_has_code(
  result : ComplianceResult,
  code : String,
  field : String,
) -> Bool {
  for issue in result.issues {
    if issue.code == code && issue.field == field {
      return true
    }
  }
  false
}

///|
test "compliance valid producer label passes with no issues" {
  let result = validate_label_compliance(compliance_test_label(), role=Producer)
  assert_true(result.pass())
  assert_true(result.passed)
  assert_true(result.pass())
  assert_eq(result.issues.length(), 0)
  assert_eq(result.error_count, 0)
  assert_eq(result.warning_count, 0)
}

///|
test "compliance rejects invalid Label values" {
  for bad in ["0", "4", "", "1 ", "a"] {
    let result = validate_label_compliance(
      { ..compliance_test_label(), label: bad, },
      role=Propagator,
    )
    assert_true(!result.pass())
    assert_true(!result.passed)
    assert_eq(result.error_count, 1)
    assert_true(compliance_has_code(result, "TC260_E_LABEL_VALUE", "Label"))
  }
}

///|
test "compliance rejects each empty required identifier with its own code" {
  let cases = [
    ("TC260_E_PRODUCER_EMPTY", "ContentProducer"),
    ("TC260_E_PRODUCE_ID_EMPTY", "ProduceID"),
    ("TC260_E_PROPAGATOR_EMPTY", "ContentPropagator"),
    ("TC260_E_PROPAGATE_ID_EMPTY", "PropagateID"),
  ]
  for case in cases {
    let base = compliance_test_label()
    let label = match case.1 {
      "ContentProducer" => { ..base, content_producer: "", }
      "ProduceID" => { ..base, produce_id: "", }
      "ContentPropagator" => { ..base, content_propagator: "", }
      _ => { ..base, propagate_id: "", }
    }
    let result = validate_label_compliance(label, role=Propagator)
    assert_true(!result.passed)
    assert_true(compliance_has_code(result, case.0, case.1))
  }
}

///|
test "compliance producer first-write propagation equality vs propagator role" {
  let label = {
    ..compliance_test_label(),
    content_propagator: "PLATFORM-B",
    propagate_id: "BID-777",
  }
  let producer = validate_label_compliance(label, role=Producer)
  assert_true(!producer.passed)
  assert_eq(producer.error_count, 2)
  assert_true(
    compliance_has_code(
      producer, "TC260_E_FIRST_WRITE_PROPAGATOR", "ContentPropagator",
    ),
  )
  assert_true(
    compliance_has_code(
      producer, "TC260_E_FIRST_WRITE_PROPAGATE_ID", "PropagateID",
    ),
  )
  let propagator = validate_label_compliance(label, role=Propagator)
  assert_true(propagator.passed)
  assert_eq(propagator.issues.length(), 0)
}

///|
test "compliance ReservedCode format errors fail while warnings pass" {
  let control = validate_label_compliance(
    { ..compliance_test_label(), reserved_code1: "abc\n", },
    role=Propagator,
  )
  assert_true(!control.passed)
  assert_true(
    compliance_has_code(control, "TC260_E_RESERVED_FORMAT", "ReservedCode1"),
  )
  let warning = validate_label_compliance(
    { ..compliance_test_label(), reserved_code2: "中文 token", },
    role=Propagator,
  )
  assert_true(warning.passed)
  assert_eq(warning.warning_count, 1)
  assert_true(warning.error_count == 0)
  assert_true(
    compliance_has_code(warning, "TC260_W_RESERVED_FORMAT", "ReservedCode2"),
  )
}

///|
test "compliance report checks missing duplicate and unparseable labels" {
  let empty = validate_report_compliance(compliance_test_report([]))
  assert_true(!empty.passed)
  assert_true(compliance_has_code(empty, "TC260_E_NO_LABEL", "AIGC"))

  let one_label = compliance_test_occurrence(Some(compliance_test_label()))
  let single = validate_report_compliance(compliance_test_report([one_label]))
  assert_true(single.passed)

  let duplicate = validate_report_compliance(
    compliance_test_report([one_label, one_label]),
  )
  assert_true(!duplicate.passed)
  assert_true(compliance_has_code(duplicate, "TC260_E_MULTIPLE_LABELS", "AIGC"))

  let unparseable = validate_report_compliance(
    compliance_test_report([compliance_test_occurrence(None)]),
  )
  assert_true(!unparseable.passed)
  assert_true(
    compliance_has_code(unparseable, "TC260_E_LABEL_UNPARSEABLE", "AIGC"),
  )
}

///|
test "compliance integrates into inspect JSON report optional field" {
  let label = compliance_test_label()
  let xml = make_xmp_packet(label)
  let png = build_png([
    ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
    ("iTXt", b"XML:com.adobe.xmp\x00\x00\x00\x00\x00" + @utf8.encode(xml)),
    ("IEND", b""),
  ])
  let report = inspect_bytes(png, source="compliant.png")
  assert_true(report.compliance().pass())
  let json_text = report_to_json(report)
  guard parse_json(json_text) is Ok(root) else {
    fail("inspect JSON must remain valid JSON")
  }
  guard json_object_get(root, "compliance") is Some(compliance) else {
    fail("inspect JSON must expose optional compliance field")
  }
  assert_true(json_object_get(compliance, "pass") is Some(Bool(true)))
  assert_true(json_object_get(compliance, "error_count") is Some(Number(0.0)))

  let bad_report = inspect_bytes(b"\xff\x00\x81", source="bad.bin")
  let bad_compliance = bad_report.compliance()
  assert_true(!bad_compliance.pass())
  let encoded = compliance_to_json(bad_compliance)
  guard encoded is Object(_) else { fail("compliance JSON must be an object") }
  assert_true(compliance_has_code(bad_compliance, "TC260_E_NO_LABEL", "AIGC"))
}

///|
test "compliance producer first-write suppression also requires source field" {
  let result = validate_label_compliance(
    {
      ..compliance_test_label(),
      content_producer: "",
      content_propagator: "PLATFORM",
      produce_id: "",
      propagate_id: "ID-X",
    },
    role=Producer,
  )
  assert_true(!result.passed)
  assert_eq(result.error_count, 2)
  assert_true(
    !compliance_has_code(
      result, "TC260_E_FIRST_WRITE_PROPAGATOR", "ContentPropagator",
    ),
  )
  assert_true(
    !compliance_has_code(
      result, "TC260_E_FIRST_WRITE_PROPAGATE_ID", "PropagateID",
    ),
  )
}

///|
test "compliance report inherits existing carrier and missing-key errors" {
  let label = compliance_test_label()
  let corrupt = {
    ..compliance_test_report([compliance_test_occurrence(Some(label))]),
    issues: [
      Issue::new(
        Error,
        "PNG CRC",
        "Chunk CRC mismatch detected.",
        location="iTXt",
      ),
    ],
    error_count: 1,
  }
  let result = validate_report_compliance(corrupt)
  assert_true(!result.passed)
  assert_true(compliance_has_code(result, "TC260_E_REPORT_DIAGNOSTIC", "iTXt"))

  let xml_missing_reserved = "{\"Label\":\"1\",\"ContentProducer\":\"P\",\"ProduceID\":\"ID\",\"ContentPropagator\":\"P\",\"PropagateID\":\"ID\"}"
  let parsed = parse_aigc_json(xml_missing_reserved)
  assert_true(parsed.label is Some(_))
  assert_true(has_error_severity(parsed.issues))
  let parsed_report = compliance_test_report([
    { ..compliance_test_occurrence(parsed.label), issues: parsed.issues, },
  ])
  let parsed_result = validate_report_compliance(parsed_report)
  assert_true(!parsed_result.passed)
  assert_true(parsed_result.error_count >= 1)
}

///|
test "compliance JSON exposes code severity field message and optional toggle" {
  let bad_report = compliance_test_report([
    compliance_test_occurrence(Some({ ..compliance_test_label(), label: "9", })),
  ])
  guard parse_json(report_to_json(bad_report)) is Ok(root) else {
    fail("expected valid JSON")
  }
  guard json_object_get(root, "compliance") is Some(compliance) else {
    fail("expected compliance field by default")
  }
  guard json_object_get(compliance, "issues") is Some(Array(items)) &&
    !items.is_empty() else {
    fail("expected non-empty compliance issues array")
  }
  let first = items[0]
  assert_true(
    json_object_get(first, "code") is Some(String("TC260_E_LABEL_VALUE")),
  )
  assert_true(json_object_get(first, "severity") is Some(String("error")))
  assert_true(json_object_get(first, "field") is Some(String("Label")))
  assert_true(json_object_get(first, "message") is Some(String(_)))

  guard parse_json(report_to_json(bad_report, include_compliance=false))
    is Ok(plain) else {
    fail("expected valid JSON without compliance")
  }
  assert_true(json_object_get(plain, "compliance") is None)
}

///|
test "compliance report role parameter changes first-write conclusion" {
  let label = {
    ..compliance_test_label(),
    content_propagator: "OTHER",
    propagate_id: "OTHER-ID",
  }
  let report = compliance_test_report([compliance_test_occurrence(Some(label))])
  assert_true(!validate_report_compliance(report, role=Producer).passed)
  assert_true(validate_report_compliance(report, role=Propagator).passed)
  assert_true(!report.compliance().passed)
}
