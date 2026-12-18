import 'dart:async';

import 'package:flutter/painting.dart' show Color;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vrlizate_core/vrlizate_core.dart';
import 'package:vrlizate_templates/vrlizate_templates.dart';

/// Visual architectural theme for the 3D VR Authentication Sanctuary.
enum VrAuthThemePreset {
  /// Translucent ice-crystal sanctuary with cyan holographic portal.
  nebulaSanctuary,

  /// High-contrast dark sci-fi vault with electric violet accents.
  obsidianVault,

  /// Warm serene aurora pavilion with emerald & gold trims.
  auroraPortal,
}

/// Pure-CPU descriptor of [VrAuthSanctuaryScene] geometry and palette so tests
/// can validate scene presets without an Impeller GPU context.
class VrAuthSanctuarySpec {
  const VrAuthSanctuarySpec({
    required this.preset,
    required this.roomPreset,
    required this.primaryColor,
    required this.secondaryColor,
    required this.crystalCount,
    required this.brandTitle,
  });

  final VrAuthThemePreset preset;
  final VrRoomPreset roomPreset;
  final Color primaryColor;
  final Color secondaryColor;
  final int crystalCount;
  final String brandTitle;

  static VrAuthSanctuarySpec forPreset(
    VrAuthThemePreset preset, {
    String brandTitle = 'VRLIZATE',
  }) => switch (preset) {
    VrAuthThemePreset.nebulaSanctuary => VrAuthSanctuarySpec(
      preset: preset,
      roomPreset: VrRoomPreset.glacialSanctuary,
      primaryColor: const Color(0xFF14E0FF),
      secondaryColor: const Color(0xFF6B8FFF),
      crystalCount: 6,
      brandTitle: brandTitle,
    ),
    VrAuthThemePreset.obsidianVault => VrAuthSanctuarySpec(
      preset: preset,
      roomPreset: VrRoomPreset.sciFiHangar,
      primaryColor: const Color(0xFF8C59FF),
      secondaryColor: const Color(0xFF00DBFF),
      crystalCount: 6,
      brandTitle: brandTitle,
    ),
    VrAuthThemePreset.auroraPortal => VrAuthSanctuarySpec(
      preset: preset,
      roomPreset: VrRoomPreset.zenPavilion,
      primaryColor: const Color(0xFF1FEBA6),
      secondaryColor: const Color(0xFFF2C247),
      crystalCount: 4,
      brandTitle: brandTitle,
    ),
  };

  /// Maps live [VrAuthStatus] to a reactive emissive glow color for the portal.
  static vm.Vector4 statusGlowColor(VrAuthStatus status) => switch (status) {
    VrAuthStatus.authenticated => vm.Vector4(0.12, 0.95, 0.62, 1.0),
    VrAuthStatus.loading => vm.Vector4(0.68, 0.44, 1.0, 1.0),
    VrAuthStatus.unconfigured => vm.Vector4(0.95, 0.62, 0.16, 1.0),
    VrAuthStatus.guest || VrAuthStatus.unknown => vm.Vector4(
      0.08,
      0.88,
      1.0,
      1.0,
    ),
  };
}

/// Live 3D VR Authentication Sanctuary built with `vrlizate_scene` and
/// `vrlizate_templates` (zero hardcoded meshes or external asset bundles).
class VrAuthSanctuaryScene {
  VrAuthSanctuaryScene._({
    required this.spec,
    required this.scene,
    required this.roomAssembly,
    required this.motion,
    required this.portalGlowMaterial,
  });

  final VrAuthSanctuarySpec spec;
  final Scene scene;
  final VrRoomAssembly roomAssembly;
  final VrMotionController motion;
  final PhysicallyBasedMaterial portalGlowMaterial;

  /// Builds the full 3D sanctuary chamber and registers zero-GC orbital /
  /// floating / emissive animation tracks in [motion].
  factory VrAuthSanctuaryScene.build({
    VrAuthThemePreset preset = VrAuthThemePreset.nebulaSanctuary,
    String brandTitle = 'VRLIZATE',
    bool Function()? isCurrent,
  }) {
    final spec = VrAuthSanctuarySpec.forPreset(preset, brandTitle: brandTitle);
    final scene = Scene();

    // 1. Base chamber from VrRoomKit (floor, perimeter walls, lighting, props).
    final roomAssembly = VrRoomKit.build(
      scene,
      spec.roomPreset,
      dressTexturesAsync: true,
    );
    final motion = roomAssembly.motion;

    // 2. Central identity portal arch behind the floating holographic terminal.
    final portalArch = VrPropKit.portalArch(
      name: 'auth_identity_portal',
      width: 3.1,
      height: 3.6,
      accent: spec.primaryColor,
      position: vm.Vector3(0, 0, -4.6),
      motion: motion,
    );
    scene.add(portalArch);

    // 3. Reactive holographic status ring framing the login horizon.
    final portalGlowMat = VrMaterialKit.neonGlow(
      color: spec.primaryColor,
      strength: 1.45,
    ).material;
    final haloRing = VrShapeTemplates.neonTube(
      name: 'auth_status_halo',
      controlPoints: <vm.Vector3>[
        vm.Vector3(-1.85, 1.25, -4.35),
        vm.Vector3(-1.35, 2.75, -4.35),
        vm.Vector3(0.0, 3.25, -4.35),
        vm.Vector3(1.35, 2.75, -4.35),
        vm.Vector3(1.85, 1.25, -4.35),
      ],
      radius: 0.045,
      color: spec.primaryColor,
      material: portalGlowMat,
    );
    scene.add(haloRing);
    motion.add(
      VrPulseEmissiveTrack(
        material: portalGlowMat,
        speed: 2.1,
        amplitude: 0.35,
      ),
    );

    // 4. Floating pedestal beacon under the user's sightline.
    final pedestal = VrPropKit.hologramPedestal(
      name: 'auth_hologram_pedestal',
      accent: spec.primaryColor,
      position: vm.Vector3(0, 0, -3.55),
      motion: motion,
    );
    scene.add(pedestal);

    // 5. Orbiting Voronoi crystal shards reacting smoothly at 120 Hz.
    final crystalPreset = VrMaterialKit.frostedCrystal(
      color: spec.secondaryColor,
    );
    unawaited(crystalPreset.dress(isCurrent: isCurrent));
    for (var i = 0; i < spec.crystalCount; i++) {
      final angle = (i / spec.crystalCount) * 6.2831853;
      final shard = VrShapeTemplates.rock(
        name: 'auth_crystal_$i',
        radius: 0.20 + (i.isEven ? 0.06 : 0.0),
        seed: 700 + i * 31,
        material: crystalPreset.material,
      );
      scene.add(shard);
      motion.add(
        VrOrbitTrack(
          node: shard,
          center: vm.Vector3(0, 2.05 + (i % 3) * 0.25, -4.35),
          radiusX: 2.45 + (i.isEven ? 0.35 : -0.15),
          speed: i.isEven ? 0.28 : -0.22,
          phase: angle,
          bobAmplitude: 0.14,
        ),
      );
    }

    // 6. Crisp 3D floating brand sign high above the portal arch.
    final titleNode = VrShapeTemplates.text3D(
      spec.brandTitle,
      name: 'auth_brand_title_3d',
      letterHeight: 0.32,
      material: portalGlowMat,
    )..localTransform = vm.Matrix4.translationValues(0, 3.85, -4.45);
    scene.add(titleNode);
    motion.add(
      VrFloatBobTrack(
        node: titleNode,
        basePosition: vm.Vector3(0, 3.85, -4.45),
        amplitude: 0.06,
        speed: 1.1,
      ),
    );

    return VrAuthSanctuaryScene._(
      spec: spec,
      scene: scene,
      roomAssembly: roomAssembly,
      motion: motion,
      portalGlowMaterial: portalGlowMat,
    );
  }

  /// Updates portal emissive accent color in response to [status].
  void setAuthStatus(VrAuthStatus status) {
    final glow = VrAuthSanctuarySpec.statusGlowColor(status);
    portalGlowMaterial.emissiveFactor = glow * 1.45;
  }

  /// Advances all 3D sanctuary tracks zero-GC per frame.
  void tick(double dt, {vm.Vector3? viewerPosition}) {
    motion.tick(dt, viewerPosition: viewerPosition);
  }
}
