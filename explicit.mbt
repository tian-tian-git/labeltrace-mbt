///|
/// Visual content kinds supported by the explicit-label checks.
#derive(Eq)
pub(all) enum VisualKind {
  Image
  Video
  VirtualScene
}

///|
/// Text-label forms defined for explicit AIGC disclosure.
#derive(Eq)
pub(all) enum TextLabelKind {
  Text
  Corner
}

///|
/// Pulse values used by the AIGC audio Morse rhythm.
#derive(Eq)
pub(all) enum MorsePulse {
  Short
  Long
}

///|
fn has_ai_element(text : String) -> Bool {
  text.contains("人工智能") || text.contains("AI")
}

///|
fn has_generation_element(text : String) -> Bool {
  text.contains("生成") || text.contains("合成")
}

///|
fn append_text_element_issues(
  issues : Array[Issue],
  text : String,
  clause : String,
) -> Unit {
  if !has_ai_element(text) {
    issues.push(
      Issue::new(
        Severity::Error,
        clause,
        "The label must contain '人工智能' or 'AI'.",
      ),
    )
  }
  if !has_generation_element(text) {
    issues.push(
      Issue::new(
        Severity::Error,
        clause,
        "The label must contain '生成' or '合成'.",
      ),
    )
  }
}

///|
/// Checks a text or corner label and returns all GB 45438-2025 section 5.1
/// violations. Ordinary text is accepted at `start` or `end`; a corner label
/// may use any of the three declared temporal placements.
pub fn check_text_label(
  text : String,
  placement : String,
  kind~ : TextLabelKind = Text,
) -> Array[Issue] {
  let issues : Array[Issue] = []
  let clause = "GB 45438-2025 5.1"
  match kind {
    Text => append_text_element_issues(issues, text, clause)
    Corner =>
      if !text.contains("AI") {
        issues.push(
          Issue::new(
            Severity::Error,
            clause,
            "A corner label must contain 'AI'.",
          ),
        )
      }
  }
  if placement != "start" && placement != "end" && placement != "middle" {
    issues.push(
      Issue::new(
        Severity::Error,
        clause,
        "Placement must be one of: start, end, middle.",
      ),
    )
  } else if kind is Text && placement == "middle" {
    issues.push(
      Issue::new(
        Severity::Error,
        clause,
        "Ordinary text must be placed at start or end, not middle.",
      ),
    )
  }
  issues
}

///|
/// Checks an explicit visual label against GB 45438-2025 section 5.2. The
/// glyph height must be at least 5% of the shortest side, with a 1e-9 pixel
/// tolerance. Videos additionally require a duration of at least two seconds
/// and a label on the starting frame (`placement = "start"`).
pub fn check_visual_label(
  text : String,
  edge_or_corner : String,
  glyph_height_px : Double,
  shortest_side_px : Double,
  duration_s : Double?,
  kind : VisualKind,
  placement~ : String = "start",
) -> Array[Issue] {
  let issues : Array[Issue] = []
  let clause = "GB 45438-2025 5.2"
  append_text_element_issues(issues, text, clause)
  if edge_or_corner != "edge" && edge_or_corner != "corner" {
    issues.push(
      Issue::new(
        Severity::Error,
        clause,
        "Visual label position must be 'edge' or 'corner'.",
      ),
    )
  }
  if !(glyph_height_px > 0.0) {
    issues.push(
      Issue::new(
        Severity::Error,
        clause,
        "Glyph height must be a positive number of pixels.",
      ),
    )
  }
  if !(shortest_side_px > 0.0) {
    issues.push(
      Issue::new(
        Severity::Error,
        clause,
        "Shortest side must be a positive number of pixels.",
      ),
    )
  } else {
    let minimum_height = shortest_side_px * 0.05
    if glyph_height_px + 1.0e-9 < minimum_height {
      issues.push(
        Issue::new(
          Severity::Error,
          clause,
          "Glyph height must be at least 5.00% of the shortest side; minimum is \{minimum_height}px.",
        ),
      )
    }
  }
  if kind is Video {
    if placement != "start" {
      issues.push(
        Issue::new(
          Severity::Error,
          clause,
          "A video label must appear on the starting frame (placement 'start').",
        ),
      )
    }
    match duration_s {
      None =>
        issues.push(
          Issue::new(
            Severity::Error,
            clause,
            "Video duration is required and must be at least 2.0 seconds.",
          ),
        )
      Some(duration) =>
        if !(duration >= 2.0) {
          issues.push(
            Issue::new(
              Severity::Error,
              clause,
              "Video duration must be at least 2.0 seconds.",
            ),
          )
        }
    }
  }
  issues
}

///|
/// Checks the spoken AIGC disclosure text and speech rate against GB
/// 45438-2025 section 5.3. The inclusive permitted rate is 120-160 characters
/// per minute.
pub fn check_audio_label(
  text : String,
  speech_rate_chars_per_min : Double,
) -> Array[Issue] {
  let issues : Array[Issue] = []
  let clause = "GB 45438-2025 5.3"
  append_text_element_issues(issues, text, clause)
  if !(speech_rate_chars_per_min >= 120.0 && speech_rate_chars_per_min <= 160.0) {
    issues.push(
      Issue::new(
        Severity::Error,
        clause,
        "Speech rate must be between 120 and 160 characters per minute, inclusive.",
      ),
    )
  }
  issues
}

///|
/// Returns the prescribed short-long-short-short AIGC audio prompt rhythm.
pub fn aigc_morse_rhythm() -> Array[MorsePulse] {
  [MorsePulse::Short, MorsePulse::Long, MorsePulse::Short, MorsePulse::Short]
}

///|
/// Encodes Morse pulses as dots and dashes without separators.
pub fn morse_rhythm_code(pulses : Array[MorsePulse]) -> String {
  let mut code = ""
  for pulse in pulses {
    match pulse {
      MorsePulse::Short => code = code + "."
      MorsePulse::Long => code = code + "-"
    }
  }
  code
}

///|
/// Describes the meaning and sound pattern of the AIGC audio prompt rhythm.
pub fn morse_rhythm_meaning() -> String {
  "短长短短 / AIGC 音频提示节奏（.-..）"
}
