// O104 part A (owner 2026-11-27, updated to popup 2026-11-28): the owner's
// phone time must be "Automatic". While it is not, this popup dialog appears
// above every owner screen. Payment capture keeps running in the background
// (Rule 6): this dialog only reads one phone setting; it never stops the
// listener, worker or matcher.
import 'package:flutter/material.dart';

import '../../core/core/app_colors.dart';
import '../../services/owner_local_ledger_service.dart';

typedef ClockTrustCheck = Future<bool> Function();
typedef OpenDateSettings = Future<bool> Function();

/// Opens [AutoTimeGatePage] as a blocking popup dialog above every route when
/// the phone time is not trusted. One popup at a time; never throws.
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
      await showDialog<void>(
        context: context,
        useRootNavigator: true,
        barrierDismissible: false,
        barrierColor: Colors.black.withValues(alpha: 0.54),
        builder: (_) => AutoTimeGatePage(
          isAmharic: isAmharic,
          isTrusted: check,
          openSettings: openSettings ?? OwnerLocalLedgerService.openDateSettings,
          onClosed: () => _release(token),
        ),
      );
    } catch (e) {
      debugPrint('[PhoneClockGate] dialog failed: ${e.runtimeType}');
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
    // A navigator torn down with the dialog on it (e.g. sign-out) never
    // completes showDialog; the next check must still be able to open it.
    widget.onClosed?.call();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the phone settings: the popup closes by itself once fixed.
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
      trusted = false; // fail closed: the popup stays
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
      child: Dialog(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 4,
                  color: AppColors.blue,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color: AppColors.blue.withValues(alpha: 0.08),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color: AppColors.blue.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.schedule_rounded,
                              size: 28,
                              color: AppColors.blue,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        am
                            ? 'የስልክዎ ሰዓት Automatic መሆን አለበት'
                            : 'Your phone time must be Automatic',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 18.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.black,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        am
                            ? 'PayBirr ክፍያዎችን እንዲያረጋግጥ የስልክዎን ሰዓት ኔትወርክ አብርተው Automatic ያድርጉት።'
                            : 'Turn on your network and set your phone time to Automatic so PayBirr can verify payments.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.greyDark,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.greyBackground,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.greyLight),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: AppColors.blue.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.settings_outlined,
                                size: 19,
                                color: AppColors.blue,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                am
                                    ? 'ቅንብር → ቀን እና ሰዓት → «Automatic date & time» ያብሩ።'
                                    : 'Settings → Date & time → turn on «Automatic date & time».',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.black,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: _openSettings,
                          icon: const Icon(Icons.open_in_new_rounded, size: 18),
                          label: Text(
                            am ? 'ወደ ቅንብር ሂድ' : 'Go to Settings',
                            style: const TextStyle(
                              fontSize: 15,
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
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 46,
                        child: OutlinedButton(
                          onPressed: _checking ? null : _recheck,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.blue,
                            side: BorderSide(
                              color: AppColors.blue.withValues(alpha: 0.4),
                              width: 1.2,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _checking
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: AppColors.blue,
                                  ),
                                )
                              : Text(
                                  am ? 'እንደገና ፈትሽ' : 'Check again',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
