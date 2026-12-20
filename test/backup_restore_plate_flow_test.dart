import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _MemoryStore extends DataStore {
  _MemoryStore(this.data) : super(Directory.systemTemp);

  AppData data;
  int saveCalls = 0;
  Object? loadError;
  Object? saveError;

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

class _GatedStore extends DataStore {
  _GatedStore(this.data) : super(Directory.systemTemp);

  AppData data;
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

class _FailingInstallStore extends DataStore {
  _FailingInstallStore(super.baseDir);

  bool failTempInstall = false;

  @override
  Future<void> renameFile(File source, File destination) async {
    if (failTempInstall &&
        source.path.contains('.tmp.') &&
        destination.path.endsWith('data.json')) {
      throw const FileSystemException('Simulated install failure');
    }
    await super.renameFile(source, destination);
  }
}

Map<String, dynamic> _carJson({
  String plate = 'AA 11',
  int odometer = 2300,
  String? updated = '2026-03-01',
  int? oilMileage = 1500,
  String oilDate = '2026-02-01',
  int? allowance = 6400,
  int? startMileage = 1200,
  String startDate = '2026-01-01',
  String endDate = '2027-01-01',
  String? mot = '2027-05-01',
  String? permit = '2027-06-01',
}) => <String, dynamic>{
  'plate': plate,
  'odometerMiles': odometer,
  'odometerUpdated': updated,
  'oil': oilMileage == null
      ? null
      : <String, dynamic>{
          'lastChangeDate': oilDate,
          'mileageAtChange': oilMileage,
        },
  'insurance': allowance == null
      ? null
      : <String, dynamic>{
          'allowanceMiles': allowance,
          'periodStartMileage': startMileage,
          'periodStart': startDate,
          'periodEnd': endDate,
        },
  'renewals': <String, dynamic>{'mot': mot, 'permit': permit},
};

AppData _app(
  List<Map<String, dynamic>> cars, {
  String? selected,
  int revision = 1,
}) {
  final parsed = <CarData>[for (final c in cars) CarData.fromJson(c)];
  final app = AppData(
    cars: parsed,
    selected: selected ?? parsed.first.canonicalPlate,
    dataRevision: revision,
  );
  app.validateInvariants();
  return app;
}

String _backupJsonString(
  AppData data, {
  String exportedAt = '2026-03-09T10:00:00.000Z',
}) => jsonEncode(BackupData(data: data, exportedAt: exportedAt).toJson());

void _setSurface(
  WidgetTester tester, {
  double width = 430,
  double height = 932,
}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _pumpHome(
  WidgetTester tester,
  DataStore store, {
  Future<String?> Function()? importBackup,
  Future<bool> Function(String json, String name)? exportBackup,
  double textScale = 1.0,
  double width = 430,
  double height = 932,
}) async {
  _setSurface(tester, width: width, height: height);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      home: HomeScreen(
        store: store,
        importBackup: importBackup,
        exportBackup: exportBackup,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _inDialog(Finder finder) =>
    find.descendant(of: find.byType(Dialog), matching: finder);

Future<void> _tapSettingsTile(WidgetTester tester, String title) async {
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
  final tile = _inDialog(find.text(title));
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

Future<void> _openRestoreFromSettings(WidgetTester tester) async {
  await _tapSettingsTile(tester, 'Your data');
  await tester.tap(find.text('Restore from backup'));
  await tester.pumpAndSettle();
}

Future<void> _confirmRestore(WidgetTester tester) async {
  await tester.tap(find.text('Restore'));
  await tester.pump();
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 80 && !condition(); i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  expect(condition(), isTrue);
}

void main() {
  testWidgets(
    'export writes the complete schema v2 backup with UTC timestamp and collision-free name',
    (tester) async {
      final data = _app(
        <Map<String, dynamic>>[
          _carJson(plate: 'AA 11', odometer: 2300),
          _carJson(plate: 'BB 22', odometer: 4500),
          _carJson(
            plate: 'CC 33',
            odometer: 900,
            oilMileage: null,
            allowance: null,
            mot: null,
            permit: null,
          ),
        ],
        selected: 'BB22',
        revision: 5,
      );
      final store = _MemoryStore(data);
      final exports = <({String json, String name})>[];
      await _pumpHome(
        tester,
        store,
        exportBackup: (json, name) async {
          exports.add((json: json, name: name));
          return true;
        },
      );

      await _tapSettingsTile(tester, 'Your data');
      await tester.tap(find.text('Download backup'));
      await tester.pumpAndSettle();

      expect(exports, hasLength(1));
      final name = exports.single.name;
      expect(
        RegExp(r'^mycar-backup-\d{8}-\d{6}\.\d{3}Z\.json$').hasMatch(name),
        isTrue,
      );
      final decoded = jsonDecode(exports.single.json) as Map<String, dynamic>;
      expect(decoded.keys.toSet(), <String>{
        'schemaVersion',
        'type',
        'exportedAt',
        'selected',
        'cars',
      });
      expect(decoded['schemaVersion'], 2);
      expect(decoded['type'], 'backup');
      expect(decoded.containsKey('dataRevision'), isFalse);
      expect(decoded['selected'], 'BB22');
      final exportedAt = decoded['exportedAt'] as String;
      expect(
        RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$')
            .hasMatch(exportedAt),
        isTrue,
      );
      expect(
        DateTime.parse(exportedAt).isAfter(DateTime.now().toUtc()),
        isFalse,
      );
      final cars = decoded['cars'] as List<dynamic>;
      expect(cars, hasLength(3));
      expect(cars.map((c) => (c as Map)['plate']).toList(), <String>[
        'AA 11',
        'BB 22',
        'CC 33',
      ]);
      expect(cars[0]['odometerMiles'], 2300);
      expect(cars[1]['odometerMiles'], 4500);
      expect(cars[2]['odometerMiles'], 900);
      expect(find.text('Backup saved'), findsOneWidget);
    },
  );

  testWidgets('export cancellation and write errors stay distinct and safe', (
    tester,
  ) async {
    final store = _MemoryStore(_app(<Map<String, dynamic>>[_carJson()]));
    var mode = 'cancel';
    await _pumpHome(
      tester,
      store,
      exportBackup: (json, name) async {
        if (mode == 'error') {
          throw PlatformException(
            code: 'IO_ERROR',
            message: 'raw path C:\\secret\\backup.json',
          );
        }
        return false;
      },
    );

    await _tapSettingsTile(tester, 'Your data');
    await tester.tap(find.text('Download backup'));
    await tester.pumpAndSettle();
    expect(find.text('Export cancelled'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    mode = 'error';
    await _tapSettingsTile(tester, 'Your data');
    await tester.tap(find.text('Download backup'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not save the backup. Please try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('secret'), findsNothing);
  });

  testWidgets('export during a loading error is not available', (tester) async {
    final store = _MemoryStore(_app(<Map<String, dynamic>>[_carJson()]))
      ..loadError = const FormatException('Unsupported schema version 3');
    await _pumpHome(tester, store);

    expect(find.text('Could not load your data'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
    final settings = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.settings_rounded),
    );
    expect(settings.onPressed, isNull);
    expect(find.text('Download backup'), findsNothing);
  });

  testWidgets(
    'oversized and invalid UTF-8 restore errors keep current data intact',
    (tester) async {
      final original = _app(
        <Map<String, dynamic>>[_carJson(plate: 'AA 11', odometer: 2300)],
        selected: 'AA11',
        revision: 2,
      );
      for (final error in <({PlatformException exception, String message})>[
        (
          exception: PlatformException(
            code: 'FILE_TOO_LARGE',
            message: 'raw detail C:\\secret\\file',
          ),
          message: 'The backup file is too large. The maximum size is 1 MiB. Nothing was changed.',
        ),
        (
          exception: PlatformException(
            code: 'INVALID_UTF8',
            message: 'raw decoder detail',
          ),
          message: 'The backup file is not valid UTF-8. Nothing was changed. Please try again.',
        ),
      ]) {
        final store = _MemoryStore(original);
        await _pumpHome(
          tester,
          store,
          importBackup: () async => throw error.exception,
        );
        await _openRestoreFromSettings(tester);
        expect(find.text(error.message), findsOneWidget);
        expect(find.textContaining('secret'), findsNothing);
        expect(find.textContaining('raw'), findsNothing);
        expect(store.saveCalls, 0);
        expect(store.data.toJson(), original.toJson());
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets(
    'export to restore round-trip preserves all plates, figures, order and selection',
    (tester) async {
      final source = _app(
        <Map<String, dynamic>>[
          _carJson(
            plate: 'CC 33',
            odometer: 900,
            oilMileage: null,
            allowance: null,
            mot: null,
          ),
          _carJson(
            plate: 'AA 11',
            odometer: 2300,
            oilMileage: 1500,
            allowance: 6400,
            startMileage: 1200,
            mot: '2028-02-01',
            permit: '2028-03-01',
          ),
          _carJson(
            plate: 'BB 22',
            odometer: 4500,
            oilMileage: 3500,
            allowance: 7500,
            startMileage: 3200,
          ),
        ],
        selected: 'BB22',
        revision: 9,
      );
      final exports = <String>[];
      final sourceStore = _MemoryStore(source);
      await _pumpHome(
        tester,
        sourceStore,
        exportBackup: (json, name) async {
          exports.add(json);
          return true;
        },
      );
      await _tapSettingsTile(tester, 'Your data');
      await tester.tap(find.text('Download backup'));
      await tester.pumpAndSettle();
      expect(exports, hasLength(1));

      final targetStore = _MemoryStore(
        _app(
          <Map<String, dynamic>>[
            _carJson(
              plate: 'DD 44',
              odometer: 100,
              oilMileage: null,
              allowance: null,
              mot: null,
              permit: null,
            ),
          ],
          selected: 'DD44',
          revision: 4,
        ),
      );
      await tester.pumpWidget(const SizedBox());
      await _pumpHome(
        tester,
        targetStore,
        importBackup: () async => exports.single,
      );
      await _openRestoreFromSettings(tester);
      expect(find.text('Current cars: 1 · Backup cars: 3'), findsOneWidget);
      expect(find.text('Selected plate after restore: BB 22'), findsOneWidget);
      expect(
        find.text('Selected plate changes from DD 44 to BB 22.'),
        findsOneWidget,
      );
      await _confirmRestore(tester);
      await tester.pumpAndSettle();

      expect(targetStore.saveCalls, 1);
      expect(targetStore.data.dataRevision, 5);
      expect(targetStore.data.selected, 'BB22');
      expect(targetStore.data.cars.map((c) => c.plate).toList(), <String>[
        'CC 33',
        'AA 11',
        'BB 22',
      ]);
      expect(
        targetStore.data.cars.map((c) => c.toJson()).toList(),
        source.cars.map((c) => c.toJson()).toList(),
      );
      final live = targetStore.data.toJson();
      expect(live['type'], 'live');
      expect(live['schemaVersion'], 2);
      expect(live.containsKey('exportedAt'), isFalse);
      expect(find.text('Restored'), findsOneWidget);
      expect(find.text('4,500'), findsOneWidget);
    },
  );

  testWidgets(
    'restore preview compares per car, marks differences, current plate and warnings',
    (tester) async {
      final current = _app(
        <Map<String, dynamic>>[
          _carJson(
            plate: 'AA 11',
            odometer: 2300,
            updated: '2026-03-01',
            oilMileage: 1500,
            oilDate: '2026-02-01',
            allowance: 6400,
            startMileage: 1200,
            startDate: '2026-01-01',
            endDate: '2027-01-01',
            mot: '2027-05-01',
            permit: '2027-06-01',
          ),
          _carJson(
            plate: 'BB 22',
            odometer: 4500,
            updated: '2026-02-15',
            oilMileage: 3500,
            oilDate: '2026-01-20',
            allowance: 7500,
            startMileage: 3200,
            startDate: '2026-01-15',
            endDate: '2027-01-15',
            mot: '2027-07-01',
            permit: '2027-08-01',
          ),
        ],
        selected: 'AA11',
        revision: 3,
      );
      final backup = _app(
        <Map<String, dynamic>>[
          _carJson(
            plate: 'BB 22',
            odometer: 4000,
            updated: '2026-02-15',
            oilMileage: 3400,
            oilDate: '2026-01-10',
            allowance: 7000,
            startMileage: 3100,
            startDate: '2026-01-20',
            endDate: '2026-12-31',
            mot: '2027-06-01',
            permit: null,
          ),
          _carJson(
            plate: 'AA 11',
            odometer: 2500,
            updated: '2026-03-05',
            oilMileage: 1800,
            oilDate: '2026-02-10',
            allowance: 6500,
            startMileage: 1300,
            startDate: '2025-12-31',
            endDate: '2027-03-01',
            mot: '2027-06-01',
            permit: '2027-06-01',
          ),
          _carJson(
            plate: 'CC 33',
            odometer: 900,
            updated: null,
            oilMileage: null,
            allowance: null,
            mot: '2027-09-01',
            permit: null,
          ),
        ],
        selected: 'BB22',
        revision: 1,
      );
      final store = _MemoryStore(current);
      await _pumpHome(
        tester,
        store,
        importBackup: () async => _backupJsonString(backup),
      );
      await _openRestoreFromSettings(tester);

      expect(find.text('Export date: 09/03/2026'), findsOneWidget);
      expect(
        find.text('Restore will replace all current data.'),
        findsOneWidget,
      );
      expect(find.text('Current cars: 2 · Backup cars: 3'), findsOneWidget);
      expect(find.text('Selected plate after restore: BB 22'), findsOneWidget);
      expect(
        find.text('Selected plate changes from AA 11 to BB 22.'),
        findsOneWidget,
      );
      expect(find.textContaining('Car order changes.'), findsNothing);
      expect(find.text('Current'), findsOneWidget);

      final changedText = tester.widget<Text>(find.text('2,500 → 2,300'));
      expect(changedText.style!.color, const Color(0xff175cd3));
      final unchangedText = tester.widget<Text>(
        find.text('01/06/2027 → 01/06/2027'),
      );
      expect(unchangedText.style!.color, const Color(0xff0f1b2d));
      expect(find.text('05/03/2026 → 01/03/2026'), findsOneWidget);
      expect(find.text('10/02/2026 → 01/02/2026'), findsOneWidget);
      expect(find.text('1,800 → 1,500'), findsOneWidget);
      expect(find.text('4,300 → 4,200'), findsOneWidget);
      expect(find.text('6,500 → 6,400'), findsOneWidget);
      expect(find.text('1,300 → 1,200'), findsOneWidget);
      expect(find.text('31/12/2025 → 01/01/2026'), findsOneWidget);
      expect(find.text('01/03/2027 → 01/01/2027'), findsOneWidget);
      expect(find.text('01/09/2027'), findsOneWidget);

      expect(
        find.text('BB 22: backup odometer is lower than current.'),
        findsOneWidget,
      );
      expect(
        find.text('BB 22: backup oil mileage at change is lower than current.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'BB 22: backup oil last-change date is earlier than current.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('BB 22: backup insurance allowance is lower than current.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'BB 22: backup insurance start mileage is lower than current.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'BB 22: backup insurance period start date is later than current.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'BB 22: backup insurance period end date is earlier than current.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('BB 22: backup MOT renewal date is earlier than current.'),
        findsOneWidget,
      );
      expect(
        find.text('BB 22: backup removes the current Permit renewal date.'),
        findsOneWidget,
      );
      expect(find.textContaining('AA 11:'), findsNothing);
      expect(store.saveCalls, 0);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Review before restoring'), findsNothing);
      expect(store.saveCalls, 0);
    },
  );

  testWidgets(
    'non-regressive differences are shown explicitly with no regression warnings',
    (tester) async {
      final current = _app(<Map<String, dynamic>>[
        _carJson(
          plate: 'AA11',
          odometer: 100,
          updated: '2026-03-01',
          oilMileage: null,
          allowance: null,
          mot: null,
          permit: null,
        ),
      ], selected: 'AA11');
      final backup = _app(<Map<String, dynamic>>[
        _carJson(
          plate: 'aa 11',
          odometer: 500,
          updated: '2026-03-05',
          oilMileage: 300,
          oilDate: '2026-02-01',
          allowance: 4000,
          startMileage: 200,
          mot: '2027-05-01',
          permit: '2027-06-01',
        ),
      ], selected: 'AA11');
      final store = _MemoryStore(current);
      await _pumpHome(
        tester,
        store,
        importBackup: () async => _backupJsonString(backup),
      );
      await _openRestoreFromSettings(tester);

      expect(find.text('AA 11 → AA11'), findsOneWidget);
      expect(find.text('05/03/2026 → 01/03/2026'), findsOneWidget);
      expect(find.text('4,800 → Not set'), findsOneWidget);
      expect(find.text('3,700 → Not set'), findsOneWidget);
      expect(find.textContaining('lower than current'), findsNothing);
      expect(find.textContaining('earlier than current'), findsNothing);
      expect(find.textContaining('later than current'), findsNothing);
      expect(find.textContaining('removes the current'), findsNothing);
      expect(find.text('Current'), findsOneWidget);
      expect(store.saveCalls, 0);
    },
  );

  testWidgets(
    'selection and order differences are shown explicitly without warnings',
    (tester) async {
      final current = _app(<Map<String, dynamic>>[
        _carJson(plate: 'AA 11'),
        _carJson(plate: 'BB 22'),
      ], selected: 'AA11');
      final backup = _app(<Map<String, dynamic>>[
        _carJson(plate: 'BB 22'),
        _carJson(plate: 'AA 11'),
      ], selected: 'BB22');
      final store = _MemoryStore(current);
      await _pumpHome(
        tester,
        store,
        importBackup: () async => _backupJsonString(backup),
      );
      await _openRestoreFromSettings(tester);

      expect(
        find.text('Selected plate changes from AA 11 to BB 22.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Car order changes. Current order: AA 11, BB 22 · After restore: BB 22, AA 11',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('lower than current'), findsNothing);
      expect(find.textContaining('earlier than current'), findsNothing);
      expect(find.textContaining('later than current'), findsNothing);
      expect(find.textContaining('removes the current'), findsNothing);
      expect(store.saveCalls, 0);
    },
  );

  testWidgets(
    'restore refuses and repeats preview when state changes before execution',
    (tester) async {
      final store = _GatedStore(
        _app(
          <Map<String, dynamic>>[
            _carJson(plate: 'AA 11', odometer: 2300),
            _carJson(plate: 'BB 22', odometer: 4500),
          ],
          selected: 'AA11',
          revision: 3,
        ),
      );
      final backup = _app(
        <Map<String, dynamic>>[_carJson(plate: 'AA 11', odometer: 7800)],
        selected: 'AA11',
        revision: 1,
      );
      await _pumpHome(
        tester,
        store,
        importBackup: () async => _backupJsonString(backup),
      );

      await tester.tap(find.byKey(const Key('odometer-plate-switch')));
      await tester.pumpAndSettle();
      await tester.tap(_inDialog(find.text('BB 22')));
      await tester.pumpAndSettle();
      await _pumpUntil(tester, () => store.gates.length == 1);

      await _openRestoreFromSettings(tester);
      expect(find.text('Review before restoring'), findsOneWidget);
      expect(
        find.text('Selected plate changes from BB 22 to AA 11.'),
        findsNothing,
      );

      await _confirmRestore(tester);
      await tester.pumpAndSettle();
      expect(store.gates.length, 1);
      expect(find.text('Review before restoring'), findsNothing);

      store.gates[0].complete();
      await _pumpUntil(
        tester,
        () => find.text('Review before restoring').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();

      expect(store.completedSaves, 1);
      expect(store.gates.length, 1);
      expect(store.data.selected, 'BB22');
      expect(find.text('Review before restoring'), findsOneWidget);
      expect(
        find.text('Selected plate changes from BB 22 to AA 11.'),
        findsOneWidget,
      );
      expect(find.text('Selected plate after restore: AA 11'), findsOneWidget);

      await _confirmRestore(tester);
      await _pumpUntil(tester, () => store.gates.length == 2);
      store.gates[1].complete();
      await tester.pumpAndSettle();

      expect(store.completedSaves, 2);
      expect(store.data.cars.single.plate, 'AA 11');
      expect(store.data.selectedCar!.odometerMiles, 7800);
      expect(store.data.selected, 'AA11');
      expect(find.text('Restored'), findsOneWidget);
      expect(find.text('7,800'), findsOneWidget);
    },
  );

  testWidgets(
    'state change while preview is open re-previews instead of restoring old approval',
    (tester) async {
      final store = _GatedStore(
        _app(
          <Map<String, dynamic>>[
            _carJson(plate: 'AA 11', odometer: 2300),
            _carJson(plate: 'BB 22', odometer: 4500),
          ],
          selected: 'AA11',
          revision: 3,
        ),
      );
      final backup = _app(
        <Map<String, dynamic>>[_carJson(plate: 'AA 11', odometer: 7800)],
        selected: 'AA11',
        revision: 1,
      );
      await _pumpHome(
        tester,
        store,
        importBackup: () async => _backupJsonString(backup),
      );

      await tester.tap(find.byKey(const Key('odometer-plate-switch')));
      await tester.pumpAndSettle();
      await tester.tap(_inDialog(find.text('BB 22')));
      await tester.pumpAndSettle();
      await _pumpUntil(tester, () => store.gates.length == 1);

      await _openRestoreFromSettings(tester);
      expect(
        find.text('Selected plate changes from BB 22 to AA 11.'),
        findsNothing,
      );

      store.gates[0].complete();
      await _pumpUntil(tester, () => store.completedSaves == 1);
      await tester.pumpAndSettle();
      expect(find.text('Review before restoring'), findsOneWidget);

      await _confirmRestore(tester);
      await _pumpUntil(
        tester,
        () => find
            .text('Selected plate changes from BB 22 to AA 11.')
            .evaluate()
            .isNotEmpty,
      );
      await tester.pumpAndSettle();

      expect(store.completedSaves, 1);
      expect(store.gates.length, 1);
      expect(find.text('Review before restoring'), findsOneWidget);
      expect(find.text('Selected after restore: AA 11'), findsNothing);
      expect(find.text('Selected plate after restore: AA 11'), findsOneWidget);

      await _confirmRestore(tester);
      await _pumpUntil(tester, () => store.gates.length == 2);
      store.gates[1].complete();
      await tester.pumpAndSettle();
      expect(store.completedSaves, 2);
      expect(store.data.cars.single.plate, 'AA 11');
      expect(store.data.selectedCar!.odometerMiles, 7800);
    },
  );

  testWidgets(
    'restore preview during a loading error warns with no comparison lists',
    (tester) async {
      final store = _MemoryStore(
        _app(<Map<String, dynamic>>[
          _carJson(plate: 'OLD 11'),
        ], selected: 'OLD11'),
      )..loadError = const FormatException('Unsupported schema version 3');
      final backup = _app(<Map<String, dynamic>>[
        _carJson(plate: 'NEW 99', odometer: 3100),
      ], selected: 'NEW99');
      await _pumpHome(
        tester,
        store,
        importBackup: () async => _backupJsonString(backup),
      );

      expect(find.text('Could not load your data'), findsOneWidget);
      await tester.tap(find.text('Restore from backup'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Warning: the current saved data could not be read and will be replaced. The unreadable file will be kept under a dated archive name.',
        ),
        findsOneWidget,
      );
      expect(find.text('Backup cars: 1'), findsOneWidget);
      expect(find.text('Selected plate after restore: NEW 99'), findsOneWidget);
      expect(find.text('Backup → Current'), findsNothing);
      expect(find.textContaining('Current cars:'), findsNothing);

      await _confirmRestore(tester);
      await tester.pumpAndSettle();

      expect(store.saveCalls, 1);
      expect(store.data.selectedCar!.plate, 'NEW 99');
      expect(find.text('Could not load your data'), findsNothing);
      expect(find.text('NEW 99'), findsOneWidget);
      expect(find.text('3,100'), findsOneWidget);
      expect(find.text('Restored'), findsOneWidget);
    },
  );

  testWidgets(
    'failed restore keeps current data intact and shows a clear safe message',
    (tester) async {
      final original = _app(
        <Map<String, dynamic>>[_carJson(plate: 'AA 11', odometer: 2300)],
        selected: 'AA11',
        revision: 2,
      );
      final store = _MemoryStore(original)
        ..saveError = const FileSystemException(
          'Write failed',
          'C:\\secret\\data.json.tmp',
        );
      final backup = _app(<Map<String, dynamic>>[
        _carJson(plate: 'AA 11', odometer: 7800),
      ], selected: 'AA11');
      await _pumpHome(
        tester,
        store,
        importBackup: () async => _backupJsonString(backup),
      );

      await _openRestoreFromSettings(tester);
      await _confirmRestore(tester);
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Could not restore the backup. Nothing was changed. Please try again.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('secret'), findsNothing);
      expect(find.textContaining('Write failed'), findsNothing);
      expect(store.saveCalls, 0);
      expect(store.data.toJson(), original.toJson());
      expect(find.text('2,300'), findsOneWidget);
      expect(find.text('7,800'), findsNothing);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await _tapSettingsTile(tester, 'Your data');
      expect(find.text('Status: Save failed'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      store.saveError = null;
      await _openRestoreFromSettings(tester);
      await _confirmRestore(tester);
      await tester.pumpAndSettle();
      expect(store.saveCalls, 1);
      expect(store.data.selectedCar!.odometerMiles, 7800);
    },
  );

  testWidgets(
    'zero-state backup warns that it erases everything and stays at forced zero',
    (tester) async {
      final store = _MemoryStore(AppData.empty());
      String payload = _backupJsonString(
        AppData.empty(),
        exportedAt: '2026-04-10T10:00:00.000Z',
      );
      await _pumpHome(tester, store, importBackup: () async => payload);

      await tester.tap(find.text('Restore from backup'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Warning: this backup contains no cars. Restoring it will erase all current data.',
        ),
        findsOneWidget,
      );
      expect(find.text('Current cars: 0 · Backup cars: 0'), findsOneWidget);
      expect(find.text('Selected plate after restore: None'), findsOneWidget);
      expect(find.text('Backup → Current'), findsNothing);
      await _confirmRestore(tester);
      await tester.pumpAndSettle();
      expect(store.saveCalls, 1);
      expect(store.data.cars, isEmpty);
      expect(store.data.selected, isNull);
      expect(find.text('Number plate'), findsOneWidget);
      expect(find.text('Restored'), findsOneWidget);

      payload = _backupJsonString(
        _app(<Map<String, dynamic>>[
          _carJson(
            plate: 'ZZ 99',
            odometer: 1200,
            oilMileage: null,
            allowance: null,
            mot: null,
            permit: null,
          ),
        ], selected: 'ZZ99'),
      );
      await tester.tap(find.text('Restore from backup'));
      await tester.pumpAndSettle();
      expect(find.textContaining('contains no cars'), findsNothing);
      expect(find.text('Selected plate after restore: ZZ 99'), findsOneWidget);
      expect(find.text('Current cars: 0 · Backup cars: 1'), findsOneWidget);
      expect(find.text('Current'), findsOneWidget);
      await _confirmRestore(tester);
      await tester.pumpAndSettle();
      expect(store.saveCalls, 2);
      expect(store.data.selected, 'ZZ99');
      expect(store.data.selectedCar!.plate, 'ZZ 99');
      expect(find.text('1,200'), findsOneWidget);
    },
  );

  testWidgets(
    'invalid backups show distinct concise reasons and change nothing',
    (tester) async {
      final original = _app(
        <Map<String, dynamic>>[_carJson(plate: 'AA 11', odometer: 2300)],
        selected: 'AA11',
        revision: 2,
      );
      final valid = BackupData(
        data: original,
        exportedAt: '2026-03-09T10:00:00.000Z',
      ).toJson();

      final missingExport = Map<String, dynamic>.from(valid)
        ..remove('exportedAt');
      final noZone = Map<String, dynamic>.from(valid)
        ..['exportedAt'] = '2026-03-09T10:00:00';
      final unknownField = Map<String, dynamic>.from(valid)..['extra'] = 1;
      final duplicate = Map<String, dynamic>.from(valid)
        ..['cars'] = <dynamic>[
          _carJson(plate: 'AA 11'),
          _carJson(plate: 'AA11'),
        ]
        ..['selected'] = 'AA11';
      final numericText = Map<String, dynamic>.from(valid)
        ..['cars'] = <dynamic>[
          <String, dynamic>{
            ..._carJson(plate: 'AA 11'),
            'odometerMiles': '2300',
          },
        ];
      final badSelected = Map<String, dynamic>.from(valid)
        ..['selected'] = 'ZZ99';

      final payloads = <({String body, String reason})>[
        (
          body: jsonEncode(<String, dynamic>{
            'schemaVersion': 1,
            'plateNumber': 'OLD 1',
          }),
          reason: BackupData.oldFormatMessage,
        ),
        (
          body: jsonEncode(<String, dynamic>{
            'schemaVersion': 3,
            'type': 'backup',
            'exportedAt': '2026-03-09T10:00:00.000Z',
            'selected': null,
            'cars': <dynamic>[],
          }),
          reason: BackupData.futureFormatMessage,
        ),
        (
          body: jsonEncode(missingExport),
          reason: 'Backup is missing field: exportedAt',
        ),
        (
          body: jsonEncode(noZone),
          reason: 'The backup export date must be a date and time with a time zone.',
        ),
        (
          body: jsonEncode(unknownField),
          reason: 'Backup has an unknown field: extra',
        ),
        (body: jsonEncode(duplicate), reason: 'Duplicate plate'),
        (
          body: jsonEncode(numericText),
          reason: 'odometerMiles must be a whole number',
        ),
        (
          body: jsonEncode(badSelected),
          reason: 'selected plate is not in the list',
        ),
      ];
      var index = 0;
      final store = _MemoryStore(original);
      await _pumpHome(
        tester,
        store,
        importBackup: () async => payloads[index++].body,
      );

      await _openRestoreFromSettings(tester);
      for (var i = 0; i < payloads.length; i++) {
        expect(find.text('Invalid backup file'), findsOneWidget);
        expect(find.text(payloads[i].reason), findsOneWidget);
        expect(store.saveCalls, 0);
        expect(store.data.toJson(), original.toJson());
        if (i == payloads.length - 1) {
          await tester.tap(find.text('Close'));
        } else {
          await tester.tap(find.text('Try another file'));
        }
        await tester.pumpAndSettle();
      }
      expect(find.text('Invalid backup file'), findsNothing);
      expect(index, payloads.length);
      expect(store.saveCalls, 0);
      expect(store.data.toJson(), original.toJson());
      expect(find.text('2,300'), findsOneWidget);
    },
  );

  testWidgets(
    'multi-car restore preview fits at 320dp width and text scale 2.0',
    (tester) async {
      final current = _app(<Map<String, dynamic>>[
        _carJson(
          plate: 'AA 11',
          odometer: 9876543,
          oilMileage: 0,
          oilDate: '2024-01-01',
          allowance: 9999999,
          startMileage: 0,
          startDate: '1955-02-03',
          endDate: '2088-04-05',
          mot: '2099-11-30',
          permit: '1902-03-04',
        ),
        _carJson(
          plate: 'BB 22',
          odometer: 1234567,
          oilMileage: 1200000,
          oilDate: '2026-01-01',
          allowance: 9999999,
          startMileage: 0,
          startDate: '2026-01-01',
          endDate: '2027-01-01',
          mot: null,
          permit: null,
        ),
      ], selected: 'AA11');
      final backup = _app(<Map<String, dynamic>>[
        _carJson(
          plate: 'BB 22',
          odometer: 9999999,
          oilMileage: 0,
          oilDate: '2026-02-01',
          allowance: 9999999,
          startMileage: 0,
          startDate: '2026-02-01',
          endDate: '2027-02-01',
          mot: null,
          permit: null,
        ),
        _carJson(
          plate: 'AA 11',
          odometer: 9999999,
          oilMileage: 0,
          oilDate: '2026-02-01',
          allowance: 9999999,
          startMileage: 0,
          startDate: '2026-02-01',
          endDate: '2027-02-01',
          mot: '2099-11-30',
          permit: '1902-03-04',
        ),
      ], selected: 'BB22');
      final store = _MemoryStore(current);
      await _pumpHome(
        tester,
        store,
        importBackup: () async => _backupJsonString(backup),
        textScale: 2.0,
        width: 320,
        height: 1000,
      );
      await _openRestoreFromSettings(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('9,999,999 → 9,876,543'), findsOneWidget);
      expect(find.text('9,999,999 → 1,234,567'), findsOneWidget);
      expect(find.text('Restore'), findsOneWidget);
      expect(store.saveCalls, 0);
    },
  );

  group('restore during loading error storage safety', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('mycar_stage4_restore_');
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    List<String> names() =>
        dir
            .listSync()
            .map((e) => e.path.split(Platform.pathSeparator).last)
            .toList()
          ..sort();

    test('restore during a future-version load error keeps a valid previous generation and archives the file dated', () async {
      final store = DataStore(dir);
      final first = _app(
        <Map<String, dynamic>>[_carJson(plate: 'AA 11', odometer: 2300)],
        selected: 'AA11',
        revision: 1,
      );
      final second = _app(
        <Map<String, dynamic>>[_carJson(plate: 'AA 11', odometer: 2400)],
        selected: 'AA11',
        revision: 2,
      );
      await store.save(first);
      await store.save(second);
      final original = File('${dir.path}/data.json');
      final previous = File('${dir.path}/data.prev.json');
      final previousBefore = await previous.readAsString();
      const futureRaw =
          '{"schemaVersion":3,"type":"live","selected":null,"dataRevision":0,"cars":[]}';
      await original.writeAsString(futureRaw);

      await expectLater(store.load(), throwsFormatException);

      final backup = BackupData(
        data: _app(<Map<String, dynamic>>[
          _carJson(plate: 'NEW 99', odometer: 3100),
        ], selected: 'NEW99'),
        exportedAt: '2026-03-09T10:00:00.000Z',
      );
      final restored = AppData.empty().restoreFromBackup(backup);
      await store.save(restored);

      expect(await previous.readAsString(), previousBefore);
      final archived = names()
          .where((n) => n.startsWith('data.archive-'))
          .toList();
      expect(archived, hasLength(1));
      expect(
        await File('${dir.path}/${archived.single}').readAsString(),
        futureRaw,
      );
      final live =
          jsonDecode(await original.readAsString()) as Map<String, dynamic>;
      expect(live['type'], 'live');
      expect(live['schemaVersion'], 2);
      expect(live.containsKey('exportedAt'), isFalse);
      expect(live['selected'], 'NEW99');
      final loaded = await store.load();
      expect(loaded.selectedCar!.plate, 'NEW 99');
      expect(loaded.dataRevision, 1);
    });

    test(
      'restore during a corrupt load error archives the corrupt file dated',
      () async {
        final store = DataStore(dir);
        final original = File('${dir.path}/data.json');
        const corrupt = '{not valid json';
        await original.writeAsString(corrupt);
        await expectLater(store.load(), throwsFormatException);

        final backup = BackupData(
          data: _app(<Map<String, dynamic>>[
            _carJson(plate: 'NEW 99', odometer: 3100),
          ], selected: 'NEW99'),
          exportedAt: '2026-03-09T10:00:00.000Z',
        );
        await store.save(AppData.empty().restoreFromBackup(backup));

        final archived = names()
            .where((n) => n.startsWith('data.archive-'))
            .toList();
        expect(archived, hasLength(1));
        expect(
          await File('${dir.path}/${archived.single}').readAsString(),
          corrupt,
        );
        expect(await File('${dir.path}/data.prev.json').exists(), isFalse);
        final loaded = await store.load();
        expect(loaded.selectedCar!.plate, 'NEW 99');
      },
    );

    test(
      'restore during an invalid previous-generation load error archives it dated',
      () async {
        final store = DataStore(dir);
        final previous = File('${dir.path}/data.prev.json');
        const corrupt = '{not valid previous json';
        await previous.writeAsString(corrupt);
        await expectLater(store.load(), throwsFormatException);

        final backup = BackupData(
          data: _app(<Map<String, dynamic>>[
            _carJson(plate: 'NEW 99', odometer: 3100),
          ], selected: 'NEW99'),
          exportedAt: '2026-03-09T10:00:00.000Z',
        );
        await store.save(AppData.empty().restoreFromBackup(backup));

        expect(await previous.exists(), isFalse);
        final archived = names()
            .where((n) => n.startsWith('data.archive-'))
            .toList();
        expect(archived, hasLength(1));
        expect(
          await File('${dir.path}/${archived.single}').readAsString(),
          corrupt,
        );
        final loaded = await store.load();
        expect(loaded.selectedCar!.plate, 'NEW 99');
      },
    );

    test(
      'restore during an invalid orphan temporary load error archives it dated',
      () async {
        final store = DataStore(dir);
        final orphan = File('${dir.path}/data.json.tmp.123.456.0');
        const corrupt = '{not valid orphan json';
        await orphan.writeAsString(corrupt);
        await expectLater(store.load(), throwsFormatException);

        final backup = BackupData(
          data: _app(<Map<String, dynamic>>[
            _carJson(plate: 'NEW 99', odometer: 3100),
          ], selected: 'NEW99'),
          exportedAt: '2026-03-09T10:00:00.000Z',
        );
        await store.save(AppData.empty().restoreFromBackup(backup));

        expect(await orphan.exists(), isFalse);
        final archived = names()
            .where((n) => n.startsWith('data.archive-'))
            .toList();
        expect(archived, hasLength(1));
        expect(
          await File('${dir.path}/${archived.single}').readAsString(),
          corrupt,
        );
        final loaded = await store.load();
        expect(loaded.selectedCar!.plate, 'NEW 99');
        expect(await File('${dir.path}/${archived.single}').exists(), isTrue);
      },
    );

    test(
      'failed install leaves an invalid previous generation and orphan in place',
      () async {
        final backup = BackupData(
          data: _app(<Map<String, dynamic>>[
            _carJson(plate: 'NEW 99', odometer: 3100),
          ], selected: 'NEW99'),
          exportedAt: '2026-03-09T10:00:00.000Z',
        );

        final previousStore = _FailingInstallStore(dir);
        final previous = File('${dir.path}/data.prev.json');
        const badPrevious = '{bad previous';
        await previous.writeAsString(badPrevious);
        await expectLater(previousStore.load(), throwsFormatException);
        previousStore.failTempInstall = true;
        await expectLater(
          previousStore.save(AppData.empty().restoreFromBackup(backup)),
          throwsA(isA<FileSystemException>()),
        );
        expect(await previous.readAsString(), badPrevious);
        expect(names(), <String>['data.prev.json']);

        await previous.delete();
        final orphan = File('${dir.path}/data.json.tmp.123.456.0');
        const badOrphan = '{bad orphan';
        await orphan.writeAsString(badOrphan);
        final orphanStore = _FailingInstallStore(dir);
        await expectLater(orphanStore.load(), throwsFormatException);
        orphanStore.failTempInstall = true;
        await expectLater(
          orphanStore.save(AppData.empty().restoreFromBackup(backup)),
          throwsA(isA<FileSystemException>()),
        );
        expect(await orphan.readAsString(), badOrphan);
        expect(names(), <String>['data.json.tmp.123.456.0']);
      },
    );
  });
}
