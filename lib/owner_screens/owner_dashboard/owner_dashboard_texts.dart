/// የOwner Dashboard ገፅ ላይ ጥቅም ላይ የሚውሉ ሁሉም ጽሁፎች (አማርኛ / English)።
/// አዲስ ቋንቋ ለመጨመር በቀላሉ ሌላ key ወደ [values] ማከል ብቻ ነው የሚያስፈልገው።
class OwnerDashboardTexts {
  OwnerDashboardTexts._();

  static const Map<String, Map<String, String>> values = {
    'አማርኛ': {
      'header_title': 'PayBirr',
      'business_name_title': 'የንግድ ስም ያስገቡ',
      'business_name_hint': 'ለምሳሌ አበበ ንግድ',
      'employee_section_title': 'ሰራተኛ ይጨምሩ',
      'employee_section_subtitle': 'የሰራተኛዎን ስልክ ቁጥር ያገናኙ',
      'employee_hint': 'የሰራተኛ ስልክ ቁጥር',
      'employee_empty_hint': '💡 የሰራተኛዎን ስልክ ቁጥር በማስገባት ጥያቄ ይላኩ',
      'send_request': 'ጥያቄ ላክ',
      'pending_status': 'በመጠባበቅ ላይ',
      'pending_desc': 'ሰራተኛው ወደ PayBirr በሰራተኝነት ገብቶ የግንኙነት ጥያቄውን እስኪቀበል ይጠብቁ።',
      'cancel_request': 'ጥያቄ ሰርዝ',
      'connected_status': 'ተገናኝቷል',
      'connected_desc': 'ይህ ሰራተኛ ከንግድዎ ጋር በተሳካ ሁኔታ ተገናኝቷል',
      'add_employee': 'ሰራተኛ ጨምር',
      'premium_title': 'Premium ያስፈልጋል',
      'premium_message':
          'ከ2 በላይ ሰራተኞችን ለመጨመር Premium አባል መሆን ያስፈልጋል። በPremium ብዙ ሰራተኞችን እና ተጨማሪ ጥቅሞችን ያግኙ።',
      'premium_subscribe': 'Premium ይመዝገቡ',
      'later': 'በኋላ',
      'skip': 'ለጊዜው ዝለል',
      'skip_title': 'ሰራተኛ አልጨመሩም',
      'skip_message': 'የንግድ ስምዎ መመዝገብ ግዴታ ነው። ሰራተኛ መጨመር በኋላ ማድረግ ይችላሉ።',
      'skip_waiting_title': 'ግብዣው በመጠባበቅ ላይ ነው',
      'skip_waiting_message':
          'ሰራተኛው ገና አልተቀበለም። መቀጠል ይችላሉ፤ ግብዣው በ«ሰራተኞች» ገጽ ላይ ይቆያል፤ ሰራተኛው ሲቀበል እዚያው ይገናኛል።',
      'skip_continue': 'ቀጥል',
      'skip_back': 'ተመለስ',
      'ok_continue': 'እሺ ቀጥል',
      'error_business_name': 'እባክዎ የንግድዎን ስም ያስገቡ!',
      'error_business_name_short': 'የንግድ ስም ቢያንስ 3 ፊደል መሆን አለበት!',
      'error_phone': 'እባክዎ ትክክለኛ ስልክ ቁጥር ያስገቡ!',
      'error_self_connection': 'የራስዎን ስልክ ቁጥር እንደ ሰራተኛ መጋበዝ አይችሉም።',
      'need_employee': 'እባክዎ ቢያንስ አንድ ሰራተኛ ያክሉ ወይም "ለጊዜው ዝለል" የሚለውን ይጫኑ።',
      'exit_title': 'መውጣት ይፈልጋሉ?',
      'exit_confirm': 'አዎ',
      'exit_cancel': 'አይ',
      'yes': 'አዎ',
      'no': 'አይ',
      // §19: Back from the shop setup.
      'back_cancel_first': 'ለመመለስ በመጠባበቅ ላይ ያሉትን ግብዣዎች መጀመሪያ ይሰርዙ።',
      'back_shop_approved': 'ሰራተኛ ስለተገናኘ ሱቅዎ ጸድቋል። ለመቀጠል «እሺ ቀጥል»ን ይጫኑ።',
    },
    'English': {
      'header_title': 'PayBirr',
      'business_name_title': 'Enter Business Name',
      'business_name_hint': 'e.g. Abebe Business',
      'employee_section_title': 'Add Employee',
      'employee_section_subtitle': "Connect your employee's phone number",
      'employee_hint': "Employee's phone number",
      'employee_empty_hint':
          '💡 Send a request by entering your employee\'s phone number',
      'send_request': 'Send Request',
      'pending_status': 'Pending',
      'pending_desc':
          'Waiting for the employee to join PayBirr and accept the connection request.',
      'cancel_request': 'Cancel Request',
      'connected_status': 'Connected',
      'connected_desc':
          'This employee is successfully connected to your business',
      'add_employee': 'Add Employee',
      'premium_title': 'Premium Required',
      'premium_message':
          'Adding more than 2 employees requires a Premium membership. Get more employees and extra benefits with Premium.',
      'premium_subscribe': 'Subscribe to Premium',
      'later': 'Later',
      'skip': 'Skip for now',
      'skip_title': "You haven't added an employee",
      'skip_message':
          'Registering your business name is required. You can add employees later.',
      'skip_waiting_title': 'The invitation is still waiting',
      'skip_waiting_message':
          'The employee has not accepted yet. You can continue; the invitation stays on the Employees page and connects there when the employee accepts.',
      'skip_continue': 'Continue',
      'skip_back': 'Go Back',
      'ok_continue': 'OK, Continue',
      'error_business_name': 'Please enter your business name!',
      'error_business_name_short':
          'Business name must be at least 3 characters!',
      'error_phone': 'Please enter a valid phone number!',
      'error_self_connection':
          'You cannot add your own phone number as an employee.',
      'need_employee':
          'Please add at least one employee, or tap "Skip for now".',
      'exit_title': 'Do you want to exit?',
      'exit_confirm': 'Yes',
      'exit_cancel': 'No',
      'yes': 'Yes',
      'no': 'No',
      'back_cancel_first':
          'To go back, first cancel the invitations that are still waiting.',
      'back_shop_approved':
          'An employee joined, so your shop is approved. Tap Continue.',
    },
  };

  static String get(String language, String key) => values[language]![key]!;
}
