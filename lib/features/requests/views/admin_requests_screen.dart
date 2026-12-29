import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/mvvm/view_model_builder.dart';
import '../../../core/security/no_screenshot_mixin.dart';
import '../../../core/services/api_result.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/customer_request.dart';
import '../../visa/presentation/screens/admin_visa_screen.dart';
import '../view_models/admin_requests_view_models.dart';
import 'widgets/passport_request_card.dart';
import 'widgets/request_widgets.dart';
import 'widgets/trip_request_card.dart';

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
          ViewModelBuilder(
            create: () => AdminTripRequestsViewModel()..reload(),
            builder: (_, requests) => RequestList(
              viewModel: requests,
              icon: Icons.luggage_outlined,
              emptyTitle: l10n.adminTripRequestsEmpty,
              itemBuilder: (item) => TripRequestCard(
                request: item,
                actions: item.isPending
                    ? ReviewButtons(id: item.id, requests: requests)
                    : null,
              ),
            ),
          ),
          ViewModelBuilder(
            create: () => AdminPassportRequestsViewModel()..reload(),
            builder: (_, requests) => RequestList(
              viewModel: requests,
              icon: Icons.badge_outlined,
              emptyTitle: l10n.adminPassportRequestsEmpty,
              itemBuilder: (item) => PassportRequestCard(
                request: item,
                actions:
                    item.isPending ? _passportActions(item, requests) : null,
              ),
            ),
          ),
          const AdminVisaScreen(embedded: true),
        ]),
      ),
    );
  }

  Widget _passportActions(
      PassportRequest item, AdminPassportRequestsViewModel requests) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (item.hasPhoto)
          AppButton.icon(
            key: ValueKey('passport-photo-${item.id}'),
            onPressed: () {
              final photo = requests.photo(item.id);
              showDialog<void>(
                context: context,
                builder: (_) => _PassportPhoto(photo: photo),
              );
            },
            icon: const Icon(Icons.image_outlined),
            label: Text(l10n.passportPhotoShow),
            variant: AppButtonVariant.text,
          )
        else
          Text(
            l10n.passportPhotoNone,
            style: TextStyle(fontSize: 14, color: context.uiMuted),
          ),
        const SizedBox(height: 8),
        ReviewButtons(id: item.id, requests: requests, reasonRequired: true),
      ],
    );
  }
}

class _PassportPhoto extends StatelessWidget {
  const _PassportPhoto({required this.photo});

  final Future<ApiResult<Uint8List>> photo;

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
              future: photo,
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
