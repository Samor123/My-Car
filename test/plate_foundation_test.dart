import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mycar/data.dart';

Map<String, dynamic> _carJson({
  String plate = 'TST 101',
  int odometer = 2400,
  String? updated = '2026-04-10',
  int? oilMileage = 2000,
  int? allowance = 4000,
  int? startMileage = 1800,
  String? mot = '2027-05-01',
  String? permit,
}) => <String, dynamic>{
  'plate': plate,
  'odometerMiles': odometer,
  'odometerUpdated': updated,
  'oil': oilMileage == null
      ? null
      : <String, dynamic>{
          'lastChangeDate': '2026-03-01',
          'mileageAtChange': oilMileage,
        },
  'insurance': allowance == null
      ? null
      : <String, dynamic>{
          'allowanceMiles': allowance,
          'periodStartMileage': startMileage,
          'periodStart': '2026-01-01',
          'periodEnd': '2027-01-01',
        },
  'renewals': <String, dynamic>{'mot': mot, 'permit': permit},
};

Map<String, dynamic> _liveJson({
  String plate = 'TST 101',
  Object? dataRevision = 2,
  Object? selected = 'TST101',
  Object? cars,
}) => <String, dynamic>{
  'schemaVersion': 2,
  'type': 'live',
  'selected': selected,
  'dataRevision': dataRevision,
  'cars': cars ?? <dynamic>[_carJson(plate: plate)],
};

void expectFormat(void Function() fn, [String? reason]) {
  expect(fn, throwsFormatException, reason: reason);
}

void main() {
  group('plate identity and format', () {
    test('lowercase forms with and without space share one identity', () {
      final plain = PlateNumber.checkInput('ab12');
      final spaced = PlateNumber.checkInput('ab 12');
      expect(plain.isValid, isTrue);
      expect(plain.display, 'AB12');
      expect(plain.canonical, 'AB12');
      expect(spaced.isValid, isTrue);
      expect(spaced.display, 'AB 12');
      expect(spaced.canonical, 'AB12');
      expect(spaced.canonical, plain.canonical);
    });

    test(
      'digits-only and letters-only accepted; canonical 2-7, display max 8',
      () {
        for (final raw in <String>[
          '12',
          'AB',
          'AB12',
          'ABCDEFG',
          '1234567',
          'AB CDEFG',
        ]) {
          expect(PlateNumber.checkInput(raw).isValid, isTrue, reason: raw);
        }
        expect(PlateNumber.checkInput('A').issue, PlateIssue.length);
        expect(PlateNumber.checkInput('ABCDEFGH').issue, PlateIssue.length);
        expect(PlateNumber.checkInput('AB CDEFGH').issue, PlateIssue.length);
        expect(PlateNumber.checkInput('').issue, PlateIssue.empty);
        expect(
          PlateNumber.checkInput('   ').issue,
          PlateIssue.disallowedCharacters,
        );
      },
    );

    test('trimming at save and temporary trailing space while editing', () {
      expect(PlateNumber.normalize('  ab 12  '), 'AB 12');
      expect(PlateNumber.normalize(' ab12 '), 'AB12');

      final editing = PlateNumber.checkInput('ab12 ', allowTrailingSpace: true);
      expect(editing.isValid, isTrue);
      expect(editing.display, 'AB12');
      expect(editing.canonical, 'AB12');

      expect(
        PlateNumber.checkInput('AB12 ').issue,
        PlateIssue.disallowedCharacters,
      );
      expect(
        PlateNumber.checkInput('  ab 12  ', allowTrailingSpace: true).isValid,
        isTrue,
      );
      expect(PlateNumber.normalize('AB12 '), 'AB12');
    });

    test('rejects more than one space and misplaced spaces', () {
      for (final raw in <String>[
        'AB  12',
        'A B12',
        'AB1 2',
        ' AB12',
        'AB12 ',
      ]) {
        expect(
          PlateNumber.checkInput(raw).issue,
          PlateIssue.disallowedCharacters,
          reason: raw,
        );
      }
    });

    test('rejects disallowed characters without silent conversion', () {
      final rawValues = <String>[
        'AB-12',
        'AB_12',
        'AB.12',
        'AB/12',
        'AB12!',
        'AB\u200E12',
        'AB\u00A012',
        'ＡＢ１２',
        'AB١٢',
        'AB\t12',
        'AB\n12',
        'AB\u000012',
        'AB\u007f12',
        'ABÉ',
      ];
      for (final raw in rawValues) {
        expect(
          PlateNumber.checkInput(raw).issue,
          PlateIssue.disallowedCharacters,
          reason: raw.codeUnits.toString(),
        );
        expectFormat(
          () => PlateNumber.normalize(raw),
          raw.codeUnits.toString(),
        );
      }
      expectFormat(() => PlateNumber.normalize(123));
      expectFormat(() => PlateNumber.normalize(null));
      expectFormat(() => PlateNumber.normalize(<String>['AB12']));
    });
  });

  group('AppData model invariants and revision rules', () {
    test('empty root shape is schema version 2 live with no cars', () {
      expect(AppData.empty().toJson(), <String, dynamic>{
        'schemaVersion': 2,
        'type': 'live',
        'selected': null,
        'dataRevision': 0,
        'cars': <dynamic>[],
      });
    });

    test('adding cars preserves order, selects only the first, and increments revision', () {
      var data = AppData.empty();
      data = data.addCar('  ab 12  ');
      expect(data.selected, 'AB12');
      expect(data.dataRevision, 1);
      expect(data.cars.single.plate, 'AB 12');
      expect(data.cars.single.odometerMiles, 0);
      expect(data.cars.single.oil, isNull);

      data = data.addCar('xy987');
      expect(data.selected, 'AB12');
      expect(data.dataRevision, 2);
      expect(data.cars.map((c) => c.plate).toList(), <String>[
        'AB 12',
        'XY987',
      ]);

      data = data.addCar('CD 34');
      expect(data.selected, 'AB12');
      expect(data.dataRevision, 3);
      expect(data.cars.length, 3);

      expect(() => data.addCar('EF 56'), throwsFormatException);
      expect(data.cars.length, 3);
    });

    test('canonical duplicates are refused without losing a car', () {
      final data = AppData.empty().addCar('AB 12');
      for (final candidate in <String>['AB12', 'ab 12', 'ab12']) {
        expect(data.validateNewPlate(candidate), PlateIssue.duplicate);
        expect(() => data.addCar(candidate), throwsFormatException);
      }
      expect(
        data.validateNewPlate(' AB 12 ', allowTrailingSpace: true),
        PlateIssue.duplicate,
      );
      expect(() => data.addCar('  ab 12  '), throwsFormatException);
      expect(data.cars.length, 1);
      expect(data.cars.single.plate, 'AB 12');
    });

    test(
      'validateNewPlate reports empty, disallowed, length and max-cars reasons',
      () {
        final empty = AppData.empty();
        expect(empty.validateNewPlate(''), PlateIssue.empty);
        expect(
          empty.validateNewPlate('AB-12'),
          PlateIssue.disallowedCharacters,
        );
        expect(empty.validateNewPlate('A'), PlateIssue.length);

        final full = AppData.empty()
            .addCar('AA 11')
            .addCar('BB 22')
            .addCar('CC 33');
        expect(full.validateNewPlate('DD 44'), PlateIssue.maxCarsReached);
        expect(full.validateNewPlate('aa11'), PlateIssue.duplicate);
        expect(
          full.validateNewPlate('DD 44 ', allowTrailingSpace: true),
          PlateIssue.maxCarsReached,
        );
      },
    );

    test('figure edits increment revision only on actual change', () {
      final base = AppData.empty()
          .addCar('AB 12')
          .updateCar(
            'AB12',
            (car) => car.copyWith(
              odometerMiles: 2400,
              odometerUpdated: DateTime(2026, 4, 10),
              oil: OilData(
                lastChangeDate: DateTime(2026, 3, 1),
                mileageAtChange: 2000,
              ),
            ),
          );
      expect(base.dataRevision, 2);
      final car = base.selectedCar!;
      expect(car.oil!.mileageAtChange, 2000);

      final same = base.updateCar(
        'AB12',
        (c) => c.copyWith(odometerMiles: 2400),
      );
      expect(same.dataRevision, 2);
      expect(same.toJson(), base.toJson());

      final changed = base.updateCar(
        'AB12',
        (c) => c.copyWith(odometerMiles: 2500),
      );
      expect(changed.dataRevision, 3);
      expect(changed.selectedCar!.odometerMiles, 2500);

      expect(
        () => base.updateCar('AB12', (c) => c.copyWith(odometerMiles: 1000)),
        throwsFormatException,
      );
      expect(
        () => base.updateCar('AB12', (c) => c.copyWith(plate: 'ZZ 99')),
        throwsFormatException,
      );
      expect(
        () => base.updateCar('ZZ99', (c) => c.copyWith(odometerMiles: 2500)),
        throwsFormatException,
      );
    });

    test('display-only plate correction keeps revision; canonical correction increments', () {
      final spaced = AppData.empty().addCar('AB 12');
      final closed = spaced.correctPlate('AB12', 'AB12');
      expect(closed.selectedCar!.plate, 'AB12');
      expect(closed.dataRevision, spaced.dataRevision);
      expect(closed.selected, 'AB12');

      final withFigures = closed.updateCar(
        'AB12',
        (c) => c.copyWith(
          odometerMiles: 2400,
          odometerUpdated: DateTime(2026, 4, 10),
        ),
      );
      final beforeRevision = withFigures.dataRevision;
      final reopened = withFigures.correctPlate('AB12', 'ab 12');
      expect(reopened.selectedCar!.plate, 'AB 12');
      expect(reopened.dataRevision, beforeRevision);
      expect(reopened.selected, 'AB12');
      expect(reopened.selectedCar!.odometerMiles, 2400);

      final two = reopened.addCar('XY 987');
      final corrected = two.correctPlate('AB12', 'ZZ 999');
      expect(corrected.selected, 'ZZ999');
      expect(corrected.dataRevision, two.dataRevision + 1);
      expect(corrected.cars.map((c) => c.plate).toList(), <String>[
        'ZZ 999',
        'XY 987',
      ]);
      expect(corrected.selectedCar!.odometerMiles, 2400);

      final nonSelected = corrected.correctPlate('XY987', 'QQ 222');
      expect(nonSelected.selected, 'ZZ999');
      expect(nonSelected.dataRevision, corrected.dataRevision + 1);
      expect(nonSelected.cars.map((c) => c.plate).toList(), <String>[
        'ZZ 999',
        'QQ 222',
      ]);

      expect(
        () => corrected.correctPlate('ZZ999', 'xy 987'),
        throwsFormatException,
      );
      expect(() => corrected.correctPlate('ZZ999', 'ZZ999'), returnsNormally);
    });

    test('switching selection keeps revision; delete transitions next, previous, zero', () {
      final three = AppData.empty()
          .addCar('AA 11')
          .addCar('BB 22')
          .addCar('CC 33');
      final revBeforeSwitch = three.dataRevision;
      final selectedB = three.selectCar('BB22');
      expect(selectedB.selected, 'BB22');
      expect(selectedB.dataRevision, revBeforeSwitch);
      expect(three.selectCar('AA11').dataRevision, revBeforeSwitch);
      expect(() => three.selectCar('ZZ99'), throwsFormatException);

      final delFirst = three.deleteCar('AA11');
      expect(delFirst.selected, 'BB22');
      expect(delFirst.cars.map((c) => c.plate).toList(), <String>[
        'BB 22',
        'CC 33',
      ]);
      expect(delFirst.dataRevision, revBeforeSwitch + 1);

      final delNext = delFirst.deleteCar('BB22');
      expect(delNext.selected, 'CC33');
      expect(delNext.cars.single.plate, 'CC 33');

      final delLast = delNext.deleteCar('CC33');
      expect(delLast.cars, isEmpty);
      expect(delLast.selected, isNull);
      expect(delLast.dataRevision, delNext.dataRevision + 1);
      expect(delLast.toJson()['cars'], isEmpty);

      final selectLast = three.selectCar('CC33');
      final delSelectedLast = selectLast.deleteCar('CC33');
      expect(delSelectedLast.selected, 'BB22');
      expect(delSelectedLast.cars.map((c) => c.plate).toList(), <String>[
        'AA 11',
        'BB 22',
      ]);

      final delNonSelected = three.deleteCar('CC33');
      expect(delNonSelected.selected, 'AA11');
      expect(delNonSelected.cars.length, 2);
    });

    test('dataRevision upper limit is enforced in model and files', () {
      final maxed = AppData(
        cars: <CarData>[CarData.blank('AB 12')],
        selected: 'AB12',
        dataRevision: maxDataRevision,
      );
      maxed.validateInvariants();
      expect(() => maxed.addCar('XY 987'), throwsFormatException);
      expect(
        () => maxed.updateCar('AB12', (c) => c.copyWith(odometerMiles: 5)),
        throwsFormatException,
      );
      expect(() => maxed.deleteCar('AB12'), throwsFormatException);
      expect(maxed.selectCar('AB12'), same(maxed));

      expect(
        () =>
            AppData.fromLiveJson(_liveJson(dataRevision: maxDataRevision + 1)),
        throwsFormatException,
      );
      expect(
        AppData.fromLiveJson(_liveJson(dataRevision: maxDataRevision))
            .dataRevision,
        maxDataRevision,
      );
    });
  });

  group('strict reader for live data', () {
    test(
      'unknown and missing fields are refused at root, car and nested objects',
      () {
        final rootWithExtra = _liveJson()..['extra'] = 1;
        expect(
          () => AppData.fromLiveJson(rootWithExtra),
          throwsFormatException,
        );
        final rootMissing = _liveJson()..remove('type');
        expect(() => AppData.fromLiveJson(rootMissing), throwsFormatException);

        final carWithExtra = _liveJson();
        (carWithExtra['cars'] as List).first['extra'] = 1;
        expect(() => AppData.fromLiveJson(carWithExtra), throwsFormatException);

        final carMissing = _liveJson();
        ((carMissing['cars'] as List).first as Map).remove('renewals');
        expect(() => AppData.fromLiveJson(carMissing), throwsFormatException);

        final oilExtra = _liveJson();
        (((oilExtra['cars'] as List).first as Map)['oil'] as Map)['extra'] = 1;
        expect(() => AppData.fromLiveJson(oilExtra), throwsFormatException);

        final insuranceMissing = _liveJson();
        ((insuranceMissing['cars'] as List).first['insurance'] as Map).remove(
          'periodEnd',
        );
        expect(
          () => AppData.fromLiveJson(insuranceMissing),
          throwsFormatException,
        );

        final renewalsMissing = _liveJson();
        ((renewalsMissing['cars'] as List).first['renewals'] as Map).remove(
          'permit',
        );
        expect(
          () => AppData.fromLiveJson(renewalsMissing),
          throwsFormatException,
        );

        final renewalsNull = _liveJson();
        (renewalsNull['cars'] as List).first['renewals'] = null;
        expect(() => AppData.fromLiveJson(renewalsNull), throwsFormatException);
      },
    );

    test('numbers must be JSON integers, not text, booleans or doubles', () {
      for (final bad in <Object?>['1200', 1200.0, true, null]) {
        final json = _liveJson();
        (json['cars'] as List).first['odometerMiles'] = bad;
        expect(
          () => AppData.fromLiveJson(json),
          throwsFormatException,
          reason: '$bad',
        );
      }
      for (final bad in <Object?>['4000', 4000.0, false]) {
        final json = _liveJson();
        ((json['cars'] as List).first['insurance'] as Map)['allowanceMiles'] =
            bad;
        expect(
          () => AppData.fromLiveJson(json),
          throwsFormatException,
          reason: '$bad',
        );
      }
      final revisionText = _liveJson(dataRevision: '2');
      expect(() => AppData.fromLiveJson(revisionText), throwsFormatException);
      final schemaText = _liveJson()..['schemaVersion'] = '2';
      expect(() => AppData.fromLiveJson(schemaText), throwsFormatException);
    });

    test('type is enforced and backup is not accepted as live', () {
      expect(
        () => AppData.fromLiveJson(_liveJson()..['type'] = 'backup'),
        throwsFormatException,
      );
      final backup = BackupData(
        data: AppData.empty().addCar('AB 12'),
        exportedAt: '2026-04-10T10:00:00.000Z',
      );
      expect(
        () => AppData.fromLiveJson(backup.toJson()),
        throwsFormatException,
      );
      expect(() => BackupData.fromJson(_liveJson()), throwsFormatException);
    });

    test('schema version distinguishes old and future formats', () {
      expect(
        () => AppData.fromLiveJson(_liveJson()..['schemaVersion'] = 1),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'Unsupported schema version 1',
          ),
        ),
      );
      expect(
        () => AppData.fromLiveJson(_liveJson()..['schemaVersion'] = 3),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'Unsupported schema version 3',
          ),
        ),
      );
    });

    test('invariants: count, duplicates, lawful plates, selection, bounds, cross-field', () {
      expect(
        () => AppData.fromLiveJson(
          _liveJson(
            cars: <dynamic>[
              _carJson(plate: 'AA 11'),
              _carJson(plate: 'BB 22'),
              _carJson(plate: 'CC 33'),
              _carJson(plate: 'DD 44'),
            ],
          ),
        ),
        throwsFormatException,
      );
      expect(
        () => AppData.fromLiveJson(
          _liveJson(
            cars: <dynamic>[
              _carJson(plate: 'AB 12'),
              _carJson(plate: 'AB12'),
            ],
          ),
        ),
        throwsFormatException,
      );
      expect(
        () =>
            AppData.fromLiveJson(_liveJson(plate: 'AB-12', selected: 'AB-12')),
        throwsFormatException,
      );
      expect(
        () => AppData.fromLiveJson(_liveJson(selected: null)),
        throwsFormatException,
      );
      expect(
        () => AppData.fromLiveJson(_liveJson(selected: 'ZZ99')),
        throwsFormatException,
      );
      expect(
        () => AppData.fromLiveJson(_liveJson(selected: 'TST 101')),
        throwsFormatException,
      );
      expect(
        () => AppData.fromLiveJson(_liveJson(selected: 'tst101')),
        throwsFormatException,
      );
      expect(
        () => AppData.fromLiveJson(
          _liveJson(selected: 'TST101', cars: <dynamic>[]),
        ),
        throwsFormatException,
      );
      expect(
        () => AppData.fromLiveJson(
          _liveJson(
            cars: <dynamic>[
              _carJson(odometer: 100, oilMileage: 200, allowance: null),
            ],
            selected: 'TST101',
          ),
        ),
        throwsFormatException,
      );
      expect(
        () => AppData.fromLiveJson(
          _liveJson(
            cars: <dynamic>[
              _carJson(
                odometer: 100,
                oilMileage: null,
                allowance: 4000,
                startMileage: 200,
              ),
            ],
            selected: 'TST101',
          ),
        ),
        throwsFormatException,
      );
      expect(
        () => AppData.fromLiveJson(
          _liveJson(
            cars: <dynamic>[_carJson(allowance: 0)],
            selected: 'TST101',
          ),
        ),
        throwsFormatException,
      );
      expect(
        () => AppData.fromLiveJson(
          _liveJson(
            cars: <dynamic>[_carJson(odometer: maxMiles + 1)],
            selected: 'TST101',
          ),
        ),
        throwsFormatException,
      );
      final badDates = _carJson();
      (badDates['insurance'] as Map)['periodEnd'] = '2026-01-01';
      expect(
        () => AppData.fromLiveJson(_liveJson(cars: <dynamic>[badDates])),
        throwsFormatException,
      );
      final negativeRevision = _liveJson(dataRevision: -1);
      expect(
        () => AppData.fromLiveJson(negativeRevision),
        throwsFormatException,
      );
    });

    test(
      'valid live data round-trips with canonical uppercase trimmed plates',
      () {
        final json = _liveJson(
          plate: '  ab 12  ',
          selected: 'AB12',
          dataRevision: 7,
        );
        final parsed = AppData.fromLiveJson(json);
        expect(parsed.cars.single.plate, 'AB 12');
        expect(parsed.selected, 'AB12');
        expect(parsed.dataRevision, 7);
        expect(AppData.fromLiveJson(parsed.toJson()).toJson(), parsed.toJson());
      },
    );
  });

  group('DataStore validation, canonical write, boot classification', () {
    late Directory dir;
    late DataStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('mycar_plate_foundation_');
      store = DataStore(dir);
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    File dataFile() => File('${dir.path}/data.json');

    List<String> folderNames() =>
        dir
            .listSync()
            .map((e) => e.path.split(Platform.pathSeparator).last)
            .toList()
          ..sort();

    test(
      'rejects invalid data before writing and canonicalizes untrimmed input',
      () async {
        final invalid = AppData(
          cars: <CarData>[
            CarData.fromJson(_carJson()).copyWith(plate: 'AB-12'),
          ],
          selected: 'AB-12',
          dataRevision: 1,
        );
        await expectLater(store.save(invalid), throwsFormatException);
        expect(await dataFile().exists(), isFalse);

        final untrimmed = AppData(
          cars: <CarData>[
            CarData.fromJson(_carJson(plate: 'TST 101'))
                .copyWith(plate: '  ab 12  '),
          ],
          selected: 'AB12',
          dataRevision: 3,
        );
        await store.save(untrimmed);
        final disk =
            jsonDecode(await dataFile().readAsString()) as Map<String, dynamic>;
        expect(disk['schemaVersion'], 2);
        expect(disk['type'], 'live');
        expect(disk['selected'], 'AB12');
        expect((disk['cars'] as List).first['plate'], 'AB 12');
        expect((await store.load()).cars.single.plate, 'AB 12');
      },
    );

    test('absent file is forced zero; valid v2 loads', () async {
      final empty = await store.load();
      expect(empty.toJson(), AppData.empty().toJson());
      expect(await dataFile().exists(), isFalse);

      final valid = AppData.empty().addCar('AB 12').addCar('XY 987');
      await dataFile().writeAsString(jsonEncode(valid.toJson()));
      final loaded = await store.load();
      expect(loaded.toJson(), valid.toJson());
    });

    test(
      'old schema 1 file forces zero and stays untouched until first save',
      () async {
        const oldRaw =
            '{"schemaVersion":1,"exportedAt":null,"plateNumber":"OLD 1",'
            '"odometerMiles":9999,"odometerUpdated":"2020-01-01","oil":null,'
            '"insurance":null,"renewals":{"mot":null,"permit":null}}';
        await dataFile().writeAsString(oldRaw);

        final loaded = await store.load();
        expect(loaded.toJson(), AppData.empty().toJson());
        expect(await dataFile().readAsString(), oldRaw);

        final next = AppData.empty().addCar('AB 12');
        await store.save(next);
        expect((await store.load()).toJson(), next.toJson());
        final names = folderNames();
        expect(names.length, 2);
        expect(names, contains('data.json'));
        final archiveName = names.firstWhere((n) => n != 'data.json');
        expect(archiveName, startsWith('data.archive-'));
        expect(archiveName, endsWith('.json'));
        expect(archiveName, isNot('data.prev.json'));
        expect(await File('${dir.path}/$archiveName').readAsString(), oldRaw);
        expect(jsonDecode(await dataFile().readAsString()), next.toJson());

        // Subsequent saves over a valid live file do not archive again; the
        // next data-changing save rotates the first v2 file to previous
        // generation, never the old schema 1 file.
        final updated = next.updateCar(
          'AB12',
          (c) => c.copyWith(odometerMiles: 5),
        );
        await store.save(updated);
        final afterNames = folderNames();
        expect(afterNames.length, 3);
        expect(
          afterNames.where((n) => n.startsWith('data.archive-')).length,
          1,
        );
        expect(afterNames, contains('data.prev.json'));
        expect(afterNames, contains('data.json'));
        expect(
          jsonDecode(await File('${dir.path}/data.prev.json').readAsString()),
          next.toJson(),
        );
        expect(jsonDecode(await dataFile().readAsString()), updated.toJson());
        expect(await File('${dir.path}/$archiveName').readAsString(), oldRaw);
      },
    );

    test('old schema 1 file is never read as figures', () async {
      const oldRaw =
          '{"schemaVersion":1,"exportedAt":null,"plateNumber":"OLD 1",'
          '"odometerMiles":9999,"odometerUpdated":"2020-01-01","oil":null,'
          '"insurance":null,"renewals":{"mot":null,"permit":null}}';
      await dataFile().writeAsString(oldRaw);
      final loaded = await store.load();
      expect(loaded.cars, isEmpty);
      expect(loaded.selected, isNull);
      expect(loaded.dataRevision, 0);
    });

    test('future version is an explicit load error and file stays untouched', () async {
      const raw =
          '{"schemaVersion":3,"type":"live","selected":null,"dataRevision":0,"cars":[]}';
      await dataFile().writeAsString(raw);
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
      expect(await dataFile().readAsString(), raw);
    });

    test('unclassifiable files are load errors and stay untouched', () async {
      final cases = <String>[
        '{not json',
        '[]',
        '{"type":"live","selected":null,"dataRevision":0,"cars":[]}',
        '{"schemaVersion":"2","type":"live","selected":null,"dataRevision":0,"cars":[]}',
        '{"schemaVersion":0,"type":"live","selected":null,"dataRevision":0,"cars":[]}',
        '{"schemaVersion":2,"type":"backup","selected":null,"dataRevision":0,"cars":[]}',
        '{"schemaVersion":2,"type":"live","selected":null,"cars":[]}',
      ];
      for (final raw in cases) {
        await dataFile().writeAsString(raw);
        await expectLater(store.load(), throwsFormatException, reason: raw);
        expect(await dataFile().readAsString(), raw, reason: raw);
      }
    });

    test(
      'corrupt UTF-8 is refused and bytes are never silently replaced',
      () async {
        final bytes = <int>[0x7b, 0xff, 0xfe, 0x7d];
        await dataFile().writeAsBytes(bytes);
        await expectLater(store.load(), throwsA(isA<FileSystemException>()));
        expect(await dataFile().readAsBytes(), bytes);
      },
    );

    test(
      'invalid orphan temp is a load error; old-format orphan is not promoted',
      () async {
        final oldTmp = File('${dir.path}/data.json.tmp');
        const oldRaw = '{"schemaVersion":1,"odometerMiles":5}';
        await oldTmp.writeAsString(oldRaw);
        await expectLater(store.load(), throwsFormatException);
        expect(await dataFile().exists(), isFalse);
        expect(await oldTmp.readAsString(), oldRaw);
      },
    );
  });

  group('backup model and round-trip', () {
    test('backup root has backup type and exportedAt without dataRevision and round-trips', () {
      final app = AppData.empty()
          .addCar('  ab 12  ')
          .addCar('XY 987')
          .updateCar(
            'AB12',
            (c) => c.copyWith(
              odometerMiles: 2400,
              odometerUpdated: DateTime(2026, 4, 10),
            ),
          )
          .selectCar('XY987');
      final backup = BackupData(
        data: app,
        exportedAt: '2026-04-10T10:00:00.000Z',
      );
      final json = backup.toJson();
      expect(json.keys.toSet(), <String>{
        'schemaVersion',
        'type',
        'exportedAt',
        'selected',
        'cars',
      });
      expect(json['schemaVersion'], 2);
      expect(json['type'], 'backup');
      expect(json['exportedAt'], '2026-04-10T10:00:00.000Z');
      expect(json['selected'], 'XY987');
      expect(json.containsKey('dataRevision'), isFalse);

      final decoded = BackupData.fromJson(jsonDecode(jsonEncode(json)));
      expect(decoded.exportedAt, '2026-04-10T10:00:00.000Z');
      expect(decoded.data.selected, app.selected);
      expect(decoded.data.dataRevision, 0);
      expect(
        decoded.data.cars.map((c) => c.toJson()).toList(),
        app.cars.map((c) => c.toJson()).toList(),
      );

      final restored = app.restoreFromBackup(decoded);
      expect(restored.dataRevision, app.dataRevision + 1);
      expect(restored.toJson()['type'], 'live');
      expect(restored.toJson().containsKey('exportedAt'), isFalse);
      expect(restored.cars.map((c) => c.plate).toList(), <String>[
        'AB 12',
        'XY 987',
      ]);
      expect(restored.selected, 'XY987');
    });

    test('backup rejects wrong type, bad exportedAt, old/future schema and invalid cars', () {
      final backup = BackupData(
        data: AppData.empty().addCar('AB 12'),
        exportedAt: '2026-04-10T10:00:00.000Z',
      ).toJson();

      expect(
        () => BackupData.fromJson(backup..['type'] = 'live'),
        throwsFormatException,
      );
      expect(
        () => BackupData.fromJson(
          backup
            ..['type'] = 'backup'
            ..remove('exportedAt'),
        ),
        throwsFormatException,
      );
      expect(
        () => BackupData.fromJson(backup..['exportedAt'] = 5),
        throwsFormatException,
      );
      expect(
        () => BackupData.fromJson(backup..['exportedAt'] = 'not-a-date'),
        throwsFormatException,
      );
      expect(
        () => BackupData.fromJson(backup..['schemaVersion'] = 1),
        throwsFormatException,
      );
      expect(
        () => BackupData.fromJson(backup..['schemaVersion'] = 3),
        throwsFormatException,
      );
      expect(
        () => BackupData.fromJson(backup..['extra'] = 1),
        throwsFormatException,
      );

      final duplicate = backup
        ..['cars'] = <dynamic>[
          _carJson(plate: 'AB 12'),
          _carJson(plate: 'AB12'),
        ];
      duplicate['selected'] = 'AB12';
      expect(() => BackupData.fromJson(duplicate), throwsFormatException);

      final partial = backup
        ..['cars'] = <dynamic>[
          _carJson(plate: 'AB 12'),
          _carJson(plate: 'CD 34', odometer: 10, oilMileage: 20),
        ];
      partial['selected'] = 'AB12';
      expect(() => BackupData.fromJson(partial), throwsFormatException);
    });

    test('zero-car backup is valid and restores forced zero', () {
      final backup = BackupData(
        data: AppData.empty(),
        exportedAt: '2026-04-10T10:00:00.000Z',
      );
      final parsed = BackupData.fromJson(
        jsonDecode(jsonEncode(backup.toJson())),
      );
      final current = AppData.empty().addCar('AB 12');
      final restored = current.restoreFromBackup(parsed);
      expect(restored.cars, isEmpty);
      expect(restored.selected, isNull);
      expect(restored.dataRevision, current.dataRevision + 1);
    });
  });
}
