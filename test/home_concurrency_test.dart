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
  int completedSaves = 0;

  @override
  Future<AppData> load() async => AppData.fromLiveJson(data.toJson());

  @override
  Future<void> save(AppData next) async {
    final gate = Completer<void>();
    gates.add(gate);
    await gate.future;
    data = AppData.fromLiveJson(next.toJson());
    completedSaves++;
  }
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 40 && !condition(); i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  expect(condition(), isTrue);
}

void main() {
  testWidgets(
    'overlapping mutations serialize from latest data and keep both updates',
    (tester) async {
      final first = CarData(
        plate: 'TST 101',
        odometerMiles: 1200,
        odometerUpdated: DateTime(2026, 1, 5),
        oil: null,
        insurance: null,
        motRenewal: null,
        permitRenewal: null,
      );
      final store = _GatedStore()
        ..data = AppData.single(first).addCar('SEC 202');
      await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
      await tester.pumpAndSettle();
      expect(find.text('1,200'), findsOneWidget);

      // First mutation: optimistic switch to the second car, held open in the
      // store.
      await tester.tap(find.byKey(const Key('odometer-plate-switch')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SEC 202'));
      await tester.pumpAndSettle();
      await _pumpUntil(tester, () => store.gates.length == 1);
      expect(find.text('0'), findsOneWidget);

      // Second mutation starts while the switch write is still pending.
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      final updateTile = find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Update reading'),
      );
      await tester.ensureVisible(updateTile);
      await tester.pumpAndSettle();
      await tester.tap(updateTile);
      await tester.pumpAndSettle();
      expect(find.text('Update reading · SEC 202'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '1500');
      await tester.tap(find.text('Save'));
      await _pumpUntil(tester, () => store.gates.length == 1);
      expect(store.gates.length, 1);
      expect(find.text('Update reading · SEC 202'), findsOneWidget);

      store.gates[0].complete();
      await _pumpUntil(tester, () => store.gates.length == 2);
      expect(find.text('Update reading · SEC 202'), findsOneWidget);
      store.gates[1].complete();
      await tester.pumpAndSettle();

      expect(find.text('Update reading · SEC 202'), findsNothing);
      expect(store.completedSaves, 2);
      expect(store.data.selected, 'SEC202');
      expect(store.data.carWithCanonical('TST101')!.odometerMiles, 1200);
      expect(store.data.carWithCanonical('SEC202')!.odometerMiles, 1500);
    },
  );
}
