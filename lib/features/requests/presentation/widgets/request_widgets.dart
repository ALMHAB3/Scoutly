import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../../core/services/api_result.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/customer_request.dart';

/// Loads a list and shows it, or says why there is nothing to show.
class RequestList<T> extends StatefulWidget {
  const RequestList({
    super.key,
    required this.loader,
    required this.itemBuilder,
    required this.icon,
    required this.emptyTitle,
    this.emptyBody,
  });

  final Future<ApiResult<List<T>>> Function() loader;

  /// Builds one entry; calling `reload` reads the list again.
  final Widget Function(T item, Future<void> Function() reload) itemBuilder;
  final IconData icon;
  final String emptyTitle;
  final String? emptyBody;

  @override
  State<RequestList<T>> createState() => RequestListState<T>();
}

class RequestListState<T> extends State<RequestList<T>> {
  List<T>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    final result = await widget.loader();
    if (!mounted) return;
    setState(() {
      _items = result.data ?? _items;
      _error = result.isFailure
          ? result.errorMessage ?? AppLocalizations.of(context).genericError
          : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final items = _items;
    if (_error == null && items == null) {
      return Center(child: CircularProgressIndicator(color: context.uiPrimary));
    }
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_error != null)
            AppEmptyState(
              icon: Icons.cloud_off_rounded,
              title: _error!,
              isError: true,
              actions: [
                AppButton.label(
                    text: l10n.retry, expand: false, onPressed: reload),
              ],
            )
          else if (items!.isEmpty)
            AppEmptyState(
              icon: widget.icon,
              title: widget.emptyTitle,
              body: widget.emptyBody,
            )
          else
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: widget.itemBuilder(item, reload),
              ),
        ],
      ),
    );
  }
}

/// A request: its title and status, its details, and why it was rejected.
class RequestCard extends StatelessWidget {
  const RequestCard({
    super.key,
    required this.title,
    required this.request,
    required this.details,
    this.actions,
  });

  final String title;
  final CustomerRequest request;

  /// Label and value of each line; empty values are left out.
  final List<(String, String)> details;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (icon, label, color) = switch (request.status) {
      _ when request.isPaid => (
          Icons.verified_rounded,
          l10n.tripRequestPaid,
          context.uiSuccess
        ),
      RequestStatus.pending => (
          Icons.schedule_rounded,
          l10n.visaStatusPending,
          context.uiWarning
        ),
      RequestStatus.approved => (
          Icons.check_circle_outline_rounded,
          l10n.visaStatusApproved,
          context.uiSuccess
        ),
      RequestStatus.rejected => (
          Icons.cancel_outlined,
          l10n.visaStatusRejected,
          context.uiDanger
        ),
    };
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              height: 1.4,
              fontWeight: FontWeight.w800,
              color: context.uiInk,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final (name, value) in details)
            if (value.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text.rich(
                  TextSpan(
                    text: '$name: ',
                    style: TextStyle(color: context.uiMuted),
                    children: [
                      TextSpan(
                        text: value,
                        style: TextStyle(
                            color: context.uiInk, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  style: const TextStyle(fontSize: 14, height: 1.5),
                ),
              ),
          if (request.reviewNote.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              l10n.visaRejectedReason(request.reviewNote),
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                fontWeight: FontWeight.w600,
                color: context.uiDanger,
              ),
            ),
          ],
          if (actions != null) ...[const SizedBox(height: 12), actions!],
        ],
      ),
    );
  }
}

typedef RequestReviewer = Future<ApiResult<void>> Function(
  int id, {
  required bool approve,
  String? note,
});

/// The administrator's approve and reject buttons of a waiting request.
class ReviewButtons extends StatefulWidget {
  const ReviewButtons({
    super.key,
    required this.id,
    required this.reviewer,
    required this.onReviewed,
    this.reasonRequired = false,
  });

  final int id;
  final RequestReviewer reviewer;
  final Future<void> Function() onReviewed;
  final bool reasonRequired;

  @override
  State<ReviewButtons> createState() => _ReviewButtonsState();
}

class _ReviewButtonsState extends State<ReviewButtons> {
  bool _busy = false;

  Future<void> _review(bool approve) async {
    final l10n = AppLocalizations.of(context);
    String? note;
    if (!approve) {
      note = await showDialog<String>(
        context: context,
        builder: (_) => _ReasonDialog(required: widget.reasonRequired),
      );
      if (note == null || !mounted) return;
    }
    setState(() => _busy = true);
    final result =
        await widget.reviewer(widget.id, approve: approve, note: note);
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.isFailure) {
      AppSnackbar.error(context, result.errorMessage ?? l10n.genericError);
    } else {
      AppSnackbar.success(
          context, approve ? l10n.requestApproved : l10n.requestRejected);
    }
    // Also after a failure: someone else may have decided already.
    await widget.onReviewed();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(
          child: AppButton(
            key: ValueKey('reject-${widget.id}'),
            onPressed: _busy ? null : () => _review(false),
            variant: AppButtonVariant.secondary,
            child: Text(l10n.visaReject),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: AppButton(
            key: ValueKey('approve-${widget.id}'),
            onPressed: _busy ? null : () => _review(true),
            loading: _busy,
            child: Text(l10n.visaApprove),
          ),
        ),
      ],
    );
  }
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.required});

  final bool required;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();
  bool _missing = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _send() {
    final reason = _reason.text.trim();
    if (reason.isEmpty && widget.required) {
      setState(() => _missing = true);
      return;
    }
    Navigator.pop(context, reason);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.requestRejectTitle),
      content: TextField(
        key: const ValueKey('reject-reason'),
        controller: _reason,
        autofocus: true,
        minLines: 2,
        maxLines: 4,
        maxLength: 500,
        decoration: InputDecoration(
          labelText: widget.required
              ? l10n.requestRejectReason
              : l10n.visaRejectReason,
          helperText: l10n.requestRejectReasonHint,
          helperMaxLines: 2,
          errorText: _missing ? l10n.requestReasonRequired : null,
        ),
      ),
      actions: [
        AppButton.label(
          text: l10n.partnerCancel,
          onPressed: () => Navigator.pop(context),
          variant: AppButtonVariant.text,
        ),
        AppButton(
          key: const ValueKey('reject-confirm'),
          onPressed: _send,
          expand: false,
          child: Text(l10n.visaReject),
        ),
      ],
    );
  }
}

/// A form field that opens the date picker.
class RequestDateField extends StatelessWidget {
  const RequestDateField({
    super.key,
    required this.label,
    required this.value,
    required this.first,
    required this.last,
    required this.onPicked,
    this.initial,
    this.error,
  });

  final String label;
  final DateTime? value;
  final DateTime first;
  final DateTime last;
  final DateTime? initial;
  final ValueChanged<DateTime> onPicked;
  final String? error;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: value ?? initial ?? first,
              firstDate: first,
              lastDate: last,
            );
            if (picked != null) onPicked(picked);
          },
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              prefixIcon: const Icon(Icons.calendar_today_outlined),
              errorText: error,
            ),
            child: Text(
              value == null
                  ? AppLocalizations.of(context).visaPickDate
                  : requestDate(context, value),
              style: TextStyle(
                  color: value == null ? context.uiMuted : context.uiInk),
            ),
          ),
        ),
      );
}

String requestDate(BuildContext context, DateTime? value) => value == null
    ? ''
    : DateFormat.yMMMd(Localizations.localeOf(context).languageCode)
        .format(value);
