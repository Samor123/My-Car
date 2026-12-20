import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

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

class HomeScreen extends StatefulWidget {
  final DataStore? store;
  final Future<String?> Function()? importBackup;

  const HomeScreen({super.key, this.store, this.importBackup});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  AppData _data = AppData.empty();
  bool _loading = true;
  String? _loadError;
  _PersistenceStatus _persistence = _PersistenceStatus.loaded;
  bool _oilExpanded = false;
  bool _insExpanded = false;

  void _toggleOilExpanded() => setState(() => _oilExpanded = !_oilExpanded);
  void _toggleInsExpanded() => setState(() => _insExpanded = !_insExpanded);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
      if (!mounted) return;
      setState(() {
        _data = d;
        _loadError = null;
        _persistence = _PersistenceStatus.loaded;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = _loadFailureMessage(e);
        _loading = false;
      });
    }
  }

  DateTime get _today =>
      DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);

  Future<void> _saveQueue = Future<void>.value();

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
    try {
      final next = transform(_data);
      final store = await _dataStore();
      await store.save(next);
      if (!mounted) return;
      setState(() {
        _data = next;
        _loadError = null;
        _persistence = _PersistenceStatus.saved;
      });
    } catch (_) {
      if (mounted) setState(() => _persistence = _PersistenceStatus.failed);
      rethrow;
    }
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
    if (_data.selectedCar == null) return;
    final action = await showDialog<_SettingsAction>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _SettingsDialog(
        hasSelectedCar: _data.selectedCar != null,
      ),
    );
    if (action == null || !mounted) return;
    if (action == _SettingsAction.numberPlate) {
      await _showNumberPlate();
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

  Future<bool> _addPlate(String display) async {
    try {
      await _enqueueSave((current) => current.addCar(display));
      return true;
    } catch (e) {
      _snack(_saveFailureMessage(e), error: true);
      return false;
    }
  }

  Future<void> _showNumberPlate() async {
    if (_loadError != null) return;
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _NumberPlateDialog(data: _data, onAdd: _addPlate),
    );
  }

  Future<void> _showUpdateReading() async {
    if (_loadError != null) return;
    final car = _data.selectedCar;
    if (car == null) return;
    final newOdo = await showDialog<int>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _UpdateReadingDialog(data: car),
    );
    if (newOdo == null || !mounted) return;
    try {
      await _enqueueSave((current) {
        final currentCar = current.selectedCar;
        if (currentCar == null) {
          throw const FormatException('That car is no longer available');
        }
        final different = newOdo != currentCar.odometerMiles;
        final updated = different ? _today : currentCar.odometerUpdated;
        return current.updateCar(
          currentCar.canonicalPlate,
          (c) => c.copyWith(odometerMiles: newOdo, odometerUpdated: updated),
        );
      });
    } catch (e) {
      _snack(_saveFailureMessage(e), error: true);
    }
  }

  Future<void> _showOilForm() async {
    if (_loadError != null) return;
    final car = _data.selectedCar;
    if (car == null) return;
    final result = await showDialog<_OilFormResult>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (_) => _OilChangeDialog(
        currentOdometer: car.odometerMiles,
        today: _today,
        oil: car.oil,
      ),
    );
    if (result == null || !mounted) return;
    try {
      await _enqueueSave((current) {
        final currentCar = current.selectedCar;
        if (currentCar == null) {
          throw const FormatException('That car is no longer available');
        }
        return current.updateCar(
          currentCar.canonicalPlate,
          (c) => c.copyWith(
            oil: OilData(
              lastChangeDate: result.date,
              mileageAtChange: result.mileageAtChange,
            ),
          ),
        );
      });
    } catch (e) {
      _snack(_saveFailureMessage(e), error: true);
    }
  }

  Future<void> _showInsuranceForm() async {
    if (_loadError != null) return;
    final car = _data.selectedCar;
    if (car == null) return;
    final result = await showDialog<_InsuranceFormResult>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (_) => InsuranceSetupDialog(
        currentOdometer: car.odometerMiles,
        today: _today,
        insurance: car.insurance,
      ),
    );
    if (result == null || !mounted) return;
    try {
      await _enqueueSave((current) {
        final currentCar = current.selectedCar;
        if (currentCar == null) {
          throw const FormatException('That car is no longer available');
        }
        return current.updateCar(
          currentCar.canonicalPlate,
          (c) => c.copyWith(
            insurance: InsuranceData(
              allowanceMiles: result.allowanceMiles,
              periodStartMileage: result.periodStartMileage,
              periodStart: result.periodStart,
              periodEnd: result.periodEnd,
            ),
          ),
        );
      });
    } catch (e) {
      _snack(_saveFailureMessage(e), error: true);
    }
  }

  Future<void> _showRenewalForm() async {
    if (_loadError != null) return;
    final car = _data.selectedCar;
    if (car == null) return;
    final result = await showDialog<_RenewalDatesResult>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _RenewalDatesDialog(
        today: _today,
        motRenewal: car.motRenewal,
        permitRenewal: car.permitRenewal,
      ),
    );
    if (result == null || !mounted) return;
    try {
      await _enqueueSave((current) {
        final currentCar = current.selectedCar;
        if (currentCar == null) {
          throw const FormatException('That car is no longer available');
        }
        return current.updateCar(currentCar.canonicalPlate, (c) {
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
        });
      });
    } catch (e) {
      _snack(_saveFailureMessage(e), error: true);
    }
  }

  Future<void> _showYourData() async {
    if (_loadError != null) return;
    final action = await showDialog<_DataAction>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _YourDataDialog(status: _persistence),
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
      _snack('Your saved data could not be loaded. Retry or restore a backup.', error: true);
      return;
    }
    try {
      final iso = todayIso();
      final exportData = BackupData(data: _data, exportedAt: iso);
      final json = exportData.toJson();
      final encoded = _encodeJson(json);
      final name = 'mycar-backup-$iso.json';
      final ok = await exportDataFile(encoded, name);
      if (!mounted) return;
      if (ok) {
        _snack('Backup saved');
      } else {
        _snack('Export cancelled');
      }
    } catch (e) {
      _snack(backupFailureMessage(e, exporting: true), error: true);
    }
  }

  String _encodeJson(Map<String, dynamic> m) {
    // use dart:convert
    // ignore: avoid_dynamic_calls
    return _jsonEncode(m);
  }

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
      final confirm = await showDialog<bool>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.45),
        builder: (_) => _RestorePreviewDialog(backup: backup!, current: _data),
      );
      if (!mounted) return;
      if (confirm != true) return;
      try {
        await _enqueueSave(
          (current) => current.restoreFromBackup(backup!),
          allowWhileLoadError: true,
        );
        if (mounted) _snack('Restored');
      } catch (_) {
        if (mounted) {
          _snack(
            'Could not restore the backup. Nothing was changed. Please try again.',
            error: true,
          );
        }
      }
      return;
    }
  }

  // ---------- build ----------

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final today = _today;
    final data = _data.selectedCar;
    if (_loadError == null && data == null) {
      return _ForcedPlatePage(
        data: _data,
        onAdd: _addPlate,
        onRestore: _restoreBackup,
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
            : _homeBody(data!, today),
      ),
    );
  }

  Widget _homeBody(CarData data, DateTime today) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          _odometerPanel(data, today),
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
