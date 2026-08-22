/// Type of reference ID extracted from notification
/// 
/// CRITICAL: Strong vs Fallback distinction is architectural
enum ReferenceType {
  /// Strong provider reference (e.g., "TXN123456", "REF789")
  /// - Came from bank/provider notification
  /// - Can be used for deduplication
  /// - Guaranteed unique by provider
  strong,

  /// Fallback identity fingerprint
  /// - Generated from notification fields (amount, sender, balance)
  /// - NOT a true transaction reference
  /// - NOT guaranteed 100% unique
  /// - Used when strong reference is missing
  fallback,

  /// No reference available (parsing failed)
  missing,
}
