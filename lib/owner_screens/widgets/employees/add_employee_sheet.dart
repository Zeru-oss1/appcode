import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/core/app_colors.dart';
import '../../../services/input_validator.dart';

void showAddEmployeeSheet({
  required BuildContext context,
  required bool isAmharic,
  required void Function(String phone, String name) onConnect,
}) {
  final TextEditingController phoneController = TextEditingController();
  final TextEditingController nameController = TextEditingController();
  String? phoneError;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setSheetState) {
          return Padding(
            padding: EdgeInsets.only(
              left: 22,
              right: 22,
              top: 22,
              bottom: MediaQuery.of(context).viewInsets.bottom + 22,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                const SizedBox(height: 18),
                Text(
                  isAmharic ? 'አዲስ ሰራተኛ ጨምር' : 'Add New Employee',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  isAmharic ? 'የሰራተኛ ስም' : 'Employee Name',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: AppColors.black,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: nameController,
                  style: const TextStyle(color: AppColors.black),
                  decoration: InputDecoration(
                    hintText: isAmharic ? 'ለምሳሌ: ሙሉጌታ' : 'e.g. Mulugeta',
                    hintStyle: const TextStyle(color: AppColors.greyMedium),
                    filled: true,
                    fillColor: AppColors.greyBackground,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.greyLight),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: AppColors.blue,
                        width: 2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  isAmharic ? 'ስልክ ቁጥር' : 'Phone Number',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: AppColors.black,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(
                    color: AppColors.black,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                    fontSize: 16,
                  ),
                  onChanged: (value) {
                    if (phoneError != null) {
                      setSheetState(() => phoneError = null);
                    }
                  },
                  decoration: InputDecoration(
                    counterText: '',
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
                    hintText: isAmharic ? 'ስልክ ቁጥር' : 'Phone number',
                    hintStyle: const TextStyle(
                      color: AppColors.greyMedium,
                      letterSpacing: 0,
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                    errorText: phoneError,
                    filled: true,
                    fillColor: AppColors.greyBackground,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.greyLight),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: AppColors.blue,
                        width: 2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Container(
                  width: double.infinity,
                  height: 50,
                  decoration: BoxDecoration(
                    color: AppColors.blue,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.blue.withValues(alpha: 0.25),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        String phone = phoneController.text.trim();

                        // Validate using InputValidator service
                        if (!InputValidator.isValidEthiopianPhone(phone)) {
                          setSheetState(
                            () => phoneError = isAmharic
                                ? 'እባክዎ ትክክለኛ ባለ 9 አሃዝ ቁጥር ያስገቡ'
                                : 'Please enter a valid 9-digit number',
                          );
                          return;
                        }

                        // Sanitize employee name (XSS prevention)
                        String rawName = nameController.text.trim();
                        String employeeName = InputValidator.sanitizeName(
                          rawName,
                        );

                        if (employeeName.isEmpty) {
                          setSheetState(
                            () => phoneError = isAmharic
                                ? 'ስም ልክ ያልሆነ ቁምፊዎችን ይዟል'
                                : 'Name contains invalid characters',
                          );
                          return;
                        }

                        // Clean phone for backend
                        phone = InputValidator.cleanPhone(phone);

                        Navigator.pop(context);
                        onConnect(phone, employeeName);
                      },
                      child: Center(
                        child: Text(
                          isAmharic ? 'አገናኝ' : 'Connect',
                          style: const TextStyle(
                            color: AppColors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
