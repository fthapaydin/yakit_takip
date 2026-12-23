import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatters/tr_input_formatters.dart';
import '../../../core/validators/input_limits.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/validators/app_validators.dart';
import '../../../domain/entities/app_user.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/password_policy_checklist.dart';
import '../../widgets/wide_layout.dart';
import '../start/privacy_screen.dart';
import 'verify_email_screen.dart';

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  final TextEditingController _confirmCtrl = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final AuthController auth = ref.read(authControllerProvider.notifier);
    final EmailCodeRequired? before = ref
        .read(authControllerProvider)
        .emailCode;
    final String? recoveryKey = await auth.register(
      fullName: _nameCtrl.text,
      email: _emailCtrl.text,
      password: _passwordCtrl.text,
    );

    if (!mounted) return;
    final EmailCodeRequired? pending = ref
        .read(authControllerProvider)
        .emailCode;
    if (pending != null && !identical(pending, before)) {
      await openPage<void>(context, VerifyEmailScreen(pending: pending));
      return;
    }
    if (recoveryKey == null) return;
    Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final AuthState authState = ref.watch(authControllerProvider);

    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: Text(tr('Hesap oluştur'))),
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
                controller: _nameCtrl,
                inputFormatters: limitTo(InputLimits.personName),
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                validator: AppValidators.validateFullName,
                decoration: InputDecoration(labelText: tr('Ad soyad')),
              ),
              const SizedBox(height: 12),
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
                controller: _passwordCtrl,
                inputFormatters: limitTo(InputLimits.password),
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                validator: (String? v) =>
                    AppValidators.validatePassword(v, email: _emailCtrl.text),
                decoration: InputDecoration(
                  labelText: tr('Şifre'),
                  suffixIcon: ObscureToggle(
                    obscured: _obscurePassword,
                    onChanged: (bool v) => setState(() => _obscurePassword = v),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              PasswordPolicyChecklist(
                password: _passwordCtrl.text,
                email: _emailCtrl.text,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _confirmCtrl,
                inputFormatters: limitTo(InputLimits.password),
                obscureText: _obscureConfirm,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                validator: (String? v) =>
                    AppValidators.validatePasswordConfirmation(
                      v,
                      _passwordCtrl.text,
                    ),
                decoration: InputDecoration(
                  labelText: tr('Şifre (tekrar)'),
                  suffixIcon: ObscureToggle(
                    obscured: _obscureConfirm,
                    onChanged: (bool v) => setState(() => _obscureConfirm = v),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              BusyButton(
                label: tr('Hesap oluştur'),
                busy: authState.isSubmitting,
                onPressed: _submit,
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => openPage<void>(context, const PrivacyScreen()),
                child: Text(tr('Gizlilik politikası')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
