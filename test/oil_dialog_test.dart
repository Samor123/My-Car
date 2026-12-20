import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _MemoryStore extends DataStore {
  _MemoryStore(this.data) : super(Directory.systemTemp);

  AppData data;
  int saveCalls = 0;

  @override
  Future<AppData> load() async => AppData.fromLiveJson(data.toJson());

  @override
  Future<void> save(AppData next) async {
    final validated = AppData.fromLiveJson(next.toJson());
    data = validated;
    saveCalls++;
  }
}

AppData _data({int odometer = 1200, Map<String, dynamic>? oil}) {
  final car = CarData.fromJson(<String, dynamic>{
    'plate': 'TST 101',
    'odometerMiles': odometer,
    'odometerUpdated': odometer == 0 ? null : '2026-03-01',
    'oil': oil,
    'insurance': null,
    'renewals': <String, dynamic>{'mot': null, 'permit': null},
  });
  return AppData.single(car);
}

CarData _car(AppData data) => data.selectedCar!;

String _fieldDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} / ${d.month.toString().padLeft(2, '0')} / ${d.year}';

String _fieldText(WidgetTester tester, int index) =>
    tester.widget<TextField>(find.byType(TextField).at(index)).controller!.text;

Future<void> _pumpHome(WidgetTester tester, _MemoryStore store) async {
  await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
  await tester.pumpAndSettle();
}

Future<void> _openOilDialog(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
  final tile = find.descendant(
    of: find.byType(Dialog),
    matching: find.text('Oil change'),
  );
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('existing oil record prefills saved date and mileage and saves safely',
      (tester) async {
    final store = _MemoryStore(_data(
      odometer: 1200,
      oil: <String, dynamic>{
        'lastChangeDate': '2026-02-15',
        'mileageAtChange': 900,
      },
    ));
    await _pumpHome(tester, store);
    await _openOilDialog(tester);

    expect(_fieldText(tester, 0), '15 / 02 / 2026');
    expect(_fieldText(tester, 1), '900');

    await tester.tap(find.text('Save oil change'));
    await tester.pumpAndSettle();

    expect(store.saveCalls, 1);
    expect(_car(store.data).oil!.lastChangeDate, DateTime(2026, 2, 15));
    expect(_car(store.data).oil!.mileageAtChange, 900);
  });

  testWidgets('editing only the oil mileage keeps the saved change date',
      (tester) async {
    final store = _MemoryStore(_data(
      odometer: 1200,
      oil: <String, dynamic>{
        'lastChangeDate': '2026-02-15',
        'mileageAtChange': 900,
      },
    ));
    await _pumpHome(tester, store);
    await _openOilDialog(tester);

    await tester.enterText(find.byType(TextField).at(1), '950');
    await tester.tap(find.text('Save oil change'));
    await tester.pumpAndSettle();

    expect(store.saveCalls, 1);
    expect(_car(store.data).oil!.lastChangeDate, DateTime(2026, 2, 15));
    expect(_car(store.data).oil!.mileageAtChange, 950);
  });

  testWidgets('new oil record starts with today and current odometer',
      (tester) async {
    final store = _MemoryStore(_data(odometer: 2500));
    await _pumpHome(tester, store);
    await _openOilDialog(tester);

    final now = DateTime.now();
    expect(_fieldText(tester, 0), _fieldDate(DateTime(now.year, now.month, now.day)));
    expect(_fieldText(tester, 1), '2500');
  });

  testWidgets('zero odometer rejects positive oil mileage with clear guidance',
      (tester) async {
    final store = _MemoryStore(AppData.single(CarData.blank('TST 101')));
    await _pumpHome(tester, store);
    await _openOilDialog(tester);

    expect(_fieldText(tester, 1), '0');
    await tester.enterText(find.byType(TextField).at(1), '250');
    await tester.tap(find.text('Save oil change'));
    await tester.pump();

    expect(
      find.text('Update the odometer reading first, then enter the oil-change mileage'),
      findsOneWidget,
    );
    expect(find.text('Save oil change'), findsOneWidget);
    expect(store.saveCalls, 0);
    expect(_car(store.data).oil, isNull);
  });

  testWidgets('zero odometer still accepts a zero oil-change mileage',
      (tester) async {
    final store = _MemoryStore(AppData.single(CarData.blank('TST 101')));
    await _pumpHome(tester, store);
    await _openOilDialog(tester);

    await tester.tap(find.text('Save oil change'));
    await tester.pumpAndSettle();

    expect(store.saveCalls, 1);
    expect(_car(store.data).oil!.mileageAtChange, 0);
  });

  testWidgets('positive odometer rejects oil mileage above the odometer',
      (tester) async {
    final store = _MemoryStore(_data(odometer: 1000));
    await _pumpHome(tester, store);
    await _openOilDialog(tester);

    await tester.enterText(find.byType(TextField).at(1), '1500');
    await tester.tap(find.text('Save oil change'));
    await tester.pump();

    expect(find.text('Mileage at change cannot exceed odometer'), findsOneWidget);
    expect(find.text('Save oil change'), findsOneWidget);
    expect(store.saveCalls, 0);
    expect(_car(store.data).oil, isNull);
  });
}
