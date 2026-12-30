import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/sign_up_details.dart';
import '../view_models/confirm_email_view_model.dart';
import 'widgets/auth_shared.dart';
import 'widgets/email_code_form.dart';
import 'widgets/finish_sign_in.dart';

/// The last step of signing up: the code that was mailed opens the account.
class ConfirmEmailScreen extends StatefulWidget {
  const ConfirmEmailScreen({
    super.key,
    required this.details,
    this.create = ConfirmEmailViewModel.new,
  });

  /// What the page answers when it closes because the user name was taken.
  static const usernameTaken = 'username-taken';

  final SignUpDetails details;
  final ConfirmEmailViewModel Function(SignUpDetails details) create;

  @override
  State<ConfirmEmailScreen> createState() => _ConfirmEmailScreenState();
}

class _ConfirmEmailScreenState extends State<ConfirmEmailScreen> {
  late final _viewModel = widget.create(widget.details);
  final _codeCtrl = TextEditingController();

  @override
  void dispose() {
    _viewModel.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    FocusScope.of(context).unfocus();
    final result = await _viewModel.confirm(_codeCtrl.text);
    if (!mounted || result == null) return;
    if (_viewModel.isUsernameTaken) {
      Navigator.of(context).pop(ConfirmEmailScreen.usernameTaken);
    } else if (result.isSuccess) {
      finishSignIn(context, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AuthScaffold(
      heroFraction: 0.30,
      signIcon: Icons.mark_email_read_rounded,
      child: ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => EmailCodeForm(
          viewModel: _viewModel,
          controller: _codeCtrl,
          subtitle: l10n.confirmEmailSubtitle,
          action: l10n.confirmAndCreateAccount,
          onSubmit: _confirm,
        ),
      ),
    );
  }
}
