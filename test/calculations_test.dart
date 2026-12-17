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

  test('oil warning threshold', () {
    // 2,000 miles left against a synthetic 5,000-mile limit.
    expect(oilWarningActive(100000, 97000, null), false);
    expect(oilWarningActive(100000, 97000, 1999), false);
    expect(oilWarningActive(100000, 97000, 2000), true);
    expect(oilWarningActive(100000, 97000, 2500), true);
    expect(oilWarningActive(106000, 100000, 100), true);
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
    expect(() => CarData.fromJson({'foo': 'bar'}), throwsFormatException);
    expect(() => CarData.fromJson('not an object'), throwsFormatException);
    expect(() => CarData.fromJson(<String, dynamic>{
          'schemaVersion': 2,
          'odometerMiles': 0,
        }), throwsFormatException);
    expect(() => CarData.fromJson(<String, dynamic>{
          'schemaVersion': 1,
          'odometerMiles': 100,
          'oil': <String, dynamic>{
            'lastChangeDate': '2026-01-01',
            'mileageAtChange': 200,
          },
        }), throwsFormatException);
  });

  test('valid backup parses', () {
    final data = CarData.fromJson(<String, dynamic>{
      'schemaVersion': 1,
      'exportedAt': '2026-12-17',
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
    });
    expect(data.odometerMiles, 1000);
    expect(data.oil!.mileageAtChange, 900);
  });

  test('unknown fields ignored', () {
    final data = CarData.fromJson(<String, dynamic>{
      'schemaVersion': 1,
      'odometerMiles': 5,
      'extraField': 999,
    });
    expect(data.odometerMiles, 5);
  });
}
