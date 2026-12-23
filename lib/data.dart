import 'dart:convert';
import 'dart:io';

/// Upper bound for any whole non-negative mileage value entered or stored.
/// Keeping every input at or below this bound keeps derived sums safely in
/// range: oil due <= 10,004,999 and insurance limit <= 19,999,998.
const int maxMiles = 9999999;

/// Maximum number of cars (plates) the app can hold.
const int maxCars = 3;

/// Upper bound for the root data revision counter.
const int maxDataRevision = 999999999;

/// Reason a plate cannot be added, in the order the form displays it.
enum PlateIssue {
  empty,
  duplicate,
  maxCarsReached,
  disallowedCharacters,
  length;

  String get message => switch (this) {
    PlateIssue.empty => 'Enter a plate number',
    PlateIssue.duplicate => 'This plate is already added',
    PlateIssue.maxCarsReached => 'You can add up to 3 cars',
    PlateIssue.disallowedCharacters =>
      'Use only Latin letters, digits and one space',
    PlateIssue.length =>
      'Plate must be 2 to 7 characters, up to 8 with a space',
  };
}

/// Result of checking raw plate input.
class PlateCheck {
  final String? display;
  final String? canonical;
  final PlateIssue? issue;

  const PlateCheck.valid(this.display, this.canonical) : issue = null;

  const PlateCheck.invalid(this.issue) : display = null, canonical = null;

  bool get isValid => issue == null;
}

/// Single shared plate identity rule set used by parsing, saving and forms.
class PlateNumber {
  static const int minLength = 2;
  static const int maxLength = 7;
  static const int maxDisplayLength = 8;

  /// Checks raw input. When [allowTrailingSpace] is true (while the field is
  /// being edited) edge ASCII spaces are ignored because they are trimmed at
  /// save time; internal spacing rules are always enforced.
  static PlateCheck checkInput(String raw, {bool allowTrailingSpace = false}) {
    final candidate = allowTrailingSpace ? _trimAsciiSpaces(raw) : raw;
    if (candidate.isEmpty) {
      return const PlateCheck.invalid(PlateIssue.empty);
    }
    var spaceCount = 0;
    var spaceIndex = -1;
    for (var i = 0; i < candidate.length; i++) {
      final c = candidate.codeUnitAt(i);
      final isDigit = c >= 0x30 && c <= 0x39;
      final isUpper = c >= 0x41 && c <= 0x5A;
      final isLower = c >= 0x61 && c <= 0x7A;
      if (c == 0x20) {
        spaceCount++;
        spaceIndex = i;
      } else if (!isDigit && !isUpper && !isLower) {
        return const PlateCheck.invalid(PlateIssue.disallowedCharacters);
      }
    }
    if (spaceCount > 1) {
      return const PlateCheck.invalid(PlateIssue.disallowedCharacters);
    }
    if (spaceCount == 1) {
      final len = candidate.length;
      if (spaceIndex == 0 ||
          spaceIndex == len - 1 ||
          spaceIndex == 1 ||
          spaceIndex == len - 2) {
        return const PlateCheck.invalid(PlateIssue.disallowedCharacters);
      }
    }
    final display = _asciiUpper(candidate);
    final canonical = display.replaceAll(' ', '');
    if (canonical.length < minLength ||
        canonical.length > maxLength ||
        display.length > maxDisplayLength) {
      return const PlateCheck.invalid(PlateIssue.length);
    }
    return PlateCheck.valid(display, canonical);
  }

  /// Trims ASCII spaces at both ends, validates and returns the display form.
  static String normalize(Object? raw) {
    if (raw is! String) {
      throw const FormatException('Plate must be a string');
    }
    final trimmed = _trimAsciiSpaces(raw);
    if (trimmed.isEmpty) {
      throw FormatException(PlateIssue.empty.message);
    }
    final check = checkInput(trimmed);
    if (!check.isValid) {
      throw FormatException(check.issue!.message);
    }
    return check.display!;
  }

  /// Canonical identity: uppercase letters and digits without the space.
  static String canonicalOf(String display) =>
      _asciiUpper(display.replaceAll(' ', ''));

  /// Uppercases ASCII letters immediately while typing, leaving other
  /// characters untouched so invalid input is rejected rather than converted.
  static String uppercaseForInput(String input) => _asciiUpper(input);

  static String _trimAsciiSpaces(String raw) {
    var start = 0;
    var end = raw.length;
    while (start < end && raw.codeUnitAt(start) == 0x20) {
      start++;
    }
    while (end > start && raw.codeUnitAt(end - 1) == 0x20) {
      end--;
    }
    return raw.substring(start, end);
  }

  static String _asciiUpper(String input) {
    final units = input.codeUnits.toList(growable: false);
    final out = List<int>.generate(units.length, (i) {
      final c = units[i];
      return (c >= 0x61 && c <= 0x7A) ? c - 0x20 : c;
    });
    return String.fromCharCodes(out);
  }
}

/// A brand whose logo and name can be shown under the registration plate.
class CarBrand {
  final String name;

  const CarBrand(this.name);

  String get assetPath => 'assets/Car Logo/$name.png';

  @override
  bool operator ==(Object other) => other is CarBrand && other.name == name;

  @override
  int get hashCode => name.hashCode;

  /// Parses the stored brand name. Null/missing means no brand is set.
  static CarBrand? parse(Object? raw, {String field = 'brand'}) {
    if (raw == null) return null;
    if (raw is! String) {
      throw FormatException('$field must be a string or null');
    }
    for (final brand in carBrands) {
      if (brand.name == raw) return brand;
    }
    throw FormatException('$field is not a supported car brand');
  }
}

/// Available brands, in the order shown in the Settings picker.
const List<CarBrand> carBrands = <CarBrand>[
  CarBrand('Audi'),
  CarBrand('BMW'),
  CarBrand('BYD'),
  CarBrand('Honda'),
  CarBrand('Hyundai'),
  CarBrand('Jaecoo'),
  CarBrand('Kia'),
  CarBrand('Lexus'),
  CarBrand('Mercedes-Benz'),
  CarBrand('MG'),
  CarBrand('Mitsubishi'),
  CarBrand('Peugeot'),
  CarBrand('Renault'),
  CarBrand('Skoda'),
  CarBrand('Toyota'),
  CarBrand('Vauxhall'),
  CarBrand('Volkswagen'),
];

/// A date-only value. All dates in the app are dates only.

class OilData {
  final DateTime lastChangeDate;
  final int mileageAtChange;

  const OilData({required this.lastChangeDate, required this.mileageAtChange});

  Map<String, dynamic> toJson() => <String, dynamic>{
    'lastChangeDate': _iso(lastChangeDate),
    'mileageAtChange': mileageAtChange,
  };

  static OilData fromJson(Object? raw) {
    final m = _requireObject(raw, 'oil');
    _requireExactKeys(m, const {'lastChangeDate', 'mileageAtChange'}, 'oil');
    final date = _parseIsoDate(m['lastChangeDate'], 'oil.lastChangeDate');
    final miles = _parseNonNegInt(m['mileageAtChange'], 'oil.mileageAtChange');
    return OilData(lastChangeDate: date, mileageAtChange: miles);
  }
}

class InsuranceData {
  final int allowanceMiles;
  final int periodStartMileage;
  final DateTime periodStart;
  final DateTime periodEnd;

  const InsuranceData({
    required this.allowanceMiles,
    required this.periodStartMileage,
    required this.periodStart,
    required this.periodEnd,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
    'allowanceMiles': allowanceMiles,
    'periodStartMileage': periodStartMileage,
    'periodStart': _iso(periodStart),
    'periodEnd': _iso(periodEnd),
  };

  static InsuranceData fromJson(Object? raw) {
    final m = _requireObject(raw, 'insurance');
    _requireExactKeys(m, const {
      'allowanceMiles',
      'periodStartMileage',
      'periodStart',
      'periodEnd',
    }, 'insurance');
    final allowance = _parsePositiveInt(
      m['allowanceMiles'],
      'insurance.allowanceMiles',
    );
    final startMiles = _parseNonNegInt(
      m['periodStartMileage'],
      'insurance.periodStartMileage',
    );
    final start = _parseIsoDate(m['periodStart'], 'insurance.periodStart');
    final end = _parseIsoDate(m['periodEnd'], 'insurance.periodEnd');
    if (dayNumber(end) <= dayNumber(start)) {
      throw const FormatException('Insurance period end must be after start');
    }
    return InsuranceData(
      allowanceMiles: allowance,
      periodStartMileage: startMiles,
      periodStart: start,
      periodEnd: end,
    );
  }
}

/// One car: its plate in display form and its own independent figures.
class CarData {
  final String plate;
  final int odometerMiles;
  final DateTime? odometerUpdated;
  final OilData? oil;
  final InsuranceData? insurance;
  final DateTime? motRenewal;
  final DateTime? permitRenewal;
  final CarBrand? brand;

  const CarData({
    required this.plate,
    required this.odometerMiles,
    required this.odometerUpdated,
    required this.oil,
    required this.insurance,
    required this.motRenewal,
    required this.permitRenewal,
    this.brand,
  });

  /// A new empty car with only its plate set.
  factory CarData.blank(String plate) => CarData(
    plate: PlateNumber.normalize(plate),
    odometerMiles: 0,
    odometerUpdated: null,
    oil: null,
    insurance: null,
    motRenewal: null,
    permitRenewal: null,
  );

  String get canonicalPlate => PlateNumber.canonicalOf(plate);

  CarData copyWith({
    String? plate,
    int? odometerMiles,
    DateTime? odometerUpdated,
    bool clearOdometerUpdated = false,
    OilData? oil,
    bool clearOil = false,
    InsuranceData? insurance,
    bool clearInsurance = false,
    DateTime? motRenewal,
    bool clearMot = false,
    DateTime? permitRenewal,
    bool clearPermit = false,
    CarBrand? brand,
    bool clearBrand = false,
  }) {
    return CarData(
      plate: plate ?? this.plate,
      odometerMiles: odometerMiles ?? this.odometerMiles,
      odometerUpdated: clearOdometerUpdated
          ? null
          : (odometerUpdated ?? this.odometerUpdated),
      oil: clearOil ? null : (oil ?? this.oil),
      insurance: clearInsurance ? null : (insurance ?? this.insurance),
      motRenewal: clearMot ? null : (motRenewal ?? this.motRenewal),
      permitRenewal: clearPermit ? null : (permitRenewal ?? this.permitRenewal),
      brand: clearBrand ? null : (brand ?? this.brand),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'plate': plate,
    if (brand != null) 'brand': brand!.name,
    'odometerMiles': odometerMiles,
    'odometerUpdated': odometerUpdated == null ? null : _iso(odometerUpdated!),
    'oil': oil?.toJson(),
    'insurance': insurance?.toJson(),
    'renewals': <String, dynamic>{
      'mot': motRenewal == null ? null : _iso(motRenewal!),
      'permit': permitRenewal == null ? null : _iso(permitRenewal!),
    },
  };

  static CarData fromJson(Object? raw) {
    final m = _requireObject(raw, 'Car');
    _requireExactKeys(
      m,
      const {
        'plate',
        'odometerMiles',
        'odometerUpdated',
        'oil',
        'insurance',
        'renewals',
      },
      'Car',
      // Absent in schema-version-2 files and backups written before the
      // optional car brand existed; missing/null both mean unset.
      optional: const {'brand'},
    );
    final plate = PlateNumber.normalize(m['plate']);
    final brand = CarBrand.parse(m['brand']);
    final odometer = _parseNonNegInt(m['odometerMiles'], 'odometerMiles');
    final updated = _parseIsoDateOrNull(
      m['odometerUpdated'],
      'odometerUpdated',
    );

    final oilRaw = m['oil'];
    final OilData? oil = oilRaw == null ? null : OilData.fromJson(oilRaw);

    final insRaw = m['insurance'];
    final InsuranceData? insurance = insRaw == null
        ? null
        : InsuranceData.fromJson(insRaw);

    final renewalsRaw = m['renewals'];
    if (renewalsRaw == null) {
      throw const FormatException('renewals is required');
    }
    final r = _requireObject(renewalsRaw, 'renewals');
    _requireExactKeys(r, const {'mot', 'permit'}, 'renewals');
    final mot = _parseIsoDateOrNull(r['mot'], 'renewals.mot');
    final permit = _parseIsoDateOrNull(r['permit'], 'renewals.permit');

    final car = CarData(
      plate: plate,
      odometerMiles: odometer,
      odometerUpdated: updated,
      oil: oil,
      insurance: insurance,
      motRenewal: mot,
      permitRenewal: permit,
      brand: brand,
    );
    car.validateFields();
    return car;
  }

  /// Cross-field and numeric validation for a car record.
  void validateFields() {
    _requireMileRange(odometerMiles, 'odometerMiles');
    final oilData = oil;
    if (oilData != null) {
      _requireMileRange(oilData.mileageAtChange, 'oil.mileageAtChange');
      if (odometerMiles < oilData.mileageAtChange) {
        throw const FormatException('Odometer is below the oil-change reading');
      }
    }
    final ins = insurance;
    if (ins != null) {
      _requirePositiveRange(ins.allowanceMiles, 'insurance.allowanceMiles');
      _requireMileRange(ins.periodStartMileage, 'insurance.periodStartMileage');
      if (odometerMiles < ins.periodStartMileage) {
        throw const FormatException(
          'Odometer is below the insurance start reading',
        );
      }
      if (dayNumber(ins.periodEnd) <= dayNumber(ins.periodStart)) {
        throw const FormatException('Insurance period end must be after start');
      }
    }
  }

  /// Validation helpers used by forms. Throw [FormatException] on failure.
  static int parseMiles(String input) {
    final cleaned = input.replaceAll(',', '').replaceAll(' ', '').trim();
    if (cleaned.isEmpty) {
      throw const FormatException('Miles are required');
    }
    final value = int.tryParse(cleaned);
    if (value == null) {
      final big = BigInt.tryParse(cleaned);
      if (big != null) {
        if (big < BigInt.zero) {
          throw const FormatException('Miles cannot be negative');
        }
        throw const FormatException('Miles cannot exceed 9,999,999');
      }
      throw const FormatException('Miles must be a whole number');
    }
    if (value < 0) {
      throw const FormatException('Miles cannot be negative');
    }
    if (value > maxMiles) {
      throw const FormatException('Miles cannot exceed 9,999,999');
    }
    return value;
  }

  static DateTime parseDateDmy(String input) {
    final s = input.trim();
    final parts = s.split('/');
    if (parts.length != 3) {
      throw const FormatException('Date must be DD/MM/YYYY');
    }
    final d = int.tryParse(parts[0]);
    final mo = int.tryParse(parts[1]);
    final y = int.tryParse(parts[2]);
    if (d == null || mo == null || y == null) {
      throw const FormatException('Date must be DD/MM/YYYY');
    }
    final dt = DateTime.tryParse(
      '${y.toString().padLeft(4, '0')}-${mo.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}',
    );
    if (dt == null) {
      throw const FormatException('Invalid date');
    }
    // ensure round-trip (rejects 31/02 etc.)
    if (dt.day != d || dt.month != mo || dt.year != y) {
      throw const FormatException('Invalid date');
    }
    return DateTime(dt.year, dt.month, dt.day);
  }

  static void requireInsuranceValid(
    int allowance,
    DateTime start,
    DateTime end,
  ) {
    if (allowance <= 0) {
      throw const FormatException('Allowance must be above zero');
    }
    if (dayNumber(end) <= dayNumber(start)) {
      throw const FormatException('Insurance end must be after start');
    }
  }
}

/// The whole data model: ordered cars, selected canonical identity and the
/// root revision counter. Live files also carry `type: "live"`.
class AppData {
  static const int knownSchemaVersion = 2;
  static const String liveType = 'live';
  static const String backupType = 'backup';

  final List<CarData> cars;
  final String? selected;
  final int dataRevision;

  AppData({
    required List<CarData> cars,
    required this.selected,
    required this.dataRevision,
  }) : cars = List<CarData>.unmodifiable(cars);

  factory AppData.empty() =>
      AppData(cars: const <CarData>[], selected: null, dataRevision: 0);

  /// Wraps one car as the selected entry (convenience for callers/tests).
  factory AppData.single(CarData car, {int dataRevision = 0}) {
    final normalized = CarData.fromJson(car.toJson());
    final app = AppData(
      cars: <CarData>[normalized],
      selected: normalized.canonicalPlate,
      dataRevision: dataRevision,
    );
    app.validateInvariants();
    return app;
  }

  CarData? get selectedCar {
    final id = selected;
    if (id == null) return null;
    for (final car in cars) {
      if (car.canonicalPlate == id) return car;
    }
    return null;
  }

  CarData? carWithCanonical(String canonical) {
    for (final car in cars) {
      if (car.canonicalPlate == canonical) return car;
    }
    return null;
  }

  bool get isEmpty => cars.isEmpty;

  AppData copyWith({
    List<CarData>? cars,
    String? selected,
    bool clearSelected = false,
    int? dataRevision,
  }) {
    return AppData(
      cars: cars ?? this.cars,
      selected: clearSelected ? null : (selected ?? this.selected),
      dataRevision: dataRevision ?? this.dataRevision,
    );
  }

  void validateInvariants() {
    if (dataRevision < 0 || dataRevision > maxDataRevision) {
      throw const FormatException(
        'dataRevision must be between 0 and 999,999,999',
      );
    }
    if (cars.length > maxCars) {
      throw const FormatException('At most 3 cars are allowed');
    }
    final seen = <String>{};
    for (final car in cars) {
      final plate = PlateNumber.normalize(car.plate);
      final canonical = PlateNumber.canonicalOf(plate);
      if (!seen.add(canonical)) {
        throw const FormatException('Duplicate plate');
      }
      car.validateFields();
    }
    if (cars.isEmpty) {
      if (selected != null) {
        throw const FormatException(
          'selected must be null when there are no cars',
        );
      }
    } else {
      final sel = selected;
      if (sel == null) {
        throw const FormatException('selected must name a car');
      }
      if (!seen.contains(sel)) {
        throw const FormatException('selected plate is not in the list');
      }
    }
  }

  int _nextRevision() {
    if (dataRevision >= maxDataRevision) {
      throw const FormatException('dataRevision cannot exceed 999,999,999');
    }
    return dataRevision + 1;
  }

  /// Returns the reason the raw plate cannot be added, or null when valid.
  PlateIssue? validateNewPlate(String raw, {bool allowTrailingSpace = false}) {
    final check = PlateNumber.checkInput(
      raw,
      allowTrailingSpace: allowTrailingSpace,
    );
    if (check.issue != null) return check.issue;
    final canonical = check.canonical!;
    if (cars.any((car) => car.canonicalPlate == canonical)) {
      return PlateIssue.duplicate;
    }
    if (cars.length >= maxCars) return PlateIssue.maxCarsReached;
    return null;
  }

  /// Adds a car with only its plate; the first car becomes selected.
  AppData addCar(String rawPlate) {
    final display = PlateNumber.normalize(rawPlate);
    final canonical = PlateNumber.canonicalOf(display);
    if (cars.any((car) => car.canonicalPlate == canonical)) {
      throw FormatException(PlateIssue.duplicate.message);
    }
    if (cars.length >= maxCars) {
      throw FormatException(PlateIssue.maxCarsReached.message);
    }
    final nextCars = <CarData>[...cars, CarData.blank(display)];
    final nextSelected = cars.isEmpty ? canonical : selected;
    final next = AppData(
      cars: nextCars,
      selected: nextSelected,
      dataRevision: _nextRevision(),
    );
    next.validateInvariants();
    return next;
  }

  /// Edits the figures of the car identified by [canonical]. The plate
  /// identity cannot change here; display-only correction uses [correctPlate].
  AppData updateCar(String canonical, CarData Function(CarData car) transform) {
    final index = cars.indexWhere((car) => car.canonicalPlate == canonical);
    if (index < 0) {
      throw const FormatException('That car is no longer available');
    }
    final oldCar = cars[index];
    final transformed = transform(oldCar);
    if (PlateNumber.canonicalOf(PlateNumber.normalize(transformed.plate)) !=
        canonical) {
      throw const FormatException('Plate identity cannot change here');
    }
    final normalized = CarData.fromJson(transformed.toJson());
    if (_carsEqual(oldCar, normalized)) return this;
    final nextCars = <CarData>[...cars];
    nextCars[index] = normalized;
    final next = AppData(
      cars: nextCars,
      selected: selected,
      dataRevision: _nextRevision(),
    );
    next.validateInvariants();
    return next;
  }

  /// Corrects a plate. Same-canonical display changes keep dataRevision and
  /// selection identity; canonical changes increment dataRevision and update
  /// the selected identity when needed while preserving order and figures.
  AppData correctPlate(String oldCanonical, String newRawPlate) {
    final index = cars.indexWhere((car) => car.canonicalPlate == oldCanonical);
    if (index < 0) {
      throw const FormatException('That car is no longer available');
    }
    final oldCar = cars[index];
    final display = PlateNumber.normalize(newRawPlate);
    final canonical = PlateNumber.canonicalOf(display);
    if (canonical == oldCanonical) {
      if (display == oldCar.plate) return this;
      final nextCars = <CarData>[...cars];
      nextCars[index] = oldCar.copyWith(plate: display);
      final next = AppData(
        cars: nextCars,
        selected: selected,
        dataRevision: dataRevision,
      );
      next.validateInvariants();
      return next;
    }
    if (cars.any((car) => car.canonicalPlate == canonical)) {
      throw FormatException(PlateIssue.duplicate.message);
    }
    final nextCars = <CarData>[...cars];
    nextCars[index] = oldCar.copyWith(plate: display);
    final nextSelected = selected == oldCanonical ? canonical : selected;
    final next = AppData(
      cars: nextCars,
      selected: nextSelected,
      dataRevision: _nextRevision(),
    );
    next.validateInvariants();
    return next;
  }

  /// Deletes a car. Deleting the selected car selects the next in order, then
  /// the previous, then returns to forced zero when none remain.
  AppData deleteCar(String canonical) {
    final index = cars.indexWhere((car) => car.canonicalPlate == canonical);
    if (index < 0) {
      throw const FormatException('That car is no longer available');
    }
    final nextCars = <CarData>[...cars]..removeAt(index);
    String? nextSelected = selected;
    if (selected == canonical) {
      if (nextCars.isEmpty) {
        nextSelected = null;
      } else if (index < nextCars.length) {
        nextSelected = nextCars[index].canonicalPlate;
      } else {
        nextSelected = nextCars.last.canonicalPlate;
      }
    }
    final next = AppData(
      cars: nextCars,
      selected: nextSelected,
      dataRevision: _nextRevision(),
    );
    next.validateInvariants();
    return next;
  }

  /// Switches selection without increasing dataRevision.
  AppData selectCar(String canonical) {
    if (carWithCanonical(canonical) == null) {
      throw const FormatException('That car is no longer available');
    }
    if (selected == canonical) return this;
    final next = AppData(
      cars: cars,
      selected: canonical,
      dataRevision: dataRevision,
    );
    next.validateInvariants();
    return next;
  }

  /// Replaces all data from a backup and increments dataRevision.
  AppData restoreFromBackup(BackupData backup) {
    final next = AppData(
      cars: backup.data.cars,
      selected: backup.data.selected,
      dataRevision: _nextRevision(),
    );
    next.validateInvariants();
    return next;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'schemaVersion': knownSchemaVersion,
    'type': liveType,
    'selected': selected,
    'dataRevision': dataRevision,
    'cars': <Map<String, dynamic>>[for (final car in cars) car.toJson()],
  };

  static AppData fromLiveJson(Object? raw) {
    final m = _requireObject(raw, 'Live data');
    _requireExactKeys(m, const {
      'schemaVersion',
      'type',
      'selected',
      'dataRevision',
      'cars',
    }, 'Live data');
    final sv = _parseStrictInt(m['schemaVersion'], 'schemaVersion');
    if (sv != knownSchemaVersion) {
      throw FormatException('Unsupported schema version $sv');
    }
    if (m['type'] != liveType) {
      throw const FormatException('Data file is not a live data file');
    }
    final revision = m['dataRevision'];
    if (revision is! int) {
      throw const FormatException('dataRevision must be an integer');
    }
    if (revision < 0 || revision > maxDataRevision) {
      throw const FormatException(
        'dataRevision must be between 0 and 999,999,999',
      );
    }
    final parsed = _parseCarsAndSelected(m);
    final app = AppData(
      cars: parsed.cars,
      selected: parsed.selected,
      dataRevision: revision,
    );
    app.validateInvariants();
    return app;
  }
}

/// A backup file: same ordered cars and selection, type `"backup"` and
/// `exportedAt` instead of `dataRevision`.
class BackupData {
  static const String oldFormatMessage =
      'This backup is in an old format and cannot be restored.';
  static const String futureFormatMessage =
      'This backup was created by a newer version of My Car and cannot be restored.';

  final AppData data;
  final String exportedAt;

  BackupData._(this.data, this.exportedAt);

  factory BackupData({
    required AppData data,
    required String exportedAt,
    DateTime? now,
  }) {
    final canonical = AppData.fromLiveJson(data.toJson());
    final timestamp = _normalizeBackupExportedAt(exportedAt, now: now);
    return BackupData._(canonical, timestamp);
  }

  /// Formats an instant as the canonical UTC export timestamp.
  static String formatExportedAt(DateTime instant) {
    final u = instant.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    String three(int n) => n.toString().padLeft(3, '0');
    final year = u.year.toString().padLeft(4, '0');
    return '$year-${two(u.month)}-${two(u.day)}T'
        '${two(u.hour)}:${two(u.minute)}:${two(u.second)}.'
        '${three(u.millisecond)}Z';
  }

  /// UTC filename with milliseconds so backups never collide within a second.
  static String fileNameFor(DateTime instant) {
    final u = instant.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    String three(int n) => n.toString().padLeft(3, '0');
    final year = u.year.toString().padLeft(4, '0');
    return 'mycar-backup-$year${two(u.month)}${two(u.day)}-'
        '${two(u.hour)}${two(u.minute)}${two(u.second)}.'
        '${three(u.millisecond)}Z.json';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'schemaVersion': AppData.knownSchemaVersion,
    'type': AppData.backupType,
    'exportedAt': exportedAt,
    'selected': data.selected,
    'cars': <Map<String, dynamic>>[for (final car in data.cars) car.toJson()],
  };

  static BackupData fromJson(Object? raw, {DateTime? now}) {
    final m = _requireObject(raw, 'Backup');
    if (m.containsKey('schemaVersion')) {
      final rawSchema = m['schemaVersion'];
      if (rawSchema is double &&
          rawSchema.isFinite &&
          rawSchema > AppData.knownSchemaVersion &&
          rawSchema == rawSchema.truncateToDouble() &&
          rawSchema <= 9007199254740992) {
        throw const FormatException(futureFormatMessage);
      }
      final sv = _parseStrictInt(rawSchema, 'schemaVersion');
      if (sv == 1) {
        throw const FormatException(oldFormatMessage);
      }
      if (sv > AppData.knownSchemaVersion) {
        throw const FormatException(futureFormatMessage);
      }
      if (sv != AppData.knownSchemaVersion) {
        throw FormatException('Unsupported backup schema version $sv');
      }
    }
    if (m.containsKey('type') && m['type'] != AppData.backupType) {
      throw const FormatException('This file is not a My Car backup');
    }
    _requireExactKeys(m, const {
      'schemaVersion',
      'type',
      'exportedAt',
      'selected',
      'cars',
    }, 'Backup');
    final exported = _normalizeBackupExportedAt(m['exportedAt'], now: now);
    final parsed = _parseCarsAndSelected(m);
    final data = AppData(
      cars: parsed.cars,
      selected: parsed.selected,
      dataRevision: 0,
    );
    data.validateInvariants();
    final canonical = AppData.fromLiveJson(data.toJson());
    return BackupData._(canonical, exported);
  }
}

final RegExp _backupExportedAtPattern = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,3}))?(Z|[+-]\d{2}:\d{2})$',
);

String _normalizeBackupExportedAt(Object? raw, {DateTime? now}) {
  if (raw is! String) {
    throw const FormatException('The backup export date is invalid.');
  }
  final match = _backupExportedAtPattern.firstMatch(raw);
  if (match == null) {
    throw const FormatException(
      'The backup export date must be a date and time with a time zone.',
    );
  }
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final hour = int.parse(match.group(4)!);
  final minute = int.parse(match.group(5)!);
  final second = int.parse(match.group(6)!);
  final millis = match.group(7) == null
      ? 0
      : int.parse(match.group(7)!.padRight(3, '0'));
  final zone = match.group(8)!;
  if (year < 1 ||
      month < 1 ||
      month > 12 ||
      day < 1 ||
      day > 31 ||
      hour > 23 ||
      minute > 59 ||
      second > 59) {
    throw const FormatException(
      'The backup export date is not a valid date and time.',
    );
  }
  final base = DateTime.utc(year, month, day, hour, minute, second, millis);
  if (base.year != year ||
      base.month != month ||
      base.day != day ||
      base.hour != hour ||
      base.minute != minute ||
      base.second != second) {
    throw const FormatException(
      'The backup export date is not a valid date and time.',
    );
  }
  var offsetMinutes = 0;
  if (zone != 'Z') {
    final sign = zone[0] == '+' ? 1 : -1;
    final offsetHours = int.parse(zone.substring(1, 3));
    final offsetMins = int.parse(zone.substring(4, 6));
    if (offsetHours > 23 || offsetMins > 59) {
      throw const FormatException('The backup export date has an invalid time zone.');
    }
    offsetMinutes = sign * (offsetHours * 60 + offsetMins);
  }
  final utc = base.subtract(Duration(minutes: offsetMinutes));
  if (utc.year < 1 || utc.year > 9999) {
    throw const FormatException(
      'The backup export date is not a valid date and time.',
    );
  }
  final reference = (now ?? DateTime.now()).toUtc();
  if (utc.isAfter(reference)) {
    throw const FormatException('The backup export date is in the future.');
  }
  return BackupData.formatExportedAt(utc);
}

/// One regression warning from the written restore direction table.
enum RestoreWarningKind {
  odometerLower,
  oilMileageLower,
  oilDateEarlier,
  oilRemoved,
  insuranceAllowanceLower,
  insuranceStartMileageLower,
  insuranceStartLater,
  insuranceEndEarlier,
  insuranceRemoved,
  motEarlier,
  motRemoved,
  permitEarlier,
  permitRemoved,
}

class RestoreWarning {
  final String canonical;
  final String plate;
  final RestoreWarningKind kind;

  const RestoreWarning(this.canonical, this.plate, this.kind);

  String get message => switch (kind) {
    RestoreWarningKind.odometerLower =>
      '$plate: backup odometer is lower than current.',
    RestoreWarningKind.oilMileageLower =>
      '$plate: backup oil mileage at change is lower than current.',
    RestoreWarningKind.oilDateEarlier =>
      '$plate: backup oil last-change date is earlier than current.',
    RestoreWarningKind.oilRemoved =>
      '$plate: backup removes the current oil record.',
    RestoreWarningKind.insuranceAllowanceLower =>
      '$plate: backup insurance allowance is lower than current.',
    RestoreWarningKind.insuranceStartMileageLower =>
      '$plate: backup insurance start mileage is lower than current.',
    RestoreWarningKind.insuranceStartLater =>
      '$plate: backup insurance period start date is later than current.',
    RestoreWarningKind.insuranceEndEarlier =>
      '$plate: backup insurance period end date is earlier than current.',
    RestoreWarningKind.insuranceRemoved =>
      '$plate: backup removes the current insurance record.',
    RestoreWarningKind.motEarlier =>
      '$plate: backup MOT renewal date is earlier than current.',
    RestoreWarningKind.motRemoved =>
      '$plate: backup removes the current MOT renewal date.',
    RestoreWarningKind.permitEarlier =>
      '$plate: backup Permit renewal date is earlier than current.',
    RestoreWarningKind.permitRemoved =>
      '$plate: backup removes the current Permit renewal date.',
  };
}

/// Single written direction table for restore regression warnings.
List<RestoreWarning> restoreRegressionWarnings(
  BackupData backup,
  AppData current,
) {
  final warnings = <RestoreWarning>[];
  void add(CarData car, RestoreWarningKind kind) {
    warnings.add(RestoreWarning(car.canonicalPlate, car.plate, kind));
  }

  for (final b in backup.data.cars) {
    final c = current.carWithCanonical(b.canonicalPlate);
    if (c == null) continue;
    if (b.odometerMiles < c.odometerMiles) {
      add(b, RestoreWarningKind.odometerLower);
    }
    final bo = b.oil;
    final co = c.oil;
    if (bo != null && co != null) {
      if (bo.mileageAtChange < co.mileageAtChange) {
        add(b, RestoreWarningKind.oilMileageLower);
      }
      if (dayNumber(bo.lastChangeDate) < dayNumber(co.lastChangeDate)) {
        add(b, RestoreWarningKind.oilDateEarlier);
      }
    } else if (bo == null && co != null) {
      add(b, RestoreWarningKind.oilRemoved);
    }
    final bi = b.insurance;
    final ci = c.insurance;
    if (bi != null && ci != null) {
      if (bi.allowanceMiles < ci.allowanceMiles) {
        add(b, RestoreWarningKind.insuranceAllowanceLower);
      }
      if (bi.periodStartMileage < ci.periodStartMileage) {
        add(b, RestoreWarningKind.insuranceStartMileageLower);
      }
      if (dayNumber(bi.periodStart) > dayNumber(ci.periodStart)) {
        add(b, RestoreWarningKind.insuranceStartLater);
      }
      if (dayNumber(bi.periodEnd) < dayNumber(ci.periodEnd)) {
        add(b, RestoreWarningKind.insuranceEndEarlier);
      }
    } else if (bi == null && ci != null) {
      add(b, RestoreWarningKind.insuranceRemoved);
    }
    final bm = b.motRenewal;
    final cm = c.motRenewal;
    if (bm == null) {
      if (cm != null) add(b, RestoreWarningKind.motRemoved);
    } else if (cm != null && dayNumber(bm) < dayNumber(cm)) {
      add(b, RestoreWarningKind.motEarlier);
    }
    final bp = b.permitRenewal;
    final cp = c.permitRenewal;
    if (bp == null) {
      if (cp != null) add(b, RestoreWarningKind.permitRemoved);
    } else if (cp != null && dayNumber(bp) < dayNumber(cp)) {
      add(b, RestoreWarningKind.permitEarlier);
    }
  }
  return warnings;
}

// ---------- storage ----------

const String _previousGenerationNotice =
    'Your saved data was missing or damaged. The data went back one step to the previous save.';

class DataStore {
  final Directory baseDir;

  DataStore(this.baseDir);

  static int _tmpCounter = 0;
  static final Map<String, Future<void>> _pendingSaves =
      <String, Future<void>>{};
  String? _loadNotice;

  /// User-facing notice from the last [load], when the previous generation
  /// had to be used. Null after a normal load.
  String? get loadNotice => _loadNotice;

  File get _file => File('${baseDir.path}/data.json');
  File get _previousFile => File('${baseDir.path}/data.prev.json');

  /// Rename seam kept overridable so tests can simulate a crash at any step.
  Future<void> renameFile(File source, File destination) =>
      source.rename(destination.path);

  Future<AppData> load() async {
    _loadNotice = null;
    await _waitForPendingSaves();
    final original = _file;
    if (await original.exists()) {
      Object? failure;
      StackTrace? failureStack;
      var futureVersion = false;
      try {
        final text = await original.readAsString();
        final decoded = jsonDecode(text);
        final sv = _schemaVersionOf(decoded);
        if (sv == 1) {
          // Known old format: forced zero, file untouched until first save.
          await _cleanupTemporaries();
          return AppData.empty();
        }
        if (sv != null && sv > AppData.knownSchemaVersion) {
          futureVersion = true;
          failure = FormatException('Unsupported schema version $sv');
          failureStack = StackTrace.current;
        } else if (sv == AppData.knownSchemaVersion) {
          try {
            final data = AppData.fromLiveJson(decoded);
            await _cleanupTemporaries();
            return data;
          } catch (e, st) {
            failure = e;
            failureStack = st;
          }
        } else {
          failure = const FormatException('Saved data file is not valid');
          failureStack = StackTrace.current;
        }
      } catch (e, st) {
        failure = e;
        failureStack = st;
      }
      if (futureVersion) {
        Error.throwWithStackTrace(failure, failureStack);
      }
      // Corrupt or unclassifiable original: keep it under a dated name and
      // fall back to the previous generation when that file is valid.
      final previous = await _readPreviousGeneration();
      if (previous != null) {
        await _archiveFile(original);
        _loadNotice = _previousGenerationNotice;
        await _cleanupTemporaries();
        return previous;
      }
      Error.throwWithStackTrace(failure, failureStack);
    }
    if (await _previousFile.exists()) {
      // No original: load the previous generation; orphan temporary recovery
      // is cancelled while a previous generation exists.
      final previous = await _readPreviousGeneration();
      if (previous == null) {
        throw const FormatException('Previous data file is not valid');
      }
      _loadNotice = _previousGenerationNotice;
      await _cleanupTemporaries();
      return previous;
    }
    final orphan = await _findOrphanTemp();
    if (orphan == null) {
      await _cleanupTemporaries();
      return AppData.empty();
    }
    // Validate before promoting the orphan so a damaged temp file surfaces as
    // a load error and neither file is deleted.
    final text = await orphan.readAsString();
    final decoded = jsonDecode(text);
    final sv = _schemaVersionOf(decoded);
    if (sv != AppData.knownSchemaVersion) {
      if (sv != null && sv > AppData.knownSchemaVersion) {
        throw FormatException('Unsupported schema version $sv');
      }
      throw const FormatException('Orphaned temporary data file is not valid');
    }
    final data = AppData.fromLiveJson(decoded);
    await renameFile(orphan, original);
    await _cleanupTemporaries();
    return data;
  }

  Future<AppData?> _readPreviousGeneration() async {
    final previous = _previousFile;
    if (!await previous.exists()) return null;
    try {
      final text = await previous.readAsString();
      final decoded = jsonDecode(text);
      if (_schemaVersionOf(decoded) != AppData.knownSchemaVersion) return null;
      return AppData.fromLiveJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<AppData?> _readValidLiveFile(File file) async {
    try {
      final text = await file.readAsString();
      final decoded = jsonDecode(text);
      if (_schemaVersionOf(decoded) != AppData.knownSchemaVersion) return null;
      return AppData.fromLiveJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> _cleanupTemporaries() async {
    if (!await baseDir.exists()) return;
    try {
      await for (final entity in baseDir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = _baseName(entity.path);
        if (name == 'data.json.tmp' || name.startsWith('data.json.tmp.')) {
          try {
            await entity.delete();
          } catch (_) {
            // A leftover temporary must never turn a successful load into an
            // error.
          }
        }
      }
    } catch (_) {
      // Cleaning stale temporaries is best effort during loading.
    }
  }

  int? _schemaVersionOf(Object? decoded) {
    if (decoded is! Map) return null;
    final sv = decoded['schemaVersion'];
    if (sv is int) return sv;
    if (sv is double &&
        sv.isFinite &&
        sv > AppData.knownSchemaVersion &&
        sv == sv.truncateToDouble() &&
        sv <= 9007199254740992) {
      return sv.toInt();
    }
    return null;
  }

  Future<File?> _findOrphanTemp({String? excludePath}) async {
    if (!await baseDir.exists()) {
      return null;
    }
    final candidates = <File>[];
    await for (final entity in baseDir.list(followLinks: false)) {
      if (entity is! File) continue;
      if (excludePath != null &&
          _baseName(entity.path) == _baseName(excludePath)) {
        continue;
      }
      final name = _baseName(entity.path);
      if (name == 'data.json.tmp' || name.startsWith('data.json.tmp.')) {
        candidates.add(entity);
      }
    }
    if (candidates.isEmpty) {
      return null;
    }
    var newest = candidates.first;
    var newestTime = await newest.lastModified();
    for (final candidate in candidates.skip(1)) {
      final time = await candidate.lastModified();
      if (time.isAfter(newestTime)) {
        newest = candidate;
        newestTime = time;
      }
    }
    return newest;
  }

  String _baseName(String path) {
    final slash = path.lastIndexOf('/');
    final backslash = path.lastIndexOf('\\');
    final index = slash > backslash ? slash : backslash;
    return index < 0 ? path : path.substring(index + 1);
  }

  String get _queueKey {
    final path = baseDir.absolute.path;
    return Platform.isWindows ? path.toLowerCase() : path;
  }

  Future<void> _waitForPendingSaves() async {
    final pending = _pendingSaves[_queueKey];
    if (pending != null) await pending;
  }

  Future<void> save(AppData data) async {
    // Validate and canonicalize the exact document before touching disk so a
    // file the app cannot load, or an unnormalized value, is never written.
    final canonical = AppData.fromLiveJson(data.toJson()).toJson();
    final encoded = jsonEncode(canonical);
    final key = _queueKey;
    final previous = _pendingSaves[key] ?? Future<void>.value();
    final operation = previous.then((_) => _write(canonical, encoded));
    final tail = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _pendingSaves[key] = tail;
    try {
      await operation;
    } finally {
      if (identical(_pendingSaves[key], tail)) {
        await tail;
      }
      if (identical(_pendingSaves[key], tail)) {
        _pendingSaves.remove(key);
      }
    }
  }

  Future<void> _ensureWritable(File file) async {
    final handle = await file.open(mode: FileMode.append);
    await handle.close();
  }

  bool _sameCarsAndRevision(AppData existing, Map<String, dynamic> canonical) {
    if (existing.dataRevision != canonical['dataRevision']) return false;
    return jsonEncode(existing.toJson()['cars']) ==
        jsonEncode(canonical['cars']);
  }

  Future<void> _restoreArchive(File archive, File destination) async {
    try {
      if (await archive.exists() && !await destination.exists()) {
        await renameFile(archive, destination);
      }
    } catch (_) {
      // Keep the original write failure; a failed rollback leaves the archive
      // in place so the data is still preserved.
    }
  }

  Future<void> _write(Map<String, dynamic> canonical, String encoded) async {
    await baseDir.create(recursive: true);
    final tmpName =
        '${_file.path}.tmp.$pid.${DateTime.now().microsecondsSinceEpoch}.${_tmpCounter++}';
    final tmp = File(tmpName);
    File? archivedOriginal;
    File? archivedPrevious;
    File? archivedOrphan;
    String? archivedOrphanPath;
    var rotated = false;
    try {
      await tmp.writeAsString(encoded, flush: true);
      final original = _file;
      if (await original.exists()) {
        final existing = await _readValidLiveFile(original);
        if (existing == null) {
          // Old or corrupt original: kept dated, never enters rotation.
          archivedOriginal = await _archiveFile(original);
        } else {
          await _ensureWritable(original);
          if (!_sameCarsAndRevision(existing, canonical)) {
            // Move the original itself to previous generation before install.
            await renameFile(original, _previousFile);
            rotated = true;
          }
        }
      } else if (await _previousFile.exists()) {
        // An unreadable previous generation caused a loading error; keep it
        // dated instead of erasing it when the new state is installed. A
        // valid previous generation stays in place after a fallback.
        if (await _readValidLiveFile(_previousFile) == null) {
          archivedPrevious = await _archiveFile(_previousFile);
        }
      } else {
        final orphan = await _findOrphanTemp(excludePath: tmp.path);
        if (orphan != null && await _readValidLiveFile(orphan) == null) {
          archivedOrphanPath = orphan.path;
          archivedOrphan = await _archiveFile(orphan);
        }
      }
      try {
        await renameFile(tmp, original);
      } catch (_) {
        if (rotated) {
          await _restoreArchive(_previousFile, original);
        } else if (archivedOriginal != null) {
          await _restoreArchive(archivedOriginal, original);
        } else if (archivedPrevious != null) {
          await _restoreArchive(archivedPrevious, _previousFile);
        } else if (archivedOrphan != null && archivedOrphanPath != null) {
          await _restoreArchive(archivedOrphan, File(archivedOrphanPath));
        }
        rethrow;
      }
    } catch (_) {
      try {
        if (await tmp.exists()) {
          await tmp.delete();
        }
      } catch (_) {
        // Keep the original write failure; never mask it with cleanup errors.
      }
      rethrow;
    }
  }

  Future<File> _archiveFile(File file) async {
    final now = DateTime.now().toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    String three(int n) => n.toString().padLeft(3, '0');
    final stamp =
        '${now.year.toString().padLeft(4, '0')}${two(now.month)}${two(now.day)}'
        '-${two(now.hour)}${two(now.minute)}${two(now.second)}.${three(now.millisecond)}';
    var archive = File('${baseDir.path}/data.archive-$stamp.json');
    var suffix = 1;
    while (await archive.exists()) {
      archive = File('${baseDir.path}/data.archive-$stamp-$suffix.json');
      suffix++;
    }
    await renameFile(file, archive);
    return archive;
  }
}

// ---------- helpers ----------

int dayNumber(DateTime d) => DateTime.utc(
  d.year,
  d.month,
  d.day,
).difference(DateTime.utc(1970, 1, 1)).inDays;

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? _parseIsoDateOrNull(Object? v, String field) {
  if (v == null) return null;
  if (v is! String) {
    throw FormatException('$field must be a string');
  }
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v)) {
    throw FormatException('$field must be YYYY-MM-DD');
  }
  final d = DateTime.tryParse(v);
  if (d == null) {
    throw FormatException('$field is not a valid date');
  }
  if (_iso(d) != v) {
    throw FormatException('$field is not a valid date');
  }
  return DateTime(d.year, d.month, d.day);
}

DateTime _parseIsoDate(Object? v, String field) {
  final d = _parseIsoDateOrNull(v, field);
  if (d == null) {
    throw FormatException('$field is required');
  }
  return d;
}

Map<String, dynamic> _requireObject(Object? raw, String context) {
  if (raw is! Map) {
    throw FormatException('$context must be an object');
  }
  for (final key in raw.keys) {
    if (key is! String) {
      throw FormatException('$context must use string keys');
    }
  }
  return Map<String, dynamic>.from(raw);
}

void _requireExactKeys(
  Map<String, dynamic> m,
  Set<String> expected,
  String context, {
  Set<String> optional = const <String>{},
}) {
  for (final key in m.keys) {
    if (!expected.contains(key) && !optional.contains(key)) {
      throw FormatException('$context has an unknown field: $key');
    }
  }
  for (final key in expected) {
    if (!m.containsKey(key)) {
      throw FormatException('$context is missing field: $key');
    }
  }
}

({List<CarData> cars, String? selected}) _parseCarsAndSelected(
  Map<String, dynamic> m,
) {
  final selectedRaw = m['selected'];
  if (selectedRaw != null && selectedRaw is! String) {
    throw const FormatException('selected must be a string or null');
  }
  final carsRaw = m['cars'];
  if (carsRaw is! List) {
    throw const FormatException('cars must be a list');
  }
  final cars = <CarData>[];
  for (final rawCar in carsRaw) {
    cars.add(CarData.fromJson(rawCar));
  }
  return (cars: cars, selected: selectedRaw as String?);
}

int _parseStrictInt(Object? v, String field) {
  if (v is! int) {
    throw FormatException('$field must be an integer');
  }
  return v;
}

int _parseNonNegInt(Object? v, String field) {
  if (v is! int) {
    throw FormatException('$field must be a whole number');
  }
  if (v < 0) {
    throw FormatException('$field cannot be negative');
  }
  if (v > maxMiles) {
    throw FormatException('$field cannot exceed 9,999,999');
  }
  return v;
}

int _parsePositiveInt(Object? v, String field) {
  final n = _parseNonNegInt(v, field);
  if (n <= 0) {
    throw FormatException('$field must be above zero');
  }
  return n;
}

void _requireMileRange(int value, String field) {
  if (value < 0) {
    throw FormatException('$field cannot be negative');
  }
  if (value > maxMiles) {
    throw FormatException('$field cannot exceed 9,999,999');
  }
}

void _requirePositiveRange(int value, String field) {
  if (value <= 0) {
    throw FormatException('$field must be above zero');
  }
  if (value > maxMiles) {
    throw FormatException('$field cannot exceed 9,999,999');
  }
}

bool _carsEqual(CarData a, CarData b) =>
    jsonEncode(a.toJson()) == jsonEncode(b.toJson());
