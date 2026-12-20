import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _GatedStore extends DataStore {
  _GatedStore() : super(Directory.systemTemp);

  AppData data = AppData.empty();
  final List<Completer<void>> gates = <Completer<void>>[];

  @override
  Future<AppData> load() async => AppData.fromLiveJson(data.toJson());

  @override
  Future<void> save(AppData next) async {
    final gate = Completer<void>();
    gates.add(gate);
    await gate.future;
    data = AppData.fromLiveJson(next.toJson());
  }
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 40 && !condition(); i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  expect(condition(), isTrue);
}

void main() {
  testWidgets('overlapping mutations serialize from latest data and keep both updates',
      (tester) async {
    final store = _GatedStore()
      ..data = AppData.single(
        CarData(
          plate: 'TST 101',
          odometerMiles: 1200,
          odometerUpdated: DateTime(2026, 1, 5),
          oil: null,
          insurance: null,
          motRenewal: null,
          permitRenewal: null,
        ),
      );
    await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
    await tester.pumpAndSettle();
    expect(find.text('1,200'), findsOneWidget);

    // First mutation: update the odometer, held open inside the store.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update reading'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '1500');
    await tester.tap(find.text('Save'));
    await _pumpUntil(tester, () => store.gates.length == 1);
    await tester.pumpAndSettle();

    // Second mutation starts while the first write is still pending.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final oilTile = find.descendant(of: find.byType(Dialog), matching: find.text('Oil change'));
    await tester.ensureVisible(oilTile);
    await tester.pumpAndSettle();
    await tester.tap(oilTile);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save oil change'));
    await tester.pumpAndSettle();
    expect(store.gates.length, 1);

    store.gates[0].complete();
    await _pumpUntil(tester, () => store.gates.length == 2);
    store.gates[1].complete();
    await tester.pumpAndSettle();

    final car = store.data.selectedCar!;
    expect(car.odometerMiles, 1500);
    expect(car.oil, isNotNull);
    expect(car.oil!.mileageAtChange, 1200);
  });
}
