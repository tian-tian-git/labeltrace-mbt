///|
/// Output formats accepted by the `inspect` command.
#derive(Eq)
pub(all) enum CliOutput {
  Human
  Json
  Sarif
  Html(String)
}

///|
/// Parsed arguments for `inspect`.
#derive(Eq)
pub(all) struct CliInspect {
  files : Array[String]
  output : CliOutput
  role : Role
}

///|
/// Parsed arguments for `verify`.
#derive(Eq)
pub(all) struct CliVerify {
  file : String
  role : Role
}

///|
/// Parsed arguments for `label`.
#derive(Eq)
pub(all) struct CliLabel {
  input : String
  output : String
  label : AigcLabel
  dedupe : Bool
  /// Role used for write validation and post-write verification.
  role : Role
}

///|
/// Parsed arguments for the standalone compliance HTML `report` command.
#derive(Eq)
pub(all) struct CliReport {
  files : Array[String]
  output : String
  role : Role
}

///|
/// Parsed arguments for `scan`.
#derive(Eq)
pub(all) struct CliScan {
  directory : String
  csv : String?
  role : Role
}

///|
/// Parsed arguments for the `bench` subcommand.
#derive(Eq)
pub(all) struct CliBench {
  iterations : Int32
}

///|
/// A fully parsed, side-effect-free command-line request.
#derive(Eq)
pub(all) enum CliCommand {
  Inspect(CliInspect)
  Verify(CliVerify)
  Label(CliLabel)
  Scan(CliScan)
  Report(CliReport)
  Demo(String)
  Bench(CliBench)
  Help
  Version
}

///|
/// Returns command-line help. The tool intentionally has no command for
/// removing or hiding AIGC labels.
pub fn cli_help() -> String {
  "LabelTrace MBT - offline AIGC implicit-label inspection and writing\n" +
  "LabelTrace MBT：离线检查、校验和写入 AIGC 隐式标识。\n\n" +
  "Usage / 用法:\n" +
  "  labeltrace inspect <file...> [--json | --sarif | --html <out.html>] [--role producer|propagator]\n" +
  "  labeltrace verify <file> [--role producer|propagator]\n" +
  "  labeltrace label <input> <output> --producer <CODE> --produce-id <ID> [--label 1|2|3] [--propagator <CODE>] [--propagate-id <ID>] [--dedupe] [--role producer|propagator]\n" +
  "  labeltrace scan <directory> [--csv <out.csv>] [--role producer|propagator]\n" +
  "  labeltrace report <file...> --html <out.html> [--role producer|propagator]\n" +
  "  labeltrace demo <directory>\n" +
  "  labeltrace bench [--iterations <N>]\n" +
  "  labeltrace help | version\n\n" +
  "inspect: print human-readable, JSON, or SARIF reports; --html writes a file.\n" +
  "verify: exit 0 when compliant, 1 on validation ERROR, 2 on usage or I/O error.\n" +
  "label: write one TC260 XMP label (PNG, JPEG, WebP, or image-bearing GIF) and verify the output.\n" +
  "       --dedupe explicitly consolidates duplicate AIGC labels and prints a per-occurrence merge log.\n" +
  "       --role defaults to producer (first-write propagator equality enforced) unless --propagator or\n" +
  "       --propagate-id is explicitly given without --role, in which case it defaults to propagator.\n" +
  "scan: recursively inspect PNG/JPEG/WebP/GIF/TIFF files and print a JSON array;\n" +
  "      --csv writes a summary CSV with relative paths and escaped fields.\n" +
  "      Local subtree/file errors appear as ERROR rows; unreadable root or CSV write failure exits 2.\n" +
  "report: write a standalone self-contained Chinese compliance HTML report with SHA-256,\n" +
  "        Label values, compliance issues, and UTC generation time; never overwrites inputs.\n" +
  "demo: create clean, labelled, duplicate, JPEG-metadata, and explicit-label examples.\n" +
  "bench: benchmark inspect over synthesized clean/labelled PNG and JPEG samples and print JSON\n" +
  "      with sample count, elapsed ms, average ms, and throughput (default N=200, 1..1000000).\n\n" +
  "Defaults: --label 1; propagator and propagate ID default to the producer values.\n" +
  "Only producer and produce ID are required for label. Files are processed locally.\n"
}

///|
/// Returns the CLI version string.
pub fn cli_version() -> String {
  "LabelTrace MBT 0.1.7"
}

///|
fn cli_missing_value(option : String) -> String {
  "Missing value for " + option + ".\n\n" + cli_help()
}

///|
fn cli_option_value(
  args : Array[String],
  index : Int32,
  option : String,
) -> Result[String, String] {
  if index + 1 >= args.length() || args[index + 1].has_prefix("-") {
    Err(cli_missing_value(option))
  } else {
    Ok(args[index + 1])
  }
}

///|
fn cli_parse_role(value : String) -> Result[Role, String] {
  match value {
    "producer" => Ok(Producer)
    "propagator" => Ok(Propagator)
    _ => Err("Invalid role '" + value + "'; expected producer or propagator.")
  }
}

///|
fn cli_set_output(
  current : CliOutput,
  next : CliOutput,
) -> Result[CliOutput, String] {
  if current is Human {
    Ok(next)
  } else {
    Err("Only one of --json, --sarif, or --html may be supplied.")
  }
}

///|
fn parse_inspect(args : Array[String]) -> Result[CliCommand, String] {
  let files : Array[String] = []
  let mut output = Human
  let mut role = Producer
  let mut index = 0
  while index < args.length() {
    match args[index] {
      "--json" => {
        match cli_set_output(output, Json) {
          Err(message) => return Err(message)
          Ok(value) => output = value
        }
        index += 1
      }
      "--sarif" => {
        match cli_set_output(output, Sarif) {
          Err(message) => return Err(message)
          Ok(value) => output = value
        }
        index += 1
      }
      "--html" => {
        let path = match cli_option_value(args, index, "--html") {
          Err(message) => return Err(message)
          Ok(value) => value
        }
        if path.is_empty() {
          return Err("The --html output path must not be empty.")
        }
        match cli_set_output(output, Html(path)) {
          Err(message) => return Err(message)
          Ok(value) => output = value
        }
        index += 2
      }
      "--role" => {
        let value = match cli_option_value(args, index, "--role") {
          Err(message) => return Err(message)
          Ok(value) => value
        }
        match cli_parse_role(value) {
          Err(message) => return Err(message)
          Ok(value) => role = value
        }
        index += 2
      }
      option if option.has_prefix("-") =>
        return Err("Unknown inspect option: " + option)
      file => {
        files.push(file)
        index += 1
      }
    }
  }
  if files.is_empty() {
    Err("inspect requires at least one input file.")
  } else {
    Ok(Inspect({ files, output, role, }))
  }
}

///|
fn parse_verify(args : Array[String]) -> Result[CliCommand, String] {
  let files : Array[String] = []
  let mut role = Producer
  let mut index = 0
  while index < args.length() {
    match args[index] {
      "--role" => {
        let value = match cli_option_value(args, index, "--role") {
          Err(message) => return Err(message)
          Ok(value) => value
        }
        match cli_parse_role(value) {
          Err(message) => return Err(message)
          Ok(value) => role = value
        }
        index += 2
      }
      option if option.has_prefix("-") =>
        return Err("Unknown verify option: " + option)
      file => {
        files.push(file)
        index += 1
      }
    }
  }
  if files.length() != 1 {
    Err("verify requires exactly one input file.")
  } else {
    Ok(Verify({ file: files[0], role, }))
  }
}

///|
fn parse_label(args : Array[String]) -> Result[CliCommand, String] {
  let positional : Array[String] = []
  let mut producer : String? = None
  let mut produce_id : String? = None
  let mut propagator : String? = None
  let mut propagate_id : String? = None
  let mut label_value = "1"
  let mut dedupe = false
  let mut explicit_role : Role? = None
  let mut explicit_propagation = false
  let mut index = 0
  while index < args.length() {
    match args[index] {
      "--producer"
      | "--produce-id"
      | "--propagator"
      | "--propagate-id"
      | "--label" as option => {
        let value = match cli_option_value(args, index, option) {
          Err(message) => return Err(message)
          Ok(value) => value
        }
        match option {
          "--producer" => producer = Some(value)
          "--produce-id" => produce_id = Some(value)
          "--propagator" => {
            propagator = Some(value)
            explicit_propagation = true
          }
          "--propagate-id" => {
            propagate_id = Some(value)
            explicit_propagation = true
          }
          "--label" => label_value = value
          _ => ()
        }
        index += 2
      }
      "--role" => {
        let value = match cli_option_value(args, index, "--role") {
          Err(message) => return Err(message)
          Ok(value) => value
        }
        match cli_parse_role(value) {
          Err(message) => return Err(message)
          Ok(parsed) => explicit_role = Some(parsed)
        }
        index += 2
      }
      "--dedupe" => {
        dedupe = true
        index += 1
      }
      option if option.has_prefix("-") =>
        return Err("Unknown label option: " + option)
      value => {
        positional.push(value)
        index += 1
      }
    }
  }
  if positional.length() != 2 {
    return Err("label requires exactly an input and an output file.")
  }
  if LabelKind::from_string(label_value) is None {
    return Err("Invalid --label '" + label_value + "'; expected 1, 2, or 3.")
  }
  let producer_code = match producer {
    Some(value) if !value.is_empty() => value
    _ => return Err("label requires a non-empty --producer CODE.")
  }
  let producer_id = match produce_id {
    Some(value) if !value.is_empty() => value
    _ => return Err("label requires a non-empty --produce-id ID.")
  }
  let propagator_code = match propagator {
    Some(value) => value
    None => producer_code
  }
  let propagation_id = match propagate_id {
    Some(value) => value
    None => producer_id
  }
  let role = match explicit_role {
    Some(value) => value
    None => if explicit_propagation { Propagator } else { Producer }
  }
  Ok(
    Label({
      input: positional[0],
      output: positional[1],
      label: AigcLabel::new(
        label_value, producer_code, producer_id, propagator_code, propagation_id,
      ),
      dedupe,
      role,
    }),
  )
}

///|
fn parse_scan(args : Array[String]) -> Result[CliCommand, String] {
  let positional : Array[String] = []
  let mut csv : String? = None
  let mut role = Producer
  let mut index = 0
  while index < args.length() {
    match args[index] {
      "--csv" => {
        if csv is Some(_) {
          return Err("Only one --csv option may be supplied.")
        }
        let path = match cli_option_value(args, index, "--csv") {
          Err(message) => return Err(message)
          Ok(value) => value
        }
        if path.is_empty() {
          return Err("The --csv output path must not be empty.")
        }
        csv = Some(path)
        index += 2
      }
      "--role" => {
        let value = match cli_option_value(args, index, "--role") {
          Err(message) => return Err(message)
          Ok(value) => value
        }
        match cli_parse_role(value) {
          Err(message) => return Err(message)
          Ok(value) => role = value
        }
        index += 2
      }
      option if option.has_prefix("-") =>
        return Err("Unknown scan option: " + option)
      value => {
        positional.push(value)
        index += 1
      }
    }
  }
  if positional.length() != 1 || positional[0].is_empty() {
    return Err("scan requires exactly one non-empty directory.")
  }
  Ok(Scan({ directory: positional[0], csv, role, }))
}

///|
fn cli_canonical_path_string(path : String) -> String {
  let normalized = StringBuilder(capacity=path.length())
  for c in path {
    if c.to_int() == 92 {
      normalized.write_char('/')
    } else {
      normalized.write_char(c)
    }
  }
  let text = normalized.to_string()
  let parts : Array[String] = []
  let mut start = 0
  let mut i = 0
  while i <= text.length() {
    if i == text.length() || text.unsafe_get(i) == '/' {
      let seg = text[start:i].to_owned()
      if seg.is_empty() || seg == "." {
        ()
      } else if seg == ".." {
        if parts.length() > 0 && parts[parts.length() - 1] != ".." {
          ignore(parts.pop())
        } else if !text.has_prefix("/") {
          parts.push(seg)
        }
      } else {
        parts.push(seg)
      }
      start = i + 1
    }
    i += 1
  }
  let out = StringBuilder(capacity=text.length())
  if text.has_prefix("/") {
    out.write_char('/')
  }
  for index in 0..<parts.length() {
    if index > 0 {
      out.write_char('/')
    }
    out.write_string(parts[index])
  }
  let result = out.to_string()
  if result.is_empty() {
    "."
  } else {
    result
  }
}

///|
fn cli_paths_lexically_equal(a : String, b : String) -> Bool {
  cli_canonical_path_string(a) == cli_canonical_path_string(b)
}

///|
fn parse_report(args : Array[String]) -> Result[CliCommand, String] {
  let files : Array[String] = []
  let mut output : String? = None
  let mut role = Producer
  let mut index = 0
  while index < args.length() {
    match args[index] {
      "--html" => {
        if output is Some(_) {
          return Err("Only one --html option may be supplied to report.")
        }
        let path = match cli_option_value(args, index, "--html") {
          Err(message) => return Err(message)
          Ok(value) => value
        }
        if path.is_empty() {
          return Err("The --html output path must not be empty.")
        }
        output = Some(path)
        index += 2
      }
      "--role" => {
        let value = match cli_option_value(args, index, "--role") {
          Err(message) => return Err(message)
          Ok(value) => value
        }
        match cli_parse_role(value) {
          Err(message) => return Err(message)
          Ok(value) => role = value
        }
        index += 2
      }
      option if option.has_prefix("-") =>
        return Err("Unknown report option: " + option)
      file => {
        files.push(file)
        index += 1
      }
    }
  }
  if files.is_empty() {
    return Err("report requires at least one input file.")
  }
  let target = match output {
    Some(path) => path
    None =>
      return Err(
        "report requires --html <out.html> to specify the output path.",
      )
  }
  for file in files {
    if cli_paths_lexically_equal(file, target) {
      return Err(
        "The report output path must differ from every input file path: " +
        target,
      )
    }
  }
  Ok(Report({ files, output: target, role, }))
}

///|
fn parse_bench_iterations(text : String) -> Result[Int32, String] {
  if text.is_empty() || text.length() > 7 {
    return Err(
      "Invalid --iterations value '" + text + "'; expected 1..1000000.",
    )
  }
  let mut value = 0
  for unit in text {
    if unit < '0' || unit > '9' {
      return Err("Invalid --iterations value '" + text + "'; expected digits.")
    }
    value = value * 10 + (unit.to_int() - '0'.to_int())
  }
  if value < 1 || value > 1000000 {
    Err("Invalid --iterations value '" + text + "'; expected 1..1000000.")
  } else {
    Ok(value)
  }
}

///|
fn parse_bench(args : Array[String]) -> Result[CliCommand, String] {
  let mut iterations = 200
  let mut index = 0
  while index < args.length() {
    match args[index] {
      "--iterations" => {
        let value = match cli_option_value(args, index, "--iterations") {
          Err(message) => return Err(message)
          Ok(value) => value
        }
        match parse_bench_iterations(value) {
          Err(message) => return Err(message)
          Ok(number) => iterations = number
        }
        index += 2
      }
      option if option.has_prefix("-") =>
        return Err("Unknown bench option: " + option)
      other => return Err("bench takes no positional arguments: " + other)
    }
  }
  Ok(Bench({ iterations, }))
}

///|
/// Parses command-line arguments after the executable name.
///
/// Every syntax or option error is returned as `Err`; malformed user input never
/// causes an intentional panic. An empty argument list and `help` return `Help`.
pub fn parse_cli(args : Array[String]) -> Result[CliCommand, String] {
  if args.is_empty() {
    return Ok(Help)
  }
  match args[0] {
    "help" | "--help" | "-h" =>
      if args.length() == 1 {
        Ok(Help)
      } else {
        Err("help takes no additional arguments.")
      }
    "version" | "--version" | "-V" =>
      if args.length() == 1 {
        Ok(Version)
      } else {
        Err("version takes no additional arguments.")
      }
    "inspect" => parse_inspect(args[1:].to_owned())
    "verify" => parse_verify(args[1:].to_owned())
    "label" => parse_label(args[1:].to_owned())
    "scan" => parse_scan(args[1:].to_owned())
    "report" => parse_report(args[1:].to_owned())
    "bench" => parse_bench(args[1:].to_owned())
    "demo" =>
      if args.length() == 2 && !args[1].is_empty() {
        Ok(Demo(args[1]))
      } else {
        Err("demo requires exactly one non-empty output directory.")
      }
    command => Err("Unknown command: " + command + "\n\n" + cli_help())
  }
}

///|
fn demo_label() -> AigcLabel {
  AigcLabel::new(
    "1", "DEMO-PRODUCER", "DEMO-CONTENT-1", "DEMO-PRODUCER", "DEMO-CONTENT-1",
  )
}

///|
fn demo_png_chunks(extra : Array[(String, Bytes)]) -> Array[(String, Bytes)] {
  let chunks : Array[(String, Bytes)] = [
    ("IHDR", b"\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00"),
  ]
  for chunk in extra {
    chunks.push(chunk)
  }
  chunks.push(
    (
      "IDAT", b"\x78\x01\x01\x05\x00\xfa\xff\x00\x00\x00\x00\x00\x00\x05\x00\x01",
    ),
  )
  chunks.push(("IEND", b""))
  chunks
}

///|
fn demo_xmp_itxt(label : AigcLabel) -> (String, Bytes) {
  (
    "iTXt",
    b"XML:com.adobe.xmp\x00\x00\x00\x00\x00" +
    @utf8.encode(make_xmp_packet(label)),
  )
}

///|
fn demo_jpeg_segment(marker : Int32, payload : Bytes) -> Bytes {
  let length = payload.length() + 2
  let output = [
    b'\xff',
    marker.to_byte(),
    (length >> 8).to_byte(),
    length.to_byte(),
  ]
  for byte in payload {
    output.push(byte)
  }
  Bytes::from_array(output)
}

///|
fn demo_other_metadata_jpeg(label : AigcLabel) -> Bytes {
  let xml = "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF " +
    "xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" " +
    "xmlns:TC260=\"" +
    tc260_namespace +
    "\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\" " +
    "xmlns:xmp=\"http://ns.adobe.com/xap/1.0/\"><rdf:Description rdf:about=\"\">" +
    "<dc:title>LabelTrace metadata retention demo</dc:title>" +
    "<xmp:CreatorTool>LabelTrace MBT</xmp:CreatorTool><TC260:AIGC>" +
    label_to_json(label) +
    "</TC260:AIGC></rdf:Description></rdf:RDF></x:xmpmeta>"
  let app0 = demo_jpeg_segment(
    0xe0, b"JFIF\x00\x01\x02\x00\x00\x01\x00\x01\x00\x00",
  )
  let app1 = demo_jpeg_segment(
    0xe1,
    b"http://ns.adobe.com/xap/1.0/\x00" + @utf8.encode(xml),
  )
  let dqt = demo_jpeg_segment(0xdb, b"\x00\x10\x11\x12\x13\x14")
  let sos = demo_jpeg_segment(0xda, b"\x01\x01\x00\x00\x3f\x00")
  b"\xff\xd8" + app0 + app1 + dqt + sos + b"\x11\xff\x00\x22\xff\xd9"
}

///|
/// Builds deterministic demo files using only the library's binary, JSON, and
/// XMP constructors. No filesystem or external image tools are involved.
pub fn demo_files() -> Array[(String, Bytes)] {
  let label = demo_label()
  let clean = minimal_png()
  let labelled = build_png(demo_png_chunks([demo_xmp_itxt(label)]))
  let text_label = (
    "tEXt",
    b"AIGC\x00" + @utf8.encode(label_to_json(label, outer=true)),
  )
  let duplicate = build_png(demo_png_chunks([text_label, demo_xmp_itxt(label)]))
  let other_metadata = demo_other_metadata_jpeg(label)
  let explicit_violation = @utf8.encode(
    "Explicit-label demo\nText: AI generated\nPlacement: corner\n" +
    "Glyph height: 10 px\nShortest side: 1080 px\nRequired minimum: 54 px\n",
  )
  [
    ("clean.png", clean),
    ("labelled.png", labelled),
    ("duplicate.png", duplicate),
    ("other-metadata.jpeg", other_metadata),
    ("explicit-violation.txt", explicit_violation),
  ]
}
