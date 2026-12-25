///|
/// Default maximum decompressed zlib output in bytes (16 MiB).
pub let default_max_inflate_output : Int32 = 16777216

///|
/// Default maximum XMP input length in UTF-16 code units (8 MiB).
pub let default_max_xmp_input_chars : Int32 = 8388608

///|
/// Default maximum number of TC260 AIGC values per XMP packet.
pub let default_max_xmp_values : Int32 = 1024

///|
/// Default maximum XMP XML tag nesting depth and failed-AIGC-close budget.
pub let default_max_xmp_depth : Int32 = 64

///|
/// Default maximum container chunks, JPEG segments, or GIF blocks scanned.
pub let default_max_container_items : Int32 = 65536

///|
/// Configurable parser resource limits for bounded inspection.
///
/// Defaults are safe for metadata workloads. Exceeding a limit yields a
/// structured `Err` or an `Error` `Issue` in the report, never a panic loop.
#derive(Eq)
pub(all) struct ResourceLimits {
  /// Maximum zlib decompressed output bytes.
  max_inflate_output : Int32
  /// Maximum XMP XML length in UTF-16 code units.
  max_xmp_input_chars : Int32
  /// Maximum AIGC values extracted from one XMP packet.
  max_xmp_values : Int32
  /// Maximum XMP open-tag nesting depth (also bounds unclosed AIGC nesting).
  max_xmp_depth : Int32
  /// Maximum container chunks/segments/blocks budget; TIFF IFD budget is
  /// `min(max_container_items, 4096)` due to TIFF's own traversal cap.
  max_container_items : Int32
  /// Maximum container/IFD traversal depth budget; TIFF SubIFD depth is
  /// `min(max_container_depth, 16)` due to TIFF's own depth cap.
  max_container_depth : Int32
}

///|
/// Constructs resource limits; omitted fields use the safe defaults.
pub fn ResourceLimits::new(
  max_inflate_output~ : Int32 = 16777216,
  max_xmp_input_chars~ : Int32 = 8388608,
  max_xmp_values~ : Int32 = 1024,
  max_xmp_depth~ : Int32 = 64,
  max_container_items~ : Int32 = 65536,
  max_container_depth~ : Int32 = 64,
) -> ResourceLimits {
  {
    max_inflate_output,
    max_xmp_input_chars,
    max_xmp_values,
    max_xmp_depth,
    max_container_items,
    max_container_depth,
  }
}

///|
/// Returns the default safe resource limits.
pub fn ResourceLimits::default() -> ResourceLimits {
  ResourceLimits::new()
}

///|
/// Checks that all configured limits are non-negative.
pub fn ResourceLimits::validate(self : ResourceLimits) -> Result[Unit, String] {
  let entries = [
    ("max_inflate_output", self.max_inflate_output),
    ("max_xmp_input_chars", self.max_xmp_input_chars),
    ("max_xmp_values", self.max_xmp_values),
    ("max_xmp_depth", self.max_xmp_depth),
    ("max_container_items", self.max_container_items),
    ("max_container_depth", self.max_container_depth),
  ]
  for entry in entries {
    if entry.1 < 0 {
      return Err(
        "Resource limit " +
        entry.0 +
        " must be non-negative, got " +
        entry.1.to_string() +
        ".",
      )
    }
  }
  Ok(())
}

///|
fn min_int32(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}
