/// 3D stereoscopic VR Authentication Sanctuary, spatial keyboard, SINT
/// controller, and route guard for VRlizate SDK.
///
/// Consumes any backend through the Pure Dart [VrAuthService] contract in
/// `vrlizate_core` via SINT dependency injection (`VrDependencyBinder`).
library;

export 'package:vrlizate_core/vrlizate_core.dart'
    show
        VrAuthProvider,
        VrAuthResult,
        VrAuthScreenMode,
        VrAuthService,
        VrAuthSessionSnapshot,
        VrAuthSignUpRequest,
        VrAuthStatus,
        VrAuthUser;

export 'src/controller/vr_auth_controller.dart';
export 'src/scene/vr_auth_sanctuary_scene.dart';
export 'src/services/vr_memory_auth_service.dart';
export 'src/ui/vr_auth_3d_page.dart';
export 'src/ui/vr_auth_route_guard_3d.dart';
export 'src/ui/vr_spatial_keyboard_3d.dart';
