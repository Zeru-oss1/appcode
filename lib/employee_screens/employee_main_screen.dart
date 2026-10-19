import 'package:flutter/material.dart';
import '../core/core/app_colors.dart';
import 'drawer/employee_drawer.dart';
import 'employee_main_screen/employee_home_tab.dart';
import 'history/employee_history_page.dart';
import 'more/employee_more_page.dart';
import '../shared/more/help/shared_report_problem_sheet.dart';

class EmployeeMainScreen extends StatefulWidget {
  final String language;
  final String businessName;
  final String employeeName;
  final String employeePhone;

  const EmployeeMainScreen({
    super.key,
    required this.language,
    required this.businessName,
    required this.employeeName,
    required this.employeePhone,
  });

  @override
  State<EmployeeMainScreen> createState() => _EmployeeMainScreenState();
}

class _EmployeeMainScreenState extends State<EmployeeMainScreen> {
  late String _currentLanguage;
  int _selectedIndex = 0;

  // TODO(Firebase): ይህን ከ Firestore/Connectivity listener ጋር አገናኝ
  final bool _isOnline = true;

  @override
  void initState() {
    super.initState();
    _currentLanguage = widget.language;
  }

  Future<bool> _onWillPop() async {
    bool isAmharic = _currentLanguage == 'አማርኛ';
    return (await showDialog(
          context: context,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
            title: Text(
              isAmharic ? 'ከአፕሊኬሽኑ መውጣት ይፈልጋሉ?' : 'Exit the Application?',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(
                  isAmharic ? 'አይ' : 'No',
                  style: const TextStyle(color: Colors.grey, fontSize: 16),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(
                  isAmharic ? 'አዎ' : 'Yes',
                  style: const TextStyle(
                    color: Colors.red,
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

  void _showReportSheet(bool isAmharic) {
    showReportProblemSheet(context, isAmharic: isAmharic);
  }

  /// Online/Connecting pill - ሰማያዊው AppBar right corner ላይ
  Widget _buildOnlinePill(bool isAmharic) {
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.circle,
              size: 8,
              color: _isOnline ? Colors.greenAccent.shade400 : Colors.white54,
            ),
            const SizedBox(width: 5),
            Text(
              _isOnline
                  ? (isAmharic ? 'መስመር ላይ' : 'Online')
                  : (isAmharic ? 'በመገናኘት ላይ...' : 'Connecting...'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isAmharic = _currentLanguage == 'አማርኛ';

    final pages = [
      EmployeeHomeTab(
        employeeName: widget.employeeName,
        employeePhone: widget.employeePhone,
        isAmharic: isAmharic,
        onNavigateToHistory: () => setState(() => _selectedIndex = 1),
      ),
      EmployeeHistoryScreen(isAmharic: isAmharic),
      EmployeeMorePage(
        isAmharic: isAmharic,
        currentLanguage: _currentLanguage,
        onLanguageChanged: (lang) => setState(() => _currentLanguage = lang),
      ),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldPop = await _onWillPop();
        if (shouldPop && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.white,
        floatingActionButton: _selectedIndex == 0
            ? FloatingActionButton.extended(
                onPressed: () => _showReportSheet(isAmharic),
                backgroundColor: AppColors.white,
                elevation: 3,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                  side: BorderSide(color: AppColors.greyLight, width: 1.5),
                ),
                icon: const Icon(
                  Icons.flag_outlined,
                  color: AppColors.greyDark,
                  size: 18,
                ),
                label: Text(
                  isAmharic ? 'ችግሮችን ያሳውቁን' : 'Report a Problem',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.greyDark,
                  ),
                ),
              )
            : null,
        appBar: _selectedIndex == 0
            ? AppBar(
                backgroundColor: AppColors.blue,
                elevation: 0,
                leading: Builder(
                  builder: (context) => Padding(
                    padding: const EdgeInsets.all(10.0),
                    child: GestureDetector(
                      onTap: () => Scaffold.of(context).openDrawer(),
                      child: const CircleAvatar(
                        backgroundColor: Colors.white,
                        child: Icon(
                          Icons.badge,
                          color: AppColors.blue,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
                title: Text(
                  widget.businessName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    fontSize: 18,
                  ),
                ),
                actions: [_buildOnlinePill(isAmharic)],
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(30),
                  child: Container(
                    width: double.infinity,
                    color: AppColors.white,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _isOnline ? Icons.check_circle : Icons.refresh,
                          color: AppColors.blue,
                          size: 14,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _isOnline
                              ? (isAmharic
                                    ? 'ከ${widget.businessName} ጋር ተገናኝቷል'
                                    : 'Connected with ${widget.businessName}')
                              : (isAmharic ? 'በመገናኘት ላይ...' : 'Connecting...'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.blue,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : null,
        drawer: EmployeeDrawer(
          fullName: widget.employeeName,
          phoneNumber: widget.employeePhone,
          shopName: widget.businessName,
          ownerName: 'አለሙ ተስፋዬ', // TODO(Firebase): ከ Firestore ባለቤት ስም ጎትት
          ownerPhone:
              '+251 91 123 4567', // TODO(Firebase): ከ Firestore ባለቤት ስልክ ጎትት
          onNavigateToMore: () => setState(() => _selectedIndex = 2),
          isAmharic: isAmharic,
          onResync: () {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  isAmharic ? 'መረጃ እየታደሰ ነው...' : 'Resyncing data...',
                ),
                behavior: SnackBarBehavior.floating,
              ),
            );
          },
        ),
        body: pages[_selectedIndex],
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _selectedIndex,
          onTap: (i) => setState(() => _selectedIndex = i),
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          selectedItemColor: AppColors.blue,
          unselectedItemColor: AppColors.greyMedium,
          selectedLabelStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
          items: [
            BottomNavigationBarItem(
              icon: const Icon(Icons.home_filled),
              label: isAmharic ? 'ዋና ገፅ' : 'Home',
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.history),
              label: isAmharic ? 'ታሪክ' : 'History',
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.more_horiz),
              label: isAmharic ? 'ተጨማሪ' : 'More',
            ),
          ],
        ),
      ),
    );
  }
}
