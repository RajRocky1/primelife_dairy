import 'package:material_ui/material_ui.dart';

import '../../authentication/models/app_user.dart';
import '../../customers/data/customer_repository.dart';
import '../../customers/presentation/customer_registration_page.dart';
import '../../staff/data/staff_repository.dart';
import '../../staff/presentation/staff_management_page.dart';

enum OwnerModule {
  customers(
    'Customers',
    Icons.people_outline,
    'Customer accounts, routes, milk quantities and price history.',
  ),
  deliveries(
    'Milk delivery',
    Icons.local_shipping_outlined,
    'Morning and evening delivery records, quantities and shift closing.',
  ),
  requests(
    'Customer requests',
    Icons.inbox_outlined,
    'Review quantity changes, pauses and customer complaints.',
  ),
  production(
    'Milk production',
    Icons.water_drop_outlined,
    'Daily milk production and individual cow records.',
  ),
  inventory(
    'Milk stock',
    Icons.inventory_2_outlined,
    'Stock movements, purchases, consumption and wastage.',
  ),
  suppliers(
    'Suppliers',
    Icons.storefront_outlined,
    'Supplier milk purchases, rates and payment history.',
  ),
  billing(
    'Billing',
    Icons.receipt_long_outlined,
    'Prepare, approve and share customer bills.',
  ),
  payments(
    'Payments',
    Icons.payments_outlined,
    'Record collections, advances and outstanding balances.',
  ),
  expenses(
    'Expenses',
    Icons.account_balance_wallet_outlined,
    'Track dairy expenses, budgets and cash flow.',
  ),
  reports(
    'Reports',
    Icons.bar_chart_outlined,
    'Review sales, production, collections and profitability.',
  ),
  staff(
    'Staff and permissions',
    Icons.manage_accounts_outlined,
    'Manage staff accounts and individual module permissions.',
  ),
  notifications(
    'Notifications',
    Icons.notifications_outlined,
    'Delivery alerts, payment reminders and announcements.',
  ),
  settings(
    'Business settings',
    Icons.settings_outlined,
    'Configure dairy preferences and default rates.',
  ),
  security(
    'Security and backup',
    Icons.shield_outlined,
    'Manage device sessions, activity history and backups.',
  );

  final String title;
  final IconData icon;
  final String description;

  const OwnerModule(this.title, this.icon, this.description);
}

class OwnerDashboard extends StatefulWidget {
  final AppUser user;
  final String businessName;
  final Future<void> Function() onSignOut;
  final bool signingOut;
  final String? error;
  final StaffRepository? staffRepository;
  final CustomerRepository? customerRepository;

  const OwnerDashboard({
    super.key,
    required this.user,
    required this.businessName,
    required this.onSignOut,
    required this.signingOut,
    this.error,
    this.staffRepository,
    this.customerRepository,
  });

  @override
  State<OwnerDashboard> createState() => _OwnerDashboardState();
}

class _OwnerDashboardState extends State<OwnerDashboard> {
  int _tab = 0;
  OwnerModule? _openedModule;
  bool _showAccount = false;
  bool _staffBusy = false;
  bool _customerBusy = false;
  bool get _busy => _staffBusy || _customerBusy;

  static const _operations = [
    OwnerModule.customers,
    OwnerModule.deliveries,
    OwnerModule.requests,
    OwnerModule.production,
    OwnerModule.inventory,
    OwnerModule.suppliers,
  ];

  static const _finances = [
    OwnerModule.billing,
    OwnerModule.payments,
    OwnerModule.expenses,
    OwnerModule.reports,
  ];

  static const _management = [
    OwnerModule.staff,
    OwnerModule.notifications,
    OwnerModule.settings,
    OwnerModule.security,
  ];

  void _selectTab(int index) {
    if (_busy) {
      return;
    }
    setState(() {
      _tab = index;
      _openedModule = null;
      _showAccount = false;
    });
  }

  void _openModule(OwnerModule module) {
    if (_busy) {
      return;
    }
    setState(() {
      _openedModule = module;
      _showAccount = false;
    });
  }

  void _closeDetail() {
    if (_busy) {
      return;
    }
    setState(() {
      _openedModule = null;
      _showAccount = false;
    });
  }

  void _openAccount() {
    if (_busy) {
      return;
    }
    setState(() {
      _openedModule = null;
      _showAccount = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = _openedModule != null || _showAccount;
    final heading = _showAccount
        ? 'My account'
        : _openedModule?.title ?? widget.businessName;

    // Keep every owner screen inside this widget and its AppLockGate.
    // No sensitive routes are pushed above the lock.
    return PopScope(
      canPop: !detail && !_busy,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && detail && !_busy) {
          _closeDetail();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: detail
              ? IconButton(
                  tooltip: 'Back',
                  onPressed: _busy ? null : _closeDetail,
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
            heading,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          actions: [
            if (!_showAccount)
              IconButton(
                key: const Key('ownerAccountButton'),
                tooltip: 'My account',
                onPressed: _busy ? null : _openAccount,
                icon: const Icon(Icons.account_circle_outlined, size: 30),
              ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: SizedBox.expand(
                child: _showAccount
                    ? _accountPage(context)
                    : _openedModule != null
                    ? _openedModule == OwnerModule.staff &&
                              widget.staffRepository != null
                          ? StaffManagementPage(
                              repository: widget.staffRepository!,
                              onBusyChanged: (busy) {
                                if (mounted) {
                                  setState(() => _staffBusy = busy);
                                }
                              },
                            )
                          : _openedModule == OwnerModule.customers &&
                                widget.customerRepository != null
                          ? CustomerRegistrationPage(
                              repository: widget.customerRepository!,
                              canSetFinancialTerms: true,
                              onBusyChanged: (busy) {
                                if (mounted) {
                                  setState(() => _customerBusy = busy);
                                }
                              },
                            )
                          : _modulePage(context, _openedModule!)
                    : _tabContent(context),
              ),
            ),
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _busy ? null : _selectTab,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.local_shipping_outlined),
              selectedIcon: Icon(Icons.local_shipping),
              label: 'Operations',
            ),
            NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet),
              label: 'Finance',
            ),
            NavigationDestination(
              icon: Icon(Icons.grid_view_outlined),
              selectedIcon: Icon(Icons.grid_view_rounded),
              label: 'Manage',
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabContent(BuildContext context) {
    return switch (_tab) {
      0 => _homePage(context),
      1 => _moduleList(context, 'Operations', _operations),
      2 => _moduleList(context, 'Finance', _finances),
      _ => _moduleList(context, 'Manage business', _management),
    };
  }

  Widget _scrollPage(String key, List<Widget> children) {
    return ListView(
      key: PageStorageKey(key),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: children,
    );
  }

  Widget _homePage(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final today = MaterialLocalizations.of(context)
        .formatFullDate(DateTime.now());
    return _scrollPage('owner-home', [
      Text(
        today,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Hello, ${widget.user.fullName}',
        key: const Key('ownerGreeting'),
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
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Owner dashboard',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: colors.onPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Two-factor authorization verified',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Icon(
              Icons.verified_user_outlined,
              size: 48,
              color: colors.onPrimary,
            ),
          ],
        ),
      ),
      const SizedBox(height: 26),
      _sectionTitle(context, 'Today at a glance'),
      const SizedBox(height: 6),
      Text(
        'Live totals will appear when the business modules are connected.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 14),
      LayoutBuilder(
        builder: (context, constraints) {
          final count = constraints.maxWidth >= 650 ? 4 : 2;
          final width = (constraints.maxWidth - 12 * (count - 1)) / count;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _metric(
                context,
                width,
                'Milk delivered (L)',
                Icons.water_drop_outlined,
                OwnerModule.deliveries,
              ),
              _metric(
                context,
                width,
                'Customers',
                Icons.people_outline,
                OwnerModule.customers,
              ),
              _metric(
                context,
                width,
                'Collections (₹)',
                Icons.payments_outlined,
                OwnerModule.payments,
              ),
              _metric(
                context,
                width,
                'Milk stock (L)',
                Icons.inventory_2_outlined,
                OwnerModule.inventory,
              ),
            ],
          );
        },
      ),
      const SizedBox(height: 26),
      _sectionTitle(context, 'Quick access'),
      const SizedBox(height: 12),
      _moduleTile(context, OwnerModule.customers),
      _moduleTile(context, OwnerModule.deliveries),
      _moduleTile(context, OwnerModule.payments),
      _moduleTile(context, OwnerModule.staff),
    ]);
  }

  Widget _metric(
    BuildContext context,
    double width,
    String label,
    IconData icon,
    OwnerModule module,
  ) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openModule(module),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: theme.colorScheme.primary, size: 25),
                const SizedBox(height: 12),
                Text(
                  '—',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(label, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String text) {
    return Text(
      text,
      style: Theme.of(context).textTheme.titleLarge
          ?.copyWith(fontWeight: FontWeight.w700),
    );
  }

  Widget _moduleList(
    BuildContext context,
    String title,
    List<OwnerModule> modules,
  ) {
    return _scrollPage('owner-tab-$_tab', [
      _sectionTitle(context, title),
      const SizedBox(height: 8),
      Text(
        'Choose a module to see what will be available.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      const SizedBox(height: 16),
      for (final module in modules) _moduleTile(context, module),
      if (_tab == 3) ...[
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: const Text('My account'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openAccount,
          ),
        ),
      ],
    ]);
  }

  Widget _moduleTile(BuildContext context, OwnerModule module) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        key: Key('ownerModule-${module.name}'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primaryContainer,
          foregroundColor: theme.colorScheme.onPrimaryContainer,
          child: Icon(module.icon),
        ),
        title: Text(module.title, style: theme.textTheme.titleMedium),
        subtitle: Text(
          module == OwnerModule.staff && widget.staffRepository != null
              ? 'Manage staff access'
              : module == OwnerModule.customers &&
                    widget.customerRepository != null
              ? 'Register customers'
              : 'Not connected yet',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openModule(module),
      ),
    );
  }

  Widget _modulePage(BuildContext context, OwnerModule module) {
    final theme = Theme.of(context);
    return _scrollPage('owner-detail-${module.name}', [
      const SizedBox(height: 26),
      Center(
        child: CircleAvatar(
          radius: 39,
          backgroundColor: theme.colorScheme.primaryContainer,
          foregroundColor: theme.colorScheme.onPrimaryContainer,
          child: Icon(module.icon, size: 36),
        ),
      ),
      const SizedBox(height: 24),
      Text(
        module.title,
        style: theme.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 10),
      Text(module.description, textAlign: TextAlign.center),
      const SizedBox(height: 24),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Text(
                'Module not connected yet',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'This section will support real business records after its database and workflows are implemented.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 18),
      OutlinedButton(onPressed: _closeDetail, child: const Text('Back')),
    ]);
  }

  Widget _accountPage(BuildContext context) {
    final theme = Theme.of(context);
    return _scrollPage('owner-account', [
      Center(
        child: CircleAvatar(
          radius: 40,
          backgroundColor: theme.colorScheme.primaryContainer,
          foregroundColor: theme.colorScheme.onPrimaryContainer,
          child: const Icon(Icons.person, size: 40),
        ),
      ),
      const SizedBox(height: 16),
      Text(
        widget.user.fullName,
        style: theme.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 6),
      const Text('Owner', textAlign: TextAlign.center),
      const SizedBox(height: 24),
      Card(
        margin: EdgeInsets.zero,
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.storefront_outlined),
              title: const Text('Business'),
              subtitle: Text(widget.businessName),
            ),
            const Divider(height: 1),
            const ListTile(
              leading: Icon(Icons.verified_user_outlined),
              title: Text('Two-factor authentication'),
              subtitle: Text('Verified for this session'),
            ),
            const Divider(height: 1),
            const ListTile(
              leading: Icon(Icons.fingerprint),
              title: Text('App lock'),
              subtitle: Text('Device authentication and inactivity lock'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 24),
      if (widget.error != null) ...[
        Text(
          widget.error!,
          style: TextStyle(color: theme.colorScheme.error),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
      ],
      OutlinedButton.icon(
        key: const Key('ownerSignOutButton'),
        onPressed: widget.signingOut ? null : widget.onSignOut,
        icon: const Icon(Icons.logout),
        label: Text(widget.signingOut ? 'Signing out...' : 'Sign out'),
      ),
    ]);
  }
}
