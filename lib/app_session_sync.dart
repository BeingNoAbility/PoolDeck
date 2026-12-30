part of 'app.dart';

extension _AppSessionSync on _PoolDeckAppState {
  void _clearAllDomainViewModels() {
    _actionRunner.cancelAllDetachedJobs();
    _careHydrationTriggeredForSession = false;
    for (final vm in _sessionViewModels) {
      vm.clear();
    }
  }

  void _resetDomainCachesForPrivilegeChange() {
    _careHydrationTriggeredForSession = false;
    for (final vm in _domainResetViewModels) {
      vm.clear();
    }
    if (_dashboardVm.snapshot != null) {
      _careHydrationTriggeredForSession = true;
      unawaited(_opsVm.loadGeneralAndKeys());
      unawaited(_networkAndAutomationVm.loadAutomation());
    }
  }

  void _notifyReadOnlySensitiveViewModels() {
    for (final vm in _readOnlySensitiveViewModels) {
      vm.notifySessionChanged();
    }
  }

  void _syncOnDashboardUpdated() {
    final snap = _dashboardVm.snapshot;
    if (snap != null) {
      unawaited(_scrutinyVm.syncForSnapshot(snap.installedApps));
      if (!_careHydrationTriggeredForSession) {
        _careHydrationTriggeredForSession = true;
        unawaited(_opsVm.loadGeneralAndKeys());
        unawaited(_networkAndAutomationVm.loadAutomation());
      }
    }
  }

  String _currentPrivilegeFingerprint() {
    final user = _sessionRepository.currentUser;
    final roles = (user?.roles ?? const <String>[])
        .map((r) => r.trim().toUpperCase())
        .where((r) => r.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return '${user?.username ?? ''}|${roles.join(',')}|${_connectionVm.isServerDowngradedReadOnly}|${_connectionVm.accessMode == SessionAccessMode.serverReadOnly}';
  }

  void _syncOnConnectionChanged() {
    final nowConnected = _connectionVm.isConnected;
    final nowActiveSession = _connectionVm.hasActiveSession;
    final nowReadOnly = _connectionVm.isReadOnlySession;
    final nowServerReadOnly =
        _connectionVm.accessMode == SessionAccessMode.serverReadOnly ||
            _connectionVm.isServerDowngradedReadOnly;
    final nowServerId = _connectionVm.activeProfile?.id;
    final nowSessionId = _sessionRepository.activeSessionId;
    final nowPrivilegeFp =
        nowConnected ? _currentPrivilegeFingerprint() : null;
    final privilegeChanged = nowConnected &&
        _lastConnectedPrivilegeFp != null &&
        nowPrivilegeFp != _lastConnectedPrivilegeFp;
    final switchedServer = nowConnected &&
        nowServerId != null &&
        _lastConnectedServerId != null &&
        nowServerId != _lastConnectedServerId;

    if ((nowReadOnly && !_wasReadOnly) ||
        (nowServerReadOnly && !_wasServerReadOnly) ||
        privilegeChanged) {
      _actionRunner.cancelAllDetachedJobs();
    }

    if (switchedServer) {
      // Switching Server A -> Server B while staying inside the app: wipe ALL
      // cached ViewModel state & API compat locks so Server A data never leaks
      // into Server B.
      _clearAllDomainViewModels();
      _dashboardVm.refresh();
      _apiCompatVm.inspectConnectedServer();
    } else if (nowConnected && !_wasConnected) {
      if (_wasActiveSession &&
          nowServerId == _lastConnectedServerId &&
          !privilegeChanged) {
        // Reconnected to the SAME server with the SAME privileges after a
        // transient drop: re-register core.subscribe without wiping UI.
        _dashboardVm.onSessionReconnected();
        _apiCompatVm.inspectConnectedServer();
      } else if (_wasActiveSession &&
          nowServerId == _lastConnectedServerId &&
          privilegeChanged) {
        // Same server reconnected with changed server-side privileges (e.g.
        // unlocking TrueNAS 27.0+ privilege.become_readonly or switching role):
        // clear domain caches, re-hydrate Auto-Care, and force RBAC re-inspection.
        _dashboardVm.onSessionReconnected();
        _dashboardVm.notifySessionChanged();
        _resetDomainCachesForPrivilegeChange();
        _apiCompatVm.inspectConnectedServer(force: true);
      } else {
        _clearAllDomainViewModels();
        _dashboardVm.refresh();
        _apiCompatVm.inspectConnectedServer();
      }
    } else if (!nowActiveSession && _wasActiveSession) {
      // Explicit logout / return to onboarding: clear cached dashboard & ops state.
      _clearAllDomainViewModels();
      _lastConnectedServerId = null;
      _lastConnectedPrivilegeFp = null;
      _lastConnectedSessionId = null;
      _wasServerReadOnly = false;
    } else if (nowConnected &&
        (nowReadOnly != _wasReadOnly ||
            nowServerReadOnly != _wasServerReadOnly ||
            privilegeChanged)) {
      if (nowServerReadOnly != _wasServerReadOnly || privilegeChanged) {
        // True server-side privilege change (bidirectional: lock OR unlock):
        // re-establish realtime subscriptions if WS swapped, clear domain
        // caches, immediately re-hydrate Auto-Care, and re-inspect RBAC methods.
        if (nowSessionId != null &&
            _lastConnectedSessionId != null &&
            nowSessionId != _lastConnectedSessionId) {
          _dashboardVm.onSessionReconnected();
        }
        _dashboardVm.notifySessionChanged();
        _resetDomainCachesForPrivilegeChange();
        _apiCompatVm.inspectConnectedServer(force: true);
      } else {
        // Local client-side Read-Only lock toggle on the SAME connected server:
        // preserve all 5 domain caches (zero flicker/reload) and only notify UI
        // widgets to lock/unlock write controls in place.
        _notifyReadOnlySensitiveViewModels();
      }
    }
    _wasConnected = nowConnected;
    _wasActiveSession = nowActiveSession;
    _wasReadOnly = nowReadOnly;
    if (nowConnected) {
      _wasServerReadOnly = nowServerReadOnly;
      _lastConnectedPrivilegeFp = nowPrivilegeFp;
      _lastConnectedSessionId = nowSessionId;
      if (nowServerId != null) {
        _lastConnectedServerId = nowServerId;
      }
    }
  }
}
