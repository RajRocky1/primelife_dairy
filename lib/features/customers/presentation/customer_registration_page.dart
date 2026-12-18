import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/customer_repository.dart';

/// Inline dashboard content: the existing app lock covers this entire form.
class CustomerRegistrationPage extends StatefulWidget {
  final CustomerRepository repository;
  final bool canSetFinancialTerms;
  final ValueChanged<bool> onBusyChanged;

  const CustomerRegistrationPage({
    super.key,
    required this.repository,
    required this.canSetFinancialTerms,
    required this.onBusyChanged,
  });

  @override
  State<CustomerRegistrationPage> createState() =>
      _CustomerRegistrationPageState();
}

class _CustomerRegistrationPageState extends State<CustomerRegistrationPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _address = TextEditingController();
  final _morning = TextEditingController(text: '0');
  final _evening = TextEditingController(text: '0');
  final _date = TextEditingController();
  final _maps = TextEditingController();
  final _notes = TextEditingController();
  final _price = TextEditingController();
  final _balance = TextEditingController(text: '0');
  CustomerRegistration? _pending;
  bool _saving = false;
  bool _duplicate = false;
  bool _allowDuplicate = false;
  bool _uncertain = false;
  bool _confirmDiscard = false;
  String? _error;
  String? _customerCode;

  List<TextEditingController> get _controllers => [
    _name,
    _mobile,
    _address,
    _morning,
    _evening,
    _date,
    _maps,
    _notes,
    _price,
    _balance,
  ];

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  String _requestId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  String? _requiredText(String? value, int limit) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Required';
    if (text.length > limit) return 'Maximum $limit characters';
    return null;
  }

  String? _validateMobile(String? value) {
    var number = (value ?? '').replaceAll(RegExp(r'[\s()-]'), '');
    if (RegExp(r'^\d{10}$').hasMatch(number)) {
      number = '+91$number';
    } else if (RegExp(r'^91\d{10}$').hasMatch(number)) {
      number = '+$number';
    }
    return RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(number)
        ? null
        : 'Enter a valid mobile number';
  }

  String? _validateQuantity(String? value) {
    final text = value?.trim() ?? '';
    final number = num.tryParse(text);
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(text) ||
        number == null ||
        number < 0 ||
        number > 1000000 ||
        (number * 4) % 1 != 0) {
      return 'Use 0.25 L increments (0, 0.25, 0.50…)';
    }
    return null;
  }

  String? _validateMoney(String? value, {required bool price}) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final number = num.tryParse(text);
    if (!RegExp(r'^-?\d+(\.\d{1,2})?$').hasMatch(text) ||
        number == null ||
        number.abs() > 9999999999.99 ||
        (price && number <= 0)) {
      return price
          ? 'Enter a positive price (up to 2 decimals)'
          : 'Enter a valid balance (up to 2 decimals)';
    }
    return null;
  }

  String? _validateDate(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final date = DateTime.tryParse(text);
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text) ||
        date == null ||
        date.year < 1 ||
        date.toIso8601String().substring(0, 10) != text) {
      return 'Use a valid date: YYYY-MM-DD';
    }
    return null;
  }

  String? _validateMaps(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final uri = Uri.tryParse(text);
    if (text.length > 2048 ||
        !text.startsWith('https://') ||
        uri == null ||
        uri.host.isEmpty) {
      return 'Enter a valid HTTPS maps link';
    }
    return null;
  }

  String? _optional(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  Future<void> _submit({bool confirmDuplicate = false}) async {
    if (_saving || _customerCode != null) return;
    if (_pending == null) {
      if (!(_form.currentState?.validate() ?? false)) return;
      _pending = CustomerRegistration(
        requestId: _requestId(),
        fullName: _name.text.trim(),
        mobile: _mobile.text.trim(),
        address: _address.text.trim(),
        morningLitres: num.parse(_morning.text.trim()),
        eveningLitres: num.parse(_evening.text.trim()),
        joinedOn: _optional(_date),
        notes: _optional(_notes),
        mapsUrl: _optional(_maps),
        pricePerLitre: widget.canSetFinancialTerms
            ? num.tryParse(_price.text.trim())
            : null,
        openingBalance: widget.canSetFinancialTerms
            ? num.tryParse(_balance.text.trim()) ?? 0
            : 0,
      );
    }
    if (confirmDuplicate) _allowDuplicate = true;
    final draft = _pending!;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _duplicate = false;
      _error = null;
      _confirmDiscard = false;
    });
    widget.onBusyChanged(true);

    try {
      final result = await widget.repository.register(
        draft,
        allowDuplicate: _allowDuplicate,
      );
      if (!mounted) return;
      setState(() {
        _duplicate = result.duplicateMobile;
        _uncertain = false;
        if (!_duplicate) {
          _customerCode = result.customerCode;
          _pending = null;
          for (final controller in _controllers) {
            controller.clear();
          }
        }
      });
    } on CustomerRegistrationFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        if (error.rejected && !_uncertain) {
          _pending = null;
          _allowDuplicate = false;
        } else {
          _uncertain = true;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _uncertain = true;
        _error = 'Registration could not be confirmed. Retry the same request.';
      });
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        widget.onBusyChanged(_pending != null);
      }
    }
  }

  void _editDuplicate() {
    setState(() {
      _pending = null;
      _duplicate = false;
      _allowDuplicate = false;
      _error = null;
    });
    widget.onBusyChanged(false);
  }

  void _reset() {
    setState(() {
      for (final controller in _controllers) {
        controller.clear();
      }
      _morning.text = '0';
      _evening.text = '0';
      _balance.text = '0';
      _pending = null;
      _duplicate = false;
      _allowDuplicate = false;
      _uncertain = false;
      _confirmDiscard = false;
      _error = null;
      _customerCode = null;
    });
    widget.onBusyChanged(false);
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    required Key key,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    int lines = 1,
    String? helper,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        key: key,
        controller: controller,
        enabled: _pending == null && !_saving,
        keyboardType: keyboardType,
        maxLines: lines,
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          helperMaxLines: 2,
          border: const OutlineInputBorder(),
        ),
        validator: validator,
      ),
    );
  }

  Widget _section(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 14),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.w700),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_customerCode != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                Icons.check_circle_outline,
                size: 72,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'Customer registered',
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                _customerCode!,
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _reset,
                child: const Text('Register another customer'),
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Register customer',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Customer ID and initial history are created automatically.',
            ),
            _section(context, 'Customer details'),
            _field(
              _name,
              'Full name',
              key: const Key('customerName'),
              validator: (v) => _requiredText(v, 120),
            ),
            _field(
              _mobile,
              'Mobile number',
              key: const Key('customerMobile'),
              keyboardType: TextInputType.phone,
              validator: _validateMobile,
            ),
            _field(
              _address,
              'Delivery address',
              key: const Key('customerAddress'),
              lines: 3,
              validator: (v) => _requiredText(v, 1000),
            ),
            _field(
              _date,
              'Joining date (YYYY-MM-DD)',
              key: const Key('customerDate'),
              helper: 'Leave blank to use today (India time).',
              validator: _validateDate,
            ),
            _field(
              _maps,
              'Google Maps link (optional)',
              key: const Key('customerMaps'),
              keyboardType: TextInputType.url,
              validator: _validateMaps,
            ),
            _field(
              _notes,
              'Notes (optional)',
              key: const Key('customerNotes'),
              lines: 2,
              validator: (v) => (v?.trim().length ?? 0) > 2000
                  ? 'Maximum 2000 characters'
                  : null,
            ),
            _section(context, 'Daily milk quantities'),
            _field(
              _morning,
              'Morning quantity (litres)',
              key: const Key('customerMorning'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: _validateQuantity,
            ),
            _field(
              _evening,
              'Evening quantity (litres)',
              key: const Key('customerEvening'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: _validateQuantity,
            ),
            const Text(
              'Use 0 for a shift with no delivery. Quantities must increase by 0.25 L.',
            ),
            _section(context, 'Pricing and opening balance'),
            if (widget.canSetFinancialTerms) ...[
              _field(
                _price,
                'Custom price per litre (₹)',
                key: const Key('customerPrice'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                helper: 'Leave blank to use the business default.',
                validator: (v) => _validateMoney(v, price: true),
              ),
              _field(
                _balance,
                'Opening balance (₹)',
                key: const Key('customerBalance'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                helper: 'Positive = amount owed; negative = advance.',
                validator: (v) => _validateMoney(v, price: false),
              ),
            ] else
              const Text(
                'Business default price and zero opening balance will be used.',
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 16),
            if (_saving) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 12),
              const Text('Saving customer…', textAlign: TextAlign.center),
            ] else if (_duplicate) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'This mobile number is already registered. Continue only if the number is intentionally shared.',
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        key: const Key('customerConfirmDuplicate'),
                        onPressed: () => _submit(confirmDuplicate: true),
                        child: const Text('Register anyway'),
                      ),
                      OutlinedButton(
                        onPressed: _editDuplicate,
                        child: const Text('Edit details'),
                      ),
                    ],
                  ),
                ),
              ),
            ] else if (_pending != null) ...[
              FilledButton(
                key: const Key('customerRetry'),
                onPressed: _submit,
                child: const Text('Retry same registration'),
              ),
              if (_confirmDiscard) ...[
                const Text(
                  'The previous request may already have saved this customer. Check existing customer records before submitting a new registration.',
                ),
                OutlinedButton(
                  onPressed: _reset,
                  child: const Text('Discard pending request'),
                ),
              ] else
                OutlinedButton(
                  onPressed: () => setState(() => _confirmDiscard = true),
                  child: const Text('Unable to retry?'),
                ),
            ] else
              FilledButton.icon(
                key: const Key('customerSave'),
                onPressed: _submit,
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('Register customer'),
              ),
          ],
        ),
      ),
    );
  }
}
