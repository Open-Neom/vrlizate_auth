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

  group('VrAuthController + SINT DI', () {
    test('resolves injected VrAuthService via VrDependencyBinder and signs in', () async {
      final memory = VrMemoryAuthService(
        seededAccounts: const {'neo@vrlizate.dev': 'matrix99'},
      );
      addTearDown(memory.dispose);
      VrDependencyBinder.putContract<VrAuthService, VrMemoryAuthService>(memory);

      VrAuthUser? loggedInUser;
      final controller = VrAuthController(
        onAuthenticated: (u) => loggedInUser = u,
      );
      controller.onInit();
      addTearDown(controller.onClose);

      expect(controller.session.value.isAuthenticated, isFalse);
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
    });

    test('supports sign-up, password reset, and spatial keyboard text helpers', () async {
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

      controller.firstNameController.text = 'Maya';
      controller.lastNameController.text = 'Sol';
      controller.usernameController.text = 'mayavr';
      controller.passwordController.text = 'secret123';
      controller.confirmPasswordController.text = 'secret123';

      final signUp = await controller.submitSignUp();
      expect(signUp.success, isTrue);
      expect(controller.session.value.user?.displayName, 'Maya Sol');

      await controller.signOut();
      controller.switchMode(VrAuthScreenMode.forgotPassword);
      controller.emailController.text = 'maya@gmail.com';
      final reset = await controller.submitPasswordReset();
      expect(reset.success, isTrue);
      expect(memory.passwordResetRequests, contains('maya@gmail.com'));
    });
  });

  group('VrAuth3DPage & VrAuthRouteGuard3D widgets', () {
    testWidgets('renders Sign In, Spatial Keyboard, OAuth, and Profile flow in 1D & Stereo', (
      tester,
    ) async {
      final memory = VrMemoryAuthService(
        seededAccounts: const {'dev@vrlizate.dev': 'pass1234'},
      );
      addTearDown(memory.dispose);
      VrDependencyBinder.putContract<VrAuthService, VrMemoryAuthService>(memory);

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
      expect(find.byKey(const ValueKey('vr_auth_profile_name')), findsOneWidget);
      expect(find.text('Volver a las salas VR'), findsOneWidget);

      // Switch to stereoscopic dual-eye mode and verify both eyes render cleanly.
      vrHandheldConsoleMode.value = false;
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('vr_auth_panel_eye_0')), findsOneWidget);
      expect(find.byKey(const ValueKey('vr_auth_panel_eye_1')), findsOneWidget);
    });

    testWidgets('VrAuthRouteGuard3D gates protected subtree and disposes on signOut', (
      tester,
    ) async {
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
            authenticatedBuilder: (_, user) => Text('Sala privada de ${user.displayName}'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sala privada de Astra'), findsOneWidget);

      await memory.signOut();
      await tester.pumpAndSettle();
      expect(find.text('Sala privada de Astra'), findsNothing);
      expect(find.text('Iniciar sesión en VR'), findsOneWidget);
    });
  });
}
