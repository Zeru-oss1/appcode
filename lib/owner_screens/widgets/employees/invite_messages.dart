import '../../../services/firebase_service.dart';

/// Owner-side text for a [FirebaseService.createConnectionRequest] result,
/// shared by the employees page and the first-run dashboard.
/// null = the invitation was sent (the result is its id).
/// [aboutPhone] = the owner should change the number (field marked red).
({String text, bool aboutPhone})? inviteFailureText(
  String? result,
  bool isAmharic,
) {
  String t(String am, String en) => isAmharic ? am : en;
  switch (result) {
    case null:
      return (
        text: t(
          'ስህተት ተፈጥሯል፣ እባክዎ እንደገና ይሞክሩ',
          'An error occurred, please try again',
        ),
        aboutPhone: false,
      );
    case FirebaseService.inviteSelfConnected:
      return (
        text: t(
          'ይህ ሰራተኛ አስቀድሞ ከእርስዎ ጋር ተገናኝቷል',
          'This employee is already connected to you',
        ),
        aboutPhone: true,
      );
    case FirebaseService.inviteOtherConnected:
      return (
        text: t(
          'ይህ ሰራተኛ ከሌላ ባለቤት ጋር ተገናኝቷል',
          'This employee is already connected to another owner',
        ),
        aboutPhone: true,
      );
    case FirebaseService.inviteNotEligible:
      // Neutral on purpose: never says whose number it is.
      return (
        text: t(
          'ይህ ቁጥር እንደ ሰራተኛ ሊጋበዝ አይችልም (ኮድ E2)።',
          'This number cannot be invited as an employee (code E2).',
        ),
        aboutPhone: true,
      );
    case FirebaseService.inviteTooMany:
      return (
        text: t(
          'ይህ ሰራተኛ ብዙ ግብዣዎች አሉት። ሰራተኛው የማይፈልጋቸውን ግብዣዎች ውድቅ እስኪያደርግ ይጠብቁ፣ ከዚያ እንደገና ይሞክሩ።',
          'This employee has too many invitations. Wait until the employee declines the ones not wanted, then try again.',
        ),
        aboutPhone: true,
      );
    case FirebaseService.inviteLookupLimit:
      final m = FirebaseService.lookupWaitMinutes;
      // null = the phone clock disagrees with the server: no minute number.
      return (
        text: m == null
            ? t(
                'በአጭር ጊዜ ብዙ ስልክ ቁጥሮችን ሞክረዋል (በሰዓት 5)። እባክዎ ትንሽ ቆይተው (ቢበዛ በአንድ ሰዓት ውስጥ) እንደገና ይሞክሩ።',
                'You have tried many phone numbers in a short time (5 per hour). Please try again later (within one hour).',
              )
            : t(
                'በአጭር ጊዜ ብዙ ስልክ ቁጥሮችን ሞክረዋል (በሰዓት 5)። እባክዎ ከ$m ደቂቃ በኋላ እንደገና ይሞክሩ።',
                'You have tried many phone numbers in a short time (5 per hour). Please try again in $m minutes.',
              ),
        aboutPhone: false,
      );
    case FirebaseService.inviteCheckFailed:
      final c = FirebaseService.inviteCheckCode;
      // Known cause: said in plain words (owner 2026-11-06).
      if (c == 'L2') {
        return (
          text: t(
            'ይህ የእርስዎ ስልክ ቁጥር በሰራተኛነት ተመዝግቧል። በህጉ መሰረት ሰራተኛ ባለቤት መሆን ስለማይችል ሰራተኛ መጋበዝ አይችሉም። ሱቅ ለመክፈት በሰራተኛነት ያልተመዘገበ ሌላ ስልክ ቁጥር ይጠቀሙ። (ኮድ L2)',
            'Your phone number is registered as an employee. By the rules an employee cannot be an owner, so you cannot invite employees. To run a shop, use another phone number that is not registered as an employee. (code L2)',
          ),
          aboutPhone: false,
        );
      }
      return (
        text: t(
          'ቁጥሩን ማረጋገጥ አልተቻለም (ኮድ $c)። እባክዎ ትንሽ ቆይተው እንደገና ይሞክሩ፤ ከቀጠለ ይህን ኮድ ለድጋፍ ይንገሩ።',
          'Could not check this number (code $c). Please try again shortly; if it continues, tell support this code.',
        ),
        aboutPhone: false,
      );
    case FirebaseService.inviteNetworkError:
      return (
        text: t(
          'ኢንተርኔት ደካማ ነው ወይም የለም። እባክዎ ኔትዎርክዎን አስተካክለው እንደገና ይሞክሩ።',
          'Weak or no internet. Please check your network and try again.',
        ),
        aboutPhone: false,
      );
    case 'SELF_CONNECTION':
      return (
        text: t(
          'የራስዎን ስልክ ቁጥር እንደ ሰራተኛ መጋበዝ አይችሉም',
          'You cannot invite your own phone number',
        ),
        aboutPhone: true,
      );
    default:
      // Only a real invitation id is "sent"; an unknown code never is.
      if (RegExp(r'^[A-Z]+(_[A-Z]+)*$').hasMatch(result ?? '')) {
        return (
          text: t(
            'ስህተት ተፈጥሯል፣ እባክዎ እንደገና ይሞክሩ',
            'An error occurred, please try again',
          ),
          aboutPhone: false,
        );
      }
      return null;
  }
}
