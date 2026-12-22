## Unreleased (flutter_scene 0.25.1) - 2026-12-22

* Bump `flutter_scene` dependency constraint to `^0.25.1` for right-handed Flutter GPU compatibility.

## 1.0.0

* Initial release of `vrlizate_auth`, Official Module #28 of the VRlizate SDK.
* Added backend-agnostic `VrAuthController` (`SintController`) consuming any
  injected `VrAuthService` (`vrlizate_core`) via `VrDependencyBinder`.
* Added `VrAuthSanctuaryScene` powered by `vrlizate_scene` and `vrlizate_templates`
  (reactive 3D holographic portal, Voronoi crystals, floating 3D branding, and
  zero-GC orbital animations).
* Added `VrSpatialKeyboard3D` for visor text entry via LinYuvo KS31-04 /
  Two Devices / gaze / touch with email domain quick chips.
* Added `VrAuth3DPage` (1D handheld + 2D/3D stereoscopic VR) supporting Sign In,
  Sign Up, Forgot Password, OAuth (Google / Apple), Guest mode, and Active
  Profile hub.
* Added `VrAuthRouteGuard3D` and `VrMemoryAuthService` for instant prototyping
  and headless testing.
