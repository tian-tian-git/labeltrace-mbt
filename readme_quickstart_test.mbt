// Verifies the exact minimal library snippet shown in README.md and README.mbt.md.

///|
test "readme minimal snippet compiles and passes compliance" {
  let label = @labeltrace-mbt.AigcLabel::new(
    "1", "example_producer_001", "example_produce_001", "example_producer_001", "example_produce_001",
  )
  match
    @labeltrace-mbt.write_xmp_label(
      @labeltrace-mbt.minimal_png(),
      label,
      false,
      role=@labeltrace-mbt.Role::Producer,
    ) {
    Ok(bytes) => {
      let report = @labeltrace-mbt.inspect_bytes(
        bytes,
        role=@labeltrace-mbt.Role::Producer,
      )
      assert_eq(report.occurrences.length(), 1)
      assert_true(report.compliance(role=@labeltrace-mbt.Role::Producer).pass())
      println("occurrences = " + report.occurrences.length().to_string())
      println(
        "pass = " +
        report
        .compliance(role=@labeltrace-mbt.Role::Producer)
        .pass()
        .to_string(),
      )
    }
    Err(error) => {
      println(@labeltrace-mbt.write_error_message(error))
      fail("README minimal snippet write should succeed")
    }
  }
}
