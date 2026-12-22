import 'package:material_ui/material_ui.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/app_user.dart';

/// V7 §3.3 — Tüm kalıcı değişiklik (silme, kaydetme, dışa aktarma) işlemleri
/// bu yardımcıdan geçer: hata sessizce yutulmaz, kullanıcıya SnackBar ile bildirilir.
Future<bool> runGuarded(
  BuildContext context,
  Future<void> Function() action, {
  String? successMessage,
  String? fallbackError,
}) async {
  final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await action();
    if (successMessage != null) {
      messenger?.showSnackBar(SnackBar(content: Text(successMessage)));
    }
    return true;
  } on AppException catch (e) {
    messenger?.showSnackBar(SnackBar(content: Text(e.message)));
  } catch (_) {
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          fallbackError ?? tr('İşlem tamamlanamadı, tekrar deneyin.'),
        ),
      ),
    );
  }
  return false;
}

/// Geri alınamaz işlemler için tek tip onay penceresi (yıkıcı buton kırmızı).
Future<bool> confirmDestructive(
  BuildContext context, {
  required String title,
  required String message,
  String? confirmLabel,
}) async {
  final KontakTokens t = KontakTokens.of(context);
  final bool? ok = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(tr('Vazgeç')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: t.danger,
            foregroundColor: t.onDanger,
            minimumSize: const Size(72, 44),
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel ?? tr('Sil')),
        ),
      ],
    ),
  );
  return ok == true;
}
