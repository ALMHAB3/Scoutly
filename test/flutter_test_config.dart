import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:scoutly/global_widgets/app_snackbar.dart';

/// Runs before every test file:
/// - gives the secure token store an in-memory backend, since the host VM
///   has no Keychain or Keystore;
/// - shows app messages as plain snackbars (see [AppSnackbar.useToasts]).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  FlutterSecureStorage.setMockInitialValues({});
  AppSnackbar.useToasts = false;
  await testMain();
}
