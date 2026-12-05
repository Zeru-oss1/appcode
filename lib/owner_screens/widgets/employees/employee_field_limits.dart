import 'dart:math' as math;

/// Owner-typed employee labels. Keep in step with firestore.rules
/// (create: employeeDisplayName 1..40, role 1..30; an update may carry an
/// older value up to 100, so an old value can be longer than these).
const int kEmployeeNameMaxLength = 40;
const int kEmployeeRoleMaxLength = 30;

/// The one length rule for the forms, the save paths and the service.
/// UTF-16 length is never smaller than the code point count, so a text that
/// fits here fits the rules whichever of the two they count.
int employeeLabelLength(String text) =>
    math.max(text.length, text.runes.length);

bool employeeLabelFits(String text, int max) => employeeLabelLength(text) <= max;

/// What an edit of the two labels changes, compared with the stored values
/// (both after trimming). Only a changed field is written, and only a
/// changed field is held to the limit: a longer old value stays as it is.
class EmployeeLabelChanges {
  final String name;
  final String role;
  final bool nameChanged;
  final bool roleChanged;

  const EmployeeLabelChanges._(
    this.name,
    this.role,
    this.nameChanged,
    this.roleChanged,
  );

  factory EmployeeLabelChanges.compare({
    required String storedName,
    required String storedRole,
    required String newName,
    required String newRole,
  }) {
    final name = newName.trim();
    final role = newRole.trim();
    return EmployeeLabelChanges._(
      name,
      role,
      name != storedName.trim(),
      role != storedRole.trim(),
    );
  }

  bool get hasChanges => nameChanged || roleChanged;

  /// A changed name must not be empty.
  bool get nameEmpty => nameChanged && name.isEmpty;
  bool get nameTooLong =>
      nameChanged && !employeeLabelFits(name, kEmployeeNameMaxLength);
  bool get roleTooLong =>
      roleChanged && !employeeLabelFits(role, kEmployeeRoleMaxLength);
  bool get isValid => !nameEmpty && !nameTooLong && !roleTooLong;

  /// The connection fields to write: only what changed. An emptied role is
  /// [clearMarker] (the caller's field-delete value), never an empty string.
  Map<String, Object?> toUpdates({required Object clearMarker}) => {
    if (nameChanged) 'employeeDisplayName': name,
    if (roleChanged) 'role': role.isEmpty ? clearMarker : role,
  };
}

/// Counter text built with [employeeLabelLength] (the stock counter counts
/// grapheme clusters, which can differ).
String employeeLabelCounterText(String text, int max) =>
    '${employeeLabelLength(text)}/$max';
