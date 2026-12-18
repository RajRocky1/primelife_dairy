import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../authentication/models/app_user.dart';
import '../../customers/data/customer_repository.dart';
import '../../customers/presentation/customer_registration_page.dart';
import '../data/staff_access_repository.dart';

enum StaffModule {
  business('Business settings', Icons.storefront_outlined, ['business.read']),
  customers('Customers', Icons.people_outline, [
    'customers.read',
    'customers.create',
    'customers.update',
  ]),
  deliveries('Milk delivery', Icons.local_shipping_outlined, [
    'deliveries.read',
    'deliveries.record',
  ]),
  billing('Bills', Icons.receipt_long_outlined, ['billing.read']),
  payments('Payments', Icons.payments_outlined, [
    'payments.read',
    'payments.record',
  ]),
  requests('Customer requests', Icons.inbox_outlined, ['requests.review']),
  production('Milk production', Icons.water_drop_outlined, [
    'production.read',
    'production.record',
  ]),
  inventory('Milk stock', Icons.inventory_2_outlined, [
    'inventory.read',
    'inventory.record',
  ]),
  expenses('Expenses', Icons.account_balance_wallet_outlined, [
    'expenses.read',
    'expenses.record',
  ]),
  reports('Reports', Icons.bar_chart_outlined, ['reports.read']),
  notifications('Notifications', Icons.notifications_outlined, [
    'notifications.send',
  ]);

  final String title;
  final IconData icon;
  final List<String> codes;

  const StaffModule(this.title, this.icon, this.codes);

  bool isAllowed(StaffAccessSnapshot access) => codes.any(access.allows);
}

class StaffDashboard extends StatefulWidget {
  final AppUser user;
  final StaffAccessRepository repository;
  final CustomerRepository? customerRepository;
  // Refreshed by the parent each time the device lock is successfully unlocked.
  final StaffAccessSnapshot? verifiedAccess;
  final Future<void> Function() onSignOut;
  final bool signingOut;
  final String? signOutError;

  const StaffDashboard({
    super.key,
    required this.user,
    required this.repository,
    this.customerRepository,
    this.verifiedAccess,
    required this.onSignOut,
    required this.signingOut,
    this.signOutError,
  });

  @override
  State<StaffDashboard> createState() => _StaffDashboardState();
}

class _StaffDashboardState extends State<StaffDashboard> {
  StaffAccessSnapshot? _access;
  StaffModule? _selected;
  int _tab = 0;
  int _requestId = 0;
  bool _refreshing = false;
  bool _customerBusy = false;
  bool _visible = true;
  String? _error;
  DateTime? _checkedAt;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _accept(widget.verifiedAccess);
    if (_access == null) {
      _refresh();
    }
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (mounted &&
          _visible &&
          !widget.signingOut &&
          (state == null || state == AppLifecycleState.resumed)) {
        _refresh();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (!visible && _visible) {
      // Ignore results from requests that were started before the app locked.
      _requestId++;
      _refreshing = false;
    }
    _visible = visible;
  }

  @override
  void didUpdateWidget(covariant StaffDashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.verifiedAccess, oldWidget.verifiedAccess)) {
      _requestId++;
      _refreshing = false;
      _accept(widget.verifiedAccess);
    }
  }

  void _accept(StaffAccessSnapshot? value) {
    if (value == null ||
        !value.allows('customers.create') ||
        _access?.allows('customers.update') !=
            value.allows('customers.update')) {
      _customerBusy = false;
    }
    if (value == null ||
        value.userId != widget.user.id ||
        widget.user.role != UserRole.staff ||
        !widget.user.isActive) {
      _access = null;
      _customerBusy = false;
      _selected = null;
      _checkedAt = null;
      _error =
          'Staff access is unavailable. Verify your permissions or sign out.';
      return;
    }
    _access = value;
    _checkedAt = DateTime.now();
    _error = null;
    final selected = _selected;
    if (selected != null && !selected.isAllowed(value)) {
      _selected = null;
      _tab = 0;
    }
  }

  Future<void> _refresh() async {
    if (_refreshing || widget.signingOut || !_visible) return;
    final requestId = ++_requestId;
    setState(() => _refreshing = true);

    try {
      final result = await widget.repository.loadAccess(widget.user.id);
      if (!mounted || requestId != _requestId) return;
      setState(() => _accept(result));
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      // Never continue showing cached business information after a failed check.
      setState(() {
        _access = null;
        _customerBusy = false;
        _selected = null;
        _checkedAt = null;
        _error = 'Unable to verify staff permissions. Check your connection and retry.';
      });
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() => _refreshing = false);
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _requestId++;
    super.dispose();
  }

  void _openModule(StaffModule module) {
    final access = _access;
    if (access == null || !module.isAllowed(access)) return;
    setState(() => _selected = module);
  }

  void _closeDetail() {
    if (_customerBusy) return;
    setState(() => _selected = null);
  }

  void _selectTab(int value) {
    if (_customerBusy) return;
    setState(() {
      _tab = value;
      _selected = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final access = _access;
    final selected = _selected;
    final detail =
        access != null && selected != null && selected.isAllowed(access);

    return PopScope(
      canPop: !detail,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && detail) _closeDetail();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: detail
              ? IconButton(
                  tooltip: 'Back',
                  onPressed: _customerBusy ? null : _closeDetail,
                  icon: const Icon(Icons.arrow_back),
                )
              : Padding(
                  padding: const EdgeInsets.all(10),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.water_drop_rounded,
                      color: theme.colorScheme.onPrimary,
                    ),
                  ),
                ),
          title: Text(
            selected != null && detail ? selected.title : 'PrimeLife Dairy',
          ),
          actions: [
            IconButton(
              key: const Key('staffRefreshAccess'),
              tooltip: 'Refresh permissions',
              onPressed: _refreshing || widget.signingOut ? null : _refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: SizedBox.expand(
                child: access == null
                    ? _unavailable(context)
                    : selected != null && detail
                    ? _modulePage(context, access, selected)
                    : switch (_tab) {
                        0 => _home(context, access),
                        1 => _permissions(context, access),
                        _ => _account(context, access),
                      },
              ),
            ),
          ),
        ),
        bottomNavigationBar: access == null
            ? null
            : NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: _customerBusy ? null : _selectTab,
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home_rounded),
                    label: 'Home',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.verified_user_outlined),
                    selectedIcon: Icon(Icons.verified_user),
                    label: 'My access',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.person_outline),
                    selectedIcon: Icon(Icons.person),
                    label: 'Account',
                  ),
                ],
              ),
      ),
    );
  }

  Widget _page(String key, List<Widget> children) {
    return ListView(
      key: PageStorageKey(key),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: children,
    );
  }

  Widget _heading(BuildContext context, String text) => Text(
    text,
    style: Theme.of(context).textTheme.titleLarge
        ?.copyWith(fontWeight: FontWeight.w700),
  );

  Widget _refreshStatus(BuildContext context) {
    final time = _checkedAt;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_refreshing) const LinearProgressIndicator(),
        if (time != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Permissions checked at ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(time))}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  Widget _home(BuildContext context, StaffAccessSnapshot access) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final allowed = StaffModule.values
        .where((module) => module.isAllowed(access))
        .toList();
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        key: const PageStorageKey('staff-home'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Text(
            MaterialLocalizations.of(context).formatFullDate(DateTime.now()),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Hello, ${access.fullName}',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: colors.primary,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Staff dashboard',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.onPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${allowed.length} authorized modules',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.badge_outlined, size: 44, color: colors.onPrimary),
              ],
            ),
          ),
          _refreshStatus(context),
          const SizedBox(height: 24),
          _heading(context, 'Your modules'),
          const SizedBox(height: 12),
          if (allowed.isEmpty)
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(Icons.lock_outline, size: 44, color: colors.primary),
                    const SizedBox(height: 12),
                    const Text('No modules assigned'),
                    const SizedBox(height: 6),
                    const Text(
                      'Ask the owner to grant the permissions you need.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          for (final module in allowed)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                key: Key('staffModule-${module.name}'),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                leading: CircleAvatar(
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  child: Icon(module.icon),
                ),
                title: Text(module.title, style: theme.textTheme.titleMedium),
                subtitle: Text(
                  module == StaffModule.business
                      ? 'View settings'
                      : '${module.codes.where(access.allows).length} granted actions',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openModule(module),
              ),
            ),
        ],
      ),
    );
  }

  Widget _permissions(BuildContext context, StaffAccessSnapshot access) {
    final allowed = StaffModule.values.where(
      (module) => module.isAllowed(access),
    );
    return _page('staff-permissions', [
      _heading(context, 'Your permissions'),
      const SizedBox(height: 8),
      Text('${access.permissions.length} individual permissions granted'),
      _refreshStatus(context),
      const SizedBox(height: 12),
      if (access.permissions.isEmpty) const Text('No permissions assigned.'),
      for (final module in allowed) ...[
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Text(
            module.title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (final code in module.codes.where(access.allows))
                ListTile(
                  leading: const Icon(Icons.check_circle_outline),
                  title: Text(access.permissions[code]!),
                ),
            ],
          ),
        ),
      ],
    ]);
  }

  Widget _modulePage(
    BuildContext context,
    StaffAccessSnapshot access,
    StaffModule module,
  ) {
    if (!module.isAllowed(access)) return _unavailable(context);
    if (module == StaffModule.customers &&
        access.allows('customers.create') &&
        widget.customerRepository != null) {
      return CustomerRegistrationPage(
        key: ValueKey(access.allows('customers.update')),
        repository: widget.customerRepository!,
        canSetFinancialTerms: access.allows('customers.update'),
        onBusyChanged: (busy) {
          if (mounted) setState(() => _customerBusy = busy);
        },
      );
    }
    final settings =
        module == StaffModule.business && access.allows('business.read')
        ? access.businessSettings
        : null;
    return _page('staff-detail-${module.name}', [
      _heading(context, module.title),
      const SizedBox(height: 12),
      if (settings != null) ...[
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                title: const Text('Business name'),
                subtitle: Text(settings.businessName),
              ),
              const Divider(height: 1),
              ListTile(
                title: const Text('Default price per litre'),
                subtitle: Text(
                  '₹${settings.defaultPricePerLitre.toStringAsFixed(2)}',
                ),
              ),
              const Divider(height: 1),
              ListTile(
                title: const Text('Quantity increment'),
                subtitle: Text('${settings.quantityIncrement} L'),
              ),
              const Divider(height: 1),
              ListTile(
                title: const Text('Delivery shifts'),
                subtitle: Text(switch (settings.deliveryShifts) {
                  'both' => 'Morning and evening',
                  'morning' => 'Morning',
                  'evening' => 'Evening',
                  _ => settings.deliveryShifts,
                }),
              ),
              const Divider(height: 1),
              ListTile(
                title: const Text('Milk type'),
                subtitle: Text(
                  settings.milkType == 'cow' ? 'Cow milk' : settings.milkType,
                ),
              ),
            ],
          ),
        ),
      ] else if (module == StaffModule.business) ...[
        const Text(
          'Business settings are unavailable. Refresh your permissions.',
        ),
      ] else ...[
        const Text(
          'This workflow is not connected yet. Only your granted actions are shown.',
        ),
      ],
      const SizedBox(height: 20),
      _heading(context, 'Granted actions'),
      for (final code in module.codes.where(access.allows))
        ListTile(
          leading: const Icon(Icons.check_circle_outline),
          title: Text(access.permissions[code]!),
        ),
      const SizedBox(height: 12),
      OutlinedButton(
        onPressed: _closeDetail,
        child: const Text('Back to dashboard'),
      ),
    ]);
  }

  Widget _account(BuildContext context, StaffAccessSnapshot access) {
    final theme = Theme.of(context);
    return _page('staff-account', [
      const Center(
        child: CircleAvatar(
          radius: 40,
          child: Icon(Icons.person_outline, size: 40),
        ),
      ),
      const SizedBox(height: 16),
      Text(
        access.fullName,
        textAlign: TextAlign.center,
        style: theme.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 6),
      const Text('Staff', textAlign: TextAlign.center),
      const SizedBox(height: 20),
      Card(
        margin: EdgeInsets.zero,
        child: Column(
          children: [
            const ListTile(
              leading: Icon(Icons.verified_user_outlined),
              title: Text('Active staff account'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.assignment_outlined),
              title: const Text('Granted permissions'),
              subtitle: Text('${access.permissions.length}'),
            ),
            const Divider(height: 1),
            const ListTile(
              leading: Icon(Icons.fingerprint),
              title: Text('Device authentication and app lock'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      _signOutButton(context),
    ]);
  }

  Widget _unavailable(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_refreshing)
                const Center(child: CircularProgressIndicator())
              else ...[
                Icon(
                  Icons.lock_outline,
                  size: 64,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 16),
                Text(
                  _error ?? 'Staff access is unavailable.',
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _refreshing || widget.signingOut ? null : _refresh,
                child: const Text('Retry permission check'),
              ),
              _signOutButton(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _signOutButton(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.signOutError != null)
          Text(
            widget.signOutError!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        OutlinedButton.icon(
          key: const Key('staffSignOutButton'),
          onPressed: widget.signingOut ? null : widget.onSignOut,
          icon: const Icon(Icons.logout),
          label: Text(widget.signingOut ? 'Signing out...' : 'Sign out'),
        ),
      ],
    );
  }
}
