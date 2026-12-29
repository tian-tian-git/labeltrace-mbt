///|
extern "js" fn node_last_error() -> String =
  #| function() { return globalThis.__labeltraceCliIoError || ""; }

///|
extern "js" fn node_read_file(path : String) -> Bytes =
  #| function(path) {
  #|   globalThis.__labeltraceCliIoError = "";
  #|   try {
  #|     return new Uint8Array(require("node:fs").readFileSync(path));
  #|   } catch (error) {
  #|     globalThis.__labeltraceCliIoError = String(error);
  #|     return new Uint8Array();
  #|   }
  #| }

///|
extern "js" fn node_write_file(path : String, data : Bytes) -> Unit =
  #| function(path, data) {
  #|   globalThis.__labeltraceCliIoError = "";
  #|   try {
  #|     const bytes = Buffer.from(data.buffer, data.byteOffset, data.byteLength);
  #|     require("node:fs").writeFileSync(path, bytes);
  #|   } catch (error) {
  #|     globalThis.__labeltraceCliIoError = String(error);
  #|   }
  #| }

///|
extern "js" fn node_mkdir(path : String) -> Unit =
  #| function(path) {
  #|   globalThis.__labeltraceCliIoError = "";
  #|   try {
  #|     require("node:fs").mkdirSync(path, { recursive: true });
  #|   } catch (error) {
  #|     globalThis.__labeltraceCliIoError = String(error);
  #|   }
  #| }

///|
extern "js" fn node_collect_scan_files(root : String) -> String =
  #| function(root) {
  #|   const fs = require("node:fs");
  #|   const path = require("node:path");
  #|   const rootAbs = path.resolve(root);
  #|   const paths = [];
  #|   const errors = [];
  #|   const walk = (directory, relativeDir, depth) => {
  #|     if (depth > 64) {
  #|       errors.push({ path: relativeDir, message: "Directory recursion exceeds the 64-level safety limit." });
  #|       return;
  #|     }
  #|     let entries;
  #|     try {
  #|       entries = fs.readdirSync(directory, { withFileTypes: true });
  #|     } catch (error) {
  #|       if (depth === 0) throw error;
  #|       errors.push({ path: relativeDir, message: String(error) });
  #|       return;
  #|     }
  #|     for (const entry of entries) {
  #|       const full = path.join(directory, entry.name);
  #|       const relative = relativeDir ? relativeDir + "/" + entry.name : entry.name;
  #|       if (entry.isDirectory()) walk(full, relative, depth + 1);
  #|       else if (entry.isFile()) paths.push(relative);
  #|     }
  #|   };
  #|   try {
  #|     walk(rootAbs, "", 0);
  #|     errors.sort((a, b) => a.path < b.path ? -1 : (a.path > b.path ? 1 : 0));
  #|     return JSON.stringify({ paths: paths, errors: errors, root_error: "" });
  #|   } catch (error) {
  #|     return JSON.stringify({ paths: [], errors: [], root_error: String(error) });
  #|   }
  #| }

///|
fn js_read(path : String) -> Result[Bytes, String] {
  let data = node_read_file(path)
  let error = node_last_error()
  if error.is_empty() {
    Ok(data)
  } else {
    Err(error)
  }
}

///|
fn js_write(path : String, data : Bytes) -> Result[Unit, String] {
  node_write_file(path, data)
  let error = node_last_error()
  if error.is_empty() {
    Ok(())
  } else {
    Err(error)
  }
}

///|
fn js_mkdir(path : String) -> Result[Unit, String] {
  node_mkdir(path)
  let error = node_last_error()
  if error.is_empty() {
    Ok(())
  } else {
    Err(error)
  }
}

///|
fn js_io_error(action : String, path : String, error : String) -> Unit {
  println("I/O error while " + action + " '" + path + "': " + error)
}

///|
fn js_inspect(command : @lib.CliInspect) -> Int32 {
  let reports : Array[@lib.FileReport] = []
  for path in command.files {
    match js_read(path) {
      Err(error) => {
        js_io_error("reading", path, error)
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
      match js_write(path, @utf8.encode(cli_html_reports(reports))) {
        Err(error) => {
          js_io_error("writing", path, error)
          return 2
        }
        Ok(_) => println("HTML report written to " + path)
      }
  }
  0
}

///|
fn js_verify(command : @lib.CliVerify) -> Int32 {
  let data = match js_read(command.file) {
    Err(error) => {
      js_io_error("reading", command.file, error)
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
fn js_label(command : @lib.CliLabel) -> Int32 {
  let input = match js_read(command.input) {
    Err(error) => {
      js_io_error("reading", command.input, error)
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
  match js_write(command.output, output) {
    Err(error) => {
      js_io_error("writing", command.output, error)
      return 2
    }
    Ok(_) => ()
  }
  let persisted = match js_read(command.output) {
    Err(error) => {
      js_io_error("re-reading", command.output, error)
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
fn js_demo(directory : String) -> Int32 {
  match js_mkdir(directory) {
    Err(error) => {
      js_io_error("creating directory", directory, error)
      return 2
    }
    Ok(_) => ()
  }
  println("Created demo directory: " + directory)
  for file in @lib.demo_files() {
    let path = cli_join_path(directory, file.0)
    match js_write(path, file.1) {
      Err(error) => {
        js_io_error("writing", path, error)
        return 2
      }
      Ok(_) =>
        println("  " + path + " (" + file.1.length().to_string() + " bytes)")
    }
  }
  0
}

///|
fn js_scan_paths(
  text : String,
) -> Result[(Array[String], Array[(String, String)]), String] {
  let value = match @lib.parse_json(text) {
    Ok(parsed) => parsed
    Err(message) => return Err(message)
  }
  let root_error = match @lib.json_object_get(value, "root_error") {
    Some(@lib.JsonValue::String(message)) => message
    _ => ""
  }
  if !root_error.is_empty() {
    return Err(root_error)
  }
  let paths : Array[String] = []
  match @lib.json_object_get(value, "paths") {
    Some(@lib.JsonValue::Array(items)) =>
      for item in items {
        match item {
          @lib.JsonValue::String(path) => paths.push(path)
          _ => return Err("Invalid scan file list entry.")
        }
      }
    _ => return Err("Invalid scan directory response.")
  }
  let failures : Array[(String, String)] = []
  match @lib.json_object_get(value, "errors") {
    Some(@lib.JsonValue::Array(items)) =>
      for item in items {
        let path = match @lib.json_object_get(item, "path") {
          Some(@lib.JsonValue::String(name)) => name
          _ => return Err("Invalid scan directory error entry.")
        }
        let message = match @lib.json_object_get(item, "message") {
          Some(@lib.JsonValue::String(text)) => text
          _ => return Err("Invalid scan directory error message.")
        }
        failures.push((path, message))
      }
    _ => return Err("Invalid scan directory errors field.")
  }
  paths.sort()
  Ok((paths, failures))
}

///|
fn js_scan(command : @lib.CliScan) -> Int32 {
  let (found, failures) = match
    js_scan_paths(node_collect_scan_files(command.directory)) {
    Ok(value) => value
    Err(error) => {
      eprintln("I/O error while scanning '" + command.directory + "': " + error)
      return 2
    }
  }
  let reports : Array[@lib.FileReport] = []
  for relative in found {
    if !@lib.is_scan_image_file(relative) {
      continue
    }
    let full_path = cli_scan_join(command.directory, relative)
    match js_read(full_path) {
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
    match js_write(csv_path, @utf8.encode(@lib.reports_to_csv(reports))) {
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
extern "js" fn node_paths_alias(a : String, b : String) -> Bool =
  #| function(a, b) {
  #|   const fs = require("node:fs");
  #|   const path = require("node:path");
  #|   const pa = path.resolve(a);
  #|   const pb = path.resolve(b);
  #|   const na = process.platform === "win32" ? pa.toLowerCase() : pa;
  #|   const nb = process.platform === "win32" ? pb.toLowerCase() : pb;
  #|   if (na === nb) return true;
  #|   try {
  #|     const sa = fs.statSync(pa);
  #|     const sb = fs.statSync(pb);
  #|     if (sa.dev === sb.dev && sa.ino === sb.ino) return true;
  #|     const ra = fs.realpathSync(pa);
  #|     const rb = fs.realpathSync(pb);
  #|     return process.platform === "win32" ? ra.toLowerCase() === rb.toLowerCase() : ra === rb;
  #|   } catch (_) {
  #|     return false;
  #|   }
  #| }

///|
fn js_report(command : @lib.CliReport) -> Int32 {
  for path in command.files {
    if node_paths_alias(path, command.output) {
      println(
        "Refusing to overwrite an input file (path or file identity match): " +
        command.output,
      )
      return 2
    }
  }
  let reports : Array[@lib.FileReport] = []
  let hashes : Array[String] = []
  for path in command.files {
    match js_read(path) {
      Err(error) => {
        js_io_error("reading", path, error)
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
  match js_write(command.output, @utf8.encode(html)) {
    Err(error) => {
      js_io_error("writing", command.output, error)
      2
    }
    Ok(_) => {
      println("Compliance HTML report written to " + command.output)
      0
    }
  }
}

///|
fn js_run(command : @lib.CliCommand) -> Int32 {
  match command {
    @lib.CliCommand::Inspect(command) => js_inspect(command)
    @lib.CliCommand::Verify(command) => js_verify(command)
    @lib.CliCommand::Label(command) => js_label(command)
    @lib.CliCommand::Scan(command) => js_scan(command)
    @lib.CliCommand::Report(command) => js_report(command)
    @lib.CliCommand::Demo(directory) => js_demo(directory)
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
fn main {
  let argv = @env.args()
  let args = if argv.length() >= 2 { argv[2:].to_owned() } else { [] }
  let code = match @lib.parse_cli(args) {
    Err(message) => {
      println(message)
      2
    }
    Ok(command) => js_run(command)
  }
  if code != 0 {
    @env.exit(code)
  }
}
