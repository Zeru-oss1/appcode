import 'package:flutter/material.dart';

class MessageCard extends StatelessWidget {
  final Map<String, dynamic> message;
  final bool isAmharic;
  final VoidCallback onTap;
  final VoidCallback onForward;
  final VoidCallback onIgnore;

  const MessageCard({
    super.key,
    required this.message,
    required this.isAmharic,
    required this.onTap,
    required this.onForward,
    required this.onIgnore,
  });

  bool get _isPending => message['status'] == 'pending';

  @override
  Widget build(BuildContext context) {
    if (_isPending) return _buildPendingCard();
    return _buildNormalCard();
  }

  Widget _buildNormalCard() {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              _bankAvatar(message['bank']),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${(message['amount'] as double).toStringAsFixed(0)} ${isAmharic ? 'ብር' : 'ETB'}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      message['customerName'],
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${message['time']} • ${message['employeeName']}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(status: message['status'], isAmharic: isAmharic),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPendingCard() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF8E1),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFFDE68A)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _bankAvatar(message['bank']),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${(message['amount'] as double).toStringAsFixed(0)} ${isAmharic ? 'ብር' : 'ETB'}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          message['customerName'],
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(status: message['status'], isAmharic: isAmharic),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('⚠️', style: TextStyle(fontSize: 14)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      isAmharic
                          ? 'ይህ የክፍያ መልዕክት ከተፈቀደው ገደብ በላይ ነው። ለ${message['employeeName']} ይተላለፍ?'
                          : 'This payment message is above the allowed limit. Forward to ${message['employeeName']}?',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF92400E),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: onForward,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2E7D32),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        isAmharic ? '✅ አስተላልፍ' : '✅ Forward',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onIgnore,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF6B7280),
                        side: const BorderSide(color: Color(0xFFD1D5DB)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        isAmharic ? '❌ ይቅር' : '❌ Ignore',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bankAvatar(String bank) {
    final bool isTelebirr = bank == 'ቴሌብር';
    return CircleAvatar(
      radius: 22,
      backgroundColor: isTelebirr
          ? const Color(0xFF5B2D90).withValues(alpha: 0.1)
          : const Color(0xFF6C2EB7).withValues(alpha: 0.1),
      child: Text(
        isTelebirr ? 'TB' : 'CBE',
        style: TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 11,
          color: isTelebirr ? const Color(0xFF5B2D90) : const Color(0xFF6C2EB7),
        ),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  final String status;
  final bool isAmharic;

  const StatusBadge({super.key, required this.status, required this.isAmharic});

  @override
  Widget build(BuildContext context) {
    late Color bg;
    late Color fg;
    late String label;

    switch (status) {
      case 'forwarded':
        bg = const Color(0xFFE8F5E9);
        fg = const Color(0xFF2E7D32);
        label = isAmharic ? 'ተላልፏል' : 'Forwarded';
        break;
      case 'pending':
        bg = const Color(0xFFFFF3CD);
        fg = const Color(0xFFF9A825);
        label = isAmharic ? 'በመጠባበቅ ላይ' : 'Pending';
        break;
      default:
        bg = const Color(0xFFF3F4F6);
        fg = const Color(0xFF6B7280);
        label = isAmharic ? 'ችላ ተብሏል' : 'Ignored';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.bold),
      ),
    );
  }
}
