import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:sint/sint.dart';
import 'package:vrlizate_commons/vrlizate_commons.dart';
import 'package:vrlizate_core/vrlizate_core.dart';

/// Persistence hook for loading accumulated guest exploration time in seconds.
typedef VrGuestSecondsLoader = Future<int> Function();

/// Persistence hook for saving accumulated guest exploration time in seconds.
typedef VrGuestSecondsSaver = Future<void> Function(int elapsedSeconds);

/// Reactive SINT controller that manages the timed Guest-to-Registered-Account
/// transition in VRlizate.
///
/// Users enter directly in Guest Mode without friction. While exploring as a
/// guest (and while the app is in the foreground), active seconds accumulate.
/// Once [config.gracePeriod] is reached, [isModalOpen] and
/// [isMandatoryGateActive] become `true` so [VrAuth3DModalHost] presents the
/// 3D Auth Modal over the active VR scene to register/sign in and preserve
/// user data (avatar, progress, worlds, preferences).
class VrGuestSessionGateController extends SintController
    with WidgetsBindingObserver {
  VrGuestSessionGateController({
    this.config = const VrGuestTrialConfig(),
    VrAuthService? authService,
    this.loadElapsedSeconds,
    this.saveElapsedSeconds,
    this.tickInterval = const Duration(seconds: 1),
  }) : _explicitService = authService;

  final VrGuestTrialConfig config;
  final VrAuthService? _explicitService;
  final VrGuestSecondsLoader? loadElapsedSeconds;
  final VrGuestSecondsSaver? saveElapsedSeconds;
  final Duration tickInterval;

  VrAuthService? _service;
  StreamSubscription<VrAuthSessionSnapshot>? _sessionSub;
  Timer? _timer;
  bool _inForeground = true;
  bool _disposed = false;
  int _lastPersistedSeconds = 0;
  late int _nextPromptAtSeconds = config.gracePeriod.inSeconds;

  final RxInt elapsedSeconds = 0.obs;
  final RxBool isModalOpen = false.obs;
  final RxBool isMandatoryGateActive = false.obs;
  final Rx<VrAuthScreenMode> modalInitialMode = VrAuthScreenMode.signUp.obs;
  final RxnString activeReasonTitle = RxnString();
  final RxnString activeReasonMessage = RxnString();
  final Rx<VrAuthSessionSnapshot> session =
      const VrAuthSessionSnapshot.unconfigured().obs;

  int get gracePeriodSeconds => config.gracePeriod.inSeconds;
  int get nextPromptAtSeconds => _nextPromptAtSeconds;

  Duration get remainingGuestTime {
    final remaining = _nextPromptAtSeconds - elapsedSeconds.value;
    return Duration(seconds: remaining > 0 ? remaining : 0);
  }

  /// Whether the unobtrusive warning countdown pill should be displayed.
  bool get isWarningVisible {
    if (!config.enabled || isModalOpen.value) return false;
    final snap = session.value;
    if (!snap.backendReady || snap.isAuthenticated) return false;
    final remaining = remainingGuestTime;
    return remaining > Duration.zero && remaining <= config.warningThreshold;
  }

  /// Formatted `m:ss` remaining guest time for HUD countdown badges.
  String get formattedRemaining {
    final total = remainingGuestTime.inSeconds;
    final m = total ~/ 60;
    final s = total % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _service =
        _explicitService ?? VrDependencyBinder.findOrNull<VrAuthService>();
    final service = _service;
    if (service != null) {
      _applySession(service.currentSession);
      _sessionSub = service.sessionStream.listen(_applySession);
    }
    if (config.enabled) {
      unawaited(_restoreAndStart());
    }
  }

  Future<void> _restoreAndStart() async {
    if (loadElapsedSeconds != null) {
      try {
        final stored = await loadElapsedSeconds!();
        if (!_disposed && stored > 0) {
          elapsedSeconds.value = stored;
          _lastPersistedSeconds = stored;
          _evaluateExpiry();
        }
      } catch (_) {}
    }
    if (!_disposed) {
      _startTimerIfNeeded();
    }
  }

  void _applySession(VrAuthSessionSnapshot next) {
    if (_disposed) return;
    session.value = next;
    if (next.isAuthenticated) {
      _stopTimer();
      isMandatoryGateActive.value = false;
      isModalOpen.value = false;
      activeReasonTitle.value = null;
      activeReasonMessage.value = null;
      _nextPromptAtSeconds = gracePeriodSeconds;
      if (elapsedSeconds.value != 0) {
        elapsedSeconds.value = 0;
        _persist(0, force: true);
      }
      return;
    }
    if (config.enabled && next.backendReady) {
      _evaluateExpiry();
      _startTimerIfNeeded();
    } else {
      _stopTimer();
      if (isMandatoryGateActive.value) {
        isMandatoryGateActive.value = false;
        isModalOpen.value = false;
      }
    }
  }

  void _startTimerIfNeeded() {
    if (_disposed || _timer != null || !config.enabled) return;
    final snap = session.value;
    if (!snap.backendReady || snap.isAuthenticated) return;
    if (isMandatoryGateActive.value) return;
    _timer = Timer.periodic(tickInterval, (_) => _onTick());
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _onTick() {
    if (_disposed || !_inForeground) return;
    final snap = session.value;
    if (!snap.backendReady || snap.isAuthenticated) {
      _stopTimer();
      return;
    }
    if (isModalOpen.value) return;

    final nextSeconds = elapsedSeconds.value + tickInterval.inSeconds;
    elapsedSeconds.value = nextSeconds;
    if ((nextSeconds - _lastPersistedSeconds).abs() >= 5) {
      _persist(nextSeconds);
    }
    _evaluateExpiry();
  }

  /// Advances guest time explicitly (handy for deterministic unit tests).
  @visibleForTesting
  void advanceGuestTime(Duration delta) {
    if (_disposed || !config.enabled) return;
    final snap = session.value;
    if (!snap.backendReady || snap.isAuthenticated) return;
    elapsedSeconds.value += delta.inSeconds;
    _persist(elapsedSeconds.value, force: true);
    _evaluateExpiry();
  }

  void _evaluateExpiry() {
    if (!config.enabled) return;
    final snap = session.value;
    if (!snap.backendReady || snap.isAuthenticated) return;
    if (elapsedSeconds.value >= _nextPromptAtSeconds) {
      if (config.enforceRegistrationOnExpiry) {
        _stopTimer();
      }
      _persist(elapsedSeconds.value, force: true);
      modalInitialMode.value = VrAuthScreenMode.signUp;
      activeReasonTitle.value = config.title;
      activeReasonMessage.value = config.reasonMessage;
      isMandatoryGateActive.value = config.enforceRegistrationOnExpiry;
      isModalOpen.value = true;
    }
  }

  /// Opens the 3D Auth Modal voluntarily (e.g., from the countdown pill or a
  /// "Guardar progreso" button) or mandatorily (when a protected action needs
  /// an account right away).
  void openAuthModal({
    VrAuthScreenMode initialMode = VrAuthScreenMode.signUp,
    bool mandatory = false,
    String? reasonTitle,
    String? reasonMessage,
  }) {
    if (_disposed) return;
    modalInitialMode.value = initialMode;
    activeReasonTitle.value = reasonTitle ?? config.title;
    activeReasonMessage.value = reasonMessage ?? config.reasonMessage;
    if (mandatory && session.value.backendReady) {
      isMandatoryGateActive.value = true;
    }
    isModalOpen.value = true;
  }

  /// Dismisses the 3D Auth Modal if the mandatory registration gate is not
  /// currently enforced. When the guest reminder had elapsed and registration
  /// is optional/dismissible, snoozes for [VrGuestTrialConfig.reminderInterval]
  /// (3 minutes by default) so the user can keep testing and see the reminder
  /// again later.
  void dismissOptionalModal() {
    if (_disposed) return;
    if (isMandatoryGateActive.value &&
        session.value.backendReady &&
        !session.value.isAuthenticated) {
      return;
    }
    isModalOpen.value = false;
    if (config.enabled &&
        !config.enforceRegistrationOnExpiry &&
        session.value.backendReady &&
        !session.value.isAuthenticated &&
        elapsedSeconds.value >= _nextPromptAtSeconds) {
      final snoozeSec = config.reminderInterval.inSeconds;
      if (snoozeSec > 0) {
        _nextPromptAtSeconds = elapsedSeconds.value + snoozeSec;
        _startTimerIfNeeded();
      }
    }
  }

  /// Resets accumulated guest trial time back to zero.
  void resetGuestTrial() {
    elapsedSeconds.value = 0;
    _nextPromptAtSeconds = gracePeriodSeconds;
    isMandatoryGateActive.value = false;
    isModalOpen.value = false;
    _persist(0, force: true);
    _startTimerIfNeeded();
  }

  void _persist(int seconds, {bool force = false}) {
    if (saveElapsedSeconds == null) return;
    if (!force && seconds == _lastPersistedSeconds) return;
    _lastPersistedSeconds = seconds;
    unawaited(saveElapsedSeconds!(seconds).catchError((Object _) {}));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inForeground = state == AppLifecycleState.resumed;
    if (!_inForeground) {
      _persist(elapsedSeconds.value, force: true);
    }
  }

  @override
  void onClose() {
    if (_disposed) return;
    _disposed = true;
    _stopTimer();
    _persist(elapsedSeconds.value, force: true);
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_sessionSub?.cancel());
    super.onClose();
  }
}
