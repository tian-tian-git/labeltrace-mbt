///|
/// Example: label a clean PNG with TC260 XMP and verify read-back + idempotency.
fn main {
  let label = @lib.AigcLabel::new(
    "1", "EXAMPLE-PRODUCER", "EXAMPLE-CONTENT-001", "EXAMPLE-PRODUCER", "EXAMPLE-CONTENT-001",
  )
  let clean = @lib.minimal_png()
  let bytes = match @lib.write_xmp_label(clean, label, false) {
    Ok(value) => value
    Err(error) => {
      println("write failed: " + @lib.write_error_message(error))
      return
    }
  }
  let report = @lib.inspect_bytes(
    bytes,
    role=@lib.Role::Propagator,
    source="labelled.png",
  )
  let verified = report.occurrences.length() == 1 && !report.has_errors()
  let repeated = @lib.write_xmp_label(bytes, label, false)
  let idempotent = repeated is Ok(second) && second == bytes
  println(
    "verified=" + verified.to_string() + " idempotent=" + idempotent.to_string(),
  )
  println(@lib.render_human_report(report))
}
