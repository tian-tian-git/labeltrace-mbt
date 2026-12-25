///|
/// Per-sample timing statistics from `run_inspect_bench`.
pub(all) struct BenchSampleStat {
  name : String
  file_format : String
  labelled : Bool
  size_bytes : Int32
  occurrences : Int32
  iterations : Int32
  elapsed_ms : UInt64
  avg_ms : Double
  throughput_per_second : Double
}

///|
/// Aggregated benchmark report over synthesized labelled/unlabelled samples.
pub(all) struct BenchReport {
  sample_count : Int32
  iterations_per_sample : Int32
  total_inspections : Int32
  elapsed_ms : UInt64
  avg_ms : Double
  avg_ms_per_inspect : Double
  throughput_per_second : Double
  samples : Array[BenchSampleStat]
}

///|
fn bench_clean_jpeg() -> Bytes {
  let app0 = demo_jpeg_segment(
    0xe0, b"JFIF\x00\x01\x02\x00\x00\x01\x00\x01\x00\x00",
  )
  let dqt = demo_jpeg_segment(0xdb, b"\x00\x10\x11\x12\x13\x14")
  let sos = demo_jpeg_segment(0xda, b"\x01\x01\x00\x00\x3f\x00")
  b"\xff\xd8" + app0 + dqt + sos + b"\x11\x22\x33\xff\xd9"
}

///|
/// Synthesizes clean and labelled PNG/JPEG samples entirely in memory.
pub fn bench_samples() -> Result[Array[(String, Bytes)], String] {
  let label = AigcLabel::new(
    "1", "BENCH-PRODUCER", "BENCH-CONTENT-1", "BENCH-PRODUCER", "BENCH-CONTENT-1",
  )
  let clean_png = minimal_png()
  let labelled_png = match write_xmp_label(clean_png, label, false) {
    Ok(value) => value
    Err(error) => return Err(write_error_message(error))
  }
  let clean_jpeg = bench_clean_jpeg()
  let labelled_jpeg = match write_xmp_label(clean_jpeg, label, false) {
    Ok(value) => value
    Err(error) => return Err(write_error_message(error))
  }
  Ok([
    ("clean.png", clean_png),
    ("labelled.png", labelled_png),
    ("clean.jpeg", clean_jpeg),
    ("labelled.jpeg", labelled_jpeg),
  ])
}

///|
fn bench_rate(count : Int32, elapsed_ms : UInt64) -> (Double, Double) {
  let avg = elapsed_ms.to_double() / count.to_double()
  let throughput = if elapsed_ms > 0UL {
    count.to_double() * 1000.0 / elapsed_ms.to_double()
  } else {
    0.0
  }
  (avg, throughput)
}

///|
/// Benchmarks `inspect_bytes` for `iterations` repetitions per synthesized sample.
///
/// `now_ms` supplies monotonic millisecond timestamps (injected for deterministic
/// testing). Each sample gets one untimed warmup call before measurement.
pub fn run_inspect_bench(
  iterations : Int32,
  now_ms : () -> UInt64,
  role~ : Role = Producer,
) -> Result[BenchReport, String] {
  if iterations <= 0 || iterations > 1000000 {
    return Err("bench iterations must be between 1 and 1000000.")
  }
  let inputs = match bench_samples() {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let stats : Array[BenchSampleStat] = []
  let mut total_elapsed = 0UL
  for item in inputs {
    let name = item.0
    let bytes = item.1
    let warmup = inspect_bytes(bytes, role~, source=name)
    ignore(warmup)
    let start = now_ms()
    let mut last_occurrences = 0
    for _ in 0..<iterations {
      let report = inspect_bytes(bytes, role~, source=name)
      last_occurrences = report.occurrences.length()
    }
    let finish = now_ms()
    let elapsed = if finish >= start { finish - start } else { 0UL }
    let (avg, throughput) = bench_rate(iterations, elapsed)
    total_elapsed += elapsed
    stats.push({
      name,
      file_format: warmup.file_format,
      labelled: warmup.occurrences.length() > 0,
      size_bytes: bytes.length(),
      occurrences: last_occurrences,
      iterations,
      elapsed_ms: elapsed,
      avg_ms: avg,
      throughput_per_second: throughput,
    })
  }
  let total_inspections = iterations * stats.length()
  let (overall_avg, overall_tput) = bench_rate(total_inspections, total_elapsed)
  Ok({
    sample_count: stats.length(),
    iterations_per_sample: iterations,
    total_inspections,
    elapsed_ms: total_elapsed,
    avg_ms: overall_avg,
    avg_ms_per_inspect: overall_avg,
    throughput_per_second: overall_tput,
    samples: stats,
  })
}

///|
/// Serializes a benchmark report as a self-contained JSON object string.
pub fn bench_report_to_json(report : BenchReport) -> String {
  let sample_items : Array[JsonValue] = []
  for item in report.samples {
    sample_items.push(
      JsonValue::Object([
        ("name", JsonValue::String(item.name)),
        ("format", JsonValue::String(item.file_format)),
        ("labelled", JsonValue::Bool(item.labelled)),
        ("size_bytes", JsonValue::Number(item.size_bytes.to_double())),
        ("occurrences", JsonValue::Number(item.occurrences.to_double())),
        ("iterations", JsonValue::Number(item.iterations.to_double())),
        ("elapsed_ms", JsonValue::Number(item.elapsed_ms.to_double())),
        ("avg_ms", JsonValue::Number(item.avg_ms)),
        ("throughput_per_second", JsonValue::Number(item.throughput_per_second)),
      ]),
    )
  }
  json_stringify(
    JsonValue::Object([
      ("sample_count", JsonValue::Number(report.sample_count.to_double())),
      (
        "iterations_per_sample",
        JsonValue::Number(report.iterations_per_sample.to_double()),
      ),
      (
        "total_inspections",
        JsonValue::Number(report.total_inspections.to_double()),
      ),
      ("elapsed_ms", JsonValue::Number(report.elapsed_ms.to_double())),
      ("avg_ms", JsonValue::Number(report.avg_ms)),
      ("avg_ms_per_inspect", JsonValue::Number(report.avg_ms_per_inspect)),
      ("throughput_per_second", JsonValue::Number(report.throughput_per_second)),
      ("samples", JsonValue::Array(sample_items)),
    ]),
  )
}
