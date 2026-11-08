/// §19 (owner 2026-11-07): the server state of an owner's shop.
///
/// `setup`     — created so invitations can be sent; no payment work yet.
/// `active`    — Continue/Skip confirmed, or an employee accepted. Final.
/// `abandoned` — the owner went back from an unfinished setup.
/// A shop document without the field is from before §19 and is active.
enum ShopSetupState { setup, active, abandoned }

ShopSetupState shopSetupStateOf(Map<String, dynamic>? data) {
  switch (data?['setupState']) {
    case 'setup':
      return ShopSetupState.setup;
    case 'abandoned':
      return ShopSetupState.abandoned;
    default:
      return ShopSetupState.active;
  }
}

/// What Back on the owner's setup page does before asking the server.
enum SetupBackStep {
  /// Only a shop name was typed: back to role choice at once.
  leaveNow,

  /// A shop record exists: confirm, then the server decides.
  confirmLeave,

  /// An invitation is still waiting: it must be cancelled first.
  cancelInvitesFirst,

  /// An employee joined: the shop is approved, there is no way back.
  shopApproved,
}

SetupBackStep setupBackStep({
  required bool shopCreated,
  required bool anyPending,
  required bool anyConnected,
}) {
  if (anyConnected) return SetupBackStep.shopApproved;
  if (anyPending) return SetupBackStep.cancelInvitesFirst;
  return shopCreated ? SetupBackStep.confirmLeave : SetupBackStep.leaveNow;
}

/// Answer of the server when the owner leaves an unfinished setup.
enum SetupLeave { done, pendingInvites, active, network, refused }

/// What Skip on the setup page asks first (owner 2026-11-08).
enum SkipPrompt {
  /// An employee joined: no warning, Skip finishes like Continue.
  none,

  /// Only waiting invitations: they move on to the Employees page.
  invitesWaiting,

  /// Nobody invited: the old "you have not added an employee" warning.
  noEmployee,
}

SkipPrompt skipPrompt({required bool anyConnected, required bool anyPending}) {
  if (anyConnected) return SkipPrompt.none;
  return anyPending ? SkipPrompt.invitesWaiting : SkipPrompt.noEmployee;
}

/// `+2519xxxxxxxx` → `9xxxxxxxx`: the setup page field shows the 9 digits
/// after its fixed "+251".
String phoneDigitsOf(String international) =>
    international.startsWith('+251') && international.length == 13
    ? international.substring(4)
    : international;
