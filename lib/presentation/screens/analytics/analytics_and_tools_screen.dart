import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/formatters/tr_formatters.dart';
import '../../../domain/entities/fuel_entry.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/services/analytics_and_export_service.dart';
import '../../../domain/services/vehicle_insights.dart';
import '../../providers/fleet_provider.dart';
import '../../widgets/cards.dart';
import '../../widgets/kontak_widgets.dart';
import '../../widgets/wide_layout.dart';
import '../../widgets/year_card.dart';
import '../reports/data_portability_card.dart';
import '../reports/pdf_report_card.dart';
import '../vehicles/vehicle_form_sheet.dart';
import 'calculator_view.dart';
import 'report_charts.dart';

enum _Tab { report, calculator, transfer }

class AnalyticsAndToolsView extends ConsumerStatefulWidget {
  const AnalyticsAndToolsView({super.key});

  @override
  ConsumerState<AnalyticsAndToolsView> createState() =>
      _AnalyticsAndToolsViewState();
}

class _AnalyticsAndToolsViewState extends ConsumerState<AnalyticsAndToolsView> {
  _Tab _tab = _Tab.report;

  @override
  Widget build(BuildContext context) {
    final FleetState fleet = ref.watch(fleetControllerProvider);
    final Vehicle? vehicle = fleet.selectedVehicle;

    if (vehicle == null) {
      return KontakEmptyState(
        title: tr('Araç yok'),
        actionLabel: tr('Araç ekle'),
        onAction: () => showAddVehicleSheet(context),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KontakPageTabs<_Tab>(
          selected: _tab,
          onChanged: (_Tab next) => setState(() => _tab = next),
          options: <KontakTabOption<_Tab>>[
            KontakTabOption<_Tab>(value: _Tab.report, label: tr('Grafikler')),
            KontakTabOption<_Tab>(value: _Tab.calculator, label: tr('Hesapla')),
            KontakTabOption<_Tab>(value: _Tab.transfer, label: tr('Aktar')),
          ],
        ),
        Expanded(
          child: switch (_tab) {
            _Tab.report => _ReportView(fleet: fleet, vehicle: vehicle),
            _Tab.calculator => CalculatorView(
              // Yazılmış sayılar eski dilin ayracıyla kalmasın
              key: ValueKey<AppLanguage>(L10n.current),
              fleet: fleet,
            ),
            _Tab.transfer => ListView(
              padding: tabListPadding(context),
              children: <Widget>[
                PdfReportSection(vehicleCount: fleet.vehicles.length),
                DataPortabilitySection(vehicle: vehicle),
              ],
            ),
          },
        ),
      ],
    );
  }
}

class _ReportView extends StatelessWidget {
  const _ReportView({required this.fleet, required this.vehicle});

  final FleetState fleet;
  final Vehicle vehicle;

  @override
  Widget build(BuildContext context) {
    if (fleet.isLoading && fleet.entries.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (fleet.entries.isEmpty && fleet.expenses.isEmpty) {
      return KontakEmptyState(
        icon: Icons.bar_chart,
        title: tr('Henüz kayıt yok'),
      );
    }

    final VehicleFuelSummary s = fleet.summary;
    final String unit = vehicle.fuelType.unitSymbol;
    final List<StationPerformanceSummary> stations =
        AnalyticsAndExportService.buildStationRankings(fleet.analyzedEntries);
    final List<DriverPerformanceSummary> drivers =
        AnalyticsAndExportService.buildDriverRankings(fleet.analyzedEntries);
    final List<FuelEntry> prices = VehicleInsights.paidPrices(
      fleet.analyzedEntries,
      dualFuel: vehicle.fuelType.isDualFuel,
    );
    final List<CostShare> shares = VehicleInsights.costShares(
      entries: fleet.entries,
      expenses: fleet.expenses,
    );
    String per100(double v) => TrFormatters.per100(v, unit: unit);

    final List<Widget> split = <Widget>[
      if (s.cityConsumptionPer100Km != null)
        LedgerRow(
          label: tr('Şehir içi'),
          value: per100(s.cityConsumptionPer100Km!),
        ),
      if (s.highwayConsumptionPer100Km != null)
        LedgerRow(
          label: tr('Uzun yol'),
          value: per100(s.highwayConsumptionPer100Km!),
        ),
      if (s.uttsVerifiedCost > 0)
        LedgerRow(
          label: tr('UTTS indirilebilir KDV'),
          value: TrFormatters.currency(s.uttsDeductibleVat),
        ),
    ];

    return ListView(
      // Araç değişince grafik seçimi sıfırlansın
      key: ValueKey<String>(vehicle.id),
      padding: tabListPadding(context),
      children: <Widget>[
        YearSection(
          vehicle: vehicle,
          entries: fleet.entries,
          expenses: fleet.expenses,
        ),
        Section(
          title: tr('Aylık gider'),
          children: <Widget>[
            MonthlyCostChart(
              buckets: AnalyticsAndExportService.buildLast6MonthsBuckets(
                entries: fleet.entries,
                expenses: fleet.expenses,
              ),
            ),
          ],
        ),
        if (fleet.entries.isNotEmpty)
          Section(
            title: tr('Tüketim'),
            children: <Widget>[
              TrendChart(
                points: <(String, double)>[
                  for (final ConsumptionTrendPoint p
                      in AnalyticsAndExportService.buildConsumptionTrend(
                        fleet.analyzedEntries,
                      ))
                    (p.dateLabel, p.consumptionPer100Km),
                ],
                average: s.averageConsumptionPer100Km,
                format: per100,
              ),
              ...split,
            ],
          )
        else if (split.isNotEmpty)
          Section(children: split),
        if (prices.isNotEmpty)
          Section(
            title: tr('Ödenen birim fiyat'),
            children: <Widget>[
              TrendChart(
                expense: true,
                points: <(String, double)>[
                  for (final FuelEntry e in prices)
                    (TrFormatters.dayMonth(e.recordedAt), e.pricePerLiter),
                ],
                average:
                    prices.fold<double>(
                      0,
                      (double a, FuelEntry e) => a + e.pricePerLiter,
                    ) /
                    prices.length,
                format: (double v) => TrFormatters.unitPrice(v, unit: unit),
              ),
            ],
          ),
        if (shares.length > 1)
          Section(
            title: tr('Gider dağılımı'),
            children: <Widget>[
              for (final CostShare x in shares)
                ShareRow(x, total: s.totalCost + s.totalExpensesCost),
            ],
          ),
        if (stations.isNotEmpty)
          Section(
            title: tr('İstasyonlar'),
            children: <Widget>[
              for (final StationPerformanceSummary st in stations)
                LedgerRow(
                  label: st.stationName,
                  note: tr('{0} dolum, ort. {1}', <Object?>[
                    st.fillCount,
                    TrFormatters.unitPrice(st.averageUnitPrice, unit: unit),
                  ]),
                  value: st.averageConsumptionPer100Km == null
                      ? null
                      : per100(st.averageConsumptionPer100Km!),
                ),
            ],
          ),
        if (drivers.length > 1 ||
            (drivers.length == 1 &&
                drivers.first.driverLabel != tr('Şahsi (Kendim)')))
          Section(
            title: tr('Sürücüler'),
            children: <Widget>[
              for (final DriverPerformanceSummary d in drivers)
                LedgerRow(
                  label: d.driverLabel,
                  note: <String>[
                    TrFormatters.km(d.totalDistanceKm),
                    if (d.averageConsumptionPer100Km != null)
                      per100(d.averageConsumptionPer100Km!),
                  ].join(', '),
                  value: TrFormatters.currency(d.totalCost),
                ),
            ],
          ),
      ],
    );
  }
}
