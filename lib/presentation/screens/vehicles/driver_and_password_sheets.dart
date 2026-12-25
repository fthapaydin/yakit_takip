import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_input_formatters.dart';
import '../../../core/validators/input_limits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/validators/app_validators.dart';
import '../../../domain/entities/app_user.dart';
import '../../providers/auth_provider.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/password_policy_checklist.dart';

Future<void> showDriverFormSheet(BuildContext context) =>
    showKontakSheet<void>(context, (_) => const _DriverFormSheet());

/// Şifre değişirse true döner.
Future<bool> showChangePasswordSheet(
  BuildContext context, {
  required String email,
}) async =>
    await showKontakSheet<bool>(
      context,
      (_) => _ChangePasswordSheet(email: email),
    ) ??
    false;

/// Hesap silinince kök ekran karşılama sayfasına döner ve pencere kapanır.
Future<void> showDeleteAccountSheet(BuildContext context) =>
    showKontakSheet<void>(context, (_) => const _DeleteAccountSheet());

class _DriverFormSheet extends ConsumerStatefulWidget {
  const _DriverFormSheet();

  @override
  ConsumerState<_DriverFormSheet> createState() => _DriverFormSheetState();
}

class _DriverFormSheetState extends ConsumerState<_DriverFormSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _note = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(fleetControllerProvider.notifier)
          .addDriver(
            fullName: _name.text,
            phone: _phone.text,
            note: _note.text,
          );
      if (mounted) Navigator.of(context).pop();
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = tr('Kaydedilemedi, tekrar deneyin.'));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _formKey,
    child: SheetBody(
      title: tr('Sürücü ekle'),
      error: _error,
      submitLabel: tr('Kaydet'),
      busy: _saving,
      onSubmit: _save,
      children: <Widget>[
        TextFormField(
          controller: _name,
          inputFormatters: limitTo(InputLimits.personName),
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.words,
          validator: (String? v) =>
              (v == null || v.trim().length < 2) ? tr('Ad girin.') : null,
          decoration: InputDecoration(labelText: tr('Ad soyad')),
        ),
        TextFormField(
          controller: _phone,
          inputFormatters: limitTo(InputLimits.phone),
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(labelText: tr('Telefon')),
        ),
        TextFormField(
          controller: _note,
          inputFormatters: limitTo(InputLimits.driverNote),
          decoration: InputDecoration(labelText: tr('Not')),
        ),
      ],
    ),
  );
}

class _ChangePasswordSheet extends ConsumerStatefulWidget {
  const _ChangePasswordSheet({required this.email});

  final String email;

  @override
  ConsumerState<_ChangePasswordSheet> createState() =>
      _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends ConsumerState<_ChangePasswordSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _current = TextEditingController();
  final TextEditingController _next = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final bool ok = await ref
        .read(authControllerProvider.notifier)
        .changePassword(
          currentPassword: _current.text,
          newPassword: _next.text,
        );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _error =
          ref.read(authControllerProvider).errorMessage ??
          tr('Şifre değiştirilemedi.');
    });
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _formKey,
    child: SheetBody(
      title: tr('Şifre değiştir'),
      error: _error,
      submitLabel: tr('Değiştir'),
      busy: _saving,
      onSubmit: _save,
      children: <Widget>[
        TextFormField(
          controller: _current,
          inputFormatters: limitTo(InputLimits.password),
          obscureText: true,
          textInputAction: TextInputAction.next,
          validator: (String? v) =>
              (v == null || v.isEmpty) ? tr('Mevcut şifreyi girin.') : null,
          decoration: InputDecoration(labelText: tr('Mevcut şifre')),
        ),
        TextFormField(
          controller: _next,
          inputFormatters: limitTo(InputLimits.password),
          obscureText: true,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
          validator: (String? v) =>
              AppValidators.validatePassword(v, email: widget.email),
          decoration: InputDecoration(labelText: tr('Yeni şifre')),
        ),
        PasswordPolicyChecklist(password: _next.text, email: widget.email),
        TextFormField(
          controller: _confirm,
          inputFormatters: limitTo(InputLimits.password),
          obscureText: true,
          validator: (String? v) =>
              AppValidators.validatePasswordConfirmation(v, _next.text),
          decoration: InputDecoration(labelText: tr('Yeni şifre (tekrar)')),
        ),
      ],
    ),
  );
}

class _DeleteAccountSheet extends ConsumerStatefulWidget {
  const _DeleteAccountSheet();

  @override
  ConsumerState<_DeleteAccountSheet> createState() =>
      _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends ConsumerState<_DeleteAccountSheet> {
  final TextEditingController _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  /// Hesapsız kullanıcının şifresi yoktur.
  bool get _guest => ref.read(authControllerProvider).user?.isGuest ?? false;

  Future<void> _delete() async {
    final bool guest = _guest;
    if (!guest && _password.text.isEmpty) {
      setState(() => _error = tr('Şifre girin.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final String? error = await ref
        .read(authControllerProvider.notifier)
        .deleteAccount(_password.text);
    if (error == null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            guest ? tr('Kayıtlarınız silindi.') : tr('Hesabınız silindi.'),
          ),
        ),
      );
    } else if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => SheetBody(
    title: _guest ? tr('Kayıtlar silinsin mi?') : tr('Hesap silinsin mi?'),
    error: _error,
    submitLabel: _guest ? tr('Kayıtlarımı sil') : tr('Hesabı sil'),
    destructive: true,
    busy: _busy,
    onSubmit: _delete,
    children: <Widget>[
      Text(
        tr(
          'Araçlarınız, bütün kayıtlar ve fotoğraflar da silinir. '
          'Geri alınamaz.',
        ),
      ),
      if (!_guest)
        TextField(
          controller: _password,
          inputFormatters: limitTo(InputLimits.password),
          obscureText: true,
          onSubmitted: (_) => _delete(),
          decoration: InputDecoration(labelText: tr('Şifre')),
        ),
    ],
  );
}
