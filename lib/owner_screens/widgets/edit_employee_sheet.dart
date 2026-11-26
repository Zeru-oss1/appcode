import 'package:flutter/material.dart';

class EditEmployeeSheet extends StatefulWidget {
  final String currentName;
  final String currentPermissionType;
  final double? currentThreshold;
  final List<String> availableBanks;
  final List<String> currentAllowedBanks;
  final bool isAmharic;
  final Function(
    String name,
    String permissionType,
    double? threshold,
    List<String> allowedBanks,
  )
  onSave;

  const EditEmployeeSheet({
    super.key,
    required this.currentName,
    required this.currentPermissionType,
    required this.currentThreshold,
    required this.availableBanks,
    required this.currentAllowedBanks,
    required this.isAmharic,
    required this.onSave,
  });

  @override
  State<EditEmployeeSheet> createState() => _EditEmployeeSheetState();
}

class _EditEmployeeSheetState extends State<EditEmployeeSheet> {
  late TextEditingController _nameController;
  late String _permissionType;
  double? _threshold;
  final TextEditingController _customAmountController = TextEditingController();
  late Set<String> _allowedBanks;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.currentName);
    _permissionType = widget.currentPermissionType;
    _threshold = widget.currentThreshold;
    _allowedBanks = widget.currentAllowedBanks.toSet();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _customAmountController.dispose();
    super.dispose();
  }

  Widget _buildPermissionOption(String value, String label) {
    bool selected = _permissionType == value;
    return GestureDetector(
      onTap: () => setState(() => _permissionType = value),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF0052CC).withValues(alpha: 0.08)
              : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? const Color(0xFF0052CC) : Colors.grey.shade300,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selected ? const Color(0xFF0052CC) : Colors.grey,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isAmharic = widget.isAmharic;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              isAmharic ? 'ሰራተኛ ማስተካከያ' : 'Edit Employee',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            Text(
              isAmharic ? 'የሰራተኛ ስም' : 'Employee Name',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.grey.shade50,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              isAmharic ? 'የማስተላለፊያ ፍቃድ' : 'Forwarding Permission',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 6),
            _buildPermissionOption(
              'all',
              isAmharic ? 'ሁሉንም ክፍያ በራስ-ሰር ላክ' : 'Auto-forward all payments',
            ),
            _buildPermissionOption(
              'manual',
              isAmharic ? 'እያንዳንዱን እኔ ራሴ ልፍቀድ' : 'I approve each one manually',
            ),
            _buildPermissionOption(
              'threshold',
              isAmharic
                  ? 'ከተወሰነ መጠን በታች ብቻ ላክ'
                  : 'Only forward under a set amount',
            ),
            if (_permissionType == 'all')
              Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.orange.shade700,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isAmharic
                            ? 'ማንኛውም ገንዘብ ወደ እርስዎ ቢላክ (የግልም ቢሆን) ወደዚህ ሰራተኛ ይተላለፋል'
                            : 'Any money sent to you (even personal) will also be forwarded to this employee',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.orange.shade800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (_permissionType == 'threshold') ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [500, 1000, 10000].map((amount) {
                  bool selected = _threshold == amount.toDouble();
                  return ChoiceChip(
                    label: Text('$amount ${isAmharic ? 'ብር' : 'ETB'}'),
                    selected: selected,
                    selectedColor: const Color(0xFF0052CC),
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) {
                      setState(() {
                        _threshold = amount.toDouble();
                        _customAmountController.clear();
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _customAmountController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  hintText: isAmharic
                      ? 'ወይም የራስዎን መጠን ይጻፉ'
                      : 'Or enter a custom amount',
                  prefixIcon: const Icon(Icons.edit, size: 18),
                  filled: true,
                  fillColor: Colors.grey.shade50,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
                onChanged: (value) {
                  double? parsed = double.tryParse(value);
                  if (parsed != null) setState(() => _threshold = parsed);
                },
              ),
            ],
            const SizedBox(height: 20),
            Text(
              isAmharic
                  ? 'ለዚህ ሰራተኛ የትኞቹ ባንኮች ይተላለፉ'
                  : 'Which banks forward to this employee',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 4),
            Text(
              isAmharic
                  ? 'ባለቤቱ ከፈቀዷቸው ባንኮች ውስጥ ብቻ መምረጥ ይችላሉ'
                  : 'You can only choose among banks you\'ve already enabled',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.availableBanks.map((bank) {
                bool selected = _allowedBanks.contains(bank);
                return FilterChip(
                  label: Text(bank),
                  selected: selected,
                  selectedColor: const Color(
                    0xFF0052CC,
                  ).withValues(alpha: 0.15),
                  checkmarkColor: const Color(0xFF0052CC),
                  labelStyle: TextStyle(
                    color: selected ? const Color(0xFF0052CC) : Colors.black87,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                  onSelected: (val) {
                    setState(() {
                      if (val) {
                        _allowedBanks.add(bank);
                      } else {
                        _allowedBanks.remove(bank);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 25),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () {
                  if (_nameController.text.trim().isEmpty) return;
                  if (_permissionType == 'threshold' && _threshold == null) {
                    ScaffoldMessenger.of(context)
                      ..clearSnackBars()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            isAmharic
                                ? 'እባክዎ የገንዘብ መጠን ይምረጡ ወይም ይጻፉ'
                                : 'Please select or enter an amount',
                            style: const TextStyle(color: Colors.white),
                          ),
                          backgroundColor: const Color(0xFF111827),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    return;
                  }
                  final name = _nameController.text.trim();
                  final permissionType = _permissionType;
                  final threshold = _permissionType == 'threshold'
                      ? _threshold
                      : null;
                  final allowedBanks = _allowedBanks.toList();
                  Navigator.pop(context);
                  widget.onSave(name, permissionType, threshold, allowedBanks);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0052CC),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  isAmharic ? 'አስቀምጥ' : 'Save',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
