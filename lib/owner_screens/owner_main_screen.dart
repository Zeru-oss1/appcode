import 'package:flutter/material.dart';
import '../core/core/app_colors.dart';
import 'today_payments_page.dart';
import 'manage_employees_page.dart';
import 'payment_premium_page.dart';
import 'notifications_log_page.dart';
import 'owner_more_page.dart';
import 'widgets/owner_drawer.dart';
import 'widgets/premium/upgrade_bottom_sheet.dart';

class OwnerMainScreen extends StatefulWidget {
  final String language;
  final String businessName;
  final String ownerName;

  const OwnerMainScreen({
    super.key,
    required this.language,
    this.businessName = 'የቢዝነስ አካውንት',
    this.ownerName = 'ባለቤት',
  });

  @override
  State<OwnerMainScreen> createState() => _OwnerMainScreenState();
}

class _OwnerMainScreenState extends State<OwnerMainScreen> {
  int _selectedIndex = 0;
  late String _currentLanguage;

  static const Color primaryColor = AppColors.blue;
  static const Color secondaryColor = AppColors.blue;
  static const Color pageBgColor = AppColors.greyBackground;

  final int _announcementCount = 2;

  @override
  void initState() {
    super.initState();
    _currentLanguage = widget.language;
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  void _openPremiumFlow(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PaymentPremiumPage(
          isAmharic: _currentLanguage == 'አማርኛ',
          onFinished: () {
            Navigator.of(context).pop();
            _onItemTapped(0);
          },
        ),
      ),
    );
  }

  void _showUpgradeTeaser(BuildContext context) {
    showUpgradeBottomSheet(
      context: context,
      isAmharic: _currentLanguage == 'አማርኛ',
      onSeePlans: () => _openPremiumFlow(context),
    );
  }

  Future<bool> _onWillPop() async {
    bool isAmharic = _currentLanguage == 'አማርኛ';
    return (await showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: AppColors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
            title: Text(
              isAmharic ? 'ከአፕሊኬሽኑ መውጣት ይፈልጋሉ?' : 'Exit the Application?',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.black,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(
                  isAmharic ? 'አይ' : 'No',
                  style: const TextStyle(
                    color: AppColors.greyDark,
                    fontSize: 16,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(
                  isAmharic ? 'አዎ' : 'Yes',
                  style: const TextStyle(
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

  Widget _navIcon(IconData icon, int index) {
    bool isSelected = _selectedIndex == index;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: isSelected
            ? primaryColor.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Icon(icon, size: isSelected ? 25 : 23),
    );
  }

  void _showAppAnnouncements(BuildContext context) {
    bool isAmharic = _currentLanguage == 'አማርኛ';
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(20),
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
            const SizedBox(height: 16),
            Text(
              isAmharic ? 'የአፑ ማሳወቂያዎች' : 'App Announcements',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 17,
                color: AppColors.black,
              ),
            ),
            const SizedBox(height: 14),
            _announcementTile(
              icon: Icons.rocket_launch_outlined,
              title: isAmharic ? 'PayBirr ተሻሽሏል!' : 'PayBirr has been updated!',
              subtitle: isAmharic
                  ? 'አዲስ ገፅታዎችን ይመልከቱ'
                  : 'Check out the new features',
            ),
            _announcementTile(
              icon: Icons.campaign_outlined,
              title: isAmharic ? 'እንኳን ደህና መጡ' : 'Welcome to PayBirr',
              subtitle: isAmharic
                  ? 'የክፍያ ማሳወቂያዎን ማስተዳደር ጀምረዋል'
                  : "You've started managing your payment notifications",
            ),
          ],
        ),
      ),
    );
  }

  Widget _announcementTile({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: pageBgColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: primaryColor, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: AppColors.black,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.greyDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isAmharic = _currentLanguage == 'አማርኛ';

    final List<Widget> pages = [
      TodayPaymentsPage(
        isAmharic: isAmharic,
        onGoToEmployees: () => _onItemTapped(1),
        onGoToPremium: () => _openPremiumFlow(context),
        onGoToMessages: () => _onItemTapped(2),
      ),
      ManageEmployeesPage(
        isAmharic: isAmharic,
        businessName: widget.businessName,
        onGoToPremium: () => _openPremiumFlow(context),
        onGoToMessages: () => _onItemTapped(2),
      ),
      NotificationsLogPage(isAmharic: isAmharic),
      OwnerMorePage(
        isAmharic: isAmharic,
        businessName: widget.businessName,
        ownerName: widget.ownerName,
        currentLanguage: _currentLanguage,
        onLanguageChanged: (lang) => setState(() => _currentLanguage = lang),
        onGoToHome: () => _onItemTapped(0),
        onGoToPremium: () => _openPremiumFlow(context),
      ),
    ];

    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        backgroundColor: pageBgColor,
        appBar: AppBar(
          backgroundColor: _selectedIndex == 0
              ? Colors.transparent
              : AppColors.white,
          elevation: _selectedIndex == 0 ? 0 : 2,
          shadowColor: AppColors.black.withValues(alpha: 0.1),
          centerTitle: _selectedIndex != 0,
          flexibleSpace: _selectedIndex == 0
              ? Container(decoration: const BoxDecoration(color: primaryColor))
              : null,
          title: _selectedIndex == 0
              ? Text(
                  widget.businessName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppColors.white,
                    fontSize: 20,
                  ),
                  overflow: TextOverflow.ellipsis,
                )
              : Text(
                  _selectedIndex == 1
                      ? (isAmharic ? 'ሰራተኞች ማስተዳደሪያ' : 'Manage Employees')
                      : (_selectedIndex == 2
                            ? (isAmharic ? 'የክፍያ መልዕክቶች' : 'Payment Messages')
                            : (isAmharic ? 'ተጨማሪ' : 'More')),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: primaryColor,
                    fontSize: 19,
                  ),
                ),
          iconTheme: IconThemeData(
            color: _selectedIndex == 0 ? AppColors.white : primaryColor,
          ),
          leading: _selectedIndex == 0
              ? Builder(
                  builder: (context) {
                    return Padding(
                      padding: const EdgeInsets.all(10.0),
                      child: GestureDetector(
                        onTap: () => Scaffold.of(context).openDrawer(),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.white.withValues(alpha: 0.22),
                            border: Border.all(
                              color: AppColors.white.withValues(alpha: 0.5),
                              width: 1.2,
                            ),
                          ),
                          padding: const EdgeInsets.all(6),
                          child: const Icon(
                            Icons.person,
                            color: AppColors.white,
                            size: 22,
                          ),
                        ),
                      ),
                    );
                  },
                )
              : Builder(
                  builder: (context) {
                    return IconButton(
                      icon: const Icon(Icons.menu),
                      onPressed: () => Scaffold.of(context).openDrawer(),
                    );
                  },
                ),
          actions: [
            if (_selectedIndex == 0) ...[
              IconButton(
                onPressed: () => _showAppAnnouncements(context),
                icon: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Icon(
                      Icons.notifications_none_rounded,
                      color: AppColors.white,
                      size: 25,
                    ),
                    if (_announcementCount > 0)
                      Positioned(
                        top: -3,
                        right: -3,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          constraints: const BoxConstraints(
                            minWidth: 16,
                            minHeight: 16,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.pending,
                            shape: BoxShape.circle,
                            border: Border.all(color: primaryColor, width: 1.5),
                          ),
                          child: Text(
                            '$_announcementCount',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 8.0,
                  horizontal: 4.0,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.white.withValues(alpha: 0.4),
                      width: 1.5,
                    ),
                  ),
                  child: TextButton.icon(
                    onPressed: () => _showUpgradeTeaser(context),
                    icon: const Icon(
                      Icons.workspace_premium_rounded,
                      color: Colors.amber,
                      size: 18,
                    ),
                    label: Text(
                      isAmharic ? 'ያሳድጉ' : 'Premium',
                      style: const TextStyle(
                        color: AppColors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),

        drawer: buildOwnerDrawer(
          context: context,
          isAmharic: isAmharic,
          ownerName: widget.ownerName,
          businessName: widget.businessName,
          onLogout: () => Navigator.pop(context),
          onGoToPremium: () => _showUpgradeTeaser(context),
        ),

        body: pages[_selectedIndex],

        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: AppColors.white,
            boxShadow: [
              BoxShadow(
                color: AppColors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: BottomNavigationBar(
            currentIndex: _selectedIndex,
            onTap: _onItemTapped,
            type: BottomNavigationBarType.fixed,
            backgroundColor: AppColors.white,
            selectedItemColor: primaryColor,
            unselectedItemColor: AppColors.greyMedium,
            selectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.normal,
              fontSize: 11,
            ),
            elevation: 0,
            items: [
              BottomNavigationBarItem(
                icon: _navIcon(Icons.home_filled, 0),
                label: isAmharic ? 'ዋና ገፅ' : 'Home',
              ),
              BottomNavigationBarItem(
                icon: _navIcon(Icons.people_alt_rounded, 1),
                label: isAmharic ? 'ሰራተኞች' : 'Employees',
              ),
              BottomNavigationBarItem(
                icon: _navIcon(Icons.chat_bubble_rounded, 2),
                label: isAmharic ? 'መልዕክቶች' : 'Messages',
              ),
              BottomNavigationBarItem(
                icon: _navIcon(Icons.grid_view_rounded, 3),
                label: isAmharic ? 'ተጨማሪ' : 'More',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
