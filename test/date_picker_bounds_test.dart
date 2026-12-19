import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/calc.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _MemStore extends DataStore {
  _MemStore(this.data) : super(Directory.systemTemp);

  CarData data;

  @override
  Future<CarData> load() async => CarData.fromJson(data.toJson());
}

void main() {
  test('calendar day helper steps across month, leap and year boundaries', () {
    expect(addCalendarDays(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 1));
    expect(addCalendarDays(DateTime(2026, 12, 31), 1), DateTime(2027, 1, 1));
    expect(addCalendarDays(DateTime(2027, 3, 1), -1), DateTime(2027, 2, 28));
    expect(addCalendarDays(DateTime(2028, 3, 1), -1), DateTime(2028, 2, 29));
    expect(addCalendarDays(DateTime(2026, 1, 1), 365), DateTime(2027, 1, 1));
    expect(addCalendarDays(DateTime(2100, 12, 31), 1), DateTime(2101, 1, 1));
  });

  test('calendar day helper returns date-only values without time drift', () {
    final stepped = addCalendarDays(DateTime(2026, 1, 1, 23, 59), 1);
    expect(stepped, DateTime(2026, 1, 2));
    expect(stepped.hour, 0);
    expect(stepped.minute, 0);
  });

  test('date range clamp keeps initial dates inside picker bounds', () {
    final first = DateTime(1900);
    final last = DateTime(2100, 12, 31);
    expect(clampDateToRange(DateTime(2026, 6, 15), first, last), DateTime(2026, 6, 15));
    expect(clampDateToRange(DateTime(1800, 1, 1), first, last), DateTime(1900));
    expect(
      clampDateToRange(DateTime(2200, 1, 1), first, last),
      DateTime(2100, 12, 31),
    );
    expect(
      clampDateToRange(DateTime(2026, 6, 15, 13, 45), first, last),
      DateTime(2026, 6, 15),
    );
  });

  Future<void> openInsuranceDialog(
    WidgetTester tester, {
    required int currentOdometer,
    required DateTime today,
    InsuranceData? insurance,
  }) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => InsuranceSetupDialog(
                  currentOdometer: currentOdometer,
                  today: today,
                  insurance: insurance,
                ),
              ),
              child: const Text('Open insurance'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open insurance'));
    await tester.pumpAndSettle();
  }

  String fieldText(WidgetTester tester, int index) =>
      tester.widget<TextField>(find.byType(TextField).at(index)).controller!.text;

  Future<void> tapField(WidgetTester tester, int index) async {
    final field = find.byType(TextField).at(index);
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    await tester.tap(field);
    await tester.pumpAndSettle();
  }

  testWidgets('insurance end picker stays selectable after a start at the upper bound',
      (tester) async {
    await openInsuranceDialog(
      tester,
      currentOdometer: 0,
      today: DateTime(2100, 12, 31),
      insurance: InsuranceData(
        allowanceMiles: 6000,
        periodStartMileage: 0,
        periodStart: DateTime(2100, 12, 31),
        periodEnd: DateTime(2101, 1, 1),
      ),
    );

    await tapField(tester, 3);
    expect(tester.takeException(), isNull);
    expect(find.text('OK'), findsOneWidget);

    await tester.tap(find.text('15'));
    await tester.pump();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(fieldText(tester, 3), '15 / 01 / 2101');
  });

  testWidgets('out-of-range stored start date is clamped in the picker',
      (tester) async {
    await openInsuranceDialog(
      tester,
      currentOdometer: 0,
      today: DateTime(2026, 1, 15),
      insurance: InsuranceData(
        allowanceMiles: 6000,
        periodStartMileage: 0,
        periodStart: DateTime(2200, 1, 1),
        periodEnd: DateTime(2200, 1, 2),
      ),
    );

    await tapField(tester, 2);

    expect(tester.takeException(), isNull);
    expect(find.text('OK'), findsOneWidget);
  });

  testWidgets('changing insurance start to the end date clears the end date',
      (tester) async {
    await openInsuranceDialog(
      tester,
      currentOdometer: 1000,
      today: DateTime(2026, 1, 10),
      insurance: InsuranceData(
        allowanceMiles: 6000,
        periodStartMileage: 900,
        periodStart: DateTime(2026, 1, 10),
        periodEnd: DateTime(2026, 1, 20),
      ),
    );

    await tapField(tester, 2);
    await tester.tap(find.text('20'));
    await tester.pump();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(fieldText(tester, 2), '20 / 01 / 2026');
    expect(fieldText(tester, 3), '');

    await tester.tap(find.text('Save insurance'));
    await tester.pump();
    expect(find.text('Period end date is required'), findsOneWidget);
  });

  testWidgets('changing insurance start to an earlier date keeps a valid end date',
      (tester) async {
    await openInsuranceDialog(
      tester,
      currentOdometer: 1000,
      today: DateTime(2026, 1, 10),
      insurance: InsuranceData(
        allowanceMiles: 6000,
        periodStartMileage: 900,
        periodStart: DateTime(2026, 1, 10),
        periodEnd: DateTime(2026, 1, 20),
      ),
    );

    await tapField(tester, 2);
    await tester.tap(find.text('5'));
    await tester.pump();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(fieldText(tester, 2), '05 / 01 / 2026');
    expect(fieldText(tester, 3), '20 / 01 / 2026');
  });

  testWidgets('stored renewal dates outside the picker range are clamped',
      (tester) async {
    final store = _MemStore(CarData(
      schemaVersion: CarData.knownSchemaVersion,
      exportedAt: null,
      odometerMiles: 0,
      odometerUpdated: null,
      oil: null,
      insurance: null,
      motRenewal: DateTime(2200, 1, 1),
      permitRenewal: DateTime(1800, 1, 1),
    ));
    await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final renewalTile = find.descendant(
      of: find.byType(Dialog),
      matching: find.text('Renewal dates'),
    );
    await tester.ensureVisible(renewalTile);
    await tester.pumpAndSettle();
    await tester.tap(renewalTile);
    await tester.pumpAndSettle();

    await tapField(tester, 0);
    expect(tester.takeException(), isNull);
    expect(find.text('OK'), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();

    await tapField(tester, 1);
    expect(tester.takeException(), isNull);
    expect(find.text('OK'), findsOneWidget);
  });
}
