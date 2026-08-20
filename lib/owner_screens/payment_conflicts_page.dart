import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/core/app_colors.dart';
import '../models/payment_models.dart';
import '../services/firebase_service.dart';

/// Payment Conflicts Page - Owner resolves payment claims
/// ═══════════════════════════════════════════════════════════════════════════
/// 
/// Purpose: Allow owner to verify and approve/reject employee claims
/// 
/// Flow:
///   1. Owner sees list of pending Claims
///   2. Each claim shows: employee name, amount, expected vs actual sender name
///   3. Owner verifies if sender name matches (by checking customer receipt/phone)
///   4. Owner approves → PaymentRequest.status = confirmed
///   5. Owner rejects → PaymentRequest.status = rejected, PaymentEvent released
/// 
/// Multiple Claims Handling:
///   - If multiple employees claim same PaymentEvent → Owner sees all claims
///   - Owner approves ONE correct claim
///   - Other claims automatically rejected
/// 
/// ═══════════════════════════════════════════════════════════════════════════

class PaymentConflictsPage extends StatefulWidget {
  final bool isAmharic;

  const PaymentConflictsPage({
    super.key,
    required this.isAmharic,
  });

  @override
  State<PaymentConflictsPage> createState() => _PaymentConflictsPageState();
}

class _PaymentConflictsPageState extends State<PaymentConflictsPage> {
  final _db = FirebaseFirestore.instance;
  
  bool get isAmharic => widget.isAmharic;

  // ═══════════════════════════════════════════════════════════════════════════
  // APPROVE CLAIM
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _approveClaim(Claim claim) async {
    try {
      // Show confirmation dialog
      final confirmed = await _showApproveDialog(claim);
      if (confirmed != true) return;

      // Batch write (atomic operation)
      final batch = _db.batch();

      // 1. Update Claim status
      batch.update(
        _db.collection('claims').doc(claim.id),
        {
          'status': ClaimStatus.approved.name,
          'verifiedAt': FieldValue.serverTimestamp(),
        },
      );

      // 2. Update PaymentRequest
      batch.update(
        _db.collection('paymentRequests').doc(claim.requestId),
        {
          'status': PaymentRequestStatus.confirmed.name,
          'verifiedAt': FieldValue.serverTimestamp(),
        },
      );

      // 3. Reject other claims for same PaymentEvent
      final otherClaims = await _db
          .collection('claims')
          .where('eventId', isEqualTo: claim.eventId)
          .where('status', isEqualTo: ClaimStatus.pending.name)
          .get();

      for (var doc in otherClaims.docs) {
        if (doc.id != claim.id) {
          batch.update(
            doc.reference,
            {
              'status': ClaimStatus.rejected.name,
              'verificationNote': isAmharic
                  ? 'ሌላ ሰራተኛ ተረጋግጧል'
                  : 'Another employee was verified',
              'verifiedAt': FieldValue.serverTimestamp(),
            },
          );

          // Also reject their PaymentRequest
          final otherRequestId = doc.data()['requestId'] as String;
          batch.update(
            _db.collection('paymentRequests').doc(otherRequestId),
            {
              'status': PaymentRequestStatus.rejected.name,
              'rejectionReason': isAmharic
                  ? 'ክፍያው ለሌላ ሰራተኛ ተረጋግጧል'
                  : 'Payment verified for another employee',
              'verifiedAt': FieldValue.serverTimestamp(),
            },
          );
        }
      }

      await batch.commit();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAmharic ? 'ክፍያው ተረጋግጧል' : 'Payment verified',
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

  Future<bool?> _showApproveDialog(Claim claim) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isAmharic ? 'ክፍያውን ማረጋገጥ ይፈልጋሉ?' : 'Verify this payment?',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isAmharic
                  ? 'እባክዎ የደንበኛውን ስልክ ወይም ደረሰኝ በማየት የላኪው ስም "${claim.actualSenderName}" መሆኑን ያረጋግጡ።'
                  : 'Please verify sender name "${claim.actualSenderName}" by checking customer receipt or phone.',
              style: const TextStyle(fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, size: 16, color: AppColors.success),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isAmharic
                          ? 'ይህ ማረጋገጫ የተመለስ አይሆንም'
                          : 'This verification cannot be undone',
                      style: const TextStyle(fontSize: 11, color: AppColors.success),
                    ),
                  ),
                ],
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
              backgroundColor: AppColors.success,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              isAmharic ? 'አዎ፣ አረጋግጥ' : 'Yes, Verify',
              style: const TextStyle(color: AppColors.white),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // REJECT CLAIM
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _rejectClaim(Claim claim) async {
    try {
      // Show rejection dialog with reason
      final reason = await _showRejectDialog(claim);
      if (reason == null) return;

      // Batch write
      final batch = _db.batch();

      // 1. Update Claim status
      batch.update(
        _db.collection('claims').doc(claim.id),
        {
          'status': ClaimStatus.rejected.name,
          'verificationNote': reason,
          'verifiedAt': FieldValue.serverTimestamp(),
        },
      );

      // 2. Update PaymentRequest
      batch.update(
        _db.collection('paymentRequests').doc(claim.requestId),
        {
          'status': PaymentRequestStatus.rejected.name,
          'rejectionReason': reason,
          'verifiedAt': FieldValue.serverTimestamp(),
        },
      );

      // 3. Release PaymentEvent (allow re-claiming)
      batch.update(
        _db.collection('paymentEvents').doc(claim.eventId),
        {
          'isClaimed': false,
          'claimedByRequestId': null,
          'claimedAt': null,
        },
      );

      await batch.commit();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAmharic ? 'ክፍያው ተቀባይነት አላገኘም' : 'Payment rejected',
          ),
          backgroundColor: AppColors.error,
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

  Future<String?> _showRejectDialog(Claim claim) {
    final reasonController = TextEditingController();

    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isAmharic ? 'ለምን አትቀበሉም?' : 'Why reject?',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isAmharic
                  ? 'ክፍያው የሌላ ደንበኛ ከሆነ "አይ፣ የኔ ደንበኛ አይደለም" ይምረጡ።'
                  : 'Select reason for rejection:',
              style: const TextStyle(fontSize: 13, color: AppColors.greyDark),
            ),
            const SizedBox(height: 16),
            _buildRejectOption(
              isAmharic ? 'የኔ ደንበኛ አይደለም' : 'Not my customer',
              () => Navigator.pop(
                context,
                isAmharic ? 'የኔ ደንበኛ አይደለም' : 'Not my customer',
              ),
            ),
            _buildRejectOption(
              isAmharic ? 'ስሙ አይመስልም' : 'Name doesn\'t match',
              () => Navigator.pop(
                context,
                isAmharic ? 'ስሙ አይመስልም' : 'Name doesn\'t match',
              ),
            ),
            _buildRejectOption(
              isAmharic ? 'ሌላ ምክንያት' : 'Other reason',
              () {
                Navigator.pop(context);
                _showCustomReasonDialog(reasonController);
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              isAmharic ? 'ተመለስ' : 'Cancel',
              style: const TextStyle(color: AppColors.greyDark),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRejectOption(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.greyLight),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 14),
        ),
      ),
    );
  }

  Future<void> _showCustomReasonDialog(TextEditingController controller) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isAmharic ? 'ምክንያት ያስገቡ' : 'Enter reason',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            hintText: isAmharic ? 'ምክንያት...' : 'Reason...',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          maxLines: 3,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              isAmharic ? 'ተመለስ' : 'Cancel',
              style: const TextStyle(color: AppColors.greyDark),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              isAmharic ? 'አትቀበል' : 'Reject',
              style: const TextStyle(color: AppColors.white),
            ),
          ),
        ],
      ),
    );

    if (reason != null && reason.isNotEmpty) {
      if (mounted) Navigator.pop(context, reason);
    }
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
          isAmharic ? 'ክፍያ ማረጋገጫ' : 'Verify Payments',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        elevation: 0,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _db
            .collection('claims')
            .where('ownerUid', isEqualTo: FirebaseService.currentUserId)
            .where('status', isEqualTo: ClaimStatus.pending.name)
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _buildError(snapshot.error.toString());
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final claims = snapshot.data!.docs
              .map((doc) => Claim.fromFirestore(doc))
              .toList();

          if (claims.isEmpty) {
            return _buildEmptyState();
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: claims.length,
            itemBuilder: (context, index) {
              return _buildClaimCard(claims[index]);
            },
          );
        },
      ),
    );
  }

  Widget _buildClaimCard(Claim claim) {
    final namesMatch = claim.namesMatch;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Employee + Amount
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.blue.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.person,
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
                        claim.employeeName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.black,
                        ),
                      ),
                      Text(
                        '${claim.amountBirr.toStringAsFixed(2)} ብር • ${claim.bank.getName(isAmharic)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.greyDark,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  _formatTimeAgo(claim.createdAt),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.greyDark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Sender name comparison
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: namesMatch
                    ? AppColors.success.withValues(alpha: 0.1)
                    : AppColors.pending.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: namesMatch ? AppColors.success : AppColors.pending,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        namesMatch ? Icons.check_circle : Icons.warning_amber,
                        size: 16,
                        color: namesMatch ? AppColors.success : AppColors.pending,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isAmharic ? 'የላኪ ስም' : 'Sender Name',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: namesMatch ? AppColors.success : AppColors.pending,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _buildComparisonRow(
                    isAmharic ? 'ከ SMS የተገኘ' : 'From SMS',
                    claim.actualSenderName,
                  ),
                  const SizedBox(height: 4),
                  _buildComparisonRow(
                    isAmharic ? 'የተጠበቀ' : 'Expected',
                    claim.expectedSenderName,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Verification instruction
            Text(
              isAmharic
                  ? 'እባክዎ የደንበኛውን ስልክ ወይም ደረሰኝ በማየት የላኪው ስም ያረጋግጡ'
                  : 'Please verify sender name by checking customer receipt or phone',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.greyDark,
                fontStyle: FontStyle.italic,
              ),
            ),
            const SizedBox(height: 16),

            // Action buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _rejectClaim(claim),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: const BorderSide(color: AppColors.error),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text(
                      isAmharic ? 'አይ፣ አትቀበል' : 'No, Reject',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _approveClaim(claim),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text(
                      isAmharic ? 'አዎ፣ አረጋግጥ' : 'Yes, Verify',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComparisonRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 80,
          child: Text(
            '$label:',
            style: const TextStyle(fontSize: 11, color: AppColors.greyDark),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.black,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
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
              Icons.check_circle_outline,
              size: 48,
              color: AppColors.greyDark,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isAmharic ? 'ምንም የሚፈቅዱት ክፍያ የለም' : 'No pending verifications',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isAmharic
                ? 'ሰራተኞች ክፍያ ሲጠይቁ እዚህ ይታያል'
                : 'Claims will appear here when employees submit them',
            style: const TextStyle(fontSize: 12, color: AppColors.greyDark),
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
