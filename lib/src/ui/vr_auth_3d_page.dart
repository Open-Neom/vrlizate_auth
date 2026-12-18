import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:sint/sint.dart';
import 'package:vrlizate/vrlizate.dart'
    show VrGamepadButton, VrInputArbiter, VrInputEvent, VrInputType;
import 'package:vrlizate_commons/vrlizate_commons.dart';
import 'package:vrlizate_core/vrlizate_core.dart';
import 'package:vrlizate_scene/vrlizate_scene.dart'
    show
        StereoHeadRig,
        StereoHudOverlay,
        StereoSceneView,
        VrInputSessionScope,
        VrStereoSafeViewportFrame,
        vrHandheldConsoleMode;

import '../controller/vr_auth_controller.dart';
import '../scene/vr_auth_sanctuary_scene.dart';
import 'vr_spatial_keyboard_3d.dart';

/// Optional custom keyboard builder hook (for example, to plug in a Wordsphere
/// spatial board in hosts that bundle `wordsphere_plugin`).
typedef VrSpatialKeyboardBuilder =
    Widget Function(
      BuildContext context,
      VrAuthController controller,
      bool compact,
    );

/// Full 1D / 2D / 3D VR Authentication Sanctuary driven by an injected
/// [VrAuthService] contract (`vrlizate_core`) and [VrAuthController] (`sint`).
///
/// Supports:
/// - Sign In (Email & Password, Google OAuth, Apple OAuth, Guest mode)
/// - Sign Up (Name, Username, Email, Password, Terms)
/// - Password Recovery (Forgot Password)
/// - Authenticated 3D Profile & Session Hub (Enter VR, Sign Out)
/// - Built-in [VrSpatialKeyboard3D] + LinYuvo KS31-04 / Two Devices navigation
///
/// Set [enable3DBackground] to `false` in headless widget tests without an
/// Impeller Flutter GPU context.
class VrAuth3DPage extends StatefulWidget {
  const VrAuth3DPage({
    super.key,
    this.authService,
    this.controller,
    this.initialMode,
    this.brandTitle = 'VRLIZATE',
    this.subtitle = 'Identidad espacial 3D',
    this.themePreset = VrAuthThemePreset.nebulaSanctuary,
    this.enable3DBackground = true,
    this.transparentBackdrop = false,
    this.requireAuthentication = false,
    this.gateNoticeTitle,
    this.gateNoticeMessage,
    this.onContinue,
    this.onAuthenticated,
    this.onSignedOut,
    this.customSpatialKeyboardBuilder,
  });

  final VrAuthService? authService;
  final VrAuthController? controller;
  final VrAuthScreenMode? initialMode;
  final String brandTitle;
  final String subtitle;
  final VrAuthThemePreset themePreset;
  final bool enable3DBackground;
  final bool transparentBackdrop;

  /// When `true` and the backend is configured, guest bypass and dismissal
  /// controls are hidden until the user signs in or completes registration.
  final bool requireAuthentication;
  final String? gateNoticeTitle;
  final String? gateNoticeMessage;
  final VoidCallback? onContinue;
  final void Function(VrAuthUser user)? onAuthenticated;
  final VoidCallback? onSignedOut;
  final VrSpatialKeyboardBuilder? customSpatialKeyboardBuilder;

  @override
  State<VrAuth3DPage> createState() => _VrAuth3DPageState();
}

class _VrAuth3DPageState extends State<VrAuth3DPage> {
  late final VrAuthController _controller;
  late final bool _ownsController;
  final GlobalKey<VrSpatialKeyboard3DState> _keyboardKey =
      GlobalKey<VrSpatialKeyboard3DState>();

  VrAuthSanctuaryScene? _sanctuary;
  StereoHeadRig? _rig;
  VrInputArbiter? _arbiter;
  bool _disposed = false;
  DateTime _lastStickMove = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      _controller = VrAuthController(
        authService: widget.authService,
        initialMode: widget.initialMode,
        onAuthenticated: widget.onAuthenticated,
        onContinueAsGuest: _exitAuth,
        onSignedOut: widget.onSignedOut,
      );
      _controller.onInit();
      _ownsController = true;
    }

    if (widget.enable3DBackground) {
      _rig = StereoHeadRig();
      try {
        _sanctuary = VrAuthSanctuaryScene.build(
          preset: widget.themePreset,
          brandTitle: widget.brandTitle,
          isCurrent: () => mounted && !_disposed,
        );
        _sanctuary!.setAuthStatus(_controller.session.value.status);
      } catch (_) {
        // Gracefully degrade to obsidian backdrop if Flutter GPU is inactive.
        _sanctuary = null;
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextArbiter = VrInputSessionScope.arbiterOf(context);
    if (!identical(_arbiter, nextArbiter)) {
      _arbiter?.removeListener(_onVrInputEvent);
      _arbiter = nextArbiter;
      _arbiter?.addListener(_onVrInputEvent);
    }
  }

  void _onVrInputEvent(VrInputEvent event) {
    if (!mounted || event.handled) return;
    if (_controller.showSpatialKeyboard.value) {
      final kb = _keyboardKey.currentState;
      if (event.type == VrInputType.navigate) {
        final now = DateTime.now();
        if (now.difference(_lastStickMove).inMilliseconds < 150) return;
        final dx = (event.data?['x'] as num?)?.toDouble() ?? 0.0;
        final dy = (event.data?['y'] as num?)?.toDouble() ?? 0.0;
        if (dx.abs() > 0.55 || dy.abs() > 0.55) {
          _lastStickMove = now;
          kb?.moveSelection(
            dy > 0.55 ? -1 : (dy < -0.55 ? 1 : 0),
            dx > 0.55 ? 1 : (dx < -0.55 ? -1 : 0),
          );
          event.consume();
        }
        return;
      }
      if (event.type == VrInputType.select ||
          event.type == VrInputType.buttonA) {
        kb?.pressHighlightedKey();
        event.consume();
        return;
      }
      if (event.type == VrInputType.back || event.type == VrInputType.buttonB) {
        _controller.toggleSpatialKeyboard(false);
        event.consume();
        return;
      }
      if (event.type == VrInputType.trigger) {
        final button = event.data?['button'];
        if (button == VrGamepadButton.x) {
          _controller.backspace();
          event.consume();
        } else if (button == VrGamepadButton.y) {
          kb?.cycleLayer();
          event.consume();
        }
      }
      return;
    }

    if (event.type == VrInputType.back || event.type == VrInputType.buttonB) {
      if (_controller.screenMode.value != VrAuthScreenMode.signIn &&
          !_controller.session.value.isAuthenticated) {
        _controller.switchMode(VrAuthScreenMode.signIn);
      } else if (!_isDismissBlocked) {
        _exitAuth();
      }
      event.consume();
    } else if (event.type == VrInputType.trigger &&
        event.data?['button'] == VrGamepadButton.y &&
        !_controller.session.value.isAuthenticated) {
      _controller.cycleMode();
      event.consume();
    }
  }

  bool get _isDismissBlocked =>
      widget.requireAuthentication &&
      _controller.session.value.backendReady &&
      !_controller.session.value.isAuthenticated;

  void _exitAuth() {
    if (_isDismissBlocked) return;
    if (widget.onContinue != null) {
      widget.onContinue!();
    } else {
      unawaited(VrDependencyBinder.ensureNavigationRegistered().maybePop());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _arbiter?.removeListener(_onVrInputEvent);
    if (_ownsController) {
      _controller.onClose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: widget.transparentBackdrop
          ? Colors.transparent
          : VrPalette.obsidian,
      body: ValueListenableBuilder<bool>(
        valueListenable: vrHandheldConsoleMode,
        builder: (context, handheld, _) {
          final sanctuary = _sanctuary;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (sanctuary != null)
                StereoSceneView(
                  scene: sanctuary.scene,
                  rig: _rig,
                  locomotionEnabled: false,
                  lookInputEnabled: !handheld,
                  gazeEnabled: !handheld,
                  showReticle: !handheld,
                  showHomeControl: false,
                  showControllerFeedback: false,
                  doubleTapToRecenter: !handheld,
                  onTick: (_, dt) {
                    sanctuary.setAuthStatus(_controller.session.value.status);
                    sanctuary.tick(dt, viewerPosition: _rig?.eyeCenter);
                  },
                )
              else if (widget.transparentBackdrop)
                const _ModalTranslucentScrim()
              else
                const _SanctuaryFallbackBackdrop(),
              VrStereoSafeViewportFrame(
                isStereoOverride: !handheld,
                child: StereoHudOverlay(
                  alignment: Alignment.center,
                  padding: EdgeInsets.symmetric(
                    horizontal: handheld ? 16 : 12,
                    vertical: handheld ? 12 : 8,
                  ),
                  depthDisparity: handheld ? 0 : 6.0,
                  builder: (context, eyeIndex) => _AuthHologramPanel(
                    key: ValueKey('vr_auth_panel_eye_$eyeIndex'),
                    controller: _controller,
                    brandTitle: widget.brandTitle,
                    subtitle: widget.subtitle,
                    compact: !handheld,
                    requireAuthentication: widget.requireAuthentication,
                    gateNoticeTitle: widget.gateNoticeTitle,
                    gateNoticeMessage: widget.gateNoticeMessage,
                    keyboardKey: eyeIndex == 0 ? _keyboardKey : null,
                    onExit: _exitAuth,
                    customSpatialKeyboardBuilder:
                        widget.customSpatialKeyboardBuilder,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ModalTranslucentScrim extends StatelessWidget {
  const _ModalTranslucentScrim();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment.center,
          radius: 1.05,
          colors: <Color>[
            const Color(0xCC0A1830),
            VrPalette.obsidian.withValues(alpha: 0.90),
          ],
        ),
      ),
    );
  }
}

class _SanctuaryFallbackBackdrop extends StatelessWidget {
  const _SanctuaryFallbackBackdrop();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.25),
          radius: 1.15,
          colors: <Color>[
            Color(0xFF102446),
            Color(0xFF0A1224),
            VrPalette.obsidian,
          ],
        ),
      ),
    );
  }
}

class _AuthHologramPanel extends StatelessWidget {
  const _AuthHologramPanel({
    super.key,
    required this.controller,
    required this.brandTitle,
    required this.subtitle,
    required this.compact,
    required this.requireAuthentication,
    required this.onExit,
    this.gateNoticeTitle,
    this.gateNoticeMessage,
    this.keyboardKey,
    this.customSpatialKeyboardBuilder,
  });

  final VrAuthController controller;
  final String brandTitle;
  final String subtitle;
  final bool compact;
  final bool requireAuthentication;
  final String? gateNoticeTitle;
  final String? gateNoticeMessage;
  final VoidCallback onExit;
  final GlobalKey<VrSpatialKeyboard3DState>? keyboardKey;
  final VrSpatialKeyboardBuilder? customSpatialKeyboardBuilder;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final snapshot = controller.session.value;
      final mode = controller.screenMode.value;
      final busy = controller.isBusy.value || snapshot.isLoading;
      final message = controller.feedbackMessage.value ?? snapshot.statusMessage;
      final isError = controller.isFeedbackError.value;
      final keyboardVisible = controller.showSpatialKeyboard.value;
      final activeField = controller.activeField.value;
      final enforceAuth =
          requireAuthentication &&
          snapshot.backendReady &&
          !snapshot.isAuthenticated;

      return ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: compact ? 340 : 480,
          maxHeight: MediaQuery.sizeOf(context).height - (compact ? 16 : 28),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              VrGlassCard(
                padding: EdgeInsets.all(compact ? 12 : 20),
                borderRadius: compact ? 16 : 22,
                borderColor: snapshot.isAuthenticated
                    ? VrPalette.emerald.withValues(alpha: 0.65)
                    : (enforceAuth
                        ? VrPalette.amber.withValues(alpha: 0.75)
                        : VrPalette.cyanAccent.withValues(alpha: 0.45)),
                backgroundColor: VrPalette.surface.withValues(alpha: 0.90),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HeaderRow(
                      brandTitle: brandTitle,
                      subtitle: subtitle,
                      snapshot: snapshot,
                      compact: compact,
                      allowExit: !enforceAuth,
                      onExit: onExit,
                    ),
                    if (!snapshot.isAuthenticated &&
                        snapshot.backendReady &&
                        (gateNoticeTitle != null ||
                            gateNoticeMessage != null)) ...[
                      SizedBox(height: compact ? 6 : 10),
                      Container(
                        key: const ValueKey('vr_auth_gate_notice'),
                        padding: EdgeInsets.all(compact ? 8 : 10),
                        decoration: BoxDecoration(
                          color: VrPalette.amber.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: VrPalette.amber.withValues(alpha: 0.55),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (gateNoticeTitle != null &&
                                gateNoticeTitle!.isNotEmpty)
                              Text(
                                gateNoticeTitle!,
                                style: TextStyle(
                                  color: VrPalette.amber,
                                  fontSize: compact ? 11.5 : 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            if (gateNoticeMessage != null &&
                                gateNoticeMessage!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                gateNoticeMessage!,
                                style: TextStyle(
                                  color: VrPalette.textPrimary,
                                  fontSize: compact ? 10.5 : 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    SizedBox(height: compact ? 8 : 14),
                    if (!snapshot.backendReady) ...[
                      _UnconfiguredBody(
                        message:
                            snapshot.statusMessage ??
                            'Las cuentas todavía no están disponibles. '
                                'Puedes explorar las salas y demos como invitado.',
                        onContinue: () => unawaited(controller.continueAsGuest()),
                        compact: compact,
                      ),
                    ] else if (snapshot.isAuthenticated &&
                        snapshot.user != null) ...[
                      _ProfileBody(
                        user: snapshot.user!,
                        busy: busy,
                        compact: compact,
                        onEnterVr: onExit,
                        onSignOut: () => unawaited(controller.signOut()),
                      ),
                    ] else ...[
                      _ModeTabs(
                        mode: mode,
                        busy: busy,
                        compact: compact,
                        onSelect: controller.switchMode,
                      ),
                      SizedBox(height: compact ? 8 : 14),
                      if (mode == VrAuthScreenMode.signIn)
                        _SignInForm(
                          controller: controller,
                          snapshot: snapshot,
                          busy: busy,
                          compact: compact,
                        )
                      else if (mode == VrAuthScreenMode.signUp)
                        _SignUpForm(
                          controller: controller,
                          busy: busy,
                          compact: compact,
                        )
                      else
                        _ForgotPasswordForm(
                          controller: controller,
                          busy: busy,
                          compact: compact,
                        ),
                      SizedBox(height: compact ? 6 : 10),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          TextButton.icon(
                            onPressed: busy
                                ? null
                                : () => controller.toggleSpatialKeyboard(),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: Icon(
                              keyboardVisible
                                  ? Icons.keyboard_hide_outlined
                                  : Icons.keyboard_alt_outlined,
                              size: compact ? 14 : 16,
                            ),
                            label: Text(
                              keyboardVisible
                                  ? 'Ocultar teclado'
                                  : 'Teclado VR',
                              style: TextStyle(fontSize: compact ? 11 : 12),
                            ),
                          ),
                          if (!enforceAuth)
                            TextButton(
                              key: const ValueKey('vr_auth_guest_continue_btn'),
                              onPressed: busy
                                  ? null
                                  : () => unawaited(controller.continueAsGuest()),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                'Seguir como invitado',
                                style: TextStyle(
                                  color: VrPalette.textSecondary,
                                  fontSize: compact ? 11 : 12.5,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (message != null && message.trim().isNotEmpty) ...[
                      SizedBox(height: compact ? 6 : 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: (isError ? VrPalette.danger : VrPalette.emerald)
                              .withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color:
                                (isError ? VrPalette.danger : VrPalette.emerald)
                                    .withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          message,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: VrPalette.textPrimary,
                            fontSize: compact ? 11 : 12.5,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (keyboardVisible &&
                  snapshot.backendReady &&
                  !snapshot.isAuthenticated) ...[
                const SizedBox(height: 8),
                if (customSpatialKeyboardBuilder != null)
                  customSpatialKeyboardBuilder!(context, controller, compact)
                else
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller.controllerFor(activeField),
                    builder: (context, value, _) => VrSpatialKeyboard3D(
                      key: keyboardKey,
                      fieldLabel: controller.labelFor(activeField),
                      currentValue: value.text,
                      isSecret: controller.isActiveFieldSecret,
                      showEmailChips: activeField == VrAuthField.email,
                      compact: compact,
                      onInsertText: controller.insertText,
                      onBackspace: controller.backspace,
                      onClear: controller.clearActiveField,
                      onDone: controller.advanceField,
                    ),
                  ),
              ],
            ],
          ),
        ),
      );
    });
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({
    required this.brandTitle,
    required this.subtitle,
    required this.snapshot,
    required this.compact,
    required this.allowExit,
    required this.onExit,
  });

  final String brandTitle;
  final String subtitle;
  final VrAuthSessionSnapshot snapshot;
  final bool compact;
  final bool allowExit;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: compact ? 32 : 40,
          height: compact ? 32 : 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: <Color>[VrPalette.cyanAccent, Color(0xFF6366F1)],
            ),
          ),
          alignment: Alignment.center,
          child: Icon(
            snapshot.isAuthenticated
                ? Icons.verified_user_rounded
                : Icons.view_in_ar_rounded,
            color: VrPalette.obsidian,
            size: compact ? 18 : 22,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                brandTitle,
                style: TextStyle(
                  color: VrPalette.textPrimary,
                  fontSize: compact ? 14 : 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  color: VrPalette.textSecondary,
                  fontSize: compact ? 10.5 : 12,
                ),
              ),
            ],
          ),
        ),
        VrStatusBadge(
          label: snapshot.isAuthenticated
              ? 'Conectado'
              : (snapshot.backendReady ? 'Invitado' : 'Offline'),
          active: snapshot.isAuthenticated,
          activeColor: VrPalette.emerald,
          inactiveColor: snapshot.backendReady
              ? VrPalette.cyanAccent
              : VrPalette.amber,
        ),
        if (allowExit) ...[
          const SizedBox(width: 4),
          IconButton(
            key: const ValueKey('vr_auth_close_btn'),
            onPressed: onExit,
            tooltip: 'Volver',
            iconSize: compact ? 18 : 20,
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.close_rounded,
              color: VrPalette.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

class _ModeTabs extends StatelessWidget {
  const _ModeTabs({
    required this.mode,
    required this.busy,
    required this.compact,
    required this.onSelect,
  });

  final VrAuthScreenMode mode;
  final bool busy;
  final bool compact;
  final ValueChanged<VrAuthScreenMode> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _TabPill(
          label: 'Entrar',
          selected: mode == VrAuthScreenMode.signIn,
          compact: compact,
          onTap: busy ? null : () => onSelect(VrAuthScreenMode.signIn),
        ),
        const SizedBox(width: 6),
        _TabPill(
          label: 'Crear cuenta',
          selected: mode == VrAuthScreenMode.signUp,
          compact: compact,
          onTap: busy ? null : () => onSelect(VrAuthScreenMode.signUp),
        ),
        const SizedBox(width: 6),
        _TabPill(
          label: 'Recuperar',
          selected: mode == VrAuthScreenMode.forgotPassword,
          compact: compact,
          onTap: busy ? null : () => onSelect(VrAuthScreenMode.forgotPassword),
        ),
      ],
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: compact ? 6 : 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? VrPalette.cyanAccent.withValues(alpha: 0.22)
                : VrPalette.surfaceElevated.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? VrPalette.cyanAccent : VrPalette.glassBorder,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? VrPalette.cyanAccent : VrPalette.textSecondary,
              fontSize: compact ? 11 : 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _SignInForm extends StatelessWidget {
  const _SignInForm({
    required this.controller,
    required this.snapshot,
    required this.busy,
    required this.compact,
  });

  final VrAuthController controller;
  final VrAuthSessionSnapshot snapshot;
  final bool busy;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final obscure = controller.obscurePassword.value;
      final supportsGoogle = snapshot.supports(VrAuthProvider.google);
      final supportsApple = snapshot.supports(VrAuthProvider.apple);

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AuthTextField(
            key: const ValueKey('vr_auth_email_field'),
            controller: controller.emailController,
            label: 'Correo',
            icon: Icons.alternate_email_rounded,
            enabled: !busy,
            compact: compact,
            keyboardType: TextInputType.emailAddress,
            onTap: () => controller.selectField(
              VrAuthField.email,
              openSpatialKeyboard: compact,
            ),
          ),
          SizedBox(height: compact ? 6 : 10),
          _AuthTextField(
            key: const ValueKey('vr_auth_password_field'),
            controller: controller.passwordController,
            label: 'Contraseña',
            icon: Icons.lock_outline_rounded,
            enabled: !busy,
            compact: compact,
            obscureText: obscure,
            suffix: IconButton(
              onPressed: controller.toggleObscurePassword,
              iconSize: 16,
              visualDensity: VisualDensity.compact,
              icon: Icon(
                obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: VrPalette.textSecondary,
              ),
            ),
            onTap: () => controller.selectField(
              VrAuthField.password,
              openSpatialKeyboard: compact,
            ),
            onSubmitted: (_) => unawaited(controller.submitSignIn()),
          ),
          SizedBox(height: compact ? 10 : 14),
          FilledButton(
            key: const ValueKey('vr_auth_signin_submit'),
            onPressed: busy ? null : () => unawaited(controller.submitSignIn()),
            style: FilledButton.styleFrom(
              backgroundColor: VrPalette.cyanAccent,
              foregroundColor: VrPalette.obsidian,
              padding: EdgeInsets.symmetric(vertical: compact ? 9 : 13),
            ),
            child: Text(
              busy ? 'Conectando…' : 'Iniciar sesión en VR',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: compact ? 12 : 14,
              ),
            ),
          ),
          if (supportsGoogle || supportsApple) ...[
            SizedBox(height: compact ? 8 : 12),
            Row(
              children: [
                if (supportsGoogle)
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('vr_auth_google_btn'),
                      onPressed: busy
                          ? null
                          : () => unawaited(
                              controller.signInWithProvider(
                                VrAuthProvider.google,
                              ),
                            ),
                      icon: Icon(
                        Icons.g_mobiledata_rounded,
                        size: compact ? 18 : 22,
                      ),
                      label: Text(
                        'Google',
                        style: TextStyle(fontSize: compact ? 11.5 : 13),
                      ),
                    ),
                  ),
                if (supportsGoogle && supportsApple) const SizedBox(width: 8),
                if (supportsApple)
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('vr_auth_apple_btn'),
                      onPressed: busy
                          ? null
                          : () => unawaited(
                              controller.signInWithProvider(
                                VrAuthProvider.apple,
                              ),
                            ),
                      icon: Icon(Icons.apple_rounded, size: compact ? 16 : 19),
                      label: Text(
                        'Apple',
                        style: TextStyle(fontSize: compact ? 11.5 : 13),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      );
    });
  }
}

class _SignUpForm extends StatelessWidget {
  const _SignUpForm({
    required this.controller,
    required this.busy,
    required this.compact,
  });

  final VrAuthController controller;
  final bool busy;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final obscure = controller.obscurePassword.value;
      final accepted = controller.acceptedTerms.value;
      final requirements = controller.signUpRequirements;

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _AuthTextField(
                  key: const ValueKey('vr_auth_first_name_field'),
                  controller: controller.firstNameController,
                  label: 'Nombre',
                  icon: Icons.person_outline_rounded,
                  enabled: !busy,
                  compact: compact,
                  onTap: () => controller.selectField(
                    VrAuthField.firstName,
                    openSpatialKeyboard: compact,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _AuthTextField(
                  key: const ValueKey('vr_auth_last_name_field'),
                  controller: controller.lastNameController,
                  label: 'Apellido',
                  icon: Icons.badge_outlined,
                  enabled: !busy,
                  compact: compact,
                  onTap: () => controller.selectField(
                    VrAuthField.lastName,
                    openSpatialKeyboard: compact,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 6 : 8),
          _AuthTextField(
            key: const ValueKey('vr_auth_username_field'),
            controller: controller.usernameController,
            label: 'Usuario VR',
            icon: Icons.tag_rounded,
            enabled: !busy,
            compact: compact,
            onTap: () => controller.selectField(
              VrAuthField.username,
              openSpatialKeyboard: compact,
            ),
          ),
          SizedBox(height: compact ? 6 : 8),
          _AuthTextField(
            key: const ValueKey('vr_auth_signup_email_field'),
            controller: controller.emailController,
            label: 'Correo',
            icon: Icons.alternate_email_rounded,
            enabled: !busy,
            compact: compact,
            keyboardType: TextInputType.emailAddress,
            onTap: () => controller.selectField(
              VrAuthField.email,
              openSpatialKeyboard: compact,
            ),
          ),
          SizedBox(height: compact ? 6 : 8),
          Row(
            children: [
              Expanded(
                child: _AuthTextField(
                  key: const ValueKey('vr_auth_signup_password_field'),
                  controller: controller.passwordController,
                  label: 'Contraseña',
                  icon: Icons.lock_outline_rounded,
                  enabled: !busy,
                  compact: compact,
                  obscureText: obscure,
                  onTap: () => controller.selectField(
                    VrAuthField.password,
                    openSpatialKeyboard: compact,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _AuthTextField(
                  key: const ValueKey('vr_auth_confirm_password_field'),
                  controller: controller.confirmPasswordController,
                  label: 'Confirmar',
                  icon: Icons.lock_reset_rounded,
                  enabled: !busy,
                  compact: compact,
                  obscureText: obscure,
                  onTap: () => controller.selectField(
                    VrAuthField.confirmPassword,
                    openSpatialKeyboard: compact,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 6 : 8),
          Wrap(
            key: const ValueKey('vr_auth_signup_requirements'),
            spacing: 5,
            runSpacing: 4,
            children: [
              for (final req in requirements)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (req.satisfied
                                ? VrPalette.emerald
                                : VrPalette.surfaceElevated)
                            .withValues(alpha: req.satisfied ? 0.18 : 0.72),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: req.satisfied
                          ? VrPalette.emerald.withValues(alpha: 0.75)
                          : VrPalette.glassBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        req.satisfied
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: compact ? 10 : 12,
                        color: req.satisfied
                            ? VrPalette.emerald
                            : VrPalette.textSecondary,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        req.label,
                        style: TextStyle(
                          color: req.satisfied
                              ? VrPalette.emerald
                              : VrPalette.textSecondary,
                          fontSize: compact ? 9.5 : 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          SizedBox(height: compact ? 4 : 8),
          InkWell(
            key: const ValueKey('vr_auth_terms_row'),
            onTap: busy ? null : () => controller.setAcceptedTerms(!accepted),
            borderRadius: BorderRadius.circular(8),
            child: Row(
              children: [
                Checkbox(
                  key: const ValueKey('vr_auth_terms_checkbox'),
                  value: accepted,
                  onChanged: busy
                      ? null
                      : (v) => controller.setAcceptedTerms(v ?? false),
                  visualDensity: VisualDensity.compact,
                ),
                Expanded(
                  child: Text(
                    'Acepto los Términos y Condiciones de Open Neom / VRlizate.',
                    style: TextStyle(
                      color: VrPalette.textSecondary,
                      fontSize: compact ? 10.5 : 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: compact ? 6 : 10),
          FilledButton(
            key: const ValueKey('vr_auth_signup_submit'),
            onPressed: (busy || !accepted)
                ? null
                : () => unawaited(controller.submitSignUp()),
            style: FilledButton.styleFrom(
              backgroundColor: VrPalette.emerald,
              foregroundColor: VrPalette.obsidian,
              padding: EdgeInsets.symmetric(vertical: compact ? 9 : 13),
            ),
            child: Text(
              busy ? 'Creando cuenta…' : 'Crear identidad VR',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: compact ? 12 : 14,
              ),
            ),
          ),
        ],
      );
    });
  }
}

class _ForgotPasswordForm extends StatelessWidget {
  const _ForgotPasswordForm({
    required this.controller,
    required this.busy,
    required this.compact,
  });

  final VrAuthController controller;
  final bool busy;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Escribe tu correo y te enviaremos un enlace seguro para restablecer tu contraseña.',
          style: TextStyle(
            color: VrPalette.textSecondary,
            fontSize: compact ? 11 : 12.5,
          ),
        ),
        SizedBox(height: compact ? 8 : 12),
        _AuthTextField(
          key: const ValueKey('vr_auth_reset_email_field'),
          controller: controller.emailController,
          label: 'Correo registrado',
          icon: Icons.mark_email_read_outlined,
          enabled: !busy,
          compact: compact,
          keyboardType: TextInputType.emailAddress,
          onTap: () => controller.selectField(
            VrAuthField.email,
            openSpatialKeyboard: compact,
          ),
          onSubmitted: (_) => unawaited(controller.submitPasswordReset()),
        ),
        SizedBox(height: compact ? 10 : 14),
        FilledButton(
          key: const ValueKey('vr_auth_reset_submit'),
          onPressed: busy
              ? null
              : () => unawaited(controller.submitPasswordReset()),
          style: FilledButton.styleFrom(
            backgroundColor: VrPalette.skyAccent,
            foregroundColor: VrPalette.obsidian,
            padding: EdgeInsets.symmetric(vertical: compact ? 9 : 13),
          ),
          child: Text(
            busy ? 'Enviando…' : 'Enviar enlace de recuperación',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: compact ? 12 : 13.5,
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileBody extends StatelessWidget {
  const _ProfileBody({
    required this.user,
    required this.busy,
    required this.compact,
    required this.onEnterVr,
    required this.onSignOut,
  });

  final VrAuthUser user;
  final bool busy;
  final bool compact;
  final VoidCallback onEnterVr;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: CircleAvatar(
            radius: compact ? 26 : 34,
            backgroundColor: VrPalette.cyanAccent.withValues(alpha: 0.2),
            child: Text(
              user.initials,
              style: TextStyle(
                color: VrPalette.cyanAccent,
                fontSize: compact ? 18 : 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        SizedBox(height: compact ? 8 : 12),
        Text(
          user.displayName.isEmpty ? user.username : user.displayName,
          key: const ValueKey('vr_auth_profile_name'),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: VrPalette.textPrimary,
            fontSize: compact ? 15 : 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (user.email.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            user.email,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: VrPalette.textSecondary,
              fontSize: compact ? 11 : 13,
            ),
          ),
        ],
        if (user.bio.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            user.bio,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: VrPalette.iceAccent,
              fontSize: compact ? 11 : 12.5,
            ),
          ),
        ],
        SizedBox(height: compact ? 8 : 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _StatChip(label: 'Posts', value: '${user.postsCount}', compact: compact),
            _StatChip(
              label: 'Seguidores',
              value: '${user.followersCount}',
              compact: compact,
            ),
            _StatChip(
              label: 'Siguiendo',
              value: '${user.followingCount}',
              compact: compact,
            ),
          ],
        ),
        SizedBox(height: compact ? 10 : 16),
        FilledButton(
          key: const ValueKey('vr_auth_enter_vr_btn'),
          onPressed: busy ? null : onEnterVr,
          style: FilledButton.styleFrom(
            backgroundColor: VrPalette.emerald,
            foregroundColor: VrPalette.obsidian,
            padding: EdgeInsets.symmetric(vertical: compact ? 9 : 13),
          ),
          child: Text(
            'Volver a las salas VR',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: compact ? 12 : 14,
            ),
          ),
        ),
        SizedBox(height: compact ? 6 : 8),
        OutlinedButton(
          key: const ValueKey('vr_auth_signout_btn'),
          onPressed: busy ? null : onSignOut,
          child: Text(
            busy ? 'Cerrando sesión…' : 'Cerrar sesión',
            style: TextStyle(fontSize: compact ? 11.5 : 13),
          ),
        ),
      ],
    );
  }
}

class _UnconfiguredBody extends StatelessWidget {
  const _UnconfiguredBody({
    required this.message,
    required this.onContinue,
    required this.compact,
  });

  final String message;
  final VoidCallback onContinue;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: VrPalette.textSecondary,
            fontSize: compact ? 11.5 : 13.5,
          ),
        ),
        SizedBox(height: compact ? 10 : 16),
        FilledButton(
          onPressed: onContinue,
          style: FilledButton.styleFrom(
            backgroundColor: VrPalette.cyanAccent,
            foregroundColor: VrPalette.obsidian,
          ),
          child: const Text('Seguir explorando como invitado'),
        ),
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
    required this.compact,
  });

  final String label;
  final String value;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            color: VrPalette.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: compact ? 13 : 15,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: VrPalette.textSecondary,
            fontSize: compact ? 10 : 11.5,
          ),
        ),
      ],
    );
  }
}

class _AuthTextField extends StatelessWidget {
  const _AuthTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    required this.enabled,
    required this.compact,
    this.obscureText = false,
    this.keyboardType,
    this.suffix,
    this.onTap,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool enabled;
  final bool compact;
  final bool obscureText;
  final TextInputType? keyboardType;
  final Widget? suffix;
  final VoidCallback? onTap;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      obscureText: obscureText,
      keyboardType: keyboardType,
      onTap: onTap,
      onSubmitted: onSubmitted,
      style: TextStyle(
        color: VrPalette.textPrimary,
        fontSize: compact ? 12 : 14,
      ),
      decoration: InputDecoration(
        isDense: true,
        labelText: label,
        labelStyle: TextStyle(
          color: VrPalette.textSecondary,
          fontSize: compact ? 11 : 13,
        ),
        prefixIcon: Icon(icon, size: compact ? 16 : 18, color: VrPalette.skyAccent),
        suffixIcon: suffix,
        filled: true,
        fillColor: VrPalette.obsidian.withValues(alpha: 0.72),
        contentPadding: EdgeInsets.symmetric(
          horizontal: 10,
          vertical: compact ? 8 : 11,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: VrPalette.glassBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: VrPalette.glassBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: VrPalette.cyanAccent, width: 1.4),
        ),
      ),
    );
  }
}
