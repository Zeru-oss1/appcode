import 'package:flutter/material.dart';
import '../more_theme.dart';

// ***** Section 1: Profile Header + Edit Profile Sheet *****
class ProfileSection extends StatelessWidget {
  final String ownerName;
  final String businessName;
  final String phoneNumber;
  final bool isAmharic;
  final ValueChanged<Map<String, String>> onProfileUpdated;

  const ProfileSection({
    super.key,
    required this.ownerName,
    required this.businessName,
    required this.phoneNumber,
    required this.isAmharic,
    required this.onProfileUpdated,
  });

  void _openEditSheet(BuildContext context) {
    final nameController = TextEditingController(text: ownerName);
    final businessController = TextEditingController(text: businessName);

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: MoreTheme.pageBg,
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.close, color: MoreTheme.textPrimary),
              onPressed: () => Navigator.pop(context),
            ),
            title: Text(
              isAmharic ? 'ፕሮፋይል አስተካክል' : 'Edit Profile',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: MoreTheme.textPrimary,
              ),
            ),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 38,
                        backgroundColor: MoreTheme.primary.withValues(
                          alpha: 0.1,
                        ),
                        child: Text(
                          ownerName.isNotEmpty ? ownerName[0] : '?',
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: MoreTheme.primary,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: GestureDetector(
                          onTap: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isAmharic
                                      ? 'ፎቶ የመቀየር ባህሪ በቅርቡ ይመጣል'
                                      : 'Photo upload coming soon',
                                ),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: const BoxDecoration(
                              color: MoreTheme.primary,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.camera_alt_rounded,
                              color: Colors.white,
                              size: 14,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                _EditField(
                  label: isAmharic ? 'የባለቤት ስም' : 'Owner Name',
                  controller: nameController,
                ),
                const SizedBox(height: 12),
                _EditField(
                  label: isAmharic ? 'የንግድ ስም' : 'Business Name',
                  controller: businessController,
                ),
                const SizedBox(height: 12),
                _EditField(
                  label: isAmharic ? 'ስልክ ቁጥር' : 'Phone Number',
                  controller: TextEditingController(text: phoneNumber),
                  enabled: false,
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: () {
                      onProfileUpdated({
                        'name': nameController.text.trim().isEmpty
                            ? ownerName
                            : nameController.text.trim(),
                        'business': businessController.text.trim().isEmpty
                            ? businessName
                            : businessController.text.trim(),
                      });
                      Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: MoreTheme.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          MoreTheme.buttonRadius,
                        ),
                      ),
                    ),
                    child: Text(
                      isAmharic ? 'አስቀምጥ' : 'Save',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(MoreTheme.cardPadding),
      decoration: MoreTheme.cardDecoration,
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: MoreTheme.primary.withValues(alpha: 0.1),
            child: Text(
              ownerName.isNotEmpty ? ownerName[0] : '?',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: MoreTheme.primary,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ownerName,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: MoreTheme.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  businessName,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: MoreTheme.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.phone_outlined,
                      size: 12,
                      color: MoreTheme.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      phoneNumber,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: MoreTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _openEditSheet(context),
            icon: const Icon(
              Icons.edit_outlined,
              color: MoreTheme.primary,
              size: 20,
            ),
            style: IconButton.styleFrom(
              backgroundColor: MoreTheme.primary.withValues(alpha: 0.08),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final bool enabled;

  const _EditField({
    required this.label,
    required this.controller,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF6B7280),
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          enabled: enabled,
          decoration: InputDecoration(
            filled: true,
            fillColor:
                enabled ? const Color(0xFFF8F9FA) : const Color(0xFFEFEFEF),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ],
    );
  }
}
