import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../l10n/app_localizations.dart';
import 'app_snackbar.dart';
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

  /// Reads the page again; what it shows stays until the answer. False when
  /// there was none, which the customer is then told.
  final Future<bool> Function() onRefresh;

  /// Scrolls, also when it is short: a list, a scroll view with
  /// [AlwaysScrollableScrollPhysics] or a [PullableState].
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

  Future<void> _refresh() async {
    final done = await widget.onRefresh();
    if (done || !mounted) return;
    AppSnackbar.error(context, AppLocalizations.of(context).refreshFailed);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        RefreshIndicator.noSpinner(
          onRefresh: _refresh,
          onStatusChange: _handleStatusChange,
          notificationPredicate: widget.notificationPredicate,
          triggerMode: widget.triggerMode,
          child: widget.child,
        ),
        if (_status == RefreshIndicatorStatus.snap ||
            _status == RefreshIndicatorStatus.refresh)
          Positioned(
            // Pages without an app bar reach under the status bar.
            top: 8 + MediaQuery.paddingOf(context).top,
            left: 0,
            right: 0,
            child: const IgnorePointer(child: Center(child: _CamelBadge())),
          ),
      ],
    );
  }
}

/// The camel on a white disc: a pull can be over a page of any color, also of
/// its own, over text and over a photo.
class _CamelBadge extends StatelessWidget {
  const _CamelBadge();

  @override
  Widget build(BuildContext context) => Container(
        width: 72,
        height: 72,
        padding: const EdgeInsets.all(9),
        decoration: const BoxDecoration(
          color: AppColors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
                color: AppColors.shadowSoft,
                blurRadius: 12,
                offset: Offset(0, 3)),
          ],
        ),
        child: const ScoutlyLoadingIndicator(),
      );
}

/// A state that fills the page, such as "nothing found" or an error, which can
/// be pulled down like a list.
class PullableState extends StatelessWidget {
  const PullableState({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(child: child),
          ),
        ),
      );
}
