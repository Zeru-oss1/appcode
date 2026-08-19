import 'dart:async';

/// Centralized service for Payment Messages
/// Shared across the app (Home's Recent Messages and NotificationsLogPage)
class PaymentMessagesService {
  static final PaymentMessagesService _instance =
      PaymentMessagesService._internal();

  factory PaymentMessagesService() => _instance;

  PaymentMessagesService._internal() {
    _messages = _buildInitialMessages();
    _controller.add(_messages);
  }

  final StreamController<List<Map<String, dynamic>>> _controller =
      StreamController<List<Map<String, dynamic>>>.broadcast();

  late List<Map<String, dynamic>> _messages;

  /// Gets the stream of messages
  Stream<List<Map<String, dynamic>>> get messagesStream => _controller.stream;

  /// Gets the current list of messages
  List<Map<String, dynamic>> get messages => List.unmodifiable(_messages);

  /// Updates the status of a specific message
  void updateStatus(String id, String newStatus) {
    final index = _messages.indexWhere((m) => m['id'] == id);
    if (index != -1) {
      _messages[index]['status'] = newStatus;
      _controller.add(_messages);
    }
  }

  /// Adds a new message to the top of the list
  void addMessage(Map<String, dynamic> message) {
    _messages.insert(0, message);
    _controller.add(_messages);
  }

  /// Returns dummy initial messages for testing
  List<Map<String, dynamic>> _buildInitialMessages() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    return [
      {
        'id': '1',
        'customerName': 'አበበ ከበደ',
        'customerPhone': '0912 34 56 78',
        'amount': 450.0,
        'bank': 'ቴሌብር',
        'status': 'forwarded',
        'employeeName': 'ሙሉጌታ አለሙ',
        'time': '10:42 ጠዋት',
        'dateTime': today.add(const Duration(hours: 10, minutes: 42)),
        'dateLabelAm': 'ዛሬ',
        'dateLabelEn': 'Today',
        'referenceNumber': 'TB-994827',
        'rawSms':
            'ውድ ደንበኛ፣ ብር 450.00 ከአበበ ከበደ ደርሶዎታል። የአካውንት ቀሪ ሂሳብ ብር 12,450.00። አመሰግናለን።',
      },
      {
        'id': '2',
        'customerName': 'ሰላም ተስፋዬ',
        'customerPhone': '0922 11 22 33',
        'amount': 1200.0,
        'bank': 'CBE',
        'status': 'forwarded',
        'employeeName': 'ሙሉጌታ አለሙ',
        'time': '10:15 ጠዋት',
        'dateTime': today.add(const Duration(hours: 10, minutes: 15)),
        'dateLabelAm': 'ዛሬ',
        'dateLabelEn': 'Today',
        'referenceNumber': 'CBE-118820',
        'rawSms':
            'Dear Customer, ETB 1,200.00 has been credited to your account by ሰላም ተስፋዬ. Available balance ETB 34,120.00.',
      },
      {
        'id': '3',
        'customerName': 'ዳዊት ግርማ',
        'customerPhone': '0933 44 55 66',
        'amount': 5300.0,
        'bank': 'ቴሌብር',
        'status': 'pending',
        'employeeName': 'ማርያም ደምሴ',
        'time': '9:50 ጠዋት',
        'dateTime': today.add(const Duration(hours: 9, minutes: 50)),
        'dateLabelAm': 'ዛሬ',
        'dateLabelEn': 'Today',
        'referenceNumber': 'TB-994811',
        'rawSms':
            'ውድ ደንበኛ፣ ብር 5,300.00 ከዳዊት ግርማ ደርሶዎታል። የአካውንት ቀሪ ሂሳብ ብር 20,750.00። አመሰግናለን።',
      },
      {
        'id': '4',
        'customerName': 'ሔኖክ ተስፋ',
        'customerPhone': '0944 22 33 44',
        'amount': 220.0,
        'bank': 'CBE',
        'status': 'ignored',
        'employeeName': 'ማርያም ደምሴ',
        'time': '8:05 ጠዋት',
        'dateTime': today.add(const Duration(hours: 8, minutes: 5)),
        'dateLabelAm': 'ዛሬ',
        'dateLabelEn': 'Today',
        'referenceNumber': 'CBE-118750',
        'rawSms':
            'Dear Customer, ETB 220.00 has been credited to your account by ሔኖክ ተስፋ. Available balance ETB 33,100.00.',
      },
      {
        'id': '4b',
        'customerName': 'ቢኒያም ሃይሌ',
        'customerPhone': '0966 55 44 33',
        'amount': 750.0,
        'bank': 'ቴሌብር',
        'status': 'expired',
        'employeeName': '',
        'time': '7:30 ጠዋት',
        'dateTime': today.add(const Duration(hours: 7, minutes: 30)),
        'dateLabelAm': 'ዛሬ',
        'dateLabelEn': 'Today',
        'referenceNumber': 'TB-994795',
        'rawSms':
            'ውድ ደንበኛ፣ ብር 750.00 ከቢኒያም ሃይሌ ደርሶዎታል። የአካውንት ቀሪ ሂሳብ ብር 18,200.00། አመሰግናለን።',
      },
      {
        'id': '5',
        'customerName': 'ፍሬሕይወት ታደሰ',
        'customerPhone': '0955 66 77 88',
        'amount': 800.0,
        'bank': 'CBE',
        'status': 'forwarded',
        'employeeName': 'ሙሉጌታ አለሙ',
        'time': '4:10 ከሰዓት',
        'dateTime': yesterday.add(const Duration(hours: 16, minutes: 10)),
        'dateLabelAm': 'ትናንት',
        'dateLabelEn': 'Yesterday',
        'referenceNumber': 'CBE-118600',
        'rawSms':
            'Dear Customer, ETB 800.00 has been credited to your account by ፍሬሕይወት ታደሰ. Available balance ETB 32,300.00.',
      },
    ];
  }

  void dispose() {
    _controller.close();
  }
}
