import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

Map<String, dynamic> _carJson({
  String plate = 'SN 101',
  int odometer = 1234,
  String? updated = '2026-01-15',
}) => <String, dynamic>{
  'plate': plate,
  'odometerMiles': odometer,
  'odometerUpdated': updated,
  'oil': null,
  'insurance': null,
  'renewals': <String, dynamic>{'mot': null, 'permit': null},
};

CarData _car(String plate, {int odometer = 1234}) =>
    CarData.fromJson(_carJson(plate: plate, odometer: odometer));

AppData _single({
  String plate = 'SN 101',
  int odometer = 1234,
  int revision = 1,
}) => AppData.single(_car(plate, odometer: odometer), dataRevision: revision);

AppData _appData(List<CarData> cars, {String? selected, int revision = 1}) {
  final data = AppData(
    cars: cars,
    selected: selected ?? cars.first.canonicalPlate,
    dataRevision: revision,
  );
  data.validateInvariants();
  return data;
}

Map<String, dynamic> _backupJson({
  String plate = 'SN 101',
  int odometer = 9000,
}) {
  final normalized = PlateNumber.normalize(plate);
  return <String, dynamic>{
    'schemaVersion': 2,
    'type': 'backup',
    'exportedAt': '2026-05-05T10:00:00.000Z',
    'selected': PlateNumber.canonicalOf(normalized),
    'cars': <dynamic>[
      _carJson(plate: normalized, odometer: odometer, updated: '2026-05-04'),
    ],
  };
}

class _NoticeStore extends DataStore {
  _NoticeStore(this.data, this.notice) : super(Directory.systemTemp);

  final AppData data;
  final String? notice;

  @override
  Future<AppData> load() async => AppData.fromLiveJson(data.toJson());

  @override
  String? get loadNotice => notice;
}

class _ErrorStore extends DataStore {
  _ErrorStore(this.data) : super(Directory.systemTemp);

  AppData data;
  Object? loadError;
  int saveCalls = 0;

  @override
  Future<AppData> load() async {
    final error = loadError;
    if (error != null) throw error;
    return AppData.fromLiveJson(data.toJson());
  }

  @override
  Future<void> save(AppData next) async {
    data = AppData.fromLiveJson(next.toJson());
    saveCalls++;
  }
}

class _GatedStore extends DataStore {
  _GatedStore(this.data) : super(Directory.systemTemp);

  AppData data;
  final List<Completer<void>> gates = <Completer<void>>[];
  final List<Object?> gateErrors = <Object?>[];
  int completedSaves = 0;

  @override
  Future<AppData> load() async => AppData.fromLiveJson(data.toJson());

  @override
  Future<void> save(AppData next) async {
    final index = gates.length;
    final gate = Completer<void>();
    gates.add(gate);
    await gate.future;
    final error = index < gateErrors.length ? gateErrors[index] : null;
    if (error != null) throw error;
    data = AppData.fromLiveJson(next.toJson());
    completedSaves++;
  }

  void failGate(int index, Object error) {
    while (gateErrors.length <= index) {
      gateErrors.add(null);
    }
    gateErrors[index] = error;
  }
}

class _FailingRenameStore extends DataStore {
  _FailingRenameStore(super.baseDir);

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

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 60 && !condition(); i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  expect(condition(), isTrue);
}

Future<void> _pumpHome(
  WidgetTester tester,
  DataStore store, {
  Future<String?> Function()? importBackup,
  Future<bool> Function(String json, String name)? exportBackup,
}) async {
  _setSurface(tester);
  await tester.pumpWidget(
    MaterialApp(
      home: HomeScreen(
        store: store,
        importBackup: importBackup,
        exportBackup: exportBackup,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _setSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _tapSettingsTile(WidgetTester tester, String title) async {
  final dialog = find.byType(Dialog);
  final tile = find.descendant(of: dialog, matching: find.text(title));
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

Future<void> _openSettingsTile(WidgetTester tester, String title) async {
  final settings = find.byTooltip('Settings');
  await tester.ensureVisible(settings);
  await tester.pumpAndSettle();
  await tester.tap(settings);
  await tester.pumpAndSettle();
  await _tapSettingsTile(tester, title);
}

Future<void> _openPlatePage(WidgetTester tester) =>
    _openSettingsTile(tester, 'Number plate');

Finder _inDialog(Finder finder) =>
    find.descendant(of: find.byType(Dialog), matching: finder);

String _fieldText(WidgetTester tester, int index) =>
    tester.widget<TextField>(find.byType(TextField).at(index)).controller!.text;

Future<void> _confirmRestore(WidgetTester tester) async {
  await tester.tap(find.text('Restore'));
  await tester.pump();
}

void main() {
  group('previous generation and safe saving', () {
    late Directory dir;
    late DataStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('mycar_safe_saving_');
      store = DataStore(dir);
    });

    tearDown(() async {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    });

    File original() => File('${dir.path}/data.json');
    File previous() => File('${dir.path}/data.prev.json');

    List<String> folderNames() =>
        dir
            .listSync()
            .map((e) => e.path.split(Platform.pathSeparator).last)
            .toList()
          ..sort();

    List<String> archives() =>
        folderNames().where((n) => n.startsWith('data.archive-')).toList();

    test(
      'data-changing save rotates the original file to previous generation',
      () async {
        final first = _single(odometer: 1234);
        final second = first.updateCar(
          'SN101',
          (car) => car.copyWith(odometerMiles: 1300),
        );

        await store.save(first);
        expect(folderNames(), <String>['data.json']);

        await store.save(second);
        expect(folderNames(), <String>['data.json', 'data.prev.json']);
        expect(jsonDecode(await previous().readAsString()), first.toJson());
        expect(jsonDecode(await original().readAsString()), second.toJson());
        expect((await store.load()).toJson(), second.toJson());
        expect(store.loadNotice, isNull);
      },
    );

    test('selection-only saves do not rotate and deletion stays recoverable until the next data change', () async {
      final three = AppData.empty()
          .addCar('AA 11')
          .addCar('BB 22')
          .addCar('CC 33');
      await store.save(three);

      final deleted = three.deleteCar('CC33');
      await store.save(deleted);
      expect(jsonDecode(await previous().readAsString()), three.toJson());
      expect(jsonDecode(await original().readAsString()), deleted.toJson());

      final selected = deleted.selectCar('BB22');
      expect(selected.dataRevision, deleted.dataRevision);
      await store.save(selected);
      expect(folderNames(), <String>['data.json', 'data.prev.json']);
      expect(
        jsonDecode(await previous().readAsString()),
        three.toJson(),
        reason: 'selection-only save must not erase the deletion safety net',
      );
      expect(jsonDecode(await original().readAsString()), selected.toJson());
      expect(
        AppData.fromLiveJson(jsonDecode(await previous().readAsString()))
            .carWithCanonical('CC33'),
        isNotNull,
      );

      final edited = selected.updateCar(
        'BB22',
        (car) => car.copyWith(odometerMiles: 1500),
      );
      await store.save(edited);
      expect(folderNames(), <String>['data.json', 'data.prev.json']);
      expect(jsonDecode(await previous().readAsString()), selected.toJson());
      expect(jsonDecode(await original().readAsString()), edited.toJson());
      expect(
        AppData.fromLiveJson(jsonDecode(await previous().readAsString()))
            .carWithCanonical('CC33'),
        isNull,
      );
    });

    test('corrupt original falls back once, archives dated, keeps previous as is on first save and rotates on the next', () async {
      final first = _single(odometer: 1234);
      final second = first.updateCar(
        'SN101',
        (car) => car.copyWith(odometerMiles: 1400),
      );
      await store.save(first);
      await store.save(second);
      expect(jsonDecode(await previous().readAsString()), first.toJson());
      expect(jsonDecode(await original().readAsString()), second.toJson());

      const corrupt = '{"schemaVersion":2,"type":"live", broken';
      await original().writeAsString(corrupt);
      final staleTemp = File('${dir.path}/data.json.tmp.stale');
      await staleTemp.writeAsString('stale temporary');

      final recovered = await store.load();
      expect(recovered.toJson(), first.toJson());
      expect(
        store.loadNotice,
        'Your saved data was missing or damaged. The data went back one step to the previous save.',
      );
      expect(await original().exists(), isFalse);
      expect(await staleTemp.exists(), isFalse);
      expect(jsonDecode(await previous().readAsString()), first.toJson());
      expect(archives().length, 1);
      final archive = File('${dir.path}/${archives().single}');
      expect(await archive.readAsString(), corrupt);

      // Simulated death after fallback before the first successful save.
      final reloaded = await store.load();
      expect(reloaded.toJson(), first.toJson());
      expect(store.loadNotice, contains('went back one step'));
      expect(archives().length, 1);
      expect(await original().exists(), isFalse);

      final third = reloaded.updateCar(
        'SN101',
        (car) => car.copyWith(odometerMiles: 1500),
      );
      await store.save(third);
      expect(folderNames(), <String>[
        archives().single,
        'data.json',
        'data.prev.json',
      ]);
      expect(
        jsonDecode(await previous().readAsString()),
        first.toJson(),
        reason: 'first save after fallback keeps the generation as it is',
      );
      expect(jsonDecode(await original().readAsString()), third.toJson());

      final fourth = third.updateCar(
        'SN101',
        (car) => car.copyWith(odometerMiles: 1600),
      );
      await store.save(fourth);
      expect(archives().length, 1);
      expect(folderNames(), <String>[
        archives().single,
        'data.json',
        'data.prev.json',
      ]);
      expect(
        jsonDecode(await previous().readAsString()),
        third.toJson(),
        reason: 'rotation resumes on the next data-changing save',
      );
      expect(jsonDecode(await original().readAsString()), fourth.toJson());
    });

    test('orphan temporary recovery is cancelled while previous generation exists and cleaned on success', () async {
      final first = _single(odometer: 1234);
      final second = first.updateCar(
        'SN101',
        (car) => car.copyWith(odometerMiles: 1400),
      );
      await store.save(first);
      await store.save(second);
      await original().delete();

      final orphan = File('${dir.path}/data.json.tmp.999.1.0');
      await orphan.writeAsString(jsonEncode(_single(odometer: 9999).toJson()));

      final loaded = await store.load();
      expect(loaded.toJson(), first.toJson());
      expect(store.loadNotice, contains('went back one step'));
      expect(await original().exists(), isFalse);
      expect(await orphan.exists(), isFalse);
      expect(folderNames(), <String>['data.prev.json']);
    });

    test('invalid previous generation is a load error and orphan recovery stays cancelled', () async {
      const badPrev = '{broken previous';
      await previous().writeAsString(badPrev);
      final orphan = File('${dir.path}/data.json.tmp.999.1.0');
      final orphanRaw = jsonEncode(_single(odometer: 9999).toJson());
      await orphan.writeAsString(orphanRaw);

      await expectLater(store.load(), throwsFormatException);

      expect(await previous().readAsString(), badPrev);
      expect(await orphan.readAsString(), orphanRaw);
      expect(await original().exists(), isFalse);
      expect(store.loadNotice, isNull);
    });

    test('future version is untouched with no fallback, and an explicit save during the loading error keeps the valid generation', () async {
      final first = _single(odometer: 1234);
      final second = first.updateCar(
        'SN101',
        (car) => car.copyWith(odometerMiles: 1400),
      );
      await store.save(first);
      await store.save(second);
      final prevBefore = await previous().readAsString();
      const futureRaw =
          '{"schemaVersion":3,"type":"live","selected":null,"dataRevision":0,"cars":[]}';
      await original().writeAsString(futureRaw);

      await expectLater(
        store.load(),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'Unsupported schema version 3',
          ),
        ),
      );
      expect(await original().readAsString(), futureRaw);
      expect(await previous().readAsString(), prevBefore);
      expect(store.loadNotice, isNull);
      expect(archives(), isEmpty);

      final restored = AppData.empty().addCar('NEW 99');
      await store.save(restored);
      expect(folderNames(), <String>[
        archives().single,
        'data.json',
        'data.prev.json',
      ]);
      expect(
        await File('${dir.path}/${archives().single}').readAsString(),
        futureRaw,
      );
      expect(await previous().readAsString(), prevBefore);
      expect(jsonDecode(await original().readAsString()), restored.toJson());
      expect((await store.load()).toJson(), restored.toJson());
      expect(store.loadNotice, isNull);
    });

    test(
      'future version encoded as an integral double stays untouched and is not archived',
      () async {
        final first = _single(odometer: 1234);
        final second = first.updateCar(
          'SN101',
          (car) => car.copyWith(odometerMiles: 1400),
        );
        await store.save(first);
        await store.save(second);
        final prevBefore = await previous().readAsString();
        const futureRaw =
            '{"schemaVersion":3.0,"type":"live","selected":null,"dataRevision":0,"cars":[]}';
        await original().writeAsString(futureRaw);

        await expectLater(
          store.load(),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'Unsupported schema version 3',
            ),
          ),
        );
        expect(await original().readAsString(), futureRaw);
        expect(await previous().readAsString(), prevBefore);
        expect(store.loadNotice, isNull);
        expect(archives(), isEmpty);
      },
    );

    test('simulated death at each save step keeps data intact and removes temps', () async {
      final first = _single(odometer: 1234);
      final second = first.updateCar(
        'SN101',
        (car) => car.copyWith(odometerMiles: 1400),
      );
      final third = second.updateCar(
        'SN101',
        (car) => car.copyWith(odometerMiles: 1500),
      );

      // Death after temp write, before moving the original.
      await original().writeAsString(jsonEncode(second.toJson()));
      await previous().writeAsString(jsonEncode(first.toJson()));
      final tempBeforeMove = File('${dir.path}/data.json.tmp.1.1.0');
      await tempBeforeMove.writeAsString(jsonEncode(third.toJson()));
      expect((await store.load()).toJson(), second.toJson());
      expect(store.loadNotice, isNull);
      expect(await tempBeforeMove.exists(), isFalse);
      expect(folderNames(), <String>['data.json', 'data.prev.json']);

      // Death after original moved to previous, before the new file installed.
      await original().delete();
      await previous().writeAsString(jsonEncode(second.toJson()));
      final tempAfterMove = File('${dir.path}/data.json.tmp.1.2.0');
      await tempAfterMove.writeAsString(jsonEncode(third.toJson()));
      expect((await store.load()).toJson(), second.toJson());
      expect(store.loadNotice, contains('went back one step'));
      expect(await tempAfterMove.exists(), isFalse);
      expect(await original().exists(), isFalse);
      expect(folderNames(), <String>['data.prev.json']);

      // After the new file is installed, the original wins with no notice.
      await original().writeAsString(jsonEncode(third.toJson()));
      expect((await store.load()).toJson(), third.toJson());
      expect(store.loadNotice, isNull);
      expect(folderNames(), <String>['data.json', 'data.prev.json']);
    });

    test(
      'stale temporaries are cleaned on successful load, not after every save',
      () async {
        final first = _single(odometer: 1234);
        await store.save(first);
        final stale = File('${dir.path}/data.json.tmp.old.1.0');
        await stale.writeAsString('old temporary');

        final second = first.updateCar(
          'SN101',
          (car) => car.copyWith(odometerMiles: 1400),
        );
        await store.save(second);
        expect(await stale.exists(), isTrue);

        await store.load();
        expect(await stale.exists(), isFalse);
      },
    );

    test('install failure after moving the original returns it to place and cleans the temp', () async {
      final failing = _FailingRenameStore(dir);
      final first = _single(odometer: 1234);
      final second = first.updateCar(
        'SN101',
        (car) => car.copyWith(odometerMiles: 1400),
      );
      await failing.save(first);
      expect(folderNames(), <String>['data.json']);

      failing.failTempInstall = true;
      await expectLater(
        failing.save(second),
        throwsA(isA<FileSystemException>()),
      );
      failing.failTempInstall = false;

      expect(folderNames(), <String>['data.json']);
      expect(jsonDecode(await original().readAsString()), first.toJson());
      expect(await previous().exists(), isFalse);
      expect((await failing.load()).toJson(), first.toJson());
      expect(failing.loadNotice, isNull);
    });

    test(
      'dataRevision upper limit is refused before writing and on load',
      () async {
        final good = _single();
        await store.save(good);
        final before = await original().readAsString();

        final tooHigh = AppData(
          cars: good.cars,
          selected: good.selected,
          dataRevision: maxDataRevision + 1,
        );
        await expectLater(store.save(tooHigh), throwsFormatException);
        expect(await original().readAsString(), before);
        expect(await previous().exists(), isFalse);
        expect(folderNames(), <String>['data.json']);

        await original().writeAsString(jsonEncode(tooHigh.toJson()));
        await expectLater(store.load(), throwsFormatException);
        expect(await original().readAsString(), jsonEncode(tooHigh.toJson()));
      },
    );

    test('deletion and re-addition changes revision so old captured forms are stale', () {
      final base = AppData.empty().addCar('AB 12');
      final captured = base.dataRevision;
      final deleted = base.deleteCar('AB12');
      final readded = deleted.addCar('AB 12');
      expect(readded.dataRevision, greaterThan(captured));
      expect(readded.dataRevision, isNot(captured));
      expect(readded.selected, 'AB12');
    });

    test('selection moved to another car does not redirect a captured edit', () {
      final base = AppData.empty().addCar('AA 11').addCar('BB 22');
      final capturedRevision = base.dataRevision;
      final moved = base.selectCar('BB22');
      expect(moved.dataRevision, capturedRevision);

      final edited = moved.updateCar(
        'AA11',
        (car) => car.copyWith(
          odometerMiles: 1234,
          odometerUpdated: DateTime(2026, 1, 2),
        ),
      );
      expect(edited.carWithCanonical('AA11')!.odometerMiles, 1234);
      expect(edited.carWithCanonical('BB22')!.odometerMiles, 0);
      expect(edited.selected, 'BB22');
      expect(edited.dataRevision, capturedRevision + 1);
    });

    test(
      'display-only correction keeps revision so a captured form stays valid',
      () {
        final spaced = AppData.single(CarData.blank('AB 12'), dataRevision: 3);
        final capturedRevision = spaced.dataRevision;
        final capturedCanonical = spaced.selectedCar!.canonicalPlate;
        final corrected = spaced.correctPlate(capturedCanonical, 'AB12');
        expect(corrected.dataRevision, capturedRevision);
        expect(corrected.carWithCanonical(capturedCanonical)!.plate, 'AB12');

        final saved = corrected.updateCar(
          capturedCanonical,
          (car) => car.copyWith(
            odometerMiles: 1111,
            odometerUpdated: DateTime(2026, 1, 2),
          ),
        );
        expect(saved.dataRevision, capturedRevision + 1);
        expect(saved.selectedCar!.plate, 'AB12');
        expect(saved.selectedCar!.odometerMiles, 1111);
      },
    );
  });

  group('safe saving in the screen', () {
    testWidgets(
      'fallback notice from the store is shown with the recovered data',
      (tester) async {
        const notice =
            'Your saved data was missing or damaged. The data went back one step to the previous save.';
        final store = _NoticeStore(
          _single(plate: 'OLD 11', odometer: 1234),
          notice,
        );

        await _pumpHome(tester, store);

        expect(find.text('Could not load your data'), findsNothing);
        expect(find.text(notice), findsOneWidget);
        expect(find.text('1,234'), findsOneWidget);
      },
    );

    testWidgets('no fallback notice is shown when the store loads normally', (
      tester,
    ) async {
      const notice =
          'Your saved data was missing or damaged. The data went back one step to the previous save.';
      await _pumpHome(tester, _NoticeStore(_single(odometer: 1234), null));

      expect(find.text('1,234'), findsOneWidget);
      expect(find.text(notice), findsNothing);
    });

    testWidgets(
      'latest failed switch rolls back to the saved switch and names both plates',
      (tester) async {
        final store = _GatedStore(
          _appData(<CarData>[
            _car('AAA 111', odometer: 3200),
            _car('BBB 222', odometer: 4100),
            _car('CCC 333', odometer: 5200),
          ]),
        );
        await _pumpHome(tester, store);

        await tester.tap(find.byKey(const Key('odometer-plate-switch')));
        await tester.pumpAndSettle();
        await tester.tap(_inDialog(find.text('BBB 222')));
        await tester.pumpAndSettle();
        await _pumpUntil(tester, () => store.gates.length == 1);
        expect(find.text('BBB 222'), findsOneWidget);

        await tester.tap(find.byKey(const Key('odometer-plate-switch')));
        await tester.pumpAndSettle();
        await tester.tap(_inDialog(find.text('CCC 333')));
        await tester.pumpAndSettle();
        expect(find.text('CCC 333'), findsOneWidget);

        store.gates[0].complete();
        await _pumpUntil(tester, () => store.gates.length == 2);
        expect(store.data.selected, 'BBB222');
        expect(find.text('CCC 333'), findsOneWidget);

        store.failGate(1, StateError('second write failed'));
        store.gates[1].complete();
        await tester.pumpAndSettle();

        expect(store.completedSaves, 1);
        expect(store.data.selected, 'BBB222');
        expect(find.text('BBB 222'), findsOneWidget);
        expect(find.text('CCC 333'), findsNothing);
        expect(
          find.text('Could not switch to CCC 333. Showing BBB 222.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'edit for a plate removed by a pending restore is refused and never lands on another plate',
      (tester) async {
        final store = _GatedStore(_single(plate: 'AAA 111', odometer: 3200));
        await _pumpHome(
          tester,
          store,
          importBackup: () async =>
              jsonEncode(_backupJson(plate: 'BBB 222', odometer: 4100)),
        );

        await _openSettingsTile(tester, 'Your data');
        await tester.tap(find.text('Restore from backup'));
        await tester.pumpAndSettle();
        await _confirmRestore(tester);
        await _pumpUntil(tester, () => store.gates.length == 1);

        await _openSettingsTile(tester, 'Update reading');
        expect(
          _inDialog(find.text('Update reading · AAA 111')),
          findsOneWidget,
        );
        await tester.enterText(find.byType(TextField), '3500');
        await tester.pump();

        store.gates[0].complete();
        await _pumpUntil(tester, () => store.completedSaves == 1);
        await tester.pumpAndSettle();
        expect(
          _inDialog(find.text('Update reading · AAA 111')),
          findsOneWidget,
        );

        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(find.text('That car is no longer available'), findsOneWidget);
        expect(
          _inDialog(find.text('Update reading · AAA 111')),
          findsOneWidget,
        );
        expect(_fieldText(tester, 0), '3500');
        expect(store.gates.length, 1);
        expect(store.data.cars.single.plate, 'BBB 222');
        expect(store.data.selectedCar!.odometerMiles, 4100);
      },
    );

    testWidgets(
      'stale revision after a pending restore is refused and truthful persistence stays saved',
      (tester) async {
        final store = _GatedStore(_single(plate: 'SN 101', odometer: 1234));
        await _pumpHome(
          tester,
          store,
          importBackup: () async =>
              jsonEncode(_backupJson(plate: 'SN 101', odometer: 9000)),
        );

        await _openSettingsTile(tester, 'Your data');
        await tester.tap(find.text('Restore from backup'));
        await tester.pumpAndSettle();
        await _confirmRestore(tester);
        await _pumpUntil(tester, () => store.gates.length == 1);

        await _openSettingsTile(tester, 'Update reading');
        await tester.enterText(find.byType(TextField), '1500');
        await tester.pump();

        store.gates[0].complete();
        await _pumpUntil(tester, () => store.completedSaves == 1);
        await tester.pumpAndSettle();
        expect(_inDialog(find.text('Update reading · SN 101')), findsOneWidget);

        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'This car changed in the meantime. Close this form and try again.',
          ),
          findsOneWidget,
        );
        expect(_fieldText(tester, 0), '1500');
        expect(store.gates.length, 1);
        expect(store.data.selectedCar!.odometerMiles, 9000);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await _openSettingsTile(tester, 'Your data');
        expect(find.text('Status: Saved'), findsOneWidget);
        expect(find.text('Status: Save failed'), findsNothing);
      },
    );

    testWidgets(
      'fourth car is refused at execution through a queue race, not only by the disabled button',
      (tester) async {
        final store = _GatedStore(
          _appData(<CarData>[
            _car('AAA 111', odometer: 3200),
            _car('BBB 222', odometer: 4100),
          ]),
        );
        await _pumpHome(tester, store);
        await _openPlatePage(tester);

        await tester.enterText(find.byType(TextField), 'ccc 333');
        await tester.pump();
        await tester.tap(find.text('Add'));
        await _pumpUntil(tester, () => store.gates.length == 1);

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.text('Choose a setting'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        await _openPlatePage(tester);
        await tester.enterText(find.byType(TextField), 'ddd 444');
        await tester.pump();
        await tester.tap(find.text('Add'));
        await tester.pump(const Duration(milliseconds: 50));
        expect(store.gates.length, 1);
        expect(_fieldText(tester, 0), 'DDD 444');

        store.gates[0].complete();
        await tester.pumpAndSettle();

        expect(store.completedSaves, 1);
        expect(store.data.cars.map((car) => car.plate).toList(), <String>[
          'AAA 111',
          'BBB 222',
          'CCC 333',
        ]);
        expect(find.text('You can add up to 3 cars'), findsOneWidget);
        expect(_fieldText(tester, 0), 'DDD 444');
      },
    );

    testWidgets(
      'export waits for the pending save queue and captures the latest committed state inside it',
      (tester) async {
        final store = _GatedStore(_single(plate: 'SN 101', odometer: 1234));
        final exports = <({String json, String name})>[];
        await _pumpHome(
          tester,
          store,
          importBackup: () async =>
              jsonEncode(_backupJson(plate: 'SN 101', odometer: 9000)),
          exportBackup: (json, name) async {
            exports.add((json: json, name: name));
            return true;
          },
        );

        await _openSettingsTile(tester, 'Your data');
        await tester.tap(find.text('Restore from backup'));
        await tester.pumpAndSettle();
        await _confirmRestore(tester);
        await _pumpUntil(tester, () => store.gates.length == 1);

        await _openSettingsTile(tester, 'Your data');
        await tester.tap(find.text('Download backup'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(exports, isEmpty);

        store.gates[0].complete();
        await _pumpUntil(tester, () => exports.length == 1);
        await tester.pumpAndSettle();

        final decoded = jsonDecode(exports.single.json) as Map<String, dynamic>;
        expect(decoded['type'], 'backup');
        expect(
          (decoded['cars'] as List).first['odometerMiles'],
          9000,
          reason: 'export snapshot is captured inside the queue after the save',
        );
        expect(exports.single.name, contains('mycar-backup-'));
        expect(store.completedSaves, 1);
      },
    );

    testWidgets(
      'restore from backup during a loading error clears the error and shows the restored data',
      (tester) async {
        final store = _ErrorStore(_single(plate: 'OLD 11', odometer: 1234))
          ..loadError = const FormatException('Unsupported schema version 3');
        await _pumpHome(
          tester,
          store,
          importBackup: () async =>
              jsonEncode(_backupJson(plate: 'NEW 99', odometer: 2500)),
        );

        expect(find.text('Could not load your data'), findsOneWidget);
        expect(find.text('Restore from backup'), findsOneWidget);

        await tester.tap(find.text('Restore from backup'));
        await tester.pumpAndSettle();
        await _confirmRestore(tester);
        await tester.pumpAndSettle();

        expect(find.text('2,500'), findsOneWidget);
        expect(find.text('NEW 99'), findsOneWidget);
        expect(find.text('Could not load your data'), findsNothing);
        expect(store.saveCalls, 1);
        expect(store.data.selectedCar!.plate, 'NEW 99');
      },
    );
  });
}
