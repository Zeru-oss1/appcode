import 'dart:async';

import '../models/entitlements.dart';

/// Centralized bank filter service — single source of truth for all bank
/// filtering across the app (Home chips, More settings, Payment Messages).
///
/// Usage:
/// ```dart
/// final service = BankFilterService();
/// service.setBankEnabled('Telebirr', true);
/// StreamBuilder(
///   stream: service.banksStream,
///   builder: (context, snapshot) {
///     final banks = snapshot.data ?? service.banks;
///     // ... build UI
///   }
/// )
/// ```
class BankFilterService {
  static final BankFilterService _instance = BankFilterService._internal();
  factory BankFilterService() => _instance;
  BankFilterService._internal();

  // ── Bank Data ────────────────────────────────────────────────────────────
  // Single source of truth for all bank filtering.
  // key: English name (stored/used for logic)
  // am: Amharic display name
  // en: English display name
  // free: whether accessible to free users
  // enabled: current filter state
  final List<Map<String, dynamic>> _banks = [
    {
      'key': 'Telebirr',
      'am': 'ቴሌብር',
      'en': 'Telebirr',
      'free': true,
      'enabled': true,
    },
    {
      'key': 'CBE',
      'am': 'ሲቢኢ (ንግድ ባንክ)',
      'en': 'CBE',
      'free': true,
      'enabled': true,
    },
    {
      'key': 'Awash',
      'am': 'አዋሽ ባንክ',
      'en': 'Awash Bank',
      'free': false,
      'enabled': false,
    },
    {
      'key': 'Abyssinia',
      'am': 'አቢሲኒያ ባንክ',
      'en': 'Abyssinia Bank',
      'free': false,
      'enabled': false,
    },
  ];

  final _banksController =
      StreamController<List<Map<String, dynamic>>>.broadcast();

  /// Stream of bank filter changes — emit whenever any bank state changes.
  Stream<List<Map<String, dynamic>>> get banksStream => _banksController.stream;

  /// Current bank list — always returns the same List instance (do NOT copy).
  List<Map<String, dynamic>> get banks => _banks;

  /// Get display name for a bank key in the specified language.
  String displayName(String key, bool isAmharic) {
    final bank = _banks.firstWhere(
      (b) => b['key'] == key,
      orElse: () => {'am': key, 'en': key},
    );
    return isAmharic ? bank['am'] as String : bank['en'] as String;
  }

  /// Check if a bank is currently enabled.
  bool isBankEnabled(String key) {
    final bank = _banks.firstWhere(
      (b) => b['key'] == key,
      orElse: () => {'enabled': false},
    );
    return bank['enabled'] == true;
  }

  /// Check if a bank is free (accessible to non-premium users).
  bool isBankFree(String key) {
    final bank = _banks.firstWhere(
      (b) => b['key'] == key,
      orElse: () => {'free': false},
    );
    return bank['free'] == true;
  }

  /// Set a bank's enabled state and notify all listeners.
  /// ● Premium banks can only be enabled if user is premium
  /// ● Free banks can always be toggled
  void setBankEnabled(String key, bool enabled, {bool isPremium = false}) {
    final index = _banks.indexWhere((b) => b['key'] == key);
    if (index != -1) {
      final isFree = _banks[index]['free'] == true;

      // ── Premium banks require premium subscription ──
      if (!isFree && !isPremium && enabled) {
        // Silently ignore attempt to enable locked premium bank
        return;
      }

      _banks[index]['enabled'] = enabled;
      _banksController.add(_banks);
    }
  }

  /// Toggle a bank's enabled state.
  void toggleBank(String key, {bool isPremium = false}) {
    final index = _banks.indexWhere((b) => b['key'] == key);
    if (index != -1) {
      final currentEnabled = _banks[index]['enabled'] == true;
      setBankEnabled(key, !currentEnabled, isPremium: isPremium);
    }
  }

  /// Syncs the in-memory bank flags from server-confirmed [Entitlements] so
  /// legacy readers stay aligned without clobbering owner-disabled banks.
  void syncFromEntitlements(Entitlements entitlements) {
    bool changed = false;
    for (final bank in _banks) {
      final key = bank['key'] as String? ?? '';
      final nextEnabled = entitlements.isBankEffectivelyAllowed(key);
      if (bank['enabled'] != nextEnabled) {
        bank['enabled'] = nextEnabled;
        changed = true;
      }
    }
    if (changed && !_banksController.isClosed) {
      _banksController.add(_banks);
    }
  }

  /// Enable all premium banks when user upgrades to premium.
  /// Called by PaymentLimitService when premium state changes.
  void unlockPremiumBanks() {
    for (var bank in _banks) {
      if (bank['free'] != true) {
        bank['enabled'] = true;
      }
    }
    _banksController.add(_banks);
  }

  /// Disable all premium banks when user downgrades from premium.
  void lockPremiumBanks() {
    for (var bank in _banks) {
      if (bank['free'] != true) {
        bank['enabled'] = false;
      }
    }
    _banksController.add(_banks);
  }

  /// Reset all banks to their default state (free banks enabled, premium disabled).
  void reset() {
    for (var bank in _banks) {
      bank['enabled'] = bank['free'] == true;
    }
    _banksController.add(_banks);
  }

  /// Dispose the stream controller when no longer needed.
  void dispose() {
    _banksController.close();
  }
}
