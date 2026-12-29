// Blackbox tests exercising the public package surface from an external package.
// The parent package is imported automatically under its `@labeltrace-mbt` alias.

///|
fn bb_label() -> @labeltrace-mbt.AigcLabel {
  @labeltrace-mbt.AigcLabel::new(
    "1", "example_producer_001", "example_produce_001", "example_producer_001", "example_produce_001",
  )
}

///|
test "blackbox AigcLabel constructor and label_to_json roundtrip" {
  let label = bb_label()
  let parsed = @labeltrace-mbt.parse_aigc_json(
    @labeltrace-mbt.label_to_json(label, outer=true),
  )
  assert_true(parsed.label == Some(label))
  assert_true(parsed.encoding == @labeltrace-mbt.GbOuterJson)
}

///|
test "blackbox make_xmp_packet and xmp_label_values public contract" {
  let packet = @labeltrace-mbt.make_xmp_packet(bb_label())
  assert_true(packet.contains(@labeltrace-mbt.tc260_namespace))
  assert_eq(@labeltrace-mbt.xmp_label_values(packet).length(), 1)
  assert_true(@labeltrace-mbt.xmp_has_label(packet))
}

///|
test "blackbox write_xmp_label and inspect_bytes public roundtrip" {
  guard @labeltrace-mbt.write_xmp_label(
      @labeltrace-mbt.minimal_png(),
      bb_label(),
      false,
      role=@labeltrace-mbt.Role::Producer,
    )
    is Ok(written) else {
    fail("public write_xmp_label should succeed")
  }
  let report = @labeltrace-mbt.inspect_bytes(
    written,
    role=@labeltrace-mbt.Role::Producer,
    source="public.png",
  )
  assert_eq(report.source, "public.png")
  assert_eq(report.file_format, "png")
  assert_eq(report.occurrences.length(), 1)
  assert_true(report.compliance(role=@labeltrace-mbt.Role::Producer).pass())
}

///|
test "blackbox write_xmp_label rejects producer mismatch under Producer role" {
  let forwarded = @labeltrace-mbt.AigcLabel::new("1", "P", "ID", "G", "GID")
  assert_true(
    @labeltrace-mbt.write_xmp_label(
      @labeltrace-mbt.minimal_png(),
      forwarded,
      false,
      role=@labeltrace-mbt.Role::Producer,
    )
    is Err(@labeltrace-mbt.WriteError::InvalidLabel(_)),
  )
}

///|
test "blackbox parse_cli exposes label role field" {
  match
    @labeltrace-mbt.parse_cli([
      "label", "a.png", "b.png", "--producer", "P", "--produce-id", "1",
    ]) {
    Ok(@labeltrace-mbt.CliCommand::Label(command)) =>
      assert_true(command.role == @labeltrace-mbt.Role::Producer)
    _ => fail("expected Label command")
  }
}

///|
test "blackbox dedupe summary public fields and JSON serialization" {
  let base = @labeltrace-mbt.inspect_bytes(@labeltrace-mbt.minimal_png())
  let summary = @labeltrace-mbt.summarize_dedupe_merge(base, bb_label())
  assert_eq(summary.input_count, 0)
  assert_eq(summary.target.content_producer, "example_producer_001")
  assert_true(
    @labeltrace-mbt.parse_json(
      @labeltrace-mbt.dedupe_merge_summary_to_json(summary),
    )
    is Ok(_),
  )
  assert_true(
    @labeltrace-mbt.render_dedupe_merge_log(summary).contains(
      "input_occurrences=0",
    ),
  )
}

///|
test "blackbox public API exposes no label removal capabilities" {
  for cap in @labeltrace-mbt.safety_capabilities() {
    assert_false(cap.contains("strip"))
    assert_false(cap.contains("remove"))
    assert_false(cap.contains("clean"))
  }
  let help = @labeltrace-mbt.cli_help()
  assert_false(help.contains("strip"))
  assert_false(help.contains("--remove"))
}
