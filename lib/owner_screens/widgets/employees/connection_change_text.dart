import '../../../services/firebase_service.dart' show ConnectionChange;

/// What the owner chose on an employee row.
enum EmployeeRowAction { pause, resume, cancel, remove }

/// Owner-facing text for the server's answer to [action]. [notSaved] is the
/// generic "try again"; the page may replace it with a more exact reason.
String connectionChangeText(
  EmployeeRowAction action,
  ConnectionChange outcome, {
  required bool isAmharic,
}) {
  String t(String am, String en) => isAmharic ? am : en;
  switch (outcome) {
    case ConnectionChange.saved:
      return switch (action) {
        EmployeeRowAction.pause => t('ሰራተኛው ለጊዜው ቆሟል', 'Employee paused'),
        EmployeeRowAction.resume => t(
          'ሰራተኛው ሥራውን ቀጥሏል',
          'Employee resumed',
        ),
        EmployeeRowAction.cancel => t('ግብዣው ተሰርዟል', 'Invitation cancelled'),
        EmployeeRowAction.remove => t('ሰራተኛው ተወግዷል', 'Employee removed'),
      };
    case ConnectionChange.notSaved:
      return t(
        'አልተቀመጠም — ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ',
        'Not saved — check your internet and try again',
      );
    case ConnectionChange.unknown:
      return t(
        'ለውጡ መቀመጡን ማረጋገጥ አልተቻለም። ኢንተርኔት ሲመለስ የሰራተኛውን ሁኔታ ይመልከቱ',
        "Could not confirm the change was saved. When the internet is back, check the employee's status.",
      );
    case ConnectionChange.stateChanged:
      return t(
        'የሰራተኛው ሁኔታ ተቀይሯል — ዝርዝሩን ይመልከቱ',
        "The employee's status has changed — check the list.",
      );
  }
}
