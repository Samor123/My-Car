import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/calc.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _MemoryStore extends DataStore {
  _MemoryStore(this.data) : super(Directory.systemTemp);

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

Map<String, dynamic> boundaryJson() => <String, dynamic>{
      'schemaVersion': 1,
      'exportedAt': '2026-02-01',
      'plateNumber': null,
      'odometerMiles': maxMiles,
      'odometerUpdated': '2026-02-01',
      'oil': <String, dynamic>{
        'lastChangeDate': '2026-01-10',
        'mileageAtChange': maxMiles,
      },
      'insurance': <String, dynamic>{
        'allowanceMiles': maxMiles,
        'periodStartMileage': maxMiles,
        'periodStart': '2026-01-01',
        'periodEnd': '2027-01-01',
      },
      'renewals': <String, dynamic>{
        'mot': '2027-01-01',
        'permit': null,
      },
    };

void main() {
  test('parseMiles accepts maxMiles and rejects larger values clearly', () {
    expect(CarData.parseMiles('9,999,999'), maxMiles);
    expect(
      () => CarData.parseMiles('10,000,000'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          'Miles cannot exceed 9,999,999',
        ),
      ),
    );
    expect(
      () => CarData.parseMiles('999999999999999999999999'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          'Miles cannot exceed 9,999,999',
        ),
      ),
    );
    expect(
      () => CarData.parseMiles('-999999999999999999999999'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          'Miles cannot be negative',
        ),
      ),
    );
  });

  test('backup parsing accepts boundary values and round-trips', () async {
    final parsed = CarData.fromJson(boundaryJson());
    expect(parsed.odometerMiles, maxMiles);
    expect(parsed.oil!.mileageAtChange, maxMiles);
    expect(parsed.insurance!.allowanceMiles, maxMiles);
    expect(parsed.insurance!.periodStartMileage, maxMiles);
    expect(jsonDecode(jsonEncode(parsed.toJson())), boundaryJson());

    final dir = await Directory.systemTemp.createTemp('mycar_bounds_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final store = DataStore(dir);
    await store.save(parsed);
    expect((await store.load()).toJson(), parsed.toJson());
  });

  group('backup parsing rejects 10,000,000 in every numeric field', () {
    final mutations = <String, void Function(Map<String, dynamic>)>{
      'odometerMiles': (json) => json['odometerMiles'] = 10000000,
      'oil.mileageAtChange': (json) =>
          (json['oil'] as Map<String, dynamic>)['mileageAtChange'] = 10000000,
      'insurance.allowanceMiles': (json) =>
          (json['insurance'] as Map<String, dynamic>)['allowanceMiles'] = 10000000,
      'insurance.periodStartMileage': (json) =>
          (json['insurance'] as Map<String, dynamic>)['periodStartMileage'] = 10000000,
    };

    for (final entry in mutations.entries) {
      test(entry.key, () {
        final json = boundaryJson();
        entry.value(json);
        expect(
          () => CarData.fromJson(json),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('cannot exceed 9,999,999'),
            ),
          ),
        );
      });
    }
  });

  test('DataStore refuses out-of-range values without overwriting valid data',
      () async {
    final dir = await Directory.systemTemp.createTemp('mycar_bounds_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final store = DataStore(dir);
    final good = CarData.fromJson(boundaryJson());
    await store.save(good);
    final before = await File('${dir.path}/data.json').readAsString();

    await expectLater(
      store.save(good.copyWith(odometerMiles: 10000000)),
      throwsFormatException,
    );
    expect(await File('${dir.path}/data.json').readAsString(), before);
    expect((await store.load()).toJson(), good.toJson());
  });

  test('max values keep derived sums positive and correctly formatted', () {
    expect(oilDueMiles(maxMiles), 10004999);
    expect(formatThousands(oilDueMiles(maxMiles)), '10,004,999');
    expect(insuranceLimitMiles(maxMiles, maxMiles), 19999998);
    expect(formatThousands(insuranceLimitMiles(maxMiles, maxMiles)), '19,999,998');
  });

  Future<void> pumpHome(WidgetTester tester, _MemoryStore store) async {
    await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
    await tester.pumpAndSettle();
  }

  Future<void> openSettingsTile(WidgetTester tester, String title) async {
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final tile = find.descendant(of: find.byType(Dialog), matching: find.text(title));
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
  }

  testWidgets('update reading form accepts 9,999,999 and rejects 10,000,000',
      (tester) async {
    final store = _MemoryStore(CarData.empty());
    await pumpHome(tester, store);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update reading'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '10000000');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Miles cannot exceed 9,999,999'), findsOneWidget);
    expect(store.data.odometerMiles, 0);
    expect(store.saveCalls, 0);

    await tester.enterText(find.byType(TextField), '9,999,999');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Miles cannot exceed 9,999,999'), findsNothing);
    expect(store.data.odometerMiles, maxMiles);
    expect(store.saveCalls, 1);
    expect(find.text('9,999,999'), findsOneWidget);
  });

  testWidgets('oil change form accepts 9,999,999 and rejects 10,000,000',
      (tester) async {
    final store = _MemoryStore(CarData.fromJson(<String, dynamic>{
      'schemaVersion': 1,
      'odometerMiles': maxMiles,
    }));
    await pumpHome(tester, store);

    await openSettingsTile(tester, 'Oil change');
    await tester.enterText(find.byType(TextField).at(1), '10000000');
    await tester.tap(find.text('Save oil change'));
    await tester.pumpAndSettle();
    expect(find.text('Miles cannot exceed 9,999,999'), findsOneWidget);
    expect(store.data.oil, isNull);
    expect(store.saveCalls, 0);

    await tester.enterText(find.byType(TextField).at(1), '9,999,999');
    await tester.tap(find.text('Save oil change'));
    await tester.pumpAndSettle();
    expect(find.text('Miles cannot exceed 9,999,999'), findsNothing);
    expect(store.data.oil!.mileageAtChange, maxMiles);
    expect(store.saveCalls, 1);
  });

  testWidgets('insurance form accepts 9,999,999 and rejects 10,000,000',
      (tester) async {
    final store = _MemoryStore(CarData.fromJson(<String, dynamic>{
      'schemaVersion': 1,
      'odometerMiles': maxMiles,
    }));
    await pumpHome(tester, store);

    await openSettingsTile(tester, 'Insurance allowance');

    await tester.enterText(find.byType(TextField).at(0), '10000000');
    await tester.enterText(find.byType(TextField).at(1), '9,999,999');
    await tester.tap(find.text('Save insurance'));
    await tester.pumpAndSettle();
    expect(find.text('Miles cannot exceed 9,999,999'), findsOneWidget);
    expect(store.data.insurance, isNull);

    await tester.enterText(find.byType(TextField).at(0), '9,999,999');
    await tester.enterText(find.byType(TextField).at(1), '10000000');
    await tester.tap(find.text('Save insurance'));
    await tester.pumpAndSettle();
    expect(find.text('Miles cannot exceed 9,999,999'), findsOneWidget);
    expect(store.data.insurance, isNull);
    expect(store.saveCalls, 0);

    await tester.enterText(find.byType(TextField).at(0), '9,999,999');
    await tester.enterText(find.byType(TextField).at(1), '9,999,999');
    final endDateField = find.byType(TextField).at(3);
    await tester.ensureVisible(endDateField);
    await tester.pumpAndSettle();
    await tester.tap(endDateField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save insurance'));
    await tester.pumpAndSettle();
    expect(find.text('Miles cannot exceed 9,999,999'), findsNothing);
    expect(store.data.insurance!.allowanceMiles, maxMiles);
    expect(store.data.insurance!.periodStartMileage, maxMiles);
    expect(store.saveCalls, 1);
  });

  testWidgets('max values render derived due and limit sums as positive',
      (tester) async {
    final store = _MemoryStore(CarData.fromJson(boundaryJson()));
    await pumpHome(tester, store);

    await tester.tap(find.byIcon(Icons.expand_more).first);
    await tester.pumpAndSettle();
    expect(find.text('Due at 10,004,999 miles'), findsOneWidget);

    await tester.ensureVisible(find.byIcon(Icons.expand_more));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.expand_more));
    await tester.pumpAndSettle();
    expect(find.text('Limit at 19,999,998 miles'), findsOneWidget);
  });
}
