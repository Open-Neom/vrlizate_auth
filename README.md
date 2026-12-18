# vrlizate_auth

Official **Module #28** of the **VRlizate SDK** — a backend-agnostic **3D stereoscopic VR Authentication Sanctuary** (Sign In, Sign Up, Password Recovery, OAuth, Guest Mode, Active Profile Hub, and Spatial Keyboard) driven by SINT dependency injection (`VrAuthService` in `vrlizate_core`).

## Why Contract-First Auth?

`vrlizate_auth` contains **zero** Firebase, Supabase, or backend-specific dependencies:

- **Open Neom hosts** (`neom_vr` + `VRlizate_app`) inject `NeomVrAuthService`, which delegates 100% to `neom_auth`'s existing `LoginController`, `SignUpController`, `ForgotPasswordController`, and `GoogleAuthController` without duplicating a single line of auth logic.
- **Custom Flutter VR apps** bind their own `VrAuthService` implementation via SINT (`VrDependencyBinder.putContract<VrAuthService, MyAuthService>(...)`) or subclass `VrAuthController` to hook post-login flows.
- **Quick prototyping & tests** use the bundled `VrMemoryAuthService`.

## Included Components

| Component | Description |
|---|---|
| `VrAuth3DPage` | Live 3D stereoscopic sanctuary (`StereoSceneView` + `StereoHudOverlay`) supporting 1D handheld and 2D/3D VR visors, Sign In, Sign Up, Forgot Password, OAuth, Guest Mode, and Profile Hub. |
| `VrAuthSanctuaryScene` | Procedural 3D chamber (`VrRoomKit`, `VrPropKit.portalArch`, `VrPropKit.hologramPedestal`, Voronoi crystals, 3D floating title) whose portal glow reacts to `VrAuthStatus`. |
| `VrSpatialKeyboard3D` | Visor-friendly spatial keyboard with `abc`/`ABC`/`123@#` layers, quick email domain chips (`@gmail.com`, `@outlook.com`, `@icloud.com`, `.com`, `.mx`), and LinYuvo KS31-04 / Two Devices navigation. |
| `VrAuthController` | Extensible `SintController` managing reactive SINT state (`Rx`) and delegating all auth operations to the injected `VrAuthService`. |
| `VrAuthRouteGuard3D` | Keyed reactive route guard that destroys protected state immediately on logout and renders the 3D Auth Sanctuary when unauthenticated. |
| `VrMemoryAuthService` | Deterministic in-memory `VrAuthService` for demos and tests. |

## Quick Start

```dart
import 'package:material_ui/material_ui.dart';
import 'package:sint/sint.dart';
import 'package:vrlizate_auth/vrlizate_auth.dart';
import 'package:vrlizate_commons/vrlizate_commons.dart';

void main() {
  // Bind your concrete VrAuthService once (e.g. NeomVrAuthService backed by
  // neom_auth, or any custom backend).
  VrDependencyBinder.putContract<VrAuthService, VrMemoryAuthService>(
    VrMemoryAuthService(
      seededAccounts: const {'explorer@vrlizate.dev': 'vr123456'},
    ),
  );

  runApp(
    SintApp(
      materialTheme: VrTheme.dark(),
      home: VrAuth3DPage(
        brandTitle: 'VRLIZATE',
        themePreset: VrAuthThemePreset.nebulaSanctuary,
        onAuthenticated: (user) => debugPrint('Signed in as ${user.displayName}'),
      ),
    ),
  );
}
```
