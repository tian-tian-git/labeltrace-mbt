///|
fn role_test_label() -> AigcLabel {
  AigcLabel::new(
    "1", "EXAMPLE-PRODUCER", "example_produce_001", "EXAMPLE-PRODUCER", "example_produce_001",
  )
}

///|
fn role_test_forwarded_label() -> AigcLabel {
  AigcLabel::new(
    "2",
    "EXAMPLE-PRODUCER",
    "example_produce_001",
    "EXAMPLE-PROPAGATOR",
    "example_propagate_009",
    reserved_code1="ext-a",
    reserved_code2="",
  )
}

///|
test "write_xmp_label default role still permits forwarded propagator fields" {
  guard write_xmp_label(minimal_png(), role_test_forwarded_label(), false)
    is Ok(output) else {
    fail("default write_xmp_label should keep Propagator compatibility")
  }
  let report = inspect_bytes(output, role=Propagator)
  assert_eq(report.error_count, 0)
  assert_eq(report.occurrences.length(), 1)
}

///|
test "write_xmp_label Producer role rejects mismatched ContentPropagator" {
  let target = role_test_forwarded_label()
  match write_xmp_label(minimal_png(), target, false, role=Producer) {
    Err(InvalidLabel(message)) =>
      assert_true(message.contains("ContentPropagator"))
    _ => fail("Expected InvalidLabel for propagator mismatch")
  }
}

///|
test "write_xmp_label Producer role rejects mismatched PropagateID" {
  let base = role_test_label()
  let target = AigcLabel::new(
    base.label,
    base.content_producer,
    base.produce_id,
    base.content_producer,
    "different-id",
  )
  match write_xmp_label(minimal_png(), target, false, role=Producer) {
    Err(InvalidLabel(message)) => assert_true(message.contains("PropagateID"))
    _ => fail("Expected InvalidLabel for PropagateID mismatch")
  }
}

///|
test "write_xmp_label Producer role writes a file that passes default Producer verify" {
  guard write_xmp_label(minimal_png(), role_test_label(), false, role=Producer)
    is Ok(output) else {
    fail("producer first-write label should succeed")
  }
  let verified = inspect_bytes(output, role=Producer)
  assert_true(!verified.has_errors())
  assert_eq(verified.occurrences.length(), 1)
  assert_true(verified.compliance(role=Producer).pass())
}

///|
test "write_xmp_label rejects empty ContentProducer under both roles" {
  let label = AigcLabel::new("1", "", "id-1", "", "id-1")
  assert_true(
    write_xmp_label(minimal_png(), label, false, role=Producer)
    is Err(InvalidLabel(_)),
  )
  assert_true(
    write_xmp_label(minimal_png(), label, false, role=Propagator)
    is Err(InvalidLabel(_)),
  )
}

///|
test "write_xmp_label rejects empty ProduceID under both roles" {
  let label = AigcLabel::new("1", "prod", "", "prod", "")
  assert_true(
    write_xmp_label(minimal_png(), label, false, role=Producer)
    is Err(InvalidLabel(_)),
  )
  assert_true(
    write_xmp_label(minimal_png(), label, false, role=Propagator)
    is Err(InvalidLabel(_)),
  )
}

///|
test "write_xmp_label propagator role still requires non-empty ContentPropagator" {
  let label = AigcLabel::new("1", "prod", "id-1", "", "prop-1")
  assert_true(
    write_xmp_label(minimal_png(), label, false, role=Propagator)
    is Err(InvalidLabel(_)),
  )
}

///|
test "write_xmp_label rejects Label 0 with InvalidLabel" {
  let label = AigcLabel::new(
    "0", "EXAMPLE-PRODUCER", "example_produce_001", "EXAMPLE-PRODUCER", "example_produce_001",
  )
  assert_true(
    write_xmp_label(minimal_png(), label, false, role=Producer)
    is Err(InvalidLabel(_)),
  )
}

///|
test "write_xmp_label rejects Label 4 with InvalidLabel" {
  let label = AigcLabel::new(
    "4", "EXAMPLE-PRODUCER", "example_produce_001", "EXAMPLE-PRODUCER", "example_produce_001",
  )
  assert_true(
    write_xmp_label(minimal_png(), label, false, role=Producer)
    is Err(InvalidLabel(_)),
  )
}

///|
test "write_xmp_label rejects two-digit Label 01 with InvalidLabel" {
  let label = AigcLabel::new(
    "01", "EXAMPLE-PRODUCER", "example_produce_001", "EXAMPLE-PRODUCER", "example_produce_001",
  )
  assert_true(
    write_xmp_label(minimal_png(), label, false, role=Producer)
    is Err(InvalidLabel(_)),
  )
}

///|
test "write_xmp_label rejects empty Label string with InvalidLabel" {
  let label = AigcLabel::new(
    "", "EXAMPLE-PRODUCER", "example_produce_001", "EXAMPLE-PRODUCER", "example_produce_001",
  )
  assert_true(
    write_xmp_label(minimal_png(), label, false, role=Propagator)
    is Err(InvalidLabel(_)),
  )
}

///|
test "failed Producer role validation does not mutate input or depend on dedupe" {
  let clean = minimal_png()
  let snapshot = clean
  let bad = role_test_forwarded_label()
  assert_true(
    write_xmp_label(clean, bad, true, role=Producer) is Err(InvalidLabel(_)),
  )
  assert_true(clean == snapshot)
}

///|
test "write_xmp_label TIFF input returns UnsupportedWriteMode under Producer role" {
  let tiff = b"II*\x00\x08\x00\x00\x00\x00\x00\x00\x00\x00\x00"
  assert_true(
    write_xmp_label(tiff, role_test_label(), false, role=Producer)
    is Err(UnsupportedWriteMode(_)),
  )
}

///|
test "write_xmp_label plain text returns UnsupportedWriteMode" {
  assert_true(
    write_xmp_label(@utf8.encode("plain text"), role_test_label(), false)
    is Err(UnsupportedWriteMode(_)),
  )
}

///|
test "write_xmp_label unknown binary bytes return InvalidFormat" {
  assert_true(
    write_xmp_label(b"\x00\xff\xfe\x80\x81", role_test_label(), false)
    is Err(InvalidFormat(_)),
  )
}

///|
test "Producer role write roundtrips on JPEG and WebP with exact seven fields" {
  for base in [b"\xff\xd8\xff\xd9", build_webp_container([])] {
    guard write_xmp_label(base, role_test_label(), false, role=Producer)
      is Ok(output) else {
      fail("expected container write to succeed")
    }
    let report = inspect_bytes(output, role=Producer)
    assert_eq(report.occurrences.length(), 1)
    assert_true(report.occurrences[0].label == Some(role_test_label()))
    assert_true(!report.has_errors())
  }
}

///|
test "parse_cli label defaults to Producer role for plain first write" {
  match
    parse_cli([
      "label", "in.png", "out.png", "--producer", "P", "--produce-id", "ID",
    ]) {
    Ok(Label(command)) => assert_true(command.role == Producer)
    _ => fail("label default role should parse")
  }
}

///|
test "parse_cli label infers Propagator role when --propagator is explicit" {
  match
    parse_cli([
      "label", "in.png", "out.png", "--producer", "P", "--produce-id", "ID", "--propagator",
      "G",
    ]) {
    Ok(Label(command)) => {
      assert_true(command.role == Propagator)
      assert_eq(command.label.content_propagator, "G")
    }
    _ => fail("label with --propagator should parse")
  }
}

///|
test "parse_cli label infers Propagator role when only --propagate-id is explicit" {
  match
    parse_cli([
      "label", "in.png", "out.png", "--producer", "P", "--produce-id", "ID", "--propagate-id",
      "GID",
    ]) {
    Ok(Label(command)) => {
      assert_true(command.role == Propagator)
      assert_eq(command.label.propagate_id, "GID")
    }
    _ => fail("label with --propagate-id should parse")
  }
}

///|
test "parse_cli label explicit --role producer overrides inferred Propagator" {
  match
    parse_cli([
      "label", "in.png", "out.png", "--producer", "P", "--produce-id", "ID", "--propagator",
      "G", "--role", "producer",
    ]) {
    Ok(Label(command)) => {
      assert_true(command.role == Producer)
      assert_eq(command.label.content_propagator, "G")
    }
    _ => fail("explicit --role producer should parse")
  }
}

///|
test "parse_cli label explicit --role propagator is preserved" {
  match
    parse_cli([
      "label", "in.png", "out.png", "--producer", "P", "--produce-id", "ID", "--role",
      "propagator",
    ]) {
    Ok(Label(command)) => assert_true(command.role == Propagator)
    _ => fail("explicit --role propagator should parse")
  }
}

///|
test "parse_cli label rejects invalid --role value" {
  assert_true(
    parse_cli([
      "label", "in.png", "out.png", "--producer", "P", "--produce-id", "ID", "--role",
      "admin",
    ])
    is Err(_),
  )
}

///|
test "parse_cli label rejects missing --role value at end" {
  assert_true(
    parse_cli([
      "label", "in.png", "out.png", "--producer", "P", "--produce-id", "ID", "--role",
    ])
    is Err(_),
  )
}

///|
test "parse_cli label rejects option-like --role value" {
  assert_true(
    parse_cli([
      "label", "in.png", "out.png", "--producer", "P", "--produce-id", "ID", "--role",
      "--dedupe",
    ])
    is Err(_),
  )
}

///|
test "cli_help documents label role option and defaults" {
  let help = cli_help()
  assert_true(help.contains("--role producer|propagator"))
  assert_true(help.contains("defaults to producer"))
}

///|
test "summarize_dedupe_merge handles zero input occurrences" {
  let empty = inspect_bytes(minimal_png(), role=Producer)
  assert_eq(empty.occurrences.length(), 0)
  let summary = summarize_dedupe_merge(empty, role_test_label())
  assert_eq(summary.input_count, 0)
  assert_eq(summary.extra_copies, 0)
  assert_eq(summary.differing_count, 0)
  assert_true(summary.entries.is_empty())
}

///|
test "summarize_dedupe_merge single matching occurrence has zero differences" {
  guard write_xmp_label(minimal_png(), role_test_label(), false) is Ok(data) else {
    fail("write should succeed")
  }
  let before = inspect_bytes(data, role=Producer)
  let summary = summarize_dedupe_merge(before, role_test_label())
  assert_eq(summary.input_count, 1)
  assert_eq(summary.extra_copies, 0)
  assert_eq(summary.differing_count, 0)
  assert_true(!summary.entries[0].differed_from_target)
}

///|
test "summarize_dedupe_merge reports conflicting and unparseable input occurrences in order" {
  let before : FileReport = {
    source: "mixed.png",
    file_format: "png",
    file_size: 100,
    occurrences: [
      {
        profile: Tc260Xmp,
        location: "iTXt #1",
        encoding: XmpInnerJson,
        label: Some(role_test_label()),
        issues: [],
        needs_decompression: false,
      },
      {
        profile: PngTextKeyword,
        location: "tEXt #2",
        encoding: GbOuterJson,
        label: Some(role_test_forwarded_label()),
        issues: [],
        needs_decompression: false,
      },
      {
        profile: Tc260Xmp,
        location: "iTXt #3",
        encoding: XmpInnerJson,
        label: None,
        issues: [],
        needs_decompression: false,
      },
    ],
    issues: [],
    error_count: 0,
    warning_count: 0,
  }
  let summary = summarize_dedupe_merge(before, role_test_label())
  assert_eq(summary.input_count, 3)
  assert_eq(summary.extra_copies, 2)
  assert_eq(summary.differing_count, 2)
  assert_eq(summary.entries[0].profile, "Tc260Xmp")
  assert_eq(summary.entries[1].profile, "PngTextKeyword")
  assert_eq(summary.entries[2].previous_produce_id, "")
  assert_true(summary.entries[2].differed_from_target)
  assert_eq(summary.entries[1].previous_label, "2")
}

///|
test "dedupe_merge_summary_to_json escapes quotes and unicode and parses back" {
  let target = AigcLabel::new(
    "3", "producer-\"quoted\"", "中文编号-1", "propagator", "prop-\"9\"",
  )
  let summary = summarize_dedupe_merge(
    inspect_bytes(minimal_png(), role=Producer),
    target,
  )
  let text = dedupe_merge_summary_to_json(summary)
  let parsed = parse_json(text)
  guard parsed is Ok(value) else { fail("summary JSON must parse") }
  assert_true(json_object_get(value, "input_count") == Some(Number(0.0)))
  assert_true(json_object_get(value, "target") != None)
  assert_true(text.contains("\\\"quoted\\\""))
  assert_true(text.contains("中文编号-1"))
}

///|
test "render_dedupe_merge_log lists every occurrence location and marker" {
  let before = inspect_bytes(demo_files()[2].1, role=Producer)
  assert_eq(before.occurrences.length(), 2)
  let summary = summarize_dedupe_merge(before, role_test_label())
  let log = render_dedupe_merge_log(summary)
  assert_true(log.contains("input_occurrences=2"))
  assert_true(log.contains("extra_copies=1"))
  assert_true(log.contains("[1]"))
  assert_true(log.contains("[2]"))
  assert_true(log.has_suffix("\n"))
}

///|
test "demo duplicate PNG dedupe summary matches verified single-label write" {
  let duplicate = demo_files()[2].1
  let before = inspect_bytes(duplicate, role=Producer)
  guard write_xmp_label(duplicate, role_test_label(), true, role=Producer)
    is Ok(output) else {
    fail("dedupe write failed")
  }
  let after = inspect_bytes(output, role=Producer)
  let summary = summarize_dedupe_merge(before, role_test_label())
  assert_eq(summary.input_count, 2)
  assert_eq(after.occurrences.length(), 1)
  assert_true(summary.entries[0].differed_from_target)
  assert_true(after.compliance(role=Producer).pass())
}

///|
test "write_error_message prefixes each WriteError variant distinctly" {
  let msgs = [
    write_error_message(InvalidFormat("fmt")),
    write_error_message(DuplicateLabel("dup")),
    write_error_message(UnsupportedWriteMode("mode")),
    write_error_message(InvalidLabel("fld")),
  ]
  assert_eq(msgs, [
    "Invalid format: fmt", "Duplicate label: dup", "Unsupported write mode: mode",
    "Invalid label: fld",
  ])
}

///|
test "validate_label_compliance separates Producer and Propagator verdicts" {
  let producer_view = validate_label_compliance(
    role_test_forwarded_label(),
    role=Producer,
  )
  let propagator_view = validate_label_compliance(
    role_test_forwarded_label(),
    role=Propagator,
  )
  assert_true(!producer_view.pass())
  assert_true(propagator_view.pass())
  assert_eq(propagator_view.error_count, 0)
  assert_true(producer_view.error_count >= 2)
}

///|
test "safety_capabilities exposes only read validate and explicit label capabilities" {
  let caps = safety_capabilities()
  assert_eq(caps.length(), 4)
  for cap in caps {
    assert_false(cap.contains("strip"))
    assert_false(cap.contains("remove"))
    assert_false(cap.contains("clean"))
  }
}

///|
test "parse_aigc_json flags non-string seven-field types and keeps required errors" {
  let text = "{\"Label\":1,\"ContentProducer\":true,\"ProduceID\":null,\"ReservedCode1\":[],\"ContentPropagator\":{},\"PropagateID\":\"ok\",\"ReservedCode2\":\"\"}"
  let parsed = parse_aigc_json(text)
  guard parsed.label is Some(label) else {
    fail("recoverable non-string fields keep best-effort label")
  }
  assert_eq(label.produce_id, "")
  assert_eq(label.content_producer, "")
  assert_true(has_error_severity(parsed.issues))
  assert_true(validate_aigc_label(label, Producer).length() > 0)
}

///|
test "parse_aigc_json nested outer AIGC object is found and marked GbOuterJson" {
  let inner = label_to_json(role_test_label())
  let wrapped = "{\"meta\":{" + "\"AIGC\":" + inner + "}}"
  let parsed = parse_aigc_json(wrapped)
  assert_true(parsed.encoding == GbOuterJson)
  assert_true(parsed.label == Some(role_test_label()))
}
