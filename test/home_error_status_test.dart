import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

Map<String, dynamic> validCarJson({int odometer = 1200}) => <String, dynamic>{
      'plate': 'TST 101',
      'odometerMiles': odometer,
      'odometerUpdated': '2026-02-01',
      'oil': <String, dynamic>{
        'lastChangeDate': '2026-01-10',
        'mileageAtChange': 1000,
      },
      'insurance': <String, dynamic>{
        'allowanceMiles': 6000,
        'periodStartMileage': 900,
        'periodStart': '2026-01-01',
        'periodEnd': '2027-01-01',
      },
      'renewals': <String, dynamic>{
        'mot': '2027-01-01',
        'permit': null,
      },
    };

AppData validAppData({int odometer = 1200}) => AppData.single(
      CarData.fromJson(validCarJson(odometer: odometer)),
      dataRevision: 1,
    );

AppData defaultAppData() => AppData.single(CarData.blank('TST 101'));

class _FakeStore extends DataStore {
  _FakeStore() : super(Directory.systemTemp);

  Object? loadError;
  Object? saveError;
  AppData data = defaultAppData();
  int saveCalls = 0;

  @override
  Future<AppData> load() async {
    final error = loadError;
    if (error != null) throw error;
    return AppData.fromLiveJson(data.toJson());
  }

  @override
  Future<void> save(AppData next) async {
    final error = saveError;
    if (error != null) throw error;
    final validated = AppData.fromLiveJson(next.toJson());
    data = validated;
    saveCalls++;
  }
}

void main() {
  Future<void> pumpHome(WidgetTester tester, _FakeStore store) async {
    await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
    await tester.pumpAndSettle();
  }

  Future<void> openSettingsTile(WidgetTester tester, String label) async {
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final tile = find.descendant(
      of: find.byType(Dialog),
      matching: find.text(label),
    );
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
  }

  Future<void> openYourData(WidgetTester tester) async {
    await openSettingsTile(tester, 'Your data');
  }

  testWidgets('load error shows error state with blocked settings and no raw details',
      (tester) async {
    final store = _FakeStore()
      ..loadError = const FileSystemException('Raw failure', 'C:\\secret\\data.json');
    await pumpHome(tester, store);

    expect(find.text('Could not load your data'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Restore from backup'), findsOneWidget);
    expect(find.text('Odometer'), findsNothing);
    expect(find.textContaining('C:\\secret'), findsNothing);
    expect(find.textContaining('Raw failure'), findsNothing);
    expect(find.textContaining('FileSystemException'), findsNothing);

    final settings = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.settings_rounded),
    );
    expect(settings.onPressed, isNull);

    await tester.tap(find.byTooltip('Settings'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Choose a setting'), findsNothing);
    expect(store.saveCalls, 0);
  });

  testWidgets('Retry recovers after the load error clears', (tester) async {
    final store = _FakeStore()..loadError = const FormatException('bad json');
    await pumpHome(tester, store);
    expect(find.text('Could not load your data'), findsOneWidget);

    store
      ..loadError = null
      ..data = validAppData(odometer: 1200);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Could not load your data'), findsNothing);
    expect(find.text('Odometer'), findsOneWidget);
    expect(find.text('1,200'), findsOneWidget);
    final settings = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.settings_rounded),
    );
    expect(settings.onPressed, isNotNull);
  });

  testWidgets('Restore from backup action stays on error state when cancelled',
      (tester) async {
    final store = _FakeStore()..loadError = const FormatException('bad json');
    await pumpHome(tester, store);

    await tester.tap(find.text('Restore from backup'));
    await tester.pumpAndSettle();

    expect(find.text('Could not load your data'), findsOneWidget);
    expect(store.saveCalls, 0);
  });

  testWidgets('Your data shows loaded then saved persistence status',
      (tester) async {
    final store = _FakeStore();
    await pumpHome(tester, store);

    await openYourData(tester);
    expect(find.text('Status: Loaded'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await openSettingsTile(tester, 'Update reading');
    await tester.enterText(find.byType(TextField), '1500');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    await openYourData(tester);
    expect(find.text('Status: Saved'), findsOneWidget);
  });

  testWidgets('failed save is visible with sanitized message and recoverable',
      (tester) async {
    final store = _FakeStore()..data = validAppData(odometer: 1200);
    await pumpHome(tester, store);

    store.saveError = const FileSystemException('Write failed', 'C:\\secret\\data.json.tmp');

    await openSettingsTile(tester, 'Update reading');
    await tester.enterText(find.byType(TextField), '1500');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Could not save your changes. Please try again.'), findsOneWidget);
    expect(find.textContaining('C:\\secret'), findsNothing);
    expect(find.textContaining('Write failed'), findsNothing);
    expect(find.text('1,200'), findsOneWidget);
    expect(store.data.selectedCar!.odometerMiles, 1200);
    expect(find.text('Update reading · TST 101'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '1500',
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Update reading · TST 101'), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await openYourData(tester);
    expect(find.text('Status: Save failed'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    store.saveError = null;
    await openSettingsTile(tester, 'Update reading');
    await tester.enterText(find.byType(TextField), '1500');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('1,500'), findsOneWidget);
    expect(store.data.selectedCar!.odometerMiles, 1500);

    await openYourData(tester);
    expect(find.text('Status: Saved'), findsOneWidget);
  });
}
