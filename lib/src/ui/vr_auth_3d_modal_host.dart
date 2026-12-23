import 'package:material_ui/material_ui.dart';
import 'package:sint/sint.dart';
import 'package:vrlizate_commons/vrlizate_commons.dart';
import 'package:vrlizate_core/vrlizate_core.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart'
    show StereoHudOverlay, VrStereoSafeViewportFrame, vrHandheldConsoleMode;

import '../controller/vr_guest_session_gate_controller.dart';
import '../scene/vr_auth_sanctuary_scene.dart';
import 'vr_auth_3d_page.dart';

/// App-level host overlay that lets users start in frictionless **Guest Mode**
/// inside the live 3D VR world and automatically floats the **3D Auth Modal**
/// over the scene once [VrGuestSessionGateController] expires (or when a
/// protected save/action requests registration).
///
/// Works seamlessly in 1D handheld mode and 2D/3D stereoscopic VR mode
/// (`StereoHudOverlay` with comfortable ~1.8 m convergence disparity).
class VrAuth3DModalHost extends StatefulWidget {
  const VrAuth3DModalHost({
    super.key,
    required this.child,
    this.gateController,
    this.authService,
    this.config = const VrGuestTrialConfig(),
    this.brandTitle = 'VRLIZATE',
    this.themePreset = VrAuthThemePreset.nebulaSanctuary,
    this.loadElapsedSeconds,
    this.saveElapsedSeconds,
    this.enable3DModalBackdrop = false,
  });

  final Widget child;
  final VrGuestSessionGateController? gateController;
  final VrAuthService? authService;
  final VrGuestTrialConfig config;
  final String brandTitle;
  final VrAuthThemePreset themePreset;
  final VrGuestSecondsLoader? loadElapsedSeconds;
  final VrGuestSecondsSaver? saveElapsedSeconds;

  /// When `true`, renders the full `VrAuthSanctuaryScene` 3D chamber behind
  /// the modal instead of floating transparently over the host's live 3D world.
  final bool enable3DModalBackdrop;

  @override
  State<VrAuth3DModalHost> createState() => _VrAuth3DModalHostState();
}

class _VrAuth3DModalHostState extends State<VrAuth3DModalHost> {
  late final VrGuestSessionGateController _gate;
  late final bool _ownsGate;

  @override
  void initState() {
    super.initState();
    if (widget.gateController != null) {
      _gate = widget.gateController!;
      _ownsGate = false;
    } else if (Sint.isRegistered<VrGuestSessionGateController>()) {
      _gate = Sint.find<VrGuestSessionGateController>();
      _ownsGate = false;
    } else {
      _gate = VrGuestSessionGateController(
        config: widget.config,
        authService: widget.authService,
        loadElapsedSeconds: widget.loadElapsedSeconds,
        saveElapsedSeconds: widget.saveElapsedSeconds,
      );
      _gate.onInit();
      Sint.put<VrGuestSessionGateController>(_gate, permanent: true);
      _ownsGate = true;
    }
  }

  @override
  void dispose() {
    if (_ownsGate) {
      if (Sint.isRegistered<VrGuestSessionGateController>() &&
          identical(Sint.find<VrGuestSessionGateController>(), _gate)) {
        Sint.delete<VrGuestSessionGateController>(force: true);
      }
      _gate.onClose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        Obx(() {
          // Subscribe to timer & modal observables.
          _gate.elapsedSeconds.value;
          final modalOpen = _gate.isModalOpen.value;
          final mandatory = _gate.isMandatoryGateActive.value;
          final warning = _gate.isWarningVisible;

          if (modalOpen) {
            final page = VrAuth3DPage(
              key: ValueKey(
                'vr_auth_modal_${_gate.modalInitialMode.value.name}_$mandatory',
              ),
              authService: widget.authService,
              initialMode: _gate.modalInitialMode.value,
              brandTitle: widget.brandTitle,
              subtitle: mandatory
                  ? 'Registro requerido · Guarda tus datos'
                  : 'Identidad espacial 3D',
              themePreset: widget.themePreset,
              enable3DBackground: widget.enable3DModalBackdrop,
              transparentBackdrop: !widget.enable3DModalBackdrop,
              requireAuthentication: mandatory,
              gateNoticeTitle: _gate.activeReasonTitle.value,
              gateNoticeMessage: _gate.activeReasonMessage.value,
              onContinue: mandatory ? null : _gate.dismissOptionalModal,
              onAuthenticated: (_) => _gate.dismissOptionalModal(),
            );
            return Positioned.fill(
              child: Overlay.maybeOf(context) != null
                  ? page
                  : Overlay.wrap(child: page),
            );
          }

          if (!warning) {
            return const SizedBox.shrink();
          }

          return ValueListenableBuilder<bool>(
            valueListenable: vrHandheldConsoleMode,
            builder: (context, handheld, _) {
              final screenWidth = MediaQuery.sizeOf(context).width;
              final narrowHandheld = handheld && screenWidth < 520;
              return VrStereoSafeViewportFrame(
                isStereoOverride: !handheld,
                backgroundColor: Colors.transparent,
                child: StereoHudOverlay(
                  alignment: handheld
                      ? Alignment.topCenter
                      : Alignment.topRight,
                  // In 1D handheld mode keep clear of top-left controls and
                  // the top-right "Pasar a VR" pill. In stereo VR preserve the
                  // inward shift on both sides of each eye.
                  padding: handheld
                      ? (narrowHandheld
                            ? const EdgeInsets.only(
                                top: 52,
                                left: 12,
                                right: 12,
                              )
                            : const EdgeInsets.only(
                                top: 10,
                                left: 148,
                                right: 186,
                              ))
                      : EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 12 + screenWidth * .025,
                        ),
                  depthDisparity: handheld ? 0 : 4.0,
                  builder: (_, eyeIndex) => FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _GuestCountdownPill(
                      key: ValueKey('vr_guest_warning_pill_$eyeIndex'),
                      remainingLabel: _gate.formattedRemaining,
                      compact: !handheld,
                      onTap: () => _gate.openAuthModal(
                        initialMode: VrAuthScreenMode.signUp,
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        }),
      ],
    );
  }
}

class _GuestCountdownPill extends StatelessWidget {
  const _GuestCountdownPill({
    super.key,
    required this.remainingLabel,
    required this.compact,
    required this.onTap,
  });

  final String remainingLabel;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 12,
            vertical: compact ? 5 : 7,
          ),
          decoration: BoxDecoration(
            color: VrPalette.obsidian.withValues(alpha: 0.88),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: VrPalette.amber.withValues(alpha: 0.75),
              width: 1.2,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: VrPalette.amber.withValues(alpha: 0.25),
                blurRadius: 10,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.timer_outlined,
                size: compact ? 13 : 15,
                color: VrPalette.amber,
              ),
              const SizedBox(width: 5),
              Text(
                'Invitado $remainingLabel · Registrar',
                style: TextStyle(
                  color: VrPalette.textPrimary,
                  fontSize: compact ? 10.5 : 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
