import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _FakeStore extends DataStore {
  _FakeStore(this.data) : super(Directory.systemTemp);

  CarData data;
  int saveCalls = 0;

  @override
  Future<CarData> load() async => CarData.fromJson(data.toJson());

  @override
  Future<void> save(CarData next) async {
    final validated = CarData.fromJson(next.toJson());
    data = validated;
    saveCalls++;
  }
}

CarData currentData({
  bool oil = true,
  bool insurance = true,
  String? plateNumber,
}) =>
    CarData.fromJson(<String, dynamic>{
      'schemaVersion': 1,
      'exportedAt': null,
      'plateNumber': plateNumber,
      'odometerMiles': 4321,
      'odometerUpdated': '2026-03-01',
      'oil': oil
          ? <String, dynamic>{
              'lastChangeDate': '2026-01-15',
              'mileageAtChange': 3500,
            }
          : null,
      'insurance': insurance
          ? <String, dynamic>{
              'allowanceMiles': 8000,
              'periodStartMileage': 3000,
              'periodStart': '2026-01-01',
              'periodEnd': '2027-01-01',
            }
          : null,
      'renewals': <String, dynamic>{
        'mot': null,
        'permit': null,
      },
    });

Map<String, dynamic> backupJson({
  int odometer = 5000,
  int schemaVersion = 1,
  String exportedAt = '2026-03-09',
  bool oil = true,
  bool insurance = true,
  int oilMileage = 4200,
  int insuranceAllowance = 9000,
  int insuranceStartMileage = 4100,
  bool includePlate = false,
  String? plateNumber,
}) =>
    <String, dynamic>{
      'schemaVersion': schemaVersion,
      'exportedAt': exportedAt,
      if (includePlate) 'plateNumber': plateNumber,
      'odometerMiles': odometer,
      'odometerUpdated': '2026-03-09',
      'oil': oil
          ? <String, dynamic>{
              'lastChangeDate': '2026-02-01',
              'mileageAtChange': oilMileage,
            }
          : null,
      'insurance': insurance
          ? <String, dynamic>{
              'allowanceMiles': insuranceAllowance,
              'periodStartMileage': insuranceStartMileage,
              'periodStart': '2026-02-01',
              'periodEnd': '2027-02-01',
            }
          : null,
      'renewals': <String, dynamic>{
        'mot': '2027-01-01',
        'permit': null,
      },
    };

void main() {
  Future<void> pumpHome(
    WidgetTester tester,
    _FakeStore store,
    Future<String?> Function() importBackup,
  ) async {
    await tester.pumpWidget(MaterialApp(
      home: HomeScreen(store: store, importBackup: importBackup),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> openRestore(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final yourData = find.descendant(
      of: find.byType(Dialog),
      matching: find.text('Your data'),
    );
    await tester.ensureVisible(yourData);
    await tester.pumpAndSettle();
    await tester.tap(yourData);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore from backup'));
    await tester.pumpAndSettle();
  }

  testWidgets('restore preview formats export date and shows both figure sets',
      (tester) async {
    final store = _FakeStore(currentData());
    await pumpHome(tester, store, () async => jsonEncode(backupJson()));

    await openRestore(tester);

    expect(find.text('Export date: 09/03/2026'), findsOneWidget);
    expect(find.textContaining('2026-03-09'), findsNothing);
    expect(find.text('5,000 → 4,321'), findsOneWidget);
    expect(find.text('4,200 → 4,179'), findsOneWidget);
    expect(find.text('8,100 → 6,679'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.saveCalls, 0);
  });

  testWidgets('restore preview shows Not set for absent oil or insurance records',
      (tester) async {
    final store = _FakeStore(currentData(oil: false, insurance: true));
    final backup = backupJson(
      odometer: 250,
      oil: true,
      oilMileage: 200,
      insurance: false,
    );
    await pumpHome(tester, store, () async => jsonEncode(backup));

    await openRestore(tester);

    expect(find.text('4,950 → Not set'), findsOneWidget);
    expect(find.text('Not set → 6,679'), findsOneWidget);
  });

  testWidgets('corrupt backup shows concise reason with retry and close actions',
      (tester) async {
    final store = _FakeStore(currentData());
    final before = store.data.toJson();
    await pumpHome(tester, store, () async => '{not valid json');

    await openRestore(tester);

    expect(find.text('Invalid backup file'), findsOneWidget);
    expect(find.text('The backup file is not valid JSON.'), findsOneWidget);
    expect(find.text('Try another file'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);
    expect(store.saveCalls, 0);
    expect(store.data.toJson(), before);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(find.text('Invalid backup file'), findsNothing);
    expect(find.text('4,321'), findsOneWidget);
    expect(store.saveCalls, 0);
    expect(store.data.toJson(), before);
  });

  testWidgets('wrong schema reason is preserved and Try another file reopens picker',
      (tester) async {
    final store = _FakeStore(currentData());
    final before = store.data.toJson();
    var calls = 0;
    final payloads = <String>[
      jsonEncode(backupJson(schemaVersion: 2)),
      jsonEncode(backupJson()),
    ];
    await pumpHome(tester, store, () async {
      final payload = payloads[calls++];
      return payload;
    });

    await openRestore(tester);

    expect(find.text('Unsupported schema version 2'), findsOneWidget);
    expect(calls, 1);
    expect(store.saveCalls, 0);
    expect(store.data.toJson(), before);

    await tester.tap(find.text('Try another file'));
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(find.text('Export date: 09/03/2026'), findsOneWidget);
    expect(find.text('Restore'), findsOneWidget);
    expect(store.saveCalls, 0);

    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();

    expect(store.saveCalls, 1);
    expect(store.data.odometerMiles, 5000);
    expect(find.text('Restored'), findsOneWidget);
    expect(find.text('5,000'), findsOneWidget);
  });

  testWidgets('backup odometer below saved card readings reports each reason',
      (tester) async {
    final store = _FakeStore(currentData());
    final before = store.data.toJson();
    var calls = 0;
    final payloads = <String>[
      jsonEncode(backupJson(
        odometer: 100,
        oilMileage: 200,
        insurance: false,
      )),
      jsonEncode(backupJson(
        odometer: 100,
        oil: false,
        insuranceStartMileage: 200,
      )),
    ];
    await pumpHome(tester, store, () async => payloads[calls++]);

    await openRestore(tester);
    expect(find.text('Odometer is below the oil-change reading'), findsOneWidget);
    expect(store.saveCalls, 0);

    await tester.tap(find.text('Try another file'));
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(
      find.text('Odometer is below the insurance start reading'),
      findsOneWidget,
    );
    expect(store.saveCalls, 0);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(store.data.toJson(), before);
  });

  testWidgets('restore preview shows plate changes and restores normalized value',
      (tester) async {
    final store = _FakeStore(currentData(plateNumber: 'Old 34'));
    final before = store.data.toJson();
    await pumpHome(
      tester,
      store,
      () async => jsonEncode(
        backupJson(includePlate: true, plateNumber: '  Ab 12-Cd  '),
      ),
    );

    await openRestore(tester);

    expect(find.text('Number plate'), findsOneWidget);
    expect(find.text('Ab 12-Cd → Old 34'), findsOneWidget);
    expect(store.saveCalls, 0);

    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();

    expect(store.saveCalls, 1);
    expect(store.data.plateNumber, 'Ab 12-Cd');
    expect(store.data.odometerMiles, 5000);
    expect(find.text('Restored'), findsOneWidget);
    expect(store.data.toJson(), isNot(before));
  });

  testWidgets('old backup without plate shows clearing and restores unset plate',
      (tester) async {
    final store = _FakeStore(currentData(plateNumber: 'Old 34'));
    await pumpHome(tester, store, () async => jsonEncode(backupJson()));

    await openRestore(tester);

    expect(find.text('Number plate'), findsOneWidget);
    expect(find.text('Not set → Old 34'), findsOneWidget);
    expect(store.saveCalls, 0);

    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();

    expect(store.saveCalls, 1);
    expect(store.data.plateNumber, isNull);
    expect(store.data.toJson()['plateNumber'], isNull);
    expect(find.text('Restored'), findsOneWidget);
  });

  testWidgets('restore preview hides plate row when both sides are unset',
      (tester) async {
    final store = _FakeStore(currentData());
    await pumpHome(tester, store, () async => jsonEncode(backupJson()));

    await openRestore(tester);

    expect(find.text('Number plate'), findsNothing);
    expect(find.text('Not set → Not set'), findsNothing);
  });

  testWidgets('picker cancellation stays Restore cancelled', (tester) async {
    final store = _FakeStore(currentData());
    await pumpHome(tester, store, () async => null);

    await openRestore(tester);

    expect(find.text('Restore cancelled'), findsOneWidget);
    expect(find.text('Invalid backup file'), findsNothing);
    expect(store.saveCalls, 0);
  });

  testWidgets('read errors are shown as errors, not cancellations', (tester) async {
    final store = _FakeStore(currentData());
    await pumpHome(
      tester,
      store,
      () async => throw PlatformException(
        code: 'IO_ERROR',
        message: 'raw path C:\\secret\\backup.json',
      ),
    );

    await openRestore(tester);

    expect(
      find.text(
        'Could not read the backup file. Nothing was changed. Please try again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Restore cancelled'), findsNothing);
    expect(find.textContaining('secret'), findsNothing);
    expect(store.saveCalls, 0);
  });
}
