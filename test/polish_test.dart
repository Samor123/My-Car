import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/calc.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _MemoryStore extends DataStore {
  _MemoryStore(this.data) : super(Directory.systemTemp);

  AppData data;

  @override
  Future<AppData> load() async => AppData.fromLiveJson(data.toJson());

  @override
  Future<void> save(AppData next) async {
    data = AppData.fromLiveJson(next.toJson());
  }
}

AppData _blankCar({DateTime? mot, DateTime? permit}) => AppData.single(
      CarData.blank('TST 101').copyWith(
        motRenewal: mot,
        permitRenewal: permit,
      ),
    );

const _expectedDateHint = 'dd / mm / yyyy';
const _expectedHintColor = Color(0xff8a97a8);

Future<void> _pumpHome(WidgetTester tester, _MemoryStore store) async {
  await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void _expectDateHint(WidgetTester tester, int index) {
  final field = tester.widget<TextField>(find.byType(TextField).at(index));
  expect(field.decoration!.hintText, _expectedDateHint);
  expect(field.decoration!.hintStyle!.color, _expectedHintColor);
}

void main() {
  testWidgets('renewal circle uses the singular label for one day left', (
    tester,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final mot = addCalendarDays(today, 1);
    final permit = addCalendarDays(today, 2);
    final store = _MemoryStore(_blankCar(mot: mot, permit: permit));
    await _pumpHome(tester, store);

    expect(find.text('1'), findsOneWidget);
    expect(find.text('day left'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('days left'), findsOneWidget);
    expect(find.text(fmtDate(mot)), findsOneWidget);
    expect(find.text(fmtDate(permit)), findsOneWidget);
  });

  testWidgets('renewal circle keeps Expired and Not set wording', (tester) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final store = _MemoryStore(
      _blankCar(mot: addCalendarDays(today, -1)),
    );
    await _pumpHome(tester, store);

    expect(find.text('Expired'), findsOneWidget);
    expect(find.text('day left'), findsNothing);
    expect(find.text('days left'), findsNothing);
    expect(find.text('Not set'), findsWidgets);
  });

  testWidgets('all date fields share the muted spaced placeholder', (
    tester,
  ) async {
    final store = _MemoryStore(_blankCar());
    await _pumpHome(tester, store);

    await _tapVisible(tester, find.byTooltip('Settings'));
    await _tapVisible(
      tester,
      find.descendant(of: find.byType(Dialog), matching: find.text('Oil change')),
    );
    _expectDateHint(tester, 0);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await _tapVisible(tester, find.byTooltip('Settings'));
    await _tapVisible(
      tester,
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Insurance allowance'),
      ),
    );
    _expectDateHint(tester, 2);
    _expectDateHint(tester, 3);
    expect(find.text(_expectedDateHint), findsNWidgets(2));
    for (final hint in tester.widgetList<Text>(find.text(_expectedDateHint))) {
      expect(hint.style?.color, _expectedHintColor);
    }
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await _tapVisible(tester, find.byTooltip('Settings'));
    await _tapVisible(tester, find.text('Renewal dates'));
    _expectDateHint(tester, 0);
    _expectDateHint(tester, 1);
    expect(find.text(_expectedDateHint), findsNWidgets(2));
    for (final hint in tester.widgetList<Text>(find.text(_expectedDateHint))) {
      expect(hint.style?.color, _expectedHintColor);
    }
  });
}
