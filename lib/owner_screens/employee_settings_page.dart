import 'package:flutter/material.dart';
import 'widgets/employees/permission_option_card.dart';
import 'widgets/employees/employee_settings_extras.dart';

class EmployeeSettingsPage extends StatefulWidget {
  final bool isAmharic;
  final Map<String, dynamic> employee;
  final List<Map<String, dynamic>> allEmployees;
  final List<String> ownerEnabledBanks;
  final bool isPremiumUser;
  final VoidCallback? onGoToMessages;
  final VoidCallback onUpdated;
  final VoidCallback onRemoved;

  const EmployeeSettingsPage({
    super.key,
    required this.isAmharic,
    required this.employee,
    required this.allEmployees,
    required this.ownerEnabledBanks,
    required this.isPremiumUser,
    required this.onUpdated,
    required this.onRemoved,
    this.onGoToMessages,
  });

  @override
  State<EmployeeSettingsPage> createState() => _EmployeeSettingsPageState();
}

class _EmployeeSettingsPageState extends State<EmployeeSettingsPage> {
  static const Color primaryColor = Color(0xFF0052CC);
  static const Color successColor = Color(0xFF16A34A);
  static const Color goldColor = Color(0xFFCA8A04);

  // TODO: ወደፊት ይህ ከ Home ገፅ (_banks) ተመሳሳይ Firebase ምንጭ ይመጣል
  static const List<String> _lockedBankNames = [
    'ዳሸን (Dashen)',
    'አዋሽ (Awash)',
    'አቢሲንያ (BOA)',
    'ኦሮሚያ ህብረት ስራ (Coop)',
  ];

  late Set<String> _allowedBanks;
  late String _permissionType;
  double? _threshold;
  final TextEditingController _customAmountController = TextEditingController();

  bool get isAmharic => widget.isAmharic;

  @override
  void initState() {
    super.initState();
    _allowedBanks = Set<String>.from(widget.employee['allowedBanks'] ?? []);
    _permissionType = widget.employee['permissionType'];
    _threshold = widget.employee['threshold'];
  }

  @override
  void dispose() {
    _customAmountController.dispose();
    super.dispose();
  }

  void _toggleBank(String bank, bool value) {
    setState(() {
      if (value) {
        _allowedBanks.add(bank);
      } else {
        _allowedBanks.remove(bank);
      }
    });
    _persist();
  }

  void _showLockedBankInfo() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isAmharic ? 'Premium ላይ ይገኛል' : 'Available on Premium'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _persist() {
    widget.employee['allowedBanks'] = _allowedBanks.toList();
    widget.employee['permissionType'] = _permissionType;
    widget.employee['threshold'] = _permissionType == 'threshold'
        ? _threshold
        : null;
    widget.onUpdated();
  }

  void _onSelectPermission(String value) {
    if (value == 'all') {
      final others = widget.allEmployees
          .where(
            (e) =>
                e['id'] != widget.employee['id'] &&
                e['permissionType'] == 'all',
          )
          .toList();
      if (others.isNotEmpty) {
        _confirmDuplicateAllForward(others.first, value);
        return;
      }
    }
    setState(() => _permissionType = value);
    _persist();
  }

  void _confirmDuplicateAllForward(
    Map<String, dynamic> otherEmployee,
    String newPermission,
  ) {
    String otherName =
        otherEmployee['name'] ?? (isAmharic ? 'ሌላ ሰራተኛ' : 'another employee');
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isAmharic ? 'ማሳወቂያ' : 'Heads up',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          isAmharic
              ? '"$otherName" ቀድሞውኑ ሁሉንም መልዕክት እየተቀበሉ ነው። ሁለቱም ተቀብለው ይቀጥሉ ወይስ ይህ ሰራተኛ ብቻ ይቀበል?'
              : '"$otherName" is already receiving everything. Should both receive everything, or should only this employee?',
          style: const TextStyle(fontSize: 13.5, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              setState(() => _permissionType = newPermission);
              _persist();
            },
            child: Text(isAmharic ? 'ሁለቱም ይቀበሉ' : 'Both receive'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              Navigator.pop(context);
              otherEmployee['permissionType'] = 'manual';
              setState(() => _permissionType = newPermission);
              _persist();
              widget.onUpdated();
            },
            child: Text(
              isAmharic ? 'ይህ ብቻ' : 'Only this one',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  void _onTogglePause(bool value) {
    setState(() => widget.employee['isPaused'] = value);
    widget.onUpdated();
  }

  void _onRemovePressed() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isAmharic ? 'ሰራተኛውን ማስወገድ ይፈልጋሉ?' : 'Remove this employee?',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          isAmharic
              ? 'ይህ ግንኙነት ይቋረጣል፣ ወደፊት መልሰው ማገናኘት ይችላሉ።'
              : 'This connection will be removed. You can reconnect later.',
          style: const TextStyle(fontSize: 13.5, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(isAmharic ? 'አይ' : 'Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              widget.onRemoved();
              Navigator.pop(context);
            },
            child: Text(
              isAmharic ? 'አስወግድ' : 'Remove',
              style: const TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10, top: 6),
    child: Text(
      text,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
    ),
  );

  Widget _bankCheckboxRow(String bank, bool checked, {bool locked = false}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: locked ? Colors.grey.shade50 : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              bank,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: locked ? Colors.grey.shade500 : Colors.black87,
              ),
            ),
          ),
          if (locked)
            GestureDetector(
              onTap: _showLockedBankInfo,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock, size: 14, color: goldColor),
                  const SizedBox(width: 4),
                  Text(
                    isAmharic ? 'ፕሪሚየም' : 'Premium',
                    style: TextStyle(
                      fontSize: 11,
                      color: goldColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            )
          else
            Checkbox(
              value: checked,
              activeColor: primaryColor,
              onChanged: (v) => _toggleBank(bank, v ?? false),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isOnline = widget.employee['isOnline'] == true;
    String name =
        widget.employee['name'] ?? (isAmharic ? 'ስም በመጠበቅ ላይ' : 'Name pending');
    int todayCount = widget.employee['todayMessageCount'] ?? 0;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        backgroundColor: primaryColor,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: isOnline ? successColor : Colors.grey.shade300,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  isOnline
                      ? (isAmharic ? 'ንቁ' : 'Online')
                      : (isAmharic ? 'ኦፍላይን' : 'Offline'),
                  style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                ),
              ],
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(
              isAmharic
                  ? '🏦 የክፍያው መልዕክት የሚተላለፍባቸው ባንኮች'
                  : '🏦 Payment Message Sources',
            ),
            ...widget.ownerEnabledBanks.map(
              (bank) => _bankCheckboxRow(bank, _allowedBanks.contains(bank)),
            ),
            ..._lockedBankNames.map(
              (bank) => _bankCheckboxRow(bank, false, locked: true),
            ),
            const SizedBox(height: 10),
            _sectionTitle(
              isAmharic ? '⚙️ የማስተላለፊያ ፍቃድ' : '⚙️ Forwarding Permission',
            ),
            PermissionOptionCard(
              title: isAmharic ? 'ራስ-ሰር ማስተላለፍ' : 'Automatic Forward',
              description: isAmharic
                  ? 'ሁሉንም የክፍያ መልዕክት በራሱ ላክ'
                  : 'Automatically forward all payment messages',
              tooltipText: isAmharic
                  ? 'ማንኛውም ገንዘብ ወደ እርስዎ ቢላክ (የግልም ቢሆን) ወደዚህ ሰራተኛ ይተላለፋል።'
                  : 'Any money sent to you (even personal) will also be forwarded to this employee.',
              selected: _permissionType == 'all',
              onTap: () => _onSelectPermission('all'),
            ),
            PermissionOptionCard(
              title: isAmharic ? 'በእጅ ማጽደቅ' : 'Manual Approval',
              description: isAmharic
                  ? 'እኔ ከፈቀድኩ ብቻ መልዕክቱ ይላክ'
                  : 'Only forward once I approve each one',
              tooltipText: isAmharic
                  ? 'እያንዳንዱ የክፍያ መልዕክት ከመላኩ በፊት የእርስዎን ፍቃድ ይጠይቃል።'
                  : 'Each payment message will ask for your approval before being sent.',
              selected: _permissionType == 'manual',
              onTap: () => _onSelectPermission('manual'),
            ),
            PermissionOptionCard(
              title: isAmharic ? 'የመጠን ገደብ' : 'Amount Limit',
              description: isAmharic
                  ? 'ከተወሰነ መጠን በታች ብቻ'
                  : 'Only forward messages below a set amount',
              tooltipText: isAmharic
                  ? 'ከዚህ በላይ ያለ ማንኛውም ክፍያ ለእርስዎ ብቻ ይቀራል፣ አይተላለፍም።'
                  : 'Any payment above this amount stays with you and is not forwarded.',
              selected: _permissionType == 'threshold',
              onTap: () => _onSelectPermission('threshold'),
            ),
            if (_permissionType == 'threshold') ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [500, 1000, 10000].map((amount) {
                  bool selected = _threshold == amount.toDouble();
                  return ChoiceChip(
                    label: Text('$amount ${isAmharic ? 'ብር' : 'ETB'}'),
                    selected: selected,
                    selectedColor: primaryColor,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) {
                      setState(() {
                        _threshold = amount.toDouble();
                        _customAmountController.clear();
                      });
                      _persist();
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
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                ),
                onChanged: (value) {
                  double? parsed = double.tryParse(value);
                  if (parsed != null) {
                    setState(() => _threshold = parsed);
                    _persist();
                  }
                },
              ),
            ],
            const SizedBox(height: 18),
            _sectionTitle(
              isAmharic ? '📊 የሰራተኛ እንቅስቃሴ' : '📊 Employee Activity',
            ),
            EmployeeActivityCard(
              isAmharic: isAmharic,
              todayCount: todayCount,
              onViewDetails: () {
                Navigator.pop(context);
                widget.onGoToMessages?.call();
              },
            ),
            const SizedBox(height: 18),
            PauseEmployeeSwitch(
              isAmharic: isAmharic,
              isPaused: widget.employee['isPaused'] == true,
              onChanged: _onTogglePause,
            ),
            const SizedBox(height: 18),
            DangerZoneCard(isAmharic: isAmharic, onRemove: _onRemovePressed),
          ],
        ),
      ),
    );
  }
}
