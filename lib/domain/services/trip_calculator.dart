import '../../core/formatters/tr_formatters.dart';
import '../../core/l10n/l10n.dart';

enum TripMode { trip, range, fill, hike, job }

/// Hesaplayıcının formülleri; web ve telefon aynısını kullanır.
class TripCalculator {
  const TripCalculator({
    this.consumption = 0,
    this.price = 0,
    this.tank = 0,
    this.tankPercent = 0,
    this.distanceKm = 0,
    this.passengers = 1,
    this.budget = 0,
    this.hike = 0,
    this.startKm = 0,
    this.endKm = 0,
    this.revenue = 0,
    this.extra = 0,
    this.unit = 'L',
  });

  final double consumption;
  final double price;
  final double tank;

  /// Depoda kalan yakıt, yüzde.
  final double tankPercent;
  final int distanceKm;
  final int passengers;
  final double budget;
  final double hike;
  final int startKm;
  final int endKm;
  final double revenue;
  final double extra;
  final String unit;

  /// (büyük değer, açıklama); girdi eksikse null.
  (String, String)? result(TripMode mode) {
    String qty(double v) => TrFormatters.liters(v, unit: unit);
    final double missing = tank * (100 - tankPercent) / 100;
    switch (mode) {
      case TripMode.trip:
        final double l = distanceKm * consumption / 100;
        final double cost = l * price;
        if (cost <= 0) return null;
        return (
          TrFormatters.currency(cost),
          passengers > 1
              ? tr('{0}, kişi başı {1}', <Object?>[
                  qty(l),
                  TrFormatters.currency(cost / passengers),
                ])
              : qty(l),
        );
      case TripMode.range:
        if (consumption <= 0 || price <= 0 || budget <= 0) return null;
        final double l = budget / price;
        return (TrFormatters.km((l / consumption * 100).round()), qty(l));
      case TripMode.fill:
        if (missing <= 0 || price <= 0) return null;
        return (TrFormatters.currency(missing * price), qty(missing));
      case TripMode.hike:
        if (missing <= 0 || hike <= 0) return null;
        return (
          TrFormatters.currency(missing * hike),
          tr('Zamdan önce {0} alırsanız', <Object?>[qty(missing)]),
        );
      case TripMode.job:
        final int km = endKm - startKm;
        if (km <= 0 || consumption <= 0 || price <= 0) return null;
        final double fuel = km * consumption / 100 * price;
        return (
          TrFormatters.currency(revenue - fuel - extra),
          tr('{0}, yakıt {1}', <Object?>[
            TrFormatters.km(km),
            TrFormatters.currency(fuel),
          ]),
        );
    }
  }
}
