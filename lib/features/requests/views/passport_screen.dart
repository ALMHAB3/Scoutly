import 'package:flutter/material.dart';

import '../../../core/mvvm/view_model_builder.dart';
import '../../../core/security/no_screenshot_mixin.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/customer_request.dart';
import '../view_models/passport_view_model.dart';
import 'passport_form_screen.dart';
import 'widgets/passport_request_card.dart';
import 'widgets/request_widgets.dart';

/// The customer's passport: what the administrator decided about it, and the
/// form to add or correct it.
class PassportScreen extends StatefulWidget {
  const PassportScreen({super.key});

  @override
  State<PassportScreen> createState() => _PassportScreenState();
}

class _PassportScreenState extends State<PassportScreen>
    with NoScreenshotMixin {
  Future<void> _open(PassportViewModel passports) async {
    final sent = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => PassportFormScreen(previous: passports.latest)));
    if (sent != true || !mounted) return;
    AppSnackbar.success(context, AppLocalizations.of(context).passportSent);
    await passports.reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ViewModelBuilder(
      create: () => PassportViewModel()..reload(),
      builder: (context, passports) => Scaffold(
        backgroundColor: context.uiPageBackground,
        appBar: AppBar(title: Text(l10n.passportTitle)),
        body: RequestList(
          viewModel: passports,
          icon: Icons.badge_outlined,
          emptyTitle: l10n.passportEmptyTitle,
          emptyBody: l10n.passportEmptyBody,
          itemBuilder: (item) => PassportRequestCard(request: item),
        ),
        bottomNavigationBar: !passports.canSend
            ? null
            : SafeArea(
                minimum: const EdgeInsets.all(16),
                child: AppButton(
                  key: const ValueKey('passport-add'),
                  onPressed: () => _open(passports),
                  child: Text(switch (passports.latest?.status) {
                    null => l10n.passportAdd,
                    RequestStatus.rejected => l10n.passportFix,
                    _ => l10n.passportUpdate,
                  }),
                ),
              ),
      ),
    );
  }
}
