import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:yakit_takip/core/l10n/l10n.dart';
import 'package:yakit_takip/domain/entities/app_user.dart';
import 'package:yakit_takip/domain/entities/expense_and_reminder.dart';
import 'package:yakit_takip/domain/entities/fuel_entry.dart';
import 'package:yakit_takip/domain/entities/vehicle.dart';
import 'package:yakit_takip/domain/services/fleet_report_builder.dart';

typedef Json = Map<String, Object?>;

/// Web sayfası ile konuşan işlevler. Değerler JSON metniyle taşınır; Dart
/// hataları sayfaya `{error}` olarak döner.
String encodeResult(Object? Function() run) {
  try {
    return jsonEncode(<String, Object?>{'ok': run()});
  } on AppException catch (e) {
    return jsonEncode(<String, Object?>{'error': e.message});
  }
}

Json parseJson(String raw) => jsonDecode(raw) as Json;

List<Json> maps(Object? raw) => <Json>[
  for (final Object? m in raw as List<Object?>? ?? const <Object?>[])
    m! as Json,
];

List<FuelEntry> fuelEntries(Object? raw) =>
    maps(raw).map(FuelEntry.fromMap).toList();
List<VehicleExpense> expenseList(Object? raw) =>
    maps(raw).map(VehicleExpense.fromMap).toList();
List<ServiceReminder> reminderList(Object? raw) =>
    maps(raw).map(ServiceReminder.fromMap).toList();
Vehicle vehicleOf(Object? raw) => Vehicle.fromMap(raw! as Json);

FleetReportData reportOf(Json p) => FleetReportBuilder.build(
  vehicles: <VehicleReportInput>[
    for (final Json v in maps(p['vehicles']))
      VehicleReportInput(
        vehicle: vehicleOf(v['vehicle']),
        entries: fuelEntries(v['entries']),
        expenses: expenseList(v['expenses']),
      ),
  ],
  period: switch (p['period']) {
    'lastMonth' => ReportPeriod.lastMonth(DateTime.now()),
    'year' => ReportPeriod.yearToDate(DateTime.now()),
    _ => ReportPeriod.thisMonth(DateTime.now()),
  },
  ownerName: p['ownerName']! as String,
);

void useLanguage(String code) =>
    L10n.current = AppLanguage.fromCode(code) ?? AppLanguage.turkish;

/// `globalThis[name]` altında bir nesne açar.
void expose(String name, Map<String, JSFunction> members) {
  final JSObject target = JSObject();
  members.forEach((String key, JSFunction f) => target[key] = f);
  globalContext[name] = target;
}
