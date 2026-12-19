import 'dart:convert';
import 'dart:io';

/// Upper bound for any whole non-negative mileage value entered or stored.
/// Keeping every input at or below this bound keeps derived sums safely in
/// range: oil due <= 10,004,999 and insurance limit <= 19,999,998.
const int maxMiles = 9999999;

/// Maximum length of a stored number plate, measured in Unicode code points.
const int maxPlateLength = 24;

/// A date-only value. All dates in the app are dates only.

class OilData {
  final DateTime lastChangeDate;
  final int mileageAtChange;

  const OilData({
    required this.lastChangeDate,
    required this.mileageAtChange,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'lastChangeDate': _iso(lastChangeDate),
        'mileageAtChange': mileageAtChange,
      };

  static OilData fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Oil data must be an object');
    }
    final m = Map<String, dynamic>.from(raw);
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
    if (raw is! Map) {
      throw const FormatException('Insurance data must be an object');
    }
    final m = Map<String, dynamic>.from(raw);
    final allowance = _parsePositiveInt(m['allowanceMiles'], 'insurance.allowanceMiles');
    final startMiles = _parseNonNegInt(m['periodStartMileage'], 'insurance.periodStartMileage');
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

class CarData {
  static const int knownSchemaVersion = 1;

  final int schemaVersion;
  final String? exportedAt;
  final String? plateNumber;
  final int odometerMiles;
  final DateTime? odometerUpdated;
  final OilData? oil;
  final InsuranceData? insurance;
  final DateTime? motRenewal;
  final DateTime? permitRenewal;

  const CarData({
    required this.schemaVersion,
    required this.exportedAt,
    this.plateNumber,
    required this.odometerMiles,
    required this.odometerUpdated,
    required this.oil,
    required this.insurance,
    required this.motRenewal,
    required this.permitRenewal,
  });

  static CarData empty() => const CarData(
        schemaVersion: knownSchemaVersion,
        exportedAt: null,
        odometerMiles: 0,
        odometerUpdated: null,
        oil: null,
        insurance: null,
        motRenewal: null,
        permitRenewal: null,
      );

  CarData copyWith({
    int? schemaVersion,
    String? exportedAt,
    bool clearExportedAt = false,
    String? plateNumber,
    bool clearPlateNumber = false,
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
  }) {
    return CarData(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      exportedAt: clearExportedAt ? null : (exportedAt ?? this.exportedAt),
      plateNumber: clearPlateNumber ? null : (plateNumber ?? this.plateNumber),
      odometerMiles: odometerMiles ?? this.odometerMiles,
      odometerUpdated: clearOdometerUpdated ? null : (odometerUpdated ?? this.odometerUpdated),
      oil: clearOil ? null : (oil ?? this.oil),
      insurance: clearInsurance ? null : (insurance ?? this.insurance),
      motRenewal: clearMot ? null : (motRenewal ?? this.motRenewal),
      permitRenewal: clearPermit ? null : (permitRenewal ?? this.permitRenewal),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'schemaVersion': schemaVersion,
        'exportedAt': exportedAt,
        'plateNumber': plateNumber,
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
    if (raw is! Map) {
      throw const FormatException('Backup must be a JSON object');
    }
    final m = Map<String, dynamic>.from(raw);

    final sv = m['schemaVersion'];
    if (sv is! int) {
      throw const FormatException('schemaVersion must be an integer');
    }
    if (sv > knownSchemaVersion) {
      throw FormatException('Unsupported schema version $sv');
    }
    if (sv < 1) {
      throw FormatException('Unsupported schema version $sv');
    }

    final exportedAt = _parseIsoDateOrNull(m['exportedAt'], 'exportedAt');
    final plateNumber = normalizePlateNumber(m['plateNumber']);
    final odometer = _parseNonNegInt(m['odometerMiles'], 'odometerMiles');
    final updated = _parseIsoDateOrNull(m['odometerUpdated'], 'odometerUpdated');

    final oilRaw = m['oil'];
    final OilData? oil = oilRaw == null ? null : OilData.fromJson(oilRaw);

    final insRaw = m['insurance'];
    final InsuranceData? insurance = insRaw == null ? null : InsuranceData.fromJson(insRaw);

    // cross-field validation: odometer never below oil-change or insurance-start reading
    if (oil != null && odometer < oil.mileageAtChange) {
      throw const FormatException('Odometer is below the oil-change reading');
    }
    if (insurance != null && odometer < insurance.periodStartMileage) {
      throw const FormatException('Odometer is below the insurance start reading');
    }

    final renewalsRaw = m['renewals'];
    DateTime? mot;
    DateTime? permit;
    if (renewalsRaw != null) {
      if (renewalsRaw is! Map) {
        throw const FormatException('renewals must be an object');
      }
      final r = Map<String, dynamic>.from(renewalsRaw);
      mot = _parseIsoDateOrNull(r['mot'], 'renewals.mot');
      permit = _parseIsoDateOrNull(r['permit'], 'renewals.permit');
    }

    return CarData(
      schemaVersion: sv,
      exportedAt: exportedAt == null ? null : _iso(exportedAt),
      plateNumber: plateNumber,
      odometerMiles: odometer,
      odometerUpdated: updated,
      oil: oil,
      insurance: insurance,
      motRenewal: mot,
      permitRenewal: permit,
    );
  }

  /// Normalizes and validates the optional number plate.
  ///
  /// A missing or null value is unset. Non-string JSON values and raw control
  /// characters are rejected before trimming; outer whitespace is trimmed and
  /// an empty result clears the plate. Internal spacing, dashes, case and
  /// non-ASCII letters are preserved. Length is limited in Unicode code points.
  static String? normalizePlateNumber(Object? raw) {
    if (raw == null) return null;
    if (raw is! String) {
      throw const FormatException('Number plate must be a string');
    }
    for (final unit in raw.codeUnits) {
      if (unit <= 0x1f || unit == 0x7f) {
        throw const FormatException('Number plate must be a single line');
      }
    }
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.runes.length > maxPlateLength) {
      throw const FormatException('Number plate cannot exceed 24 characters');
    }
    return trimmed;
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
        '${y.toString().padLeft(4, '0')}-${mo.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}');
    if (dt == null) {
      throw const FormatException('Invalid date');
    }
    // ensure round-trip (rejects 31/02 etc.)
    if (dt.day != d || dt.month != mo || dt.year != y) {
      throw const FormatException('Invalid date');
    }
    return DateTime(dt.year, dt.month, dt.day);
  }

  static void requireInsuranceValid(int allowance, DateTime start, DateTime end) {
    if (allowance <= 0) {
      throw const FormatException('Allowance must be above zero');
    }
    if (dayNumber(end) <= dayNumber(start)) {
      throw const FormatException('Insurance end must be after start');
    }
  }
}

// ---------- storage ----------

class DataStore {
  final Directory baseDir;

  DataStore(this.baseDir);

  static int _tmpCounter = 0;
  Future<void> _pendingSave = Future<void>.value();

  File get _file => File('${baseDir.path}/data.json');

  Future<CarData> load() async {
    final f = _file;
    if (await f.exists()) {
      final text = await f.readAsString();
      final decoded = jsonDecode(text);
      return CarData.fromJson(decoded);
    }
    final orphan = await _findOrphanTemp();
    if (orphan == null) {
      return CarData.empty();
    }
    // Validate before promoting the orphan so a damaged temp file surfaces as
    // a load error and neither file is deleted.
    final text = await orphan.readAsString();
    final decoded = jsonDecode(text);
    final data = CarData.fromJson(decoded);
    await orphan.rename(f.path);
    return data;
  }

  Future<File?> _findOrphanTemp() async {
    if (!await baseDir.exists()) {
      return null;
    }
    final candidates = <File>[];
    await for (final entity in baseDir.list(followLinks: false)) {
      if (entity is! File) continue;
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

  Future<void> save(CarData data) async {
    // Validate and canonicalize the exact document before touching disk so a
    // file the app cannot load, or an unnormalized value, is never written.
    final canonical = CarData.fromJson(data.toJson()).toJson();
    final previous = _pendingSave;
    final operation = previous.then((_) => _write(jsonEncode(canonical)));
    _pendingSave = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    await operation;
  }

  Future<void> _write(String encoded) async {
    await baseDir.create(recursive: true);
    final tmpName =
        '${_file.path}.tmp.$pid.${DateTime.now().microsecondsSinceEpoch}.${_tmpCounter++}';
    final tmp = File(tmpName);
    try {
      await tmp.writeAsString(encoded, flush: true);
      await tmp.rename(_file.path);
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
}

// ---------- helpers ----------

int dayNumber(DateTime d) => DateTime.utc(d.year, d.month, d.day)
    .difference(DateTime.utc(1970, 1, 1))
    .inDays;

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

int _parseNonNegInt(Object? v, String field) {
  if (v is String) {
    final n = int.tryParse(v);
    if (n != null) {
      if (n < 0) throw FormatException('$field cannot be negative');
      if (n > maxMiles) {
        throw FormatException('$field cannot exceed 9,999,999');
      }
      return n;
    }
    final big = BigInt.tryParse(v);
    if (big != null) {
      if (big < BigInt.zero) throw FormatException('$field cannot be negative');
      throw FormatException('$field cannot exceed 9,999,999');
    }
    throw FormatException('$field must be a whole number');
  }
  if (v is bool || v is! num) {
    throw FormatException('$field must be a whole number');
  }
  if (v is double) {
    if (!v.isFinite || v != v.truncateToDouble()) {
      throw FormatException('$field must be a whole number');
    }
  }
  if (v < 0) throw FormatException('$field cannot be negative');
  if (v > maxMiles) {
    throw FormatException('$field cannot exceed 9,999,999');
  }
  return v.toInt();
}

int _parsePositiveInt(Object? v, String field) {
  final n = _parseNonNegInt(v, field);
  if (n <= 0) {
    throw FormatException('$field must be above zero');
  }
  return n;
}
