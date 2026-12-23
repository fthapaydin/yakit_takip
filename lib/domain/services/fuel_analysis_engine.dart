import '../../core/l10n/l10n.dart';
import '../../core/formatters/tr_formatters.dart';
import '../entities/expense_and_reminder.dart';
import '../entities/fuel_entry.dart';

/// Ölçülmüş aralıkların toplamından bulunan ortalama.
class MeasuredAverage {
  const MeasuredAverage({
    required this.km,
    required this.liters,
    required this.cost,
  });

  final int km;
  final double liters;
  final double cost;

  double get per100Km => liters / km * 100;
  double get costPerKm => cost / km;
}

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
      final int cmpKm = a.odometerKm.compareTo(b.odometerKm);
      if (cmpKm != 0) return cmpKm;
      // Aynı durakta iki yakıt: okunma sırası sonucu değiştirmesin
      final int cmpMade = a.createdAt.compareTo(b.createdAt);
      return cmpMade != 0 ? cmpMade : a.id.compareTo(b.id);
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
      // Yol, yakıt türünden bağımsızdır: önceki dolum hangi yakıtla olursa
      // olsun ondan sayılır. Yoksa LPG ve benzin satırları aynı yolu iki kez
      // toplatır.
      return <AnalyzedFuelEntry>[
        for (int i = 0; i < merged.length; i++)
          _withRoad(merged[i], i == 0 ? null : merged[i - 1].entry.odometerKm),
      ];
    }
    return _analyzeSingleChain(
      rawEntries,
      vehicleTankCapacityLiters: vehicleTankCapacityLiters,
    );
  }

  static AnalyzedFuelEntry _withRoad(AnalyzedFuelEntry a, int? previousKm) =>
      AnalyzedFuelEntry(
        entry: a.entry,
        isBaseline: previousKm == null,
        previousOdometerKm: previousKm,
        distanceDeltaKm: previousKm == null
            ? null
            : a.entry.odometerKm - previousKm,
        previousLiters: a.previousLiters,
        litersDelta: a.litersDelta,
        previousCost: a.previousCost,
        costDelta: a.costDelta,
        consumptionPer100Km: a.consumptionPer100Km,
        previousConsumptionPer100Km: a.previousConsumptionPer100Km,
        consumptionDeltaPer100Km: a.consumptionDeltaPer100Km,
        costPerKm: a.costPerKm,
        isAccumulatedPartialSpan: a.isAccumulatedPartialSpan,
        isReserveToReserveCalc: a.isReserveToReserveCalc,
        spanKm: a.spanKm,
        spanLiters: a.spanLiters,
        spanCost: a.spanCost,
        anomalies: a.anomalies,
      );

  /// Satırlardaki ölçümlerin yola göre ağırlıklı ortalaması. Tam depo aralığı
  /// ile çakışan "ışık yandı" aralığı iki kez sayılmaz. Ölçüm yoksa veya
  /// ölçümler farklı yakıtlardansa boş döner.
  static MeasuredAverage? measuredAverage(Iterable<AnalyzedFuelEntry> rows) {
    final List<AnalyzedFuelEntry> spans = <AnalyzedFuelEntry>[
      for (final AnalyzedFuelEntry a in rows)
        if ((a.spanKm ?? 0) > 0) a,
    ];
    if (spans.isEmpty ||
        spans
                .map((AnalyzedFuelEntry a) => a.entry.fuelSubType ?? '')
                .toSet()
                .length >
            1) {
      return null;
    }
    int startOf(AnalyzedFuelEntry a) => a.entry.odometerKm - a.spanKm!;
    final List<AnalyzedFuelEntry> full = <AnalyzedFuelEntry>[
      for (final AnalyzedFuelEntry a in spans)
        if (!a.isReserveToReserveCalc) a,
    ];
    final List<AnalyzedFuelEntry> used = <AnalyzedFuelEntry>[
      ...full,
      for (final AnalyzedFuelEntry a in spans)
        if (a.isReserveToReserveCalc &&
            !full.any(
              (AnalyzedFuelEntry f) =>
                  startOf(a) < f.entry.odometerKm &&
                  startOf(f) < a.entry.odometerKm,
            ))
          a,
    ];
    int km = 0;
    double liters = 0;
    double cost = 0;
    for (final AnalyzedFuelEntry a in used) {
      km += a.spanKm!;
      liters += a.spanLiters!;
      cost += a.spanCost!;
    }
    return MeasuredAverage(km: km, liters: liters, cost: cost);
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
      int? spanKm;
      double? spanLiters;
      double? spanCost;
      void measure(int km, double liters, double cost) {
        spanKm = km;
        spanLiters = liters;
        spanCost = cost;
        consumptionPer100Km = liters / km * 100.0;
        costPerKm = cost / km;
      }

      if (distanceDelta > 0) {
        if (current.isFullTank &&
            lastFullTankIndex != null &&
            lastFullTankIndex < i - 1) {
          // Arada kısmi alımlar vardı, şimdi depo tam doldu
          final int spanDistance =
              current.odometerKm - sorted[lastFullTankIndex].odometerKm;
          if (spanDistance > 0) {
            measure(
              spanDistance,
              accumulatedPartialLiters + current.liters,
              accumulatedPartialCost + current.totalCost,
            );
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
            measure(distanceDelta, current.liters, current.totalCost);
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
            measure(spanDistance, reserveSpanLiters, reserveSpanCost);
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
      } else {
        // Sayaç ilerlemeden alınan yakıt da sonraki ölçüme katılır
        accumulatedPartialLiters += current.liters;
        accumulatedPartialCost += current.totalCost;
        if (lastReserveLightIndex != null) {
          reserveSpanLiters += current.liters;
          reserveSpanCost += current.totalCost;
        }
      }

      final double? prevCons = lastComputedConsumption;
      final double? consDelta =
          (consumptionPer100Km != null && prevCons != null)
          ? (consumptionPer100Km! - prevCons)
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
          spanKm: spanKm,
          spanLiters: spanLiters,
          spanCost: spanCost,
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
            spanKm: r.spanKm,
            spanLiters: r.spanLiters,
            spanCost: r.spanCost,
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

  /// Hiç tam dolum veya "ışık yandı" ölçümü yokken ortalama ancak depo
  /// farkının önemsizleştiği yolda ve bu kadar kayıtta yaklaşık verilir.
  static const int estimateMinKm = 1000;
  static const int estimateMinEntries = 4;

  /// Özetteki ortalamalar (spec 23 §5): ölçülmüş aralıkların toplamıdır.
  /// Ölçülemeyen değer uydurulmaz, boş kalır.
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

    for (int i = 0; i < analyzed.length; i++) {
      final AnalyzedFuelEntry a = analyzed[i];
      final FuelEntry e = a.entry;
      totalLiters += e.liters;
      totalCost += e.totalCost;
      if (e.isUttsVerified) {
        uttsCost += e.totalCost;
      }
      anomalyCount += a.anomalies.length;

      // İlk duraktaki dolumlar bilinen yoldan önce alındı
      if (e.odometerKm > first.entry.odometerKm) {
        litersAfterBaseline += e.liters;
        costAfterBaseline += e.totalCost;
      }
    }

    MeasuredAverage? on(DrivingCondition c) => measuredAverage(
      analyzed.where((AnalyzedFuelEntry a) => a.entry.drivingCondition == c),
    );
    final Map<String, List<AnalyzedFuelEntry>> byFuel =
        <String, List<AnalyzedFuelEntry>>{};
    for (final AnalyzedFuelEntry a in analyzed) {
      byFuel
          .putIfAbsent(a.entry.fuelSubType ?? '', () => <AnalyzedFuelEntry>[])
          .add(a);
    }
    final List<MeasuredAverage?> measured = <MeasuredAverage?>[
      for (final List<AnalyzedFuelEntry> rows in byFuel.values)
        measuredAverage(rows),
    ];
    final bool canEstimate =
        totalDistance >= estimateMinKm && analyzed.length >= estimateMinEntries;

    double? avgConsumption;
    bool estimated = false;
    // LPG ve benzin litreleri tek ortalamada toplanamaz
    if (byFuel.length == 1) {
      avgConsumption = measured.single?.per100Km;
      if (avgConsumption == null && canEstimate) {
        avgConsumption = litersAfterBaseline / totalDistance * 100.0;
        estimated = true;
      }
    }

    // Çift yakıtta iki yakıtın km başına tutarı toplanır
    double? avgCostPerKm;
    if (measured.every((MeasuredAverage? m) => m != null)) {
      avgCostPerKm = measured.fold<double>(
        0,
        (double s, MeasuredAverage? m) => s + m!.costPerKm,
      );
    } else if (canEstimate) {
      avgCostPerKm = costAfterBaseline / totalDistance;
    }

    // Yolu bilinmeyen dönemin gideri km'ye bölünmez
    final DateTime f = first.entry.recordedAt;
    final DateTime firstDay = DateTime(f.year, f.month, f.day);
    final double trackedExpenses = expenses
        .where((VehicleExpense e) => !e.recordedAt.isBefore(firstDay))
        .fold<double>(0, (double s, VehicleExpense e) => s + e.amount);
    final double? tcoPerKm = avgCostPerKm == null || totalDistance <= 0
        ? null
        : avgCostPerKm + trackedExpenses / totalDistance;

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
      isAverageEstimated: estimated,
      cityConsumptionPer100Km: on(DrivingCondition.city)?.per100Km,
      highwayConsumptionPer100Km: on(DrivingCondition.highway)?.per100Km,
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
    this.spanKm,
    this.spanLiters,
    this.spanCost,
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
  final int? spanKm;
  final double? spanLiters;
  final double? spanCost;
}
