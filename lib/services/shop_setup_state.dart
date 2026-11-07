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

/// `+2519xxxxxxxx` → `09xxxxxxxx` (how the setup page shows a number).
String localPhoneOf(String international) =>
    international.startsWith('+251') && international.length == 13
    ? '0${international.substring(4)}'
    : international;
