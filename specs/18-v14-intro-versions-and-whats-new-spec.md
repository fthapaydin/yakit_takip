# 18 — V14 Tanıtım, Sürüm Kontrolü ve Yenilikler

## 1. Açılış sırası

Yükleme ekranından sonra ilk uyan ekran gelir:

1. **Güncelleme gerekli:** Yüklü sürüm, sunucunun bildirdiği en düşük sürümden eskiyse. Geçilemez.
2. **Tanıtım:** Bu telefonda daha önce hiç açılmamış ve oturum yoksa.
3. **Yenilikler:** Uygulama güncellendikten sonraki ilk açılışta, bir kez.
4. Karşılama veya ana sayfa.

En son görülen sürüm `last_seen_version` anahtarında saklanır. Kayıt yok ama oturum açıksa kullanıcı bu özellikten önceki sürümden geliyordur: tanıtım değil yenilikler gösterilir. Kayıt okunamazsa hiçbiri gösterilmez.

## 2. Tanıtım

Dört sayfa: fiş okuma, tüketim, hatırlatıcılar, filo ve rapor. Resimler uygulamanın kendi parçalarıyla çizilir ve "ÖRNEK" diye işaretlidir. Üstteki kontak anahtarı sayfalar ilerledikçe "kapalı"dan "kontak"a döner. "Geç" her sayfada, dil seçimi her sayfada görünür. Garaj'dan yeniden açılabilir.

## 3. Yenilikler

Notlar `lib/domain/services/release_notes.dart` dosyasındadır, en yeni sürüm en üsttedir. Birkaç sürüm atlayan kullanıcı aradakilerin hepsini görür. Garaj'dan her zaman açılır.

**Yeni sürüm çıkarırken:** `pubspec.yaml` içindeki `version` artırılır ve `release_notes.dart` dosyasının başına not eklenir. İkisi uyuşmazsa `test/domain/v14_versions_test.dart` kalır.

## 4. Sürüm kontrolü

1. Açılışta bir kez, arka planda sorulur; açılışı bekletmez. Yanıt gelmezse veya bozuksa uygulama normal çalışır.
2. Adres: `--dart-define=VERSION_CHECK_URL=https://…`; yoksa sunucu modunda `API_BASE_URL/app-version`; o da yoksa kontrol kapalıdır ve ağa çıkılmaz. Yalnızca https (geliştirmede yerel adres) kabul edilir.
3. Yanıt: `{"latest": "1.2.0", "minimum": "1.1.0"}`. Sunucu bunu `APP_LATEST_VERSION` ve `APP_MIN_VERSION` ayarlarından üretir. Kullanıcıya veya cihaza ait bilgi gönderilmez.
4. `minimum` altındaki sürüm kilitlenir. `latest` altındaki sürümde ana sayfanın üstünde bir satır çıkar; "Sonra" denirse o sürüm için bir daha çıkmaz, Garaj'da görünmeye devam eder.
5. Mağaza bağlantısı uygulamanın içindedir, sunucudan alınmaz (ele geçirilmiş sunucu kullanıcıyı başka yere yönlendiremez). iOS için `--dart-define=APP_STORE_ID=…` gerekir.

## 5. Dil düzeltmeleri

1. İlk açılışta telefonun dil listesindeki ilk desteklenen dil alınır (Almanca, Türkçe → Türkçe). Hiçbiri yoksa İngilizce.
2. Kullanıcı seçim yapmadıysa telefonun dili değişince uygulama da değişir.
3. Sunucunun sayı veya alan adı içeren iletileri de çevrilir (`trServer`). `test/core/l10n_test.dart` sunucu kaynağındaki her iletinin karşılığını denetler.
