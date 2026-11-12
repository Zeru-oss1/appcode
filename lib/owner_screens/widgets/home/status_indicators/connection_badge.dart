import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';
import '../../../../services/internet_connection_monitor.dart';

export '../../../../services/internet_connection_monitor.dart';

/// Owner-style visibility and timing, with optional shared state and appearance.
class ConnectionBadge extends StatefulWidget {
  final bool isAmharic;
  final InternetConnectionMonitor? monitor;
  final Widget Function(BuildContext, NetStatus, String)? builder;

  const ConnectionBadge({
    super.key,
    required this.isAmharic,
    this.monitor,
    this.builder,
  });

  @override
  State<ConnectionBadge> createState() => _ConnectionBadgeState();
}

class _ConnectionBadgeState extends State<ConnectionBadge> {
  late InternetConnectionMonitor _monitor;

  @override
  void initState() {
    super.initState();
    _monitor = widget.monitor ?? InternetConnectionMonitor();
    _monitor.start();
  }

  @override
  void didUpdateWidget(ConnectionBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.monitor == widget.monitor) return;
    if (oldWidget.monitor == null) _monitor.dispose();
    _monitor = widget.monitor ?? InternetConnectionMonitor();
    _monitor.start();
  }

  @override
  void dispose() {
    if (widget.monitor == null) _monitor.dispose();
    super.dispose();
  }

  IconData get _icon {
    switch (_monitor.status) {
      case NetStatus.none:
        return Icons.wifi_off_rounded;
      case NetStatus.connecting:
        return Icons.sync_rounded;
      case NetStatus.connected:
        return Icons.check_rounded;
      case NetStatus.unknown:
        return Icons.sync_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _monitor,
      builder: (context, _) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: _monitor.visible
            ? KeyedSubtree(
                key: ValueKey(_monitor.status),
                child:
                    widget.builder?.call(
                      context,
                      _monitor.status,
                      netStatusLabel(
                        _monitor.status,
                        isAmharic: widget.isAmharic,
                      ),
                    ) ??
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.greyLight),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.black.withValues(alpha: 0.06),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_icon, size: 11, color: AppColors.greyDark),
                          const SizedBox(width: 4),
                          Text(
                            netStatusLabel(
                              _monitor.status,
                              isAmharic: widget.isAmharic,
                            ),
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: AppColors.greyDark,
                            ),
                          ),
                        ],
                      ),
                    ),
              )
            : const SizedBox.shrink(key: ValueKey('hidden')),
      ),
    );
  }
}
