import 'package:flutter_test/flutter_test.dart';

import 'package:mycar/calc.dart';
import 'package:mycar/data.dart';

void main() {
  test('known day differences', () {
    final today = DateTime(2026, 1, 1);
    expect(daysLeft(DateTime(2026, 1, 31), today), 30);
    expect(daysLeft(DateTime(2026, 3, 1), today), 59);
  });

  test('days left phrase', () {
    final today = DateTime(2026, 1, 1);
    expect(daysLeftPhrase(DateTime(2026, 1, 1), today), '0 days left');
    expect(daysLeftPhrase(DateTime(2026, 1, 2), today), '1 day left');
    expect(daysLeftPhrase(DateTime(2025, 12, 31), today), 'Expired');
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
    expect(formatThousands(123456), '123,456');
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
    final renewal = DateTime(2027, 6, 15);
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
        'exportedAt': '2025-05-02T10:00:00.000Z',
        'selected': null,
        'cars': <dynamic>[],
      }),
      throwsFormatException,
    );
    expect(
      () => BackupData.fromJson(<String, dynamic>{
        'schemaVersion': 2,
        'type': 'backup',
        'exportedAt': '2025-05-02T10:00:00.000Z',
        'selected': 'TST101',
        'cars': <dynamic>[
          <String, dynamic>{
            'plate': 'TST 101',
            'odometerMiles': 100,
            'odometerUpdated': null,
            'oil': <String, dynamic>{
              'lastChangeDate': '2025-01-01',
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
      'exportedAt': '2025-05-02T10:00:00.000Z',
      'selected': 'TST101',
      'cars': <dynamic>[
        <String, dynamic>{
          'plate': 'TST 101',
          'odometerMiles': 2000,
          'odometerUpdated': '2025-04-20',
          'oil': <String, dynamic>{
            'lastChangeDate': '2025-01-10',
            'mileageAtChange': 1500,
          },
          'insurance': <String, dynamic>{
            'allowanceMiles': 6400,
            'periodStartMileage': 1200,
            'periodStart': '2025-01-01',
            'periodEnd': '2026-01-01',
          },
          'renewals': <String, dynamic>{'mot': '2026-06-01', 'permit': null},
        },
      ],
    });
    final car = data.data.selectedCar!;
    expect(car.odometerMiles, 2000);
    expect(car.oil!.mileageAtChange, 1500);
  });

  test('unknown fields refused', () {
    expect(
      () => BackupData.fromJson(<String, dynamic>{
        'schemaVersion': 2,
        'type': 'backup',
        'exportedAt': '2025-05-02T10:00:00.000Z',
        'selected': null,
        'cars': <dynamic>[],
        'extraField': 999,
      }),
      throwsFormatException,
    );
  });
}
