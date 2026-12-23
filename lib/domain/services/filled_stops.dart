import '../../core/validators/app_validators.dart';
import '../entities/fuel_entry.dart';

/// Aracın hangi kilometrede hangi yakıtı aldığı (spec 24 §6). LPG'li araçta
/// aynı durakta iki yakıt alınabilir; türü yazılmamış kayıt her türle çakışır.
class FilledStops {
  FilledStops(Iterable<FuelEntry> entries, {String? excludeEntryId}) {
    for (final FuelEntry e in entries) {
      if (e.id != excludeEntryId) add(e.odometerKm, e.fuelSubType);
    }
  }

  final Map<int, List<String?>> _fuels = <int, List<String?>>{};

  void add(int km, String? fuel) =>
      _fuels.putIfAbsent(km, () => <String?>[]).add(fuel);

  static bool sameFuel(String? a, String? b) =>
      a == null || b == null || a == b;

  bool has(int km, String? fuel) =>
      (_fuels[km] ?? const <String?>[]).any((String? f) => sameFuel(f, fuel));

  SameStop at(int? km, String? fuel) {
    final List<String?>? fuels = _fuels[km];
    if (fuels == null || fuel == null) return SameStop.none;
    if (fuels.contains(fuel)) return SameStop.sameFuel;
    return has(km!, fuel) ? SameStop.none : SameStop.otherFuel;
  }
}
