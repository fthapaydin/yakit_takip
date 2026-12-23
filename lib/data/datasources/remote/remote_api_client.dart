import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:http/http.dart' as http;

import '../../../core/l10n/l10n.dart';
import '../../../core/validators/record_rules.dart';
import '../../../domain/entities/app_user.dart';

/// Sunucu jetonu reddettiğinde (süresi dolmuş / şifre değişimiyle iptal
/// edilmiş) fırlatılır; uygulama kullanıcıyı giriş ekranına döndürür.
class SessionExpiredException extends AppException {
  SessionExpiredException()
    : super(tr('Oturumunuzun süresi doldu. Lütfen tekrar giriş yapın.'));
}

class RemoteApiClient {
  /// Oturum düştüğünde artar; kök widget dinleyip çıkış yapar.
  static final ValueNotifier<int> sessionExpiredSignal = ValueNotifier<int>(0);

  RemoteApiClient({required this.baseUrl, http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final String baseUrl;
  final http.Client _http;

  Uri _uri(String path, [Map<String, String>? query]) {
    final String cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final Uri parsed = Uri.parse('$cleanBase$path');
    return query == null ? parsed : parsed.replace(queryParameters: query);
  }

  Map<String, String> _headers(String? token) {
    return <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  /// Dosya aktarırken istek sınırına takılan satır atlanmaz, beklenip yeniden
  /// denenir. Giriş denemelerinin sınırı bu yolu kullanmaz.
  Future<Map<String, Object?>> _send(
    Future<http.Response> Function() request,
  ) async {
    for (int attempt = 0; ; attempt++) {
      final http.Response res = await request().timeout(
        const Duration(seconds: 15),
      );
      final int? wait = int.tryParse(res.headers['retry-after'] ?? '');
      if (res.statusCode != 429 || wait == null || attempt == 2) {
        return _decodeOrThrow(res);
      }
      await Future<void>.delayed(Duration(seconds: wait.clamp(1, 60)));
    }
  }

  Future<Map<String, Object?>> getJson(
    String path, {
    String? token,
    Map<String, String>? query,
  }) {
    return _send(() => _http.get(_uri(path, query), headers: _headers(token)));
  }

  Future<Map<String, Object?>> postJson(
    String path, {
    required Map<String, Object?> body,
    String? token,
  }) {
    return _send(
      () => _http.post(
        _uri(path),
        headers: _headers(token),
        body: jsonEncode(body),
      ),
    );
  }

  Future<Map<String, Object?>> putJson(
    String path, {
    required Map<String, Object?> body,
    String? token,
  }) {
    return _send(
      () => _http.put(
        _uri(path),
        headers: _headers(token),
        body: jsonEncode(body),
      ),
    );
  }

  Future<Map<String, Object?>> deleteJson(
    String path, {
    String? token,
    Map<String, Object?>? body,
  }) {
    return _send(
      () => _http.delete(
        _uri(path),
        headers: _headers(token),
        body: body == null ? null : jsonEncode(body),
      ),
    );
  }

  Map<String, Object?> _decodeOrThrow(http.Response res) {
    Map<String, Object?> payload = <String, Object?>{};
    if (res.body.isNotEmpty) {
      try {
        final Object? decoded = jsonDecode(res.body);
        if (decoded is Map<String, Object?>) {
          payload = decoded;
        }
      } on FormatException {
        // Vekil sunucu HTML hata sayfası vb. döndürdü
        if (res.statusCode >= 200 && res.statusCode < 300) {
          throw AppException(tr('Sunucudan beklenmeyen yanıt alındı.'));
        }
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return payload;
    }
    if (res.statusCode == 401 && payload['code'] == 'session_expired') {
      sessionExpiredSignal.value++;
      throw SessionExpiredException();
    }
    final String err = switch (payload['error']) {
      // Sunucu Türkçe yazar; bilinen iletiler çevrilir
      final String message => trServer(message),
      _ => tr('Sunucu isteği başarısız oldu ({0}).', <Object?>[res.statusCode]),
    };
    // Hesap sınırı: içe aktarma satır atlamak yerine durur
    if (res.statusCode == 403) throw RecordLimitException(err);
    throw AppException(err);
  }
}
