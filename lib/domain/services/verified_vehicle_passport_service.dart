import '../../core/l10n/l10n.dart';
import '../../core/formatters/tr_formatters.dart';
import '../entities/expense_and_reminder.dart';
import '../entities/fuel_entry.dart';
import 'filled_stops.dart';
import '../entities/glovebox_profile.dart';
import '../entities/vehicle.dart';

class VerifiedPassportMetrics {
  const VerifiedPassportMetrics({
    required this.totalFuelLogs,
    required this.photoVerifiedLogs,
    required this.isChronologyIntact,
    required this.cleanAnomalyFreeRatioPercent,
    required this.firstRecordedKm,
    required this.latestRecordedKm,
    required this.verifiedDistanceSpanKm,
    required this.maintenanceRecordCount,
  });

  final int totalFuelLogs;
  final int photoVerifiedLogs;
  final bool isChronologyIntact;
  final int cleanAnomalyFreeRatioPercent;
  final int? firstRecordedKm;
  final int? latestRecordedKm;
  final int verifiedDistanceSpanKm;
  final int maintenanceRecordCount;

  int get photoCoveragePercent => totalFuelLogs == 0
      ? 0
      : ((photoVerifiedLogs / totalFuelLogs) * 100).round();
}

/// İkinci El Satış ve Filo Denetimi için "Doğrulanmış KM & Bakım Ekspertiz Karnesi" üretir.
class VerifiedVehiclePassportService {
  const VerifiedVehiclePassportService._();

  static VerifiedPassportMetrics computeMetrics({
    required Vehicle vehicle,
    required List<AnalyzedFuelEntry> analyzedEntries,
    required List<VehicleExpense> expenses,
  }) {
    bool chronologyOk = true;
    int photoCount = 0;
    int cleanCount = 0;

    for (int i = 0; i < analyzedEntries.length; i++) {
      final AnalyzedFuelEntry a = analyzedEntries[i];
      if (a.entry.odometerImagePath != null &&
          a.entry.odometerImagePath!.trim().isNotEmpty) {
        photoCount++;
      }
      if (a.anomalies.isEmpty) {
        cleanCount++;
      }
      if (i > 0) {
        final FuelEntry before = analyzedEntries[i - 1].entry;
        // LPG'li araçta aynı durakta iki yakıt alınabilir
        if (a.entry.odometerKm < before.odometerKm ||
            a.entry.odometerKm == before.odometerKm &&
                FilledStops.sameFuel(a.entry.fuelSubType, before.fuelSubType)) {
          chronologyOk = false;
        }
      }
    }

    final int? firstKm = analyzedEntries.isNotEmpty
        ? analyzedEntries.first.entry.odometerKm
        : null;
    final int? lastKm = analyzedEntries.isNotEmpty
        ? analyzedEntries.last.entry.odometerKm
        : null;
    final int span = (firstKm != null && lastKm != null && lastKm >= firstKm)
        ? (lastKm - firstKm)
        : 0;

    final int maintCount = expenses
        .where(
          (VehicleExpense e) =>
              e.category == ExpenseCategory.maintenance ||
              e.category == ExpenseCategory.repair ||
              e.category == ExpenseCategory.tire ||
              e.category == ExpenseCategory.inspection,
        )
        .length;

    return VerifiedPassportMetrics(
      totalFuelLogs: analyzedEntries.length,
      photoVerifiedLogs: photoCount,
      isChronologyIntact: chronologyOk,
      cleanAnomalyFreeRatioPercent: analyzedEntries.isEmpty
          ? 100
          : ((cleanCount / analyzedEntries.length) * 100).round(),
      firstRecordedKm: firstKm,
      latestRecordedKm: lastKm,
      verifiedDistanceSpanKm: span,
      maintenanceRecordCount: maintCount,
    );
  }

  static String maskPlate(String plate) {
    final String clean = plate.trim();
    if (clean.length <= 4) return '** *** **';
    return '${clean.substring(0, 2)} *** ${clean.substring(clean.length - 2)}';
  }

  /// Alıcıya WhatsApp / E-posta / İlan açıklaması olarak gönderilebilecek
  /// resmi ve şeffaf "Doğrulanmış Araç KM & Bakım Sicil Raporu" üretir.
  static String generateShareableReport({
    required Vehicle vehicle,
    required VehicleFuelSummary summary,
    required List<AnalyzedFuelEntry> analyzedEntries,
    required List<VehicleExpense> expenses,
    VehicleGloveboxProfile? glovebox,
    bool hidePlate = false,
    bool hideFinancialAmounts = true,
  }) {
    final VerifiedPassportMetrics m = computeMetrics(
      vehicle: vehicle,
      analyzedEntries: analyzedEntries,
      expenses: expenses,
    );
    final String unit = vehicle.fuelType.unitSymbol;
    final String plateDisplay = hidePlate
        ? maskPlate(vehicle.plate)
        : vehicle.plate;

    final StringBuffer sb = StringBuffer();
    sb.writeln('============================================');
    sb.writeln(tr('DOĞRULANMIŞ ARAÇ KM & BAKIM SİCİL KARNESİ'));
    sb.writeln('============================================');
    sb.writeln(tr('Araç          : {0}', <Object?>[vehicle.name]));
    sb.writeln(tr('Plaka         : {0}', <Object?>[plateDisplay]));
    sb.writeln(tr('Yakıt Tipi    : {0}', <Object?>[vehicle.fuelType.label]));
    sb.writeln(
      tr('Rapor Tarihi  : {0}', <Object?>[
        TrFormatters.dateTime(DateTime.now()),
      ]),
    );
    sb.writeln('--------------------------------------------');
    sb.writeln(tr('1. KİLOMETRE TUTARLILIK & KANIT ÖZETİ'));
    sb.writeln(
      tr('• Kronolojik KM Bütünlüğü : {0}', <Object?>[
        m.isChronologyIntact
            ? tr("DOĞRULANDI (Geri düşüş yok)")
            : tr("İnceleme Gerekli"),
      ]),
    );
    sb.writeln(
      tr('• Güncel Kadran           : {0}', <Object?>[
        TrFormatters.km(m.latestRecordedKm ?? vehicle.initialKm),
      ]),
    );
    if (m.firstRecordedKm != null && m.latestRecordedKm != null) {
      sb.writeln(
        tr('• Kayıtlı Takip Aralığı   : {0} -> {1} (+{2})', <Object?>[
          TrFormatters.km(m.firstRecordedKm!),
          TrFormatters.km(m.latestRecordedKm!),
          TrFormatters.km(m.verifiedDistanceSpanKm),
        ]),
      );
    }
    sb.writeln(
      tr(
        '• Toplam Yakıt/KM Kaydı   : {0} kayıt (%{1} kadran/fiş görselli)',
        <Object?>[m.totalFuelLogs, m.photoCoveragePercent],
      ),
    );
    sb.writeln(
      tr('• Denetim Temizlik Oranı  : %{0}', <Object?>[
        m.cleanAnomalyFreeRatioPercent,
      ]),
    );

    sb.writeln('--------------------------------------------');
    sb.writeln(tr('2. GERÇEK UZUN DÖNEM YAKIT TÜKETİMİ'));
    sb.writeln(
      tr('• Genel Ortalama Tüketim  : {0}', <Object?>[
        summary.averageConsumptionPer100Km != null
            ? "${TrFormatters.decimal(summary.averageConsumptionPer100Km!)} $unit/100 km"
            : tr("Veri bekleniyor"),
      ]),
    );
    if (summary.cityConsumptionPer100Km != null) {
      sb.writeln(
        tr('• Şehir İçi Ortalama      : {0} {1}/100 km', <Object?>[
          TrFormatters.decimal(summary.cityConsumptionPer100Km!),
          unit,
        ]),
      );
    }
    if (summary.highwayConsumptionPer100Km != null) {
      sb.writeln(
        tr('• Uzun Yol Ortalama       : {0} {1}/100 km', <Object?>[
          TrFormatters.decimal(summary.highwayConsumptionPer100Km!),
          unit,
        ]),
      );
    }
    if (!hideFinancialAmounts) {
      sb.writeln(
        tr('• Toplam Yakıt Harcaması  : {0}', <Object?>[
          TrFormatters.currency(summary.totalCost),
        ]),
      );
      if (summary.totalOwnershipCostPerKm != null) {
        sb.writeln(
          tr('• KM Başına Toplam Maliyet: {0}', <Object?>[
            TrFormatters.costPerKm(summary.totalOwnershipCostPerKm!),
          ]),
        );
      }
    }

    if (glovebox != null) {
      sb.writeln('--------------------------------------------');
      sb.writeln(tr('3. TEKNİK TORPİDO & LASTİK BİLGİLERİ'));
      if (glovebox.engineOilSpec != null) {
        sb.writeln(
          tr('• Kullanılan Motor Yağı   : {0}', <Object?>[
            glovebox.engineOilSpec,
          ]),
        );
      }
      if (glovebox.tireSizeAndPressure != null) {
        sb.writeln(
          tr('• Lastik ({0}) : {1}', <Object?>[
            glovebox.activeTireSeason.label,
            glovebox.tireSizeAndPressure,
          ]),
        );
      }
      final int currentKm = m.latestRecordedKm ?? vehicle.initialKm;
      final int? tireKm = glovebox.drivenKmOnCurrentTires(currentKm);
      if (tireKm != null) {
        sb.writeln(
          tr('• Mevcut Lastik Kullanımı : {0}', <Object?>[
            TrFormatters.km(tireKm),
          ]),
        );
      }
      if (glovebox.batteryInstallDate != null) {
        sb.writeln(
          tr('• Akü Bilgisi             : {0}', <Object?>[
            glovebox.batteryInstallDate,
          ]),
        );
      }
    }

    final List<VehicleExpense> serviceLogs = expenses
        .where(
          (VehicleExpense e) =>
              e.category == ExpenseCategory.maintenance ||
              e.category == ExpenseCategory.repair ||
              e.category == ExpenseCategory.tire ||
              e.category == ExpenseCategory.inspection,
        )
        .toList(growable: false);

    if (serviceLogs.isNotEmpty) {
      sb.writeln('--------------------------------------------');
      sb.writeln(tr('4. KAYITLI BAKIM, MUAYENE VE SERVİS GEÇMİŞİ'));
      for (final VehicleExpense s in serviceLogs.take(12)) {
        final String kmPart = s.odometerKm != null
            ? ' • ${TrFormatters.km(s.odometerKm!)}'
            : '';
        final String costPart = hideFinancialAmounts
            ? ''
            : ' • ${TrFormatters.currency(s.amount)}';
        sb.writeln(
          '• ${TrFormatters.shortDate(s.recordedAt)}$kmPart — ${s.displayTitle}$costPart',
        );
      }
    }

    if (analyzedEntries.isNotEmpty) {
      sb.writeln('--------------------------------------------');
      sb.writeln(tr('5. SON KRONOLOJİK KADRAN KAYITLARI'));
      for (final AnalyzedFuelEntry a in analyzedEntries.reversed.take(8)) {
        final String photoBadge =
            (a.entry.odometerImagePath != null &&
                a.entry.odometerImagePath!.isNotEmpty)
            ? tr(' [Fotoğraflı]')
            : '';
        final String deltaPart = a.distanceDeltaKm == 0
            ? ''
            : a.distanceDeltaKm != null
            ? ' (+${TrFormatters.km(a.distanceDeltaKm!)})'
            : tr(' (Başlangıç)');
        sb.writeln(
          '• ${TrFormatters.shortDate(a.entry.recordedAt)} : ${TrFormatters.km(a.entry.odometerKm)}$deltaPart$photoBadge',
        );
      }
    }

    sb.writeln('============================================');
    return sb.toString();
  }
}
