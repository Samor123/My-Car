import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _MemoryStore extends DataStore {
  _MemoryStore(this.data) : super(Directory.systemTemp);

  AppData data;
  int saveCalls = 0;
  Object? saveError;
  Object? loadError;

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
    data = AppData.fromLiveJson(next.toJson());
    saveCalls++;
  }
}

Future<void> _pumpHome(
  WidgetTester tester,
  DataStore store, {
  Future<String?> Function()? importBackup,
}) async {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(
    MaterialApp(
      home: HomeScreen(store: store, importBackup: importBackup),
    ),
  );
  await tester.pumpAndSettle();
}

Map<String, dynamic> _backupWithCar({String plate = 'BCK 123'}) =>
    <String, dynamic>{
      'schemaVersion': 2,
      'type': 'backup',
      'exportedAt': '2026-04-10T10:00:00.000Z',
      'selected': PlateNumber.canonicalOf(PlateNumber.normalize(plate)),
      'cars': <dynamic>[
        <String, dynamic>{
          'plate': plate,
          'odometerMiles': 1600,
          'odometerUpdated': '2026-04-09',
          'oil': null,
          'insurance': null,
          'renewals': <String, dynamic>{'mot': null, 'permit': null},
        },
      ],
    };

Map<String, dynamic> _zeroBackup() => <String, dynamic>{
  'schemaVersion': 2,
  'type': 'backup',
  'exportedAt': '2026-04-10T10:00:00.000Z',
  'selected': null,
  'cars': <dynamic>[],
};

void main() {
  testWidgets(
    'first appearance opens the forced plate page with no home or back exit',
    (tester) async {
      final store = _MemoryStore(AppData.empty());
      await _pumpHome(tester, store);

      expect(find.text('Number plate'), findsOneWidget);
      expect(find.text('Car registration'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Enter a plate number'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
      expect(find.text('Restore from backup'), findsOneWidget);

      expect(find.text('Odometer'), findsNothing);
      expect(find.text('Oil change'), findsNothing);
      expect(find.text('Insurance'), findsNothing);
      expect(find.text('MOT Renewal'), findsNothing);
      expect(find.text('Permit Renewal'), findsNothing);
      expect(find.text('Update reading'), findsNothing);
      expect(find.text('Renewal dates'), findsNothing);
      expect(find.byTooltip('Settings'), findsNothing);
      expect(find.byType(BackButton), findsNothing);
      expect(find.byIcon(Icons.arrow_back), findsNothing);

      final addRect = tester.getRect(find.text('Add'));
      final restoreRect = tester.getRect(find.text('Restore from backup'));
      expect(restoreRect.top, greaterThanOrEqualTo(addRect.bottom));
    },
  );

  testWidgets('plate alone is mandatory; saving the first plate moves home', (
    tester,
  ) async {
    final store = _MemoryStore(AppData.empty());
    await _pumpHome(tester, store);

    final field = find.byType(TextField);
    await tester.enterText(field, 'ab12');
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, 'AB12');
    expect(find.text('Enter a plate number'), findsNothing);

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(store.saveCalls, 1);
    expect(store.data.cars.length, 1);
    expect(store.data.selectedCar!.plate, 'AB12');
    expect(store.data.selected, 'AB12');
    expect(store.data.dataRevision, 1);
    expect(store.data.selectedCar!.odometerMiles, 0);
    expect(store.data.selectedCar!.oil, isNull);
    expect(store.data.selectedCar!.insurance, isNull);
    expect(store.data.selectedCar!.motRenewal, isNull);
    expect(store.data.selectedCar!.permitRenewal, isNull);

    expect(find.text('Odometer'), findsOneWidget);
    expect(find.text('AB12'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('Updated —'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.text('Restore from backup'), findsNothing);
  });

  testWidgets(
    'invalid plate keeps Add disabled with its shared reason and never saves',
    (tester) async {
      final store = _MemoryStore(AppData.empty());
      await _pumpHome(tester, store);

      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(store.saveCalls, 0);
      expect(find.text('Enter a plate number'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'a-1');
      await tester.pump();
      expect(
        find.text('Use only Latin letters, digits and one space'),
        findsOneWidget,
      );
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(store.saveCalls, 0);
      expect(store.data.cars, isEmpty);

      await tester.enterText(find.byType(TextField), 'A');
      await tester.pump();
      expect(
        find.text('Plate must be 2 to 7 characters, up to 8 with a space'),
        findsOneWidget,
      );
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(store.saveCalls, 0);

      await tester.enterText(find.byType(TextField), '  ab 12  ');
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '  AB 12  ',
      );
      expect(
        find.text('Plate must be 2 to 7 characters, up to 8 with a space'),
        findsNothing,
      );
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(store.saveCalls, 1);
      expect(store.data.selectedCar!.plate, 'AB 12');
    },
  );

  testWidgets(
    'failed first save stays on the forced page keeping input and safe message',
    (tester) async {
      final store = _MemoryStore(AppData.empty());
      store.saveError = const FileSystemException(
        'Write failed',
        'C:\\secret\\data.json.tmp',
      );
      await _pumpHome(tester, store);

      await tester.enterText(find.byType(TextField), 'ab12');
      await tester.pump();
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      expect(store.saveCalls, 0);
      expect(store.data.cars, isEmpty);
      expect(find.text('Number plate'), findsOneWidget);
      expect(find.text('Odometer'), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'AB12',
      );
      expect(
        find.text('Could not save your changes. Please try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('secret'), findsNothing);
      expect(find.textContaining('Write failed'), findsNothing);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      store.saveError = null;
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(store.saveCalls, 1);
      expect(find.text('Odometer'), findsOneWidget);
    },
  );

  testWidgets(
    'quiet restore entry opens the restore path and handles zero or car backups',
    (tester) async {
      final store = _MemoryStore(AppData.empty());
      String? nextPayload = jsonEncode(_zeroBackup());
      await _pumpHome(tester, store, importBackup: () async => nextPayload);

      // Preview can be cancelled with nothing changed, still on forced page.
      await tester.tap(find.text('Restore from backup'));
      await tester.pumpAndSettle();
      expect(find.text('Review before restoring'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Number plate'), findsOneWidget);
      expect(store.saveCalls, 0);

      // Cancel picker path: no data change, still forced page.
      nextPayload = null;
      await tester.tap(find.text('Restore from backup'));
      await tester.pumpAndSettle();
      expect(find.text('Restore cancelled'), findsOneWidget);
      expect(find.text('Number plate'), findsOneWidget);
      expect(store.saveCalls, 0);

      // Zero-car backup restores to the same forced page.
      nextPayload = jsonEncode(_zeroBackup());
      await tester.tap(find.text('Restore from backup'));
      await tester.pumpAndSettle();
      expect(find.text('Review before restoring'), findsOneWidget);
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      expect(store.saveCalls, 1);
      expect(store.data.cars, isEmpty);
      expect(find.text('Number plate'), findsOneWidget);
      expect(find.text('Odometer'), findsNothing);

      // Backup with a car lands on home with its selected plate.
      nextPayload = jsonEncode(_backupWithCar(plate: 'BCK 123'));
      await tester.tap(find.text('Restore from backup'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      expect(store.saveCalls, 2);
      expect(store.data.selectedCar!.plate, 'BCK 123');
      expect(find.text('Odometer'), findsOneWidget);
      expect(find.text('BCK 123'), findsOneWidget);
      expect(find.text('1,600'), findsOneWidget);
    },
  );

  testWidgets(
    'future version load error is explicit and keeps restore available',
    (tester) async {
      final store = _MemoryStore(AppData.empty())
        ..loadError = const FormatException('Unsupported schema version 3');
      await _pumpHome(tester, store);

      expect(find.text('Could not load your data'), findsOneWidget);
      expect(find.textContaining('newer version'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Restore from backup'), findsOneWidget);
      expect(find.text('Odometer'), findsNothing);
      expect(find.text('Number plate'), findsNothing);
      expect(store.saveCalls, 0);
    },
  );
}
