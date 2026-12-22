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
