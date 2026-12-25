///|
fn cli_test_demo_file(name : String) -> Bytes {
  for file in demo_files() {
    if file.0 == name {
      return file.1
    }
  }
  b""
}

///|
fn[T : Eq] cli_assert_eq(actual : T, expected : T) -> Unit raise {
  assert_true(actual == expected)
}

///|
test "cli empty arguments show help" {
  cli_assert_eq(parse_cli([]), Ok(Help))
}

///|
test "cli help and version commands" {
  cli_assert_eq(parse_cli(["help"]), Ok(Help))
  cli_assert_eq(parse_cli(["--help"]), Ok(Help))
  cli_assert_eq(parse_cli(["version"]), Ok(Version))
  cli_assert_eq(parse_cli(["--version"]), Ok(Version))
}

///|
test "cli rejects unknown command" {
  match parse_cli(["unknown"]) {
    Err(message) => assert_true(message.contains("Unknown command"))
    _ => fail("unknown command must be rejected")
  }
}

///|
test "cli help documents every command without strip command" {
  let help = cli_help()
  assert_true(help.contains("inspect <file...>"))
  assert_true(help.contains("verify <file>"))
  assert_true(help.contains("label <input> <output>"))
  assert_true(help.contains("demo <directory>"))
  assert_true(!help.contains("strip"))
}

///|
test "cli inspect defaults to human producer" {
  match parse_cli(["inspect", "a.png"]) {
    Ok(Inspect(command)) => {
      cli_assert_eq(command.files, ["a.png"])
      cli_assert_eq(command.output, Human)
      cli_assert_eq(command.role, Producer)
    }
    _ => fail("inspect should parse")
  }
}

///|
test "cli inspect accepts multiple files and propagator JSON" {
  match
    parse_cli(["inspect", "a.png", "--role", "propagator", "b.jpg", "--json"]) {
    Ok(Inspect(command)) => {
      cli_assert_eq(command.files, ["a.png", "b.jpg"])
      cli_assert_eq(command.output, Json)
      cli_assert_eq(command.role, Propagator)
    }
    _ => fail("multi-file inspect should parse")
  }
}

///|
test "cli inspect accepts SARIF" {
  match parse_cli(["inspect", "a.png", "--sarif"]) {
    Ok(Inspect(command)) => cli_assert_eq(command.output, Sarif)
    _ => fail("SARIF inspect should parse")
  }
}

///|
test "cli inspect accepts HTML output path" {
  match parse_cli(["inspect", "a.png", "--html", "report.html"]) {
    Ok(Inspect(command)) => cli_assert_eq(command.output, Html("report.html"))
    _ => fail("HTML inspect should parse")
  }
}

///|
test "cli inspect requires a file" {
  cli_assert_eq(
    parse_cli(["inspect", "--json"]),
    Err("inspect requires at least one input file."),
  )
}

///|
test "cli inspect rejects unknown option" {
  match parse_cli(["inspect", "a.png", "--yaml"]) {
    Err(message) => assert_true(message.contains("Unknown inspect option"))
    _ => fail("unknown inspect option must fail")
  }
}

///|
test "cli inspect rejects missing HTML path" {
  match parse_cli(["inspect", "a.png", "--html"]) {
    Err(message) => assert_true(message.contains("Missing value for --html"))
    _ => fail("missing HTML path must fail")
  }
}

///|
test "cli inspect rejects conflicting output formats" {
  cli_assert_eq(
    parse_cli(["inspect", "a.png", "--json", "--sarif"]),
    Err("Only one of --json, --sarif, or --html may be supplied."),
  )
}

///|
test "cli rejects invalid role" {
  cli_assert_eq(
    parse_cli(["inspect", "a.png", "--role", "consumer"]),
    Err("Invalid role 'consumer'; expected producer or propagator."),
  )
}

///|
test "cli verify defaults to producer" {
  cli_assert_eq(
    parse_cli(["verify", "a.png"]),
    Ok(Verify({ file: "a.png", role: Producer, })),
  )
}

///|
test "cli verify accepts propagator role" {
  cli_assert_eq(
    parse_cli(["verify", "--role", "propagator", "a.png"]),
    Ok(Verify({ file: "a.png", role: Propagator, })),
  )
}

///|
test "cli verify requires one file" {
  cli_assert_eq(
    parse_cli(["verify"]),
    Err("verify requires exactly one input file."),
  )
  cli_assert_eq(
    parse_cli(["verify", "a.png", "b.png"]),
    Err("verify requires exactly one input file."),
  )
}

///|
test "cli verify rejects unknown option" {
  match parse_cli(["verify", "a.png", "--json"]) {
    Err(message) => assert_true(message.contains("Unknown verify option"))
    _ => fail("verify JSON option must fail")
  }
}

///|
test "cli label applies producer defaults" {
  match
    parse_cli([
      "label", "in.png", "out.png", "--producer", "P", "--produce-id", "ID",
    ]) {
    Ok(Label(command)) => {
      cli_assert_eq(command.input, "in.png")
      cli_assert_eq(command.output, "out.png")
      cli_assert_eq(command.label.label, "1")
      cli_assert_eq(command.label.content_producer, "P")
      cli_assert_eq(command.label.content_propagator, "P")
      cli_assert_eq(command.label.produce_id, "ID")
      cli_assert_eq(command.label.propagate_id, "ID")
      cli_assert_eq(command.dedupe, false)
    }
    _ => fail("label defaults should parse")
  }
}

///|
test "cli label accepts every explicit value and dedupe" {
  match
    parse_cli([
      "label", "in.png", "out.png", "--producer", "P", "--produce-id", "ID", "--label",
      "3", "--propagator", "G", "--propagate-id", "GID", "--dedupe",
    ]) {
    Ok(Label(command)) => {
      cli_assert_eq(command.label.label, "3")
      cli_assert_eq(command.label.content_propagator, "G")
      cli_assert_eq(command.label.propagate_id, "GID")
      assert_true(command.dedupe)
    }
    _ => fail("explicit label values should parse")
  }
}

///|
test "cli label with only propagator defaults propagate ID" {
  match
    parse_cli([
      "label", "in.png", "out.png", "--producer", "P", "--produce-id", "ID", "--propagator",
      "G",
    ]) {
    Ok(Label(command)) => {
      cli_assert_eq(command.label.content_propagator, "G")
      cli_assert_eq(command.label.propagate_id, "ID")
    }
    _ => fail("partial propagator options should parse")
  }
}

///|
test "cli label with only propagate ID defaults propagator" {
  match
    parse_cli([
      "label", "in.png", "out.png", "--producer", "P", "--produce-id", "ID", "--propagate-id",
      "GID",
    ]) {
    Ok(Label(command)) => {
      cli_assert_eq(command.label.content_propagator, "P")
      cli_assert_eq(command.label.propagate_id, "GID")
    }
    _ => fail("partial propagate ID options should parse")
  }
}

///|
test "cli label requires producer" {
  match parse_cli(["label", "in.png", "out.png", "--produce-id", "ID"]) {
    Err(message) => assert_true(message.contains("--producer"))
    _ => fail("missing producer must fail")
  }
}

///|
test "cli label requires produce ID" {
  match parse_cli(["label", "in.png", "out.png", "--producer", "P"]) {
    Err(message) => assert_true(message.contains("--produce-id"))
    _ => fail("missing produce ID must fail")
  }
}

///|
test "cli label rejects empty required producer" {
  match
    parse_cli([
      "label", "in.png", "out.png", "--producer", "", "--produce-id", "ID",
    ]) {
    Err(message) => assert_true(message.contains("non-empty --producer"))
    _ => fail("empty producer must fail")
  }
}

///|
test "cli label rejects invalid numeric and textual labels" {
  for value in ["0", "4", "a", ""] {
    match
      parse_cli([
        "label", "in.png", "out.png", "--producer", "P", "--produce-id", "ID", "--label",
        value,
      ]) {
      Err(message) => assert_true(message.contains("expected 1, 2, or 3"))
      _ => fail("invalid label must fail")
    }
  }
}

///|
test "cli label rejects unknown option" {
  match
    parse_cli([
      "label", "in.png", "out.png", "--producer", "P", "--produce-id", "ID", "--unknown",
    ]) {
    Err(message) => assert_true(message.contains("Unknown label option"))
    _ => fail("unknown label option must fail")
  }
}

///|
test "cli label rejects missing option value and positional args" {
  match parse_cli(["label", "in.png", "out.png", "--producer"]) {
    Err(message) =>
      assert_true(message.contains("Missing value for --producer"))
    _ => fail("missing option value must fail")
  }
  match parse_cli(["label", "in.png"]) {
    Err(message) =>
      assert_true(message.contains("exactly an input and an output"))
    _ => fail("missing positional arguments must fail")
  }
}

///|
test "cli demo validates directory arity" {
  cli_assert_eq(parse_cli(["demo", "out"]), Ok(Demo("out")))
  assert_true(parse_cli(["demo"]) is Err(_))
  assert_true(parse_cli(["demo", "a", "b"]) is Err(_))
  assert_true(parse_cli(["demo", ""]) is Err(_))
}

///|
test "cli demo returns all promised filenames" {
  let names = demo_files().map(file => file.0)
  cli_assert_eq(names, [
    "clean.png", "labelled.png", "duplicate.png", "other-metadata.jpeg", "explicit-violation.txt",
  ])
}

///|
test "cli demo clean PNG really inspects with zero labels" {
  let (occurrences, issues) = inspect_png_occurrences(
    cli_test_demo_file("clean.png"),
    Producer,
  )
  cli_assert_eq(occurrences.length(), 0)
  cli_assert_eq(issues.length(), 0)
}

///|
test "cli demo labelled PNG has exactly one compliant label" {
  let (occurrences, issues) = inspect_png_occurrences(
    cli_test_demo_file("labelled.png"),
    Producer,
  )
  cli_assert_eq(occurrences.length(), 1)
  cli_assert_eq(issues.length(), 0)
  assert_true(!has_error_severity(occurrences[0].issues))
  cli_assert_eq(occurrences[0].label, Some(demo_label()))
}

///|
test "cli demo duplicate PNG has exactly two labels" {
  let (occurrences, _) = inspect_png_occurrences(
    cli_test_demo_file("duplicate.png"),
    Producer,
  )
  cli_assert_eq(occurrences.length(), 2)
}

///|
test "cli demo duplicate can be explicitly consolidated to one" {
  match write_png_xmp(cli_test_demo_file("duplicate.png"), demo_label(), true) {
    Err(message) => fail(message)
    Ok(data) => {
      let (occurrences, issues) = inspect_png_occurrences(data, Producer)
      cli_assert_eq(occurrences.length(), 1)
      cli_assert_eq(issues.length(), 0)
      assert_true(!has_error_severity(occurrences[0].issues))
    }
  }
}

///|
test "cli demo JPEG inspects once and preserves unrelated XML" {
  let data = cli_test_demo_file("other-metadata.jpeg")
  let (occurrences, issues) = inspect_jpeg_occurrences(data, Producer)
  cli_assert_eq(occurrences.length(), 1)
  cli_assert_eq(issues.length(), 0)
  assert_true(!has_error_severity(occurrences[0].issues))
  assert_true(data.find(@utf8.encode("dc:title")) is Some(_))
  assert_true(data.find(@utf8.encode("xmp:CreatorTool")) is Some(_))
  assert_true(
    data.find(@utf8.encode("LabelTrace metadata retention demo")) is Some(_),
  )
}

///|
test "cli JPEG label update retains unrelated XML fields" {
  let data = cli_test_demo_file("other-metadata.jpeg")
  let updated_label = AigcLabel::new(
    "2", "UPDATED-P", "UPDATED-ID", "UPDATED-P", "UPDATED-ID",
  )
  match write_xmp_label(data, updated_label, false) {
    Err(error) => fail(write_error_message(error))
    Ok(updated) => {
      let report = inspect_bytes(updated, source="updated.jpeg")
      cli_assert_eq(report.occurrences.length(), 1)
      cli_assert_eq(report.error_count, 0)
      assert_true(updated.find(@utf8.encode("dc:title")) is Some(_))
      assert_true(updated.find(@utf8.encode("xmp:CreatorTool")) is Some(_))
      assert_true(updated.find(@utf8.encode("UPDATED-P")) is Some(_))
    }
  }
}

///|
test "cli option values cannot consume a following option" {
  match parse_cli(["inspect", "a.png", "--html", "--json"]) {
    Err(message) => assert_true(message.contains("Missing value for --html"))
    _ => fail("an option must not become the HTML path")
  }
  match
    parse_cli([
      "label", "in.png", "out.png", "--producer", "--dedupe", "--produce-id", "ID",
    ]) {
    Err(message) =>
      assert_true(message.contains("Missing value for --producer"))
    _ => fail("an option must not become the producer code")
  }
}

///|
test "cli demo explicit text has a real five-percent violation" {
  let data = cli_test_demo_file("explicit-violation.txt")
  assert_true(data.length() > 0)
  let issues = check_visual_label(
    "AI generated",
    "corner",
    10.0,
    1080.0,
    None,
    Image,
  )
  assert_true(has_error_severity(issues))
  let mut found_height_issue = false
  for issue in issues {
    if issue.message.contains("5.00%") {
      found_height_issue = true
    }
  }
  assert_true(found_height_issue)
}

///|
test "cli scan parses defaults CSV path and role" {
  cli_assert_eq(
    parse_cli(["scan", "photos"]),
    Ok(Scan({ directory: "photos", csv: None, role: Producer, })),
  )
  cli_assert_eq(
    parse_cli(["scan", "photos", "--csv", "out.csv", "--role", "propagator"]),
    Ok(Scan({ directory: "photos", csv: Some("out.csv"), role: Propagator, })),
  )
}

///|
test "cli scan validates arity options and help entry" {
  assert_true(parse_cli(["scan"]) is Err(_))
  assert_true(parse_cli(["scan", "a", "b"]) is Err(_))
  assert_true(parse_cli(["scan", ""]) is Err(_))
  assert_true(parse_cli(["scan", "a", "--csv"]) is Err(_))
  assert_true(parse_cli(["scan", "a", "--csv", ""]) is Err(_))
  assert_true(
    parse_cli(["scan", "a", "--csv", "x.csv", "--csv", "y.csv"]) is Err(_),
  )
  assert_true(parse_cli(["scan", "a", "--json"]) is Err(_))
  assert_true(cli_help().contains("scan <directory>"))
  assert_true(cli_help().contains("--csv <out.csv>"))
}
