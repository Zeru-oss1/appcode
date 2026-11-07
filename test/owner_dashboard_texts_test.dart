import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/owner_dashboard/owner_dashboard_texts.dart';

void main() {
  const dashboardKeys = [
    'header_title',
    'business_name_title',
    'business_name_hint',
    'employee_section_title',
    'employee_section_subtitle',
    'employee_hint',
    'employee_empty_hint',
    'send_request',
    'pending_status',
    'pending_desc',
    'cancel_request',
    'connected_status',
    'connected_desc',
    'add_employee',
    'premium_title',
    'premium_message',
    'premium_subscribe',
    'later',
    'skip',
    'skip_title',
    'skip_message',
    'skip_continue',
    'skip_back',
    'ok_continue',
    'error_business_name',
    'error_business_name_short',
    'error_phone',
    'error_self_connection',
    'need_employee',
    'exit_title',
    'exit_confirm',
    'exit_cancel',
    'back_title',
    'back_message',
    'back_stay',
    'back_leave',
    'back_cancel_first',
    'back_shop_approved',
  ];

  for (final language in OwnerDashboardTexts.values.keys) {
    test('Owner Dashboard has every text key for $language', () {
      for (final key in dashboardKeys) {
        expect(OwnerDashboardTexts.get(language, key), isNotEmpty);
      }
    });
  }
}
