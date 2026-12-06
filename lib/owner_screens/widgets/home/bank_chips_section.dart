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

  Entitlements _resolveEntitlements(
    EntitlementsService service,
    String bid,
  ) {
    if (bid.isNotEmpty && service.isConfirmedFor(bid)) {
      return service.currentForBusiness(bid);
    }
    if (entitlementsService != null) {
      return bid.isNotEmpty ? service.currentForBusiness(bid) : service.current;
    }
    final current = service.current;
    if (isPremium && !current.isPremium) {
      return Entitlements.premium(disabledBanks: current.disabledBanks);
    }
    return current;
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
      initialData: _resolveEntitlements(entitlementsSvc, bid),
      builder: (context, _) {
        final entitlements = _resolveEntitlements(entitlementsSvc, bid);
        final effectivePremium = entitlements.isPremium;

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
                  if (entitlements.effectiveAllowedBanks.isEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      key: const ValueKey('all-banks-off-banner'),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFCD34D)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: Color(0xFF92400E),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              allBanksOffNotice(isAmharic),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF92400E),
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
