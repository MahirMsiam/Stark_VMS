import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/driver_repository.dart';
import '../models/dates.dart';
import '../models/driver.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/error_banner.dart';
import '../widgets/form_section.dart';
import '../widgets/page_header.dart';
import '../widgets/responsive_grid.dart';

/// One screen for both Register (driver == null) and Edit (driver given).
/// The rules here mirror the backend's (vms-backend DriverRequest); the backend still has the last word.
class DriverFormScreen extends StatefulWidget {
  const DriverFormScreen({super.key, required this.drivers, this.driver});

  final DriverRepository drivers;
  final Driver? driver;

  @override
  State<DriverFormScreen> createState() => _DriverFormScreenState();
}

class _DriverFormScreenState extends State<DriverFormScreen> {
  static final _phonePattern = RegExp(r'^\+?[0-9]{7,15}$');
  static final _licencePattern = RegExp(r'^[A-Z0-9/-]{5,30}$');

  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.driver?.fullName);
  late final _phone = TextEditingController(text: widget.driver?.phone);
  late final _licence = TextEditingController(text: widget.driver?.licenceNumber);
  late final _address = TextEditingController(text: widget.driver?.address);
  late final _expiryText =
      TextEditingController(text: widget.driver == null ? '' : formatDate(widget.driver!.licenceExpiry));
  late DateTime? _expiry = widget.driver?.licenceExpiry;
  late DriverStatus _status = widget.driver?.status ?? DriverStatus.active;

  /// Errors stay hidden until the first save attempt, then update as the user types.
  bool _submitted = false;
  bool _dirty = false;
  bool _saving = false;

  /// Messages from the backend per API field name; a field's message clears as soon as the user edits it.
  final Map<String, String> _serverErrors = {};

  bool get _isEdit => widget.driver != null;

  @override
  void dispose() {
    for (final c in [_name, _phone, _licence, _address, _expiryText]) {
      c.dispose();
    }
    super.dispose();
  }

  void _clearServerError(String field) {
    if (_serverErrors.containsKey(field)) setState(() => _serverErrors.remove(field));
  }

  // ---------- Normalizing and validation (same rules as the backend) ----------

  static String _normalizePhone(String raw) => raw.trim().replaceAll(RegExp(r'[\s-]'), '');
  static String _normalizeLicence(String raw) => raw.replaceAll(RegExp(r'\s+'), '').toUpperCase();

  String? _validateName(String? v) {
    final value = (v ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (value.isEmpty) return 'Enter the full name';
    if (value.length < 2 || value.length > 100) return 'Full name must be 2-100 characters';
    return _serverErrors['fullName'];
  }

  String? _validatePhone(String? v) {
    final value = _normalizePhone(v ?? '');
    if (value.isEmpty) return 'Enter the phone number';
    if (!_phonePattern.hasMatch(value)) return 'Phone must be 7-15 digits, optionally starting with +';
    return _serverErrors['phone'];
  }

  String? _validateLicence(String? v) {
    final value = _normalizeLicence(v ?? '');
    if (value.isEmpty) return 'Enter the licence number';
    if (!_licencePattern.hasMatch(value)) return 'Licence number must be 5-30 letters, digits, / or -';
    return _serverErrors['licenceNumber'];
  }

  String? _validateExpiry(String? _) {
    final expiry = _expiry;
    if (expiry == null) return 'Choose the licence expiry date';
    if (expiry.year < 2000 || expiry.year > 2100) return 'Licence expiry year must be between 2000 and 2100';
    return _serverErrors['licenceExpiry'];
  }

  String? _validateAddress(String? v) =>
      (v ?? '').trim().length > 200 ? 'Address must be 200 characters or fewer' : _serverErrors['address'];

  // ---------- Actions ----------

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiry ?? DateTime(now.year + 1, now.month, now.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      helpText: 'Licence expiry date',
    );
    if (picked == null) return;
    setState(() {
      _expiry = picked;
      _expiryText.text = formatDate(picked);
      _dirty = true;
      _serverErrors.remove('licenceExpiry');
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) {
      setState(() => _submitted = true);
      return;
    }
    final address = _address.text.trim();
    final driver = Driver(
      id: widget.driver?.id,
      fullName: _name.text.trim().replaceAll(RegExp(r'\s+'), ' '),
      phone: _normalizePhone(_phone.text),
      licenceNumber: _normalizeLicence(_licence.text),
      licenceExpiry: _expiry!,
      status: _status,
      address: address.isEmpty ? null : address,
      version: widget.driver?.version,
    );
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await (_isEdit ? widget.drivers.update(driver) : widget.drivers.create(driver));
    } on DuplicateLicenceException catch (e) {
      _showServerErrors({'licenceNumber': e.message});
      return;
    } on StaleDriverException catch (e) {
      // Someone else saved first. Keep what was typed so nothing is lost.
      setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return;
    } on DriverValidationException catch (e) {
      _showServerErrors(e.fieldErrors);
      final unshown = e.fieldErrors.keys.where((k) => !_formFields.contains(k));
      if (unshown.isNotEmpty) messenger.showSnackBar(SnackBar(content: Text(e.fieldErrors[unshown.first]!)));
      return;
    } catch (e) {
      setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text('Could not save the driver. ${userMessage(e)}')));
      return;
    }
    messenger.showSnackBar(SnackBar(content: Text('${driver.fullName} ${_isEdit ? 'updated' : 'registered'}')));
    if (mounted) _goBack();
  }

  static const _formFields = {'fullName', 'phone', 'licenceNumber', 'licenceExpiry', 'status', 'address'};

  void _showServerErrors(Map<String, String> errors) {
    setState(() {
      _saving = false;
      _submitted = true;
      _serverErrors
        ..clear()
        ..addAll(errors);
    });
    _formKey.currentState!.validate();
  }

  Future<void> _cancel() async {
    if (!_dirty) return _goBack();
    final discard = await confirmDestructive(
      context,
      title: 'Discard changes?',
      message: 'The details you entered will not be saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
    );
    if (discard && mounted) _goBack();
  }

  /// Editing comes from the driver's page and returns there; registering returns to the list.
  void _goBack() => Navigator.pushReplacementNamed(
      context, _isEdit ? AppRoutes.driver(widget.driver!.id!) : AppRoutes.drivers);

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    return AppShell(
      selectedIndex: 2,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _cancel,
                icon: const Icon(Icons.arrow_back, size: 18),
                label: Text(_isEdit ? 'Back to ${widget.driver!.fullName}' : 'Back to drivers'),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            PageHeader(
              title: _isEdit ? 'Edit Driver' : 'Register Driver',
              subtitle: _isEdit
                  ? 'Update the details for ${widget.driver!.fullName}'
                  : 'Add a driver and their licence. All fields except the address are required.',
            ),
            Card(
              child: Form(
                key: _formKey,
                autovalidateMode:
                    _submitted ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled,
                onChanged: () => _dirty = true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_submitted)
                      const Padding(
                        key: ValueKey('form-error-banner'),
                        padding: EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, 0),
                        child: ErrorBanner(message: 'Some details need attention. Check the highlighted fields below.'),
                      ),
                    _section(
                      title: 'Person',
                      description: 'Who the driver is and how to reach them.',
                      child: ResponsiveGrid(minItemWidth: 260, children: [_nameField(), _phoneField()]),
                    ),
                    const Divider(),
                    _section(
                      title: 'Licence',
                      description: 'Expired licences cannot be assigned to a vehicle.',
                      child: ResponsiveGrid(minItemWidth: 260, children: [_licenceField(), _expiryField()]),
                    ),
                    const Divider(),
                    _section(
                      title: 'Status and address',
                      description: 'Inactive drivers cannot be assigned. The address is optional.',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [_statusPicker(), const SizedBox(height: AppSpacing.md), _addressField()],
                      ),
                    ),
                    const Divider(),
                    _actions(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section({required String title, required String description, required Widget child}) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: FormSection(title: title, description: description, child: child),
      );

  Widget _nameField() => TextFormField(
        controller: _name,
        decoration: const InputDecoration(labelText: 'Full name', hintText: 'e.g. Rahim Uddin'),
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        onChanged: (_) => _clearServerError('fullName'),
        validator: _validateName,
      );

  Widget _phoneField() => TextFormField(
        controller: _phone,
        decoration: const InputDecoration(labelText: 'Phone', hintText: 'e.g. +880 1711-123456'),
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.next,
        onChanged: (_) => _clearServerError('phone'),
        validator: _validatePhone,
      );

  Widget _licenceField() => TextFormField(
        controller: _licence,
        decoration: const InputDecoration(labelText: 'Licence number', helperText: 'As printed on the licence'),
        textCapitalization: TextCapitalization.characters,
        textInputAction: TextInputAction.next,
        onChanged: (_) => _clearServerError('licenceNumber'),
        validator: _validateLicence,
      );

  /// Read-only text with a calendar button: the date is always chosen from the picker, never mistyped.
  Widget _expiryField() => TextFormField(
        controller: _expiryText,
        readOnly: true,
        onTap: _pickExpiry,
        decoration: InputDecoration(
          labelText: 'Licence expiry',
          helperText: 'The last day the licence is valid',
          suffixIcon: IconButton(
            tooltip: 'Choose licence expiry date',
            icon: const Icon(Icons.calendar_today_outlined),
            onPressed: _pickExpiry,
          ),
        ),
        validator: _validateExpiry,
      );

  Widget _addressField() => TextFormField(
        controller: _address,
        decoration: const InputDecoration(labelText: 'Address'),
        maxLines: 2,
        onChanged: (_) => _clearServerError('address'),
        validator: _validateAddress,
      );

  Widget _statusPicker() => Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          for (final s in DriverStatus.values)
            ChoiceChip(
              label: Text(s.label),
              selected: _status == s,
              showCheckmark: false,
              onSelected: (_) => setState(() {
                _status = s;
                _dirty = true;
              }),
            ),
        ],
      );

  Widget _actions() => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Wrap(
          alignment: WrapAlignment.end,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            OutlinedButton(onPressed: _cancel, child: const Text('Cancel')),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: Icon(_isEdit ? Icons.check : Icons.add),
              label: Text(_saving
                  ? 'Saving…'
                  : _isEdit
                      ? 'Save changes'
                      : 'Register driver'),
            ),
          ],
        ),
      );
}
