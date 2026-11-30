// O97 (owner 2026-11-29): Force update blocks the whole app like Maintenance
// (Back does nothing, only "Update" / "Try again"); Soft update is a small
// "new version" notice with "Update" / "Not now" (hidden 24 h). UI only — the
// owner phone keeps capturing payments in the background (Rule 6).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/core/app_colors.dart';
import '../services/app_session.dart';
import '../services/app_update_service.dart';

typedef AppUpdateLinkOpener = Future<bool> Function(Uri uri);

Future<bool> _defaultOpener(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

class AppUpdateGate extends StatefulWidget {
  final Widget child;
  final AppUpdateService? service;
  final bool? isAmharicOverride;
  final bool? showOwnerLineOverride;
  final AppUpdateLinkOpener? openLink;

  const AppUpdateGate({
    super.key,
    required this.child,
    this.service,
    this.isAmharicOverride,
    this.showOwnerLineOverride,
    this.openLink,
  });

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate>
    with WidgetsBindingObserver {
  late final AppUpdateService _service;
  bool _retrying = false;
  bool _linkFailed = false;
  bool _wasBlocked = false;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? AppUpdateService.instance;
    _service.addListener(_onServiceChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _service.removeListener(_onServiceChanged);
    _updateFocus.dispose();
    super.dispose();
  }

  void _onServiceChanged() {
    if (!mounted) return;
    // A dialog can be pushed while the tree is building; rebuild after it.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
      return;
    }
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_service.isForceBlocked) {
      // Local read of values the listener may have delivered in the background.
      unawaited(_service.checkCurrent());
    }
    // W1: the 24 h "Later" window may have ended while the app was in the background.
    if (mounted) setState(() {});
  }

  /// B3: when Force starts, close the keyboard and drop focus from the screen
  /// underneath (its state is kept); the Update button then takes focus.
  void _releaseFocusBehindForce() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_service.isForceBlocked) return;
      FocusManager.instance.primaryFocus?.unfocus();
      _updateFocus.requestFocus();
    });
  }

  final FocusNode _updateFocus = FocusNode(debugLabel: 'O97 Update');

  String _customMessage() {
    final c = _service.config;
    return _am ? c.messageAm : c.messageEn;
  }

  bool get _am => widget.isAmharicOverride ?? (AppSession.language == 'አማርኛ');

  Future<void> _openUpdate() async {
    final uri = _service.updateUri;
    var opened = false;
    if (uri != null) {
      try {
        opened = await (widget.openLink ?? _defaultOpener)(uri);
      } catch (e) {
        debugPrint('[AppUpdateGate] open link failed: ${e.runtimeType}');
      }
    }
    if (!mounted) return;
    setState(() => _linkFailed = !opened);
  }

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      await _service.refresh();
    } catch (e) {
      debugPrint('[AppUpdateGate] retry failed: ${e.runtimeType}');
    }
    if (!mounted) return;
    setState(() => _retrying = false);
  }

  @override
  Widget build(BuildContext context) {
    final bool blocked = _service.isForceBlocked;
    // B2: until the first local read finishes, the screen takes no touches,
    // so a cached Force blocks from the very first tap (no visible overlay).
    final bool waitingFirstRead = !_service.isReady;
    final bool soft = !blocked && !waitingFirstRead && _service.showSoftNotice;
    if (blocked && !_wasBlocked) _releaseFocusBehindForce();
    _wasBlocked = blocked;
    // Constant Stack shape so toggling never drops the child's screen state.
    return Stack(
      children: [
        ExcludeFocus(
          excluding: blocked,
          child: ExcludeSemantics(
            excluding: blocked,
            child: AbsorbPointer(
              absorbing: blocked || waitingFirstRead,
              child: widget.child,
            ),
          ),
        ),
        if (soft)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(top: false, child: _softNotice()),
          ),
        if (blocked)
          Positioned.fill(
            child: PopScope(canPop: false, child: _forceScreen()),
          ),
      ],
    );
  }

  Widget _softNotice() {
    final custom = _customMessage();
    final body = custom.isNotEmpty
        ? custom
        : (_am ? 'አዲስ ስሪት አለ' : 'A new version is available.');
    return Material(
      color: AppColors.white,
      elevation: 2,
      shadowColor: Colors.black.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.system_update_alt_rounded,
                    color: AppColors.blue, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    body,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.black,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
            if (_linkFailed) _linkError(),
            const SizedBox(height: 12),
            // O97 (owner phone test): same filled «አዘምን» as the Force screen,
            // on top; «ለጊዜው ተወው» below it.
            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                onPressed: _openUpdate,
                icon: const Icon(Icons.download_rounded, size: 19),
                label: Text(
                  _am ? 'አዘምን' : 'Update',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: _updateButtonStyle,
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 44,
              child: TextButton(
                onPressed: () => unawaited(_service.snoozeSoft()),
                child: Text(
                  _am ? 'ለጊዜው ተወው' : 'Not now',
                  style: const TextStyle(color: AppColors.greyDark),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The one filled blue «አዘምን» style, shared by the Force screen and the
  /// Soft notice so both buttons look the same.
  static final ButtonStyle _updateButtonStyle = ElevatedButton.styleFrom(
    backgroundColor: AppColors.blue,
    foregroundColor: AppColors.white,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    ),
  );

  Widget _linkError() => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          _am
              ? 'ሊንኩን መክፈት አልተቻለም። እባክዎ እንደገና ይሞክሩ።'
              : 'Could not open the link. Please try again.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12.5, color: AppColors.error),
        ),
      );

  Widget _forceScreen() {
    final custom = _customMessage();
    final body = custom.isNotEmpty
        ? custom
        : (_am ? 'ለመቀጠል እባክዎ አፑን ያዘምኑ' : 'Please update the app to continue.');
    final showOwnerLine = widget.showOwnerLineOverride ??
        (AppSession.role == 'owner' && !AppSession.signedOutOnDevice);
    return Material(
      color: Colors.black.withValues(alpha: 0.56),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(24),
                ),
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(height: 4, color: AppColors.blue),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: Container(
                                width: 60,
                                height: 60,
                                decoration: BoxDecoration(
                                  color: AppColors.blue.withValues(alpha: 0.1),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.system_update_rounded,
                                  size: 30,
                                  color: AppColors.blue,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _am ? 'አፑን ማዘመን ያስፈልጋል' : 'Update required',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 18.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.black,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              body,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppColors.greyDark,
                                height: 1.5,
                              ),
                            ),
                            if (showOwnerLine) ...[
                              const SizedBox(height: 10),
                              Text(
                                _am
                                    ? 'አይጨነቁ፤ ክፍያዎች በስልክዎ ላይ መመዝገባቸውን ይቀጥላሉ።'
                                    : 'Don’t worry — payments keep being recorded on your phone.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.success,
                                  height: 1.4,
                                ),
                              ),
                            ],
                            if (_linkFailed) _linkError(),
                            const SizedBox(height: 22),
                            SizedBox(
                              height: 48,
                              child: ElevatedButton.icon(
                                focusNode: _updateFocus,
                                autofocus: true,
                                onPressed: _openUpdate,
                                icon: const Icon(Icons.download_rounded, size: 19),
                                label: Text(
                                  _am ? 'አዘምን' : 'Update',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                style: _updateButtonStyle,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 44,
                              child: TextButton(
                                onPressed: _retrying ? null : _retry,
                                child: _retrying
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: AppColors.blue,
                                        ),
                                      )
                                    : Text(
                                        _am ? 'እንደገና ሞክር' : 'Try again',
                                        style: const TextStyle(
                                          color: AppColors.blue,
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
          ),
        ),
      ),
    );
  }
}
