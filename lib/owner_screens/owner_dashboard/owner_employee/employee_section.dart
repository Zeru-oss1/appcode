import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/core/app_colors.dart';
import 'phone_input_formatter.dart';
import '../widgets/section_card.dart';

/// ሰራተኛ ማስገቢያ ክፍል — ስልክ ቁጥር input እና status cards ያሳያል።
class EmployeeSection extends StatelessWidget {
  final List<Map<String, dynamic>> employees;
  final String Function(String key) t;
  final void Function(int index) onSendRequest;
  final void Function(int index) onCancelRequest;

  const EmployeeSection({
    super.key,
    required this.employees,
    required this.t,
    required this.onSendRequest,
    required this.onCancelRequest,
  });

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '👤 ${t('employee_section_title')}',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            t('employee_section_subtitle'),
            style: const TextStyle(fontSize: 12.5, color: AppColors.greyDark),
          ),
          const SizedBox(height: 16),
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
              );
            } else {
              final bool isConnected = status == 'connected';
              final String? employeeName = employees[index]['employeeName'];
              entryWidget = _EmployeeStatusCard(
                phone: cleanPhoneNumber(controller.text.trim()),
                employeeName: employeeName, // ✅ Pass employee name
                isConnected: isConnected,
                statusLabel: isConnected
                    ? t('connected_status')
                    : t('pending_status'),
                description: isConnected
                    ? t('connected_desc')
                    : t('pending_desc'),
                cancelLabel: t('cancel_request'),
                onCancel: () => onCancelRequest(index),
              );
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: index == employees.length - 1 ? 0 : 16,
              ),
              child: entryWidget,
            );
          }),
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

  const _EmployeeInputRow({
    required this.controller,
    required this.hint,
    required this.sendLabel,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: controller,
          keyboardType: TextInputType.phone,
          maxLength: 10,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            EthiopianPhoneInputFormatter(),
          ],
          style: const TextStyle(
            color: AppColors.greyDark,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.5,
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
            fillColor: AppColors.greyBackground,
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
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.blue, width: 2),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton(
            onPressed: onSend,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.blue,
              foregroundColor: AppColors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              sendLabel,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ),
        ),
      ],
    );
  }
}

class _EmployeeStatusCard extends StatelessWidget {
  final String phone;
  final String? employeeName; // ✅ NEW: Employee name from Firestore
  final bool isConnected;
  final String statusLabel;
  final String description;
  final String cancelLabel;
  final VoidCallback onCancel;

  const _EmployeeStatusCard({
    required this.phone,
    this.employeeName, // ✅ Optional parameter
    required this.isConnected,
    required this.statusLabel,
    required this.description,
    required this.cancelLabel,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final Color bgColor = isConnected
        ? AppColors.success.withValues(alpha: 0.08)
        : AppColors.pending.withValues(alpha: 0.08);
    final Color borderColor = isConnected
        ? AppColors.success
        : AppColors.pending;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.person, size: 18, color: AppColors.blue),
              const SizedBox(width: 6),
              // ✅ Show employee name if connected, otherwise phone number
              if (isConnected &&
                  employeeName != null &&
                  employeeName!.isNotEmpty)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        employeeName!,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: AppColors.black,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '+251$phone',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.greyDark,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Text(
                  '+251$phone',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: AppColors.black,
                  ),
                ),
              const Spacer(),
              Icon(Icons.circle, size: 10, color: borderColor),
              const SizedBox(width: 4),
              Text(
                statusLabel,
                style: TextStyle(
                  color: borderColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.greyDark,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          if (!isConnected)
            Row(
              children: [
                OutlinedButton(
                  onPressed: onCancel,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Text(
                    cancelLabel,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
