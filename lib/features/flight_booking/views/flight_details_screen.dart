import 'package:flutter/material.dart';

import '../../../core/security/no_screenshot_mixin.dart';
import '../../../core/utils/money_format.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/flight_search.dart';
import '../view_models/flight_details_view_model.dart';
import '../view_models/flight_traveler.dart';
import 'flight_labels.dart';
import 'flight_review_pay_screen.dart';
import 'widgets/flight_checkout_widgets.dart';
import 'widgets/flight_fare_section.dart';
import 'widgets/flight_seats_section.dart';
import 'widgets/flight_traveler_card.dart';
import 'widgets/flight_travelers_section.dart';

/// Everything about the flight that has to be known before it is paid: the
/// class, the travelers and their seats.
class FlightDetailsScreen extends StatefulWidget {
  const FlightDetailsScreen({
    super.key,
    required this.choice,
    this.create = FlightDetailsViewModel.new,
  });

  final FlightChoice choice;
  final FlightDetailsViewModel Function(FlightChoice choice) create;

  @override
  State<FlightDetailsScreen> createState() => _FlightDetailsScreenState();
}

class _FlightDetailsScreenState extends State<FlightDetailsScreen>
    with NoScreenshotMixin, WidgetsBindingObserver {
  late final _viewModel = widget.create(widget.choice);
  final _formKey = GlobalKey<FormState>();
  final _seatsKey = GlobalKey();
  final _fieldKeys = <(FlightTraveler, TravelerField), FlightFieldKey>{};
  bool _isPaying = false;

  FlightFieldKey _keyOf(FlightTraveler traveler, TravelerField field) =>
      _fieldKeys.putIfAbsent((traveler, field), FlightFieldKey.new);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _viewModel.start(
      onSeatLost: () => AppSnackbar.info(
          context, AppLocalizations.of(context).seatNoLongerAvailable),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _viewModel.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _viewModel.loadSeats();
  }

  void _useSavedPassport() {
    _viewModel.useSavedPassport();
    AppSnackbar.success(
        context, AppLocalizations.of(context).savedPassportFilled);
  }

  Future<void> _continue() async {
    final step = _viewModel.check();
    _formKey.currentState?.validate();
    if (step == FlightDetailsStep.payment) return _openPayment();
    FocusScope.of(context).unfocus();
    if (step == FlightDetailsStep.seats) {
      _scrollTo(_seatsKey);
    } else if (_viewModel.firstProblem case (final traveler, final field)?) {
      _scrollTo(_keyOf(traveler, field));
    }
  }

  void _scrollTo(GlobalKey key) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = key.currentContext;
        if (target == null) return;
        Scrollable.ensureVisible(
          target,
          alignment: 0.15,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      });

  Future<void> _openPayment() async {
    if (_isPaying) return;
    _isPaying = true;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
          builder: (_) => FlightReviewPayScreen(details: _viewModel)),
    );
    _isPaying = false;
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _viewModel, builder: _page);

  Widget _page(BuildContext context, Widget? _) {
    final l10n = AppLocalizations.of(context);
    final labels = CheckoutLabels(l10n);
    final fare = _viewModel.fare;
    final charge = _viewModel.charge;
    return CheckoutScaffold(
      header: FlightBookingFlowHeader(
        title: labels.tripDetails,
        activeStep: 0,
        onBack: () => Navigator.of(context).maybePop(),
      ),
      footer: CheckoutFooter(
        key: const ValueKey('trip-details-footer'),
        total: formatCurrencyAmount(
          charge.amount,
          charge.currency,
          locale: l10n.localeName.split('_').first,
        ),
        caption: '${fare == null ? '' : labels.fareForClass(fare.id)} · '
            '${labels.travellerPrice(_viewModel.travelers.length)}',
        buttonLabel: labels.continueLabel,
        onPressed: _viewModel.isLoading ? null : _continue,
        loading: _viewModel.isSubmitting,
      ),
      child: _viewModel.isLoading && _viewModel.seatMap == null
          ? const Center(child: ScoutlyLoadingIndicator())
          : Form(
              key: _formKey,
              autovalidateMode: _viewModel.hasSubmitted
                  ? AutovalidateMode.onUserInteraction
                  : AutovalidateMode.disabled,
              child: ScoutlyRefreshIndicator(
                onRefresh: _viewModel.refresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 13, 16, 18),
                  children: [
                    // One child: a field that is scrolled away has to exist to
                    // show its mistake.
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CheckoutRouteCaption(flight: _viewModel.flight),
                        const SizedBox(height: 18),
                        FlightFareSection(_viewModel),
                        const SizedBox(height: 22),
                        FlightTravelersSection(
                          _viewModel,
                          keyOf: _keyOf,
                          onUseSavedPassport: _useSavedPassport,
                        ),
                        const SizedBox(height: 22),
                        FlightSeatsSection(_viewModel, key: _seatsKey),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// Shown when the page is opened without a flight.
class FlightMissing extends StatelessWidget {
  const FlightMissing({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: context.uiPageBackground,
        appBar: AppBar(
          leading: IconButton(
            tooltip: AppLocalizations.of(context).back,
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: Text(AppLocalizations.of(context).flightConfirmBookingTitle),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.warning_amber_rounded,
                    color: context.uiMuted, size: 34),
                const SizedBox(height: 12),
                Text(AppLocalizations.of(context).flightSearchError,
                    textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      );
}
