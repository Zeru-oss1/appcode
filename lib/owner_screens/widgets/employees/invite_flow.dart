import '../../../services/app_session.dart';
import '../../../services/firebase_service.dart';
import '../../../services/input_validator.dart';
import 'invite_messages.dart';

/// Result of one "invite this number" attempt, shared by the employees page
/// (AddEmployeePage) and the first-run OwnerDashboardPage so both decide and
/// say the same thing (owner 2026-11-07).
class InviteOutcome {
  final InviteKind kind;
  final String message;
  final bool aboutPhone;
  final String connectionId;

  const InviteOutcome.sent({this.connectionId = ''})
    : kind = InviteKind.sent,
      message = '',
      aboutPhone = false;
  const InviteOutcome.alreadyPending({this.connectionId = ''})
    : kind = InviteKind.alreadyPending,
      message = '',
      aboutPhone = false;
  const InviteOutcome.failed(this.message, {this.aboutPhone = false})
    : kind = InviteKind.failed,
      connectionId = '';

  bool get sent => kind != InviteKind.failed;
}

enum InviteKind { sent, alreadyPending, failed }

/// 09…, 9… and +2519… / 2519… are the same number → '+2519XXXXXXXX';
/// null when it is not a valid Ethiopian mobile number.
String? normalizeInvitePhone(String raw) {
  final text = raw.trim();
  if (!InputValidator.isValidEthiopianPhone(text)) return null;
  return InputValidator.formatPhoneInternational(text);
}

String inviteSentText(bool am) => am
    ? 'ግብዣ ተልኳል። ሰራተኛው PayBirr ከፍቶ እስኪቀበል በመጠባበቅ ላይ ይሆናል።'
    : 'Invitation sent. It stays pending until the employee opens PayBirr and accepts.';

String inviteAlreadyPendingText(bool am) => am
    ? 'ለዚህ ቁጥር የላኩት ግብዣ አሁንም በመጠባበቅ ላይ ነው። ሰራተኛው PayBirr ከፍቶ እስኪቀበል ይጠብቁ።'
    : 'Your invitation to this number is still pending. Wait until the employee opens PayBirr and accepts.';

/// Maps a [FirebaseService.createConnectionRequest] result. Only a real
/// invitation id counts as sent; any code, null or unknown answer fails.
InviteOutcome inviteOutcomeFor(
  String? result, {
  required bool existing,
  required bool isAmharic,
}) {
  final failure = inviteFailureText(result, isAmharic);
  if (failure != null) {
    return InviteOutcome.failed(failure.text, aboutPhone: failure.aboutPhone);
  }
  return existing
      ? InviteOutcome.alreadyPending(connectionId: result!)
      : InviteOutcome.sent(connectionId: result!);
}

String _t(bool am, String a, String e) => am ? a : e;

/// The one invite flow. [resolveBusinessId] differs per page: the dashboard
/// creates the shop first (createOwnerBusiness reuses an existing one, so a
/// retry never makes a second shop); the employees page only looks it up.
/// It may throw [RoleLockException]; the caller shows the role message.
/// A sign-out / account switch while waiting never touches the next
/// session and never reports this account's result.
Future<InviteOutcome> sendEmployeeInvitation({
  required bool isAmharic,
  required String rawPhone,
  required String ownerName,
  required String shopName,
  required Future<String?> Function(String uid, String ownerPhone)
  resolveBusinessId,
  String? employeeDisplayName,
  String? role,
}) async {
  final am = isAmharic;
  final user = FirebaseService.currentUser;
  if (user == null) {
    return InviteOutcome.failed(_t(am, 'እባክዎ እንደገና ይግቡ', 'Please login again'));
  }
  final phone = normalizeInvitePhone(rawPhone);
  if (phone == null) {
    return InviteOutcome.failed(
      _t(am, 'ትክክለኛ ስልክ ቁጥር ያስገቡ', 'Please enter a valid phone number'),
      aboutPhone: true,
    );
  }
  final uid = user.uid;
  final generation = AppSession.scopeGeneration;
  bool sameSession() =>
      FirebaseService.currentUserId == uid &&
      AppSession.scopeGeneration == generation;
  final sessionGone = InviteOutcome.failed(
    _t(am, 'እባክዎ እንደገና ይግቡ', 'Please login again'),
  );

  final ownerPhone = await FirebaseService.getOwnerPhone(uid);
  if (!sameSession()) return sessionGone;
  if (ownerPhone == null || ownerPhone.isEmpty) {
    return InviteOutcome.failed(
      _t(am, 'የስልክ ቁጥር አልተገኘም', 'Phone number not found'),
    );
  }
  // Checked before any write; the service repeats it (SELF_CONNECTION).
  if (normalizeInvitePhone(ownerPhone) == phone) {
    return inviteOutcomeFor('SELF_CONNECTION', existing: false, isAmharic: am);
  }

  final businessId = await resolveBusinessId(uid, ownerPhone);
  if (!sameSession()) return sessionGone;
  if (businessId == null || businessId.isEmpty) {
    return InviteOutcome.failed(
      _t(
        am,
        'ሰራተኛውን መጋበዝ አልተቻለም፦ ኢንተርኔት ደካማ ነው ወይም የለም። እባክዎ ኔትዎርክዎን አስተካክለው እንደገና ይሞክሩ።',
        'Could not invite: weak or no internet. Please check your network and try again.',
      ),
    );
  }
  if (businessId != AppSession.businessId) {
    AppSession.businessId = businessId;
    await AppSession.save();
    if (!sameSession()) return sessionGone;
  }

  final result = await FirebaseService.createConnectionRequest(
    ownerUid: uid,
    ownerName: ownerName,
    ownerBusinessName: InputValidator.sanitizeBusinessName(shopName),
    ownerPhoneNumber: ownerPhone,
    employeePhoneNumber: phone,
    employeeDisplayName: employeeDisplayName,
    role: role,
  );
  if (!sameSession()) return sessionGone;
  return inviteOutcomeFor(
    result,
    existing: FirebaseService.lastInviteExisting,
    isAmharic: am,
  );
}
