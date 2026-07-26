import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/core/app_colors.dart';
import 'owner_main_screen.dart';
import 'payment_premium_page.dart';
import 'widgets/premium/upgrade_bottom_sheet.dart';

class OwnerDashboardPage extends StatefulWidget {
  final String language;
  final String businessName;
  final String ownerName;

  const OwnerDashboardPage({
    super.key,
    required this.language,
    required this.ownerName,
    this.businessName = '',
  });

  @override
  State<OwnerDashboardPage> createState() => _OwnerDashboardPageState();
}

class _OwnerDashboardPageState extends State<OwnerDashboardPage> {
  late final TextEditingController _businessNameController;
  final List<Map<String, dynamic>> _employees = [];

  final Map<String, Map<String, String>> texts = {
    'አማርኛ': {
      'business_name_title': 'የንግድ ስም ያስገቡ',
      'business_name_hint': 'ለምሳሌ አበበ ንግድ',
      'employee_section_title': 'ሰራተኛ ይጨምሩ',
      'employee_section_subtitle': 'የሰራተኛዎን ስልክ ቁጥር ያገናኙ',
      'employee_hint': 'የሰራተኛ ስልክ ቁጥር',
      'send_request': 'ጥያቄ ላክ',
      'pending_status': 'በመጠባበቅ ላይ',
      'pending_desc': 'ሰራተኛው ወደ PayBirr በሰራተኝነት ገብቶ የግንኙነት ጥያቄውን እስኪቀበል ይጠብቁ።',
      'cancel_request': 'ጥያቄ ሰርዝ',
      'connected_status': 'ተገናኝቷል',
      'connected_desc': 'ይህ ሰራተኛ ከንግድዎ ጋር በተሳካ ሁኔታ ተገናኝቷል',
      'add_employee': 'ሰራተኛ ጨምር',
      'premium_title': 'Premium ያስፈልጋል',
      'premium_message':
          'ከ2 በላይ ሰራተኞችን ለመጨመር Premium አባል መሆን ያስፈልጋል። በPremium ብዙ ሰራተኞችን እና ተጨማሪ ጥቅሞችን ያግኙ።',
      'premium_subscribe': 'Premium ይመዝገቡ',
      'later': 'በኋላ',
      'skip': 'ለጊዜው ዝለል',
      'skip_title': 'ሰራተኛ አልጨመሩም',
      'skip_message': 'የንግድ ስምዎ መመዝገብ ግዴታ ነው። ሰራተኛ መጨመር በኋላ ማድረግ ይችላሉ።',
      'skip_continue': 'ቀጥል',
      'skip_back': 'ተመለስ',
      'ok_continue': 'እሺ ቀጥል',
      'error_business_name': 'እባክዎ የንግድዎን ስም ያስገቡ!',
      'error_phone': 'እባክዎ ትክክለኛ ባለ 9 አሃዝ ስልክ ቁጥር ያስገቡ!',
      'need_employee': 'እባክዎ ቢያንስ አንድ ሰራተኛ ያክሉ ወይም "ለጊዜው ዝለል" የሚለውን ይጫኑ።',
      'exit_title': 'መውጣት ይፈልጋሉ?',
      'yes': 'አዎ',
      'no': 'አይ',
      'test_connected': 'ለሙከራ፡ ተገናኘ',
    },
    'English': {
      'business_name_title': 'Enter Business Name',
      'business_name_hint': 'e.g. Abebe Business',
      'employee_section_title': 'Add Employee',
      'employee_section_subtitle': "Connect your employee's phone number",
      'employee_hint': "Employee's phone number",
      'send_request': 'Send Request',
      'pending_status': 'Pending',
      'pending_desc':
          'Waiting for the employee to join PayBirr and accept the connection request.',
      'cancel_request': 'Cancel Request',
      'connected_status': 'Connected',
      'connected_desc':
          'This employee is successfully connected to your business',
      'add_employee': 'Add Employee',
      'premium_title': 'Premium Required',
      'premium_message':
          'Adding more than 2 employees requires a Premium membership. Get more employees and extra benefits with Premium.',
      'premium_subscribe': 'Subscribe to Premium',
      'later': 'Later',
      'skip': 'Skip for now',
      'skip_title': "You haven't added an employee",
      'skip_message':
          'Registering your business name is required. You can add employees later.',
      'skip_continue': 'Continue',
      'skip_back': 'Go Back',
      'ok_continue': 'OK, Continue',
      'error_business_name': 'Please enter your business name!',
      'error_phone': 'Please enter a valid 9-digit phone number!',
      'need_employee':
          'Please add at least one employee, or tap "Skip for now".',
      'exit_title': 'Do you want to exit?',
      'yes': 'Yes',
      'no': 'No',
      'test_connected': 'Test: Mark Connected',
    },
  };

  String _t(String key) => texts[widget.language]![key]!;

  @override
  void initState() {
    super.initState();
    _businessNameController = TextEditingController(text: widget.businessName);
    _employees.add({'controller': TextEditingController(), 'status': 'input'});
  }

  @override
  void dispose() {
    _businessNameController.dispose();
    for (var emp in _employees) {
      (emp['controller'] as TextEditingController).dispose();
    }
    super.dispose();
  }

  void _showSnack(String message, {Color color = AppColors.error}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(color: AppColors.white)),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  void _sendRequest(int index) {
    TextEditingController controller = _employees[index]['controller'];
    String phone = controller.text.trim();
    if (phone.startsWith('0')) phone = phone.substring(1);

    if (phone.length != 9) {
      _showSnack(_t('error_phone'));
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _employees[index]['status'] = 'pending';
    });
  }

  void _cancelRequest(int index) {
    setState(() {
      _employees[index]['status'] = 'input';
    });
  }

  void _markConnectedForTesting(int index) {
    setState(() {
      _employees[index]['status'] = 'connected';
    });
  }

  void _addEmployeeSlot() {
    if (_employees.length < 2) {
      setState(() {
        _employees.add({
          'controller': TextEditingController(),
          'status': 'input',
        });
      });
    } else {
      _showPremiumDialog();
    }
  }

  void _showPremiumDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('⭐', style: TextStyle(fontSize: 34)),
            const SizedBox(height: 8),
            Text(
              _t('premium_title'),
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.black,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        content: Text(
          _t('premium_message'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13.5,
            height: 1.5,
            color: AppColors.greyDark,
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              _t('later'),
              style: const TextStyle(color: AppColors.greyDark),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _openPremiumFlow();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.blue,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              _t('premium_subscribe'),
              style: const TextStyle(
                color: AppColors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openPremiumFlow() {
    showUpgradeBottomSheet(
      context: context,
      isAmharic: widget.language == 'አማርኛ',
      onSeePlans: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => PaymentPremiumPage(
              isAmharic: widget.language == 'አማርኛ',
              onFinished: () => Navigator.of(context).pop(),
            ),
          ),
        );
      },
    );
  }

  void _showSkipWarningDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          _t('skip_title'),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: AppColors.black,
          ),
        ),
        content: Text(
          _t('skip_message'),
          style: const TextStyle(
            fontSize: 13.5,
            height: 1.5,
            color: AppColors.greyDark,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              _t('skip_back'),
              style: const TextStyle(color: AppColors.greyDark),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _goToMainScreen();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.blue,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              _t('skip_continue'),
              style: const TextStyle(
                color: AppColors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _onSkipPressed() {
    if (_businessNameController.text.trim().isEmpty) {
      _showSnack(_t('error_business_name'));
      return;
    }
    _showSkipWarningDialog();
  }

  void _onContinuePressed() {
    if (_businessNameController.text.trim().isEmpty) {
      _showSnack(_t('error_business_name'));
      return;
    }

    bool hasEmployee = _employees.any(
      (e) => e['status'] == 'pending' || e['status'] == 'connected',
    );
    if (!hasEmployee) {
      _showSnack(_t('need_employee'), color: AppColors.black);
      return;
    }

    _goToMainScreen();
  }

  void _goToMainScreen() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => OwnerMainScreen(
          language: widget.language,
          businessName: _businessNameController.text.trim(),
          ownerName: widget.ownerName,
        ),
      ),
    );
  }

  Future<bool> _onWillPop() async {
    return (await showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: AppColors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
            title: Text(
              _t('exit_title'),
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.black,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(
                  _t('no'),
                  style: TextStyle(color: AppColors.greyDark, fontSize: 16),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(
                  _t('yes'),
                  style: TextStyle(
                    color: AppColors.error,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
        )) ??
        false;
  }

  Widget _sectionCard({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _buildBusinessNameCard() {
    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '🏢 ${_t('business_name_title')}',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _businessNameController,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: AppColors.blue,
            ),
            decoration: InputDecoration(
              hintText: _t('business_name_hint'),
              hintStyle: const TextStyle(
                color: AppColors.greyMedium,
                fontWeight: FontWeight.w400,
                fontSize: 14,
              ),
              filled: true,
              fillColor: AppColors.greyBackground,
              contentPadding: const EdgeInsets.symmetric(
                vertical: 14,
                horizontal: 14,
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
                borderSide: const BorderSide(
                  color: AppColors.greyDark,
                  width: 1.8,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmployeeInputRow(int index) {
    TextEditingController controller = _employees[index]['controller'];
    return Column(
      children: [
        TextField(
          controller: controller,
          keyboardType: TextInputType.phone,
          maxLength: 10,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(
            color: AppColors.greyDark,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.5,
            fontSize: 16,
          ),
          decoration: InputDecoration(
            counterText: '',
            hintText: _t('employee_hint'),
            hintStyle: const TextStyle(
              color: AppColors.greyMedium,
              fontWeight: FontWeight.w500,
              letterSpacing: 0,
              fontSize: 16,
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
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          height: 46,
          decoration: BoxDecoration(
            color: AppColors.blue,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _sendRequest(index),
              child: Center(
                child: Text(
                  _t('send_request'),
                  style: const TextStyle(
                    color: AppColors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusCard(int index, {required bool isConnected}) {
    TextEditingController controller = _employees[index]['controller'];
    String phone = controller.text.trim();
    if (phone.startsWith('0')) phone = phone.substring(1);
    Color bgColor = isConnected
        ? AppColors.success.withValues(alpha: 0.08)
        : AppColors.pending.withValues(alpha: 0.08);
    Color borderColor = isConnected ? AppColors.success : AppColors.pending;
    String statusLabel = isConnected
        ? _t('connected_status')
        : _t('pending_status');
    String desc = isConnected ? _t('connected_desc') : _t('pending_desc');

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
            desc,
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
                  onPressed: () => _cancelRequest(index),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Text(
                    _t('cancel_request'),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => _markConnectedForTesting(index),
                  child: Text(
                    _t('test_connected'),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.greyMedium,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildEmployeeSection() {
    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '👤 ${_t('employee_section_title')}',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _t('employee_section_subtitle'),
            style: const TextStyle(fontSize: 12.5, color: AppColors.greyDark),
          ),
          const SizedBox(height: 16),
          ...List.generate(_employees.length, (index) {
            String status = _employees[index]['status'];
            Widget entryWidget;
            if (status == 'input') {
              entryWidget = _buildEmployeeInputRow(index);
            } else if (status == 'pending') {
              entryWidget = _buildStatusCard(index, isConnected: false);
            } else {
              entryWidget = _buildStatusCard(index, isConnected: true);
            }
            return Padding(
              padding: EdgeInsets.only(
                bottom: index == _employees.length - 1 ? 0 : 16,
              ),
              child: entryWidget,
            );
          }),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        backgroundColor: AppColors.white,
        body: SafeArea(
          child: Column(
            children: [
              // ***** Header: Back + Logo + PayBirr + "ለጊዜው ዝለል" (Skip) በቀኝ በኩል ከላይ *****
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: AppColors.blue),
                      onPressed: () async {
                        if (await _onWillPop()) Navigator.pop(context);
                      },
                    ),
                    const SizedBox(width: 4),
                    Image.asset(
                      'assets/logo.png',
                      width: 32,
                      height: 32,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(width: 8),
                    RichText(
                      text: const TextSpan(
                        children: [
                          TextSpan(
                            text: 'Pay',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppColors.blue,
                            ),
                          ),
                          TextSpan(
                            text: 'Birr',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppColors.success,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    // ✅ "ለጊዜው ዝለል" በቀኝ በኩል ከላይ ጫፍ ላይ ገብቷል
                    TextButton(
                      onPressed: _onSkipPressed,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                      ),
                      child: Text(
                        _t('skip'),
                        style: const TextStyle(
                          color: AppColors.blue,
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // ***** ዋናው scroll የሚደረግ ይዘት *****
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                  child: Column(
                    children: [
                      _buildBusinessNameCard(),
                      const SizedBox(height: 18),
                      _buildEmployeeSection(),
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: _addEmployeeSlot,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.blue,
                          side: const BorderSide(color: AppColors.blue),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          minimumSize: const Size(double.infinity, 0),
                        ),
                        icon: const Icon(Icons.add),
                        label: Text(
                          _t('add_employee'),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // ***** ከታች ቋሚ የሆነው "እሺ ቀጥል" ቁልፍ *****
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Container(
                  width: double.infinity,
                  height: 55,
                  decoration: BoxDecoration(
                    color: AppColors.blue,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.blue.withValues(alpha: 0.25),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: _onContinuePressed,
                      child: Center(
                        child: Text(
                          _t('ok_continue'),
                          style: const TextStyle(
                            color: AppColors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
