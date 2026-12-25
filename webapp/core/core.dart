import 'dart:js_interop';

import 'package:yakit_takip/core/config/app_config.dart';
import 'package:yakit_takip/core/formatters/tr_formatters.dart';
import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/core/validators/app_validators.dart';
import 'package:yakit_takip/core/validators/input_limits.dart';
import 'package:yakit_takip/core/validators/record_rules.dart';
import 'package:yakit_takip/domain/entities/app_release.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/entities/glovebox_profile.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/analytics_and_export_service.dart';
import 'package:yakit_takip/domain/services/backup_codec.dart';
import 'package:yakit_takip/domain/services/filled_stops.dart';
import 'package:yakit_takip/domain/services/fleet_report_builder.dart';
import 'package:yakit_takip/domain/services/fuel_analysis_engine.dart';
import 'package:yakit_takip/domain/services/privacy_policy.dart';
import 'package:yakit_takip/domain/services/release_notes.dart';
import 'package:yakit_takip/domain/services/trip_calculator.dart';
import 'package:yakit_takip/domain/services/vehicle_insights.dart';
import 'package:yakit_takip/domain/services/year_summary.dart';
import 'package:yakit_takip/domain/services/verified_vehicle_passport_service.dart';

import 'bridge.dart';

/// Mobil uygulamanın hesap, biçim ve çeviri kuralları; web aynısını kullanır.
void main() {
  expose('kontakCore', <String, JSFunction>{
    'call': _call.toJS,
    'tr': _tr.toJS,
    'trServer': trServer.toJS,
    'number': _number.toJS,
    'date': _date.toJS,
    'parse': _parse.toJS,
    'plate': TrFormatters.plate.toJS,
    'searchKey': TrFormatters.searchKey.toJS,
    'setLanguage': useLanguage.toJS,
  });
}

String _tr(String text, JSArray<JSString> args) =>
    tr(text, <Object?>[for (final JSString a in args.toDart) a.toDart]);

String _number(String kind, double v, String? unit) => switch (kind) {
  'integer' => TrFormatters.integer(v.round()),
  'km' => TrFormatters.km(v.round()),
  'money' => TrFormatters.currency(v),
  'unitPrice' => TrFormatters.unitPrice(v, unit: unit ?? 'L'),
  'volume' => '${TrFormatters.decimal(v)} ${unit ?? 'L'}',
  'per100' => TrFormatters.per100(v, unit: unit ?? 'L'),
  'costPerKm' => TrFormatters.costPerKm(v),
  'whole' => TrFormatters.decimal(v, fractionDigits: 0),
  _ => TrFormatters.decimal(v),
};

String _date(String kind, String iso) {
  final DateTime d = DateTime.parse(iso).toLocal();
  return switch (kind) {
    'dateTime' => TrFormatters.dateTime(d),
    'date' => TrFormatters.dateTime(d, includeTime: false),
    'month' => TrFormatters.monthYear(d),
    'shortMonth' => TrFormatters.shortMonth(d),
    _ => TrFormatters.shortDate(d),
  };
}

double? _parse(String kind, String raw) => kind == 'integer'
    ? TrFormatters.parseInteger(raw)?.toDouble()
    : TrFormatters.parseDecimal(raw);

String _call(String name, String payload) => encodeResult(() {
  final Json p = parseJson(payload);
  return switch (name) {
    'catalog' => _catalog(),
    'view' => _view(p),
    'fleet' => _fleet(p),
    'year' => _year(p),
    'budgetWarning' => _budgetWarning(p),
    'trip' => _trip(p),
    'password' => _password(p),
    'field' => _field(p),
    'fuelCheck' => _fuelCheck(p),
    'record' => RecordRules.check(p['kind']! as String, p['body']! as Json),
    'advance' => _advance(p),
    'csv' => _csv(p),
    'backup' => _backup(p),
    'parseCsv' => _parseCsv(p),
    'parseBackup' => _parseBackup(p),
    'importSummary' => ImportReport(
      imported: _int(p['imported']),
      duplicates: _int(p['duplicates']),
      rejected: _int(p['rejected']),
      format: p['format']! as String,
    ).summary,
    'passport' => _passportText(p),
    'report' => _report(reportOf(p)),
    'policy' => <String, Object?>{
      'date': kPrivacyPolicyDate.toIso8601String(),
      'contact': kPrivacyContactEmail,
      'sections': <Json>[
        for (final PolicySection s in privacyPolicy(L10n.current))
          <String, Object?>{'title': s.title, 'paragraphs': s.paragraphs},
      ],
    },
    _ => throw ArgumentError(name),
  };
});

int _int(Object? v) => (v! as num).toInt();
double? _num(Object? v) => (v as num?)?.toDouble();

Object? _catalog() {
  Json row(String code, String label) => <String, Object?>{
    'code': code,
    'label': label,
  };
  return <String, Object?>{
    'version': '$kAppVersion',
    'storeUrl': '${AppConfig.storeUrl(isIOS: false)}',
    'limits': InputLimits.all,
    'recordLimits': InputLimits.records,
    'releases': <Json>[
      for (final AppRelease r in appReleases)
        <String, Object?>{
          'version': '${r.version}',
          'date': r.date.toIso8601String(),
          'changes': <List<String>>[
            for (final (String a, String b) in r.changes) <String>[a, b],
          ],
        },
    ],
    'vehicleTypes': <Json>[
      for (final VehicleKind k in VehicleKind.values) row(k.code, k.label),
    ],
    'fuelTypes': <Json>[
      for (final FuelType f in FuelType.values)
        <String, Object?>{
          ...row(f.code, f.label),
          'unit': f.unitSymbol,
          'dual': f.isDualFuel,
        },
    ],
    'drivingConditions': <Json>[
      for (final DrivingCondition c in DrivingCondition.values)
        row(c.code, c.label),
    ],
    'expenseCategories': <Json>[
      for (final ExpenseCategory c in ExpenseCategory.values)
        <String, Object?>{
          ...row(c.code, c.label),
          'storedTitle': c.storedTitle(''),
        },
    ],
    'reminderTypes': <Json>[
      for (final ReminderType t in ReminderType.values)
        <String, Object?>{
          ...row(t.code, t.label),
          'storedTitle': t.storedTitle(''),
          'intervalKm': t.defaultIntervalKm,
          'intervalMonths': t.defaultIntervalMonths,
        },
    ],
    'tireSeasons': <Json>[
      for (final TireSeasonType s in TireSeasonType.values)
        row(s.code, s.label),
    ],
  };
}

Json _analyzed(AnalyzedFuelEntry a) => <String, Object?>{
  ...a.entry.toJson(),
  'hasPhoto': a.entry.odometerImagePath != null,
  'fuelSubTypeLabel': a.entry.fuelSubTypeLabel,
  'isBaseline': a.isBaseline,
  'distanceDeltaKm': a.distanceDeltaKm,
  'consumption': a.consumptionPer100Km,
  'consumptionDelta': a.consumptionDeltaPer100Km,
  'costPerKm': a.costPerKm,
  'costDelta': a.costDelta,
  'isPartialSpan': a.isAccumulatedPartialSpan,
  'isReserveCalc': a.isReserveToReserveCalc,
  'anomalies': <Json>[
    for (final FuelAnomalyFlag f in a.anomalies)
      <String, Object?>{
        'title': f.title,
        'detail': f.detail,
        'critical': f.severity == AnomalySeverity.critical,
      },
  ],
};

/// Bir aracın bütün ekranlarında gösterilen değerler.
Object? _view(Json p) {
  final Vehicle vehicle = vehicleOf(p['vehicle']);
  final List<FuelEntry> entries = fuelEntries(p['entries']);
  final List<VehicleExpense> expenses = expenseList(p['expenses']);
  final List<ServiceReminder> reminders = reminderList(p['reminders']);
  final List<AnalyzedFuelEntry> analyzed = FuelAnalysisEngine.analyzeEntries(
    entries,
    vehicleTankCapacityLiters: vehicle.tankCapacityLiters,
  );
  final VehicleFuelSummary s = FuelAnalysisEngine.summarize(
    entries,
    expenses: expenses,
    vehicleTankCapacityLiters: vehicle.tankCapacityLiters,
  );
  final int km = s.latestOdometerKm ?? vehicle.initialKm;
  final MonthPace? pace = VehicleInsights.monthPace(
    entries: entries,
    expenses: expenses,
  );
  final BudgetStatus? budget = VehicleInsights.budgetStatus(
    budget: vehicle.monthlyBudget,
    entries: entries,
    expenses: expenses,
  );
  final VerifiedPassportMetrics m =
      VerifiedVehiclePassportService.computeMetrics(
        vehicle: vehicle,
        analyzedEntries: analyzed,
        expenses: expenses,
      );
  final List<(ServiceReminder, ReminderStatus)> rows =
      <(ServiceReminder, ReminderStatus)>[
        for (final ServiceReminder r in reminders)
          (r, r.evaluate(currentOdometerKm: km)),
      ]..sort((a, b) => a.$2.urgencyDays.compareTo(b.$2.urgencyDays));
  return <String, Object?>{
    'currentKm': km,
    'summary': <String, Object?>{
      'entries': s.totalEntries,
      'distanceKm': s.totalTrackedDistanceKm,
      'liters': s.totalLiters,
      'fuelCost': s.totalCost,
      'expenseCost': s.totalExpensesCost,
      'uttsCost': s.uttsVerifiedCost,
      'uttsVat': s.uttsDeductibleVat,
      'uttsBase': s.uttsNetTaxBase,
      'consumption': s.averageConsumptionPer100Km,
      'estimated': s.isAverageEstimated,
      'cityConsumption': s.cityConsumptionPer100Km,
      'highwayConsumption': s.highwayConsumptionPer100Km,
      'costPerKm': s.averageCostPerKm,
      'ownershipPerKm': s.totalOwnershipCostPerKm,
    },
    'analyzed': analyzed.map(_analyzed).toList(),
    'expenses': <Json>[
      for (final VehicleExpense e in expenses)
        <String, Object?>{
          ...e.toJson(),
          'displayTitle': e.displayTitle,
          'categoryLabel': e.category.label,
          'hasPhoto': e.receiptImagePath != null,
        },
    ],
    'reminders': <Json>[
      for (final (ServiceReminder r, ReminderStatus st) in rows)
        <String, Object?>{
          ...r.toJson(),
          'displayTitle': r.displayTitle,
          'typeLabel': r.type.label,
          'status': st.summaryLabel,
          'overdue': st.isOverdue,
          'dueSoon': st.isDueSoon,
          'progress': VehicleInsights.reminderProgress(r, currentKm: km),
        },
    ],
    'months': <Json>[
      for (final MonthlyCostBucket b
          in AnalyticsAndExportService.buildLast6MonthsBuckets(
            entries: entries,
            expenses: expenses,
          ))
        <String, Object?>{
          'date': DateTime(b.year, b.month).toIso8601String(),
          'fuel': b.fuelCost,
          'expense': b.expenseCost,
        },
    ],
    'trend': <Json>[
      for (final ConsumptionTrendPoint t
          in AnalyticsAndExportService.buildConsumptionTrend(analyzed))
        <String, Object?>{
          'label': t.dateLabel,
          'km': t.odometerKm,
          'value': t.consumptionPer100Km,
        },
    ],
    'prices': <Json>[
      for (final FuelEntry e in VehicleInsights.paidPrices(
        analyzed,
        dualFuel: vehicle.fuelType.isDualFuel,
      ))
        <String, Object?>{
          'label': TrFormatters.dayMonth(e.recordedAt),
          'value': e.pricePerLiter,
        },
    ],
    'budget': budget == null
        ? null
        : <String, Object?>{
            'amount': budget.budget,
            'ratio': budget.ratio,
            'level': budget.level.name,
            'headline': budget.headline,
          },
    'years': YearSummary.years(entries: entries, expenses: expenses),
    'pace': pace == null
        ? null
        : <String, Object?>{'current': pace.current, 'previous': pace.previous},
    'shares': <Json>[
      for (final CostShare x in VehicleInsights.costShares(
        entries: entries,
        expenses: expenses,
      ))
        <String, Object?>{
          'category': x.category?.code,
          'label': x.label,
          'amount': x.amount,
          'share': x.share,
        },
    ],
    'rangeKm': VehicleInsights.fullTankRangeKm(
      tankLiters: vehicle.tankCapacityLiters,
      per100Km: s.averageConsumptionPer100Km,
    ),
    'stations': <Json>[
      for (final StationPerformanceSummary x
          in AnalyticsAndExportService.buildStationRankings(analyzed))
        <String, Object?>{
          'name': x.stationName,
          'fills': x.fillCount,
          'liters': x.totalLiters,
          'unitPrice': x.averageUnitPrice,
          'consumption': x.averageConsumptionPer100Km,
        },
    ],
    'drivers': <Json>[
      for (final DriverPerformanceSummary x
          in AnalyticsAndExportService.buildDriverRankings(analyzed))
        <String, Object?>{
          'name': x.driverLabel,
          'fills': x.fillCount,
          'distanceKm': x.totalDistanceKm,
          'liters': x.totalLiters,
          'cost': x.totalCost,
          'consumption': x.averageConsumptionPer100Km,
        },
    ],
    'passport': <String, Object?>{
      'logs': m.totalFuelLogs,
      'photoPercent': m.photoCoveragePercent,
      'ordered': m.isChronologyIntact,
      'cleanPercent': m.cleanAnomalyFreeRatioPercent,
      'firstKm': m.firstRecordedKm,
      'lastKm': m.latestRecordedKm,
      'spanKm': m.verifiedDistanceSpanKm,
      'maintenance': m.maintenanceRecordCount,
    },
  };
}

Object? _year(Json p) {
  final YearSummary? y = YearSummary.build(
    vehicle: vehicleOf(p['vehicle']),
    entries: fuelEntries(p['entries']),
    expenses: expenseList(p['expenses']),
    year: _num(p['year'])!.toInt(),
  );
  return y == null
      ? null
      : <String, Object?>{
          'year': y.year,
          'vehicleName': y.vehicleName,
          'distanceKm': y.distanceKm,
          'totalCost': y.totalCost,
          'lines': <List<String>>[
            for (final (String label, String value) in y.lines)
              <String>[label, value],
          ],
        };
}

/// Kayıttan sonra bütçe bir basamak ilerlediyse uyarı metni.
Object? _budgetWarning(Json p) {
  BudgetStatus? of(Object? rows) => VehicleInsights.budgetStatus(
    budget: vehicleOf(p['vehicle']).monthlyBudget,
    entries: fuelEntries((rows! as Json)['entries']),
    expenses: expenseList((rows as Json)['expenses']),
  );
  final BudgetStatus? before = of(p['before']);
  return before == null ? null : of(p['after'])!.warningAfter(before.level);
}

/// Hesaplayıcı: telefondaki formüllerin aynısı.
Object? _trip(Json p) {
  double d(String key) => _num(p[key])?.toDouble() ?? 0;
  final (String value, String note)? r = TripCalculator(
    consumption: d('cons'),
    price: d('price'),
    tank: d('tank'),
    tankPercent: d('percent'),
    distanceKm: d('distance').round(),
    passengers: d('passengers').round(),
    budget: d('budget'),
    hike: d('hike'),
    startKm: d('start').round(),
    endKm: d('end').round(),
    revenue: d('revenue'),
    extra: d('extra'),
    unit: p['unit']! as String,
  ).result(TripMode.values.byName(p['mode']! as String));
  return r == null ? null : <String>[r.$1, r.$2];
}

/// Araç listesindeki kısa özet.
Object? _fleet(Json p) => <Json>[
  for (final Json row in maps(p['vehicles']))
    () {
      final Vehicle v = vehicleOf(row['vehicle']);
      final VehicleFuelSummary s = FuelAnalysisEngine.summarize(
        fuelEntries(row['entries']),
        expenses: expenseList(row['expenses']),
        vehicleTankCapacityLiters: v.tankCapacityLiters,
      );
      final int km = s.latestOdometerKm ?? v.initialKm;
      return <String, Object?>{
        'vehicleId': v.id,
        'km': km,
        'distanceKm': s.totalTrackedDistanceKm,
        'liters': s.totalLiters,
        'fuelCost': s.totalCost,
        'expenseCost': s.totalExpensesCost,
        'consumption': s.averageConsumptionPer100Km,
        'overdue': reminderList(row['reminders'])
            .where(
              (ServiceReminder r) =>
                  !r.isCompleted && r.evaluate(currentOdometerKm: km).isOverdue,
            )
            .length,
      };
    }(),
];

Object? _password(Json p) {
  final PasswordCheckResult r = AppValidators.evaluatePassword(
    p['password']! as String,
    email: p['email'] as String?,
  );
  return <String, Object?>{
    'length': r.hasMinLength && r.hasMaxLength,
    'cases': r.hasUppercase && r.hasLowercase,
    'digitAndSymbol': r.hasDigit && r.hasSpecialChar,
    'error': r.firstErrorMessage,
  };
}

Object? _field(Json p) {
  final String v = p['value']! as String;
  return switch (p['kind']) {
    'name' => AppValidators.validateFullName(v),
    'email' => AppValidators.validateEmail(v),
    'password' => AppValidators.validatePassword(
      v,
      email: p['email'] as String?,
    ),
    'confirm' => AppValidators.validatePasswordConfirmation(
      v,
      p['password']! as String,
    ),
    _ => throw ArgumentError(p['kind']),
  };
}

Object? _fuelCheck(Json p) {
  final ChronologicalNeighbors n = FuelAnalysisEngine.findNeighbors(
    fuelEntries(p['entries']),
    DateTime.parse(p['recordedAt']! as String).toLocal(),
    excludeEntryId: p['excludeId'] as String?,
  );
  final String km = p['km']! as String;
  final String liters = p['liters']! as String;
  final String price = p['price']! as String;
  final String total = p['total']! as String;
  final SameStop sameStop = FilledStops(
    fuelEntries(p['entries']),
    excludeEntryId: p['excludeId'] as String?,
  ).at(TrFormatters.parseInteger(km), p['fuelSubType'] as String?);
  final FuelEntryValidationSummary s = AppValidators.validateFuelEntry(
    odometerKm: TrFormatters.parseInteger(km),
    liters: TrFormatters.parseDecimal(liters),
    pricePerLiter: TrFormatters.parseDecimal(price),
    totalCost: TrFormatters.parseDecimal(total),
    previousKm: n.previous?.odometerKm,
    nextKm: n.next?.odometerKm,
    sameStop: sameStop,
    initialKm: _num(p['initialKm'])?.toInt(),
    vehicleTankCapacityLiters: _num(p['tank']),
  );
  return <String, Object?>{
    'previousKm': n.previous?.odometerKm,
    'fields': <String, Object?>{
      'km': AppValidators.validateOdometerInput(
        km,
        previousKm: n.previous?.odometerKm,
        nextKm: n.next?.odometerKm,
        sameStop: sameStop,
      ),
      'liters': AppValidators.validateLitersInput(liters),
      'price': AppValidators.validateUnitPriceInput(price),
      'total': AppValidators.validateTotalCostInput(total),
    },
    'errors': s.hardErrors,
    'warnings': s.softWarnings,
  };
}

Object? _advance(Json p) {
  final ReminderAdvance a = ReminderAdvance.compute(
    reminder: ServiceReminder.fromMap(p['reminder']! as Json),
    currentOdometerKm: _int(p['currentKm']),
    now: DateTime.now(),
  );
  return <String, Object?>{
    'targetKm': a.targetKm,
    'targetDate': a.targetDate?.toUtc().toIso8601String(),
    'isCompleted': a.isCompleted,
  };
}

Object? _csv(Json p) {
  final Vehicle v = vehicleOf(p['vehicle']);
  return AnalyticsAndExportService.buildCsv(
    vehicle: v,
    analyzedEntries: FuelAnalysisEngine.analyzeEntries(
      fuelEntries(p['entries']),
      vehicleTankCapacityLiters: v.tankCapacityLiters,
    ),
    expenses: expenseList(p['expenses']),
  );
}

Object? _backup(Json p) => BackupFile(
  drivers: <Driver>[
    for (final Object? d in p['drivers']! as List<Object?>)
      Driver.fromMap(d! as Json),
  ],
  vehicles: <BackupVehicle>[
    for (final Json v in (p['vehicles']! as List<Object?>).cast<Json>())
      BackupVehicle(
        vehicle: vehicleOf(v['vehicle']),
        fuelEntries: fuelEntries(v['entries']),
        expenses: expenseList(v['expenses']),
        reminders: reminderList(v['reminders']),
        glovebox: v['glovebox'] == null
            ? null
            : VehicleGloveboxProfile.fromMap(v['glovebox']! as Json),
      ),
  ],
).encode();

Object? _parseCsv(Json p) {
  final CsvImportParseResult r =
      AnalyticsAndExportService.parseExternalCsvDetailed(p['text']! as String);
  return <String, Object?>{
    'format': r.detectedFormat,
    'skipped': r.skippedLines,
    'rows': <Json>[
      for (final ImportedFuelRow x in r.rows)
        <String, Object?>{
          'recordedAt': x.recordedAt.toUtc().toIso8601String(),
          'odometerKm': x.odometerKm,
          'liters': x.liters,
          'pricePerLiter': x.pricePerLiter,
          'totalCost': x.totalCost,
          'isFullTank': x.isFullTank,
          if (FuelType.fromCode(p['fuelType'] as String?).isDualFuel)
            'fuelSubType': x.fuelSubType,
          'stationName': x.stationName,
        },
    ],
  };
}

Object? _parseBackup(Json p) {
  final BackupFile b = BackupFile.parse(p['text']! as String);
  return <String, Object?>{
    'drivers': b.drivers.map((Driver d) => d.toJson()).toList(),
    'vehicles': <Json>[
      for (final BackupVehicle v in b.vehicles)
        <String, Object?>{
          'vehicle': v.vehicle.toJson(),
          'entries': v.fuelEntries.map((FuelEntry e) => e.toJson()).toList(),
          'expenses': v.expenses.map((VehicleExpense e) => e.toJson()).toList(),
          'reminders': v.reminders
              .map((ServiceReminder r) => r.toJson())
              .toList(),
          'glovebox': v.glovebox?.toDbMap(),
        },
    ],
    'invalid': b.invalidItems,
  };
}

Object? _passportText(Json p) {
  final Vehicle v = vehicleOf(p['vehicle']);
  final List<FuelEntry> entries = fuelEntries(p['entries']);
  final List<VehicleExpense> expenses = expenseList(p['expenses']);
  final Json? glovebox = p['glovebox'] as Json?;
  return VerifiedVehiclePassportService.generateShareableReport(
    vehicle: v,
    summary: FuelAnalysisEngine.summarize(
      entries,
      expenses: expenses,
      vehicleTankCapacityLiters: v.tankCapacityLiters,
    ),
    analyzedEntries: FuelAnalysisEngine.analyzeEntries(
      entries,
      vehicleTankCapacityLiters: v.tankCapacityLiters,
    ),
    expenses: expenses,
    glovebox: glovebox == null
        ? null
        : VehicleGloveboxProfile.fromMap(glovebox),
    hidePlate: p['hidePlate']! as bool,
    hideFinancialAmounts: p['hideAmounts']! as bool,
  );
}

Object? _report(FleetReportData d) => <String, Object?>{
  'empty': d.isEmpty,
  'distanceKm': d.totalDistanceKm,
  'liters': d.totalLiters,
  'fuelCost': d.totalFuelCost,
  'expenseCost': d.totalExpenseCost,
  'total': d.grandTotal,
};
