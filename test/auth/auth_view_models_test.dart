import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/auth/data/auth_repository.dart';
import 'package:scoutly/features/auth/view_models/confirm_email_view_model.dart';
import 'package:scoutly/features/auth/view_models/forgot_password_view_model.dart';
import 'package:scoutly/features/auth/view_models/login_view_model.dart';
import 'package:scoutly/features/auth/view_models/register_view_model.dart';
import 'package:scoutly/features/auth/view_models/sign_out_view_model.dart';
import 'package:scoutly/features/auth/view_models/verify_code_view_model.dart';
import 'package:scoutly/models/country_phone_option.dart';
import 'package:scoutly/models/sign_up_details.dart';

import 'fakes.dart';

void main() {
  late FakeAuthRepository auth;
  setUp(() => auth = FakeAuthRepository());

  group('signing in', () {
    test('an email and a password are needed first', () async {
      final login = LoginViewModel(auth: auth);
      expect(login.problem(email: 'ali@', password: 'x'),
          LoginProblem.invalidEmail);
      expect(login.problem(email: ' ali@example.com ', password: ''),
          LoginProblem.missingPassword);
      expect(await login.signIn(email: 'ali@', password: 'x'), isNull);
      expect(auth.calls, isEmpty);
    });

    test('it sends them once and is busy meanwhile', () async {
      final login = LoginViewModel(auth: auth);
      final states = <bool>[];
      login.addListener(() => states.add(login.isBusy));
      final first = login.signIn(email: ' ali@example.com ', password: ' x ');
      expect(
          await login.signIn(email: 'ali@example.com', password: 'y'), isNull);
      expect((await first)?.isSuccess, isTrue);
      expect(auth.calls, ['signIn ali@example.com  x ']);
      expect(states, [true, false]);
    });

    test("it passes on the server's reason", () async {
      auth.fail('wrong password');
      final result = await LoginViewModel(auth: auth)
          .signIn(email: 'ali@example.com', password: 'x');
      expect(result?.errorMessage, 'wrong password');
    });

    test('closing the window of Google or Apple is not a failure', () async {
      auth
        ..offersSocialSignIn = true
        ..socialAnswer = null;
      final login = LoginViewModel(auth: auth);
      expect(login.offersSocialSignIn, isTrue);
      expect(await login.signInWith(SocialAccount.google), isNull);
      auth.socialAnswer = ApiResult.failure('refused');
      expect((await login.signInWith(SocialAccount.apple))?.errorMessage,
          'refused');
      expect(auth.calls, ['signInWith google', 'signInWith apple']);
      expect(login.isBusy, isFalse);
    });
  });

  group('signing up', () {
    Future<ApiResult<void>?> submit(
      RegisterViewModel form, {
      String name = ' Ali ',
      String username = ' Ali_99 ',
      String email = ' ali@example.com ',
      String phone = '912345678',
      String password = 'long-enough',
      String? confirmation,
      Future<bool> Function(SignUpDetails details)? enterCode,
    }) =>
        form.submit(
          name: name,
          username: username,
          email: email,
          phone: phone,
          password: password,
          confirmation: confirmation ?? password,
          enterCode: enterCode ?? (_) async => false,
        );

    test('nothing is sent until every field is right', () async {
      final form = RegisterViewModel(auth: auth);
      expect(form.problems, isEmpty);
      expect(
          await submit(form,
              name: 'a',
              username: '1x',
              email: 'x',
              phone: '12',
              password: 'short',
              confirmation: 'other',
              enterCode: (_) async => fail('no code was sent')),
          isNull);
      expect(form.problems, RegisterField.values.toSet());
      form.corrected(RegisterField.name);
      expect(form.problems, isNot(contains(RegisterField.name)));
      form.agreed = true;
      expect(form.problems, isNot(contains(RegisterField.terms)));
      form.country = CountryPhoneOption.supported[1];
      expect(form.problems, isNot(contains(RegisterField.phone)));
      expect(auth.calls, isEmpty);
    });

    test('the terms must be accepted, the user name may be left out', () async {
      final form = RegisterViewModel(auth: auth);
      expect(await submit(form, username: ''), isNull);
      expect(form.problems, {RegisterField.terms});
      form
        ..agreed = true
        ..photo = XFile('me.png', name: 'me.png');
      SignUpDetails? sent;
      final result =
          await submit(form, username: '', enterCode: (details) async {
        sent = details;
        return false;
      });
      expect(result?.isSuccess, isTrue);
      expect(auth.calls, ['sendSignUpCode ali@example.com null']);
      expect((sent!.name, sent!.email, sent!.phone, sent!.password),
          ('Ali', 'ali@example.com', '+218912345678', 'long-enough'));
      expect((sent!.username, sent!.photo?.name), (null, 'me.png'));
    });

    test('the user name is sent in small letters', () async {
      final form = RegisterViewModel(auth: auth)..agreed = true;
      await submit(form, enterCode: (details) async {
        expect(details.username, 'ali_99');
        return false;
      });
      expect(auth.calls, ['sendSignUpCode ali@example.com ali_99']);
    });

    test('the page of the code opens once, and only when one was sent',
        () async {
      final form = RegisterViewModel(auth: auth)..agreed = true;
      auth.fail('taken email');
      expect(
          (await submit(form, enterCode: (_) async => fail('no code was sent')))
              ?.errorMessage,
          'taken email');
      expect(form.problems, isEmpty);
      expect(form.isBusy, isFalse);

      auth
        ..succeed()
        ..calls.clear();
      final page = Completer<bool>();
      final sent = submit(form, enterCode: (_) => page.future);
      await pumpEventQueue();
      expect(form.isBusy, isTrue, reason: 'the page is still open');
      expect(await submit(form), isNull);
      page.complete(false);
      await sent;
      expect(form.isBusy, isFalse);
      expect(auth.calls, hasLength(1));
    });

    test('a user name that is taken is marked on its field', () async {
      final form = RegisterViewModel(auth: auth)..agreed = true;
      auth.fail('taken', AuthProblem.usernameTaken);
      expect((await submit(form))?.errorMessage, 'taken');
      expect(form.problems, {RegisterField.username});
      expect(form.isUsernameTaken, isTrue);
      form.corrected(RegisterField.username);
      expect(form.isUsernameTaken, isFalse);

      // Someone else took it while the code was on its way.
      auth.succeed();
      await submit(form, enterCode: (_) async => true);
      expect(form.problems, {RegisterField.username});
      expect(form.isUsernameTaken, isTrue);
    });
  });

  group('the sign-up code', () {
    const details = SignUpDetails(
        name: 'Ali',
        email: 'ali@example.com',
        phone: '+218912345678',
        password: 'long-enough');

    testWidgets('the account is opened with the code', (tester) async {
      final confirm = ConfirmEmailViewModel(details, auth: auth);
      expect(await confirm.confirm('123'), isNull);
      expect(confirm.isCodeIncomplete, isTrue);
      expect(auth.calls, isEmpty);

      auth.fail('wrong code', AuthProblem.invalidCode);
      expect((await confirm.confirm('482913'))?.isFailure, isTrue);
      expect((confirm.isCodeIncomplete, confirm.error), (false, 'wrong code'));
      expect(confirm.isUsernameTaken, isFalse);
      confirm.corrected();
      expect(confirm.error, isNull);

      auth
        ..succeed()
        ..calls.clear();
      expect((await confirm.confirm('482913'))?.isSuccess, isTrue);
      expect(auth.calls, [
        'register Ali ali@example.com +218912345678 long-enough null null 482913'
      ]);
      confirm.dispose();
    });

    testWidgets('it tells when the user name was taken meanwhile',
        (tester) async {
      auth.fail('taken', AuthProblem.usernameTaken);
      final confirm = ConfirmEmailViewModel(details, auth: auth);
      await confirm.confirm('482913');
      expect(confirm.isUsernameTaken, isTrue);
      confirm.dispose();
    });

    testWidgets('a new one can be requested after a minute', (tester) async {
      final confirm = ConfirmEmailViewModel(details, auth: auth);
      expect(await confirm.resend(), isFalse);
      for (var second = 0; second < 60; second++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(await confirm.resend(), isTrue);
      expect(auth.calls, ['sendSignUpCode ali@example.com null']);
      expect(confirm.secondsToResend, 60);
      confirm.dispose();
    });
  });

  group('asking for a reset code', () {
    test('it needs a valid email', () async {
      final forgot = ForgotPasswordViewModel(auth: auth);
      await forgot.send('ali', enterCode: (_) async => fail('nothing sent'));
      expect(forgot.isEmailInvalid, isTrue);
      expect(auth.calls, isEmpty);
      forgot.corrected();
      expect(forgot.isEmailInvalid, isFalse);
    });

    test('the page of the code opens once', () async {
      final forgot = ForgotPasswordViewModel(auth: auth);
      final page = Completer<void>();
      final opened = <String>[];
      Future<void> open(String email) {
        opened.add(email);
        return page.future;
      }

      final sent = forgot.send(' ali@example.com ', enterCode: open);
      await pumpEventQueue();
      expect(forgot.isBusy, isTrue, reason: 'the page is still open');
      await forgot.send('ali@example.com', enterCode: open);
      page.complete();
      await sent;
      expect(forgot.isBusy, isFalse);
      expect(opened, ['ali@example.com']);
      expect(auth.calls, ['sendResetCode ali@example.com']);
    });

    test('a refusal stays until the email is changed', () async {
      auth.fail('not configured');
      final forgot = ForgotPasswordViewModel(auth: auth);
      await forgot.send('ali@example.com',
          enterCode: (_) async => fail('no code was sent'));
      expect((forgot.error, forgot.isBusy), ('not configured', false));
      forgot.corrected();
      expect(forgot.error, isNull);
    });
  });

  group('the reset code', () {
    // Each test closes it itself: a counting clock must not outlive the test.
    VerifyCodeViewModel open() =>
        VerifyCodeViewModel('ali@example.com', auth: auth);

    testWidgets('a right code leads to the new password', (tester) async {
      final reset = open();
      await reset.verify('123');
      expect(reset.isCodeIncomplete, isTrue);
      expect(auth.calls, isEmpty);

      auth.fail('wrong code');
      await reset.verify('123456');
      expect((reset.step, reset.isCodeIncomplete, reset.error),
          (ResetStep.code, false, 'wrong code'));
      reset.corrected();
      expect(reset.error, isNull);

      auth.succeed();
      await reset.verify('123456');
      expect(reset.step, ResetStep.password);
      reset.dispose();
    });

    testWidgets('the new password is checked before it is sent',
        (tester) async {
      final reset = open();
      await reset.verify('123456');
      auth.calls.clear();
      expect(await reset.changePassword('short', 'short'), isFalse);
      expect(reset.passwordProblem, PasswordProblem.tooShort);
      expect(await reset.changePassword('long-enough', 'other'), isFalse);
      expect(reset.passwordProblem, PasswordProblem.different);
      expect(auth.calls, isEmpty);
      expect(await reset.changePassword('long-enough', 'long-enough'), isTrue);
      expect(reset.step, ResetStep.done);
      expect(auth.calls, ['resetPassword ali@example.com 123456 long-enough']);
      reset.dispose();
    });

    testWidgets('a code that ran out leads back to where one is requested',
        (tester) async {
      final reset = open();
      await reset.verify('123456');
      auth.fail('offline');
      await reset.changePassword('long-enough', 'long-enough');
      expect((reset.step, reset.error), (ResetStep.password, 'offline'));
      auth.fail('expired', AuthProblem.invalidCode);
      await reset.changePassword('long-enough', 'long-enough');
      expect((reset.step, reset.error), (ResetStep.code, 'expired'));
      reset.dispose();
    });

    testWidgets('a new code can be requested after a minute', (tester) async {
      final reset = open();
      expect(reset.secondsToResend, 60);
      expect(await reset.resend(), isFalse);
      expect(auth.calls, isEmpty);
      for (var second = 0; second < 60; second++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(reset.secondsToResend, 0);

      auth.fail('offline');
      expect(await reset.resend(), isFalse);
      expect((reset.error, reset.secondsToResend), ('offline', 0));
      auth.succeed();
      expect(await reset.resend(), isTrue);
      expect((reset.error, reset.secondsToResend), (null, 60));
      reset.dispose();
    });

    testWidgets('a second press while one is answered is ignored',
        (tester) async {
      final reset = open();
      unawaited(reset.verify('123456'));
      expect(reset.isBusy, isTrue);
      unawaited(reset.verify('123456'));
      await tester.pump();
      expect(auth.calls, hasLength(1));
      expect(reset.isBusy, isFalse);
      reset.dispose();
    });
  });

  test('signing out', () async {
    await SignOutViewModel(auth: auth).signOut();
    expect(auth.calls, ['signOut']);
  });
}
