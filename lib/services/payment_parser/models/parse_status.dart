/// Parse status for payment notification parsing
///
/// Rule 4: Explicit status instead of returning null
///
/// ⚠️ Note: Some enum values are defined but not yet used in V1:
/// - `unsupportedProvider`: Reserved for future banks (BOA, Awash, Dashen)
/// - `missingReference`: Reserved for weak fallback ID tracking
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

  /// Notification is a valid transaction message but represents money
  /// LEAVING the account (e.g. "You have transferred...", "ላከ")
  /// instead of money RECEIVED. Must NEVER be recorded as revenue.
  notIncomingPayment,
}
