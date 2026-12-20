import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sint/sint.dart';
import 'package:vrlizate_auth/vrlizate_auth.dart';
import 'package:vrlizate_commons/vrlizate_commons.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart' show vrHandheldConsoleMode;

void main() {
  testWidgets('guest warning leaves the stereo scene visible and tappable', (
    tester,
  ) async {
    final previous = vrHandheldConsoleMode.value;
    vrHandheldConsoleMode.value = false;
    addTearDown(() {
      vrHandheldConsoleMode.value = previous;
      Sint.resetInstance();
    });
    final auth = VrMemoryAuthService();
    addTearDown(auth.dispose);
    VrDependencyBinder.putContract<VrAuthService, VrMemoryAuthService>(auth);
    final gate = VrGuestSessionGateController(
      authService: auth,
      config: const VrGuestTrialConfig(
        gracePeriod: Duration(seconds: 120),
        warningThreshold: Duration(seconds: 30),
      ),
    )..onInit();
    addTearDown(gate.onClose);
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: VrTheme.dark(),
        home: VrAuth3DModalHost(
          gateController: gate,
          authService: auth,
          child: GestureDetector(
            onTap: () => taps++,
            child: const ColoredBox(color: Colors.green),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    gate.advanceGuestTime(const Duration(seconds: 100));
    await tester.pumpAndSettle();

    final left = find.byKey(const ValueKey('vr_guest_warning_pill_0'));
    final right = find.byKey(const ValueKey('vr_guest_warning_pill_1'));
    expect(left, findsOneWidget);
    expect(right, findsOneWidget);
    for (final box in tester.widgetList<ColoredBox>(
      find.ancestor(of: left, matching: find.byType(ColoredBox)),
    )) {
      expect(
        box.color.a,
        0,
        reason: 'The warning must not paint over the world',
      );
    }
    final viewport = tester.getRect(find.byType(VrAuth3DModalHost));
    expect(tester.getRect(left).right, lessThan(viewport.center.dx));
    expect(tester.getRect(right).left, greaterThan(viewport.center.dx));
    await tester.tapAt(viewport.center);
    expect(taps, 1);
    await tester.tap(right);
    expect(gate.isModalOpen.value, isTrue);
    expect(taps, 1);
  });
}
