// O131 (owner 2026-11-19): a pull-to-refresh on the employee Home asks the
// server only for what is not known yet. Pure check of that decision.
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/services/employee_entitlement_scope.dart';

void main() {
  test('listener attached, invitation and time known = nothing extra asked', () {
    final plan = employeePullPlan(
      scopeLive: true,
      invitationKnown: true,
      clockTrusted: true,
    );
    expect(plan.checkConnection, isFalse);
    expect(plan.readInvitation, isFalse);
    expect(plan.syncClock, isFalse);
  });

  test('no live listener = the pull asks the server as before', () {
    final plan = employeePullPlan(
      scopeLive: false,
      invitationKnown: true,
      clockTrusted: true,
    );
    // Owner 2026-11-08: a removed employee is told on pull-to-refresh.
    expect(plan.checkConnection, isTrue);
    // A kept invitation is not trusted without the live listener.
    expect(plan.readInvitation, isTrue);
    expect(plan.syncClock, isFalse);
  });

  test('invitation not read yet in this session = read it', () {
    final plan = employeePullPlan(
      scopeLive: true,
      invitationKnown: false,
      clockTrusted: true,
    );
    expect(plan.checkConnection, isFalse);
    expect(plan.readInvitation, isTrue);
  });

  test('server time not known yet = ask for it', () {
    final plan = employeePullPlan(
      scopeLive: true,
      invitationKnown: true,
      clockTrusted: false,
    );
    expect(plan.syncClock, isTrue);
    expect(plan.checkConnection, isFalse);
    expect(plan.readInvitation, isFalse);
  });

  test('nothing known and no listener = everything is asked', () {
    final plan = employeePullPlan(
      scopeLive: false,
      invitationKnown: false,
      clockTrusted: false,
    );
    expect(plan.checkConnection, isTrue);
    expect(plan.readInvitation, isTrue);
    expect(plan.syncClock, isTrue);
  });
}
