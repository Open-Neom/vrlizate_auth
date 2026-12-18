import 'dart:async';

import 'package:vrlizate_core/vrlizate_core.dart';

/// Lightweight in-memory [VrAuthService] for SDK demos, offline prototyping,
/// and deterministic widget/unit tests.
///
/// Production Open Neom hosts inject `NeomVrAuthService` (backed by
/// `neom_auth`) into SINT instead; custom hosts can inject any [VrAuthService]
/// implementation via `VrDependencyBinder.putContract<VrAuthService, ...>`.
class VrMemoryAuthService implements VrAuthService {
  VrMemoryAuthService({
    bool backendReady = true,
    Set<VrAuthProvider> supportedProviders = const <VrAuthProvider>{
      VrAuthProvider.email,
      VrAuthProvider.google,
      VrAuthProvider.apple,
      VrAuthProvider.guest,
    },
    Map<String, String> seededAccounts = const <String, String>{},
    VrAuthUser? initialUser,
    this.simulatedLatency = Duration.zero,
  }) : _backendReady = backendReady,
       _supportedProviders = Set<VrAuthProvider>.unmodifiable(
         supportedProviders,
       ) {
    for (final entry in seededAccounts.entries) {
      final email = entry.key.trim().toLowerCase();
      _passwords[email] = entry.value;
      _users[email] = VrAuthUser(
        uid: 'mem_${email.hashCode.abs()}',
        displayName: email.split('@').first,
        username: email.split('@').first,
        email: email,
        profileId: 'prof_${email.hashCode.abs()}',
        bio: 'Explorador VRlizate SDK',
        provider: VrAuthProvider.email,
      );
    }
    if (!backendReady) {
      _snapshot = const VrAuthSessionSnapshot.unconfigured(
        message: 'Modo demostración sin backend configurado.',
      );
    } else if (initialUser != null) {
      _snapshot = VrAuthSessionSnapshot(
        status: VrAuthStatus.authenticated,
        backendReady: true,
        user: initialUser,
        supportedProviders: _supportedProviders,
        revision: 1,
      );
    } else {
      _snapshot = VrAuthSessionSnapshot.guest(
        backendReady: true,
        supportedProviders: _supportedProviders,
      );
    }
  }

  final bool _backendReady;
  final Set<VrAuthProvider> _supportedProviders;
  final Duration simulatedLatency;

  final Map<String, String> _passwords = <String, String>{};
  final Map<String, VrAuthUser> _users = <String, VrAuthUser>{};
  final List<String> _resetRequests = <String>[];
  final StreamController<VrAuthSessionSnapshot> _controller =
      StreamController<VrAuthSessionSnapshot>.broadcast();

  late VrAuthSessionSnapshot _snapshot;
  bool _disposed = false;

  /// Emails that requested password recovery (useful for tests/diagnostics).
  List<String> get passwordResetRequests =>
      List<String>.unmodifiable(_resetRequests);

  @override
  VrAuthSessionSnapshot get currentSession => _snapshot;

  @override
  Stream<VrAuthSessionSnapshot> get sessionStream => _controller.stream;

  @override
  bool get isBackendReady => _backendReady;

  @override
  bool get isAuthenticated => _snapshot.isAuthenticated;

  @override
  Set<VrAuthProvider> get supportedProviders => _supportedProviders;

  Future<void> _delay() async {
    if (simulatedLatency > Duration.zero) {
      await Future<void>.delayed(simulatedLatency);
    }
  }

  void _emit(VrAuthSessionSnapshot next) {
    _snapshot = next;
    if (!_disposed && !_controller.isClosed) {
      _controller.add(next);
    }
  }

  @override
  Future<VrAuthResult> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (!_backendReady) {
      return const VrAuthResult.failure(
        'El servicio de cuentas no está configurado.',
        errorCode: 'unconfigured',
      );
    }
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty || !normalized.contains('@')) {
      return const VrAuthResult.failure(
        'Escribe un correo electrónico válido.',
        errorCode: 'invalid-email',
      );
    }
    if (password.isEmpty) {
      return const VrAuthResult.failure(
        'Escribe tu contraseña.',
        errorCode: 'empty-password',
      );
    }
    _emit(_snapshot.copyWith(status: VrAuthStatus.loading));
    await _delay();

    final storedPassword = _passwords[normalized];
    if (storedPassword == null || storedPassword != password) {
      _emit(
        VrAuthSessionSnapshot.guest(
          backendReady: true,
          supportedProviders: _supportedProviders,
          message: 'Correo o contraseña incorrectos.',
          revision: _snapshot.revision + 1,
        ),
      );
      return const VrAuthResult.failure(
        'Correo o contraseña incorrectos.',
        errorCode: 'invalid-credential',
      );
    }

    final user = _users[normalized]!;
    _emit(
      VrAuthSessionSnapshot(
        status: VrAuthStatus.authenticated,
        backendReady: true,
        user: user,
        supportedProviders: _supportedProviders,
        revision: _snapshot.revision + 1,
      ),
    );
    return VrAuthResult.ok(user: user, message: 'Sesión iniciada.');
  }

  @override
  Future<VrAuthResult> signUpWithEmail(VrAuthSignUpRequest request) async {
    if (!_backendReady) {
      return const VrAuthResult.failure(
        'El registro no está configurado en este host.',
        errorCode: 'unconfigured',
      );
    }
    final email = request.email.trim().toLowerCase();
    if (request.firstName.trim().isEmpty || request.username.trim().isEmpty) {
      return const VrAuthResult.failure(
        'Completa tu nombre y usuario.',
        errorCode: 'invalid-profile',
      );
    }
    if (email.isEmpty || !email.contains('@')) {
      return const VrAuthResult.failure(
        'Escribe un correo electrónico válido.',
        errorCode: 'invalid-email',
      );
    }
    if (request.password.length < 6) {
      return const VrAuthResult.failure(
        'La contraseña debe tener al menos 6 caracteres.',
        errorCode: 'weak-password',
      );
    }
    if (request.password != request.confirmPassword) {
      return const VrAuthResult.failure(
        'Las contraseñas no coinciden.',
        errorCode: 'password-mismatch',
      );
    }
    if (!request.acceptedTerms) {
      return const VrAuthResult.failure(
        'Acepta los términos para crear tu cuenta.',
        errorCode: 'terms-required',
      );
    }
    if (_passwords.containsKey(email)) {
      return const VrAuthResult.failure(
        'Este correo ya está registrado.',
        errorCode: 'email-already-in-use',
      );
    }

    _emit(_snapshot.copyWith(status: VrAuthStatus.loading));
    await _delay();

    final fullName = '${request.firstName.trim()} ${request.lastName.trim()}'
        .trim();
    final user = VrAuthUser(
      uid: 'mem_${email.hashCode.abs()}',
      displayName: fullName.isNotEmpty ? fullName : request.username.trim(),
      username: request.username.trim(),
      email: email,
      profileId: 'prof_${email.hashCode.abs()}',
      bio: 'Creador VRlizate',
      provider: VrAuthProvider.email,
    );
    _passwords[email] = request.password;
    _users[email] = user;
    _emit(
      VrAuthSessionSnapshot(
        status: VrAuthStatus.authenticated,
        backendReady: true,
        user: user,
        supportedProviders: _supportedProviders,
        revision: _snapshot.revision + 1,
      ),
    );
    return VrAuthResult.ok(user: user, message: 'Cuenta creada con éxito.');
  }

  @override
  Future<VrAuthResult> sendPasswordResetEmail(String email) async {
    if (!_backendReady) {
      return const VrAuthResult.failure(
        'Recuperación no disponible sin backend.',
        errorCode: 'unconfigured',
      );
    }
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty || !normalized.contains('@')) {
      return const VrAuthResult.failure(
        'Escribe un correo electrónico válido.',
        errorCode: 'invalid-email',
      );
    }
    await _delay();
    _resetRequests.add(normalized);
    return const VrAuthResult.ok(
      message:
          'Si el correo existe, enviamos un enlace para restablecer tu contraseña.',
    );
  }

  @override
  Future<VrAuthResult> signInWithProvider(VrAuthProvider provider) async {
    if (!_backendReady || !_supportedProviders.contains(provider)) {
      return VrAuthResult.failure(
        'El método ${provider.name} no está disponible aquí.',
        errorCode: 'provider-unavailable',
      );
    }
    if (provider == VrAuthProvider.guest) {
      return continueAsGuest();
    }
    _emit(_snapshot.copyWith(status: VrAuthStatus.loading));
    await _delay();

    final user = VrAuthUser(
      uid: 'mem_${provider.name}_user',
      displayName: provider == VrAuthProvider.google
          ? 'Explorador Google'
          : 'Explorador Apple',
      username: '${provider.name}_vr',
      email: '${provider.name}@vrlizate.dev',
      profileId: 'prof_${provider.name}',
      bio: 'Sesión OAuth en modo demostración',
      provider: provider,
    );
    _emit(
      VrAuthSessionSnapshot(
        status: VrAuthStatus.authenticated,
        backendReady: true,
        user: user,
        supportedProviders: _supportedProviders,
        revision: _snapshot.revision + 1,
      ),
    );
    return VrAuthResult.ok(user: user, message: 'Conectado con ${provider.name}.');
  }

  @override
  Future<VrAuthResult> continueAsGuest() async {
    _emit(
      VrAuthSessionSnapshot.guest(
        backendReady: _backendReady,
        supportedProviders: _supportedProviders,
        revision: _snapshot.revision + 1,
      ),
    );
    return const VrAuthResult.ok(message: 'Explorando como invitado.');
  }

  @override
  Future<VrAuthResult> signOut() async {
    _emit(
      VrAuthSessionSnapshot.guest(
        backendReady: _backendReady,
        supportedProviders: _supportedProviders,
        revision: _snapshot.revision + 1,
      ),
    );
    return const VrAuthResult.ok(message: 'Sesión cerrada.');
  }

  @override
  Future<VrAuthSessionSnapshot> refreshSession() async => _snapshot;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_controller.close());
  }
}
