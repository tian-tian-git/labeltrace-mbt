///|
fn bench_fake_clock(step : UInt64) -> (() -> UInt64, Ref[UInt64]) {
  let calls = Ref(0UL)
  let tick = fn() -> UInt64 {
    let current = calls.val
    calls.val = calls.val + step
    current
  }
  (tick, calls)
}

///|
test "bench samples synthesize 4 clean/labelled PNG and JPEG carriers" {
  guard bench_samples() is Ok(samples) else { fail("bench_samples failed") }
  assert_eq(samples.length(), 4)
  for item in samples {
    let report = inspect_bytes(item.1)
    if item.0.has_prefix("clean") {
      assert_eq(report.occurrences.length(), 0)
      assert_eq(report.error_count, 0)
    } else {
      assert_eq(report.occurrences.length(), 1)
      assert_eq(report.error_count, 0)
    }
  }
}

///|
test "run_inspect_bench with injected clock reports exact totals and JSON" {
  // Each sample calls now_ms twice with 10ms between readings => 10ms elapsed per sample.
  let (clock, calls) = bench_fake_clock(10UL)
  guard run_inspect_bench(50, clock) is Ok(report) else {
    fail("expected bench success")
  }
  assert_eq(report.sample_count, 4)
  assert_eq(report.iterations_per_sample, 50)
  assert_eq(report.total_inspections, 200)
  assert_eq(report.elapsed_ms, 40UL)
  assert_eq(report.avg_ms, 0.2)
  assert_true((report.throughput_per_second - 5000.0).abs() < 0.001)
  assert_eq(calls.val, 80UL)
  for stat in report.samples {
    assert_eq(stat.elapsed_ms, 10UL)
    assert_eq(stat.avg_ms, 0.2)
    assert_true((stat.throughput_per_second - 5000.0).abs() < 0.001)
  }
  let text = bench_report_to_json(report)
  guard parse_json(text) is Ok(JsonValue::Object(_)) else {
    fail("bench output is not a JSON object")
  }
  let root = parse_json(text).unwrap()
  match json_object_get(root, "sample_count") {
    Some(JsonValue::Number(value)) => assert_eq(value, 4.0)
    _ => fail("sample_count missing")
  }
  match json_object_get(root, "elapsed_ms") {
    Some(JsonValue::Number(value)) => assert_eq(value, 40.0)
    _ => fail("elapsed_ms missing")
  }
  match json_object_get(root, "avg_ms") {
    Some(JsonValue::Number(value)) => assert_eq(value, 0.2)
    _ => fail("avg_ms missing")
  }
  match json_object_get(root, "throughput_per_second") {
    Some(JsonValue::Number(value)) => assert_true(value > 4999.0)
    _ => fail("throughput_per_second missing")
  }
  match json_object_get(root, "samples") {
    Some(JsonValue::Array(items)) => assert_eq(items.length(), 4)
    _ => fail("samples array missing")
  }
}

///|
test "run_inspect_bench validates iteration bounds and handles zero elapsed" {
  let (clock, _) = bench_fake_clock(0UL)
  assert_true(run_inspect_bench(0, clock) is Err(_))
  assert_true(run_inspect_bench(-5, clock) is Err(_))
  assert_true(run_inspect_bench(1000001, clock) is Err(_))
  guard run_inspect_bench(10, clock) is Ok(report) else {
    fail("expected zero-clock bench to succeed")
  }
  assert_eq(report.elapsed_ms, 0UL)
  assert_eq(report.throughput_per_second, 0.0)
}

///|
test "CLI parse bench defaults, --iterations option, and invalid inputs" {
  guard parse_cli(["bench"]) is Ok(Bench(command)) else {
    fail("bench default parse failed")
  }
  assert_eq(command.iterations, 200)
  guard parse_cli(["bench", "--iterations", "42"]) is Ok(Bench(command2)) else {
    fail("bench --iterations parse failed")
  }
  assert_eq(command2.iterations, 42)
  assert_true(parse_cli(["bench", "--iterations"]) is Err(_))
  assert_true(parse_cli(["bench", "--iterations", "0"]) is Err(_))
  assert_true(parse_cli(["bench", "--iterations", "-3"]) is Err(_))
  assert_true(parse_cli(["bench", "--iterations", "abc"]) is Err(_))
  assert_true(parse_cli(["bench", "extra"]) is Err(_))
  assert_true(parse_cli(["bench", "--unknown"]) is Err(_))
  assert_true(cli_help().contains("bench"))
}
