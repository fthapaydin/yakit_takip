import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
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

    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: <Widget>[
        _Rule(tr('8+ karakter'), check.hasMinLength && check.hasMaxLength),
        _Rule(
          tr('Büyük ve küçük harf'),
          check.hasUppercase && check.hasLowercase,
        ),
        _Rule(tr('Rakam ve sembol'), check.hasDigit && check.hasSpecialChar),
        // Yalnızca ihlal edilince görünür; baştan yazmaya gerek yok
        if (password.isNotEmpty && !check.isNotWeakPattern)
          _Rule(tr('Tahmini kolay'), false, failed: true),
      ],
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule(this.label, this.passed, {this.failed = false});

  final String label;
  final bool passed;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final KontakTokens t = KontakTokens.of(context);
    final Color color = failed
        ? t.danger
        : passed
        ? t.positive
        : t.subInk;
    return Semantics(
      label: '$label, ${passed ? 'tamam' : 'eksik'}',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            failed
                ? Icons.close
                : passed
                ? Icons.check
                : Icons.remove,
            size: 15,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 13, color: color)),
        ],
      ),
    );
  }
}
