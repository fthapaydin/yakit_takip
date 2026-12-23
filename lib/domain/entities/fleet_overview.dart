import '../services/fuel_analysis_engine.dart';
import 'expense_and_reminder.dart';
import 'fuel_entry.dart';
import 'vehicle.dart';

class VehicleFleetMetric {
  const VehicleFleetMetric({
    required this.vehicle,
    required this.entryCount,
    required this.latestOdometerKm,
    required this.totalDistanceKm,
    required this.totalLiters,
    required this.totalFuelCost,
    required this.totalExpenseCost,
    this.lastDistanceDeltaKm,
    this.averageConsumptionPer100Km,
    this.lastDriverName,
    this.lastRecordedAt,
    this.activeReminderCount = 0,
    this.overdueReminderCount = 0,
  });

  factory VehicleFleetMetric.from(
    Vehicle vehicle, {
    required List<FuelEntry> entries,
    required List<VehicleExpense> expenses,
    required List<ServiceReminder> reminders,
  }) {
    final VehicleFuelSummary s = FuelAnalysisEngine.summarize(
      entries,
      expenses: expenses,
      vehicleTankCapacityLiters: vehicle.tankCapacityLiters,
    );
    final int km = s.latestOdometerKm ?? vehicle.initialKm;
    final List<ServiceReminder> active = <ServiceReminder>[
      for (final ServiceReminder r in reminders)
        if (!r.isCompleted) r,
    ];
    String? driver;
    for (final FuelEntry e in FuelAnalysisEngine.sortChronologically(entries)) {
      driver = e.driverName ?? driver;
    }
    return VehicleFleetMetric(
      vehicle: vehicle,
      entryCount: s.totalEntries,
      latestOdometerKm: km,
      totalDistanceKm: s.totalTrackedDistanceKm,
      totalLiters: s.totalLiters,
      totalFuelCost: s.totalCost,
      totalExpenseCost: s.totalExpensesCost,
      lastDistanceDeltaKm: s.latestAnalyzed?.distanceDeltaKm,
      averageConsumptionPer100Km: s.averageConsumptionPer100Km,
      lastDriverName: driver,
      lastRecordedAt: s.latestAnalyzed?.entry.recordedAt,
      activeReminderCount: active.length,
      overdueReminderCount: active
          .where(
            (ServiceReminder r) => r.evaluate(currentOdometerKm: km).isOverdue,
          )
          .length,
    );
  }

  final Vehicle vehicle;
  final int entryCount;
  final int latestOdometerKm;
  final int? lastDistanceDeltaKm;
  final int totalDistanceKm;
  final double totalLiters;
  final double totalFuelCost;
  final double totalExpenseCost;
  final double? averageConsumptionPer100Km;
  final String? lastDriverName;
  final DateTime? lastRecordedAt;
  final int activeReminderCount;
  final int overdueReminderCount;

  double get grandTotalCost => totalFuelCost + totalExpenseCost;

  double? get fuelCostPerKm =>
      totalDistanceKm > 0 ? (totalFuelCost / totalDistanceKm) : null;

  bool get hasOverdueAlert => overdueReminderCount > 0;
}

class FleetOverviewSummary {
  const FleetOverviewSummary({
    this.vehicleMetrics = const <VehicleFleetMetric>[],
  });

  final List<VehicleFleetMetric> vehicleMetrics;

  int get vehicleCount => vehicleMetrics.length;

  int get totalEntries => vehicleMetrics.fold<int>(
    0,
    (int sum, VehicleFleetMetric m) => sum + m.entryCount,
  );

  int get totalFleetDistanceKm => vehicleMetrics.fold<int>(
    0,
    (int sum, VehicleFleetMetric m) => sum + m.totalDistanceKm,
  );

  double get totalFleetLiters => vehicleMetrics.fold<double>(
    0.0,
    (double sum, VehicleFleetMetric m) => sum + m.totalLiters,
  );

  double get totalFleetFuelCost => vehicleMetrics.fold<double>(
    0.0,
    (double sum, VehicleFleetMetric m) => sum + m.totalFuelCost,
  );

  double get totalFleetExpenseCost => vehicleMetrics.fold<double>(
    0.0,
    (double sum, VehicleFleetMetric m) => sum + m.totalExpenseCost,
  );

  double get grandTotalFleetCost => totalFleetFuelCost + totalFleetExpenseCost;

  int get vehiclesWithAlertsCount =>
      vehicleMetrics.where((VehicleFleetMetric m) => m.hasOverdueAlert).length;

  VehicleFleetMetric? metricForVehicle(String vehicleId) {
    for (final VehicleFleetMetric m in vehicleMetrics) {
      if (m.vehicle.id == vehicleId) return m;
    }
    return null;
  }
}
