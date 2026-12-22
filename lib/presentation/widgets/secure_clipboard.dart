import 'dart:async';

import 'package:flutter/services.dart';

/// Kurtarma anahtarı gibi sırları panoya kısa süreli kopyalar: süre sonunda
/// pano hâlâ aynı değeri tutuyorsa temizlenir (klavye uygulamaları ve bulut
/// pano senkronu sırrı uzun süre okuyamasın).
Future<void> copySensitiveToClipboard(
  String secret, {
  Duration clearAfter = const Duration(seconds: 60),
}) async {
  await Clipboard.setData(ClipboardData(text: secret));
  unawaited(
    Future<void>.delayed(clearAfter, () async {
      try {
        final ClipboardData? current = await Clipboard.getData(
          Clipboard.kTextPlain,
        );
        if (current?.text == secret) {
          await Clipboard.setData(const ClipboardData(text: ''));
        }
      } catch (_) {
        // Pano erişilemezse sessizce geç
      }
    }),
  );
}
