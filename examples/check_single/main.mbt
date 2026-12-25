///|
/// Example: inspect one in-memory PNG sample and print human + JSON reports.
fn main {
  let mut target : Bytes? = None
  for item in @lib.demo_files() {
    if item.0 == "labelled.png" {
      target = Some(item.1)
    }
  }
  guard target is Some(bytes) else {
    println("demo sample labelled.png is missing")
    return
  }
  let report = @lib.inspect_bytes(
    bytes,
    role=Producer,
    source="demo/labelled.png",
  )
  println(@lib.render_human_report(report))
  println(@lib.report_to_json(report, role=Producer))
}
