import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/core/app_colors.dart';
import '../models/payment_models.dart';
import '../services/firebase_service.dart';
import '../services/app_session.dart';

/// Payment Claim Page - Employee claims unmatched PaymentEvents
/// ═══════════════════════════════════════════════════════════════════════════
/// 
/// Purpose: Allow employees to claim payments detected by owner's SMS
/// 
/// Flow:
///   1. Employee sees list of unclaimed PaymentEvents (from owner's phone SMS)
///   2. Employee matches amount + sender name with their PaymentRequest
///   3. Employee clicks "Claim" → Creates Claim document
///   4. Owner sees claim notification → Verifies sender name
///   5. Owner approves → PaymentRequest.status = confirmed
/// 
/// ═══════════════════════════════════════════════════════════════════════════

class PaymentClaimPage extends StatefulWidget {
  final bool isAmharic;

  const PaymentClaimPage({
    super.key,
    required this.isAmharic,
  });

  @override
  State<PaymentClaimPage> createState() => _PaymentClaimPageState();
}

class _PaymentClaimPageState extends State<PaymentClaimPage> {
  final _db = FirebaseFirestore.instance;
  
  bool get isAmharic => widget.isAmharic;

  // ═══════════════════════════════════════════════════════════════════════════
  // CLAIM PAYMENT
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _claimPayment(
    PaymentEvent event,
    PaymentRequest request,
  ) async {
    try {
      // Show confirmation dialog
      final confirmed = await _showClaimDialog(event, request);
      if (confirmed != true) return;

      // Create claim
      final claim = Claim.create(
        requestId: request.id,
        eventId: event.id,
        employeeUid: request.employeeUid,
        employeeName: request.employeeName,
        ownerUid: request.ownerUid,
        amountCents: request.amountCents,
        expectedSenderName: request.senderName,
        actualSenderName: event.senderName,
        bank: event.bank,
      );

      // Save to Firestore
      await _db.collection('claims').add(claim.toFirestore());

      // Update PaymentRequest status
      await _db.collection('paymentRequests').doc(request.id).update({
        'status': PaymentRequestStatus.matched.name,
        'matchedEventId': event.id,
        'matchedAt': FieldValue.serverTimestamp(),
      });

      // Update PaymentEvent
      await _db.collection('paymentEvents').doc(event.id).update({
        'isClaimed': true,
        'claimedByRequestId': request.id,
        'claimedAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      // Show success
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAmharic
                ? 'ክፍያው ተጠይቋል፣ ባለቤቱ ያረጋግጣል'
                : 'Payment claimed, waiting for owner verification',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAmharic ? 'ስህተት ተፈጥሯል' : 'An error occurred',
          ),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<bool?> _showClaimDialog(
    PaymentEvent event,
    PaymentRequest request,
  ) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isAmharic ? 'ክፍያውን መጠየቅ ይፈልጋሉ?' : 'Claim this payment?',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildDetailRow(
              isAmharic ? 'መጠን' : 'Amount',
              '${event.amountBirr.toStringAsFixed(2)} ብር',
            ),
            _buildDetailRow(
              isAmharic ? 'ከ SMS የተገኘ ስም' : 'Sender (from SMS)',
              event.senderName,
            ),
            _buildDetailRow(
              isAmharic ? 'የጠበቁት ስም' : 'Expected sender',
              request.senderName,
            ),
            _buildDetailRow(
              isAmharic ? 'ባንክ' : 'Bank',
              event.bank.getName(isAmharic),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.blue.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                isAmharic
                    ? 'ባለቤቱ የላኪውን ስም ያረጋግጣል'
                    : 'Owner will verify sender name',
                style: const TextStyle(fontSize: 12, color: AppColors.blue),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              isAmharic ? 'ተመለስ' : 'Cancel',
              style: const TextStyle(color: AppColors.greyDark),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.blue,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              isAmharic ? 'አዎ፣ ጠይቅ' : 'Yes, Claim',
              style: const TextStyle(color: AppColors.white),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.greyDark,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.black,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // BUILD UI
  // ═══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.greyBackground,
      appBar: AppBar(
        backgroundColor: AppColors.blue,
        foregroundColor: AppColors.white,
        title: Text(
          isAmharic ? 'ክፍያ ይጠይቁ' : 'Claim Payment',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        elevation: 0,
      ),
      body: StreamBuilder<QuerySnapshot>(
        // Get employee's pending payment requests
        stream: _db
            .collection('paymentRequests')
            .where('employeeUid', isEqualTo: FirebaseService.currentUserId)
            .where('status', isEqualTo: PaymentRequestStatus.pending.name)
            .snapshots(),
        builder: (context, requestSnapshot) {
          if (requestSnapshot.hasError) {
            return _buildError(requestSnapshot.error.toString());
          }

          if (!requestSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final requests = requestSnapshot.data!.docs
              .map((doc) => PaymentRequest.fromFirestore(doc))
              .toList();

          if (requests.isEmpty) {
            return _buildEmptyState(
              isAmharic
                  ? 'ምንም በመጠባበቅ ላይ ያለ ክፍያ የለም'
                  : 'No pending payment requests',
            );
          }

          // Get unclaimed PaymentEvents from owner
          return StreamBuilder<QuerySnapshot>(
            stream: _db
                .collection('paymentEvents')
                .where('ownerUid', isEqualTo: AppSession.connectedOwnerUid)
                .where('isClaimed', isEqualTo: false)
                .orderBy('sourceEventTime', descending: true)
                .limit(20)
                .snapshots(),
            builder: (context, eventSnapshot) {
              if (eventSnapshot.hasError) {
                return _buildError(eventSnapshot.error.toString());
              }

              if (!eventSnapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final events = eventSnapshot.data!.docs
                  .map((doc) => PaymentEvent.fromFirestore(doc))
                  .where((e) => e.isRecent) // Only last 7 days
                  .toList();

              if (events.isEmpty) {
                return _buildEmptyState(
                  isAmharic
                      ? 'ምንም አዲስ ክፍያ አልተገኘም'
                      : 'No unclaimed payments found',
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: events.length,
                itemBuilder: (context, index) {
                  final event = events[index];

                  // Find matching request (by amount)
                  final matchingRequest = requests.firstWhere(
                    (r) => r.amountCents == event.amountCents,
                    orElse: () => requests.first,
                  );

                  return _buildPaymentEventCard(event, matchingRequest);
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildPaymentEventCard(
    PaymentEvent event,
    PaymentRequest request,
  ) {
    final namesMatch = event.senderName.toLowerCase().trim() ==
        request.senderName.toLowerCase().trim();

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Amount + Bank
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.blue.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    event.bank == BankProvider.telebirr
                        ? Icons.phone_android
                        : Icons.account_balance,
                    color: AppColors.blue,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${event.amountBirr.toStringAsFixed(2)} ብር',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.black,
                        ),
                      ),
                      Text(
                        event.bank.getName(isAmharic),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.greyDark,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  _formatTimeAgo(event.sourceEventTime),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.greyDark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Sender name
            Row(
              children: [
                const Icon(Icons.person, size: 16, color: AppColors.greyDark),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    event.senderName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.black,
                    ),
                  ),
                ),
                if (namesMatch)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.check_circle,
                          size: 14,
                          color: AppColors.success,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isAmharic ? 'ተመሳሳይ' : 'Match',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.success,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),

            // Expected sender name (if different)
            if (!namesMatch) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.history, size: 16, color: AppColors.pending),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${isAmharic ? 'የጠበቁት' : 'Expected'}: ${request.senderName}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.greyDark,
                      ),
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 12),

            // Claim button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => _claimPayment(event, request),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.blue,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: Text(
                  isAmharic ? 'ክፍያውን ጠይቅ' : 'Claim Payment',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.greyLight,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.receipt_long_outlined,
              size: 48,
              color: AppColors.greyDark,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            message,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.greyDark,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildError(String error) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 48, color: AppColors.error),
          const SizedBox(height: 16),
          Text(
            isAmharic ? 'ስህተት ተፈጥሯል' : 'An error occurred',
            style: const TextStyle(fontSize: 14, color: AppColors.error),
          ),
          const SizedBox(height: 8),
          Text(
            error,
            style: const TextStyle(fontSize: 12, color: AppColors.greyDark),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  String _formatTimeAgo(DateTime dateTime) {
    final diff = DateTime.now().difference(dateTime);

    if (diff.inMinutes < 1) {
      return isAmharic ? 'አሁን' : 'now';
    } else if (diff.inMinutes < 60) {
      return '${diff.inMinutes}${isAmharic ? ' ደቂቃ' : 'm'}';
    } else if (diff.inHours < 24) {
      return '${diff.inHours}${isAmharic ? ' ሰዓት' : 'h'}';
    } else {
      return '${diff.inDays}${isAmharic ? ' ቀን' : 'd'}';
    }
  }
}
