import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';
import '../../../services/app_session.dart';

enum EmployeeConnectionKind { accepted, pending, unknown }

/// O103: only the server connection `status` is known; nobody measures
/// whether the employee is online, so the owner is never told so.
({EmployeeConnectionKind kind, String label}) employeeConnectionStatus(
  Map<String, dynamic> employee,
  bool isAmharic,
) {
  final status = employee['status'];
  if (employee['isPending'] == true || status == 'pending') {
    return (
      kind: EmployeeConnectionKind.pending,
      label: isAmharic ? 'ግንኙነት በመጠባበቅ ላይ' : 'Pending',
    );
  }
  if (status == 'accepted') {
    final shop = AppSession.businessName.trim();
    return (
      kind: EmployeeConnectionKind.accepted,
      label: isAmharic
          ? (shop.isEmpty ? 'ከሱቁ ጋር ተገናኝቷል' : 'ከ$shop ሱቁ ጋር ተገናኝቷል')
          : (shop.isEmpty ? 'Connected to the shop' : 'Connected to $shop'),
    );
  }
  return (
    kind: EmployeeConnectionKind.unknown,
    label: isAmharic ? 'ሁኔታው አልታወቀም' : 'Status unknown',
  );
}

class EmployeeListCard extends StatelessWidget {
  final bool isAmharic;
  final Map<String, dynamic> employee;
  final int index;
  final VoidCallback onManage;

  /// Each of these runs after the owner confirmed, with the connection id of
  /// the row the menu was opened on. Cancel is offered only on a pending
  /// invitation, remove only on an accepted employee; a null callback hides
  /// its item.
  final void Function(String connectionId)? onCancel;
  final void Function(String connectionId)? onRemove;

  /// The explicit value to write: true for a running employee (Pause), false
  /// for a paused one (Resume), as shown when the menu was opened.
  final void Function(String connectionId, bool paused)? onSetPaused;

  /// false hides the ⋮ menu (home page).
  final bool showActions;

  /// A confirmed pause / resume / remove / cancel for this row is still
  /// waiting for the server: the ⋮ button shows a spinner and is disabled,
  /// so the same row cannot be changed twice.
  final bool busy;

  const EmployeeListCard({
    super.key,
    required this.isAmharic,
    required this.employee,
    required this.index,
    required this.onManage,
    this.onCancel,
    this.onRemove,
    this.onSetPaused,
    this.showActions = true,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final bool isPending = employee['isPending'] == true;
    final bool isPaused = employee['isPaused'] == true;
    final connection = employeeConnectionStatus(employee, isAmharic);
    final bool isConnected =
        connection.kind == EmployeeConnectionKind.accepted;

    final String rawName = (employee['name'] as String? ?? '').trim();
    final String name = rawName.isNotEmpty
        ? rawName
        : (isAmharic ? 'ስም በመጠበቅ ላይ' : 'Name pending');
    final String? role = employee['role'] as String?;
    final String roleLabel = (role != null && role.trim().isNotEmpty)
        ? role.trim()
        : (isAmharic ? 'ድርሻ አልተመዘገበም' : 'No role assigned');

    // status chip values
    final Color statusColor;
    final String statusLabel;
    if (connection.kind == EmployeeConnectionKind.pending) {
      statusColor = AppColors.pending;
      statusLabel = connection.label;
    } else if (isPaused) {
      statusColor = AppColors.greyMedium;
      statusLabel = isAmharic ? 'ለጊዜው ቆሟል' : 'Paused';
    } else if (isConnected) {
      statusColor = AppColors.success;
      statusLabel = connection.label;
    } else {
      statusColor = AppColors.greyMedium;
      statusLabel = connection.label;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.greyLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          // Busy: a tap on the spinner must not fall through to Edit.
          onTap: isPending || busy ? null : onManage,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // ── Avatar + online dot + index number ───────────────────
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: AppColors.blue.withValues(alpha: 0.1),
                      child: Text(
                        rawName.isNotEmpty ? rawName[0].toUpperCase() : '?',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.blue,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    if (!isPending)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: isConnected
                                ? AppColors.success
                                : AppColors.greyMedium,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.white,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    // ── ተራ ቁጥር — avatar ታች-ግራ ───────────────────────────
                    Positioned(
                      left: 0,
                      bottom: -6,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: AppColors.blue,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.white,
                            width: 1.5,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            '$index',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppColors.white,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 12),

                // ── Name / Role / Status ──────────────────────────────────
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Expanded(
                            child: Text(
                              name,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14.5,
                                color: AppColors.black,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        roleLabel,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.greyDark,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),

                      const SizedBox(height: 6),
                      // Status chip
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          statusLabel,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: statusColor,
                          ),
                        ),
                      ),
                      if (isPending) ...[
                        const SizedBox(height: 5),
                        Text(
                          isAmharic
                              ? 'ሰራተኛው PayBirr ከፍቶ ጥያቄውን እስኪቀበል ይጠብቁ'
                              : 'Waiting for the employee to accept via PayBirr',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.greyDark,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                // ── ⋮ menu ────────────────────────────────────────────────
                if (showActions) _buildMenu(context, isPaused),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _t(String am, String en) => isAmharic ? am : en;

  Widget _buildMenu(BuildContext context, bool isPaused) {
    final id = (employee['connectionId'] ?? employee['id'] ?? '').toString();
    final hasConnection = _connectionId().isNotEmpty;
    final kind = employeeConnectionStatus(employee, isAmharic).kind;
    final pending = kind == EmployeeConnectionKind.pending;
    // Only a pending invitation or an accepted employee has actions.
    if (kind == EmployeeConnectionKind.unknown ||
        (pending && (onCancel == null || !hasConnection))) {
      return const SizedBox.shrink();
    }
    const red = AppColors.error;
    PopupMenuItem<_EmployeeMenuAction> item(
      _EmployeeMenuAction action,
      String key,
      IconData icon,
      String label, {
      Color? color,
    }) {
      return PopupMenuItem<_EmployeeMenuAction>(
        key: ValueKey(key),
        value: action,
        child: Row(
          children: [
            Icon(icon, size: 20, color: color ?? AppColors.greyDark),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: color ?? AppColors.black,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return PopupMenuButton<_EmployeeMenuAction>(
      key: ValueKey('employee-menu-$id'),
      // Busy: the spinner replaces ⋮ and the menu cannot be opened.
      enabled: !busy,
      tooltip: _t('ተጨማሪ', 'More options'),
      icon: busy
          ? SizedBox(
              key: ValueKey('employee-busy-$id'),
              width: 20,
              height: 20,
              child: const CircularProgressIndicator(
                strokeWidth: 2.2,
                color: AppColors.blue,
              ),
            )
          : const Icon(Icons.more_vert, color: AppColors.greyDark),
      padding: const EdgeInsets.all(12),
      iconSize: 24,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (action) =>
          _onMenuSelected(context, action, _connectionId()),
      itemBuilder: (_) => pending
          ? [
              item(
                _EmployeeMenuAction.cancel,
                'employee-menu-cancel',
                Icons.close_rounded,
                _t('ጥያቄውን ሰርዝ', 'Cancel request'),
                color: red,
              ),
            ]
          : [
              item(
                _EmployeeMenuAction.edit,
                'employee-menu-edit',
                Icons.edit_outlined,
                _t('አስተካክል', 'Edit'),
              ),
              if (onSetPaused != null && hasConnection)
                isPaused
                    ? item(
                        _EmployeeMenuAction.resume,
                        'employee-menu-resume',
                        Icons.play_circle_outline_rounded,
                        _t('ሥራውን ቀጥል', 'Resume employee'),
                      )
                    : item(
                        _EmployeeMenuAction.pause,
                        'employee-menu-pause',
                        Icons.pause_circle_outline_rounded,
                        _t('ለጊዜው አቁም', 'Pause employee'),
                      ),
              if (onRemove != null && hasConnection)
                item(
                  _EmployeeMenuAction.remove,
                  'employee-menu-remove',
                  Icons.person_remove_outlined,
                  _t('አስወግድ', 'Remove'),
                  color: red,
                ),
            ],
    );
  }

  String _connectionId() => (employee['connectionId'] as String? ?? '').trim();

  /// [connectionId] is read when the item is tapped, before any dialog: the
  /// confirmed action goes to exactly that row, never to whatever the card
  /// shows after the dialog.
  Future<void> _onMenuSelected(
    BuildContext context,
    _EmployeeMenuAction action,
    String connectionId,
  ) async {
    if (connectionId.isEmpty && action != _EmployeeMenuAction.edit) return;
    switch (action) {
      case _EmployeeMenuAction.edit:
        onManage();
      case _EmployeeMenuAction.pause:
        if (await _confirm(
          context,
          title: _t('ለጊዜው አቁም', 'Pause employee'),
          body: _t(
            'ከስራ ውጭ ወይም እረፍት ሲወጣ ይጠቀሙበት — እስኪፈቱት ድረስ ክፍያ መጠየቅና ማረጋገጥ አይችልም',
            'Use this when the employee is off work or on a break — until you resume, they cannot request or confirm payments.',
          ),
          yes: _t('አቁም', 'Pause'),
        )) {
          onSetPaused?.call(connectionId, true);
        }
      case _EmployeeMenuAction.resume:
        if (await _confirm(
          context,
          title: _t('ሥራውን ቀጥል', 'Resume employee'),
          body: _t(
            'ሰራተኛው እንደገና ክፍያ መጠየቅና ማረጋገጥ ይችላል።',
            'The employee will be able to request and confirm payments again.',
          ),
          yes: _t('ቀጥል', 'Resume'),
        )) {
          onSetPaused?.call(connectionId, false);
        }
      case _EmployeeMenuAction.remove:
        if (await _confirm(
          context,
          title: _t(
            'ይህን ሰራተኛ ማስወገድ ይፈልጋሉ?',
            'Do you want to remove this employee?',
          ),
          yes: _t('እሺ', 'Yes'),
          danger: true,
        )) {
          onRemove?.call(connectionId);
        }
      case _EmployeeMenuAction.cancel:
        if (await _confirm(
          context,
          title: _t(
            'ይህን ጥያቄ መሰረዝ ይፈልጋሉ?',
            'Do you want to cancel this request?',
          ),
          yes: _t('እሺ', 'Yes'),
          danger: true,
        )) {
          onCancel?.call(connectionId);
        }
    }
  }

  /// true only when the owner pressed the yes button.
  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    String? body,
    required String yes,
    bool danger = false,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: body == null
            ? null
            : Text(
                body,
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.5,
                  color: AppColors.greyDark,
                ),
              ),
        actions: [
          TextButton(
            key: const ValueKey('employee-confirm-no'),
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              _t('አይ', 'No'),
              style: const TextStyle(color: AppColors.greyDark),
            ),
          ),
          TextButton(
            key: const ValueKey('employee-confirm-yes'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              yes,
              style: TextStyle(
                color: danger ? AppColors.error : AppColors.blue,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    return ok == true && context.mounted;
  }
}

enum _EmployeeMenuAction { edit, pause, resume, remove, cancel }
