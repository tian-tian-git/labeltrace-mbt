///|
/// Per-occurrence snapshot of an input label before explicit deduplication.
#derive(Eq)
pub(all) struct DedupeMergeEntry {
  /// Carrier profile name of the input occurrence.
  profile : String
  /// Location string of the input occurrence.
  location : String
  /// Recovered `Label` value before merging, or `""` when unparseable.
  previous_label : String
  /// Recovered `ProduceID` before merging, or `""` when unparseable.
  previous_produce_id : String
  /// Whether the recovered label differed from the written target label
  /// (or could not be parsed).
  differed_from_target : Bool
}

///|
/// Structured audit summary of an explicit AIGC deduplication write.
#derive(Eq)
pub(all) struct DedupeMergeSummary {
  /// Number of AIGC occurrences detected in the input before writing.
  input_count : Int32
  /// Number of extra input copies beyond the single target label.
  extra_copies : Int32
  /// Number of input occurrences that differed from or failed to match target.
  differing_count : Int32
  /// The single seven-field label written by the caller.
  target : AigcLabel
  /// Input occurrences in their original inspection order.
  entries : Array[DedupeMergeEntry]
}

///|
/// Builds a deterministic merge-audit summary from an input inspection report
/// and the target label supplied to `write_xmp_label`.
///
/// This function is pure and never mutates file bytes; it describes what the
/// caller explicitly asked `dedupe=true` to consolidate. Non-AIGC metadata is
/// never listed as a removal target because deduplication only merges AIGC
/// label copies.
pub fn summarize_dedupe_merge(
  before : FileReport,
  target : AigcLabel,
) -> DedupeMergeSummary {
  let entries : Array[DedupeMergeEntry] = []
  let mut differing = 0
  for occurrence in before.occurrences {
    let differed = occurrence.label != Some(target)
    if differed {
      differing += 1
    }
    let (previous_label, previous_produce_id) = match occurrence.label {
      Some(label) => (label.label, label.produce_id)
      None => ("", "")
    }
    entries.push({
      profile: report_profile(occurrence.profile),
      location: occurrence.location,
      previous_label,
      previous_produce_id,
      differed_from_target: differed,
    })
  }
  let input_count = before.occurrences.length()
  {
    input_count,
    extra_copies: if input_count > 1 {
      input_count - 1
    } else {
      0
    },
    differing_count: differing,
    target,
    entries,
  }
}

///|
/// Serializes a deduplication merge audit summary as JSON.
pub fn dedupe_merge_summary_to_json(summary : DedupeMergeSummary) -> String {
  let items : Array[JsonValue] = []
  for entry in summary.entries {
    items.push(
      Object([
        ("profile", String(entry.profile)),
        ("location", String(entry.location)),
        ("previous_label", String(entry.previous_label)),
        ("previous_produce_id", String(entry.previous_produce_id)),
        ("differed_from_target", Bool(entry.differed_from_target)),
      ]),
    )
  }
  json_stringify(
    Object([
      ("input_count", Number(summary.input_count.to_double())),
      ("extra_copies", Number(summary.extra_copies.to_double())),
      ("differing_count", Number(summary.differing_count.to_double())),
      ("target", report_label_json(summary.target)),
      ("entries", Array(items)),
    ]),
  )
}

///|
/// Renders a human-readable per-occurrence merge log for explicit deduplication.
pub fn render_dedupe_merge_log(summary : DedupeMergeSummary) -> String {
  let output = StringBuilder(capacity=128 + summary.entries.length() * 96)
  output.write_string("Dedupe merge log: input_occurrences=")
  output.write_string(summary.input_count.to_string())
  output.write_string(" extra_copies=")
  output.write_string(summary.extra_copies.to_string())
  output.write_string(" differing_from_target=")
  output.write_string(summary.differing_count.to_string())
  output.write_char('\n')
  for index in 0..<summary.entries.length() {
    let entry = summary.entries[index]
    output.write_string("  [")
    output.write_string((index + 1).to_string())
    output.write_string("] profile=")
    output.write_string(entry.profile)
    output.write_string(" location=")
    output.write_string(entry.location)
    output.write_string(" previous_Label=")
    output.write_string(entry.previous_label)
    output.write_string(" previous_ProduceID=")
    output.write_string(entry.previous_produce_id)
    output.write_string(
      if entry.differed_from_target {
        " differed_from_target=true"
      } else {
        " differed_from_target=false"
      },
    )
    output.write_char('\n')
  }
  output.to_string()
}
