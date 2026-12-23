import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/calc.dart';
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

AppData _savedData() => AppData.single(
      CarData.fromJson(<String, dynamic>{
        'plate': 'TST 101',
        'odometerMiles': 3200,
        'odometerUpdated': '2026-03-01',
        'oil': <String, dynamic>{
          'lastChangeDate': '2026-01-20',
          'mileageAtChange': 2500,
        },
        'insurance': <String, dynamic>{
          'allowanceMiles': 6400,
          'periodStartMileage': 1500,
          'periodStart': '2026-01-01',
          'periodEnd': '2027-01-01',
        },
        'renewals': <String, dynamic>{'mot': '2027-02-01', 'permit': null},
      }),
      dataRevision: 1,
    );

CarData _car(AppData data) => data.selectedCar!;

void _setView(WidgetTester tester) {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _pumpHome(WidgetTester tester, _MemoryStore store) async {
  await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
  await tester.pumpAndSettle();
}

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
}

Future<void> _tapSettingsTile(WidgetTester tester, String title) async {
  final tile = find.descendant(
    of: find.byType(Dialog),
    matching: find.text(title),
  );
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

Future<void> _openSettingsTile(WidgetTester tester, String title) async {
  await _openSettings(tester);
  await _tapSettingsTile(tester, title);
}

String _fieldText(WidgetTester tester, int index) =>
    tester.widget<TextField>(find.byType(TextField).at(index)).controller!.text;

String _fieldDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} / ${d.month.toString().padLeft(2, '0')} / ${d.year}';

void main() {
  testWidgets(
    'Settings lists Number plate first, Car brand second, and all actions in exact order',
    (tester) async {
      _setView(tester);
      await _pumpHome(tester, _MemoryStore(_savedData()));
      await _openSettings(tester);

      final dialog = find.byType(Dialog);
      Finder inDialog(Finder finder) =>
          find.descendant(of: dialog, matching: finder);

      expect(inDialog(find.text('Choose a setting')), findsOneWidget);
      expect(
        inDialog(find.text(
          'Manage your number plate, readings, oil, insurance, renewal dates and your saved data.',
        )),
        findsNothing,
      );
      expect(inDialog(find.byIcon(Icons.directions_car_outlined)), findsOneWidget);
      expect(inDialog(find.byIcon(Icons.workspace_premium_outlined)), findsOneWidget);
      expect(inDialog(find.byIcon(Icons.water_drop_outlined)), findsOneWidget);
      expect(
        inDialog(find.byIcon(Icons.verified_user_outlined)),
        findsOneWidget,
      );

      const titles = <String>[
        'Number plate',
        'Car brand',
        'Update reading',
        'Oil change',
        'Insurance allowance',
        'Renewal dates',
        'Your data',
      ];
      const subtitles = <String>[
        'TST 101 · 1 car',
        'Choose the logo under the plate',
        'Change the current odometer',
        'Change the oil-change date and mileage',
        'Change the insurance allowance and period',
        'MOT and Permit renewal dates',
        'Download or restore a backup',
      ];

      final positions = <double>[];
      for (var i = 0; i < titles.length; i++) {
        final title = inDialog(find.text(titles[i]));
        expect(title, findsOneWidget);
        final subtitle = inDialog(find.text(subtitles[i]));
        expect(subtitle, findsOneWidget);
        final subtitleWidget = tester.widget<Text>(subtitle);
        expect(subtitleWidget.maxLines, 1);
        expect(subtitleWidget.overflow, TextOverflow.ellipsis);
        positions.add(tester.getTopLeft(title).dy);
      }
      for (var i = 1; i < positions.length; i++) {
        expect(positions[i], greaterThan(positions[i - 1]));
      }
    },
  );

  testWidgets(
    'Oil change tile opens the prefilled oil dialog; Cancel changes nothing and Save persists',
    (tester) async {
      _setView(tester);
      final store = _MemoryStore(_savedData());
      final before = store.data.toJson();
      await _pumpHome(tester, store);

      await _openSettingsTile(tester, 'Oil change');
      expect(find.text('Choose a setting'), findsNothing);
      expect(find.text('Save oil change'), findsOneWidget);
      expect(_fieldText(tester, 0), '20 / 01 / 2026');
      expect(_fieldText(tester, 1), '2500');

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(store.saveCalls, 0);
      expect(store.data.toJson(), before);

      await _openSettingsTile(tester, 'Oil change');
      await tester.enterText(find.byType(TextField).at(1), '2600');
      await tester.tap(find.text('Save oil change'));
      await tester.pumpAndSettle();

      expect(store.saveCalls, 1);
      expect(_car(store.data).oil!.lastChangeDate, DateTime(2026, 1, 20));
      expect(_car(store.data).oil!.mileageAtChange, 2600);
      expect(_car(store.data).odometerMiles, 3200);
      expect(_car(store.data).insurance!.allowanceMiles, 6400);
      expect(_car(store.data).motRenewal, DateTime(2027, 2, 1));
      expect(_car(store.data).permitRenewal, isNull);
    },
  );

  testWidgets(
    'Insurance allowance tile opens the prefilled insurance dialog; Cancel changes nothing and Save persists',
    (tester) async {
      _setView(tester);
      final store = _MemoryStore(_savedData());
      final before = store.data.toJson();
      await _pumpHome(tester, store);

      await _openSettingsTile(tester, 'Insurance allowance');
      expect(find.text('Choose a setting'), findsNothing);
      expect(find.text('Save insurance'), findsOneWidget);
      expect(_fieldText(tester, 0), '6400');
      expect(_fieldText(tester, 1), '1500');
      expect(_fieldText(tester, 2), '01 / 01 / 2026');
      expect(_fieldText(tester, 3), '01 / 01 / 2027');

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(store.saveCalls, 0);
      expect(store.data.toJson(), before);

      await _openSettingsTile(tester, 'Insurance allowance');
      await tester.enterText(find.byType(TextField).at(0), '7000');
      await tester.enterText(find.byType(TextField).at(1), '1600');
      await tester.tap(find.text('Save insurance'));
      await tester.pumpAndSettle();

      expect(store.saveCalls, 1);
      expect(_car(store.data).insurance!.allowanceMiles, 7000);
      expect(_car(store.data).insurance!.periodStartMileage, 1600);
      expect(_car(store.data).insurance!.periodStart, DateTime(2026, 1, 1));
      expect(_car(store.data).insurance!.periodEnd, DateTime(2027, 1, 1));
      expect(_car(store.data).odometerMiles, 3200);
      expect(_car(store.data).oil!.mileageAtChange, 2500);
      expect(_car(store.data).motRenewal, DateTime(2027, 2, 1));
      expect(_car(store.data).permitRenewal, isNull);
    },
  );

  testWidgets(
    'Oil change and Insurance allowance tiles use empty-state defaults and save from empty state',
    (tester) async {
      _setView(tester);
      final store = _MemoryStore(AppData.single(CarData.blank('TST 101')));
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      await _pumpHome(tester, store);

      await _openSettingsTile(tester, 'Oil change');
      expect(find.text('Save oil change'), findsOneWidget);
      expect(_fieldText(tester, 0), _fieldDate(today));
      expect(_fieldText(tester, 1), '0');
      await tester.tap(find.text('Save oil change'));
      await tester.pumpAndSettle();
      expect(store.saveCalls, 1);
      expect(_car(store.data).oil!.lastChangeDate, today);
      expect(_car(store.data).oil!.mileageAtChange, 0);

      await _openSettingsTile(tester, 'Insurance allowance');
      expect(find.text('Save insurance'), findsOneWidget);
      expect(_fieldText(tester, 0), isEmpty);
      expect(_fieldText(tester, 1), '0');
      expect(_fieldText(tester, 2), _fieldDate(today));
      expect(_fieldText(tester, 3), isEmpty);

      await tester.enterText(find.byType(TextField).at(0), '5000');
      final endField = find.byType(TextField).at(3);
      await tester.ensureVisible(endField);
      await tester.pumpAndSettle();
      await tester.tap(endField);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      final expectedEnd = addCalendarDays(today, 365);
      expect(_fieldText(tester, 3), _fieldDate(expectedEnd));

      await tester.tap(find.text('Save insurance'));
      await tester.pumpAndSettle();
      expect(store.saveCalls, 2);
      expect(_car(store.data).insurance!.allowanceMiles, 5000);
      expect(_car(store.data).insurance!.periodStartMileage, 0);
      expect(_car(store.data).insurance!.periodStart, today);
      expect(_car(store.data).insurance!.periodEnd, expectedEnd);
    },
  );

  testWidgets(
    'Cards no longer show three-dot oil or insurance controls and still expand and collapse',
    (tester) async {
      _setView(tester);
      await _pumpHome(tester, _MemoryStore(_savedData()));

      expect(find.byTooltip('Oil change'), findsNothing);
      expect(find.byTooltip('Insurance allowance'), findsNothing);
      expect(find.byIcon(Icons.more_vert), findsNothing);
      expect(find.text('Oil change'), findsOneWidget);
      expect(find.text('4,300 miles left'), findsOneWidget);
      expect(find.text('4,700 miles left'), findsOneWidget);
      expect(find.text('700 of 5,000 miles'), findsOneWidget);
      expect(find.text('1,700 of 6,400 miles'), findsOneWidget);

      expect(find.byTooltip('Expand details'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Expand details').first);
      await tester.pumpAndSettle();
      expect(find.text('Last change 20/01/2026'), findsOneWidget);
      expect(find.text('Due at 7,500 miles'), findsOneWidget);
      await tester.tap(find.byTooltip('Collapse details'));
      await tester.pumpAndSettle();
      expect(find.text('Last change 20/01/2026'), findsNothing);
      expect(find.byTooltip('Expand details'), findsNWidgets(2));

      await tester.tap(find.byTooltip('Expand details').last);
      await tester.pumpAndSettle();
      expect(find.text('01/01/2026'), findsOneWidget);
      expect(find.text('01/01/2027'), findsOneWidget);
      expect(find.text('Limit at 7,900 miles'), findsOneWidget);
      await tester.tap(find.byTooltip('Collapse details'));
      await tester.pumpAndSettle();
      expect(find.text('Limit at 7,900 miles'), findsNothing);
      expect(find.byTooltip('Expand details'), findsNWidgets(2));
    },
  );

  test('oil and insurance palette constants are declared once only in ui_shared.dart', () async {
    const constants = <String>[
      '_oilFill',
      '_oilDeep',
      '_oilEdge',
      '_insFill',
      '_insDeep',
      '_insEdge',
    ];
    const literals = <String>[
      '0xfffde8d8',
      '0xffc2410c',
      '0xfff2b99a',
      '0xffd9f2e3',
      '0xff1a7f4b',
      '0xffacdcbc',
    ];
    final declarations = <String, List<String>>{};
    final literalUsage = <String, List<String>>{};
    final files = Directory('lib')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      final source = file.readAsStringSync();
      final lowerSource = source.toLowerCase();
      for (final constant in constants) {
        final pattern = RegExp('const\\s+Color\\s+$constant\\b');
        if (pattern.hasMatch(source)) {
          declarations.putIfAbsent(constant, () => <String>[]).add(name);
        }
      }
      for (final literal in literals) {
        if (lowerSource.contains(literal)) {
          literalUsage.putIfAbsent(literal, () => <String>[]).add(name);
        }
      }
    }
    for (final constant in constants) {
      expect(declarations[constant], <String>['ui_shared.dart']);
    }
    for (final literal in literals) {
      expect(literalUsage[literal], <String>['ui_shared.dart']);
    }
  });
}
