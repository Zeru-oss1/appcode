import 'package:flutter/material.dart';

class MessagesEmptyState extends StatelessWidget {
  final bool isAmharic;
  final Future<void> Function() onRefresh;

  const MessagesEmptyState({
    super.key,
    required this.isAmharic,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        children: [
          Icon(Icons.inbox_outlined, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            isAmharic ? 'ዛሬ ምንም የክፍያ መልዕክት የለም' : 'No payment messages today',
            style: TextStyle(fontSize: 14, color: Colors.grey.shade500),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh, size: 16),
            label: Text(isAmharic ? 'አድስ' : 'Refresh'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF1565C0),
              side: const BorderSide(color: Color(0xFF1565C0)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            ),
          ),
        ],
      ),
    );
  }
}

class MessagesSkeletonLoading extends StatelessWidget {
  const MessagesSkeletonLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _bar(height: 46, radius: 12),
        const SizedBox(height: 14),
        Row(
          children: [
            _bar(height: 32, width: 70, radius: 20),
            const SizedBox(width: 8),
            _bar(height: 32, width: 90, radius: 20),
            const SizedBox(width: 8),
            _bar(height: 32, width: 70, radius: 20),
          ],
        ),
        const SizedBox(height: 14),
        _bar(height: 70, radius: 14),
        const SizedBox(height: 18),
        ...List.generate(
          4,
          (i) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _bar(height: 78, radius: 16),
          ),
        ),
      ],
    );
  }

  Widget _bar({required double height, double? width, required double radius}) {
    return Container(
      height: height,
      width: width ?? double.infinity,
      decoration: BoxDecoration(
        color: Colors.grey.shade200,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
