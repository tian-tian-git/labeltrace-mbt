///|
async fn native_read(path : String) -> Result[Bytes, String] {
  Ok(@fs.read_binary(path)) catch {
    error => Err(error.to_string())
  }
}

///|
async fn native_write(path : String, data : Bytes) -> Result[Unit, String] {
  Ok(@fs.write_binary(path, data)) catch {
    error => Err(error.to_string())
  }
}

///|
async fn native_mkdir(path : String) -> Result[Unit, String] {
  Ok(@fs.mkdir(path, recursive=true, allow_existing=true)) catch {
    error => Err(error.to_string())
  }
}

///|
async fn native_list_dir(path : String) -> Result[Array[String], String] {
  Ok(@fs.readdir(path, sort=true)) catch {
    error => Err(error.to_string())
  }
}

///|
async fn native_entry_kind(path : String) -> Result[@fs.FileKind, String] {
  Ok(@fs.kind(path, follow_symlink=false)) catch {
    error => Err(error.to_string())
  }
}

///|
fn native_io_error(action : String, path : String, error : String) -> Unit {
  println("I/O error while " + action + " '" + path + "': " + error)
}

///|
async fn native_inspect(command : @lib.CliInspect) -> Int32 {
  let reports : Array[@lib.FileReport] = []
  for path in command.files {
    match native_read(path) {
      Err(error) => {
        native_io_error("reading", path, error)
        return 2
      }
      Ok(data) => reports.push(cli_inspect_file(path, data, command.role))
    }
  }
  match command.output {
    @lib.CliOutput::Human => println(cli_human_reports(reports))
    @lib.CliOutput::Json => println(cli_json_reports(reports, command.role))
    @lib.CliOutput::Sarif => println(cli_sarif_reports(reports))
    @lib.CliOutput::Html(path) =>
      match native_write(path, @utf8.encode(cli_html_reports(reports))) {
        Err(error) => {
          native_io_error("writing", path, error)
          return 2
        }
        Ok(_) => println("HTML report written to " + path)
      }
  }
  0
}

///|
async fn native_verify(command : @lib.CliVerify) -> Int32 {
  let data = match native_read(command.file) {
    Err(error) => {
      native_io_error("reading", command.file, error)
      return 2
    }
    Ok(data) => data
  }
  let report = cli_inspect_file(command.file, data, command.role)
  println(@lib.render_human_report(report))
  if report.has_errors() {
    println("VERIFY: FAIL (ERROR diagnostic present)")
    1
  } else {
    println("VERIFY: PASS (no ERROR diagnostics)")
    0
  }
}

///|
async fn native_label(command : @lib.CliLabel) -> Int32 {
  let input = match native_read(command.input) {
    Err(error) => {
      native_io_error("reading", command.input, error)
      return 2
    }
    Ok(data) => data
  }
  let input_report = @lib.inspect_bytes(input, role=command.role)
  let output = match
    @lib.write_xmp_label(
      input,
      command.label,
      command.dedupe,
      role=command.role,
    ) {
    Err(error) => {
      println("Label write failed: " + @lib.write_error_message(error))
      return 1
    }
    Ok(data) => data
  }
  match native_write(command.output, output) {
    Err(error) => {
      native_io_error("writing", command.output, error)
      return 2
    }
    Ok(_) => ()
  }
  let persisted = match native_read(command.output) {
    Err(error) => {
      native_io_error("re-reading", command.output, error)
      return 2
    }
    Ok(data) => data
  }
  let report = cli_inspect_file(command.output, persisted, command.role)
  match cli_post_write_error(report) {
    Some(message) => {
      println(message)
      println(@lib.render_human_report(report))
      1
    }
    None => {
      println(
        cli_label_success_message(
          command.output,
          report,
          command.dedupe,
          input_report,
          command.label,
          command.role,
        ),
      )
      0
    }
  }
}

///|
async fn native_demo(directory : String) -> Int32 {
  match native_mkdir(directory) {
    Err(error) => {
      native_io_error("creating directory", directory, error)
      return 2
    }
    Ok(_) => ()
  }
  println("Created demo directory: " + directory)
  for file in @lib.demo_files() {
    let path = cli_join_path(directory, file.0)
    match native_write(path, file.1) {
      Err(error) => {
        native_io_error("writing", path, error)
        return 2
      }
      Ok(_) =>
        println("  " + path + " (" + file.1.length().to_string() + " bytes)")
    }
  }
  0
}

///|
async fn native_collect_scan_dir(
  root : String,
  relative_dir : String,
  depth : Int32,
  output : Array[String],
  failures : Array[(String, String)],
) -> Result[Unit, String] {
  if depth > 64 {
    failures.push(
      (relative_dir, "Directory recursion exceeds the 64-level safety limit."),
    )
    return Ok(())
  }
  let dir_path = if relative_dir.is_empty() {
    root
  } else {
    cli_scan_join(root, relative_dir)
  }
  let entries = match native_list_dir(dir_path) {
    Ok(value) => value
    Err(message) => {
      if depth == 0 {
        return Err(message)
      }
      failures.push((relative_dir, message))
      return Ok(())
    }
  }
  for name in entries {
    let child_relative = if relative_dir.is_empty() {
      name
    } else {
      relative_dir + "/" + name
    }
    let full_path = cli_scan_join(root, child_relative)
    let kind = match native_entry_kind(full_path) {
      Ok(value) => value
      Err(message) => {
        failures.push((child_relative, message))
        continue
      }
    }
    if kind is @fs.FileKind::Directory {
      match
        native_collect_scan_dir(
          root,
          child_relative,
          depth + 1,
          output,
          failures,
        ) {
        Ok(_) => ()
        Err(message) => return Err(message)
      }
    } else if kind is @fs.FileKind::Regular &&
      @lib.is_scan_image_file(child_relative) {
      output.push(child_relative)
    }
  }
  Ok(())
}

///|
async fn native_scan(command : @lib.CliScan) -> Int32 {
  let found : Array[String] = []
  let failures : Array[(String, String)] = []
  match native_collect_scan_dir(command.directory, "", 0, found, failures) {
    Ok(_) => ()
    Err(error) => {
      eprintln("I/O error while scanning '" + command.directory + "': " + error)
      return 2
    }
  }
  found.sort()
  let reports : Array[@lib.FileReport] = []
  for relative in found {
    let full_path = cli_scan_join(command.directory, relative)
    match native_read(full_path) {
      Ok(data) =>
        reports.push(@lib.inspect_scan_image(data, relative, command.role))
      Err(error) => reports.push(cli_scan_error_report(relative, error))
    }
  }
  for failure in failures {
    reports.push(cli_scan_error_report(failure.0, failure.1))
  }
  println(@lib.scan_reports_to_json(reports, role=command.role))
  if command.csv is Some(csv_path) {
    match native_write(csv_path, @utf8.encode(@lib.reports_to_csv(reports))) {
      Err(error) => {
        eprintln("I/O error while writing '" + csv_path + "': " + error)
        return 2
      }
      Ok(_) => ()
    }
  }
  0
}

///|
async fn native_report(command : @lib.CliReport) -> Int32 {
  let reports : Array[@lib.FileReport] = []
  let hashes : Array[String] = []
  for path in command.files {
    match native_read(path) {
      Err(error) => {
        native_io_error("reading", path, error)
        return 2
      }
      Ok(data) => {
        hashes.push(@lib.sha256_hex(data))
        reports.push(cli_inspect_file(path, data, command.role))
      }
    }
  }
  let generated_at = @lib.epoch_ms_to_iso8601(@env.now())
  let html = @lib.reports_to_compliance_html(
    reports,
    hashes~,
    generated_at~,
    role=command.role,
  )
  match native_write(command.output, @utf8.encode(html)) {
    Err(error) => {
      native_io_error("writing", command.output, error)
      2
    }
    Ok(_) => {
      println("Compliance HTML report written to " + command.output)
      0
    }
  }
}

///|
async fn native_run(command : @lib.CliCommand) -> Int32 {
  match command {
    @lib.CliCommand::Inspect(command) => native_inspect(command)
    @lib.CliCommand::Verify(command) => native_verify(command)
    @lib.CliCommand::Label(command) => native_label(command)
    @lib.CliCommand::Scan(command) => native_scan(command)
    @lib.CliCommand::Report(command) => native_report(command)
    @lib.CliCommand::Demo(directory) => native_demo(directory)
    @lib.CliCommand::Bench(command) => cli_bench(command)
    @lib.CliCommand::Help => {
      println(@lib.cli_help())
      0
    }
    @lib.CliCommand::Version => {
      println(@lib.cli_version())
      0
    }
  }
}

///|
async fn main {
  let argv = @env.args()
  let args = if argv.length() >= 1 { argv[1:].to_owned() } else { [] }
  let code = match @lib.parse_cli(args) {
    Err(message) => {
      println(message)
      2
    }
    Ok(command) => native_run(command)
  }
  if code != 0 {
    @env.exit(code)
  }
}
