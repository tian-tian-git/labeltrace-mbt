///|
test "ordinary Chinese text label at start is valid" {
  assert_eq(check_text_label("人工智能生成内容", "start").length(), 0)
}

///|
test "ordinary AI synthesis text label at end is valid" {
  assert_eq(check_text_label("本内容由AI合成", "end").length(), 0)
}

///|
test "ordinary text label requires an AI element" {
  let issues = check_text_label("生成内容", "start")
  assert_eq(issues.length(), 1)
  assert_eq(issues[0].clause, "GB 45438-2025 5.1")
  assert_true(issues[0].severity is Severity::Error)
}

///|
test "ordinary text label requires a generation element" {
  let issues = check_text_label("人工智能内容", "start")
  assert_eq(issues.length(), 1)
  assert_true(issues[0].message.contains("生成"))
}

///|
test "ordinary text label rejects middle placement" {
  let issues = check_text_label("AI生成", "middle")
  assert_eq(issues.length(), 1)
  assert_true(issues[0].message.contains("start or end"))
}

///|
test "text label rejects an unknown placement" {
  let issues = check_text_label("AI生成", "center")
  assert_eq(issues.length(), 1)
  assert_true(issues[0].message.contains("start, end, middle"))
}

///|
test "corner label accepts AI at every declared placement" {
  assert_eq(
    check_text_label("AIGC", "start", kind=TextLabelKind::Corner).length(),
    0,
  )
  assert_eq(
    check_text_label("AIGC", "middle", kind=TextLabelKind::Corner).length(),
    0,
  )
  assert_eq(
    check_text_label("AIGC", "end", kind=TextLabelKind::Corner).length(),
    0,
  )
}

///|
test "corner label requires AI" {
  let issues = check_text_label(
    "人工智能",
    "start",
    kind=TextLabelKind::Corner,
  )
  assert_eq(issues.length(), 1)
  assert_true(issues[0].message.contains("AI"))
}

///|
test "corner label rejects an unknown placement" {
  let issues = check_text_label("AI", "bottom", kind=TextLabelKind::Corner)
  assert_eq(issues.length(), 1)
  assert_eq(issues[0].clause, "GB 45438-2025 5.1")
}

///|
test "image glyph height 54 passes for shortest side 1080" {
  let issues = check_visual_label(
    "AI生成",
    "corner",
    54.0,
    1080.0,
    None,
    VisualKind::Image,
  )
  assert_eq(issues.length(), 0)
}

///|
test "image glyph height 53.99 is rejected" {
  let issues = check_visual_label(
    "AI生成",
    "corner",
    53.99,
    1080.0,
    None,
    VisualKind::Image,
  )
  assert_eq(issues.length(), 1)
  assert_true(issues[0].message.contains("5.00%"))
  assert_true(issues[0].message.contains("54px"))
}

///|
test "glyph height tolerance accepts a tiny floating point deficit" {
  let issues = check_visual_label(
    "AI合成",
    "edge",
    53.9999999995,
    1080.0,
    None,
    VisualKind::Image,
  )
  assert_eq(issues.length(), 0)
}

///|
test "visual label rejects an invalid edge or corner" {
  let issues = check_visual_label(
    "AI生成",
    "center",
    54.0,
    1080.0,
    None,
    VisualKind::Image,
  )
  assert_eq(issues.length(), 1)
  assert_true(issues[0].message.contains("edge"))
}

///|
test "visual label rejects zero glyph height" {
  let issues = check_visual_label(
    "AI生成",
    "edge",
    0.0,
    1080.0,
    None,
    VisualKind::Image,
  )
  assert_eq(issues.length(), 2)
  assert_true(issues[0].message.contains("positive"))
}

///|
test "visual label rejects a negative shortest side" {
  let issues = check_visual_label(
    "AI生成",
    "edge",
    54.0,
    -1080.0,
    None,
    VisualKind::Image,
  )
  assert_eq(issues.length(), 1)
  assert_true(issues[0].message.contains("Shortest side"))
}

///|
test "visual label reports both missing text elements" {
  let issues = check_visual_label(
    "普通内容",
    "edge",
    54.0,
    1080.0,
    None,
    VisualKind::Image,
  )
  assert_eq(issues.length(), 2)
  assert_eq(issues[0].clause, "GB 45438-2025 5.2")
  assert_eq(issues[1].clause, "GB 45438-2025 5.2")
}

///|
test "video requires a duration" {
  let issues = check_visual_label(
    "人工智能生成",
    "edge",
    54.0,
    1080.0,
    None,
    VisualKind::Video,
  )
  assert_eq(issues.length(), 1)
  assert_true(issues[0].message.contains("duration is required"))
}

///|
test "video duration 1.99 seconds is rejected" {
  let issues = check_visual_label(
    "人工智能生成",
    "edge",
    54.0,
    1080.0,
    Some(1.99),
    VisualKind::Video,
  )
  assert_eq(issues.length(), 1)
  assert_true(issues[0].message.contains("at least 2.0"))
}

///|
test "video duration 2.00 seconds passes" {
  let issues = check_visual_label(
    "人工智能生成",
    "corner",
    54.0,
    1080.0,
    Some(2.0),
    VisualKind::Video,
  )
  assert_eq(issues.length(), 0)
}

///|
test "video label must use the starting frame" {
  let issues = check_visual_label(
    "AI合成",
    "corner",
    54.0,
    1080.0,
    Some(2.0),
    VisualKind::Video,
    placement="end",
  )
  assert_eq(issues.length(), 1)
  assert_true(issues[0].message.contains("starting frame"))
}

///|
test "virtual scene accepts valid text and geometry without duration" {
  let issues = check_visual_label(
    "人工智能合成",
    "edge",
    50.0,
    1000.0,
    None,
    VisualKind::VirtualScene,
  )
  assert_eq(issues.length(), 0)
}

///|
test "audio Chinese label passes at 120 characters per minute" {
  assert_eq(check_audio_label("人工智能生成", 120.0).length(), 0)
}

///|
test "audio AI label passes at 160 characters per minute" {
  assert_eq(check_audio_label("AI合成", 160.0).length(), 0)
}

///|
test "audio rate below 120 is rejected" {
  let issues = check_audio_label("AI生成", 119.99)
  assert_eq(issues.length(), 1)
  assert_true(issues[0].message.contains("120 and 160"))
}

///|
test "audio rate above 160 is rejected" {
  let issues = check_audio_label("AI生成", 160.01)
  assert_eq(issues.length(), 1)
  assert_eq(issues[0].clause, "GB 45438-2025 5.3")
}

///|
test "audio label reports missing AI and generation elements" {
  let issues = check_audio_label("普通语音", 140.0)
  assert_eq(issues.length(), 2)
  assert_true(issues[0].severity is Severity::Error)
  assert_true(issues[1].severity is Severity::Error)
}

///|
test "AIGC Morse rhythm is short long short short" {
  assert_true(
    aigc_morse_rhythm() ==
    [MorsePulse::Short, MorsePulse::Long, MorsePulse::Short, MorsePulse::Short],
  )
}

///|
test "AIGC Morse rhythm encodes to dot dash dot dot" {
  assert_eq(morse_rhythm_code(aigc_morse_rhythm()), ".-..")
}

///|
test "Morse encoder handles another pulse sequence" {
  assert_eq(
    morse_rhythm_code([MorsePulse::Long, MorsePulse::Short, MorsePulse::Long]),
    "-.-",
  )
}

///|
test "Morse rhythm meaning identifies AIGC and the Chinese pattern" {
  let meaning = morse_rhythm_meaning()
  assert_true(meaning.contains("短长短短"))
  assert_true(meaning.contains("AIGC 音频提示节奏"))
}
