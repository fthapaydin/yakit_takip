import '../entities/expense_and_reminder.dart';
import '../entities/fuel_entry.dart';

class ChronologicalNeighbors {
  const ChronologicalNeighbors({this.previous, this.next});

  final FuelEntry? previous;
  final FuelEntry? next;
}

/// İki yakıt alımı arasındaki yapılan kilometre, alınan litre/tutar değişimi,
/// 100 km ortalama tüketim (L/100 km) ve km başına maliyeti (TL/km) hesaplar.
class FuelAnalysisEngine {
  const FuelAnalysisEngine._();

  static List<FuelEntry> sortChronologically(List<FuelEntry> entries) {
    final List<FuelEntry> sorted = List<FuelEntry>.from(entries);
    sorted.sort((FuelEntry a, FuelEntry b) {
      final int cmpTime = a.recordedAt.compareTo(b.recordedAt);
      if (cmpTime != 0) return cmpTime;
      return a.odometerKm.compareTo(b.odometerKm);
    });
    return sorted;
  }

  /// Yeni kayıt girilirken seçilen tarihe göre hemen önceki ve hemen sonraki
  /// kayıtları bulur (canlı KM farkı önizlemesi ve kronolojik doğrulama için).
  static ChronologicalNeighbors findNeighbors(
    List<FuelEntry> entries,
    DateTime targetDate, {
    String? excludeEntryId,
  }) {
    final List<FuelEntry> sorted = sortChronologically(
      entries
          .where((FuelEntry e) => e.id != excludeEntryId)
          .toList(growable: false),
    );

    FuelEntry? prev;
    FuelEntry? next;
    for (final FuelEntry item in sorted) {
      if (!item.recordedAt.isAfter(targetDate)) {
        prev = item;
      } else {
        next = item;
        break;
      }
    }
    return ChronologicalNeighbors(previous: prev, next: next);
  }

  /// Kronolojik kayıtlardan her bir alım için önceki alımla fark analizlerini üretir.
  /// Döndürülen liste kronolojik sıradadır (eskiden yeniye).
  static List<AnalyzedFuelEntry> analyzeEntries(List<FuelEntry> rawEntries) {
    if (rawEntries.isEmpty) return const <AnalyzedFuelEntry>[];
    final List<FuelEntry> sorted = sortChronologically(rawEntries);
    final List<AnalyzedFuelEntry> result = <AnalyzedFuelEntry>[];

    int? lastFullTankIndex;
    double accumulatedPartialLiters = 0;
    double accumulatedPartialCost = 0;
    double? lastComputedConsumption;

    for (int i = 0; i < sorted.length; i++) {
      final FuelEntry current = sorted[i];
      if (i == 0) {
        if (current.isFullTank) {
          lastFullTankIndex = 0;
        }
        result.add(
          AnalyzedFuelEntry(
            entry: current,
            isBaseline: true,
          ),
        );
        continue;
      }

      final FuelEntry immediatePrev = sorted[i - 1];
      final int distanceDelta = current.odometerKm - immediatePrev.odometerKm;
      final double litersDelta = current.liters - immediatePrev.liters;
      final double costDelta = current.totalCost - immediatePrev.totalCost;

      double? consumptionPer100Km;
      double? costPerKm;
      bool accumulatedSpan = false;

      if (distanceDelta > 0) {
        if (current.isFullTank &&
            lastFullTankIndex != null &&
            lastFullTankIndex < i - 1) {
          // Arada kısmi alımlar vardı, şimdi depo tam doldu: birikmiş doğru tüketim!
          final int spanDistance =
              current.odometerKm - sorted[lastFullTankIndex].odometerKm;
          final double spanLiters = accumulatedPartialLiters + current.liters;
          final double spanCost = accumulatedPartialCost + current.totalCost;
          if (spanDistance > 0) {
            consumptionPer100Km = (spanLiters / spanDistance) * 100.0;
            costPerKm = spanCost / spanDistance;
            accumulatedSpan = true;
          }
          accumulatedPartialLiters = 0;
          accumulatedPartialCost = 0;
          lastFullTankIndex = i;
        } else if (current.isFullTank) {
          consumptionPer100Km = (current.liters / distanceDelta) * 100.0;
          costPerKm = current.totalCost / distanceDelta;
          accumulatedPartialLiters = 0;
          accumulatedPartialCost = 0;
          lastFullTankIndex = i;
        } else {
          // Kısmi yakıt alımı: bir sonraki tam depoya biriktir, aynı zamanda bu periyot
          // karşılığını da kullanıcıya göster.
          accumulatedPartialLiters += current.liters;
          accumulatedPartialCost += current.totalCost;
          consumptionPer100Km = (current.liters / distanceDelta) * 100.0;
          costPerKm = current.totalCost / distanceDelta;
        }
      }

      final double? prevCons = lastComputedConsumption;
      final double? consDelta =
          (consumptionPer100Km != null && prevCons != null)
              ? (consumptionPer100Km - prevCons)
              : null;

      if (consumptionPer100Km != null) {
        lastComputedConsumption = consumptionPer100Km;
      }

      result.add(
        AnalyzedFuelEntry(
          entry: current,
          isBaseline: false,
          previousOdometerKm: immediatePrev.odometerKm,
          distanceDeltaKm: distanceDelta,
          previousLiters: immediatePrev.liters,
          litersDelta: litersDelta,
          previousCost: immediatePrev.totalCost,
          costDelta: costDelta,
          consumptionPer100Km: consumptionPer100Km,
          previousConsumptionPer100Km: prevCons,
          consumptionDeltaPer100Km: consDelta,
          costPerKm: costPerKm,
          isAccumulatedPartialSpan: accumulatedSpan,
        ),
      );
    }

    return result;
  }

  static VehicleFuelSummary summarize(
    List<FuelEntry> rawEntries, {
    List<VehicleExpense> expenses = const <VehicleExpense>[],
  }) {
    final double totalExpenses = expenses.fold<double>(
      0,
      (double sum, VehicleExpense e) => sum + e.amount,
    );

    if (rawEntries.isEmpty) {
      return VehicleFuelSummary(
        totalEntries: 0,
        latestOdometerKm: null,
        totalTrackedDistanceKm: 0,
        totalLiters: 0,
        totalCost: 0,
        totalExpensesCost: totalExpenses,
      );
    }

    final List<AnalyzedFuelEntry> analyzed = analyzeEntries(rawEntries);
    final AnalyzedFuelEntry first = analyzed.first;
    final AnalyzedFuelEntry latest = analyzed.last;

    final int totalDistance =
        latest.entry.odometerKm - first.entry.odometerKm;

    double totalLiters = 0;
    double totalCost = 0;
    double litersAfterBaseline = 0;
    double costAfterBaseline = 0;

    for (int i = 0; i < analyzed.length; i++) {
      final FuelEntry e = analyzed[i].entry;
      totalLiters += e.liters;
      totalCost += e.totalCost;
      if (i > 0) {
        litersAfterBaseline += e.liters;
        costAfterBaseline += e.totalCost;
      }
    }

    double? avgConsumption;
    double? avgCostPerKm;
    double? tcoPerKm;
    if (totalDistance > 0 && analyzed.length >= 2) {
      avgConsumption = (litersAfterBaseline / totalDistance) * 100.0;
      avgCostPerKm = costAfterBaseline / totalDistance;
      tcoPerKm = (costAfterBaseline + totalExpenses) / totalDistance;
    }

    return VehicleFuelSummary(
      totalEntries: analyzed.length,
      latestOdometerKm: latest.entry.odometerKm,
      totalTrackedDistanceKm: totalDistance > 0 ? totalDistance : 0,
      totalLiters: totalLiters,
      totalCost: totalCost,
      totalExpensesCost: totalExpenses,
      averageConsumptionPer100Km: avgConsumption,
      averageCostPerKm: avgCostPerKm,
      totalOwnershipCostPerKm: tcoPerKm,
      latestAnalyzed: latest,
    );
  }
}
