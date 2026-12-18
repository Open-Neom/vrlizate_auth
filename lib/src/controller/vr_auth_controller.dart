import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:sint/sint.dart';
import 'package:vrlizate_commons/vrlizate_commons.dart';
import 'package:vrlizate_core/vrlizate_core.dart';

/// Editable text field targets inside the 3D VR Auth sanctuary.
enum VrAuthField {
  email,
  password,
  confirmPassword,
  firstName,
  lastName,
  username,
}

/// Extensible SINT controller coordinating 3D VR authentication flows.
///
/// Rather than reimplementing Firebase or backend logic, [VrAuthController]
/// resolves the injected [VrAuthService] contract from SINT
/// (`VrDependencyBinder.findOrNull<VrAuthService>()`).
///
/// Hosts can either:
/// 1. Inject their own [VrAuthService] (e.g., `NeomVrAuthService` backed by
///    `neom_auth`), or
/// 2. Subclass [VrAuthController] to customize post-login navigation, telemetry,
///    or domain-specific onboarding steps.
class VrAuthController extends SintController {
  VrAuthController({
    VrAuthService? authService,
    this.initialMode,
    this.onAuthenticated,
    this.onContinueAsGuest,
    this.onSignedOut,
  }) : _explicitService = authService;

  final VrAuthService? _explicitService;
  final VrAuthScreenMode? initialMode;

  /// Optional host callbacks for clean decoupling from route stacks.
  final void Function(VrAuthUser user)? onAuthenticated;
  final VoidCallback? onContinueAsGuest;
  final VoidCallback? onSignedOut;

  VrAuthService? _service;
  StreamSubscription<VrAuthSessionSnapshot>? _sessionSub;
  bool _disposed = false;

  /// Active injected [VrAuthService], if any.
  VrAuthService? get authService => _service;

  final Rx<VrAuthSessionSnapshot> session =
      const VrAuthSessionSnapshot.unconfigured(
        message: 'Inyecta un VrAuthService en SINT para habilitar cuentas.',
      ).obs;

  final Rx<VrAuthScreenMode> screenMode = VrAuthScreenMode.signIn.obs;
  final RxBool isBusy = false.obs;
  final RxnString feedbackMessage = RxnString();
  final RxBool isFeedbackError = false.obs;
  final Rx<VrAuthField> activeField = VrAuthField.email.obs;
  final RxBool showSpatialKeyboard = false.obs;
  final RxBool obscurePassword = true.obs;
  final RxBool acceptedTerms = true.obs;
  final RxInt focusedControlIndex = 0.obs;

  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController confirmPasswordController =
      TextEditingController();
  final TextEditingController firstNameController = TextEditingController();
  final TextEditingController lastNameController = TextEditingController();
  final TextEditingController usernameController = TextEditingController();

  @override
  void onInit() {
    super.onInit();
    _service =
        _explicitService ?? VrDependencyBinder.findOrNull<VrAuthService>();
    final service = _service;
    if (service != null) {
      _applySession(service.currentSession, respectInitialMode: true);
      _sessionSub = service.sessionStream.listen(
        (snapshot) => _applySession(snapshot, respectInitialMode: false),
      );
    } else if (initialMode != null) {
      screenMode.value = initialMode!;
    }
  }

  void _applySession(
    VrAuthSessionSnapshot snapshot, {
    required bool respectInitialMode,
  }) {
    if (_disposed) return;
    session.value = snapshot;
    if (snapshot.isAuthenticated) {
      screenMode.value = VrAuthScreenMode.profile;
      showSpatialKeyboard.value = false;
    } else if (respectInitialMode && initialMode != null) {
      screenMode.value = initialMode!;
    } else if (screenMode.value == VrAuthScreenMode.profile) {
      screenMode.value = VrAuthScreenMode.signIn;
    }
  }

  /// Active [TextEditingController] targeted by [VrSpatialKeyboard3D].
  TextEditingController controllerFor(VrAuthField field) => switch (field) {
    VrAuthField.email => emailController,
    VrAuthField.password => passwordController,
    VrAuthField.confirmPassword => confirmPasswordController,
    VrAuthField.firstName => firstNameController,
    VrAuthField.lastName => lastNameController,
    VrAuthField.username => usernameController,
  };

  /// Human-readable label for [field] shown on the spatial keyboard header.
  String labelFor(VrAuthField field) => switch (field) {
    VrAuthField.email => 'Correo electrónico',
    VrAuthField.password => 'Contraseña',
    VrAuthField.confirmPassword => 'Confirmar contraseña',
    VrAuthField.firstName => 'Nombre',
    VrAuthField.lastName => 'Apellido',
    VrAuthField.username => 'Usuario VR',
  };

  bool get isActiveFieldSecret =>
      activeField.value == VrAuthField.password ||
      activeField.value == VrAuthField.confirmPassword;

  /// Ordered editable fields for the current [screenMode].
  List<VrAuthField> get fieldsForCurrentMode => switch (screenMode.value) {
    VrAuthScreenMode.signIn => const <VrAuthField>[
      VrAuthField.email,
      VrAuthField.password,
    ],
    VrAuthScreenMode.signUp => const <VrAuthField>[
      VrAuthField.firstName,
      VrAuthField.lastName,
      VrAuthField.username,
      VrAuthField.email,
      VrAuthField.password,
      VrAuthField.confirmPassword,
    ],
    VrAuthScreenMode.forgotPassword => const <VrAuthField>[VrAuthField.email],
    VrAuthScreenMode.profile => const <VrAuthField>[],
  };

  void switchMode(VrAuthScreenMode mode) {
    if (_disposed) return;
    if (mode == VrAuthScreenMode.profile && !session.value.isAuthenticated) {
      return;
    }
    screenMode.value = mode;
    feedbackMessage.value = null;
    isFeedbackError.value = false;
    focusedControlIndex.value = 0;
    final fields = fieldsForCurrentMode;
    if (fields.isNotEmpty) {
      activeField.value = fields.first;
    } else {
      showSpatialKeyboard.value = false;
    }
  }

  void cycleMode({int delta = 1}) {
    if (session.value.isAuthenticated) return;
    const modes = <VrAuthScreenMode>[
      VrAuthScreenMode.signIn,
      VrAuthScreenMode.signUp,
      VrAuthScreenMode.forgotPassword,
    ];
    final current = modes.indexOf(screenMode.value);
    final idx = (current < 0 ? 0 : current + delta) % modes.length;
    switchMode(modes[idx < 0 ? idx + modes.length : idx]);
  }

  void selectField(VrAuthField field, {bool openSpatialKeyboard = false}) {
    activeField.value = field;
    if (openSpatialKeyboard) {
      showSpatialKeyboard.value = true;
    }
  }

  void toggleSpatialKeyboard([bool? visible]) {
    showSpatialKeyboard.value = visible ?? !showSpatialKeyboard.value;
  }

  void toggleObscurePassword() {
    obscurePassword.value = !obscurePassword.value;
  }

  void setAcceptedTerms(bool accepted) {
    acceptedTerms.value = accepted;
  }

  /// Inserts text at the end of the active field (used by spatial keyboard or
  /// voice dictation in VR).
  void insertText(String text) {
    final ctrl = controllerFor(activeField.value);
    final next = '${ctrl.text}$text';
    ctrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  /// Removes the last grapheme/character from the active field.
  void backspace() {
    final ctrl = controllerFor(activeField.value);
    if (ctrl.text.isEmpty) return;
    final next = ctrl.text.substring(0, ctrl.text.length - 1);
    ctrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  void clearActiveField() {
    controllerFor(activeField.value).clear();
  }

  /// Advances focus to the next field in the current form, or closes the
  /// spatial keyboard when on the last field.
  void advanceField() {
    final fields = fieldsForCurrentMode;
    if (fields.isEmpty) return;
    final idx = fields.indexOf(activeField.value);
    if (idx >= 0 && idx + 1 < fields.length) {
      activeField.value = fields[idx + 1];
    } else {
      showSpatialKeyboard.value = false;
    }
  }

  void setFeedback(String? message, {bool isError = false}) {
    feedbackMessage.value = message;
    isFeedbackError.value = isError;
  }

  Future<VrAuthResult> submitSignIn() async {
    final service = _service;
    if (service == null || !session.value.backendReady) {
      return _fail('El servicio de cuentas no está disponible.');
    }
    if (isBusy.value) {
      return const VrAuthResult.failure('Solicitud en curso.');
    }
    final email = emailController.text.trim();
    final password = passwordController.text;
    if (email.isEmpty || !email.contains('@')) {
      return _fail('Escribe un correo electrónico válido.');
    }
    if (password.isEmpty) {
      return _fail('Escribe tu contraseña.');
    }

    return _runBusy(() async {
      final result = await service.signInWithEmail(
        email: email,
        password: password,
      );
      _applySession(service.currentSession, respectInitialMode: false);
      _handleResult(result);
      return result;
    });
  }

  Future<VrAuthResult> submitSignUp() async {
    final service = _service;
    if (service == null || !session.value.backendReady) {
      return _fail('El registro de cuentas no está disponible.');
    }
    if (isBusy.value) {
      return const VrAuthResult.failure('Solicitud en curso.');
    }
    final request = VrAuthSignUpRequest(
      firstName: firstNameController.text.trim(),
      lastName: lastNameController.text.trim(),
      username: usernameController.text.trim(),
      email: emailController.text.trim(),
      password: passwordController.text,
      confirmPassword: confirmPasswordController.text,
      acceptedTerms: acceptedTerms.value,
    );
    if (request.firstName.isEmpty || request.username.isEmpty) {
      return _fail('Escribe tu nombre y usuario VR.');
    }
    if (request.email.isEmpty || !request.email.contains('@')) {
      return _fail('Escribe un correo electrónico válido.');
    }
    if (request.password.length < 6) {
      return _fail('Usa una contraseña de al menos 6 caracteres.');
    }
    if (request.password != request.confirmPassword) {
      return _fail('Las contraseñas no coinciden.');
    }
    if (!request.acceptedTerms) {
      return _fail('Acepta los términos para continuar.');
    }

    return _runBusy(() async {
      final result = await service.signUpWithEmail(request);
      _applySession(service.currentSession, respectInitialMode: false);
      _handleResult(result);
      return result;
    });
  }

  Future<VrAuthResult> submitPasswordReset() async {
    final service = _service;
    if (service == null || !session.value.backendReady) {
      return _fail('La recuperación de contraseña no está disponible.');
    }
    if (isBusy.value) {
      return const VrAuthResult.failure('Solicitud en curso.');
    }
    final email = emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      return _fail('Escribe un correo electrónico válido.');
    }
    return _runBusy(() async {
      final result = await service.sendPasswordResetEmail(email);
      if (result.success) {
        setFeedback(
          result.message ??
              'Enviamos instrucciones de recuperación a $email.',
          isError: false,
        );
      } else {
        setFeedback(
          result.message ?? 'No se pudo enviar el correo de recuperación.',
          isError: true,
        );
      }
      return result;
    });
  }

  Future<VrAuthResult> signInWithProvider(VrAuthProvider provider) async {
    final service = _service;
    if (service == null || !session.value.backendReady) {
      return _fail('Este método de acceso no está disponible.');
    }
    if (isBusy.value) {
      return const VrAuthResult.failure('Solicitud en curso.');
    }
    return _runBusy(() async {
      final result = await service.signInWithProvider(provider);
      _applySession(service.currentSession, respectInitialMode: false);
      _handleResult(result);
      return result;
    });
  }

  Future<VrAuthResult> continueAsGuest() async {
    final service = _service;
    showSpatialKeyboard.value = false;
    final result = service != null
        ? await service.continueAsGuest()
        : const VrAuthResult.ok(message: 'Modo invitado activo.');
    if (service != null) {
      _applySession(service.currentSession, respectInitialMode: false);
    }
    onGuestContinueHook();
    return result;
  }

  Future<VrAuthResult> signOut() async {
    final service = _service;
    if (service == null || isBusy.value) {
      return const VrAuthResult.failure('No hay sesión activa.');
    }
    return _runBusy(() async {
      final result = await service.signOut();
      _applySession(service.currentSession, respectInitialMode: false);
      passwordController.clear();
      confirmPasswordController.clear();
      if (result.success) {
        setFeedback(result.message ?? 'Sesión cerrada.', isError: false);
        onSignOutCompleteHook();
      } else {
        setFeedback(
          result.message ?? 'No se pudo cerrar sesión completamente.',
          isError: true,
        );
      }
      return result;
    });
  }

  Future<VrAuthResult> _runBusy(Future<VrAuthResult> Function() action) async {
    isBusy.value = true;
    feedbackMessage.value = null;
    isFeedbackError.value = false;
    try {
      return await action();
    } catch (_) {
      return _fail('Ocurrió un error inesperado. Inténtalo de nuevo.');
    } finally {
      if (!_disposed) isBusy.value = false;
    }
  }

  VrAuthResult _fail(String message) {
    setFeedback(message, isError: true);
    onAuthFailureHook(message);
    return VrAuthResult.failure(message);
  }

  void _handleResult(VrAuthResult result) {
    if (result.success) {
      passwordController.clear();
      confirmPasswordController.clear();
      showSpatialKeyboard.value = false;
      setFeedback(result.message, isError: false);
      final user = result.user ?? session.value.user;
      if (user != null) {
        onAuthSuccessHook(user);
      }
    } else {
      final msg =
          result.message ?? 'No se pudo completar el acceso. Intenta de nuevo.';
      setFeedback(msg, isError: true);
      onAuthFailureHook(msg);
    }
  }

  /// Extension point invoked after a verified login or registration.
  @protected
  void onAuthSuccessHook(VrAuthUser user) {
    onAuthenticated?.call(user);
  }

  /// Extension point invoked after an auth failure.
  @protected
  void onAuthFailureHook(String message) {}

  /// Extension point invoked when the user proceeds as a guest.
  @protected
  void onGuestContinueHook() {
    onContinueAsGuest?.call();
  }

  /// Extension point invoked after signing out.
  @protected
  void onSignOutCompleteHook() {
    onSignedOut?.call();
  }

  @override
  void onClose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_sessionSub?.cancel());
    emailController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
    firstNameController.dispose();
    lastNameController.dispose();
    usernameController.dispose();
    super.onClose();
  }
}
