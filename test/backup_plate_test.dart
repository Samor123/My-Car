import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mycar/data.dart';
import 'package:mycar/storage.dart';

Map<String, dynamic> _carJson({
  String plate = 'AA 11',
  int odometer = 2000,
  String? updated = '2026-03-01',
  int? oilMileage = 1500,
  String oilDate = '2026-02-01',
  int? allowance = 5000,
  int? startMileage = 1000,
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

Map<String, dynamic> _backupJson({
  int schemaVersion = 2,
  Object? type = 'backup',
  Object? exportedAt = '2026-03-09T10:00:00.000Z',
  Object? selected = 'AA11',
  List<Map<String, dynamic>>? cars,
}) => <String, dynamic>{
  'schemaVersion': schemaVersion,
  'type': type,
  'exportedAt': exportedAt,
  'selected': selected,
  'cars': cars ?? <Map<String, dynamic>>[_carJson()],
};

void _expectMessage(void Function() fn, String message) {
  expect(
    fn,
    throwsA(
      isA<FormatException>().having((e) => e.message, 'message', message),
    ),
  );
}

void main() {
  group('strict backup reader', () {
    test('old-version backup gets the explicit old-format refusal', () {
      _expectMessage(
        () => BackupData.fromJson(<String, dynamic>{
          'schemaVersion': 1,
          'exportedAt': '2020-01-01',
          'plateNumber': 'AA 11',
        }),
        BackupData.oldFormatMessage,
      );
      expect(BackupData.oldFormatMessage, contains('old format'));
    });

    test('future-version backup gets a distinct explicit refusal', () {
      _expectMessage(
        () => BackupData.fromJson(_backupJson(schemaVersion: 3)),
        BackupData.futureFormatMessage,
      );
      _expectMessage(
        () => BackupData.fromJson(<String, dynamic>{
          ..._backupJson(),
          'schemaVersion': 3.0,
        }),
        BackupData.futureFormatMessage,
      );
      expect(
        BackupData.futureFormatMessage,
        isNot(BackupData.oldFormatMessage),
      );
      expect(BackupData.futureFormatMessage, contains('newer version'));
    });

    test(
      'live data and wrong type are refused and never accepted as backup',
      () {
        final live = _app(<Map<String, dynamic>>[_carJson()]).toJson();
        expect(
          () => BackupData.fromJson(live),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('not a My Car backup'),
            ),
          ),
        );
        _expectMessage(
          () => BackupData.fromJson(_backupJson(type: 'live')),
          'This file is not a My Car backup',
        );
        final backup = BackupData(
          data: _app(<Map<String, dynamic>>[_carJson()]),
          exportedAt: '2026-03-09T10:00:00.000Z',
        );
        expect(
          () => AppData.fromLiveJson(backup.toJson()),
          throwsFormatException,
        );
        expect(
          () => BackupData.fromJson(<String, dynamic>{
            ...backup.toJson(),
            'dataRevision': 4,
          }),
          throwsFormatException,
        );
        expect(
          () => BackupData.fromJson(<String, dynamic>{
            ...backup.toJson(),
            'checksum': 'abc',
          }),
          throwsFormatException,
        );
      },
    );

    test('exportedAt must be a valid date and time with a time zone', () {
      expect(
        () => BackupData.fromJson(_backupJson()..remove('exportedAt')),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('exportedAt'),
          ),
        ),
      );
      _expectMessage(
        () => BackupData.fromJson(_backupJson(exportedAt: 5)),
        'The backup export date is invalid.',
      );
      _expectMessage(
        () => BackupData.fromJson(_backupJson(exportedAt: '2026-03-09')),
        'The backup export date must be a date and time with a time zone.',
      );
      _expectMessage(
        () =>
            BackupData.fromJson(_backupJson(exportedAt: '2026-03-09T10:00:00')),
        'The backup export date must be a date and time with a time zone.',
      );
      _expectMessage(
        () => BackupData.fromJson(
          _backupJson(exportedAt: '2026-02-30T10:00:00.000Z'),
        ),
        'The backup export date is not a valid date and time.',
      );
      _expectMessage(
        () => BackupData.fromJson(
          _backupJson(exportedAt: '2026-03-09T10:00:00+25:00'),
        ),
        'The backup export date has an invalid time zone.',
      );
      _expectMessage(
        () => BackupData.fromJson(
          _backupJson(exportedAt: '0001-01-01T00:00:00+23:59'),
        ),
        'The backup export date is not a valid date and time.',
      );
      _expectMessage(
        () => BackupData.fromJson(
          _backupJson(exportedAt: '2026-03-09T10:00:01.000Z'),
          now: DateTime.utc(2026, 3, 9, 10),
        ),
        'The backup export date is in the future.',
      );
    });

    test(
      'exportedAt accepts offsets and canonicalizes to UTC milliseconds',
      () {
        final parsed = BackupData.fromJson(
          _backupJson(exportedAt: '2026-03-09T12:00:00.5+02:00'),
          now: DateTime.utc(2026, 3, 9, 11),
        );
        expect(parsed.exportedAt, '2026-03-09T10:00:00.500Z');
        final stored = parsed.toJson();
        expect(stored['exportedAt'], '2026-03-09T10:00:00.500Z');
        final offsetNegative = BackupData.fromJson(
          _backupJson(exportedAt: '2026-03-09T05:00:00-05:00'),
          now: DateTime.utc(2026, 3, 9, 11),
        );
        expect(offsetNegative.exportedAt, '2026-03-09T10:00:00.000Z');
      },
    );

    test('unknown, missing and wrong-typed fields are refused', () {
      expect(
        () => BackupData.fromJson(_backupJson()..['extra'] = 1),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('unknown field'),
          ),
        ),
      );
      expect(
        () => BackupData.fromJson(_backupJson()..remove('selected')),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('missing field'),
          ),
        ),
      );
      final carExtra = _backupJson();
      (carExtra['cars'] as List).first['extra'] = 1;
      expect(() => BackupData.fromJson(carExtra), throwsFormatException);

      final carMissing = _backupJson();
      ((carMissing['cars'] as List).first as Map).remove('renewals');
      expect(() => BackupData.fromJson(carMissing), throwsFormatException);

      final oilMissing = _backupJson();
      (((oilMissing['cars'] as List).first as Map)['oil'] as Map).remove(
        'mileageAtChange',
      );
      expect(() => BackupData.fromJson(oilMissing), throwsFormatException);

      final textNumber = _backupJson();
      (textNumber['cars'] as List).first['odometerMiles'] = '2000';
      expect(() => BackupData.fromJson(textNumber), throwsFormatException);

      final boolNumber = _backupJson();
      (boolNumber['cars'] as List).first['odometerMiles'] = true;
      expect(() => BackupData.fromJson(boolNumber), throwsFormatException);

      final textSchema = _backupJson()..['schemaVersion'] = '2';
      expect(() => BackupData.fromJson(textSchema), throwsFormatException);
    });

    test('duplicate plates and invalid selection are refused', () {
      expect(
        () => BackupData.fromJson(
          _backupJson(
            cars: <Map<String, dynamic>>[
              _carJson(plate: 'AA 11'),
              _carJson(plate: 'AA11'),
            ],
            selected: 'AA11',
          ),
        ),
        throwsFormatException,
      );
      expect(
        () => BackupData.fromJson(_backupJson(selected: null)),
        throwsFormatException,
      );
      expect(
        () => BackupData.fromJson(_backupJson(selected: 'ZZ99')),
        throwsFormatException,
      );
      expect(
        () => BackupData.fromJson(
          _backupJson(cars: <Map<String, dynamic>>[], selected: 'AA11'),
        ),
        throwsFormatException,
      );
      expect(
        () => BackupData.fromJson(
          _backupJson(
            cars: <Map<String, dynamic>>[
              _carJson(plate: 'AA 11'),
              _carJson(plate: 'BB 22'),
              _carJson(plate: 'CC 33'),
              _carJson(plate: 'DD 44'),
            ],
            selected: 'AA11',
          ),
        ),
        throwsFormatException,
      );
    });

    test('one corrupt car refuses the whole backup and partial restore never exists', () {
      final payload = _backupJson(
        cars: <Map<String, dynamic>>[
          _carJson(plate: 'AA 11'),
          _carJson(plate: 'BB 22', odometer: 50, oilMileage: 100),
        ],
        selected: 'AA11',
      );
      expect(() => BackupData.fromJson(payload), throwsFormatException);
    });

    test('canonicalizes plates and preserves ordered cars and selection', () {
      final raw = _backupJson(
        cars: <Map<String, dynamic>>[
          _carJson(plate: '  bb 22  '),
          _carJson(plate: 'aa11'),
        ],
        selected: 'BB22',
      );
      final parsed = BackupData.fromJson(raw);
      expect(parsed.data.cars.map((c) => c.plate).toList(), <String>[
        'BB 22',
        'AA11',
      ]);
      expect(parsed.data.selected, 'BB22');
      expect(parsed.data.selectedCar!.plate, 'BB 22');
      expect(BackupData.fromJson(parsed.toJson()).toJson(), parsed.toJson());
    });

    test('zero-car backup is valid and round-trips', () {
      final backup = BackupData(
        data: AppData.empty(),
        exportedAt: '2026-03-09T10:00:00.000Z',
      );
      final json = backup.toJson();
      expect(json['cars'], isEmpty);
      expect(json['selected'], isNull);
      expect(json.containsKey('dataRevision'), isFalse);
      final parsed = BackupData.fromJson(
        jsonDecode(jsonEncode(json)),
        now: DateTime.utc(2026, 3, 9, 11),
      );
      expect(parsed.data.cars, isEmpty);
      expect(parsed.data.selected, isNull);
    });
  });

  group('export format helpers', () {
    test(
      'exportedAt uses UTC with milliseconds and file name is collision-free',
      () {
        final instant = DateTime.utc(2026, 3, 9, 12, 34, 56, 789);
        expect(
          BackupData.formatExportedAt(instant),
          '2026-03-09T12:34:56.789Z',
        );
        expect(
          BackupData.fileNameFor(instant),
          'mycar-backup-20260309-123456.789Z.json',
        );
        final later = instant.add(const Duration(milliseconds: 1));
        expect(
          BackupData.fileNameFor(instant),
          isNot(BackupData.fileNameFor(later)),
        );
        final withOffset = DateTime.parse('2026-03-09T14:34:56.789+02:00');
        expect(
          BackupData.fileNameFor(withOffset),
          'mycar-backup-20260309-123456.789Z.json',
        );
      },
    );

    test('constructor canonicalizes data and validates exportedAt', () {
      final rawCar = CarData.fromJson(_carJson(plate: 'AA 11'));
      final unnormalized = AppData(
        cars: <CarData>[rawCar.copyWith(plate: '  aa 11  ')],
        selected: 'AA11',
        dataRevision: 2,
      );
      final backup = BackupData(
        data: unnormalized,
        exportedAt: '2026-03-09T12:00:00+02:00',
        now: DateTime.utc(2026, 3, 9, 10),
      );
      expect(backup.data.cars.single.plate, 'AA 11');
      expect(backup.exportedAt, '2026-03-09T10:00:00.000Z');
      expect(
        () => BackupData(
          data: unnormalized,
          exportedAt: '2026-03-09T12:00:00+02:00',
          now: DateTime.utc(2026, 3, 9, 9),
        ),
        throwsFormatException,
      );
    });

    test('round-trip preserves all cars, figures, order and selection and restores live format', () {
      final app = _app(
        <Map<String, dynamic>>[
          _carJson(plate: 'CC 33', odometer: 3100),
          _carJson(
            plate: 'AA 11',
            odometer: 2400,
            oilMileage: 1700,
            allowance: 6500,
            startMileage: 1200,
            mot: '2028-02-01',
            permit: '2028-03-01',
          ),
          _carJson(
            plate: 'BB 22',
            odometer: 500,
            oilMileage: null,
            allowance: null,
          ),
        ],
        selected: 'BB22',
        revision: 7,
      );
      final backup = BackupData(
        data: app,
        exportedAt: '2026-03-09T10:00:00.000Z',
      );
      final decoded = BackupData.fromJson(
        jsonDecode(jsonEncode(backup.toJson())),
        now: DateTime.utc(2026, 3, 9, 11),
      );
      expect(decoded.data.cars.map((c) => c.plate).toList(), <String>[
        'CC 33',
        'AA 11',
        'BB 22',
      ]);
      expect(decoded.data.selected, 'BB22');
      expect(
        decoded.data.cars.map((c) => c.toJson()).toList(),
        app.cars.map((c) => c.toJson()).toList(),
      );
      final restored = app.restoreFromBackup(decoded);
      expect(restored.dataRevision, 8);
      final liveJson = restored.toJson();
      expect(liveJson['type'], 'live');
      expect(liveJson['schemaVersion'], 2);
      expect(liveJson.containsKey('exportedAt'), isFalse);
      expect(liveJson['selected'], 'BB22');
      expect(restored.cars.map((c) => c.plate).toList(), <String>[
        'CC 33',
        'AA 11',
        'BB 22',
      ]);
      final again = restored.restoreFromBackup(decoded);
      expect(again.dataRevision, 9);
    });

    test(
      'zero-state backup restores to forced zero with fresh positive revision',
      () {
        final backup = BackupData(
          data: AppData.empty(),
          exportedAt: '2026-03-09T10:00:00.000Z',
        );
        final current = _app(<Map<String, dynamic>>[_carJson()], revision: 4);
        final restored = current.restoreFromBackup(backup);
        expect(restored.cars, isEmpty);
        expect(restored.selected, isNull);
        expect(restored.dataRevision, 5);
        final fromZero = AppData.empty().restoreFromBackup(backup);
        expect(fromZero.cars, isEmpty);
        expect(fromZero.dataRevision, 1);
      },
    );
  });

  group('restore regression direction table', () {
    BackupData backupFrom(Map<String, dynamic> car) => BackupData(
      data: _app(<Map<String, dynamic>>[car], revision: 1),
      exportedAt: '2026-03-09T10:00:00.000Z',
    );

    List<RestoreWarningKind> kinds(
      Map<String, dynamic> backupCar,
      Map<String, dynamic> currentCar,
    ) {
      final current = _app(<Map<String, dynamic>>[currentCar], revision: 1);
      return restoreRegressionWarnings(
        backupFrom(backupCar),
        current,
      ).map((w) => w.kind).toList();
    }

    test('identical records produce no warnings', () {
      expect(kinds(_carJson(), _carJson()), isEmpty);
    });

    test('warns for each worsening direction and removal in the table', () {
      expect(
        kinds(_carJson(odometer: 1999, oilMileage: 1499), _carJson()),
        containsAll(<RestoreWarningKind>[
          RestoreWarningKind.odometerLower,
          RestoreWarningKind.oilMileageLower,
        ]),
      );
      expect(
        kinds(_carJson(oilDate: '2026-01-31'), _carJson()),
        contains(RestoreWarningKind.oilDateEarlier),
      );
      expect(
        kinds(_carJson(oilMileage: null), _carJson()),
        contains(RestoreWarningKind.oilRemoved),
      );
      expect(
        kinds(
          _carJson(
            allowance: 4999,
            startMileage: 999,
            startDate: '2026-01-02',
            endDate: '2026-12-31',
          ),
          _carJson(),
        ),
        containsAll(<RestoreWarningKind>[
          RestoreWarningKind.insuranceAllowanceLower,
          RestoreWarningKind.insuranceStartMileageLower,
          RestoreWarningKind.insuranceStartLater,
          RestoreWarningKind.insuranceEndEarlier,
        ]),
      );
      expect(
        kinds(_carJson(allowance: null), _carJson()),
        contains(RestoreWarningKind.insuranceRemoved),
      );
      expect(
        kinds(_carJson(mot: '2027-04-30'), _carJson()),
        contains(RestoreWarningKind.motEarlier),
      );
      expect(
        kinds(_carJson(mot: null), _carJson()),
        contains(RestoreWarningKind.motRemoved),
      );
      expect(
        kinds(_carJson(permit: '2027-05-31'), _carJson()),
        contains(RestoreWarningKind.permitEarlier),
      );
      expect(
        kinds(_carJson(permit: null), _carJson()),
        contains(RestoreWarningKind.permitRemoved),
      );
    });

    test('adding values where current had none is never a regression', () {
      expect(
        kinds(
          _carJson(),
          _carJson(
            odometer: 0,
            updated: null,
            oilMileage: null,
            allowance: null,
            mot: null,
            permit: null,
          ),
        ),
        isEmpty,
      );
      expect(
        kinds(
          _carJson(odometer: 2000, oilMileage: 1500),
          _carJson(
            odometer: 0,
            updated: null,
            oilMileage: null,
            allowance: null,
            mot: null,
            permit: null,
          ),
        ),
        isEmpty,
      );
    });

    test('odometer update date, selection, display form and order differences are not regressions', () {
      expect(kinds(_carJson(updated: '2026-03-02'), _carJson()), isEmpty);
      final current = _app(<Map<String, dynamic>>[
        _carJson(plate: 'AA 11'),
        _carJson(plate: 'BB 22'),
      ], selected: 'AA11');
      final backup = BackupData(
        data: _app(<Map<String, dynamic>>[
          _carJson(plate: 'BB 22'),
          _carJson(plate: 'AA11'),
        ], selected: 'BB22'),
        exportedAt: '2026-03-09T10:00:00.000Z',
      );
      expect(restoreRegressionWarnings(backup, current), isEmpty);
    });

    test('warning messages name the plate and direction', () {
      final current = _app(<Map<String, dynamic>>[_carJson()], revision: 1);
      final warnings = restoreRegressionWarnings(
        backupFrom(_carJson(odometer: 1999)),
        current,
      );
      expect(warnings.single.plate, 'AA 11');
      expect(warnings.single.canonical, 'AA11');
      expect(
        warnings.single.message,
        'AA 11: backup odometer is lower than current.',
      );
    });
  });

  group('backup size limit and bridge error mapping', () {
    test(
      'payload byte limit accepts the exact maximum and refuses one byte more',
      () {
        final atLimit = 'a' * maxBackupFileBytes;
        expect(() => ensureBackupPayloadWithinLimit(atLimit), returnsNormally);
        expect(
          () => ensureBackupPayloadWithinLimit('${atLimit}a'),
          throwsA(isA<BackupTooLargeException>()),
        );
        final multibyte = 'é' * (maxBackupFileBytes ~/ 2 + 1);
        expect(
          () => ensureBackupPayloadWithinLimit(multibyte),
          throwsA(isA<BackupTooLargeException>()),
        );
      },
    );

    test('too-large and invalid UTF-8 failures map to clear safe text', () {
      final tooLargeExport = backupFailureMessage(
        const BackupTooLargeException(),
        exporting: true,
      );
      expect(tooLargeExport, contains('1 MiB'));
      expect(tooLargeExport, contains('too large'));
      final tooLargeRestore = backupFailureMessage(
        const BackupTooLargeException(),
        exporting: false,
      );
      expect(tooLargeRestore, contains('Nothing was changed'));
      final invalidUtf8 = backupFailureMessage(
        PlatformException(
          code: 'INVALID_UTF8',
          message: 'raw decoder detail C:\\secret\\backup.json',
        ),
        exporting: false,
      );
      expect(invalidUtf8, contains('not valid UTF-8'));
      expect(invalidUtf8, contains('Nothing was changed'));
      expect(invalidUtf8, isNot(contains('secret')));
      expect(
        backupFailureMessage(
          PlatformException(code: 'INVALID_UTF8', message: 'raw'),
          exporting: true,
        ),
        'Could not save the backup. Please try again.',
      );
    });
  });
}
