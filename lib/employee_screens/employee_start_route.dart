import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/app_session.dart';
import '../services/firebase_service.dart';
import 'employee_connection/employee_connection_page.dart';
import 'employee_main_screen.dart';

/// Where an unlocked employee lands (PIN / old-PIN / forgot-PIN screens).
/// Owner phone test 2026-11-07: with no known shop the employee main screen
/// flashed ("Connected with …") and then moved to the invitation page. A
/// shop-less employee now goes straight to the invitation page.
Future<Widget> employeeStartPage({required String language}) async {
  final name = AppSession.fullName.isNotEmpty
      ? AppSession.fullName
      : AppSession.employeeName;
  Widget mainScreen() => EmployeeMainScreen(
    language: language,
    businessName: AppSession.businessName.isNotEmpty
        ? AppSession.businessName
        : 'የቢዝነስ አካውንት',
    employeeName: name,
    employeePhone: AppSession.phoneNumber,
  );
  Widget invitations() => EmployeeConnectionPage(
    language: language,
    employeeName: name,
    employeePhone: AppSession.phoneNumber,
  );

  if (AppSession.businessName.isNotEmpty) return mainScreen();
  final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
  if (uid.isEmpty) return invitations();

  // The local shop name can be missing while still connected (older builds
  // wiped it): ask the server once, bounded (same as main.dart start-up).
  EmployeeConnectionCheck? check;
  try {
    check = await FirebaseService.checkEmployeeConnection(
      uid,
    ).timeout(const Duration(seconds: 6));
  } catch (e) {
    debugPrint('[employeeStartPage] check failed: ${e.runtimeType}');
  }
  if (check == null) {
    // No answer (offline): the main screen checks again once online.
    return mainScreen();
  }
  // The answer belongs to [uid]; another account may be signed in by now.
  if (FirebaseAuth.instance.currentUser?.uid != uid) return mainScreen();
  switch (check.state) {
    case EmployeeConnectionState.connected:
      AppSession.businessName = check.shopLabel;
      try {
        await AppSession.save();
      } catch (e) {
        debugPrint('[employeeStartPage] save failed: ${e.runtimeType}');
      }
      return mainScreen();
    case EmployeeConnectionState.removed:
      return mainScreen(); // shows the "removed" notice
    case EmployeeConnectionState.notConnected:
      return invitations();
  }
}
