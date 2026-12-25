/// Google'ın puan penceresi ne zaman istenir (spec 25 §3). Bir kez, kullanıcı
/// uygulamayı gerçekten kullandıktan sonra.
abstract final class ReviewPrompt {
  static const int minFills = 5;
  static const int minDays = 7;

  static bool due({
    required int fills,
    required DateTime startedAt,
    required bool askedBefore,
    required DateTime now,
  }) =>
      !askedBefore &&
      fills >= minFills &&
      now.difference(startedAt).inDays >= minDays;
}
