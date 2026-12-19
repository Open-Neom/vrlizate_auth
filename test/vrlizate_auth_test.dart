import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sint/sint.dart';
import 'package:vrlizate_auth/vrlizate_auth.dart';
import 'package:vrlizate_commons/vrlizate_commons.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart' show vrHandheldConsoleMode;

void main() {
  setUp(() {
    Sint.resetInstance();
    vrHandheldConsoleMode.value = true;
  });

  tearDown(() {
    Sint.resetInstance();
  });

  group('VrAuthSanctuarySpec', () {
    test('provides specs for all presets and status glow colors', () {
      for (final preset in VrAuthThemePreset.values) {
        final spec = VrAuthSanctuarySpec.forPreset(preset);
        expect(spec.crystalCount, greaterThanOrEqualTo(4));
        expect(spec.brandTitle, 'VRLIZATE');
      }
      for (final status in VrAuthStatus.values) {
        final color = VrAuthSanctuarySpec.statusGlowColor(status);
        expect(color.w, 1.0);
      }
    });
  });

  group('VrAuthController + SINT DI + neom_auth validation', () {
    test(
      'resolves injected VrAuthService via VrDependencyBinder and signs in',
      () async {
        final memory = VrMemoryAuthService(
          seededAccounts: const {'neo@vrlizate.dev': 'matrix99'},
        );
        addTearDown(memory.dispose);
        VrDependencyBinder.putContract<VrAuthService, VrMemoryAuthService>(
          memory,
        );

        VrAuthUser? loggedInUser;
        final controller = VrAuthController(
          onAuthenticated: (u) => loggedInUser = u,
        );
        controller.onInit();
        addTearDown(controller.onClose);

        expect(controller.session.value.isAuthenticated, isFalse);
        expect(controller.acceptedTerms.value, isFalse);
        controller.emailController.text = 'neo@vrlizate.dev';
        controller.passwordController.text = 'matrix99';

        final result = await controller.submitSignIn();
        expect(result.success, isTrue);
        expect(loggedInUser?.email, 'neo@vrlizate.dev');
        expect(controller.session.value.isAuthenticated, isTrue);
        expect(controller.screenMode.value, VrAuthScreenMode.profile);
        expect(controller.passwordController.text, isEmpty);

        final signOutResult = await controller.signOut();
        expect(signOutResult.success, isTrue);
        expect(controller.session.value.isAuthenticated, isFalse);
        expect(controller.screenMode.value, VrAuthScreenMode.signIn);
      },
    );

    test(
      'enforces neom_auth validation rules for sign-up and supports spatial keyboard',
      () async {
        final memory = VrMemoryAuthService();
        addTearDown(memory.dispose);
        final controller = VrAuthController(authService: memory);
        controller.onInit();
        addTearDown(controller.onClose);

        controller.switchMode(VrAuthScreenMode.signUp);
        controller.selectField(VrAuthField.email, openSpatialKeyboard: true);
        expect(controller.showSpatialKeyboard.value, isTrue);
        controller.insertText('maya');
        controller.insertText('@gmail.com');
        expect(controller.emailController.text, 'maya@gmail.com');
        controller.backspace();
        expect(controller.emailController.text, 'maya@gmail.co');
        controller.insertText('m');

        // Missing last name & unchecked terms must fail per neom_auth rules.
        controller.firstNameController.text = 'Maya';
        controller.lastNameController.text = '';
        controller.usernameController.text = 'mayavr';
        controller.passwordController.text = 'secret123';
        controller.confirmPasswordController.text = 'secret123';
        final missingLast = await controller.submitSignUp();
        expect(missingLast.success, isFalse);
        expect(missingLast.errorCode, VrAuthValidationCode.emptyLastName.name);

        // Digit inside name must fail per neom_auth rules.
        controller.lastNameController.text = 'Sol9';
        final badLast = await controller.submitSignUp();
        expect(badLast.success, isFalse);
        expect(badLast.errorCode, VrAuthValidationCode.invalidLastName.name);

        // Unchecked terms must fail per neom_auth rules.
        controller.lastNameController.text = 'Sol';
        expect(controller.isSignUpFormComplete, isFalse);
        final noTerms = await controller.submitSignUp();
        expect(noTerms.success, isFalse);
        expect(noTerms.errorCode, VrAuthValidationCode.termsNotAccepted.name);

        // Accepting terms completes all neom_auth requirements and registers.
        controller.setAcceptedTerms(true);
        expect(controller.isSignUpFormComplete, isTrue);
        final signUp = await controller.submitSignUp();
        expect(signUp.success, isTrue);
        expect(controller.session.value.user?.displayName, 'Maya Sol');

        await controller.signOut();
        controller.switchMode(VrAuthScreenMode.forgotPassword);
        controller.emailController.text = 'maya@gmail.com';
        final reset = await controller.submitPasswordReset();
        expect(reset.success, isTrue);
        expect(memory.passwordResetRequests, contains('maya@gmail.com'));
      },
    );
  });

  group('VrGuestSessionGateController & VrAuth3DModalHost', () {
    testWidgets(
      'starts in Guest Mode, warns before expiry, then enforces 3D Auth Modal until registered',
      (tester) async {
        final memory = VrMemoryAuthService();
        addTearDown(memory.dispose);
        VrDependencyBinder.putContract<VrAuthService, VrMemoryAuthService>(
          memory,
        );

        var persistedSeconds = 0;
        final gate = VrGuestSessionGateController(
          authService: memory,
          config: const VrGuestTrialConfig(
            gracePeriod: Duration(seconds: 120),
            warningThreshold: Duration(seconds: 30),
            enforceRegistrationOnExpiry: true,
          ),
          saveElapsedSeconds: (s) async => persistedSeconds = s,
        );
        gate.onInit();
        addTearDown(gate.onClose);

        await tester.pumpWidget(
          MaterialApp(
            theme: VrTheme.dark(),
            home: VrAuth3DModalHost(
              gateController: gate,
              authService: memory,
              child: const Scaffold(
                body: Center(child: Text('Mundo 3D en Modo Invitado')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. User boots in frictionless Guest Mode.
        expect(find.text('Mundo 3D en Modo Invitado'), findsOneWidget);
        expect(find.byKey(const ValueKey('vr_auth_gate_notice')), findsNothing);
        expect(find.byKey(const ValueKey('vr_guest_warning_pill_0')), findsNothing);

        // 2. Inside final 30s warning window: subtle countdown pill appears.
        gate.advanceGuestTime(const Duration(seconds: 100));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('vr_guest_warning_pill_0')),
          findsOneWidget,
        );
        expect(persistedSeconds, 100);

        // 3. Guest trial expires: mandatory 3D Auth Modal pops over the 3D world.
        gate.advanceGuestTime(const Duration(seconds: 25));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('vr_auth_gate_notice')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('vr_auth_signup_requirements')),
          findsOneWidget,
        );
        // Guest bypass & close buttons are hidden when registration is enforced.
        expect(find.byKey(const ValueKey('vr_auth_close_btn')), findsNothing);
        expect(
          find.byKey(const ValueKey('vr_auth_guest_continue_btn')),
          findsNothing,
        );

        // Verify stereoscopic dual-eye rendering of the 3D Auth Modal.
        vrHandheldConsoleMode.value = false;
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('vr_auth_panel_eye_0')), findsOneWidget);
        expect(find.byKey(const ValueKey('vr_auth_panel_eye_1')), findsOneWidget);
        vrHandheldConsoleMode.value = true;
        await tester.pumpAndSettle();

        // 4. Completing valid registration unlocks the modal and returns to the 3D world.
        await tester.enterText(
          find.byKey(const ValueKey('vr_auth_first_name_field')),
          'Emmanuel',
        );
        await tester.enterText(
          find.byKey(const ValueKey('vr_auth_last_name_field')),
          'Montoya',
        );
        await tester.enterText(
          find.byKey(const ValueKey('vr_auth_username_field')),
          'serzen',
        );
        await tester.enterText(
          find.byKey(const ValueKey('vr_auth_signup_email_field')),
          'serzen@vrlizate.dev',
        );
        await tester.enterText(
          find.byKey(const ValueKey('vr_auth_signup_password_field')),
          'VrPass123!',
        );
        await tester.enterText(
          find.byKey(const ValueKey('vr_auth_confirm_password_field')),
          'VrPass123!',
        );
        final termsFinder = find.byKey(const ValueKey('vr_auth_terms_checkbox'));
        await tester.ensureVisible(termsFinder);
        await tester.pumpAndSettle();
        await tester.tap(termsFinder);
        await tester.pumpAndSettle();
        final submitFinder = find.byKey(const ValueKey('vr_auth_signup_submit'));
        await tester.ensureVisible(submitFinder);
        await tester.pumpAndSettle();
        await tester.tap(submitFinder);
        await tester.pumpAndSettle();

        expect(memory.isAuthenticated, isTrue);
        expect(gate.isModalOpen.value, isFalse);
        expect(gate.isMandatoryGateActive.value, isFalse);
        expect(find.byKey(const ValueKey('vr_auth_gate_notice')), findsNothing);
        expect(find.text('Mundo 3D en Modo Invitado'), findsOneWidget);
      },
    );

    testWidgets(
      'dismissible trial modal can be closed on expiry and re-appears every 3 minutes to keep testing',
      (tester) async {
        final memory = VrMemoryAuthService();
        addTearDown(memory.dispose);
        VrDependencyBinder.putContract<VrAuthService, VrMemoryAuthService>(
          memory,
        );

        final gate = VrGuestSessionGateController(
          authService: memory,
          config: const VrGuestTrialConfig(
            gracePeriod: Duration(minutes: 5),
            warningThreshold: Duration(seconds: 60),
            reminderInterval: Duration(minutes: 3),
            enforceRegistrationOnExpiry: false,
          ),
        );
        gate.onInit();
        addTearDown(gate.onClose);

        await tester.pumpWidget(
          MaterialApp(
            theme: VrTheme.dark(),
            home: VrAuth3DModalHost(
              gateController: gate,
              authService: memory,
              child: const Scaffold(
                body: Center(child: Text('Plaza 3D Activa')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Initial 5-min guest trial expires -> modal opens WITH close & guest continue buttons.
        gate.advanceGuestTime(const Duration(minutes: 5));
        await tester.pumpAndSettle();
        expect(gate.isModalOpen.value, isTrue);
        expect(gate.isMandatoryGateActive.value, isFalse);
        expect(find.byKey(const ValueKey('vr_auth_close_btn')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('vr_auth_guest_continue_btn')),
          findsOneWidget,
        );

        // 2. User closes modal via X button -> returns to 3D world and snoozes 3 minutes.
        await tester.tap(find.byKey(const ValueKey('vr_auth_close_btn')));
        await tester.pumpAndSettle();
        expect(gate.isModalOpen.value, isFalse);
        expect(find.text('Plaza 3D Activa'), findsOneWidget);
        expect(gate.remainingGuestTime, const Duration(minutes: 3));

        // 3. After 2m59s, modal stays closed (warning pill visible in final minute).
        gate.advanceGuestTime(const Duration(seconds: 179));
        await tester.pumpAndSettle();
        expect(gate.isModalOpen.value, isFalse);
        expect(
          find.byKey(const ValueKey('vr_guest_warning_pill_0')),
          findsOneWidget,
        );

        // 4. At exactly 3m00s, reminder modal pops up AGAIN!
        gate.advanceGuestTime(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(gate.isModalOpen.value, isTrue);
        expect(find.byKey(const ValueKey('vr_auth_close_btn')), findsOneWidget);

        // 5. User closes it AGAIN via "Seguir como invitado" -> snoozes another 3 minutes!
        final guestBtn = find.byKey(const ValueKey('vr_auth_guest_continue_btn'));
        await tester.ensureVisible(guestBtn);
        await tester.pumpAndSettle();
        await tester.tap(guestBtn);
        await tester.pumpAndSettle();
        expect(gate.isModalOpen.value, isFalse);
        expect(gate.remainingGuestTime.inSeconds, inInclusiveRange(178, 180));

        // 6. Another 3 minutes elapse -> pops up a third time cleanly!
        gate.advanceGuestTime(const Duration(minutes: 3));
        await tester.pumpAndSettle();
        expect(gate.isModalOpen.value, isTrue);
      },
    );

    testWidgets(
      'VrAuth3DModalHost mounted in MaterialApp.builder (above Navigator/Overlay) renders dismissible close Tooltip cleanly',
      (tester) async {
        final memory = VrMemoryAuthService();
        addTearDown(memory.dispose);
        VrDependencyBinder.putContract<VrAuthService, VrMemoryAuthService>(
          memory,
        );

        final gate = VrGuestSessionGateController(
          authService: memory,
          config: const VrGuestTrialConfig(
            gracePeriod: Duration(seconds: 60),
            reminderInterval: Duration(minutes: 3),
            enforceRegistrationOnExpiry: false,
          ),
        );
        gate.onInit();
        addTearDown(gate.onClose);

        await tester.pumpWidget(
          MaterialApp(
            theme: VrTheme.dark(),
            // Mount ABOVE Navigator's Overlay, mirroring SintApp.router(builder: ...)
            builder: (context, child) => VrAuth3DModalHost(
              gateController: gate,
              authService: memory,
              child: child ?? const SizedBox.shrink(),
            ),
            home: const Scaffold(
              body: Center(child: Text('Sala .vrlz Activa')),
            ),
          ),
        );
        await tester.pumpAndSettle();

        gate.advanceGuestTime(const Duration(seconds: 60));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('vr_auth_close_btn')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('vr_auth_close_btn')));
        await tester.pumpAndSettle();
        expect(gate.isModalOpen.value, isFalse);
        expect(find.text('Sala .vrlz Activa'), findsOneWidget);
      },
    );
  });

  group('VrAuth3DPage & VrAuthRouteGuard3D widgets', () {
    testWidgets(
      'renders Sign In, Spatial Keyboard, OAuth, and Profile flow in 1D & Stereo',
      (tester) async {
        final memory = VrMemoryAuthService(
          seededAccounts: const {'dev@vrlizate.dev': 'pass1234'},
        );
        addTearDown(memory.dispose);
        VrDependencyBinder.putContract<VrAuthService, VrMemoryAuthService>(
          memory,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: VrTheme.dark(),
            home: const VrAuth3DPage(enable3DBackground: false),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Iniciar sesión en VR'), findsOneWidget);
        expect(find.byKey(const ValueKey('vr_auth_google_btn')), findsOneWidget);

        // Toggle built-in spatial keyboard and insert quick email chip.
        await tester.tap(find.text('Teclado VR'));
        await tester.pumpAndSettle();
        expect(find.text('@gmail.com'), findsOneWidget);

        // Sign in via Google OAuth button.
        await tester.tap(find.byKey(const ValueKey('vr_auth_google_btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('vr_auth_profile_name')),
          findsOneWidget,
        );
        expect(find.text('Volver a las salas VR'), findsOneWidget);

        // Switch to stereoscopic dual-eye mode and verify both eyes render cleanly.
        vrHandheldConsoleMode.value = false;
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('vr_auth_panel_eye_0')), findsOneWidget);
        expect(find.byKey(const ValueKey('vr_auth_panel_eye_1')), findsOneWidget);
      },
    );

    testWidgets(
      'VrAuthRouteGuard3D gates protected subtree and disposes on signOut',
      (tester) async {
        final memory = VrMemoryAuthService(
          initialUser: const VrAuthUser(
            uid: 'u1',
            displayName: 'Astra',
            profileId: 'p1',
          ),
        );
        addTearDown(memory.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: VrTheme.dark(),
            home: VrAuthRouteGuard3D(
              authService: memory,
              enable3DBackground: false,
              authenticatedBuilder: (_, user) =>
                  Text('Sala privada de ${user.displayName}'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Sala privada de Astra'), findsOneWidget);

        await memory.signOut();
        await tester.pumpAndSettle();
        expect(find.text('Sala privada de Astra'), findsNothing);
        expect(find.text('Iniciar sesión en VR'), findsOneWidget);
      },
    );
  });
}
