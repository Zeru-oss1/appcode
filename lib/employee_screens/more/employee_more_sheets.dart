import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';
import '../../shared/more/security/change_pin_page.dart';
import 'employee_more_dialogs.dart';

void showLanguageSheet(
  BuildContext context, {
  required String currentLanguage,
  required ValueChanged<String> onSelected,
}) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) {
      final languages = ['አማርኛ', 'English'];
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Text(
                  'ቋንቋ ይምረጡ',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                ),
              ),
              for (final lang in languages)
                ListTile(
                  title: Text(lang, style: const TextStyle(fontSize: 15)),
                  trailing: currentLanguage == lang
                      ? const Icon(Icons.check_circle, color: AppColors.blue)
                      : null,
                  onTap: () {
                    onSelected(lang);
                    Navigator.pop(context);
                  },
                ),
            ],
          ),
        ),
      );
    },
  );
}

void showSecurityOptionsSheet(
  BuildContext context, {
  required bool isAmharic,
  required bool fingerprintEnabled,
  required ValueChanged<bool> onFingerprintChanged,
  required bool autoLockEnabled,
  required ValueChanged<bool> onAutoLockChanged,
}) {
  var fingerprint = fingerprintEnabled;
  var autoLockTimeout = _AutoLockTimeout.fiveMinutes;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setModalState) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Drag handle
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

                // Title
                Text(
                  isAmharic ? 'ደህንነት' : 'Security',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                    color: AppColors.black,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isAmharic
                      ? 'አፑን ሳይጠቀሙ ሲቀሩ ራሱ ይቆልፋል'
                      : 'App locks automatically when not in use',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.greyDark,
                  ),
                ),
                const SizedBox(height: 12),

                // Change PIN tile
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.lock_outline,
                    color: AppColors.blue,
                  ),
                  title: Text(
                    isAmharic ? 'ሚስጥር ቁጥር መቀየሪያ' : 'Change PIN',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: AppColors.black,
                    ),
                  ),
                  subtitle: Text(
                    isAmharic
                        ? 'የአፑን መክፈቻ ሚስጥር ቁጥር ይቀይሩ'
                        : 'Change app opening PIN',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.greyDark,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    color: AppColors.greyDark,
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChangePinPage(isAmharic: isAmharic),
                      ),
                    );
                  },
                ),

                const Divider(height: 1, color: AppColors.greyLight),

                // Fingerprint switch
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(
                    Icons.fingerprint_rounded,
                    color: AppColors.blue,
                    size: 22,
                  ),
                  title: Text(
                    isAmharic ? 'የጣት አሻራ' : 'Fingerprint',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: AppColors.black,
                    ),
                  ),
                  value: fingerprint,
                  activeThumbColor: AppColors.blue,
                  inactiveThumbColor: AppColors.greyMedium,
                  inactiveTrackColor: AppColors.greyLight,
                  onChanged: (v) {
                    setModalState(() => fingerprint = v);
                    onFingerprintChanged(v);
                  },
                ),

                const Divider(height: 1, color: AppColors.greyLight),
                const SizedBox(height: 16),

                // Auto-Lock label
                Row(
                  children: [
                    const Icon(
                      Icons.lock_clock_outlined,
                      size: 16,
                      color: AppColors.greyDark,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isAmharic ? 'ቆልፍ (ከስንት ደቂቃ በኋላ)' : 'Auto-Lock After',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.greyDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Timeout selector - identical to owner
                Row(
                  children: _AutoLockTimeout.values.map((t) {
                    final isSelected = t == autoLockTimeout;
                    final isNever = t == _AutoLockTimeout.never;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: GestureDetector(
                          onTap: () => setModalState(() => autoLockTimeout = t),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppColors.blue
                                  : AppColors.greyBackground,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.blue
                                    : AppColors.greyLight,
                                width: 1.2,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isNever
                                      ? Icons.lock_open_outlined
                                      : Icons.lock_outline_rounded,
                                  size: 14,
                                  color: isSelected
                                      ? AppColors.white
                                      : AppColors.greyDark,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  t.label(isAmharic),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: isSelected
                                        ? AppColors.white
                                        : AppColors.black,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      );
    },
  );
}

// Auto-lock timeout options (same as owner)
enum _AutoLockTimeout { fiveMinutes, tenMinutes, thirtyMinutes, never }

extension _AutoLockTimeoutLabel on _AutoLockTimeout {
  String label(bool isAmharic) {
    switch (this) {
      case _AutoLockTimeout.fiveMinutes:
        return isAmharic ? '5 ደቂቃ' : '5 min';
      case _AutoLockTimeout.tenMinutes:
        return isAmharic ? '10 ደቂቃ' : '10 min';
      case _AutoLockTimeout.thirtyMinutes:
        return isAmharic ? '30 ደቂቃ' : '30 min';
      case _AutoLockTimeout.never:
        return isAmharic ? 'በጭራሽ' : 'Never';
    }
  }
}

void showThemeComingSoonSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => const SafeArea(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.dark_mode_outlined, size: 40, color: AppColors.blue),
            SizedBox(height: 12),
            Text(
              'ገጽታ (Theme)',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.black,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'በቅርቡ ይመጣል',
              style: TextStyle(fontSize: 13.5, color: AppColors.greyDark),
            ),
          ],
        ),
      ),
    ),
  );
}

void showContactSupportSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Text(
                  'ድጋፍ ያግኙ',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(
                  Icons.email_outlined,
                  color: AppColors.blue,
                ),
                title: const Text('Email'),
                subtitle: const Text('support@paybirr.com'),
                onTap: () => Navigator.pop(context),
              ),
              ListTile(
                leading: const Icon(Icons.telegram, color: AppColors.blue),
                title: const Text('Telegram'),
                subtitle: const Text('@paybirr_support'),
                onTap: () => Navigator.pop(context),
              ),
              ListTile(
                leading: const Icon(Icons.chat_outlined, color: AppColors.blue),
                title: const Text('WhatsApp'),
                subtitle: const Text('+251 900 000 000'),
                onTap: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      );
    },
  );
}

void showFeedbackSheet(
  BuildContext context, {
  required String employeeId,
  required String employeeName,
  required String shopId,
  required String shopName,
  required String phoneNumber,
}) {
  final controller = TextEditingController();

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) {
      return Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'አስተያየትዎን ይላኩልን',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: AppColors.black,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'ያጋጠመዎትን ችግር ወይም ማሻሻል አለበት ብለው የሚያስቡትን ይፃፉልን። የእርስዎ አስተያየት PayBirrን ለማሻሻል ይረዳናል።',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.greyDark,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              maxLines: 5,
              decoration: InputDecoration(
                hintText: 'አስተያየትዎን እዚህ ይፃፉ...',
                filled: true,
                fillColor: AppColors.greyBackground,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.all(14),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.blue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.send_outlined, size: 18),
                label: const Text('ላክ'),
                onPressed: () {
                  final message = controller.text.trim();
                  if (message.isEmpty) return;
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('✅ አስተያየትዎን ስለላኩልን እናመሰግናለን።'),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      );
    },
  );
}

void showSoundOptionsSheet(
  BuildContext context, {
  required bool isAmharic,
  required bool soundEnabled,
  required ValueChanged<bool> onSoundChanged,
  required bool vibrationEnabled,
  required ValueChanged<bool> onVibrationChanged,
}) {
  var currentSoundEnabled = soundEnabled;
  var currentVibrationEnabled = vibrationEnabled;

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setModalState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    child: Text(
                      isAmharic ? 'ድምፅ እና ቫይብሬሽን' : 'Sound & Vibration',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.black,
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.volume_up_outlined,
                      color: AppColors.blue,
                    ),
                    title: Text(isAmharic ? 'ድምፅ' : 'Sound'),
                    trailing: Switch(
                      value: currentSoundEnabled,
                      activeThumbColor: AppColors.blue,
                      onChanged: (value) {
                        setModalState(() => currentSoundEnabled = value);
                        onSoundChanged(value);
                      },
                    ),
                  ),
                  const Divider(height: 1, color: AppColors.greyLight),
                  ListTile(
                    leading: const Icon(
                      Icons.vibration_outlined,
                      color: AppColors.blue,
                    ),
                    title: Text(isAmharic ? 'ቫይብሬሽን' : 'Vibration'),
                    trailing: Switch(
                      value: currentVibrationEnabled,
                      activeThumbColor: AppColors.blue,
                      onChanged: (value) {
                        setModalState(() => currentVibrationEnabled = value);
                        onVibrationChanged(value);
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

void showAccountManagementSheet(
  BuildContext context, {
  required bool isAmharic,
}) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Text(
                  isAmharic ? 'የአካውንት አስተዳደር' : 'Account Management',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(
                  Icons.phone_android_outlined,
                  color: AppColors.blue,
                ),
                title: Text(isAmharic ? 'ስልክ ቁጥር መቀየር' : 'Change Phone Number'),
                onTap: () {
                  Navigator.pop(context);
                  showAccountPhoneChangeDialog(context);
                },
              ),
              const Divider(height: 1, color: AppColors.greyLight),
              ListTile(
                leading: const Icon(
                  Icons.delete_outline,
                  color: AppColors.error,
                ),
                title: Text(
                  isAmharic ? 'አካውንት አጥፋ' : 'Delete Account',
                  style: const TextStyle(color: AppColors.error),
                ),
                onTap: () {
                  Navigator.pop(context);
                  showDeleteAccountDialog(context);
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}
