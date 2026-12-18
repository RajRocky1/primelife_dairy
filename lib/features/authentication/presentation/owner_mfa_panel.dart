import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/auth_repository.dart';

class OwnerMfaPanel extends StatefulWidget {
  final AuthRepository repository;
  final Future<void> Function() onSignOut;
  final bool signingOut;
  final ValueChanged<String>? onVerified;

  const OwnerMfaPanel({
    super.key,
    required this.repository,
    required this.onSignOut,
    required this.signingOut,
    this.onVerified,
  });

  @override
  State<OwnerMfaPanel> createState() => _OwnerMfaPanelState();
}

class _OwnerMfaPanelState extends State<OwnerMfaPanel> {
  final _codeController = TextEditingController();

  MfaPreparation? _preparation;
  String? _selectedFactor;
  String? _verifiedBusiness;
  String? _error;
  bool _loading = false;
  bool _checkingSavedAccess = true;

  bool get _busy => _loading || _checkingSavedAccess || widget.signingOut;

  @override
  void initState() {
    super.initState();
    _restoreVerifiedAccess();
  }

  Future<void> _restoreVerifiedAccess() async {
    try {
      final business = await widget.repository.restoreVerifiedOwnerAccess();

      if (!mounted) return;

      if (business != null) {
        setState(() {
          _verifiedBusiness = business;
        });
        widget.onVerified?.call(business);
      }
    } on AuthFailure catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Unable to verify saved owner access. Please try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _checkingSavedAccess = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _prepare() async {
    if (_busy) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final preparation = await widget.repository.prepareOwnerMfa();

      if (!mounted) return;

      if (preparation.factors.isEmpty) {
        throw const AuthFailure('No authenticator is available.');
      }

      setState(() {
        _preparation = preparation;
        _selectedFactor = preparation.factors.first.id;
      });
    } on AuthFailure catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _verify() async {
    if (_busy || _selectedFactor == null) return;

    final code = _codeController.text.trim();

    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() {
        _error = 'Enter a valid six-digit code.';
      });
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final business = await widget.repository.verifyOwnerMfa(
        factorId: _selectedFactor!,
        code: code,
      );

      if (!mounted) return;

      _codeController.clear();

      setState(() {
        _verifiedBusiness = business;
        _preparation = null;
        _selectedFactor = null;
      });
      widget.onVerified?.call(business);
    } on AuthFailure catch (error) {
      if (!mounted) return;

      _codeController.clear();

      setState(() {
        _error = error.message;
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preparation = _preparation;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_checkingSavedAccess) ...[
          const Center(child: CircularProgressIndicator()),
          const SizedBox(height: 16),
          const Text('Checking owner access...', textAlign: TextAlign.center),
        ] else if (_verifiedBusiness != null) ...[
          Icon(
            Icons.verified_user_rounded,
            size: 56,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            'Owner access verified',
            style: theme.textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(_verifiedBusiness!, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          const Text(
            'Two-factor authentication successful.',
            textAlign: TextAlign.center,
          ),
        ] else if (preparation == null) ...[
          Text(
            'Two-factor authentication required',
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _prepare,
            child: const Text('Continue to verification'),
          ),
        ] else ...[
          Text(
            preparation.setupSecret != null
                ? 'Set up your authenticator'
                : 'Verify your identity',
            style: theme.textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          if (preparation.setupSecret != null) ...[
            const Text(
              'Open your authenticator app, add a time-based '
              'account called PrimeLife Dairy and enter the key below.',
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                preparation.setupSecret!,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 8),
            const Text('Keep this setup key private.'),
            const SizedBox(height: 20),
          ],
          if (preparation.factors.length > 1)
            DropdownButton<String>(
              isExpanded: true,
              value: _selectedFactor,
              items: preparation.factors.map((factor) {
                return DropdownMenuItem(
                  value: factor.id,
                  child: Text(factor.label),
                );
              }).toList(),
              onChanged: _busy
                  ? null
                  : (value) {
                      setState(() {
                        _selectedFactor = value;
                      });
                    },
            ),
          TextField(
            key: const Key('mfaCodeField'),
            controller: _codeController,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 6,
            decoration: const InputDecoration(
              labelText: 'Six-digit verification code',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('mfaVerifyButton'),
            onPressed: _busy ? null : _verify,
            child: const Text('Verify'),
          ),
        ],
        if (_loading) ...[
          const SizedBox(height: 16),
          const Center(child: CircularProgressIndicator()),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 20),
        OutlinedButton(
          onPressed: _busy ? null : widget.onSignOut,
          child: const Text('Sign out'),
        ),
      ],
    );
  }
}
