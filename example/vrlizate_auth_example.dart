import 'package:material_ui/material_ui.dart';
import 'package:sint/sint.dart';
import 'package:vrlizate_auth/vrlizate_auth.dart';
import 'package:vrlizate_commons/vrlizate_commons.dart';

void main() {
  VrDependencyBinder.putContract<VrAuthService, VrMemoryAuthService>(
    VrMemoryAuthService(
      seededAccounts: const <String, String>{
        'explorer@vrlizate.dev': 'vr123456',
      },
    ),
  );

  runApp(const VrAuthExampleApp());
}

class VrAuthExampleApp extends StatelessWidget {
  const VrAuthExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return SintApp(
      debugShowCheckedModeBanner: false,
      materialTheme: VrTheme.dark(),
      initialRoute: '/',
      sintPages: <SintPage<dynamic>>[
        SintPage<void>(
          name: '/',
          page: () => VrAuthRouteGuard3D(
            brandTitle: 'VRLIZATE',
            themePreset: VrAuthThemePreset.nebulaSanctuary,
            authenticatedBuilder: (context, user) => Scaffold(
              body: Center(
                child: Text('Bienvenido al espacio 3D, ${user.displayName}'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
