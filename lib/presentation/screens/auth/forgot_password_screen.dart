import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/validators/app_validators.dart';
import '../../providers/auth_provider.dart';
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
        title: const Text('Yeni Kurtarma Anahtarınız'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Şifreniz güncellendi. Güvenlik için eski kurtarma anahtarınız '
              'iptal edildi. Bu yeni anahtarı güvenli bir yere not ediniz; '
              'bir daha gösterilmeyecek.',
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
            child: const Text('Not Ettim'),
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
    final KontakTokens t = KontakTokens.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Şifre Sıfırla')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (authState.errorMessage != null) ...<Widget>[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: t.dangerBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        authState.errorMessage!,
                        style: TextStyle(
                          color: t.danger,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          TextFormField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            onChanged: (_) => setState(() {}),
                            validator: AppValidators.validateEmail,
                            decoration: const InputDecoration(
                              labelText: 'E-posta',
                              prefixIcon: Icon(Icons.mail_outline, size: 19),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _recoveryKeyCtrl,
                            textCapitalization: TextCapitalization.characters,
                            textInputAction: TextInputAction.next,
                            validator: (String? v) {
                              final String cleaned = (v ?? '')
                                  .replaceAll('-', '')
                                  .replaceAll(' ', '')
                                  .trim();
                              if (cleaned.length < 10) {
                                return '12 haneli kurtarma anahtarını giriniz.';
                              }
                              return null;
                            },
                            decoration: const InputDecoration(
                              labelText: 'Kurtarma Anahtarı',
                              hintText: 'XXXX-XXXX-XXXX',
                              prefixIcon: Icon(Icons.key_outlined, size: 19),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _newPasswordCtrl,
                            obscureText: _obscurePassword,
                            textInputAction: TextInputAction.next,
                            onChanged: (_) => setState(() {}),
                            validator: (String? v) =>
                                AppValidators.validatePassword(
                                  v,
                                  email: _emailCtrl.text,
                                ),
                            decoration: InputDecoration(
                              labelText: 'Yeni Şifre',
                              prefixIcon: const Icon(
                                Icons.lock_reset,
                                size: 19,
                              ),
                              suffixIcon: IconButton(
                                tooltip: _obscurePassword
                                    ? 'Şifreyi göster'
                                    : 'Şifreyi gizle',
                                onPressed: () {
                                  setState(() {
                                    _obscurePassword = !_obscurePassword;
                                  });
                                },
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 19,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          PasswordPolicyChecklist(
                            password: _newPasswordCtrl.text,
                            email: _emailCtrl.text,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _confirmCtrl,
                            obscureText: _obscurePassword,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _submit(),
                            validator: (String? v) =>
                                AppValidators.validatePasswordConfirmation(
                                  v,
                                  _newPasswordCtrl.text,
                                ),
                            decoration: const InputDecoration(
                              labelText: 'Yeni Şifre Tekrar',
                              prefixIcon: Icon(
                                Icons.verified_user_outlined,
                                size: 19,
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          FilledButton(
                            onPressed: authState.isSubmitting ? null : _submit,
                            child: authState.isSubmitting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Şifreyi Güncelle'),
                          ),
                        ],
                      ),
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
}
