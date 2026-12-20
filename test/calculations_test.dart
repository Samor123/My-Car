import 'package:flutter_test/flutter_test.dart';

import 'package:mycar/calc.dart';
import 'package:mycar/data.dart';

void main() {
  test('known day differences', () {
    final today = DateTime(2026, 12, 17);
    expect(daysLeft(DateTime(2027, 11, 30), today), 348);
    expect(daysLeft(DateTime(2027, 10, 11), today), 298);
  });

  test('days left phrase', () {
    final today = DateTime(2026, 12, 17);
    expect(daysLeftPhrase(DateTime(2026, 12, 17), today), '0 days left');
    expect(daysLeftPhrase(DateTime(2026, 12, 18), today), '1 day left');
    expect(daysLeftPhrase(DateTime(2026, 12, 16), today), 'Expired');
  });

  test('oil remaining and over-limit', () {
    // used 1000 of 5000
    expect(oilUsedMiles(100000, 99000), 1000);
    expect(oilRemainingMiles(100000, 99000), 4000);
    expect(oilStatus(100000, 99000), 'On track');
    // exactly used up
    expect(oilRemainingMiles(105000, 100000), 0);
    expect(oilStatus(105000, 100000), 'Used up');
    // over limit by 1000
    expect(oilRemainingMiles(106000, 100000), -1000);
    expect(oilOverMiles(106000, 100000), 1000);
    expect(oilStatus(106000, 100000), 'Over limit');
  });

  test('insurance remaining', () {
    // used 2000 of 5000
    expect(insuranceRemainingMiles(100000, 98000, 5000), 3000);
    expect(insuranceStatus(100000, 98000, 5000), 'On track');
    expect(insuranceMilesPercent(100000, 98000, 5000), 40);
  });

  test('percent rounding half up', () {
    expect(roundPercentHalfUp(0.125), 13); // 12.5% -> 13
    expect(roundPercentHalfUp(0.124), 12);
  });

  test('format thousands', () {
    expect(formatThousands(124918), '124,918');
    expect(formatThousands(5000), '5,000');
    expect(formatThousands(-1000), '-1,000');
  });

  test('insurance time fraction clamped', () {
    final start = DateTime(2026, 1, 1);
    final end = DateTime(2026, 12, 31);
    expect(insuranceTimeFraction(start, end, DateTime(2025, 6, 1)), 0.0);
    expect(insuranceTimeFraction(start, end, DateTime(2027, 6, 1)), 1.0);
  });

  test('renewal ring fraction clamped', () {
    final renewal = DateTime(2027, 10, 11);
    expect(renewalRingFraction(renewal, DateTime(2025, 1, 1)), 0.0);
    expect(renewalRingFraction(renewal, DateTime(2028, 1, 1)), 1.0);
  });

  test('reject corrupt backup file', () {
    expect(() => BackupData.fromJson({'foo': 'bar'}), throwsFormatException);
    expect(() => BackupData.fromJson('not an object'), throwsFormatException);
    expect(
      () => BackupData.fromJson(<String, dynamic>{
        'schemaVersion': 3,
        'type': 'backup',
        'exportedAt': '2026-12-17T10:00:00.000Z',
        'selected': null,
        'cars': <dynamic>[],
      }),
      throwsFormatException,
    );
    expect(
      () => BackupData.fromJson(<String, dynamic>{
        'schemaVersion': 2,
        'type': 'backup',
        'exportedAt': '2026-12-17T10:00:00.000Z',
        'selected': 'TST101',
        'cars': <dynamic>[
          <String, dynamic>{
            'plate': 'TST 101',
            'odometerMiles': 100,
            'odometerUpdated': null,
            'oil': <String, dynamic>{
              'lastChangeDate': '2026-01-01',
              'mileageAtChange': 200,
            },
            'insurance': null,
            'renewals': <String, dynamic>{'mot': null, 'permit': null},
          },
        ],
      }),
      throwsFormatException,
    );
  });

  test('valid backup parses', () {
    final data = BackupData.fromJson(<String, dynamic>{
      'schemaVersion': 2,
      'type': 'backup',
      'exportedAt': '2026-12-17T10:00:00.000Z',
      'selected': 'TST101',
      'cars': <dynamic>[
        <String, dynamic>{
          'plate': 'TST 101',
          'odometerMiles': 1000,
          'odometerUpdated': '2026-12-17',
          'oil': <String, dynamic>{
            'lastChangeDate': '2026-10-04',
            'mileageAtChange': 900,
          },
          'insurance': <String, dynamic>{
            'allowanceMiles': 6000,
            'periodStartMileage': 950,
            'periodStart': '2026-12-01',
            'periodEnd': '2027-11-30',
          },
          'renewals': <String, dynamic>{
            'mot': '2027-10-11',
            'permit': null,
          },
        },
      ],
    });
    final car = data.data.selectedCar!;
    expect(car.odometerMiles, 1000);
    expect(car.oil!.mileageAtChange, 900);
  });

  test('unknown fields refused', () {
    expect(
      () => BackupData.fromJson(<String, dynamic>{
        'schemaVersion': 2,
        'type': 'backup',
        'exportedAt': '2026-12-17T10:00:00.000Z',
        'selected': null,
        'cars': <dynamic>[],
        'extraField': 999,
      }),
      throwsFormatException,
    );
  });
}
