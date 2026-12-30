import 'package:flutter/material.dart';

import '../../../../core/services/api_result.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../routes/app_routes.dart';

/// Enters the app after a sign-in, or says why the server refused it. Without
/// a [result] nothing was sent, so the page simply stays.
void finishSignIn(BuildContext context, ApiResult<void>? result) {
  if (result == null) return;
  if (result.isFailure) {
    AppSnackbar.error(context, result.errorMessage!);
    return;
  }
  Navigator.of(context)
      .pushNamedAndRemoveUntil(AppRoutes.splash, (route) => false);
}
