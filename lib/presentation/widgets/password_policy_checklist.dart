import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/validators/app_validators.dart';

class PasswordPolicyChecklist extends StatelessWidget {
  const PasswordPolicyChecklist({
    super.key,
    required this.password,
    this.email,
  });

  final String password;
  final String? email;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final PasswordCheckResult check = AppValidators.evaluatePassword(
      password,
      email: email,
    );

    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: t.muted,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Şifre Güvenlik Kuralları',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: t.subInk,
            ),
          ),
          const SizedBox(height: 6),
          _RuleRow(
            label: 'En az 8 karakter',
            passed: check.hasMinLength && check.hasMaxLength,
          ),
          _RuleRow(
            label: 'Büyük ve küçük harf (A-Z, a-z)',
            passed: check.hasUppercase && check.hasLowercase,
          ),
          _RuleRow(
            label: 'Rakam (0-9) ve özel karakter (!@#\$ vb.)',
            passed: check.hasDigit && check.hasSpecialChar,
          ),
          _RuleRow(
            label: 'E-posta veya ardışık sayı içermemeli',
            passed: password.isNotEmpty && check.isNotWeakPattern,
          ),
        ],
      ),
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({required this.label, required this.passed});

  final String label;
  final bool passed;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final Color color = passed ? t.positive : t.subInk;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: <Widget>[
          Icon(
            passed ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            size: 14.5,
            color: color,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: color,
                fontWeight: passed ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
