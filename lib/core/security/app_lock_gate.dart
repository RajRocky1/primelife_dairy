import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'app_lock_service.dart';

class AppLockGate extends StatefulWidget {
  final Widget child;
  final bool initiallyLocked;
  final Future<bool> Function() validateSession;
  final Future<void> Function() onSignOut;
  final bool signingOut;
  final String? signOutError;

  const AppLockGate({
    super.key,
    required this.child,
    required this.initiallyLocked,
    required this.validateSession,
    required this.onSignOut,
    required this.signingOut,
    this.signOutError,
  });

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  final _service = AppLockService();
  Timer? _inactivityTimer;

  late bool _locked;
  late bool _hasUnlocked;
  bool _unlocking = false;
  int _lifecycleVersion = 0;
  String? _error;

  @override
  void initState() {
    super.initState();

    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _locked =
        widget.initiallyLocked ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed);
    _hasUnlocked = !_locked;

    WidgetsBinding.instance.addObserver(this);
    _recordActivity();
  }

  void _recordActivity() {
    _inactivityTimer?.cancel();
    if (!_locked) {
      _inactivityTimer = Timer(const Duration(minutes: 5), _lock);
    }
  }

  void _lock() {
    _inactivityTimer?.cancel();
    if (!mounted || _locked) return;

    FocusManager.instance.primaryFocus?.unfocus();

    setState(() {
      _locked = true;
      _error = null;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _lifecycleVersion++;
      _lock();
    }
  }

  Future<void> _unlock() async {
    if (_unlocking || widget.signingOut) return;

    setState(() {
      _unlocking = true;
      _error = null;
    });

    try {
      final authenticated = await _service.authenticate();

      if (!mounted) return;
      if (!authenticated) {
        setState(() {
          _error = 'Unlock unsuccessful. Please try again.';
        });
        return;
      }

      final lifecycleVersion = _lifecycleVersion;
      final valid = await widget.validateSession();

      if (!mounted) return;
      if (!valid) {
        setState(() {
          _error = 'Session verification failed. Sign out or retry.';
        });
        return;
      }

      if (lifecycleVersion != _lifecycleVersion ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }

      setState(() {
        _locked = false;
        _hasUnlocked = true;
      });

      _recordActivity();
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Unable to validate your session.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _unlocking = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _inactivityTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The lock now covers the complete authenticated screen, including
    // its app bar and bottom navigation. Retain state only after unlock.
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_hasUnlocked)
          Offstage(
            offstage: _locked,
            child: ExcludeFocus(
              excluding: _locked,
              child: ExcludeSemantics(
                excluding: _locked,
                child: TickerMode(
                  enabled: !_locked,
                  child: Focus(
                    onKeyEvent: (node, event) {
                      _recordActivity();
                      return KeyEventResult.ignored;
                    },
                    child: Listener(
                      behavior: HitTestBehavior.translucent,
                      onPointerDown: (_) => _recordActivity(),
                      onPointerMove: (_) => _recordActivity(),
                      child: widget.child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (_locked) _buildLockScreen(context),
      ],
    );
  }

  Widget _buildLockScreen(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        Icons.fingerprint,
                        size: 80,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Application locked',
                        style: theme.textTheme.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Unlock using your fingerprint or device PIN.',
                        textAlign: TextAlign.center,
                      ),
                      if (_error != null || widget.signOutError != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          _error ?? widget.signOutError!,
                          style: TextStyle(color: theme.colorScheme.error),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 24),
                      FilledButton(
                        key: const Key('unlockButton'),
                        onPressed: _unlocking || widget.signingOut
                            ? null
                            : _unlock,
                        child: Text(_unlocking ? 'Verifying...' : 'Unlock'),
                      ),
                      OutlinedButton(
                        onPressed: _unlocking || widget.signingOut
                            ? null
                            : widget.onSignOut,
                        child: Text(
                          widget.signingOut ? 'Signing out...' : 'Sign out',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
