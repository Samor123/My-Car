import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _GatedStore extends DataStore {
  _GatedStore() : super(Directory.systemTemp);

  CarData data = CarData.empty();
  final List<Completer<void>> gates = <Completer<void>>[];

  @override
  Future<CarData> load() async => CarData.fromJson(data.toJson());

  @override
  Future<void> save(CarData next) async {
    final gate = Completer<void>();
    gates.add(gate);
    await gate.future;
    data = CarData.fromJson(next.toJson());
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
      ..data = CarData(
        schemaVersion: CarData.knownSchemaVersion,
        exportedAt: null,
        odometerMiles: 1200,
        odometerUpdated: DateTime(2026, 1, 5),
        oil: null,
        insurance: null,
        motRenewal: null,
        permitRenewal: null,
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

    expect(store.data.odometerMiles, 1500);
    expect(store.data.oil, isNotNull);
    expect(store.data.oil!.mileageAtChange, 1200);
  });
}
