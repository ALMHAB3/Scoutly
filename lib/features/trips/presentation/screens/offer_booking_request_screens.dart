import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/services/api_service.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/offer_booking_request.dart';

class OfferBookingRequestDraft {
  final DateTime preferredTravelDate;
  final int travelers;
  final String customerNote;

  const OfferBookingRequestDraft({
    required this.preferredTravelDate,
    required this.travelers,
    required this.customerNote,
  });
}

Future<OfferBookingRequestDraft?> showOfferBookingRequestDialog(
  BuildContext context,
) =>
    showDialog<OfferBookingRequestDraft>(
      context: context,
      builder: (_) => const _OfferBookingRequestDialog(),
    );

class _OfferBookingRequestDialog extends StatefulWidget {
  const _OfferBookingRequestDialog();

  @override
  State<_OfferBookingRequestDialog> createState() =>
      _OfferBookingRequestDialogState();
}

class _OfferBookingRequestDialogState
    extends State<_OfferBookingRequestDialog> {
  final _noteController = TextEditingController();
  final _travelersController = TextEditingController(text: '1');
  DateTime _travelDate = DateTime.now().add(const Duration(days: 14));
  String? _travelersError;

  @override
  void dispose() {
    _noteController.dispose();
    _travelersController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _travelDate.isBefore(now) ? now : _travelDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 730)),
    );
    if (selected != null && mounted) setState(() => _travelDate = selected);
  }

  int? _parseTravelers() {
    final normalized = _travelersController.text.trim().replaceAllMapped(
      RegExp(r'[٠-٩۰-۹]'),
      (match) {
        final digit = match.group(0)!.runes.single;
        final base = digit >= 0x06F0 ? 0x06F0 : 0x0660;
        return String.fromCharCode(digit - base + 0x30);
      },
    );
    return int.tryParse(normalized);
  }

  void _submit() {
    final travelers = _parseTravelers();
    if (travelers == null || travelers < 1 || travelers > 10) {
      setState(() => _travelersError =
          AppLocalizations.of(context).requestBookingTravelersInvalid);
      return;
    }
    Navigator.pop(
      context,
      OfferBookingRequestDraft(
        preferredTravelDate: _travelDate,
        travelers: travelers,
        customerNote: _noteController.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    return AlertDialog(
      title: Text(l10n.requestBookingFormTitle),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.requestBookingNotice,
                  style: TextStyle(color: context.uiMuted, height: 1.45)),
              const SizedBox(height: 8),
              Text(l10n.requestBookingNoCharge,
                  style: TextStyle(
                      color: context.uiPrimary, fontWeight: FontWeight.w700)),
              const SizedBox(height: 20),
              Text(l10n.requestBookingDate,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_month_outlined),
                label: Text(DateFormat.yMMMd(locale).format(_travelDate)),
              ),
              const SizedBox(height: 16),
              Text(l10n.requestBookingTravelers,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              TextField(
                controller: _travelersController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                maxLength: 2,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹]')),
                ],
                onChanged: (_) {
                  if (_travelersError != null) {
                    setState(() => _travelersError = null);
                  }
                },
                decoration: InputDecoration(
                  hintText: l10n.requestBookingTravelersHint,
                  errorText: _travelersError,
                  counterText: '',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _noteController,
                maxLines: 3,
                maxLength: 1000,
                decoration: InputDecoration(
                  labelText: l10n.requestBookingNotes,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.adminReviewCancel),
        ),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.send_rounded, size: 18),
          label: Text(l10n.requestBookingSend),
        ),
      ],
    );
  }
}

class OfferBookingRequestsScreen extends StatefulWidget {
  const OfferBookingRequestsScreen({super.key});

  @override
  State<OfferBookingRequestsScreen> createState() =>
      _OfferBookingRequestsScreenState();
}

class _OfferBookingRequestsScreenState
    extends State<OfferBookingRequestsScreen> {
  List<OfferBookingRequest> _requests = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await ApiService.instance.getMyOfferBookingRequests();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.isSuccess && result.data != null) {
        _requests = result.data!;
      } else {
        _error = result.errorMessage;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.myOfferRequests)),
      body: _loading
          ? const Center(child: ScoutlyLoadingIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        AppButton.label(
                          text: l10n.adminRefresh,
                          onPressed: reload,
                          expand: false,
                        ),
                      ],
                    ),
                  ),
                )
              : _requests.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          l10n.noOfferRequests,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: context.uiMuted),
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: reload,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                        children: [
                          _RequestNotice(text: l10n.requestBookingNoCharge),
                          const SizedBox(height: 12),
                          for (final request in _requests)
                            _RequestCard(request: request),
                        ],
                      ),
                    ),
    );
  }
}

class AdminOfferBookingRequests extends StatefulWidget {
  const AdminOfferBookingRequests({super.key});

  @override
  State<AdminOfferBookingRequests> createState() =>
      AdminOfferBookingRequestsState();
}

class AdminOfferBookingRequestsState extends State<AdminOfferBookingRequests> {
  List<OfferBookingRequest> _requests = [];
  bool _loading = true;
  String? _error;
  final Set<String> _saving = {};

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await ApiService.instance.getAdminOfferBookingRequests();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.isSuccess && result.data != null) {
        _requests = result.data!;
      } else {
        _error = result.errorMessage;
      }
    });
  }

  Future<void> _review(
    OfferBookingRequest request, {
    required bool available,
  }) async {
    final decision = await _showReviewDialog(context, request, available);
    if (decision == null) return;
    setState(() => _saving.add(request.id));
    final result = await ApiService.instance.reviewOfferBookingRequest(
      requestId: int.tryParse(request.id) ?? 0,
      status: available ? 'availability_confirmed' : 'unavailable',
      confirmedPriceUsd: decision.price,
      adminNote: decision.note,
    );
    if (!mounted) return;
    setState(() => _saving.remove(request.id));
    if (!result.isSuccess) {
      AppSnackbar.error(context,
          result.errorMessage ?? AppLocalizations.of(context).adminLoadFailed);
      return;
    }
    AppSnackbar.success(
        context, AppLocalizations.of(context).adminRequestUpdated);
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RequestNotice(text: l10n.adminOfferRequestInstructions),
        const SizedBox(height: 12),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: ScoutlyLoadingIndicator()),
          )
        else if (_error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                AppButton.label(
                  text: l10n.adminRefresh,
                  onPressed: reload,
                  expand: false,
                ),
              ],
            ),
          )
        else if (_requests.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(l10n.noOfferRequests,
                  style: TextStyle(color: context.uiMuted)),
            ),
          )
        else
          for (final request in _requests)
            _AdminRequestCard(
              request: request,
              saving: _saving.contains(request.id),
              onConfirm: () => _review(request, available: true),
              onUnavailable: () => _review(request, available: false),
            ),
      ],
    );
  }
}

class _RequestNotice extends StatelessWidget {
  final String text;
  const _RequestNotice({required this.text});

  @override
  Widget build(BuildContext context) => AppCard(
        shadow: false,
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, color: context.uiPrimary),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: const TextStyle(height: 1.4))),
          ],
        ),
      );
}

class _RequestCard extends StatelessWidget {
  final OfferBookingRequest request;
  const _RequestCard({required this.request});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final status = _statusLabel(l10n, request.status);
    final statusColor = _statusColor(context, request.status);
    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 68,
                  height: 68,
                  child: AppNetworkImage(
                    url: request.imageUrl,
                    fallbackIcon: Icons.travel_explore_rounded,
                    fallbackGradient: const LinearGradient(
                      colors: [AppColors.primary, AppColors.accentTeal],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(request.displayTitle(lang),
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (request.offerLocation.isNotEmpty)
                      Text(request.offerLocation,
                          style: TextStyle(color: context.uiMuted)),
                    const SizedBox(height: 6),
                    Text('${l10n.offerRequestReference}: ${request.reference}',
                        style: TextStyle(fontSize: 12, color: context.uiMuted)),
                  ],
                ),
              ),
              _StatusChip(label: status, color: statusColor),
            ],
          ),
          const SizedBox(height: 12),
          _RequestDetails(request: request, locale: locale),
          if (request.status == 'availability_confirmed') ...[
            const SizedBox(height: 8),
            Text(
              l10n.offerRequestFollowup,
              style: TextStyle(color: context.uiMuted, height: 1.4),
            ),
          ],
          if (request.adminNote.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(l10n.offerRequestAdminNote,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(request.adminNote),
          ],
        ],
      ),
    );
  }
}

class _AdminRequestCard extends StatelessWidget {
  final OfferBookingRequest request;
  final bool saving;
  final VoidCallback onConfirm;
  final VoidCallback onUnavailable;

  const _AdminRequestCard({
    required this.request,
    required this.saving,
    required this.onConfirm,
    required this.onUnavailable,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  request.displayTitle(lang),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              _StatusChip(
                label: _statusLabel(l10n, request.status),
                color: _statusColor(context, request.status),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text('${l10n.offerRequestReference}: ${request.reference}'),
          Text('${l10n.offerRequestCustomer}: ${request.customerName}'),
          Text(request.customerEmail),
          if (request.customerPhone.isNotEmpty) Text(request.customerPhone),
          if (request.offerLocation.isNotEmpty) Text(request.offerLocation),
          const SizedBox(height: 8),
          _RequestDetails(request: request, locale: locale),
          if (request.customerNote.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('${l10n.requestBookingNotes}: ${request.customerNote}'),
          ],
          if (request.adminNote.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('${l10n.offerRequestAdminNote}: ${request.adminNote}'),
          ],
          if (request.status == 'pending') ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                AppButton.icon(
                  onPressed: saving ? null : onConfirm,
                  icon: const Icon(Icons.verified_outlined, size: 18),
                  label: Text(l10n.adminConfirmAvailability),
                ),
                OutlinedButton.icon(
                  onPressed: saving ? null : onUnavailable,
                  icon: const Icon(Icons.block_outlined, size: 18),
                  label: Text(l10n.adminMarkUnavailable),
                ),
              ],
            ),
          ],
          if (saving)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: SizedBox(
                width: 20,
                height: 20,
                child: ScoutlyLoadingIndicator(width: 20, height: 20),
              ),
            ),
        ],
      ),
    );
  }
}

class _RequestDetails extends StatelessWidget {
  final OfferBookingRequest request;
  final String locale;
  const _RequestDetails({required this.request, required this.locale});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final date = request.preferredTravelDate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (date != null)
          Text(
              '${l10n.requestBookingDate}: ${DateFormat.yMMMd(locale).format(date)}'),
        Text(l10n.offerRequestTravelersCount(request.travelers)),
        Row(
          children: [
            Text('${l10n.offerRequestEstimatedPrice}: '),
            CurrencyAmountText(
              amount: request.estimatedPriceUsd,
              decimalDigits: 0,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        if (request.confirmedPriceUsd != null)
          Row(
            children: [
              Text('${l10n.offerRequestConfirmedPrice}: '),
              CurrencyAmountText(
                amount: request.confirmedPriceUsd!,
                decimalDigits: 0,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  const _StatusChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label,
            style: TextStyle(
                color: color, fontSize: 11, fontWeight: FontWeight.w700)),
      );
}

String _statusLabel(AppLocalizations l10n, String status) => switch (status) {
      'availability_confirmed' => l10n.offerRequestAvailabilityConfirmed,
      'unavailable' => l10n.offerRequestUnavailable,
      _ => l10n.offerRequestPending,
    };

Color _statusColor(BuildContext context, String status) => switch (status) {
      'availability_confirmed' => context.uiSuccess,
      'unavailable' => context.uiDanger,
      _ => context.uiWarning,
    };

class _ReviewDecision {
  final double? price;
  final String note;
  const _ReviewDecision({required this.price, required this.note});
}

Future<_ReviewDecision?> _showReviewDialog(
  BuildContext context,
  OfferBookingRequest request,
  bool available,
) {
  final l10n = AppLocalizations.of(context);
  final priceController =
      TextEditingController(text: request.estimatedPriceUsd.toStringAsFixed(2));
  final noteController = TextEditingController();
  var priceError = false;
  return showDialog<_ReviewDecision>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(available
            ? l10n.adminConfirmAvailability
            : l10n.adminMarkUnavailable),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (available)
              TextField(
                controller: priceController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: l10n.adminFinalPriceUsd,
                  errorText:
                      priceError ? l10n.adminInvalidConfirmedPrice : null,
                  border: const OutlineInputBorder(),
                ),
              ),
            if (available) const SizedBox(height: 12),
            TextField(
              controller: noteController,
              maxLines: 3,
              maxLength: 1000,
              decoration: InputDecoration(
                labelText: l10n.adminReviewNote,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.adminReviewCancel),
          ),
          FilledButton(
            onPressed: () {
              final price = double.tryParse(priceController.text.trim());
              if (available && (price == null || price <= 0)) {
                setDialogState(() => priceError = true);
                return;
              }
              Navigator.pop(
                dialogContext,
                _ReviewDecision(
                  price: available ? price : null,
                  note: noteController.text.trim(),
                ),
              );
            },
            child: Text(l10n.adminReviewSave),
          ),
        ],
      ),
    ),
  ).whenComplete(() {
    priceController.dispose();
    noteController.dispose();
  });
}
