import '../../../services/firebase_service.dart' show ConnectionChange;

/// What the owner chose on an employee row.
enum EmployeeRowAction { pause, resume, cancel, remove }

/// Upper bound for one owner employee action shown with a spinner (pause /
/// resume, remove, cancel request, Save on the edit page). The server calls
/// keep their own shorter timeouts (FirebaseService: 8 s + 2 s); this only
/// guarantees the spinner ends even if an answer never arrives. A timeout
/// does not cancel a write that was already sent.
const Duration kEmployeeActionTimeout = Duration(seconds: 15);

/// The action timed out or the phone is offline: nothing is known yet.
String slowInternetText(bool isAmharic) => isAmharic
    ? 'ኢንተርኔት ቀርፋፋ ነው ወይም የለም። ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ።'
    : 'Internet is slow or unavailable. Check your connection and try again.';

/// Pause / resume timed out: the change may still apply on the server.
String pauseUnconfirmedText(bool isAmharic) => isAmharic
    ? 'ለውጡ መቀመጡን ማረጋገጥ አልተቻለም። ኢንተርኔትዎን አረጋግጠው የሰራተኛውን ሁኔታ ይመልከቱ።'
    : "Could not confirm the change was saved. Check your internet and the employee's status.";

/// SnackBar action that runs the same action again.
String retryActionLabel(bool isAmharic) => isAmharic ? 'እንደገና ሞክር' : 'Retry';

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
