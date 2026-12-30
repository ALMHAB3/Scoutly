import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/auth/data/auth_repository.dart';
import 'package:scoutly/features/auth/view_models/forgot_password_view_model.dart';
import 'package:scoutly/features/auth/view_models/login_view_model.dart';
import 'package:scoutly/features/auth/view_models/register_view_model.dart';
import 'package:scoutly/features/auth/view_models/sign_out_view_model.dart';
import 'package:scoutly/features/auth/view_models/verify_code_view_model.dart';
import 'package:scoutly/models/country_phone_option.dart';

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
    Future<ApiResult<void>?> register(
      RegisterViewModel form, {
      String name = ' Ali ',
      String username = ' Ali_99 ',
      String email = ' ali@example.com ',
      String phone = '912345678',
      String password = 'long-enough',
      String? confirmation,
    }) =>
        form.register(
          name: name,
          username: username,
          email: email,
          phone: phone,
          password: password,
          confirmation: confirmation ?? password,
        );

    test('nothing is sent until every field is right', () async {
      final form = RegisterViewModel(auth: auth);
      expect(form.problems, isEmpty);
      expect(
          await register(form,
              name: 'a',
              username: '1x',
              email: 'x',
              phone: '12',
              password: 'short',
              confirmation: 'other'),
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
      expect(await register(form, username: ''), isNull);
      expect(form.problems, {RegisterField.terms});
      form
        ..agreed = true
        ..photo = XFile('me.png', name: 'me.png');
      expect((await register(form, username: ''))?.isSuccess, isTrue);
      expect(auth.calls, [
        'register Ali ali@example.com +218912345678 long-enough null me.png'
      ]);
    });

    test('the user name is sent in small letters', () async {
      final form = RegisterViewModel(auth: auth)..agreed = true;
      await register(form);
      expect(auth.calls.single, contains(' ali_99 '));
    });

    test('a user name that is taken is marked on its field', () async {
      auth.fail('taken', AuthProblem.usernameTaken);
      final form = RegisterViewModel(auth: auth)..agreed = true;
      expect((await register(form))?.errorMessage, 'taken');
      expect(form.problems, {RegisterField.username});
      expect(form.isUsernameTaken, isTrue);
      form.corrected(RegisterField.username);
      expect(form.isUsernameTaken, isFalse);

      auth.fail('offline');
      await register(form);
      expect(form.problems, isEmpty);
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
      expect(reset.problem, ResetProblem.incompleteCode);
      expect(auth.calls, isEmpty);

      auth.fail('wrong code');
      await reset.verify('123456');
      expect((reset.step, reset.problem, reset.error),
          (ResetStep.code, ResetProblem.refused, 'wrong code'));
      reset.corrected();
      expect((reset.problem, reset.error), (null, null));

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
      expect(reset.problem, ResetProblem.shortPassword);
      expect(await reset.changePassword('long-enough', 'other'), isFalse);
      expect(reset.problem, ResetProblem.differentPasswords);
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
      auth.fail('expired', AuthProblem.invalidResetCode);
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
