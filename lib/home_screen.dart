import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'calc.dart';
import 'data.dart';
import 'storage.dart';

part 'ui_odometer_panel.dart';
part 'ui_oil_card.dart';
part 'ui_insurance_card.dart';
part 'ui_renewal_circles.dart';
part 'ui_shared.dart';
part 'ui_plate_page.dart';
part 'ui_dialog_frames.dart';
part 'ui_dialogs_forms.dart';
part 'ui_dialogs_settings.dart';
part 'ui_dialogs_brand.dart';
part 'ui_dialogs_data.dart';

String todayIso() {
  final now = DateTime.now();
  return '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
}

String _loadFailureMessage(Object error) {
  if (error is FormatException) {
    final msg = error.message.toString().trim();
    if (msg.startsWith('Unsupported schema version')) {
      return 'The saved data file was created by a newer version of My Car. It has not been changed. Retry, or restore a valid backup.';
    }
    return 'The saved data file is damaged or from a newer version. It has not been changed. Retry, or restore a valid backup.';
  }
  return 'The saved data file could not be opened. It has not been changed. Retry, or restore a valid backup.';
}

String _saveFailureMessage(Object error) {
  if (error is FormatException) {
    final msg = error.message.toString().trim();
    if (msg.isNotEmpty) return msg;
  }
  return 'Could not save your changes. Please try again.';
}

const String _staleCarMessage =
    'This car changed in the meantime. Close this form and try again.';
const String _missingCarMessage = 'That car is no longer available';

class _RestoreStaleException implements Exception {
  const _RestoreStaleException();
}

class HomeScreen extends StatefulWidget {
  final DataStore? store;
  final Future<String?> Function()? importBackup;
  final Future<bool> Function(String json, String name)? exportBackup;

  const HomeScreen({
    super.key,
    this.store,
    this.importBackup,
    this.exportBackup,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  AppData _data = AppData.empty();
  String? _optimisticSelected;
  bool _platePageOpen = false;
  int _switchRequest = 0;
  bool _loading = true;
  String? _loadError;
  _PersistenceStatus _persistence = _PersistenceStatus.loaded;
  bool _oilExpanded = false;
  bool _insExpanded = false;
  double _homeScrollOffset = 0;
  final ScrollController _homeScrollController = ScrollController();

  void _rememberHomeScroll() {
    if (_homeScrollController.hasClients) {
      _homeScrollOffset = _homeScrollController.offset;
    }
  }

  AppData get _visibleData {
    final optimistic = _optimisticSelected;
    if (optimistic == null || _data.carWithCanonical(optimistic) == null) {
      return _data;
    }
    return AppData(
      cars: _data.cars,
      selected: optimistic,
      dataRevision: _data.dataRevision,
    );
  }

  void _toggleOilExpanded() => setState(() => _oilExpanded = !_oilExpanded);
  void _toggleInsExpanded() => setState(() => _insExpanded = !_insExpanded);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _homeScrollController.addListener(_rememberHomeScroll);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _homeScrollController.removeListener(_rememberHomeScroll);
    _homeScrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() {});
    }
  }

  Future<DataStore> _dataStore() async => widget.store ?? await dataStore();

  Future<void> _load() async {
    if (!_loading && mounted) setState(() => _loading = true);
    try {
      await _saveQueue;
      final store = await _dataStore();
      final d = await store.load();
      final notice = store.loadNotice;
      if (!mounted) return;
      setState(() {
        _data = d;
        _optimisticSelected = null;
        _platePageOpen = false;
        _loadError = null;
        _persistence = _PersistenceStatus.loaded;
        _loading = false;
      });
      if (notice != null) {
        _snack(notice);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = _loadFailureMessage(e);
        _loading = false;
      });
    }
  }

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  Future<void> _saveQueue = Future<void>.value();

  Future<T> _enqueueOperation<T>(Future<T> Function() action) {
    final previous = _saveQueue;
    final current = previous.then((_) => action());
    _saveQueue = current.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return current;
  }

  Future<void> _enqueueSave(
    AppData Function(AppData current) transform, {
    bool allowWhileLoadError = false,
  }) {
    final previous = _saveQueue;
    final current = _runSave(previous, transform, allowWhileLoadError);
    _saveQueue = current.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return current;
  }

  Future<void> _runSave(
    Future<void> previous,
    AppData Function(AppData current) transform,
    bool allowWhileLoadError,
  ) async {
    await previous;
    if (_loadError != null && !allowWhileLoadError) {
      throw StateError('Saved data could not be loaded');
    }
    final next = transform(_data);
    try {
      final store = await _dataStore();
      await store.save(next);
    } catch (_) {
      if (mounted) setState(() => _persistence = _PersistenceStatus.failed);
      rethrow;
    }
    if (!mounted) return;
    setState(() {
      _data = next;
      if (_optimisticSelected != null && next.selected == _optimisticSelected) {
        _optimisticSelected = null;
      }
      _loadError = null;
      _persistence = _PersistenceStatus.saved;
    });
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? const Color(0xffd92d20) : null,
    ));
  }

  // ---------- forms ----------

  Future<void> _showSettings() async {
    if (_loadError != null) return;
    final visible = _visibleData;
    final selectedCar = visible.selectedCar;
    if (selectedCar == null) return;
    final action = await showDialog<_SettingsAction>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _SettingsDialog(
        selectedPlate: selectedCar.plate,
        selectedBrand: selectedCar.brand,
        carCount: visible.cars.length,
      ),
    );
    if (action == null || !mounted) return;
    if (action == _SettingsAction.numberPlate) {
      if (_loadError != null) return;
      setState(() => _platePageOpen = true);
    } else if (action == _SettingsAction.carBrand) {
      await _showCarBrand();
    } else if (action == _SettingsAction.updateReading) {
      await _showUpdateReading();
    } else if (action == _SettingsAction.oilChange) {
      await _showOilForm();
    } else if (action == _SettingsAction.insuranceAllowance) {
      await _showInsuranceForm();
    } else if (action == _SettingsAction.renewalDates) {
      await _showRenewalForm();
    } else if (action == _SettingsAction.yourData) {
      await _showYourData();
    }
  }

  Future<String?> _addPlate(String display) async {
    try {
      await _enqueueSave((current) => current.addCar(display));
      return null;
    } catch (e) {
      return _saveFailureMessage(e);
    }
  }

  void _verifyCarEditTarget(AppData current, String canonical, int revision) {
    if (current.carWithCanonical(canonical) == null) {
      throw const FormatException(_missingCarMessage);
    }
    if (current.dataRevision != revision) {
      throw const FormatException(_staleCarMessage);
    }
    if (current.cars.length > maxCars) {
      throw FormatException(PlateIssue.maxCarsReached.message);
    }
    final seen = <String>{};
    for (final car in current.cars) {
      if (!seen.add(car.canonicalPlate)) {
        throw FormatException(PlateIssue.duplicate.message);
      }
    }
  }

  Future<String?> _commitCarEdit({
    required String canonical,
    required int revision,
    required CarData Function(CarData car) transform,
  }) async {
    try {
      await _enqueueSave((current) {
        _verifyCarEditTarget(current, canonical, revision);
        return current.updateCar(canonical, transform);
      });
      return null;
    } catch (e) {
      return _saveFailureMessage(e);
    }
  }

  Future<String?> _saveCorrectPlate(
    String oldCanonical,
    int revision,
    String display,
  ) async {
    try {
      await _enqueueSave((current) {
        _verifyCarEditTarget(current, oldCanonical, revision);
        final check = PlateNumber.checkInput(display);
        if (!check.isValid) {
          throw FormatException(check.issue!.message);
        }
        final newCanonical = check.canonical!;
        if (newCanonical != oldCanonical &&
            current.cars.any((car) => car.canonicalPlate == newCanonical)) {
          throw FormatException(PlateIssue.duplicate.message);
        }
        return current.correctPlate(oldCanonical, display);
      });
      return null;
    } catch (e) {
      return _saveFailureMessage(e);
    }
  }

  ({CarData? car, int revision}) _latestCarSnapshot(String canonical) {
    return (car: _data.carWithCanonical(canonical), revision: _data.dataRevision);
  }

  Future<_PlateOpResult> _saveDeletePlate(
    String canonical,
    int revision,
  ) async {
    var deletedSelected = false;
    String? deletedPlate;
    try {
      await _enqueueSave((current) {
        _verifyCarEditTarget(current, canonical, revision);
        deletedSelected = current.selected == canonical;
        deletedPlate = current.carWithCanonical(canonical)?.plate;
        return current.deleteCar(canonical);
      });
      if (mounted && deletedSelected) {
        final nextPlate = _data.selectedCar?.plate;
        if (nextPlate != null) {
          _announce('Current plate $nextPlate');
        } else if (deletedPlate != null) {
          _announce('No cars left');
        }
      }
      return const _PlateOpResult.ok();
    } on FormatException catch (e) {
      final message = e.message.toString();
      return _PlateOpResult.failed(
        _saveFailureMessage(e),
        stale: message == _staleCarMessage,
      );
    } catch (e) {
      return _PlateOpResult.failed(_saveFailureMessage(e));
    }
  }

  void _announce(String message) {
    if (!mounted) return;
    final view = View.of(context);
    unawaited(
      SemanticsService.sendAnnouncement(
        view,
        message,
        TextDirection.ltr,
      ).catchError((Object _) {}),
    );
  }

  Future<void> _switchCar(String canonical) async {
    if (!mounted) return;
    final target = _data.carWithCanonical(canonical);
    if (target == null) return;
    if (_data.selected == canonical && _optimisticSelected == null) return;
    final targetPlate = target.plate;
    final request = ++_switchRequest;
    setState(() => _optimisticSelected = canonical);
    try {
      await _enqueueSave((current) => current.selectCar(canonical));
      if (!mounted || request != _switchRequest) return;
      setState(() {
        if (_optimisticSelected == canonical) _optimisticSelected = null;
      });
    } catch (_) {
      if (!mounted || request != _switchRequest) return;
      setState(() {
        if (_optimisticSelected == canonical) _optimisticSelected = null;
      });
      final savedPlate = _data.selectedCar?.plate ?? '';
      if (targetPlate != savedPlate) {
        _snack(
          'Could not switch to $targetPlate. Showing $savedPlate.',
          error: true,
        );
      }
    }
  }

  Future<void> _showCarChooser() async {
    final visible = _visibleData;
    if (visible.cars.length < 2) return;
    final chosen = await showDialog<String>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _CarChooserDialog(
        cars: visible.cars,
        selected: visible.selected,
      ),
    );
    if (chosen == null || !mounted) return;
    if (_visibleData.selected == chosen) return;
    await _switchCar(chosen);
  }

  Future<void> _selectFromPlatePage(String canonical) async {
    if (!mounted) return;
    final visible = _visibleData;
    if (visible.carWithCanonical(canonical) == null) return;
    final alreadySelected = visible.selected == canonical;
    setState(() => _platePageOpen = false);
    if (alreadySelected) return;
    await _switchCar(canonical);
  }

  void _onFirstPlateAdded() {
    if (!mounted) return;
    if (_platePageOpen) {
      setState(() => _platePageOpen = false);
    }
  }

  Future<void> _backFromPlatePage() async {
    if (!mounted || !_platePageOpen) return;
    if (_visibleData.cars.isEmpty) return;
    setState(() => _platePageOpen = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_loadError != null || _data.selectedCar == null) return;
      unawaited(_showSettings());
    });
  }

  Future<void> _showUpdateReading() async {
    if (_loadError != null) return;
    final visible = _visibleData;
    final car = visible.selectedCar;
    if (car == null) return;
    final canonical = car.canonicalPlate;
    final revision = _data.dataRevision;
    await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _UpdateReadingDialog(
        data: car,
        plate: car.plate,
        onSave: (newOdo) => _commitCarEdit(
          canonical: canonical,
          revision: revision,
          transform: (c) {
            final different = newOdo != c.odometerMiles;
            final updated = different ? _today : c.odometerUpdated;
            return c.copyWith(
              odometerMiles: newOdo,
              odometerUpdated: updated,
            );
          },
        ),
      ),
    );
  }

  Future<void> _showOilForm() async {
    if (_loadError != null) return;
    final visible = _visibleData;
    final car = visible.selectedCar;
    if (car == null) return;
    final canonical = car.canonicalPlate;
    final revision = _data.dataRevision;
    await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (_) => _OilChangeDialog(
        currentOdometer: car.odometerMiles,
        today: _today,
        oil: car.oil,
        plate: car.plate,
        onSave: (result) => _commitCarEdit(
          canonical: canonical,
          revision: revision,
          transform: (c) => c.copyWith(
            oil: OilData(
              lastChangeDate: result.date,
              mileageAtChange: result.mileageAtChange,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showInsuranceForm() async {
    if (_loadError != null) return;
    final visible = _visibleData;
    final car = visible.selectedCar;
    if (car == null) return;
    final canonical = car.canonicalPlate;
    final revision = _data.dataRevision;
    await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (_) => InsuranceSetupDialog(
        currentOdometer: car.odometerMiles,
        today: _today,
        insurance: car.insurance,
        plate: car.plate,
        onSave: (allowanceMiles, periodStartMileage, periodStart, periodEnd) =>
            _commitCarEdit(
          canonical: canonical,
          revision: revision,
          transform: (c) => c.copyWith(
            insurance: InsuranceData(
              allowanceMiles: allowanceMiles,
              periodStartMileage: periodStartMileage,
              periodStart: periodStart,
              periodEnd: periodEnd,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showRenewalForm() async {
    if (_loadError != null) return;
    final visible = _visibleData;
    final car = visible.selectedCar;
    if (car == null) return;
    final canonical = car.canonicalPlate;
    final revision = _data.dataRevision;
    await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _RenewalDatesDialog(
        today: _today,
        motRenewal: car.motRenewal,
        permitRenewal: car.permitRenewal,
        plate: car.plate,
        onSave: (result) => _commitCarEdit(
          canonical: canonical,
          revision: revision,
          transform: (c) {
            CarData newCar = c;
            if (result.motRenewal == null) {
              newCar = newCar.copyWith(clearMot: true);
            } else {
              newCar = newCar.copyWith(motRenewal: result.motRenewal);
            }
            if (result.permitRenewal == null) {
              newCar = newCar.copyWith(clearPermit: true);
            } else {
              newCar = newCar.copyWith(permitRenewal: result.permitRenewal);
            }
            return newCar;
          },
        ),
      ),
    );
  }

  Future<void> _showCarBrand() async {
    if (_loadError != null) return;
    final visible = _visibleData;
    final car = visible.selectedCar;
    if (car == null) return;
    final canonical = car.canonicalPlate;
    final revision = _data.dataRevision;
    await showDialog<_CarBrandResult>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _CarBrandDialog(
        brand: car.brand,
        plate: car.plate,
        onSave: (brand) => _commitCarEdit(
          canonical: canonical,
          revision: revision,
          transform: (c) {
            if (brand == null) {
              return c.brand == null ? c : c.copyWith(clearBrand: true);
            }
            if (c.brand == brand) return c;
            return c.copyWith(brand: brand);
          },
        ),
      ),
    );
  }

  Future<void> _showYourData() async {
    if (_loadError != null) return;
    final plate = _visibleData.selectedCar?.plate;
    final action = await showDialog<_DataAction>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _YourDataDialog(status: _persistence, plate: plate),
    );
    if (action == null || !mounted) return;
    if (action == _DataAction.export) {
      await _exportBackup();
    } else if (action == _DataAction.restore) {
      await _restoreBackup();
    }
  }

  Future<void> _exportBackup() async {
    if (_loadError != null) {
      _snack(
        'Your saved data could not be loaded. Retry or restore a backup.',
        error: true,
      );
      return;
    }
    try {
      final ok = await _enqueueOperation<bool>(() async {
        if (_loadError != null) {
          throw StateError('Saved data could not be loaded');
        }
        final now = DateTime.now().toUtc();
        final exportData = BackupData(
          data: _data,
          exportedAt: BackupData.formatExportedAt(now),
          now: now,
        );
        final json = exportData.toJson();
        final encoded = _encodeJson(json);
        ensureBackupPayloadWithinLimit(encoded);
        final name = BackupData.fileNameFor(now);
        return (widget.exportBackup ?? exportDataFile)(encoded, name);
      });
      if (!mounted) return;
      if (ok) {
        _snack('Backup saved');
      } else {
        _snack('Export cancelled');
      }
    } catch (e) {
      if (!mounted) return;
      _snack(backupFailureMessage(e, exporting: true), error: true);
    }
  }

  String _encodeJson(Map<String, dynamic> m) => _jsonEncode(m);

  String _restoreFingerprint(AppData data) =>
      '${_loadError != null ? 'error' : 'ok'}:${jsonEncode(data.toJson())}';

  Future<void> _restoreBackup() async {
    while (true) {
      String? content;
      try {
        content = await (widget.importBackup ?? importDataFile)();
      } catch (e) {
        if (!mounted) return;
        _snack(backupFailureMessage(e, exporting: false), error: true);
        return;
      }
      if (!mounted) return;
      if (content == null) {
        _snack('Restore cancelled');
        return;
      }
      BackupData? backup;
      String? invalidReason;
      Object? decoded;
      try {
        decoded = _jsonDecode(content);
      } catch (_) {
        invalidReason = 'The backup file is not valid JSON.';
      }
      if (invalidReason == null) {
        try {
          backup = BackupData.fromJson(decoded);
        } on FormatException catch (e) {
          final msg = e.message.toString().trim();
          invalidReason = msg.isEmpty ? 'The backup file is not valid.' : msg;
        } catch (_) {
          invalidReason = 'The backup file is not valid.';
        }
      }
      if (backup == null) {
        final tryAgain = await showDialog<bool>(
          context: context,
          barrierColor: Colors.black.withValues(alpha: 0.45),
          builder: (_) => _InvalidBackupDialog(
            reason: invalidReason ?? 'The backup file is not valid.',
          ),
        );
        if (!mounted) return;
        if (tryAgain == true) continue;
        return;
      }
      final validBackup = backup;
      var showPreview = true;
      while (showPreview) {
        showPreview = false;
        if (!mounted) return;
        final snapshot = _restoreFingerprint(_data);
        final previewCurrent = _loadError == null ? _data : null;
        final confirm = await showDialog<bool>(
          context: context,
          barrierColor: Colors.black.withValues(alpha: 0.45),
          builder: (_) => _RestorePreviewDialog(
            backup: validBackup,
            current: previewCurrent,
          ),
        );
        if (!mounted) return;
        if (confirm != true) return;
        try {
          await _enqueueSave(
            (current) {
              if (_restoreFingerprint(current) != snapshot) {
                throw const _RestoreStaleException();
              }
              return current.restoreFromBackup(validBackup);
            },
            allowWhileLoadError: true,
          );
        } on _RestoreStaleException {
          if (!mounted) return;
          showPreview = true;
          continue;
        } catch (e) {
          if (!mounted) return;
          final message = e is FormatException
              ? _saveFailureMessage(e)
              : 'Could not restore the backup. Nothing was changed. Please try again.';
          _snack(message, error: true);
          return;
        }
        if (!mounted) return;
        setState(() {
          _optimisticSelected = null;
          if (_platePageOpen && _data.cars.isNotEmpty) {
            _platePageOpen = false;
          }
        });
        _snack('Restored');
        return;
      }
    }
  }

  // ---------- build ----------

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final today = _today;
    final visible = _visibleData;
    final data = visible.selectedCar;
    if (_loadError == null && (_platePageOpen || data == null)) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          if (_visibleData.cars.isNotEmpty) {
            unawaited(_backFromPlatePage());
          }
        },
        child: _PlatePage(
          data: visible,
          showBack: _platePageOpen && visible.cars.isNotEmpty,
          onAdd: _addPlate,
          onRestore: _restoreBackup,
          onCorrect: _saveCorrectPlate,
          onDelete: _saveDeletePlate,
          latestCar: _latestCarSnapshot,
          onSelect: _selectFromPlatePage,
          onBack: _backFromPlatePage,
          onFirstPlateAdded: _onFirstPlateAdded,
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xfff4f6fa),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        toolbarHeight: 64,
        title: const Text(
          'My Car',
          style: TextStyle(color: Color(0xff0f1b2d), fontSize: 22, fontWeight: FontWeight.w700),
        ),
        actions: [
          Padding(
            // 14dp outer padding centers the 44dp visual box at the original 16dp edge.
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: SizedBox(
                width: 48,
                height: 48,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    IgnorePointer(
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xffdde4ee)),
                          boxShadow: const [
                            BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 3)),
                          ],
                        ),
                      ),
                    ),
                    _labeledIconButton(
                      label: 'Settings',
                      icon: Icons.settings_rounded,
                      onPressed: _loadError == null ? _showSettings : null,
                      color: _loadError == null
                          ? const Color(0xff175cd3)
                          : const Color(0xff8a97a8),
                      iconSize: 24,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: _loadError != null
            ? _loadErrorView(_loadError!)
            : _homeBody(visible, today),
      ),
    );
  }

  Widget _homeBody(AppData visibleData, DateTime today) {
    final data = visibleData.selectedCar!;
    final canSwitch = visibleData.cars.length > 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_homeScrollController.hasClients) return;
      final position = _homeScrollController.position;
      final target = _homeScrollOffset
          .clamp(0.0, position.maxScrollExtent)
          .toDouble();
      if ((position.pixels - target).abs() > 0.5) {
        _homeScrollController.jumpTo(target);
      }
    });
    return SingleChildScrollView(
      controller: _homeScrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          _odometerPanel(
            data,
            today,
            canSwitchPlate: canSwitch,
            onPlateTap: canSwitch ? _showCarChooser : null,
          ),
          const SizedBox(height: 20),
          _oilCard(data, today),
          const SizedBox(height: 12),
          _insuranceCard(data, today),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(child: _renewalCircle('MOT Renewal', data.motRenewal, today)),
              const SizedBox(width: 12),
              Expanded(child: _renewalCircle('Permit Renewal', data.permitRenewal, today)),
            ],
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _loadErrorView(String message) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xfffecdca)),
              boxShadow: const [
                BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 4)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.error_outline_rounded, color: Color(0xffd92d20), size: 40),
                const SizedBox(height: 12),
                const Text(
                  'Could not load your data',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xff0f1b2d),
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xff5b6b82), fontSize: 14, height: 1.4),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _load,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xff175cd3),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  child: const Text('Retry'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: _restoreBackup,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xff0f1b2d),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    side: const BorderSide(color: Color(0xffdde4ee), width: 1.2),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  child: const Text('Restore from backup'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

// ---------- json helpers ----------

dynamic _jsonDecode(String s) => jsonDecode(s);

String _jsonEncode(Map<String, dynamic> m) =>
    const JsonEncoder.withIndent('  ').convert(m);
