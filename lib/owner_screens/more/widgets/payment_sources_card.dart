import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';
import '../../../models/entitlements.dart';
import '../../../services/app_session.dart';
import '../../../services/bank_filter_service.dart';
import '../../../services/entitlements_service.dart';
import 'settings_tile.dart';
import '../../widgets/home/bank_chips_section.dart';
import '../../widgets/premium/upgrade_bottom_sheet.dart';

class PaymentSourcesCard extends StatelessWidget {
  final bool isAmharic;
  final bool isPremium;
  final VoidCallback? onGoToPremium;
  final EntitlementsService? entitlementsService;
  final String? businessId;
  final Future<BankToggleStatus> Function(String bankId, bool enabled)?
      onToggleBank;

  const PaymentSourcesCard({
    super.key,
    required this.isAmharic,
    required this.isPremium,
    this.onGoToPremium,
    this.entitlementsService,
    this.businessId,
    this.onToggleBank,
  });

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

  void _openSourcesSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _BankSourcesSheet(
        isAmharic: isAmharic,
        isPremium: isPremium,
        onGoToPremium: onGoToPremium,
        entitlementsService: entitlementsService,
        businessId: businessId,
        onToggleBank: onToggleBank,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entitlementsSvc = entitlementsService ?? EntitlementsService();
    final bid = (businessId ?? AppSession.businessId).trim();

    return StreamBuilder<Entitlements>(
      stream: entitlementsSvc.stream,
      initialData: _resolveEntitlements(entitlementsSvc, bid),
      builder: (context, _) {
        final entitlements = _resolveEntitlements(entitlementsSvc, bid);
        final activeCount = entitlements.effectiveAllowedBanks.length;

        return MoreSectionCard(
          children: [
            SettingsTile(
              icon: Icons.account_balance_outlined,
              title: isAmharic ? 'የክፍያ መልዕክቶች ምንጮች' : 'Payment Message Sources',
              subtitle: isAmharic
                  ? '$activeCount ምንጮች ንቁ ናቸው'
                  : '$activeCount sources active',
              showDivider: false,
              onTap: () => _openSourcesSheet(context),
            ),
          ],
        );
      },
    );
  }
}

// ── Extracted sheet widget ───────────────────────────────────────────────────
class _BankSourcesSheet extends StatelessWidget {
  final bool isAmharic;
  final bool isPremium;
  final VoidCallback? onGoToPremium;
  final EntitlementsService? entitlementsService;
  final String? businessId;
  final Future<BankToggleStatus> Function(String bankId, bool enabled)?
      onToggleBank;

  const _BankSourcesSheet({
    required this.isAmharic,
    required this.isPremium,
    this.onGoToPremium,
    this.entitlementsService,
    this.businessId,
    this.onToggleBank,
  });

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
      debugPrint('[PaymentSourcesCard] snackbar failed: ${e.runtimeType}');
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
        _showSnackBar(
          context,
          BankChipsSection.bankTurnedOffMessage(isAmharic),
        );
      }
      return;
    }
    if (status == BankToggleStatus.notAllowedByPlan) {
      Navigator.pop(context);
      if (onGoToPremium != null) {
        onGoToPremium!();
      } else {
        showUpgradeBottomSheet(
          context: context,
          isAmharic: isAmharic,
          onSeePlans: () {},
        );
      }
      return;
    }
    if (status == BankToggleStatus.busy) return;
    _showSnackBar(
      context,
      BankChipsSection.toggleFailedMessage(isAmharic),
      isError: true,
    );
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

        return ValueListenableBuilder<Set<String>>(
          valueListenable: entitlementsSvc.togglingBanksNotifier,
          builder: (context, togglingBanks, _) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Handle bar
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.greyLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  Text(
                    isAmharic ? 'የክፍያ መልዕክቶች ምንጮች' : 'Payment Message Sources',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isAmharic
                        ? 'የትኞቹ ባንኮች መልዕክት እንዲልኩልዎት ይምረጡ'
                        : 'Choose which banks can send you messages',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.greyDark,
                    ),
                  ),
                  const SizedBox(height: 12),

                  ...List.generate(banks.length, (i) {
                    final b = banks[i];
                    final key = b['key'] as String;
                    final bankId = Entitlements.normalizeBankId(key);
                    final isFree = b['free'] == true;
                    final locked = !entitlements.isBankAllowed(bankId);
                    final isEnabled =
                        entitlements.isBankEffectivelyAllowed(bankId);
                    final isLoading = togglingBanks.contains(bankId);
                    final displayName = isAmharic
                        ? b['am'] as String
                        : b['en'] as String;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      decoration: BoxDecoration(
                        color: locked
                            ? AppColors.greyBackground
                            : AppColors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.greyLight),
                      ),
                      child: locked
                          // ── Locked tile ──────────────────────────────────
                          ? ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              title: Text(
                                displayName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                  color: AppColors.greyMedium,
                                ),
                              ),
                              subtitle: Text(
                                isAmharic
                                    ? 'ፕሪሚየም ያስፈልጋል'
                                    : 'Premium required',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.greyDark,
                                ),
                              ),
                              trailing: const Icon(
                                Icons.lock_rounded,
                                color: AppColors.greyMedium,
                                size: 20,
                              ),
                              onTap: () {
                                Navigator.pop(context);
                                if (onGoToPremium != null) {
                                  onGoToPremium!();
                                } else {
                                  showUpgradeBottomSheet(
                                    context: context,
                                    isAmharic: isAmharic,
                                    onSeePlans: () {},
                                  );
                                }
                              },
                            )
                          // ── Loading tile while saving ────────────────────
                          : isLoading
                              ? ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  title: Text(
                                    displayName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                      color: AppColors.black,
                                    ),
                                  ),
                                  subtitle: Text(
                                    isFree
                                        ? (isAmharic ? 'ነፃ' : 'Free')
                                        : (isAmharic ? 'ፕሪሚየም' : 'Premium'),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: isFree
                                          ? AppColors.greyDark
                                          : AppColors.blue,
                                    ),
                                  ),
                                  trailing: const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.blue,
                                    ),
                                  ),
                                )
                              // ── Unlocked switch tile ─────────────────────
                              : SwitchListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  value: isEnabled,
                                  activeColor: AppColors.blue,
                                  onChanged: (v) => _handleToggle(
                                    context,
                                    entitlementsSvc,
                                    bid,
                                    bankId,
                                    v,
                                  ),
                                  title: Text(
                                    displayName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                      color: AppColors.black,
                                    ),
                                  ),
                                  subtitle: Text(
                                    isFree
                                        ? (isAmharic ? 'ነፃ' : 'Free')
                                        : (isAmharic ? 'ፕሪሚየም' : 'Premium'),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: isFree
                                          ? AppColors.greyDark
                                          : AppColors.blue,
                                    ),
                                  ),
                                ),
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
