// O104 part A (owner 2026-11-27, decision ሀ): the owner's phone time must be
// "Automatic". While it is not, this full page covers every owner screen.
// Payment capture keeps running in the background (Rule 6): this page only
// reads one phone setting; it never stops the listener, worker or matcher.
import 'package:flutter/material.dart';

import '../../core/core/app_colors.dart';
import '../../services/owner_local_ledger_service.dart';

typedef ClockTrustCheck = Future<bool> Function();
typedef OpenDateSettings = Future<bool> Function();

/// Opens [AutoTimeGatePage] above every route when the phone time is not
/// trusted. One page at a time; never throws.
class PhoneClockGate {
  PhoneClockGate._();

  static Object? _activeToken;
  static bool _checking = false;

  static bool get isOpen => _activeToken != null;

  static void _release(Object token) {
    if (identical(_activeToken, token)) {
      _activeToken = null;
    }
  }

  static Future<void> check(
    BuildContext context, {
    required bool isAmharic,
    ClockTrustCheck? isTrusted,
    OpenDateSettings? openSettings,
  }) async {
    if (_activeToken != null || _checking) return;
    _checking = true;
    final check = isTrusted ?? OwnerLocalLedgerService.isPhoneClockTrusted;
    final bool trusted;
    try {
      trusted = await check();
    } catch (e) {
      debugPrint('[PhoneClockGate] check failed: ${e.runtimeType}');
      return;
    } finally {
      _checking = false;
    }
    if (trusted || _activeToken != null || !context.mounted) return;
    final token = Object();
    _activeToken = token;
    try {
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => AutoTimeGatePage(
            isAmharic: isAmharic,
            isTrusted: check,
            openSettings: openSettings ?? OwnerLocalLedgerService.openDateSettings,
            onClosed: () => _release(token),
          ),
        ),
      );
    } catch (e) {
      debugPrint('[PhoneClockGate] push failed: ${e.runtimeType}');
    } finally {
      _release(token);
    }
  }
}

class AutoTimeGatePage extends StatefulWidget {
  final bool isAmharic;
  final ClockTrustCheck isTrusted;
  final OpenDateSettings openSettings;
  final VoidCallback? onClosed;

  const AutoTimeGatePage({
    super.key,
    required this.isAmharic,
    required this.isTrusted,
    required this.openSettings,
    this.onClosed,
  });

  @override
  State<AutoTimeGatePage> createState() => _AutoTimeGatePageState();
}

class _AutoTimeGatePageState extends State<AutoTimeGatePage>
    with WidgetsBindingObserver {
  bool _checking = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // A navigator torn down with the page on it (e.g. sign-out) never completes
    // the push; the next check must still be able to open the page.
    widget.onClosed?.call();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the phone settings: the page closes by itself once fixed.
    if (state == AppLifecycleState.resumed) _recheck();
  }

  Future<void> _recheck() async {
    if (_checking || _closing) return;
    setState(() => _checking = true);
    bool trusted = false;
    try {
      trusted = await widget.isTrusted();
    } catch (e) {
      debugPrint('[AutoTimeGatePage] recheck failed: ${e.runtimeType}');
      trusted = false; // fail closed: the page stays
    }
    if (!mounted) return;
    if (trusted) {
      _closing = true;
      Navigator.of(context).pop();
      return;
    }
    setState(() => _checking = false);
  }

  Future<void> _openSettings() async {
    try {
      await widget.openSettings();
    } catch (e) {
      debugPrint('[AutoTimeGatePage] open settings failed: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool am = widget.isAmharic;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.greyBackground,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 48).clamp(0.0, double.infinity),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          color: AppColors.blue.withValues(alpha: 0.08),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.schedule_rounded,
                          size: 44,
                          color: AppColors.blue,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      am
                          ? 'የስልክዎ ሰዓት Automatic መሆን አለበት'
                          : 'Your phone time must be Automatic',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        color: AppColors.black,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      am
                          ? 'PayBirr ክፍያዎችን በትክክል ለማረጋገጥ የስልኩ ሰዓት ከኔትወርክ መወሰድ አለበት።'
                          : 'To verify payments correctly, PayBirr needs the phone time to come from the network.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14.5,
                        color: AppColors.greyDark,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.greyLight),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.settings_outlined,
                            size: 22,
                            color: AppColors.blue,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              am
                                  ? 'ቅንብር → ቀን እና ሰዓት → «Automatic date & time» ያብሩ።'
                                  : 'Settings → Date & time → turn on «Automatic date & time».',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.black,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: AppColors.success,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            am
                                ? 'ክፍያዎችን ከበስተጀርባ መቀበል አይቆምም።'
                                : 'Receiving payments in the background does not stop.',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.greyDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 32),
                    SizedBox(
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: _openSettings,
                        icon: const Icon(Icons.open_in_new_rounded, size: 20),
                        label: Text(
                          am ? 'ወደ ቅንብር ሂድ' : 'Go to Settings',
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.blue,
                          foregroundColor: AppColors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 52,
                      child: OutlinedButton(
                        onPressed: _checking ? null : _recheck,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.blue,
                          side: const BorderSide(color: AppColors.blue, width: 1.2),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: _checking
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: AppColors.blue,
                                ),
                              )
                            : Text(
                                am ? 'እንደገና ፈትሽ' : 'Check again',
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
