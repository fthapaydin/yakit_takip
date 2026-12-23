/// Kayıttaki fotoğrafın yeri. Telefonda dosya yoludur; web'de seçilen fotoğraf
/// kaydedilene kadar bellekte, sunucuya kaydedilen ise sunucudadır.
abstract final class PhotoRef {
  static const String _server = 'server:';

  static String fuelEntry(String id) => '$_server/fuel-entries/$id/image';
  static String expense(String id) => '$_server/expenses/$id/image';

  /// Fotoğrafın sunucudaki uç noktası; sunucuda değilse null.
  static String? serverPath(String ref) =>
      ref.startsWith(_server) ? ref.substring(_server.length) : null;
}
