import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/security/no_screenshot_mixin.dart';
import '../../../../core/services/api_result.dart';
import '../../../../core/services/api_service.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/customer_request.dart';
import '../../../visa/presentation/screens/admin_visa_screen.dart';
import '../widgets/request_widgets.dart';
import 'passport_screen.dart';
import 'trip_request_screens.dart';

/// Everything customers wait for: trips, passports and visas.
class AdminRequestsScreen extends StatefulWidget {
  const AdminRequestsScreen({super.key});

  @override
  State<AdminRequestsScreen> createState() => _AdminRequestsScreenState();
}

class _AdminRequestsScreenState extends State<AdminRequestsScreen>
    with NoScreenshotMixin {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final api = ApiService.instance;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: context.uiPageBackground,
        appBar: AppBar(
          title: Text(l10n.adminRequestsTitle),
          bottom: TabBar(tabs: [
            Tab(text: l10n.adminRequestsTrips),
            Tab(text: l10n.adminRequestsPassports),
            Tab(text: l10n.adminRequestsVisas),
          ]),
        ),
        body: TabBarView(children: [
          RequestList<TripRequest>(
            loader: api.getAdminTripRequests,
            icon: Icons.luggage_outlined,
            emptyTitle: l10n.adminTripRequestsEmpty,
            itemBuilder: (item, reload) => TripRequestCard(
              request: item,
              actions: item.isPending
                  ? ReviewButtons(
                      id: item.id,
                      reviewer: api.reviewTripRequest,
                      onReviewed: reload,
                    )
                  : null,
            ),
          ),
          RequestList<PassportRequest>(
            loader: api.getAdminPassportRequests,
            icon: Icons.badge_outlined,
            emptyTitle: l10n.adminPassportRequestsEmpty,
            itemBuilder: (item, reload) => PassportRequestCard(
              request: item,
              actions: item.isPending
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (item.hasPhoto)
                          AppButton.icon(
                            key: ValueKey('passport-photo-${item.id}'),
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (_) => _PassportPhoto(id: item.id),
                            ),
                            icon: const Icon(Icons.image_outlined),
                            label: Text(l10n.passportPhotoShow),
                            variant: AppButtonVariant.text,
                          )
                        else
                          Text(
                            l10n.passportPhotoNone,
                            style:
                                TextStyle(fontSize: 14, color: context.uiMuted),
                          ),
                        const SizedBox(height: 8),
                        ReviewButtons(
                          id: item.id,
                          reviewer: api.reviewPassportRequest,
                          onReviewed: reload,
                          reasonRequired: true,
                        ),
                      ],
                    )
                  : null,
            ),
          ),
          const AdminVisaScreen(embedded: true),
        ]),
      ),
    );
  }
}

class _PassportPhoto extends StatefulWidget {
  const _PassportPhoto({required this.id});

  final int id;

  @override
  State<_PassportPhoto> createState() => _PassportPhotoState();
}

class _PassportPhotoState extends State<_PassportPhoto> {
  late final Future<ApiResult<Uint8List>> _photo =
      ApiService.instance.getPassportPhoto(widget.id);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Dialog(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded),
            ),
          ),
          Flexible(
            child: FutureBuilder(
              future: _photo,
              builder: (context, snapshot) {
                final result = snapshot.data;
                if (result == null) {
                  return const SizedBox(
                    height: 200,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final bytes = result.data;
                return bytes == null
                    ? AppEmptyState(
                        icon: Icons.broken_image_outlined,
                        title: result.errorMessage ?? l10n.genericError,
                        isError: true,
                      )
                    : InteractiveViewer(
                        maxScale: 6, child: Image.memory(bytes));
              },
            ),
          ),
        ],
      ),
    );
  }
}
