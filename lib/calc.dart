const int oilLimitMiles = 5000;

int dayNumber(DateTime d) => DateTime.utc(d.year, d.month, d.day)
    .difference(DateTime.utc(1970, 1, 1))
    .inDays;

/// Adds calendar days to a date-only value. Calendar normalization avoids
/// duration-based drift across daylight-saving transitions.
DateTime addCalendarDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

/// Clamps [date] to the inclusive date-only range [firstDate]..[lastDate].
DateTime clampDateToRange(DateTime date, DateTime firstDate, DateTime lastDate) {
  final d = dayNumber(date);
  if (d < dayNumber(firstDate)) {
    return DateTime(firstDate.year, firstDate.month, firstDate.day);
  }
  if (d > dayNumber(lastDate)) {
    return DateTime(lastDate.year, lastDate.month, lastDate.day);
  }
  return DateTime(date.year, date.month, date.day);
}

double clampDouble(double v, double lo, double hi) {
  if (v < lo) return lo;
  if (v > hi) return hi;
  return v;
}

int roundPercentHalfUp(double fraction) {
  final v = fraction * 100.0;
  if (v >= 0) return (v + 0.5).floor();
  return (v - 0.5).ceil();
}

String formatThousands(int n) {
  final neg = n < 0;
  final s = n.abs().toString();
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return neg ? '-$buf' : buf.toString();
}

// ---------- days left ----------

int daysLeft(DateTime end, DateTime today) =>
    dayNumber(end) - dayNumber(today);

String daysLeftPhrase(DateTime? end, DateTime today) {
  if (end == null) return 'Not set';
  final d = daysLeft(end, today);
  if (d < 0) return 'Expired';
  if (d == 0) return '0 days left';
  if (d == 1) return '1 day left';
  return '$d days left';
}

// ---------- oil ----------

int oilUsedMiles(int odometer, int mileageAtChange) =>
    odometer - mileageAtChange;

int oilRemainingMiles(int odometer, int mileageAtChange) =>
    oilLimitMiles - oilUsedMiles(odometer, mileageAtChange);

int oilDueMiles(int mileageAtChange) => mileageAtChange + oilLimitMiles;

double oilFraction(int odometer, int mileageAtChange) =>
    clampDouble(oilUsedMiles(odometer, mileageAtChange) / oilLimitMiles, 0.0, 1.0);

int oilPercent(int odometer, int mileageAtChange) =>
    roundPercentHalfUp(oilFraction(odometer, mileageAtChange));

int oilOverMiles(int odometer, int mileageAtChange) {
  final r = oilRemainingMiles(odometer, mileageAtChange);
  return r < 0 ? -r : 0;
}

String oilStatus(int odometer, int mileageAtChange) {
  final r = oilRemainingMiles(odometer, mileageAtChange);
  if (r > 0) return 'On track';
  if (r == 0) return 'Used up';
  return 'Over limit';
}

// ---------- insurance ----------

int insuranceUsedMiles(int odometer, int periodStartMileage) =>
    odometer - periodStartMileage;

int insuranceRemainingMiles(int odometer, int periodStartMileage, int allowance) =>
    allowance - insuranceUsedMiles(odometer, periodStartMileage);

int insuranceLimitMiles(int periodStartMileage, int allowanceMiles) =>
    periodStartMileage + allowanceMiles;

double insuranceMilesFraction(int odometer, int periodStartMileage, int allowance) {
  if (allowance <= 0) return 0.0;
  return clampDouble(insuranceUsedMiles(odometer, periodStartMileage) / allowance, 0.0, 1.0);
}

int insuranceMilesPercent(int odometer, int periodStartMileage, int allowance) =>
    roundPercentHalfUp(insuranceMilesFraction(odometer, periodStartMileage, allowance));

int insuranceOverMiles(int odometer, int periodStartMileage, int allowance) {
  final r = insuranceRemainingMiles(odometer, periodStartMileage, allowance);
  return r < 0 ? -r : 0;
}

String insuranceStatus(int odometer, int periodStartMileage, int allowance) {
  final r = insuranceRemainingMiles(odometer, periodStartMileage, allowance);
  if (r > 0) return 'On track';
  if (r == 0) return 'Used up';
  return 'Over limit';
}

double insuranceTimeFraction(DateTime start, DateTime end, DateTime today) {
  final total = dayNumber(end) - dayNumber(start);
  if (total <= 0) return 0.0;
  final elapsed = dayNumber(today) - dayNumber(start);
  return clampDouble(elapsed / total, 0.0, 1.0);
}

int insuranceTimePercent(DateTime start, DateTime end, DateTime today) =>
    roundPercentHalfUp(insuranceTimeFraction(start, end, today));

// ---------- renewal ring ----------

double renewalRingFraction(DateTime renewal, DateTime today) {
  final start = dayNumber(renewal) - 365;
  final frac = (dayNumber(today) - start) / 365.0;
  return clampDouble(frac, 0.0, 1.0);
}

int renewalRingPercent(DateTime renewal, DateTime today) =>
    roundPercentHalfUp(renewalRingFraction(renewal, today));
