import 'package:flutter/material.dart';
import 'widgets/employees/shop_plan_card.dart';
import 'widgets/employees/employee_list_card.dart';
import 'widgets/employees/add_employee_sheet.dart';
import 'widgets/employees/info_sheet.dart';
import 'employee_settings_page.dart';

class ManageEmployeesPage extends StatefulWidget {
  final bool isAmharic;
  final String businessName;
  final VoidCallback? onGoToPremium;
  final VoidCallback? onGoToMessages;

  const ManageEmployeesPage({
    super.key,
    required this.isAmharic,
    required this.businessName,
    this.onGoToPremium,
    this.onGoToMessages,
  });

  @override
  State<ManageEmployeesPage> createState() => _ManageEmployeesPageState();
}

class _ManageEmployeesPageState extends State<ManageEmployeesPage> {
  // Brand Colors
  static const Color primaryColor = Color(0xFF0052CC);
  static const Color greenGradientColor = Color(0xFF009B8C); // አዲሱ አረንጓዴ ከለር

  static const int _employeeLimit = 2;

  final List<String> _ownerEnabledBanks = ['ቴሌብር', 'CBE'];
  final bool _isPremiumUser = false;

  final List<Map<String, dynamic>> _employees = [
    {
      'id': '1',
      'name': 'ሙሉጌታ አለሙ',
      'phone': '911223344',
      'isPending': false,
      'isOnline': true,
      'isPaused': false,
      'permissionType': 'all',
      'threshold': null,
      'allowedBanks': ['ቴሌብር', 'CBE'],
      'todayMessageCount': 5,
    },
    {
      'id': '2',
      'name': 'ሰለሞን',
      'phone': '922334455',
      'isPending': true,
      'isOnline': false,
      'isPaused': false,
      'permissionType': 'manual',
      'threshold': null,
      'allowedBanks': ['CBE'],
      'todayMessageCount': 0,
    },
  ];

  Future<void> _onRefresh() async {
    await Future.delayed(const Duration(seconds: 1));
    setState(() {});
  }

  void _onAddEmployeePressed() {
    bool isAmharic = widget.isAmharic;
    if (_employees.length >= _employeeLimit && !_isPremiumUser) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAmharic
                ? 'ከ$_employeeLimit ሰራተኞች በላይ ለማከል ፕሪሚየም ያስፈልጋል!'
                : 'Premium required to add more than $_employeeLimit employees!',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
      return;
    }

    // የተስተካከለው እና ፎርሙን የሚጠራው ኮድ
    showAddEmployeeSheet(
      context: context,
      isAmharic: isAmharic,
      onConnect: (phone, name) {
        setState(() {
          _employees.add({
            'id': DateTime.now().millisecondsSinceEpoch.toString(),
            'name': name,
            'phone': phone,
            'isPending': true,
            'isOnline': false,
            'isPaused': false,
            'permissionType': 'manual',
            'threshold': null,
            'allowedBanks': ['CBE'],
            'todayMessageCount': 0,
          });
        });
      },
    );
  }

  void _cancelOrRemoveEmployee(Map<String, dynamic> employee) {
    bool isAmharic = widget.isAmharic;
    bool isPending = employee['isPending'] == true;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          isPending
              ? (isAmharic ? 'ጥያቄውን መሰረዝ ይፈልጋሉ?' : 'Cancel this request?')
              : (isAmharic ? 'ሰራተኛውን ማስወገድ ይፈልጋሉ?' : 'Remove this employee?'),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        content: Text(
          isAmharic
              ? 'ይህ ግንኙነት ይቋረጣል፣ ወደፊት መልሰው ማገናኘት ይችላሉ።'
              : 'This connection will be removed. You can reconnect later.',
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: Colors.grey.shade700,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(foregroundColor: Colors.grey.shade600),
            child: Text(isAmharic ? 'አይ' : 'Cancel'),
          ),
          TextButton(
            onPressed: () {
              setState(() => _employees.remove(employee));
              Navigator.pop(context);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(
              isAmharic ? 'አስወግድ' : 'Remove',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _openManagePage(Map<String, dynamic> employee) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EmployeeSettingsPage(
          isAmharic: widget.isAmharic,
          employee: employee,
          allEmployees: _employees,
          ownerEnabledBanks: _ownerEnabledBanks,
          isPremiumUser: _isPremiumUser,
          onGoToMessages: widget.onGoToMessages,
          onUpdated: () => setState(() {}),
          onRemoved: () {
            setState(() => _employees.remove(employee));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isAmharic = widget.isAmharic;
    bool hasEmployees = _employees.isNotEmpty;

    Widget addButton = Container(
      width: double.infinity,
      height: 50,
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(25),
        gradient: const LinearGradient(
          colors: [primaryColor, greenGradientColor],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(25),
          onTap: _onAddEmployeePressed,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.add_circle_outline,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  isAmharic ? 'አዲስ ሰራተኛ ጨምር' : 'Add New Employee',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Container(
      color: const Color(0xFFF8FAFC),
      child: RefreshIndicator(
        color: primaryColor,
        backgroundColor: Colors.white,
        onRefresh: _onRefresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isAmharic
                          ? 'የክፍያ መልዕክት ፍቃድ እና ማጋራትን ያስተዳድሩ'
                          : 'Manage payment message permissions and sharing',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.info_outline_rounded,
                      color: primaryColor,
                      size: 22,
                    ),
                    onPressed: () =>
                        showEmployeePageInfoSheet(context, isAmharic),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ShopPlanCard(
                isAmharic: isAmharic,
                businessName: widget.businessName,
                employeeCount: _employees.length,
                employeeLimit: _employeeLimit,
                isPremiumUser: _isPremiumUser,
                onUpgradeTap: () => widget.onGoToPremium?.call(),
              ),
              const SizedBox(height: 24),
              if (!hasEmployees) addButton,
              Text(
                isAmharic ? 'የእኔ ሰራተኞች' : 'My Employees',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 12),
              if (!hasEmployees)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 30),
                  child: Center(
                    child: Text(
                      isAmharic
                          ? 'ገና ምንም ሰራተኛ አልተጨመረም'
                          : 'No employees added yet',
                      style: TextStyle(
                        color: Colors.grey.shade500,
                        fontSize: 14,
                      ),
                    ),
                  ),
                )
              else
                ..._employees.map(
                  (emp) => EmployeeListCard(
                    isAmharic: isAmharic,
                    employee: emp,
                    onManage: () => _openManagePage(emp),
                    onCancelOrRemove: () => _cancelOrRemoveEmployee(emp),
                  ),
                ),
              if (hasEmployees) ...[const SizedBox(height: 16), addButton],
            ],
          ),
        ),
      ),
    );
  }
}
