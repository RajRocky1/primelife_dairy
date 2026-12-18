import 'package:material_ui/material_ui.dart';

import '../../../core/security/app_lock_gate.dart';
import '../../dashboard/presentation/owner_dashboard.dart';
import '../../customers/data/customer_repository.dart';
import '../../staff/data/staff_repository.dart';
import '../../staff/data/staff_access_repository.dart';
import '../../staff/presentation/staff_dashboard.dart';
import 'owner_mfa_panel.dart';
import '../data/auth_repository.dart';
import '../models/app_user.dart';

class LoginPage extends StatefulWidget {
  final AuthRepository repository;

  const LoginPage({super.key, required this.repository});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _hidePassword = true;
  bool _loading = false;

  bool _restoring = true;
  String? _restoreError;
  String? _error;
  AppUser? _user;
  bool _restoredSession = false;
  String? _ownerBusinessName;
  StaffAccessSnapshot? _staffVerifiedAccess;

  late final CustomerRepository? _customerRepository =
      widget.repository is SupabaseAuthRepository
      ? SupabaseCustomerRepository(
          (widget.repository as SupabaseAuthRepository).client,
        )
      : null;

  late final StaffAccessRepository? _staffAccessRepository =
      widget.repository is SupabaseAuthRepository
      ? SupabaseStaffAccessRepository(
          (widget.repository as SupabaseAuthRepository).client,
        )
      : null;

  late final StaffRepository? _staffRepository =
      widget.repository is SupabaseAuthRepository
      ? SupabaseStaffRepository(
          (widget.repository as SupabaseAuthRepository).client,
        )
      : null;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    setState(() {
      _restoring = true;
      _restoreError = null;
      _error = null;
    });

    try {
      final user = await widget.repository.restoreSession();

      if (!mounted) return;

      setState(() {
        _user = user;
        _restoredSession = user != null;
        _ownerBusinessName = null;
        _staffVerifiedAccess = null;
      });
    } on AuthFailure catch (error) {
      if (!mounted) return;

      setState(() {
        _restoreError = error.message;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _restoreError = 'Session verification failed.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _restoring = false;
        });
      }
    }
  }

  Future<bool> _validateUnlock() async {
    final previousUser = _user;
    if (previousUser == null || _loading) return false;

    final refreshedUser = await widget.repository.restoreSession();
    if (!mounted ||
        _loading ||
        _user?.id != previousUser.id ||
        refreshedUser == null ||
        refreshedUser.id != previousUser.id ||
        refreshedUser.role != previousUser.role ||
        !refreshedUser.isActive) {
      return false;
    }

    var businessName = _ownerBusinessName;
    if (previousUser.role == UserRole.owner && businessName != null) {
      businessName = await widget.repository.restoreVerifiedOwnerAccess();
      if (businessName == null) return false;
    }

    StaffAccessSnapshot? refreshedStaffAccess;
    if (previousUser.role == UserRole.staff) {
      final repository = _staffAccessRepository;
      if (repository == null) return false;
      refreshedStaffAccess = await repository.loadAccess(previousUser.id);
      if (refreshedStaffAccess == null) return false;
    }

    if (!mounted || _loading || _user?.id != previousUser.id) return false;

    setState(() {
      _user = refreshedUser;
      if (refreshedStaffAccess != null) {
        _staffVerifiedAccess = refreshedStaffAccess;
      }
      if (businessName != null) _ownerBusinessName = businessName;
      _error = null;
    });
    return true;
  }

  Widget _buildContent(ThemeData theme) {
    if (_restoring) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_restoreError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_restoreError!, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _loading ? null : _restoreSession,
            child: const Text('Retry'),
          ),
          OutlinedButton(
            onPressed: _loading ? null : _logout,
            child: const Text('Sign out'),
          ),
          if (_error != null)
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
      );
    }

    return _buildLoginForm(theme);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_loading || !_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final user = await widget.repository.signIn(
        email: _emailController.text,
        password: _passwordController.text,
      );

      if (!mounted) return;

      _passwordController.clear();

      setState(() {
        _user = user;
        _restoredSession = false;
        _ownerBusinessName = null;
        _staffVerifiedAccess = null;
      });
    } on AuthFailure catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _error = 'Something went wrong. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _logout() async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await widget.repository.signOut();

      if (!mounted) return;

      setState(() {
        _user = null;
        _restoredSession = false;
        _ownerBusinessName = null;
        _staffVerifiedAccess = null;
        _restoreError = null;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _error = 'Unable to sign out. Please try again.';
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

    final user = _user;
    if (_restoring || _restoreError != null || user == null) {
      return _buildAuthShell(theme, _buildContent(theme));
    }

    final businessName = _ownerBusinessName;

    return AppLockGate(
      key: ValueKey(user.id),
      initiallyLocked: _restoredSession,
      validateSession: _validateUnlock,
      onSignOut: _logout,
      signingOut: _loading,
      signOutError: _error,
      child: user.role == UserRole.owner && businessName != null
          ? OwnerDashboard(
              user: user,
              businessName: businessName,
              onSignOut: _logout,
              signingOut: _loading,
              error: _error,
              staffRepository: _staffRepository,
              customerRepository: _customerRepository,
            )
          : user.role == UserRole.staff && _staffAccessRepository != null
          ? StaffDashboard(
              user: user,
              repository: _staffAccessRepository,
              verifiedAccess: _staffVerifiedAccess,
              customerRepository: _customerRepository,
              onSignOut: _logout,
              signingOut: _loading,
              signOutError: _error,
            )
          : _buildAuthShell(theme, _buildAccountStatus(theme)),
    );
  }

  Widget _buildAuthShell(ThemeData theme, Widget content) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Icon(
                      Icons.water_drop_rounded,
                      size: 40,
                      color: theme.colorScheme.onPrimary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'PrimeLife Dairy',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _user == null
                        ? 'Sign in to your assigned account'
                        : 'Secure access',
                  ),
                  const SizedBox(height: 28),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: content,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoginForm(ThemeData theme) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Welcome back',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 24),
          TextFormField(
            key: const Key('emailField'),
            controller: _emailController,
            enabled: !_loading,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Email address',
              prefixIcon: Icon(Icons.email_outlined),
              border: OutlineInputBorder(),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Enter your email address';
              }

              if (!value.contains('@')) {
                return 'Enter a valid email address';
              }

              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('passwordField'),
            controller: _passwordController,
            enabled: !_loading,
            obscureText: _hidePassword,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const Icon(Icons.lock_outline),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _hidePassword ? 'Show password' : 'Hide password',
                icon: Icon(
                  _hidePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () {
                  setState(() {
                    _hidePassword = !_hidePassword;
                  });
                },
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Enter your password';
              }

              return null;
            },
            onFieldSubmitted: (_) => _login(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 24),
          SizedBox(
            height: 52,
            child: FilledButton(
              key: const Key('signInButton'),
              onPressed: _loading ? null : _login,
              child: _loading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Sign in'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountStatus(ThemeData theme) {
    final user = _user!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Welcome, ${user.fullName}',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text('Account role: ${user.role.name}', textAlign: TextAlign.center),
        const SizedBox(height: 24),

        if (user.role == UserRole.owner)
          OwnerMfaPanel(
            repository: widget.repository,
            onSignOut: _logout,
            signingOut: _loading,
            onVerified: (businessName) {
              if (!mounted || _user?.role != UserRole.owner) return;
              setState(() {
                _ownerBusinessName = businessName;
              });
            },
          )
        else ...[
          const Text(
            'Account verified successfully',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: _loading ? null : _logout,
            child: const Text('Sign out'),
          ),
        ],

        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
      ],
    );
  }
}
