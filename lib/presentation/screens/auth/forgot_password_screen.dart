import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_input_formatters.dart';
import '../../../core/validators/input_limits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/validators/app_validators.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/password_policy_checklist.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _recoveryKeyCtrl = TextEditingController();
  final TextEditingController _newPasswordCtrl = TextEditingController();
  final TextEditingController _confirmCtrl = TextEditingController();

  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _recoveryKeyCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final String? nextKey = await ref
        .read(authControllerProvider.notifier)
        .resetPassword(
          email: _emailCtrl.text,
          recoveryKey: _recoveryKeyCtrl.text,
          newPassword: _newPasswordCtrl.text,
        );

    if (!mounted || nextKey == null) return;
    // Eski anahtar artık geçersiz: yenisi kaydedildiği onaylanmadan pencere kapanmaz
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(tr('Yeni kurtarma anahtarı')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              tr(
                'Eskisi artık geçersiz. Bunu bir yere yazın, '
                'bir daha gösterilmez.',
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              nextKey,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('Not ettim')),
          ),
        ],
      ),
    );
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final AuthState authState = ref.watch(authControllerProvider);

    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: Text(tr('Şifre sıfırla'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (authState.errorMessage != null) ...<Widget>[
                NoticeBar(authState.errorMessage!),
                const SizedBox(height: 14),
              ],
              TextFormField(
                controller: _emailCtrl,
                inputFormatters: limitTo(InputLimits.email),
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                onChanged: (_) => setState(() {}),
                validator: AppValidators.validateEmail,
                decoration: InputDecoration(labelText: tr('E-posta')),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _recoveryKeyCtrl,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.next,
                validator: (String? v) =>
                    (v ?? '').replaceAll(RegExp(r'[-\s]'), '').length < 10
                    ? tr('12 haneli kurtarma anahtarını girin.')
                    : null,
                decoration: InputDecoration(
                  labelText: tr('Kurtarma anahtarı'),
                  hintText: 'XXXX-XXXX-XXXX',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _newPasswordCtrl,
                inputFormatters: limitTo(InputLimits.password),
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                validator: (String? v) =>
                    AppValidators.validatePassword(v, email: _emailCtrl.text),
                decoration: InputDecoration(
                  labelText: tr('Yeni şifre'),
                  suffixIcon: ObscureToggle(
                    obscured: _obscurePassword,
                    onChanged: (bool v) => setState(() => _obscurePassword = v),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              PasswordPolicyChecklist(
                password: _newPasswordCtrl.text,
                email: _emailCtrl.text,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _confirmCtrl,
                inputFormatters: limitTo(InputLimits.password),
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                validator: (String? v) =>
                    AppValidators.validatePasswordConfirmation(
                      v,
                      _newPasswordCtrl.text,
                    ),
                decoration: InputDecoration(
                  labelText: tr('Yeni şifre (tekrar)'),
                ),
              ),
              const SizedBox(height: 20),
              BusyButton(
                label: tr('Şifreyi değiştir'),
                busy: authState.isSubmitting,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
