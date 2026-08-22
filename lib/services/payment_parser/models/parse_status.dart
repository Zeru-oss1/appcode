/// Parse status for payment notification parsing
/// 
/// Rule 4: Explicit status instead of returning null
enum ParseStatus {
  /// Successfully parsed all required fields
  parsed,

  /// Provider ID not supported (e.g., "boabank", "awashbank")
  unsupportedProvider,

  /// Amount could not be extracted or is invalid
  invalidAmount,

  /// Reference ID missing (weak composite fallback used)
  missingReference,

  /// General parsing failure (malformed text, unexpected format)
  parsingFailed,
}
