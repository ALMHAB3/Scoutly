import 'package:flutter/material.dart';

import '../../../core/utils/price_format.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/travel_package_model.dart';
import '../view_models/trip_request_view_model.dart';
import 'my_trip_requests_screen.dart';
import 'widgets/request_widgets.dart';

/// Asks for a ready-made trip. The administrator approves or rejects it, so
/// nothing is paid here and no passport is asked for.
class TripRequestScreen extends StatefulWidget {
  const TripRequestScreen({super.key, required this.package});

  final TravelPackage package;

  @override
  State<TripRequestScreen> createState() => _TripRequestScreenState();
}

class _TripRequestScreenState extends State<TripRequestScreen> {
  late final _viewModel = TripRequestViewModel(widget.package);
  final _formKey = GlobalKey<FormState>();
  final _note = TextEditingController();
  late final _phone = TextEditingController(text: _viewModel.customerPhone);

  @override
  void dispose() {
    _note.dispose();
    _phone.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  void _send() {
    // Shows what is wrong beside each field; the view model decides.
    _formKey.currentState!.validate();
    _viewModel.send(phone: _phone.text, note: _note.text);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => _page(context),
      );

  Widget _page(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final request = _viewModel;
    final package = widget.package;
    final title =
        package.displayTitle(Localizations.localeOf(context).languageCode);
    final today = DateUtils.dateOnly(DateTime.now());
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(title: Text(l10n.tripRequestTitle)),
      body: request.isSent
          ? AppEmptyState(
              icon: Icons.mark_email_read_outlined,
              title: l10n.tripRequestSent,
              body: l10n.tripRequestSentBody,
              actions: [
                AppButton(
                  onPressed: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute(
                          builder: (_) => const MyTripRequestsScreen())),
                  child: Text(l10n.tripRequestsMine),
                ),
              ],
            )
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 20,
                      height: 1.4,
                      fontWeight: FontWeight.w800,
                      color: context.uiInk,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.hotelNightsSummary(package.durationNights),
                    style: TextStyle(fontSize: 14, color: context.uiMuted),
                  ),
                  const SizedBox(height: 16),
                  AppCard(
                    padding: const EdgeInsets.all(16),
                    shadow: false,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline_rounded,
                            size: 22, color: context.uiPrimary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.tripRequestPayLater,
                                style: TextStyle(
                                    fontSize: 16,
                                    height: 1.5,
                                    fontWeight: FontWeight.w800,
                                    color: context.uiInk),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                l10n.tripRequestNoPassport,
                                style: TextStyle(
                                    fontSize: 14,
                                    height: 1.6,
                                    color: context.uiInk),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  RequestDateField(
                    key: const ValueKey('trip-request-date'),
                    label: l10n.tripRequestStart,
                    value: request.start,
                    first: today,
                    last: today.add(const Duration(days: 365)),
                    error: request.startMissing ? l10n.visaFieldRequired : null,
                    onPicked: (date) => request.start = date,
                  ),
                  AppCounter(
                    label: l10n.tripRequestTravelers,
                    icon: Icons.people_outline_rounded,
                    value: request.travelers,
                    min: 1,
                    max: TripRequestViewModel.maxTravelers,
                    onChanged: (value) => request.travelers = value,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const ValueKey('trip-request-phone'),
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: l10n.visaPhone,
                      prefixIcon: const Icon(Icons.phone_outlined),
                    ),
                    validator: (value) =>
                        TripRequestViewModel.isValidPhone(value!)
                            ? null
                            : l10n.tripRequestPhoneInvalid,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _note,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 500,
                    decoration:
                        InputDecoration(labelText: l10n.tripRequestNote),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                          child: Text(l10n.tripRequestTotal,
                              style: TextStyle(
                                  fontSize: 15, color: context.uiMuted))),
                      const SizedBox(width: 12),
                      Text(
                        formatPrice(context, request.total),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: context.uiInk,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (request.error != null) ...[
                    Text(request.error!,
                        style:
                            TextStyle(fontSize: 14, color: context.uiDanger)),
                    const SizedBox(height: 12),
                  ],
                  AppButton(
                    key: const ValueKey('trip-request-send'),
                    onPressed: _send,
                    loading: request.isSending,
                    child: Text(l10n.requestSend),
                  ),
                ],
              ),
            ),
    );
  }
}
