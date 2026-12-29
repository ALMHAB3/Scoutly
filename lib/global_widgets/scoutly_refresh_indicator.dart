import 'package:flutter/material.dart';

import 'scoutly_loading_indicator.dart';

/// Keeps pull-to-refresh behavior while showing Scoutly's camel animation.
class ScoutlyRefreshIndicator extends StatefulWidget {
  const ScoutlyRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    this.notificationPredicate = defaultScrollNotificationPredicate,
    this.triggerMode = RefreshIndicatorTriggerMode.onEdge,
  });

  final RefreshCallback onRefresh;
  final Widget child;
  final ScrollNotificationPredicate notificationPredicate;
  final RefreshIndicatorTriggerMode triggerMode;

  @override
  State<ScoutlyRefreshIndicator> createState() =>
      _ScoutlyRefreshIndicatorState();
}

class _ScoutlyRefreshIndicatorState extends State<ScoutlyRefreshIndicator> {
  RefreshIndicatorStatus? _status;

  void _handleStatusChange(RefreshIndicatorStatus? status) {
    if (_status == status || !mounted) return;
    setState(() => _status = status);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        RefreshIndicator.noSpinner(
          onRefresh: widget.onRefresh,
          onStatusChange: _handleStatusChange,
          notificationPredicate: widget.notificationPredicate,
          triggerMode: widget.triggerMode,
          child: widget.child,
        ),
        if (_status == RefreshIndicatorStatus.snap ||
            _status == RefreshIndicatorStatus.refresh)
          const Positioned(
            top: 8,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: ScoutlyLoadingIndicator(width: 72, height: 72),
              ),
            ),
          ),
      ],
    );
  }
}
