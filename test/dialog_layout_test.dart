import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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

AppData _savedData({int odometer = 2300}) => AppData.single(
      CarData.fromJson(<String, dynamic>{
        'plate': 'TST 101',
        'odometerMiles': odometer,
        'odometerUpdated': '2026-03-01',
        'oil': <String, dynamic>{
          'lastChangeDate': '2026-01-20',
          'mileageAtChange': 1800,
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

Map<String, dynamic> _backupPayload() => <String, dynamic>{
  'schemaVersion': 2,
  'type': 'backup',
  'exportedAt': '2026-03-09T10:00:00.000Z',
  'selected': 'TST101',
  'cars': <dynamic>[
    <String, dynamic>{
      'plate': 'TST 101',
      'odometerMiles': 2600,
      'odometerUpdated': '2026-03-09',
      'oil': <String, dynamic>{
        'lastChangeDate': '2026-02-01',
        'mileageAtChange': 2000,
      },
      'insurance': <String, dynamic>{
        'allowanceMiles': 6400,
        'periodStartMileage': 1800,
        'periodStart': '2026-02-01',
        'periodEnd': '2027-02-01',
      },
      'renewals': <String, dynamic>{'mot': null, 'permit': null},
    },
  ],
};

AppData _emptyCarData() => AppData.single(CarData.blank('TST 101'));

void _setView(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _pumpHome(
  WidgetTester tester,
  DataStore store, {
  double textScale = 1.0,
  double keyboardInset = 0,
  Future<String?> Function()? importBackup,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: TextScaler.linear(textScale),
            viewInsets: media.viewInsets.copyWith(bottom: keyboardInset),
          ),
          child: child!,
        );
      },
      home: HomeScreen(store: store, importBackup: importBackup),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
}

Future<void> _openSettingsTile(WidgetTester tester, String title) async {
  await _openSettings(tester);
  await _tapVisible(
    tester,
    find.descendant(of: find.byType(Dialog), matching: find.text(title)),
  );
}

void main() {
  for (final size in <Size>[const Size(640, 360), const Size(320, 300)]) {
    for (final scale in <double>[1.5, 2.0]) {
      testWidgets(
        'all dialogs fit and actions stay tappable at ${size.width.toInt()}x${size.height.toInt()}, text scale $scale',
        (tester) async {
          _setView(tester, size);
          final store = _MemoryStore(_savedData());
          await _pumpHome(
            tester,
            store,
            textScale: scale,
            importBackup: () async => jsonEncode(_backupPayload()),
          );
          expect(tester.takeException(), isNull);

          await _openSettingsTile(tester, 'Oil change');
          expect(find.text('Save oil change'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          expect(find.text('Save oil change'), findsNothing);
          expect(tester.takeException(), isNull);

          await _openSettingsTile(tester, 'Insurance allowance');
          expect(find.text('Save insurance'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          expect(find.text('Save insurance'), findsNothing);
          expect(tester.takeException(), isNull);

          await _openSettings(tester);
          expect(find.text('Choose a setting'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Close'));
          await tester.pumpAndSettle();
          expect(find.text('Choose a setting'), findsNothing);

          await _openSettingsTile(tester, 'Number plate');
          expect(find.byType(Dialog), findsNothing);
          expect(find.text('Car registration'), findsOneWidget);
          expect(find.text('Number plate · TST 101'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
          expect(find.text('Car registration'), findsNothing);
          expect(find.text('Choose a setting'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Close'));
          await tester.pumpAndSettle();
          expect(find.text('Choose a setting'), findsNothing);

          await _openSettings(tester);
          await _tapVisible(tester, find.text('Update reading'));
          expect(find.text('Odometer (miles)'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          expect(find.text('Odometer (miles)'), findsNothing);
          expect(tester.takeException(), isNull);

          await _openSettings(tester);
          await _tapVisible(tester, find.text('Renewal dates'));
          expect(find.text('MOT date'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          expect(find.text('MOT date'), findsNothing);
          expect(tester.takeException(), isNull);

          await _openSettings(tester);
          await _tapVisible(tester, find.text('Your data'));
          expect(find.text('Status: Loaded'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await _tapVisible(tester, find.text('Restore from backup'));
          expect(find.text('Review before restoring'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          expect(find.text('Review before restoring'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final scale in <double>[1.5, 2.0]) {
    testWidgets('dialogs stay usable with keyboard open at text scale $scale', (
      tester,
    ) async {
      _setView(tester, const Size(640, 360));
      await _pumpHome(
        tester,
        _MemoryStore(_savedData()),
        textScale: scale,
        keyboardInset: 180,
      );

      await _openSettingsTile(tester, 'Oil change');
      expect(tester.takeException(), isNull);
      expect(find.text('Save oil change'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await _openSettings(tester);
      await _tapVisible(tester, find.text('Update reading'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Save'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Odometer (miles)'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'validation error stays visible and actions stay tappable on a short screen',
    (tester) async {
      _setView(tester, const Size(640, 360));
      await _pumpHome(tester, _MemoryStore(_emptyCarData()), textScale: 1.5);

      await _openSettingsTile(tester, 'Insurance allowance');
      await tester.enterText(find.byType(TextField).at(0), '5000');
      await tester.enterText(find.byType(TextField).at(1), '250');
      await tester.tap(find.text('Save insurance'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      const message =
          'Update the odometer reading first, then enter the insurance start mileage';
      final error = find.text(message);
      expect(error, findsOneWidget);
      final rect = tester.getRect(error);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(360));
      expect(find.text('Save insurance'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Save insurance'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'validation error stays visible with keyboard open on a short screen',
    (tester) async {
      _setView(tester, const Size(640, 360));
      await _pumpHome(
        tester,
        _MemoryStore(_emptyCarData()),
        textScale: 1.5,
        keyboardInset: 180,
      );

      await _openSettingsTile(tester, 'Insurance allowance');
      await tester.enterText(find.byType(TextField).at(0), '5000');
      await tester.enterText(find.byType(TextField).at(1), '250');
      await tester.tap(find.text('Save insurance'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.text(
          'Update the odometer reading first, then enter the insurance start mileage',
        ),
        findsOneWidget,
      );
      expect(find.text('Save insurance'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Save insurance'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('premium dialog validation error fits on a short screen', (
    tester,
  ) async {
    _setView(tester, const Size(640, 360));
    await _pumpHome(tester, _MemoryStore(_savedData()), textScale: 2.0);

    await _openSettings(tester);
    await _tapVisible(tester, find.text('Update reading'));
    await tester.enterText(find.byType(TextField), '99999999');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Miles cannot exceed 9,999,999'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Odometer (miles)'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
