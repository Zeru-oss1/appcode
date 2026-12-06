import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';
import '../../../../services/bank_filter_service.dart';
import '../../../models/entitlements.dart';
import '../../../services/app_session.dart';
import '../../../services/entitlements_service.dart';
import '../bank_permission_tile.dart';

class BankChipsSection extends StatelessWidget {
  final bool isAmharic;
  final bool isPremium;
  final VoidCallback? onPremiumTap;
  final EntitlementsService? entitlementsService;
  final String? businessId;
  final Future<BankToggleStatus> Function(String bankId, bool enabled)?
      onToggleBank;

  const BankChipsSection({
    super.key,
    required this.isAmharic,
    required this.isPremium,
    this.onPremiumTap,
    this.entitlementsService,
    this.businessId,
    this.onToggleBank,
  });

  static String bankTurnedOffMessage(bool isAmharic) => isAmharic
      ? 'ይህ ባንክ ጠፍቷል — አዲስ ክፍያ አይነበብም፣ ለሰራተኛውም አይጋራም'
      : 'This bank is turned off — new payments will not be read or shared with employees';

  static String toggleFailedMessage(bool isAmharic) => isAmharic
      ? 'ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ'
      : 'Check your internet connection and try again';

  static String allBanksOffNotice(bool isAmharic) => isAmharic
      ? 'ሁሉም ባንኮች ጠፍተዋል — አዲስ ክፍያ አይነበብም፣ ለሰራተኛውም አይጋራም'
      : 'All banks are turned off — new payments will not be read or shared with employees';

  EmployeePlanView _resolvePlanView(
    EntitlementsService service,
    String bid,
  ) {
    return service.resolveOwnerPlanView(
      uid: AppSession.authUid,
      businessId: bid,
      fallbackIsPremium: isPremium,
      isInjectedTestService: entitlementsService != null,
    );
  }

  void _showSnackBar(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    try {
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;
      messenger.clearSnackBars();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? AppColors.error : AppColors.black,
          duration: const Duration(seconds: 3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            message,
            style: const TextStyle(color: AppColors.white),
          ),
        ),
      );
    } catch (e) {
      debugPrint('[BankChipsSection] snackbar failed: ${e.runtimeType}');
    }
  }

  Future<void> _handleToggle(
    BuildContext context,
    EntitlementsService service,
    String bid,
    String bankId,
    bool enabled,
  ) async {
    final status = onToggleBank != null
        ? await onToggleBank!(bankId, enabled)
        : await service.setBankEnabled(
            businessId: bid,
            bankId: bankId,
            enabled: enabled,
          );
    if (!context.mounted) return;
    if (status == BankToggleStatus.ok) {
      if (!enabled) {
        _showSnackBar(context, bankTurnedOffMessage(isAmharic));
      }
      return;
    }
    if (status == BankToggleStatus.notAllowedByPlan) {
      onPremiumTap?.call();
      return;
    }
    if (status == BankToggleStatus.busy) return;
    _showSnackBar(context, toggleFailedMessage(isAmharic), isError: true);
  }

  @override
  Widget build(BuildContext context) {
    final entitlementsSvc = entitlementsService ?? EntitlementsService();
    final bid = (businessId ?? AppSession.businessId).trim();
    final banks = BankFilterService().banks;

    return StreamBuilder<Entitlements>(
      stream: entitlementsSvc.stream,
      initialData: _resolvePlanView(entitlementsSvc, bid).plan,
      builder: (context, _) {
        final planView = _resolvePlanView(entitlementsSvc, bid);
        final entitlements = planView.plan;
        final effectivePremium = entitlements.isPremium;
        final showAllBanksOffBanner =
            planView.state != PlanDisplayState.checking &&
            entitlements.effectiveAllowedBanks.isEmpty;

        return ValueListenableBuilder<Set<String>>(
          valueListenable: entitlementsSvc.togglingBanksNotifier,
          builder: (context, togglingBanks, _) {
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.black.withValues(alpha: 0.04),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isAmharic ? 'የተገናኙ ባንኮች' : 'Connected Banks',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppColors.black,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isAmharic
                        ? 'የእነዚህ ባንኮች የክፍያ መልዕክት ለሰራተኛው ይተላለፋል'
                        : "These banks' payment messages will be forwarded to your employee",
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.greyDark,
                    ),
                  ),
                  if (showAllBanksOffBanner) ...[
                    const SizedBox(height: 10),
                    Container(
                      key: const ValueKey('all-banks-off-banner'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.orange.shade200),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.orange.shade700,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              allBanksOffNotice(isAmharic),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.orange.shade800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  ...List.generate(banks.length, (i) {
                    final bank = banks[i];
                    final key = bank['key'] as String;
                    final bankId = Entitlements.normalizeBankId(key);
                    final isFree =
                        bank['isFree'] == true || bank['free'] == true;
                    final amName = bank['am'] as String?;
                    final enName = bank['en'] as String?;
                    final isEnabled =
                        entitlements.isBankEffectivelyAllowed(bankId);
                    final isLoading = togglingBanks.contains(bankId);

                    return BankPermissionTile(
                      bankName: isAmharic ? (amName ?? key) : (enName ?? key),
                      amharicName: amName,
                      isFree: isFree,
                      isPremium: effectivePremium,
                      isEnabled: isEnabled,
                      isLoading: isLoading,
                      isAmharic: isAmharic,
                      onChanged: (v) => _handleToggle(
                        context,
                        entitlementsSvc,
                        bid,
                        bankId,
                        v,
                      ),
                      onLockedTap: onPremiumTap,
                    );
                  }),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
