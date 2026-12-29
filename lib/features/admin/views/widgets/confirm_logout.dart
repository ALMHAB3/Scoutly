import 'package:flutter/material.dart';

import '../../../auth/view_models/sign_out_view_model.dart';
import '../../../../global_widgets/confirm_dialog.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../routes/app_routes.dart';

/// Asks first, then signs out and returns to the sign-in screen.
Future<void> confirmLogout(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showAppConfirmDialog(
    context,
    title: l10n.logoutConfirmTitle,
    message: l10n.logoutConfirmMessage,
    confirmLabel: l10n.logout,
    isDanger: true,
  );
  if (!confirmed || !context.mounted) return;
  await SignOutViewModel().signOut();
  if (!context.mounted) return;
  Navigator.pushNamedAndRemoveUntil(context, AppRoutes.auth, (_) => false);
}
