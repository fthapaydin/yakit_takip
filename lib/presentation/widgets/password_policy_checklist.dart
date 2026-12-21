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
    final PasswordCheckResult check = AppValidators.evaluatePassword(
      password,
      email: email,
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'Şifre Güvenlik Kuralları',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.inkSecondary,
            ),
          ),
          const SizedBox(height: 8),
          _RuleRow(
            label: 'En az 8 karakter uzunluğunda',
            passed: check.hasMinLength && check.hasMaxLength,
          ),
          _RuleRow(
            label: 'En az 1 büyük harf (A-Z) ve 1 küçük harf (a-z)',
            passed: check.hasUppercase && check.hasLowercase,
          ),
          _RuleRow(
            label: 'En az 1 rakam (0-9)',
            passed: check.hasDigit,
          ),
          _RuleRow(
            label: 'En az 1 özel karakter (!@#\$%&* vb.)',
            passed: check.hasSpecialChar,
          ),
          _RuleRow(
            label: 'E-posta veya ardışık zayıf kalıp içermemeli',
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
    final Color color = passed ? AppColors.positive : AppColors.inkSecondary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        children: <Widget>[
          Icon(
            passed ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            size: 15,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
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
