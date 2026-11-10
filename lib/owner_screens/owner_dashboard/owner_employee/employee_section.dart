import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/core/app_colors.dart';
import 'phone_input_formatter.dart';
import '../widgets/section_card.dart';

/// የስልክ ቁጥር ማጽዳት (የፎርማት characters ያስወግድ)
String cleanPhoneNumber(String phone) {
  return phone.replaceAll(RegExp(r'[^0-9]'), '');
}

/// ሰራተኛ ማስገቢያ ክፍል — ስልክ ቁጥር input እና status cards ያሳያል።
class EmployeeSection extends StatelessWidget {
  final List<Map<String, dynamic>> employees;
  final String Function(String key) t;
  final void Function(int index) onSendRequest;
  final void Function(int index) onCancelRequest;
  final VoidCallback onAddEmployee;

  const EmployeeSection({
    super.key,
    required this.employees,
    required this.t,
    required this.onSendRequest,
    required this.onCancelRequest,
    required this.onAddEmployee,
  });

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.blue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.people_rounded,
                  size: 20,
                  color: AppColors.blue,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t('employee_section_title'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: AppColors.black,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      t('employee_section_subtitle'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.greyDark,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          // Employee List with smooth animations
          ...List.generate(employees.length, (index) {
            final String status = employees[index]['status'];
            final TextEditingController controller =
                employees[index]['controller'];
            Widget entryWidget;

            if (status == 'input') {
              entryWidget = _EmployeeInputRow(
                controller: controller,
                hint: t('employee_hint'),
                sendLabel: t('send_request'),
                onSend: () => onSendRequest(index),
                sending: employees[index]['sending'] == true,
                emptyHint: index == 0 ? t('employee_empty_hint') : null,
              );
            } else {
              final bool isConnected = status == 'connected';
              final String? employeeName = employees[index]['employeeName'];
              entryWidget = _EmployeeStatusCard(
                // The card shows "+251" + 9 digits, so a typed 0 is hidden.
                phone: cleanPhoneNumber(controller.text.trim())
                    .replaceFirst(RegExp(r'^0'), ''),
                employeeName: employeeName,
                isConnected: isConnected,
                statusLabel: isConnected
                    ? t('connected_status')
                    : t('pending_status'),
                description: isConnected
                    ? t('connected_desc')
                    : t('pending_desc'),
                cancelLabel: t('cancel_request'),
                cancelling: employees[index]['cancelling'] == true,
                onCancel: () => onCancelRequest(index),
              );
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: index == employees.length - 1 ? 0 : 14,
              ),
              // ✅ Smooth transition animation when status changes
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                transitionBuilder: (child, animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position:
                          Tween<Offset>(
                            begin: const Offset(0, 0.1),
                            end: Offset.zero,
                          ).animate(
                            CurvedAnimation(
                              parent: animation,
                              curve: Curves.easeOutCubic,
                            ),
                          ),
                      child: child,
                    ),
                  );
                },
                child: KeyedSubtree(
                  key: ValueKey('employee_$index\_$status'),
                  child: entryWidget,
                ),
              ),
            );
          }),
          const SizedBox(height: 16),
          // Add Employee Button
          _AddEmployeeButton(
            label: t('add_employee'),
            onPressed: onAddEmployee,
          ),
        ],
      ),
    );
  }
}

class _EmployeeInputRow extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final String sendLabel;
  final VoidCallback onSend;
  final String? emptyHint;
  final bool sending;

  const _EmployeeInputRow({
    required this.controller,
    required this.hint,
    required this.sendLabel,
    required this.onSend,
    this.emptyHint,
    this.sending = false,
  });

  @override
  Widget build(BuildContext context) {
    // ✅ አሁን ስልክ ቁጥር እና "ጥያቄ ላክ" ቁልፍ በአንድ Container ውስጥ
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.greyBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.greyLight.withValues(alpha: 0.6),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ✅ Empty state hint
          if (emptyHint != null && controller.text.trim().isEmpty) ...[
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: AppColors.blue.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.blue.withValues(alpha: 0.2),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    color: AppColors.blue,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      emptyHint!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.blue,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          // Phone Input with cleaner styling
          TextField(
            controller: controller,
            enabled: !sending,
            keyboardType: TextInputType.phone,
            maxLength: 10,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              EthiopianPhoneInputFormatter(),
            ],
            style: const TextStyle(
              color: AppColors.black,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.2,
              fontSize: 16,
            ),
            decoration: InputDecoration(
              counterText: '',
              hintText: hint,
              hintStyle: const TextStyle(
                color: AppColors.greyMedium,
                fontWeight: FontWeight.w400,
                letterSpacing: 0,
                fontSize: 14,
              ),
              filled: true,
              fillColor: AppColors.white,
              contentPadding: const EdgeInsets.symmetric(
                vertical: 14,
                horizontal: 14,
              ),
              prefixIcon: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    '+251',
                    style: TextStyle(
                      color: AppColors.greyDark,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: AppColors.greyLight,
                  width: 1.3,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: AppColors.greyLight,
                  width: 1.3,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.blue, width: 2),
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Send Request Button with better styling
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: sending ? null : onSend,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.blue,
                foregroundColor: AppColors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: sending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.white,
                      ),
                    )
                  : Text(
                      sendLabel,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddEmployeeButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const _AddEmployeeButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.blue,
          side: const BorderSide(color: AppColors.blue, width: 1.8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        icon: const Icon(Icons.add_circle_outline, size: 20),
        label: Text(
          label,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

class _EmployeeStatusCard extends StatefulWidget {
  final String phone;
  final String? employeeName;
  final bool isConnected;
  final String statusLabel;
  final String description;
  final String cancelLabel;
  final VoidCallback onCancel;
  // Owner 2026-11-08: cancel waits for the server, like send.
  final bool cancelling;

  const _EmployeeStatusCard({
    required this.phone,
    this.employeeName,
    required this.isConnected,
    required this.statusLabel,
    required this.description,
    required this.cancelLabel,
    required this.onCancel,
    this.cancelling = false,
  });

  @override
  State<_EmployeeStatusCard> createState() => _EmployeeStatusCardState();
}

class _EmployeeStatusCardState extends State<_EmployeeStatusCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    // ✅ Pulse animation for pending status
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );
    _pulseAnimation = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    if (!widget.isConnected) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_EmployeeStatusCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // ✅ Stop animation when connected
    if (widget.isConnected && !oldWidget.isConnected) {
      _pulseController.stop();
    } else if (!widget.isConnected && oldWidget.isConnected) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color bgColor = widget.isConnected
        ? AppColors.success.withValues(alpha: 0.10)
        : AppColors.pending.withValues(alpha: 0.10);
    final Color borderColor = widget.isConnected
        ? AppColors.success
        : AppColors.pending;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: borderColor.withValues(alpha: 0.4),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ✅ Header: ስም/ስልክ እና ስታተስ badge
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.blue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.person,
                  size: 20,
                  color: AppColors.blue,
                ),
              ),
              const SizedBox(width: 12),
              // ✅ Show employee name if connected, otherwise phone number
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.isConnected &&
                        widget.employeeName != null &&
                        widget.employeeName!.isNotEmpty) ...[
                      Text(
                        widget.employeeName!,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppColors.black,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '+251${widget.phone}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.greyDark,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ] else ...[
                      Text(
                        '+251${widget.phone}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: AppColors.black,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // ✅ Status badge with pulse animation for pending
              AnimatedBuilder(
                animation: _pulseAnimation,
                builder: (context, child) {
                  return Opacity(
                    opacity: widget.isConnected ? 1.0 : _pulseAnimation.value,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: borderColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: borderColor.withValues(alpha: 0.4),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, size: 8, color: borderColor),
                          const SizedBox(width: 6),
                          Text(
                            widget.statusLabel,
                            style: TextStyle(
                              color: borderColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          // ✅ Description with better spacing and readability
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.white.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              widget.description,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.greyDark,
                height: 1.5,
              ),
            ),
          ),
          // ✅ Cancel button only for pending status
          if (!widget.isConnected) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 42,
              child: OutlinedButton.icon(
                onPressed: widget.cancelling ? null : widget.onCancel,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.error, width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: widget.cancelling
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.error,
                        ),
                      )
                    : const Icon(Icons.cancel_outlined, size: 18),
                label: Text(
                  widget.cancelLabel,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
