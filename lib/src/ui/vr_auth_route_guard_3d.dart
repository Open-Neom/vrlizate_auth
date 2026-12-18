import 'package:material_ui/material_ui.dart';
import 'package:vrlizate_commons/vrlizate_commons.dart';
import 'package:vrlizate_core/vrlizate_core.dart';

import '../scene/vr_auth_sanctuary_scene.dart';
import 'vr_auth_3d_page.dart';

/// Stereoscopic 3D/VR route guard driven by any injected [VrAuthService].
///
/// When authenticated, builds [authenticatedBuilder] with a stable [ValueKey]
/// tied to `(uid, profileId, revision)` so protected state is discarded
/// immediately on logout or account switch. When unauthenticated, renders the
/// 3D [VrAuth3DPage] sanctuary directly (or a custom [unauthenticatedBuilder]).
class VrAuthRouteGuard3D extends StatelessWidget {
  const VrAuthRouteGuard3D({
    super.key,
    required this.authenticatedBuilder,
    this.authService,
    this.unauthenticatedBuilder,
    this.brandTitle = 'VRLIZATE',
    this.themePreset = VrAuthThemePreset.nebulaSanctuary,
    this.enable3DBackground = true,
    this.onContinueAsGuest,
  });

  final VrAuthService? authService;
  final Widget Function(BuildContext context, VrAuthUser user)
  authenticatedBuilder;
  final Widget Function(BuildContext context, VrAuthSessionSnapshot snapshot)?
  unauthenticatedBuilder;
  final String brandTitle;
  final VrAuthThemePreset themePreset;
  final bool enable3DBackground;
  final VoidCallback? onContinueAsGuest;

  @override
  Widget build(BuildContext context) {
    final service =
        authService ?? VrDependencyBinder.findOrNull<VrAuthService>();
    if (service == null) {
      final fallback = const VrAuthSessionSnapshot.unconfigured(
        message: 'No hay un VrAuthService registrado en SINT.',
      );
      return unauthenticatedBuilder?.call(context, fallback) ??
          VrAuth3DPage(
            brandTitle: brandTitle,
            themePreset: themePreset,
            enable3DBackground: enable3DBackground,
            onContinue: onContinueAsGuest,
          );
    }

    return StreamBuilder<VrAuthSessionSnapshot>(
      stream: service.sessionStream,
      initialData: service.currentSession,
      builder: (context, asyncSnapshot) {
        final snapshot = asyncSnapshot.data ?? service.currentSession;
        final user = snapshot.user;
        if (snapshot.isAuthenticated && user != null) {
          return KeyedSubtree(
            key: ValueKey('${user.uid}:${user.profileId}:${snapshot.revision}'),
            child: authenticatedBuilder(context, user),
          );
        }
        return unauthenticatedBuilder?.call(context, snapshot) ??
            VrAuth3DPage(
              authService: service,
              brandTitle: brandTitle,
              themePreset: themePreset,
              enable3DBackground: enable3DBackground,
              onContinue: onContinueAsGuest,
            );
      },
    );
  }
}
