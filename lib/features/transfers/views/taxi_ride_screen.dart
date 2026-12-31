import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/mvvm/view_model_builder.dart';
import '../../../global_widgets/currency_amount_text.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/transfer_model.dart';
import '../view_models/taxi_ride_view_model.dart';
import 'widgets/taxi_driver_card.dart';
import 'widgets/taxi_quick_actions.dart';
import 'widgets/taxi_ride_map.dart';
import 'widgets/taxi_ride_status_card.dart';
import 'widgets/taxi_timeline.dart';

/// One booked taxi ride, laid out like ride-hailing apps: the route on a map,
/// and a sheet with the ride status, the driver and car, quick actions and
/// the trip timeline.
///
/// Everything shown comes from the booking. There is no live driver
/// location: the map shows the booked route, and the driver block stays a
/// "driver will be assigned" note until the taxi partner assigns one.
class TaxiRideScreen extends StatelessWidget {
  const TaxiRideScreen({
    super.key,
    required this.ride,
    this.create = TaxiRideViewModel.new,
    this.showMapTiles = true,
  });

  final TransferModel ride;
  final TaxiRideViewModel Function(TransferModel ride) create;

  /// Off in widget tests, which have no network for map tiles.
  final bool showMapTiles;

  Future<void> _launch(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // No phone or SMS app (for example on a tablet): nothing to do.
    }
  }

  Future<void> _share(BuildContext context, TaxiRideViewModel viewModel) async {
    final l10n = AppLocalizations.of(context);
    final material = MaterialLocalizations.of(context);
    final pickupAt = viewModel.pickupAt;
    final ride = viewModel.ride;
    final when = '${material.formatShortMonthDay(pickupAt)} · '
        '${material.formatTimeOfDay(TimeOfDay.fromDateTime(pickupAt))}';
    final lines = [
      l10n.taxiShareText(ride.pickupLocation, ride.dropoffLocation, when),
      if (ride.hasDriver) l10n.taxiShareDriver(ride.driverName!.trim()),
      if (ride.vehiclePlate != null)
        '${l10n.taxiPlateLabel}: ${ride.vehiclePlate}',
    ];
    await Share.share(lines.join('\n'));
  }

  @override
  Widget build(BuildContext context) =>
      ViewModelBuilder(create: () => create(ride), builder: _page);

  Widget _page(BuildContext context, TaxiRideViewModel viewModel) {
    final l10n = AppLocalizations.of(context);
    final ride = viewModel.ride;
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      body: Stack(
        children: [
          Positioned.fill(
            child: TaxiRideMap(ride: ride, showTiles: showMapTiles),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  AppIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip:
                        MaterialLocalizations.of(context).backButtonTooltip,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  AppIconButton(
                    icon: Icons.ios_share_rounded,
                    tooltip: l10n.taxiShareRide,
                    onPressed: () => _share(context, viewModel),
                  ),
                ],
              ),
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: 0.5,
            minChildSize: 0.32,
            maxChildSize: 0.92,
            builder: (context, scroll) => DecoratedBox(
              decoration: BoxDecoration(
                color: context.uiSurface,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(26)),
                boxShadow: const [
                  BoxShadow(color: AppColors.shadowSoft, blurRadius: 18),
                ],
              ),
              // The sheet stays clear of the status bar.
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: ScoutlyRefreshIndicator(
                  onRefresh: viewModel.refresh,
                  child: ListView(
                    key: const ValueKey('taxi-ride-sheet'),
                    controller: scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                    children: [
                      Center(
                        child: Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: context.uiBorder,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TaxiRideStatusCard(ride: ride, create: create),
                      const SizedBox(height: 14),
                      TaxiDriverCard(ride: ride),
                      const SizedBox(height: 12),
                      TaxiQuickActions(
                        phone: viewModel.phone,
                        onCall: (phone) =>
                            _launch(Uri(scheme: 'tel', path: phone)),
                        onMessage: (phone) =>
                            _launch(Uri(scheme: 'sms', path: phone)),
                        onShare: () => _share(context, viewModel),
                      ),
                      const SizedBox(height: 18),
                      AppSectionTitle(l10n.taxiTimelineTitle),
                      const SizedBox(height: 10),
                      TaxiTimeline(viewModel: viewModel),
                      const SizedBox(height: 18),
                      _PaymentRow(ride: ride),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  final TransferModel ride;
  const _PaymentRow({required this.ride});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Icon(Icons.payments_outlined, color: context.uiPrimary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.taxiPaidLabel,
              style:
                  TextStyle(fontWeight: FontWeight.w700, color: context.uiInk),
            ),
          ),
          CurrencyAmountText(
            amount: ride.priceUSD,
            style: TextStyle(fontWeight: FontWeight.w800, color: context.uiInk),
          ),
        ],
      ),
    );
  }
}
