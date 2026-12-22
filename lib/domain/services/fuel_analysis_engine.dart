import '../../core/l10n/l10n.dart';
import '../../core/formatters/tr_formatters.dart';
import '../entities/expense_and_reminder.dart';
import '../entities/fuel_entry.dart';

class ChronologicalNeighbors {
  const ChronologicalNeighbors({this.previous, this.next});

  final FuelEntry? previous;
  final FuelEntry? next;
}

/// İki yakıt alımı arasındaki yapılan kilometre, alınan litre/tutar değişimi,
/// Tam Depo veya "Yakıt Işığı Yandı -> Yakıt Işığı Yandı" (Yedek Depo) algoritması
/// ve Suistimal / Anomali Dedektörünü çalıştırır.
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

  static List<AnalyzedFuelEntry> analyzeEntries(
    List<FuelEntry> rawEntries, {
    double? vehicleTankCapacityLiters,
  }) {
    if (rawEntries.isEmpty) return const <AnalyzedFuelEntry>[];

    // V10 — Çift yakıtlı (LPG + Benzin) araçta iki yakıtın litreleri
    // karıştırılmaz: her alt tür kendi depo zinciriyle ayrı hesaplanır.
    final Map<String, List<FuelEntry>> chains = <String, List<FuelEntry>>{};
    for (final FuelEntry e in rawEntries) {
      chains.putIfAbsent(e.fuelSubType ?? '', () => <FuelEntry>[]).add(e);
    }
    if (chains.length > 1) {
      final List<AnalyzedFuelEntry> merged = <AnalyzedFuelEntry>[
        for (final List<FuelEntry> chain in chains.values)
          ..._analyzeSingleChain(
            chain,
            vehicleTankCapacityLiters: vehicleTankCapacityLiters,
          ),
      ];
      final List<FuelEntry> order = sortChronologically(rawEntries);
      final Map<String, int> rank = <String, int>{
        for (int i = 0; i < order.length; i++) order[i].id: i,
      };
      merged.sort(
        (AnalyzedFuelEntry a, AnalyzedFuelEntry b) =>
            rank[a.entry.id]!.compareTo(rank[b.entry.id]!),
      );
      return merged;
    }
    return _analyzeSingleChain(
      rawEntries,
      vehicleTankCapacityLiters: vehicleTankCapacityLiters,
    );
  }

  static List<AnalyzedFuelEntry> _analyzeSingleChain(
    List<FuelEntry> rawEntries, {
    double? vehicleTankCapacityLiters,
  }) {
    final List<FuelEntry> sorted = sortChronologically(rawEntries);
    final List<_PassOneRow> passOne = <_PassOneRow>[];

    int? lastFullTankIndex;
    double accumulatedPartialLiters = 0;
    double accumulatedPartialCost = 0;

    int? lastReserveLightIndex;
    double reserveSpanLiters = 0;
    double reserveSpanCost = 0;

    double? lastComputedConsumption;

    for (int i = 0; i < sorted.length; i++) {
      final FuelEntry current = sorted[i];
      if (i == 0) {
        if (current.isFullTank) {
          lastFullTankIndex = 0;
        }
        if (current.isReserveLightOn) {
          lastReserveLightIndex = 0;
          reserveSpanLiters = current.liters;
          reserveSpanCost = current.totalCost;
        }
        passOne.add(_PassOneRow(entry: current, isBaseline: true));
        continue;
      }

      final FuelEntry immediatePrev = sorted[i - 1];
      final int distanceDelta = current.odometerKm - immediatePrev.odometerKm;
      final double litersDelta = current.liters - immediatePrev.liters;
      final double costDelta = current.totalCost - immediatePrev.totalCost;

      double? consumptionPer100Km;
      double? costPerKm;
      bool accumulatedSpan = false;
      bool reserveToReserve = false;

      if (distanceDelta > 0) {
        if (current.isFullTank &&
            lastFullTankIndex != null &&
            lastFullTankIndex < i - 1) {
          // Arada kısmi alımlar vardı, şimdi depo tam doldu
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
          lastReserveLightIndex = null;
          reserveSpanLiters = 0;
          reserveSpanCost = 0;
        } else if (current.isFullTank) {
          // Yalnızca bir önceki alım da tam depoysa ölçüm kesindir. Öncesinde
          // hiç tam depo yoksa başlangıç seviyesi bilinmez: bu alım sadece
          // referans (çapa) olur, sahte tüketim üretilmez.
          if (lastFullTankIndex == i - 1) {
            consumptionPer100Km = (current.liters / distanceDelta) * 100.0;
            costPerKm = current.totalCost / distanceDelta;
          }
          accumulatedPartialLiters = 0;
          accumulatedPartialCost = 0;
          lastFullTankIndex = i;
          lastReserveLightIndex = null;
          reserveSpanLiters = 0;
          reserveSpanCost = 0;
        } else if (current.isReserveLightOn && lastReserveLightIndex != null) {
          // ÖZGÜN ALGORİTMA: Depoyu hiç fullemeden iki "Yakıt Işığı Yandı" arası kesin tüketim!
          // Önceki ışık yandığında alınan yakıt + aradaki kısmi eklemeler, bu ışık yanana kadar tamamen yakılmıştır.
          final int spanDistance =
              current.odometerKm - sorted[lastReserveLightIndex].odometerKm;
          if (spanDistance > 0 && reserveSpanLiters > 0) {
            consumptionPer100Km = (reserveSpanLiters / spanDistance) * 100.0;
            costPerKm = reserveSpanCost / spanDistance;
            reserveToReserve = true;
          }
          // Şimdi yeni ışık referansını bu alımda konulan yakıtla başlat
          lastReserveLightIndex = i;
          reserveSpanLiters = current.liters;
          reserveSpanCost = current.totalCost;
          accumulatedPartialLiters += current.liters;
          accumulatedPartialCost += current.totalCost;
        } else {
          // Standart kısmi alım
          accumulatedPartialLiters += current.liters;
          accumulatedPartialCost += current.totalCost;
          if (current.isReserveLightOn) {
            // İlk defa ışık referansı başlatıldı
            lastReserveLightIndex = i;
            reserveSpanLiters = current.liters;
            reserveSpanCost = current.totalCost;
          } else if (lastReserveLightIndex != null) {
            reserveSpanLiters += current.liters;
            reserveSpanCost += current.totalCost;
          }
          // Kısmi alımda depo seviyesi bilinmediği için satır bazında tüketim
          // hesaplanmaz; tüketim bir sonraki tam depoda toplu hesaplanır.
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

      passOne.add(
        _PassOneRow(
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
          isReserveToReserveCalc: reserveToReserve,
        ),
      );
    }

    // Medyan tüketimi bul (Suistimal & Anomali Dedektörü referans bandı için)
    final List<double> validConsumptions =
        passOne
            .where(
              (_PassOneRow r) =>
                  !r.isBaseline &&
                  r.consumptionPer100Km != null &&
                  r.consumptionPer100Km! > 0,
            )
            .map((_PassOneRow r) => r.consumptionPer100Km!)
            .toList()
          ..sort();
    final double? medianConsumption = validConsumptions.isEmpty
        ? null
        : validConsumptions[validConsumptions.length ~/ 2];

    return passOne
        .map(
          (_PassOneRow r) => AnalyzedFuelEntry(
            entry: r.entry,
            isBaseline: r.isBaseline,
            previousOdometerKm: r.previousOdometerKm,
            distanceDeltaKm: r.distanceDeltaKm,
            previousLiters: r.previousLiters,
            litersDelta: r.litersDelta,
            previousCost: r.previousCost,
            costDelta: r.costDelta,
            consumptionPer100Km: r.consumptionPer100Km,
            previousConsumptionPer100Km: r.previousConsumptionPer100Km,
            consumptionDeltaPer100Km: r.consumptionDeltaPer100Km,
            costPerKm: r.costPerKm,
            isAccumulatedPartialSpan: r.isAccumulatedPartialSpan,
            isReserveToReserveCalc: r.isReserveToReserveCalc,
            anomalies: detectAnomalies(
              entry: r.entry,
              distanceDeltaKm: r.distanceDeltaKm,
              consumptionPer100Km: r.consumptionPer100Km,
              referenceConsumption: medianConsumption,
              vehicleTankCapacityLiters: vehicleTankCapacityLiters,
            ),
          ),
        )
        .toList(growable: false);
  }

  /// Akıllı Suistimal, Kaçak Yakıt, Eski Kadran Fotoğrafı ve Arıza Dedektörü
  static List<FuelAnomalyFlag> detectAnomalies({
    required FuelEntry entry,
    int? distanceDeltaKm,
    double? consumptionPer100Km,
    double? referenceConsumption,
    double? vehicleTankCapacityLiters,
  }) {
    final List<FuelAnomalyFlag> flags = <FuelAnomalyFlag>[];

    // 1. Fotoğraf EXIF / Çekim Zamanı Uyumsuzluğu (48 saatten eski görsel)
    if (entry.imageCapturedAt != null) {
      final int diffHours = entry.recordedAt
          .difference(entry.imageCapturedAt!)
          .inHours;
      if (diffHours > 48) {
        final int days = (diffHours / 24).round();
        flags.add(
          FuelAnomalyFlag(
            code: 'stale_photo',
            title: tr('Eski Tarihli Kadran Görüntüsü'),
            detail: tr(
              'Yüklenen fotoğraf, beyan edilen yakıt tarihinden {0} gün önce çekilmiş görünüyor.',
              <Object?>[days],
            ),
            severity: AnomalySeverity.critical,
          ),
        );
      }
    }

    // 2. Depo Kapasitesi Aşımı (Bidon / Farklı Araç Şüphesi)
    if (vehicleTankCapacityLiters != null &&
        vehicleTankCapacityLiters > 0 &&
        entry.liters > vehicleTankCapacityLiters * 1.05) {
      flags.add(
        FuelAnomalyFlag(
          code: 'tank_overflow',
          title: tr('Depo Kapasitesi Üzerinde Dolum'),
          detail: tr(
            'Girilen miktar ({0}), aracın depo kapasitesini ({1}) aşıyor.',
            <Object?>[
              TrFormatters.liters(entry.liters),
              TrFormatters.liters(vehicleTankCapacityLiters),
            ],
          ),
          severity: AnomalySeverity.critical,
        ),
      );
    }

    // 3. Çok Kısa Mesafede Yüksek Yakıt Alımı
    if (distanceDeltaKm != null &&
        distanceDeltaKm > 0 &&
        distanceDeltaKm < 45 &&
        entry.liters > 22) {
      flags.add(
        FuelAnomalyFlag(
          code: 'short_distance_high_fill',
          title: tr('Kısa Mesafede Yüksek Dolum'),
          detail: tr(
            'Önceki alımdan bu yana yalnızca {0} yapılmasına rağmen {1} yakıt girildi.',
            <Object?>[
              TrFormatters.km(distanceDeltaKm),
              TrFormatters.liters(entry.liters),
            ],
          ),
          severity: AnomalySeverity.warning,
        ),
      );
    }

    // 4. Anormal Tüketim Sıçraması (%28+ ve en az +1,5 L/100km fark)
    if (consumptionPer100Km != null &&
        referenceConsumption != null &&
        referenceConsumption > 0 &&
        consumptionPer100Km > referenceConsumption * 1.28 &&
        (consumptionPer100Km - referenceConsumption) >= 1.5) {
      final double pct =
          ((consumptionPer100Km - referenceConsumption) /
              referenceConsumption) *
          100.0;
      flags.add(
        FuelAnomalyFlag(
          code: 'consumption_spike',
          title: tr('Anormal Yakıt Tüketim Artışı (+%{0})', <Object?>[
            TrFormatters.decimal(pct, fractionDigits: 0),
          ]),
          detail: tr(
            'Normal tüketim ({0}) iken bu periyotta {1} ölçüldü. Uzun rölanti, yakıt kaybı veya motor/sensör bakımı kontrol edilmeli.',
            <Object?>[
              TrFormatters.consumption(referenceConsumption),
              TrFormatters.consumption(consumptionPer100Km),
            ],
          ),
          severity: pct >= 50
              ? AnomalySeverity.critical
              : AnomalySeverity.warning,
        ),
      );
    }

    return flags;
  }

  static VehicleFuelSummary summarize(
    List<FuelEntry> rawEntries, {
    List<VehicleExpense> expenses = const <VehicleExpense>[],
    double? vehicleTankCapacityLiters,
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

    final List<AnalyzedFuelEntry> analyzed = analyzeEntries(
      rawEntries,
      vehicleTankCapacityLiters: vehicleTankCapacityLiters,
    );
    final AnalyzedFuelEntry first = analyzed.first;
    final AnalyzedFuelEntry latest = analyzed.last;

    final int totalDistance = latest.entry.odometerKm - first.entry.odometerKm;

    double totalLiters = 0;
    double totalCost = 0;
    double uttsCost = 0;
    double litersAfterBaseline = 0;
    double costAfterBaseline = 0;
    int anomalyCount = 0;

    double cityConsSum = 0;
    int cityConsCount = 0;
    double highwayConsSum = 0;
    int highwayConsCount = 0;

    for (int i = 0; i < analyzed.length; i++) {
      final AnalyzedFuelEntry a = analyzed[i];
      final FuelEntry e = a.entry;
      totalLiters += e.liters;
      totalCost += e.totalCost;
      if (e.isUttsVerified) {
        uttsCost += e.totalCost;
      }
      anomalyCount += a.anomalies.length;

      if (i > 0) {
        litersAfterBaseline += e.liters;
        costAfterBaseline += e.totalCost;
        if (a.consumptionPer100Km != null) {
          if (e.drivingCondition == DrivingCondition.city) {
            cityConsSum += a.consumptionPer100Km!;
            cityConsCount++;
          } else if (e.drivingCondition == DrivingCondition.highway) {
            highwayConsSum += a.consumptionPer100Km!;
            highwayConsCount++;
          }
        }
      }
    }

    double? avgConsumption;
    double? avgCostPerKm;
    double? tcoPerKm;
    if (totalDistance > 0 && analyzed.length >= 2) {
      avgConsumption = (litersAfterBaseline / totalDistance) * 100.0;
      avgCostPerKm = costAfterBaseline / totalDistance;
      tcoPerKm = (costAfterBaseline + totalExpenses) / totalDistance;
    } else if (analyzed.length >= 2 && latest.consumptionPer100Km != null) {
      avgConsumption = latest.consumptionPer100Km;
      avgCostPerKm = latest.costPerKm;
    }

    return VehicleFuelSummary(
      totalEntries: analyzed.length,
      latestOdometerKm: latest.entry.odometerKm,
      totalTrackedDistanceKm: totalDistance > 0 ? totalDistance : 0,
      totalLiters: totalLiters,
      totalCost: totalCost,
      totalExpensesCost: totalExpenses,
      uttsVerifiedCost: uttsCost,
      anomalyCount: anomalyCount,
      averageConsumptionPer100Km: avgConsumption,
      cityConsumptionPer100Km: cityConsCount > 0
          ? (cityConsSum / cityConsCount)
          : null,
      highwayConsumptionPer100Km: highwayConsCount > 0
          ? (highwayConsSum / highwayConsCount)
          : null,
      averageCostPerKm: avgCostPerKm,
      totalOwnershipCostPerKm: tcoPerKm,
      latestAnalyzed: latest,
    );
  }
}

class _PassOneRow {
  const _PassOneRow({
    required this.entry,
    required this.isBaseline,
    this.previousOdometerKm,
    this.distanceDeltaKm,
    this.previousLiters,
    this.litersDelta,
    this.previousCost,
    this.costDelta,
    this.consumptionPer100Km,
    this.previousConsumptionPer100Km,
    this.consumptionDeltaPer100Km,
    this.costPerKm,
    this.isAccumulatedPartialSpan = false,
    this.isReserveToReserveCalc = false,
  });

  final FuelEntry entry;
  final bool isBaseline;
  final int? previousOdometerKm;
  final int? distanceDeltaKm;
  final double? previousLiters;
  final double? litersDelta;
  final double? previousCost;
  final double? costDelta;
  final double? consumptionPer100Km;
  final double? previousConsumptionPer100Km;
  final double? consumptionDeltaPer100Km;
  final double? costPerKm;
  final bool isAccumulatedPartialSpan;
  final bool isReserveToReserveCalc;
}
