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

  CarData validData() => CarData(
        schemaVersion: CarData.knownSchemaVersion,
        exportedAt: '2026-02-01',
        odometerMiles: 1200,
        odometerUpdated: DateTime(2026, 2, 1),
        oil: OilData(
          lastChangeDate: DateTime(2026, 1, 10),
          mileageAtChange: 1000,
        ),
        insurance: InsuranceData(
          allowanceMiles: 6000,
          periodStartMileage: 900,
          periodStart: DateTime(2026, 1, 1),
          periodEnd: DateTime(2027, 1, 1),
        ),
        motRenewal: DateTime(2027, 1, 1),
        permitRenewal: null,
      );

  group('load distinguishes missing file from failures', () {
    test('missing file returns the normal empty state', () async {
      final loaded = await store.load();
      expect(loaded.toJson(), CarData.empty().toJson());
      expect(await dataFile().exists(), isFalse);
    });

    test('corrupt JSON is a load error, not empty state', () async {
      await dataFile().writeAsString('{not valid json');
      await expectLater(store.load(), throwsFormatException);
    });

    test('unsupported schema is a load error, not empty state', () async {
      await dataFile().writeAsString(
        jsonEncode(<String, dynamic>{
          'schemaVersion': CarData.knownSchemaVersion + 1,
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

    test('invalid orphan temp is reported and neither file is deleted', () async {
      const raw = '{not valid json';
      await tmpFile().writeAsString(raw);

      await expectLater(store.load(), throwsFormatException);

      expect(await dataFile().exists(), isFalse);
      expect(await tmpFile().exists(), isTrue);
      expect(await tmpFile().readAsString(), raw);
    });

    test('existing main file wins and orphan temp is left untouched', () async {
      final main = validData();
      final temp = validData().copyWith(odometerMiles: 1400);
      await dataFile().writeAsString(jsonEncode(main.toJson()));
      await tmpFile().writeAsString(jsonEncode(temp.toJson()));

      final loaded = await store.load();

      expect(loaded.toJson(), main.toJson());
      expect(await tmpFile().exists(), isTrue);
      expect(await tmpFile().readAsString(), jsonEncode(temp.toJson()));
    });
  });

  test('saved file always round-trips', () async {
    final data = validData();
    await store.save(data);

    final loaded = await store.load();
    expect(loaded.toJson(), data.toJson());
    expect(jsonDecode(await dataFile().readAsString()), data.toJson());
  });

  test('zero-odometer insurance over-reading is rejected', () async {
    final data = CarData(
      schemaVersion: CarData.knownSchemaVersion,
      exportedAt: null,
      odometerMiles: 0,
      odometerUpdated: null,
      oil: null,
      insurance: InsuranceData(
        allowanceMiles: 6000,
        periodStartMileage: 1,
        periodStart: DateTime(2026, 1, 1),
        periodEnd: DateTime(2027, 1, 1),
      ),
      motRenewal: null,
      permitRenewal: null,
    );

    await expectLater(store.save(data), throwsFormatException);
    expect(await dataFile().exists(), isFalse);
  });

  group('model-invariant violations are rejected before writing', () {
    final cases = <String, CarData>{
      'odometer below oil-change reading': validData().copyWith(
        odometerMiles: 999,
      ),
      'odometer below insurance start reading': validData().copyWith(
        odometerMiles: 800,
        clearOil: true,
      ),
      'insurance allowance zero': validData().copyWith(
        insurance: InsuranceData(
          allowanceMiles: 0,
          periodStartMileage: 900,
          periodStart: DateTime(2026, 1, 1),
          periodEnd: DateTime(2027, 1, 1),
        ),
      ),
      'insurance allowance negative': validData().copyWith(
        insurance: InsuranceData(
          allowanceMiles: -500,
          periodStartMileage: 900,
          periodStart: DateTime(2026, 1, 1),
          periodEnd: DateTime(2027, 1, 1),
        ),
      ),
      'insurance end same day as start': validData().copyWith(
        insurance: InsuranceData(
          allowanceMiles: 6000,
          periodStartMileage: 900,
          periodStart: DateTime(2026, 1, 1),
          periodEnd: DateTime(2026, 1, 1),
        ),
      ),
      'insurance end before start': validData().copyWith(
        insurance: InsuranceData(
          allowanceMiles: 6000,
          periodStartMileage: 900,
          periodStart: DateTime(2026, 1, 1),
          periodEnd: DateTime(2025, 12, 31),
        ),
      ),
      'negative odometer': validData().copyWith(
        odometerMiles: -1,
        clearOil: true,
        clearInsurance: true,
      ),
      'unsupported schema version': validData().copyWith(schemaVersion: 2),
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
      store.save(good.copyWith(odometerMiles: 100)),
      throwsFormatException,
    );

    expect(await dataFile().readAsString(), before);
    expect((await store.load()).toJson(), good.toJson());
    expect(await File('${dir.path}/data.json.tmp').exists(), isFalse);
  });

  test('overlapping saves are serialized and final file has the last update',
      () async {
    final updates = List<CarData>.generate(
      8,
      (i) => validData().copyWith(odometerMiles: 1300 + i),
    );
    await Future.wait(updates.map(store.save));

    expect((await store.load()).toJson(), updates.last.toJson());
    final names = await dir
        .list()
        .map((e) => e.path.split(Platform.pathSeparator).last)
        .toList();
    expect(names, <String>['data.json']);
  });

  test('separate stores writing the same folder leave one valid file and no temp files',
      () async {
    final other = DataStore(dir);
    final a = validData().copyWith(odometerMiles: 1300);
    final b = validData().copyWith(odometerMiles: 1400);

    await Future.wait(<Future<void>>[store.save(a), other.save(b)]);

    final loaded = await store.load();
    expect(
      loaded.toJson(),
      anyOf(equals(a.toJson()), equals(b.toJson())),
    );
    final names = await dir
        .list()
        .map((e) => e.path.split(Platform.pathSeparator).last)
        .toList();
    expect(names, <String>['data.json']);
  });

  test('failed write leaves previous data intact and removes its temp file',
      () async {
    final good = validData();
    await store.save(good);
    final before = await dataFile().readAsString();

    if (Platform.isWindows) {
      final result = await Process.run('attrib', <String>['+R', dataFile().path]);
      expect(result.exitCode, 0, reason: '${result.stderr}');
    } else {
      final result = await Process.run('chmod', <String>['555', dir.path]);
      expect(result.exitCode, 0, reason: '${result.stderr}');
    }

    try {
      await expectLater(
        store.save(good.copyWith(odometerMiles: 1500)),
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
  });
}
