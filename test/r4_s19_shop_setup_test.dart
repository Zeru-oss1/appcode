import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/services/shop_setup_state.dart';

/// §19 (owner 2026-11-07): shop setup vs approved shop, and Back.
void main() {
  group('shop state from the server document', () {
    test('a shop from before §19 (no field) is active, never "setup"', () {
      expect(shopSetupStateOf({'businessName': 'Ab shop'}), ShopSetupState.active);
      expect(shopSetupStateOf(null), ShopSetupState.active);
    });
    test('setup / active / abandoned are read as written', () {
      expect(shopSetupStateOf({'setupState': 'setup'}), ShopSetupState.setup);
      expect(shopSetupStateOf({'setupState': 'active'}), ShopSetupState.active);
      expect(
        shopSetupStateOf({'setupState': 'abandoned'}),
        ShopSetupState.abandoned,
      );
    });
  });

  group('Back on the setup page', () {
    test('only a name typed: back at once, no warning', () {
      expect(
        setupBackStep(shopCreated: false, anyPending: false, anyConnected: false),
        SetupBackStep.leaveNow,
      );
    });
    test('a waiting invitation must be cancelled first', () {
      expect(
        setupBackStep(shopCreated: true, anyPending: true, anyConnected: false),
        SetupBackStep.cancelInvitesFirst,
      );
    });
    test('a joined employee: the shop is approved (also with a waiting one)', () {
      expect(
        setupBackStep(shopCreated: true, anyPending: true, anyConnected: true),
        SetupBackStep.shopApproved,
      );
    });
    test('shop record, nothing waiting: confirm, then the server decides', () {
      expect(
        setupBackStep(shopCreated: true, anyPending: false, anyConnected: false),
        SetupBackStep.confirmLeave,
      );
    });
  });

  test('restored invitation shows the number as typed (09…)', () {
    expect(localPhoneOf('+251912345678'), '0912345678');
    expect(localPhoneOf('0912345678'), '0912345678');
  });
}
