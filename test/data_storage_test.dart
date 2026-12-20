import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mycar/data.dart';

void main() {
  late Directory dir;
  late DataStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('mycar_test_');
    store = DataStore(dir);
  });

  tearDown(() async {
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  });

  File dataFile() => File('${dir.path}/data.json');

  Map<String, dynamic> carJson({
    String plate = 'TST 101',
    int odometer = 1200,
    String? updated = '2026-02-01',
    int? oilMileage = 1000,
    String oilDate = '2026-01-10',
    int? allowance = 6400,
    int? startMileage = 900,
    String startDate = '2026-01-01',
    String endDate = '2027-01-01',
    String? mot = '2027-01-01',
    String? permit,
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

  AppData validData() =>
      AppData.single(CarData.fromJson(carJson()), dataRevision: 1);

  AppData withCar(AppData base, CarData car) => AppData(
    cars: <CarData>[car],
    selected: car.canonicalPlate,
    dataRevision: base.dataRevision,
  );

  group('load distinguishes missing file from failures', () {
    test('missing file returns the normal empty state', () async {
      final loaded = await store.load();
      expect(loaded.toJson(), AppData.empty().toJson());
      expect(await dataFile().exists(), isFalse);
    });

    test('corrupt JSON is a load error, not empty state', () async {
      await dataFile().writeAsString('{not valid json');
      await expectLater(store.load(), throwsFormatException);
    });

    test('unsupported schema is a load error, not empty state', () async {
      await dataFile().writeAsString(
        jsonEncode(<String, dynamic>{
          'schemaVersion': AppData.knownSchemaVersion + 1,
          'odometerMiles': 1200,
        }),
      );
      await expectLater(store.load(), throwsFormatException);
    });

    test('IO read failure is a load error, not empty state', () async {
      await dataFile().writeAsBytes(<int>[0xff, 0xfe, 0xfd]);
      await expectLater(store.load(), throwsA(isA<FileSystemException>()));
    });

    test('failed load leaves the file untouched', () async {
      await dataFile().writeAsString('{bad json');
      await expectLater(store.load(), throwsFormatException);
      expect(await dataFile().readAsString(), '{bad json');
    });
  });

  group('orphan temp recovery on startup', () {
    File tmpFile() => File('${dir.path}/data.json.tmp');

    test('valid orphan data.json.tmp is recovered and loaded', () async {
      final data = validData();
      await tmpFile().writeAsString(jsonEncode(data.toJson()));

      final loaded = await store.load();

      expect(loaded.toJson(), data.toJson());
      expect(await dataFile().exists(), isTrue);
      expect(jsonDecode(await dataFile().readAsString()), data.toJson());
      expect(await tmpFile().exists(), isFalse);
      expect((await store.load()).toJson(), data.toJson());
    });

    test('valid unique orphan temp file is recovered and loaded', () async {
      final data = validData();
      final orphan = File('${dir.path}/data.json.tmp.1234.5678.0');
      await orphan.writeAsString(jsonEncode(data.toJson()));

      final loaded = await store.load();

      expect(loaded.toJson(), data.toJson());
      expect(jsonDecode(await dataFile().readAsString()), data.toJson());
      expect(await orphan.exists(), isFalse);
    });

    test(
      'invalid orphan temp is reported and neither file is deleted',
      () async {
        const raw = '{not valid json';
        await tmpFile().writeAsString(raw);

        await expectLater(store.load(), throwsFormatException);

        expect(await dataFile().exists(), isFalse);
        expect(await tmpFile().exists(), isTrue);
        expect(await tmpFile().readAsString(), raw);
      },
    );

    test(
      'existing main file wins and stale temp is cleaned on successful load',
      () async {
        final main = validData();
        final temp = validData().updateCar(
          'TST101',
          (car) => car.copyWith(odometerMiles: 1400),
        );
        await dataFile().writeAsString(jsonEncode(main.toJson()));
        final staleTemp = File('${dir.path}/data.json.tmp');
        await staleTemp.writeAsString(jsonEncode(temp.toJson()));

        final loaded = await store.load();

        expect(loaded.toJson(), main.toJson());
        expect(await staleTemp.exists(), isFalse);
        expect(jsonDecode(await dataFile().readAsString()), main.toJson());
        expect(store.loadNotice, isNull);
      },
    );
  });

  test('saved file always round-trips', () async {
    final data = validData();
    await store.save(data);

    final loaded = await store.load();
    expect(loaded.toJson(), data.toJson());
    expect(jsonDecode(await dataFile().readAsString()), data.toJson());
  });

  test('zero-odometer insurance over-reading is rejected', () async {
    final data = AppData(
      cars: <CarData>[
        CarData(
          plate: 'TST 101',
          odometerMiles: 0,
          odometerUpdated: null,
          oil: null,
          insurance: InsuranceData(
            allowanceMiles: 6400,
            periodStartMileage: 1,
            periodStart: DateTime(2026, 1, 1),
            periodEnd: DateTime(2027, 1, 1),
          ),
          motRenewal: null,
          permitRenewal: null,
        ),
      ],
      selected: 'TST101',
      dataRevision: 1,
    );

    await expectLater(store.save(data), throwsFormatException);
    expect(await dataFile().exists(), isFalse);
  });

  group('model-invariant violations are rejected before writing', () {
    CarData car() => CarData.fromJson(carJson());
    final tooMany = AppData(
      cars: <CarData>[
        CarData.blank('AA11'),
        CarData.blank('BB22'),
        CarData.blank('CC33'),
        CarData.blank('DD44'),
      ],
      selected: 'AA11',
      dataRevision: 4,
    );
    final duplicate = AppData(
      cars: <CarData>[CarData.blank('AB 12'), CarData.blank('AB12')],
      selected: 'AB12',
      dataRevision: 2,
    );
    final cases = <String, AppData>{
      'odometer below oil-change reading': withCar(
        validData(),
        car().copyWith(odometerMiles: 999),
      ),
      'odometer below insurance start reading': withCar(
        validData(),
        car().copyWith(odometerMiles: 800, clearOil: true),
      ),
      'insurance allowance zero': withCar(
        validData(),
        car().copyWith(
          insurance: InsuranceData(
            allowanceMiles: 0,
            periodStartMileage: 900,
            periodStart: DateTime(2026, 1, 1),
            periodEnd: DateTime(2027, 1, 1),
          ),
        ),
      ),
      'insurance allowance negative': withCar(
        validData(),
        car().copyWith(
          insurance: InsuranceData(
            allowanceMiles: -500,
            periodStartMileage: 900,
            periodStart: DateTime(2026, 1, 1),
            periodEnd: DateTime(2027, 1, 1),
          ),
        ),
      ),
      'insurance end same day as start': withCar(
        validData(),
        car().copyWith(
          insurance: InsuranceData(
            allowanceMiles: 6400,
            periodStartMileage: 900,
            periodStart: DateTime(2026, 1, 1),
            periodEnd: DateTime(2026, 1, 1),
          ),
        ),
      ),
      'insurance end before start': withCar(
        validData(),
        car().copyWith(
          insurance: InsuranceData(
            allowanceMiles: 6400,
            periodStartMileage: 900,
            periodStart: DateTime(2026, 1, 1),
            periodEnd: DateTime(2025, 12, 31),
          ),
        ),
      ),
      'negative odometer': withCar(
        validData(),
        car().copyWith(odometerMiles: -1, clearOil: true, clearInsurance: true),
      ),
      'invalid plate': AppData(
        cars: <CarData>[car().copyWith(plate: 'AB-12')],
        selected: 'AB-12',
        dataRevision: 1,
      ),
      'more than three cars': tooMany,
      'duplicate canonical plates': duplicate,
      'selected not in list': AppData(
        cars: <CarData>[car()],
        selected: 'ZZ99',
        dataRevision: 1,
      ),
      'empty list with selected': AppData(
        cars: const <CarData>[],
        selected: 'TST101',
        dataRevision: 1,
      ),
    };

    for (final entry in cases.entries) {
      test(entry.key, () async {
        await expectLater(store.save(entry.value), throwsFormatException);
        expect(await dataFile().exists(), isFalse);
        expect(await File('${dir.path}/data.json.tmp').exists(), isFalse);
      });
    }
  });

  test('invalid model never overwrites an existing valid file', () async {
    final good = validData();
    await store.save(good);
    final before = await dataFile().readAsString();

    await expectLater(
      store.save(withCar(good, good.selectedCar!.copyWith(odometerMiles: 100))),
      throwsFormatException,
    );

    expect(await dataFile().readAsString(), before);
    expect((await store.load()).toJson(), good.toJson());
    expect(await File('${dir.path}/data.json.tmp').exists(), isFalse);
  });

  test(
    'overlapping saves are serialized and final file has the last update',
    () async {
      final updates = List<AppData>.generate(
        8,
        (i) => validData().updateCar(
          'TST101',
          (c) => c.copyWith(odometerMiles: 1300 + i),
        ),
      );
      await Future.wait(updates.map(store.save));

      expect((await store.load()).toJson(), updates.last.toJson());
      final names = await dir
          .list()
          .map((e) => e.path.split(Platform.pathSeparator).last)
          .toList()
        ..sort();
      expect(names, <String>['data.json', 'data.prev.json']);
      expect(
        jsonDecode(await File('${dir.path}/data.prev.json').readAsString()),
        updates[updates.length - 2].toJson(),
      );
    },
  );

  test('separate stores writing the same folder leave one valid file and no temp files', () async {
    final other = DataStore(dir);
    final a = validData().updateCar(
      'TST101',
      (c) => c.copyWith(odometerMiles: 1300),
    );
    final b = validData().updateCar(
      'TST101',
      (c) => c.copyWith(odometerMiles: 1400),
    );

    await Future.wait(<Future<void>>[store.save(a), other.save(b)]);

    final loaded = await store.load();
    expect(loaded.toJson(), anyOf(equals(a.toJson()), equals(b.toJson())));
    final original = jsonDecode(await dataFile().readAsString());
    final previous = jsonDecode(
      await File('${dir.path}/data.prev.json').readAsString(),
    );
    expect(
      <String>[
        jsonEncode(original),
        jsonEncode(previous),
      ]..sort(),
      <String>[jsonEncode(a.toJson()), jsonEncode(b.toJson())]..sort(),
    );
    final names = await dir
        .list()
        .map((e) => e.path.split(Platform.pathSeparator).last)
        .toList()
      ..sort();
    expect(names, <String>['data.json', 'data.prev.json']);
  });

  test(
    'failed write leaves previous data intact and removes its temp file',
    () async {
      final good = validData();
      await store.save(good);
      final before = await dataFile().readAsString();

      if (Platform.isWindows) {
        final result = await Process.run('attrib', <String>[
          '+R',
          dataFile().path,
        ]);
        expect(result.exitCode, 0, reason: '${result.stderr}');
      } else {
        final result = await Process.run('chmod', <String>['555', dir.path]);
        expect(result.exitCode, 0, reason: '${result.stderr}');
      }

      try {
        await expectLater(
          store.save(
            good.updateCar('TST101', (c) => c.copyWith(odometerMiles: 1500)),
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(await dataFile().readAsString(), before);
        expect((await store.load()).toJson(), good.toJson());
        final names = await dir
            .list()
            .map((e) => e.path.split(Platform.pathSeparator).last)
            .toList();
        expect(names, <String>['data.json']);
      } finally {
        if (Platform.isWindows) {
          await Process.run('attrib', <String>['-R', dataFile().path]);
        } else {
          await Process.run('chmod', <String>['755', dir.path]);
        }
      }
    },
  );
}
