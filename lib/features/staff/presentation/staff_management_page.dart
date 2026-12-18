import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../data/staff_repository.dart';

class StaffManagementPage extends StatefulWidget {
  final StaffRepository repository;
  final ValueChanged<bool> onBusyChanged;

  const StaffManagementPage({
    super.key,
    required this.repository,
    required this.onBusyChanged,
  });

  @override
  State<StaffManagementPage> createState() => _StaffManagementPageState();
}

class _StaffManagementPageState extends State<StaffManagementPage> {
  final _searchController = TextEditingController();
  StaffDirectory? _directory;
  StaffRecord? _editing;
  bool _creating = false;
  bool _loading = true;
  int _filter = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final directory = await widget.repository.loadDirectory();
      if (mounted) setState(() => _directory = directory);
    } on StaffFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Unable to load staff.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _closeEditor() {
    setState(() {
      _creating = false;
      _editing = null;
    });
  }

  Future<void> _saved() async {
    if (!mounted) return;
    _closeEditor();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final directory = _directory;
    final theme = Theme.of(context);

    if (directory != null && (_creating || _editing != null)) {
      return _StaffEditor(
        key: ValueKey(_editing?.userId ?? 'new-staff'),
        record: _editing,
        catalog: directory.catalog,
        repository: widget.repository,
        onCancel: _closeEditor,
        onSaved: _saved,
        onBusyChanged: widget.onBusyChanged,
      );
    }

    if (_loading && directory == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final staff = directory?.staff ?? const <StaffRecord>[];
    final active = staff.where((record) => record.isActive).length;
    final query = _searchController.text.trim().toLowerCase();
    final visible = staff.where((record) {
      final matchFilter =
          _filter == 0 || (_filter == 1 ? record.isActive : !record.isActive);
      final matchSearch =
          query.isEmpty ||
          record.fullName.toLowerCase().contains(query) ||
          record.email.toLowerCase().contains(query);
      return matchFilter && matchSearch;
    }).toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Text(
            'Staff management',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            directory == null
                ? 'Manage staff accounts and their individual permissions.'
                : '${staff.length} staff · $active active · ${staff.length - active} inactive',
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            key: const Key('createStaffButton'),
            onPressed: directory == null || _loading
                ? null
                : () {
                    setState(() => _creating = true);
                  },
            icon: const Icon(Icons.person_add_alt_1_outlined),
            label: const Text('Create staff account'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Search staff by name or email',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: 'Clear search',
                onPressed: () {
                  _searchController.clear();
                  setState(() {});
                },
                icon: const Icon(Icons.clear),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final entry in ['All', 'Active', 'Inactive'].asMap().entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: _filter == entry.key,
                  onSelected: (_) => setState(() => _filter = entry.key),
                ),
            ],
          ),
          if (_loading) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            TextButton(
              onPressed: _loading ? null : _load,
              child: const Text('Retry'),
            ),
          ],
          const SizedBox(height: 12),
          if (!_loading && _error == null && visible.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(
                      Icons.people_outline,
                      size: 48,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      staff.isEmpty
                          ? 'No staff accounts yet'
                          : 'No matching staff',
                    ),
                    const SizedBox(height: 8),
                    Text(
                      staff.isEmpty
                          ? 'Create your first staff account to assign access.'
                          : 'Try a different search or filter.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          for (final record in visible)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text(record.fullName),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(record.email),
                    const SizedBox(height: 4),
                    Text(
                      '${record.isActive ? 'Active' : 'Inactive'} · ${record.permissions.length} permissions',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: record.isActive
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _loading
                    ? null
                    : () => setState(() => _editing = record),
              ),
            ),
        ],
      ),
    );
  }
}

class _StaffEditor extends StatefulWidget {
  final StaffRecord? record;
  final List<StaffPermission> catalog;
  final StaffRepository repository;
  final VoidCallback onCancel;
  final Future<void> Function() onSaved;
  final ValueChanged<bool> onBusyChanged;

  const _StaffEditor({
    super.key,
    required this.record,
    required this.catalog,
    required this.repository,
    required this.onCancel,
    required this.onSaved,
    required this.onBusyChanged,
  });

  @override
  State<_StaffEditor> createState() => _StaffEditorState();
}

class _StaffEditorState extends State<_StaffEditor>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _email;
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  late final Set<String> _permissions;
  late bool _active;
  bool _saving = false;
  bool _hidePassword = true;
  String? _error;

  bool get _isNew => widget.record == null;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.record?.fullName);
    _email = TextEditingController(text: widget.record?.email);
    _permissions = {...?widget.record?.permissions};
    _active = widget.record?.isActive ?? true;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _password.clear();
      _confirmation.clear();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    widget.onBusyChanged(true);

    final password = _password.text;
    _password.clear();
    _confirmation.clear();

    try {
      if (_isNew) {
        await widget.repository.createStaff(
          fullName: _name.text,
          email: _email.text,
          password: password,
          permissions: {..._permissions},
        );
      } else {
        await widget.repository.updateStaff(
          record: widget.record!,
          fullName: _name.text,
          isActive: _active,
          permissions: {..._permissions},
        );
      }
    } on StaffFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Unable to confirm changes. Refresh before retrying.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        widget.onBusyChanged(false);
      }
    }

    if (mounted && _error == null) {
      await widget.onSaved();
    }
  }

  Widget _heading(String text) {
    return Text(
      text,
      style: Theme.of(context).textTheme.titleLarge
          ?.copyWith(fontWeight: FontWeight.w700),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groups = <String, List<StaffPermission>>{};
    for (final permission in widget.catalog) {
      final group = permission.code.split('.').first;
      groups.putIfAbsent(group, () => []).add(permission);
    }

    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _heading(_isNew ? 'Create staff account' : 'Edit staff account'),
            const SizedBox(height: 8),
            const Text('Staff can access only modules you authorize.'),
            const SizedBox(height: 20),
            TextFormField(
              key: const Key('staffFullNameField'),
              controller: _name,
              enabled: !_saving,
              textCapitalization: TextCapitalization.words,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Full name',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final name = value?.trim() ?? '';
                return name.isEmpty || name.length > 120
                    ? 'Enter a full name'
                    : null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('staffEmailField'),
              controller: _email,
              enabled: _isNew && !_saving,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Email address',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                if (!_isNew) return null;
                final email = value?.trim() ?? '';
                return email.length > 254 ||
                        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)
                    ? 'Enter a valid email address'
                    : null;
              },
            ),
            if (_isNew) ...[
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('staffPasswordField'),
                controller: _password,
                enabled: !_saving,
                obscureText: _hidePassword,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'Initial password',
                  helperText: 'At least 12 characters',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _hidePassword ? 'Show password' : 'Hide password',
                    onPressed: _saving
                        ? null
                        : () => setState(() => _hidePassword = !_hidePassword),
                    icon: Icon(
                      _hidePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: (value) {
                  final password = value ?? '';
                  return password.length < 12 ||
                          utf8.encode(password).length > 72
                      ? 'Use 12 or more characters, at most 72 UTF-8 bytes.'
                      : null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('staffConfirmPasswordField'),
                controller: _confirmation,
                enabled: !_saving,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'Confirm password',
                  border: OutlineInputBorder(),
                ),
                validator: (value) =>
                    value != _password.text ? 'Passwords must match.' : null,
              ),
              const SizedBox(height: 12),
              const Text(
                'Confirm the staff member controls this email address. Share any initial password privately, never in chat or source code.',
              ),
            ] else ...[
              const SizedBox(height: 16),
              Card(
                child: SwitchListTile(
                  value: _active,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _active = value),
                  title: Text(_active ? 'Account active' : 'Account inactive'),
                  subtitle: const Text(
                    'Deactivated staff lose permission to protected business records.',
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
            _heading('Module permissions'),
            const SizedBox(height: 6),
            Text('${_permissions.length} selected'),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _saving ? null : () => setState(_permissions.clear),
                child: const Text('Clear all'),
              ),
            ),
            for (final group in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 6),
                child: Text(
                  '${group.key[0].toUpperCase()}${group.key.substring(1)}',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              Card(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final permission in group.value)
                      CheckboxListTile(
                        key: Key('staffPermission-${permission.code}'),
                        title: Text(permission.label),
                        value: _permissions.contains(permission.code),
                        onChanged: _saving
                            ? null
                            : (enabled) {
                                setState(() {
                                  if (enabled == true) {
                                    _permissions.add(permission.code);
                                  } else {
                                    _permissions.remove(permission.code);
                                  }
                                });
                              },
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            if (_error != null) ...[
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              const SizedBox(height: 12),
            ],
            FilledButton(
              key: const Key('saveStaffButton'),
              onPressed: _saving ? null : _save,
              child: Text(
                _saving
                    ? 'Saving...'
                    : _isNew
                    ? 'Create account'
                    : 'Save changes',
              ),
            ),
            OutlinedButton(
              onPressed: _saving ? null : widget.onCancel,
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
