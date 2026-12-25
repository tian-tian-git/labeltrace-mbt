///|
/// Example: batch-inspect a virtual folder of image samples and export JSON + CSV.
fn main {
  let role = @lib.Role::Producer
  let reports : Array[@lib.FileReport] = []
  for item in @lib.demo_files() {
    if @lib.is_scan_image_file(item.0) {
      let relative = "virtual-folder/" + item.0
      reports.push(@lib.inspect_scan_image(item.1, relative, role))
    }
  }
  println(@lib.scan_reports_to_json(reports, role~))
  println("relative_path,format,occurrences,label,compliant,error (CSV):")
  println(@lib.reports_to_csv(reports))
}
