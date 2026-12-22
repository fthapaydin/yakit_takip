import '../../core/formatters/tr_formatters.dart';
import '../entities/expense_and_reminder.dart';
import '../entities/fuel_entry.dart';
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
      if (i > 0 &&
          a.entry.odometerKm <= analyzedEntries[i - 1].entry.odometerKm) {
        chronologyOk = false;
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
    sb.writeln('DOĞRULANMIŞ ARAÇ KM & BAKIM SİCİL KARNESİ');
    sb.writeln('============================================');
    sb.writeln('Araç          : ${vehicle.name}');
    sb.writeln('Plaka         : $plateDisplay');
    sb.writeln('Yakıt Tipi    : ${vehicle.fuelType.label}');
    sb.writeln('Rapor Tarihi  : ${TrFormatters.dateTime(DateTime.now())}');
    sb.writeln('--------------------------------------------');
    sb.writeln('1. KİLOMETRE TUTARLILIK & KANIT ÖZETİ');
    sb.writeln(
      '• Kronolojik KM Bütünlüğü : ${m.isChronologyIntact ? "DOĞRULANDI (Geri düşüş yok)" : "İnceleme Gerekli"}',
    );
    sb.writeln(
      '• Güncel Kadran           : ${TrFormatters.km(m.latestRecordedKm ?? vehicle.initialKm)}',
    );
    if (m.firstRecordedKm != null && m.latestRecordedKm != null) {
      sb.writeln(
        '• Kayıtlı Takip Aralığı   : ${TrFormatters.km(m.firstRecordedKm!)} -> ${TrFormatters.km(m.latestRecordedKm!)} (+${TrFormatters.km(m.verifiedDistanceSpanKm)})',
      );
    }
    sb.writeln(
      '• Toplam Yakıt/KM Kaydı   : ${m.totalFuelLogs} kayıt (%${m.photoCoveragePercent} kadran/fiş görselli)',
    );
    sb.writeln(
      '• Denetim Temizlik Oranı  : %${m.cleanAnomalyFreeRatioPercent}',
    );

    sb.writeln('--------------------------------------------');
    sb.writeln('2. GERÇEK UZUN DÖNEM YAKIT TÜKETİMİ');
    sb.writeln(
      '• Genel Ortalama Tüketim  : ${summary.averageConsumptionPer100Km != null ? "${TrFormatters.decimal(summary.averageConsumptionPer100Km!)} $unit/100 km" : "Veri bekleniyor"}',
    );
    if (summary.cityConsumptionPer100Km != null) {
      sb.writeln(
        '• Şehir İçi Ortalama      : ${TrFormatters.decimal(summary.cityConsumptionPer100Km!)} $unit/100 km',
      );
    }
    if (summary.highwayConsumptionPer100Km != null) {
      sb.writeln(
        '• Uzun Yol Ortalama       : ${TrFormatters.decimal(summary.highwayConsumptionPer100Km!)} $unit/100 km',
      );
    }
    if (!hideFinancialAmounts) {
      sb.writeln(
        '• Toplam Yakıt Harcaması  : ${TrFormatters.currency(summary.totalCost)}',
      );
      if (summary.totalOwnershipCostPerKm != null) {
        sb.writeln(
          '• KM Başına Toplam Maliyet: ${TrFormatters.costPerKm(summary.totalOwnershipCostPerKm!)}',
        );
      }
    }

    if (glovebox != null) {
      sb.writeln('--------------------------------------------');
      sb.writeln('3. TEKNİK TORPİDO & LASTİK BİLGİLERİ');
      if (glovebox.engineOilSpec != null) {
        sb.writeln('• Kullanılan Motor Yağı   : ${glovebox.engineOilSpec}');
      }
      if (glovebox.tireSizeAndPressure != null) {
        sb.writeln(
          '• Lastik (${glovebox.activeTireSeason.label}) : ${glovebox.tireSizeAndPressure}',
        );
      }
      final int currentKm = m.latestRecordedKm ?? vehicle.initialKm;
      final int? tireKm = glovebox.drivenKmOnCurrentTires(currentKm);
      if (tireKm != null) {
        sb.writeln('• Mevcut Lastik Kullanımı : ${TrFormatters.km(tireKm)}');
      }
      if (glovebox.batteryInstallDate != null) {
        sb.writeln(
          '• Akü Bilgisi             : ${glovebox.batteryInstallDate}',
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
      sb.writeln('4. KAYITLI BAKIM, MUAYENE VE SERVİS GEÇMİŞİ');
      for (final VehicleExpense s in serviceLogs.take(12)) {
        final String kmPart = s.odometerKm != null
            ? ' • ${TrFormatters.km(s.odometerKm!)}'
            : '';
        final String costPart = hideFinancialAmounts
            ? ''
            : ' • ${TrFormatters.currency(s.amount)}';
        sb.writeln(
          '• ${TrFormatters.shortDate(s.recordedAt)}$kmPart — ${s.title}$costPart',
        );
      }
    }

    if (analyzedEntries.isNotEmpty) {
      sb.writeln('--------------------------------------------');
      sb.writeln('5. SON KRONOLOJİK KADRAN KAYITLARI');
      for (final AnalyzedFuelEntry a in analyzedEntries.reversed.take(8)) {
        final String photoBadge =
            (a.entry.odometerImagePath != null &&
                a.entry.odometerImagePath!.isNotEmpty)
            ? ' [Fotoğraflı]'
            : '';
        final String deltaPart = a.distanceDeltaKm != null
            ? ' (+${TrFormatters.km(a.distanceDeltaKm!)})'
            : ' (Başlangıç)';
        sb.writeln(
          '• ${TrFormatters.shortDate(a.entry.recordedAt)} : ${TrFormatters.km(a.entry.odometerKm)}$deltaPart$photoBadge',
        );
      }
    }

    sb.writeln('============================================');
    return sb.toString();
  }
}
