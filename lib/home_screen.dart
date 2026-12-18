import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'calc.dart';
import 'data.dart';
import 'storage.dart';

String fmtDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

String todayIso() {
  final now = DateTime.now();
  return '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
}

enum _PersistenceStatus { loaded, saved, failed }

String _loadFailureMessage(Object error) {
  if (error is FormatException) {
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

// 90% white over the lightest odometer gradient stop (#175cd3) gives a
// 5.18:1 contrast ratio (WCAG AA requires 4.5:1 for normal-sized text).
const Color _odometerSecondary = Color(0xe6ffffff);

Widget _labeledIconButton({
  required String label,
  required IconData icon,
  required VoidCallback? onPressed,
  Color? color,
  double? iconSize,
  EdgeInsetsGeometry padding = EdgeInsets.zero,
}) {
  return Semantics(
    container: true,
    button: true,
    enabled: onPressed != null,
    label: label,
    onTap: onPressed,
    excludeSemantics: true,
    child: IconButton(
      onPressed: onPressed,
      tooltip: label,
      padding: padding,
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      icon: Icon(icon, color: color, size: iconSize),
    ),
  );
}

class HomeScreen extends StatefulWidget {
  final DataStore? store;
  final Future<String?> Function()? importBackup;

  const HomeScreen({super.key, this.store, this.importBackup});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  CarData _data = CarData.empty();
  bool _loading = true;
  String? _loadError;
  _PersistenceStatus _persistence = _PersistenceStatus.loaded;
  bool _oilExpanded = false;
  bool _insExpanded = false;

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
    CarData Function(CarData current) transform, {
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
    CarData Function(CarData current) transform,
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
    final action = await showDialog<_SettingsAction>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => const _SettingsDialog(),
    );
    if (action == null || !mounted) return;
    if (action == _SettingsAction.updateReading) {
      await _showUpdateReading();
    } else if (action == _SettingsAction.renewalDates) {
      await _showRenewalForm();
    } else if (action == _SettingsAction.yourData) {
      await _showYourData();
    }
  }

  Future<void> _showUpdateReading() async {
    if (_loadError != null) return;
    final newOdo = await showDialog<int>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _UpdateReadingDialog(data: _data),
    );
    if (newOdo == null || !mounted) return;
    try {
      await _enqueueSave((current) {
        final different = newOdo != current.odometerMiles;
        final updated = different ? _today : current.odometerUpdated;
        return current.copyWith(odometerMiles: newOdo, odometerUpdated: updated);
      });
    } catch (e) {
      _snack(_saveFailureMessage(e), error: true);
    }
  }

  Future<void> _showOilForm() async {
    if (_loadError != null) return;
    final result = await showDialog<_OilFormResult>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (_) => _OilChangeDialog(
        currentOdometer: _data.odometerMiles,
        today: _today,
        oil: _data.oil,
      ),
    );
    if (result == null || !mounted) return;
    try {
      await _enqueueSave((current) => current.copyWith(
            oil: OilData(
              lastChangeDate: result.date,
              mileageAtChange: result.mileageAtChange,
            ),
          ));
    } catch (e) {
      _snack(_saveFailureMessage(e), error: true);
    }
  }

  Future<void> _showInsuranceForm() async {
    if (_loadError != null) return;
    final result = await showDialog<_InsuranceFormResult>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (_) => InsuranceSetupDialog(
        currentOdometer: _data.odometerMiles,
        today: _today,
        insurance: _data.insurance,
      ),
    );
    if (result == null || !mounted) return;
    try {
      await _enqueueSave((current) => current.copyWith(
            insurance: InsuranceData(
              allowanceMiles: result.allowanceMiles,
              periodStartMileage: result.periodStartMileage,
              periodStart: result.periodStart,
              periodEnd: result.periodEnd,
            ),
          ));
    } catch (e) {
      _snack(_saveFailureMessage(e), error: true);
    }
  }

  Future<void> _showRenewalForm() async {
    if (_loadError != null) return;
    final result = await showDialog<_RenewalDatesResult>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _RenewalDatesDialog(
        today: _today,
        motRenewal: _data.motRenewal,
        permitRenewal: _data.permitRenewal,
      ),
    );
    if (result == null || !mounted) return;
    try {
      await _enqueueSave((current) {
        CarData newData = current;
        if (result.motRenewal == null) {
          newData = newData.copyWith(clearMot: true);
        } else {
          newData = newData.copyWith(motRenewal: result.motRenewal);
        }
        if (result.permitRenewal == null) {
          newData = newData.copyWith(clearPermit: true);
        } else {
          newData = newData.copyWith(permitRenewal: result.permitRenewal);
        }
        return newData;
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
      final exportData = _data.copyWith(schemaVersion: CarData.knownSchemaVersion, exportedAt: iso);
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
      CarData? backup;
      String? invalidReason;
      Object? decoded;
      try {
        decoded = _jsonDecode(content);
      } catch (_) {
        invalidReason = 'The backup file is not valid JSON.';
      }
      if (invalidReason == null) {
        try {
          backup = CarData.fromJson(decoded);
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
        await _enqueueSave((_) => backup!, allowWhileLoadError: true);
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
    final data = _data;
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
            : SingleChildScrollView(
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
              ),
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

  Widget _odometerPanel(CarData data, DateTime today) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xff0a1f44), Color(0xff175cd3)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Odometer', style: TextStyle(color: _odometerSecondary, fontSize: 12)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  formatThousands(data.odometerMiles),
                  style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 6),
                const Text('miles', style: TextStyle(color: _odometerSecondary, fontSize: 16)),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            data.odometerUpdated == null ? 'Updated —' : 'Updated ${fmtDate(data.odometerUpdated!)}',
            style: const TextStyle(color: _odometerSecondary, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _detailsToggle({
    required bool expanded,
    required Color color,
    required VoidCallback onTap,
  }) {
    return _labeledIconButton(
      label: expanded ? 'Collapse details' : 'Expand details',
      icon: expanded ? Icons.expand_less : Icons.expand_more,
      onPressed: onTap,
      color: color,
    );
  }

  Widget _oilCard(CarData data, DateTime today) {
    final oil = data.oil;
    final empty = oil == null;
    int remaining = 0;
    int used = 0;
    double fraction = 0;
    String figure = 'Not set';
    String usage = 'Not set';
    String status = '';
    if (!empty) {
      used = oilUsedMiles(data.odometerMiles, oil.mileageAtChange);
      remaining = oilRemainingMiles(data.odometerMiles, oil.mileageAtChange);
      fraction = oilFraction(data.odometerMiles, oil.mileageAtChange);
      final over = oilOverMiles(data.odometerMiles, oil.mileageAtChange);
      if (remaining > 0) {
        figure = '${formatThousands(remaining)} miles left';
      } else if (remaining == 0) {
        figure = '0 miles left';
      } else {
        figure = '$over over';
      }
      status = oilStatus(data.odometerMiles, oil.mileageAtChange);
      usage = '${formatThousands(used)} of ${formatThousands(oilLimitMiles)} miles';
    }
    final deep = const Color(0xffc2410c);
    final fill = const Color(0xfffde8d8);
    return Container(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _oilEdge, width: 0.8),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 3)),
          BoxShadow(color: Color(0xccf2b99a), blurRadius: 8, spreadRadius: 0.5),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.water_drop, color: deep),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text('Oil change', style: TextStyle(color: deep, fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 40, height: 40),
                      ],
                    ),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            figure,
                            style: TextStyle(color: deep, fontSize: 29, fontWeight: FontWeight.w600),
                          ),
                          if (!empty && status != 'On track') ...[
                            const SizedBox(width: 8),
                            _statusPill(status),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: _labeledIconButton(
                  label: 'Oil change',
                  icon: Icons.more_vert,
                  onPressed: _showOilForm,
                  color: deep,
                  iconSize: 20,
                ),
              ),
            ],
          ),
          Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: empty ? 0 : fraction,
                        minHeight: 8,
                        backgroundColor: const Color(0xffdde4ee),
                        valueColor: AlwaysStoppedAnimation<Color>(deep),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(usage, style: TextStyle(color: deep, fontSize: 13)),
                        ),
                        const SizedBox(width: 4),
                        const SizedBox(width: 24, height: 24),
                      ],
                    ),
                    if (_oilExpanded) ...[
                      const SizedBox(height: 8),
                      if (empty)
                        Text('Not set', style: TextStyle(color: deep, fontSize: 13))
                      else ...[
                        Text('Last change ${fmtDate(oil.lastChangeDate)}', style: TextStyle(color: deep, fontSize: 13)),
                        Text('Due at ${formatThousands(oilDueMiles(oil.mileageAtChange))} miles', style: TextStyle(color: deep, fontSize: 13)),
                      ],
                    ],
                  ],
                ),
              ),
              Positioned(
                top: 2,
                right: 4,
                child: _detailsToggle(
                  expanded: _oilExpanded,
                  color: deep,
                  onTap: () => setState(() => _oilExpanded = !_oilExpanded),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _insuranceCard(CarData data, DateTime today) {
    final ins = data.insurance;
    final empty = ins == null;
    int remaining = 0;
    int used = 0;
    double milesFraction = 0;
    double timeFraction = 0;
    String figure = 'Not set';
    String usage = 'Not set';
    String status = '';
    String daysPhrase = '';
    if (!empty) {
      used = insuranceUsedMiles(data.odometerMiles, ins.periodStartMileage);
      remaining = insuranceRemainingMiles(data.odometerMiles, ins.periodStartMileage, ins.allowanceMiles);
      milesFraction = insuranceMilesFraction(data.odometerMiles, ins.periodStartMileage, ins.allowanceMiles);
      timeFraction = insuranceTimeFraction(ins.periodStart, ins.periodEnd, today);
      final over = insuranceOverMiles(data.odometerMiles, ins.periodStartMileage, ins.allowanceMiles);
      if (remaining > 0) {
        figure = '${formatThousands(remaining)} miles left';
      } else if (remaining == 0) {
        figure = '0 miles left';
      } else {
        figure = '$over over';
      }
      status = insuranceStatus(data.odometerMiles, ins.periodStartMileage, ins.allowanceMiles);
      usage = '${formatThousands(used)} of ${formatThousands(ins.allowanceMiles)} miles';
      daysPhrase = daysLeftPhrase(ins.periodEnd, today);
    }
    final deep = const Color(0xff1a7f4b);
    final fill = const Color(0xffd9f2e3);
    // title days part colour deep green already
    return Container(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _insEdge, width: 0.8),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 3)),
          BoxShadow(color: Color(0xccacdcbc), blurRadius: 8, spreadRadius: 0.5),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Icon(Icons.shield, color: deep, size: 24),
                              const Icon(Icons.shield_outlined, color: Colors.white, size: 16),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: empty
                              ? Text('Insurance', style: TextStyle(color: deep, fontWeight: FontWeight.w600))
                              : RichText(
                                  text: TextSpan(
                                    style: TextStyle(color: deep, fontWeight: FontWeight.w600, fontSize: 14),
                                    children: [
                                      const TextSpan(text: 'Insurance · '),
                                      TextSpan(
                                        text: daysPhrase.replaceFirst('Insurance · ', ''),
                                        style: const TextStyle(color: Color(0xff1a7f4b), fontSize: 12, fontWeight: FontWeight.w600),
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                        const SizedBox(width: 40, height: 40),
                      ],
                    ),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            figure,
                            style: TextStyle(color: deep, fontSize: 29, fontWeight: FontWeight.w600),
                          ),
                          if (!empty && status != 'On track') ...[
                            const SizedBox(width: 8),
                            _statusPill(status),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: _labeledIconButton(
                  label: 'Insurance allowance',
                  icon: Icons.more_vert,
                  onPressed: _showInsuranceForm,
                  color: deep,
                  iconSize: 20,
                ),
              ),
            ],
          ),
          Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: empty ? 0 : milesFraction,
                        minHeight: 8,
                        backgroundColor: const Color(0xffdde4ee),
                        valueColor: AlwaysStoppedAnimation<Color>(deep),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(usage, style: TextStyle(color: deep, fontSize: 13)),
                        ),
                        const SizedBox(width: 4),
                        const SizedBox(width: 24, height: 24),
                      ],
                    ),
                    if (_insExpanded) ...[
                      const SizedBox(height: 8),
                      if (empty)
                        Text('Not set', style: TextStyle(color: deep, fontSize: 13))
                      else ...[
                        // period time bar
                        Row(
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(fmtDate(ins.periodStart), style: TextStyle(color: deep, fontSize: 12)),
                              ),
                            ),
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.center,
                                child: Text(
                                  '${insuranceTimePercent(ins.periodStart, ins.periodEnd, today)}%',
                                  style: TextStyle(color: deep, fontSize: 12),
                                ),
                              ),
                            ),
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(fmtDate(ins.periodEnd), style: TextStyle(color: deep, fontSize: 12)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: timeFraction,
                            minHeight: 8,
                            backgroundColor: const Color(0xffdde4ee),
                            valueColor: AlwaysStoppedAnimation<Color>(deep),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text('Limit at ${formatThousands(insuranceLimitMiles(ins.periodStartMileage, ins.allowanceMiles))} miles', style: TextStyle(color: deep, fontSize: 13)),
                      ],
                    ],
                  ],
                ),
              ),
              Positioned(
                top: 2,
                right: 4,
                child: _detailsToggle(
                  expanded: _insExpanded,
                  color: deep,
                  onTap: () => setState(() => _insExpanded = !_insExpanded),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusPill(String status) {
    Color fg;
    Color bg;
    switch (status) {
      case 'On track':
        fg = const Color(0xff15803d);
        bg = const Color(0xff15803d).withValues(alpha: 0.12);
        break;
      case 'Used up':
        fg = const Color(0xffb54708);
        bg = const Color(0xffb54708).withValues(alpha: 0.12);
        break;
      default:
        fg = const Color(0xffd92d20);
        bg = const Color(0xffd92d20).withValues(alpha: 0.12);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(status, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }

  Widget _renewalCircle(String title, DateTime? date, DateTime today) {
    final has = date != null;
    int days = 0;
    double fraction = 0;
    bool expired = false;
    if (has) {
      days = daysLeft(date, today);
      expired = days < 0;
      fraction = renewalRingFraction(date, today);
    }
    final deep = const Color(0xff0f766e);
    return LayoutBuilder(
      builder: (context, constraints) {
        final diameter = constraints.maxWidth.isFinite
            ? math.min(134.0, constraints.maxWidth)
            : 134.0;
        return Column(
          children: [
            SizedBox(
              width: diameter,
              height: diameter,
              child: CustomPaint(
                painter: _RingPainter(set: has, fraction: fraction),
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(diameter * 0.14),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: has
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (expired)
                                  Text('Expired', style: TextStyle(color: deep, fontSize: 16, fontWeight: FontWeight.w600))
                                else ...[
                                  Text('$days', style: TextStyle(color: deep, fontSize: 22, fontWeight: FontWeight.w600)),
                                  Text(days == 1 ? 'day left' : 'days left', style: const TextStyle(color: Color(0xff0f766e), fontSize: 11)),
                                ],
                              ],
                            )
                          : const Text('Not set', style: TextStyle(color: Color(0xff5b6b82), fontSize: 14)),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xff0f1b2d), fontSize: 14),
            ),
            Text(
              has ? fmtDate(date) : 'Not set',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xff5b6b82), fontSize: 14),
            ),
          ],
        );
      },
    );
  }
}

const Color _dialogText = Color(0xff0f1b2d);
const Color _dialogDim = Color(0xff5b6b82);
const Color _dateHintColor = Color(0xff8a97a8);
const String _dateFieldHint = 'dd / mm / yyyy';
const Color _oilDeep = Color(0xffc2410c);
const Color _oilFill = Color(0xfffde8d8);
const Color _oilEdge = Color(0xfff2b99a);
const Color _insDeep = Color(0xff1a7f4b);
const Color _insFill = Color(0xffd9f2e3);
const Color _insEdge = Color(0xffacdcbc);

String _fmtFieldDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} / ${d.month.toString().padLeft(2, '0')} / ${d.year}';

InputDecoration _dialogDecoration({
  required Color deep,
  required Color edge,
  String? hint,
  Widget? suffixIcon,
  bool highlighted = false,
}) {
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: _dateHintColor, fontSize: 16),
    filled: true,
    fillColor: Colors.white,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    suffixIcon: suffixIcon,
    enabledBorder: border(highlighted ? deep : edge, highlighted ? 1.8 : 1.2),
    focusedBorder: border(deep, 2.2),
    border: border(highlighted ? deep : edge, highlighted ? 1.8 : 1.2),
  );
}

Future<DateTime?> _pickDialogDate(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  required Color accent,
}) async {
  final first = DateTime(firstDate.year, firstDate.month, firstDate.day);
  var last = DateTime(lastDate.year, lastDate.month, lastDate.day);
  if (last.isBefore(first)) last = first;
  final initial = clampDateToRange(initialDate, first, last);
  final picked = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: first,
    lastDate: last,
    builder: (ctx, child) {
      final theme = Theme.of(ctx);
      return Theme(
        data: theme.copyWith(
          colorScheme: theme.colorScheme.copyWith(primary: accent, onPrimary: Colors.white),
        ),
        child: child!,
      );
    },
  );
  if (picked == null) return null;
  return DateTime(picked.year, picked.month, picked.day);
}

Widget _dialogLabel(String text) => Text(
      text,
      style: const TextStyle(color: _dialogText, fontSize: 14, fontWeight: FontWeight.w500),
    );

Widget _dialogButtons(
  BuildContext context, {
  required Color deep,
  required Color edge,
  required String saveLabel,
  required VoidCallback onSave,
}) {
  return Wrap(
    spacing: 10,
    runSpacing: 8,
    children: [
      FilledButton(
        onPressed: onSave,
        style: FilledButton.styleFrom(
          backgroundColor: deep,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        child: Text(saveLabel),
      ),
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: _dialogText,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          side: BorderSide(color: edge, width: 1.2),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        child: const Text('Cancel'),
      ),
    ],
  );
}

class _SetupDialogFrame extends StatelessWidget {
  final Color fill;
  final Color deep;
  final Color edge;
  final IconData icon;
  final String title;
  final Widget body;
  final String? error;
  final Widget actions;

  const _SetupDialogFrame({
    required this.fill,
    required this.deep,
    required this.edge,
    required this.icon,
    required this.title,
    required this.body,
    this.error,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: EdgeInsets.zero,
      child: SafeArea(
        child: FractionallySizedBox(
          widthFactor: 0.85,
          heightFactor: 0.85,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final tight = constraints.maxHeight < 260;
              final compact = tight || constraints.maxHeight < 480 || scale > 1.3;
              final horizontal = tight ? 12.0 : (compact ? 14.0 : 20.0);
              final vertical = tight ? 8.0 : (compact ? 10.0 : 18.0);
              final headerHeight = tight ? 24.0 : (compact ? 34.0 : 42.0);
              final iconBox = tight ? 24.0 : (compact ? 32.0 : 42.0);
              final iconSize = tight ? 16.0 : (compact ? 20.0 : 24.0);
              final errorMaxHeight = tight
                  ? (constraints.maxHeight - 106).clamp(0.0, 44.0)
                  : compact
                      ? (constraints.maxHeight * 0.22).clamp(0.0, 72.0)
                      : double.infinity;
              final Widget effectiveActions = compact
                  ? MediaQuery.withClampedTextScaling(
                      maxScaleFactor: tight ? 1.0 : 1.3,
                      child: actions,
                    )
                  : actions;
              return Container(
                padding: EdgeInsets.fromLTRB(horizontal, vertical, horizontal, vertical),
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: edge, width: 1.2),
                  boxShadow: const [
                    BoxShadow(color: Colors.black26, blurRadius: 18, offset: Offset(0, 8)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: headerHeight,
                      child: Row(
                        children: [
                          Container(
                            width: iconBox,
                            height: iconBox,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(compact ? 10 : 12),
                            ),
                            child: Icon(icon, color: deep, size: iconSize),
                          ),
                          SizedBox(width: compact ? 10 : 12),
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                title,
                                maxLines: 1,
                                softWrap: false,
                                style: const TextStyle(
                                  color: _dialogText,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          Icon(
                            Icons.more_vert,
                            color: _dialogDim,
                            size: compact ? 18 : 22,
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: tight ? 3 : (compact ? 8 : 14),
                      ),
                      child: Divider(height: 1, thickness: 1, color: edge),
                    ),
                    Expanded(child: SingleChildScrollView(child: body)),
                    if (error != null)
                      Padding(
                        padding: EdgeInsets.only(top: tight ? 4 : (compact ? 6 : 8)),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: errorMaxHeight),
                          child: SingleChildScrollView(
                            child: MediaQuery.withClampedTextScaling(
                              maxScaleFactor: tight ? 1.1 : (compact ? 1.5 : 3.0),
                              child: Text(
                                error!,
                                style: const TextStyle(
                                  color: Color(0xffd92d20),
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    SizedBox(height: tight ? 4 : (compact ? 8 : 12)),
                    effectiveActions,
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _OilFormResult {
  final DateTime date;
  final int mileageAtChange;

  const _OilFormResult({required this.date, required this.mileageAtChange});
}

class _OilChangeDialog extends StatefulWidget {
  final int currentOdometer;
  final DateTime today;
  final OilData? oil;

  const _OilChangeDialog({
    required this.currentOdometer,
    required this.today,
    this.oil,
  });

  @override
  State<_OilChangeDialog> createState() => _OilChangeDialogState();
}

class _OilChangeDialogState extends State<_OilChangeDialog> {
  late DateTime _date;
  late final TextEditingController _dateCtrl;
  late final TextEditingController _milesCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    final oil = widget.oil;
    _date = oil == null
        ? DateTime(widget.today.year, widget.today.month, widget.today.day)
        : oil.lastChangeDate;
    _dateCtrl = TextEditingController(text: _fmtFieldDate(_date));
    _milesCtrl = TextEditingController(
      text: oil == null ? '${widget.currentOdometer}' : '${oil.mileageAtChange}',
    );
  }

  @override
  void dispose() {
    _dateCtrl.dispose();
    _milesCtrl.dispose();
    super.dispose();
  }

  void _clearError(String _) {
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _pickDate() async {
    final picked = await _pickDialogDate(
      context,
      initialDate: _date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      accent: _oilDeep,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = picked;
      _dateCtrl.text = _fmtFieldDate(_date);
      _error = null;
    });
  }

  void _submit() {
    try {
      final miles = CarData.parseMiles(_milesCtrl.text);
      if (miles > widget.currentOdometer) {
        if (widget.currentOdometer == 0) {
          throw const FormatException(
            'Update the odometer reading first, then enter the oil-change mileage',
          );
        }
        throw const FormatException('Mileage at change cannot exceed odometer');
      }
      Navigator.pop(context, _OilFormResult(date: _date, mileageAtChange: miles));
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('FormatException: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SetupDialogFrame(
      fill: _oilFill,
      deep: _oilDeep,
      edge: _oilEdge,
      icon: Icons.water_drop_outlined,
      title: 'Oil change',
      error: _error,
      actions: _dialogButtons(
        context,
        deep: _oilDeep,
        edge: _oilEdge,
        saveLabel: 'Save oil change',
        onSave: _submit,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Set up oil tracking',
            style: TextStyle(color: _dialogText, fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            'The next change is due ${formatThousands(oilLimitMiles)} miles after this one.',
            style: const TextStyle(color: _dialogDim, fontSize: 13.5, height: 1.35),
          ),
          const SizedBox(height: 18),
          _dialogLabel('Date of change'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _oilDeep, width: 1.2),
            ),
            child: TextField(
              controller: _dateCtrl,
              readOnly: true,
              onTap: _pickDate,
              style: const TextStyle(color: _dialogText, fontSize: 16),
              decoration: _dialogDecoration(
                deep: _oilDeep,
                edge: _oilEdge,
                hint: _dateFieldHint,
                highlighted: true,
                suffixIcon: const Padding(
                  padding: EdgeInsets.only(right: 12),
                  child: Icon(Icons.calendar_today_outlined, color: _dialogText, size: 20),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _dialogLabel('Mileage at change'),
          const SizedBox(height: 8),
          TextField(
            controller: _milesCtrl,
            keyboardType: TextInputType.number,
            onChanged: _clearError,
            style: const TextStyle(color: _dialogText, fontSize: 16),
            decoration: _dialogDecoration(deep: _oilDeep, edge: _oilEdge),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _InsuranceFormResult {
  final int allowanceMiles;
  final int periodStartMileage;
  final DateTime periodStart;
  final DateTime periodEnd;

  const _InsuranceFormResult({
    required this.allowanceMiles,
    required this.periodStartMileage,
    required this.periodStart,
    required this.periodEnd,
  });
}

class InsuranceSetupDialog extends StatefulWidget {
  final int currentOdometer;
  final DateTime today;
  final InsuranceData? insurance;

  const InsuranceSetupDialog({
    super.key,
    required this.currentOdometer,
    required this.today,
    this.insurance,
  });

  @override
  State<InsuranceSetupDialog> createState() => _InsuranceSetupDialogState();
}

class _InsuranceSetupDialogState extends State<InsuranceSetupDialog> {
  late final TextEditingController _allowanceCtrl;
  late final TextEditingController _startMilesCtrl;
  late final TextEditingController _startDateCtrl;
  late final TextEditingController _endDateCtrl;
  DateTime? _startDate;
  DateTime? _endDate;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ins = widget.insurance;
    _allowanceCtrl = TextEditingController(text: ins == null ? '' : '${ins.allowanceMiles}');
    _startMilesCtrl = TextEditingController(
      text: ins == null ? '${widget.currentOdometer}' : '${ins.periodStartMileage}',
    );
    _startDate = ins == null
        ? DateTime(widget.today.year, widget.today.month, widget.today.day)
        : ins.periodStart;
    _endDate = ins?.periodEnd;
    _startDateCtrl = TextEditingController(
      text: _startDate == null ? '' : _fmtFieldDate(_startDate!),
    );
    _endDateCtrl = TextEditingController(
      text: _endDate == null ? '' : _fmtFieldDate(_endDate!),
    );
  }

  @override
  void dispose() {
    _allowanceCtrl.dispose();
    _startMilesCtrl.dispose();
    _startDateCtrl.dispose();
    _endDateCtrl.dispose();
    super.dispose();
  }

  void _clearError(String _) {
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _pickStartDate() async {
    final picked = await _pickDialogDate(
      context,
      initialDate: _startDate ?? widget.today,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
      accent: _insDeep,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _startDate = picked;
      _startDateCtrl.text = _fmtFieldDate(picked);
      final end = _endDate;
      if (end != null && !end.isAfter(picked)) {
        _endDate = null;
        _endDateCtrl.clear();
      }
      _error = null;
    });
  }

  Future<void> _pickEndDate() async {
    final upperBound = DateTime(2100, 12, 31);
    final start = _startDate;
    final firstDate = start == null ? DateTime(1900) : addCalendarDays(start, 1);
    final lastDate = firstDate.isAfter(upperBound)
        ? addCalendarDays(firstDate, 365)
        : upperBound;
    final initialDate =
        _endDate ?? (start == null ? widget.today : addCalendarDays(start, 365));
    final picked = await _pickDialogDate(
      context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      accent: _insDeep,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _endDate = picked;
      _endDateCtrl.text = _fmtFieldDate(picked);
      _error = null;
    });
  }

  void _submit() {
    try {
      final allowanceText = _allowanceCtrl.text.trim();
      if (allowanceText.isEmpty) {
        throw const FormatException('Mileage allowance is required');
      }
      final allowance = CarData.parseMiles(allowanceText);
      if (allowance <= 0) {
        throw const FormatException('Allowance must be above zero');
      }
      final startMilesText = _startMilesCtrl.text.trim();
      if (startMilesText.isEmpty) {
        throw const FormatException('Reading at period start is required');
      }
      final startMiles = CarData.parseMiles(startMilesText);
      if (startMiles > widget.currentOdometer) {
        if (widget.currentOdometer == 0) {
          throw const FormatException(
            'Update the odometer reading first, then enter the insurance start mileage',
          );
        }
        throw const FormatException('Period start mileage cannot exceed odometer');
      }
      final start = _startDate;
      if (start == null) {
        throw const FormatException('Period start date is required');
      }
      final end = _endDate;
      if (end == null) {
        throw const FormatException('Period end date is required');
      }
      CarData.requireInsuranceValid(allowance, start, end);
      Navigator.pop(
        context,
        _InsuranceFormResult(
          allowanceMiles: allowance,
          periodStartMileage: startMiles,
          periodStart: start,
          periodEnd: end,
        ),
      );
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('FormatException: ', ''));
    }
  }

  InputDecoration _dateDecoration() => _dialogDecoration(
        deep: _insDeep,
        edge: _insEdge,
        hint: _dateFieldHint,
        suffixIcon: const Padding(
          padding: EdgeInsets.only(right: 12),
          child: Icon(Icons.calendar_today_outlined, color: _dialogText, size: 20),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return _SetupDialogFrame(
      fill: _insFill,
      deep: _insDeep,
      edge: _insEdge,
      icon: Icons.verified_user_outlined,
      title: 'Insurance',
      error: _error,
      actions: _dialogButtons(
        context,
        deep: _insDeep,
        edge: _insEdge,
        saveLabel: 'Save insurance',
        onSave: _submit,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Set up insurance tracking',
            style: TextStyle(color: _dialogText, fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          const Text(
            'You set the limit. These miles are the maximum for the whole insurance period, from its start until it ends.',
            style: TextStyle(color: _dialogDim, fontSize: 13.5, height: 1.35),
          ),
          const SizedBox(height: 16),
          _dialogLabel('Mileage allowance (miles)'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _insDeep, width: 1.2),
            ),
            child: TextField(
              controller: _allowanceCtrl,
              keyboardType: TextInputType.number,
              onChanged: _clearError,
              style: const TextStyle(color: _dialogText, fontSize: 16),
              decoration: _dialogDecoration(
                deep: _insDeep,
                edge: _insEdge,
                hint: 'e.g. 8,000',
                highlighted: true,
              ),
            ),
          ),
          const SizedBox(height: 14),
          _dialogLabel('Reading at period start'),
          const SizedBox(height: 8),
          TextField(
            controller: _startMilesCtrl,
            keyboardType: TextInputType.number,
            onChanged: _clearError,
            style: const TextStyle(color: _dialogText, fontSize: 16),
            decoration: _dialogDecoration(deep: _insDeep, edge: _insEdge),
          ),
          const SizedBox(height: 14),
          _dialogLabel('Period start date'),
          const SizedBox(height: 8),
          TextField(
            controller: _startDateCtrl,
            readOnly: true,
            onTap: _pickStartDate,
            style: const TextStyle(color: _dialogText, fontSize: 16),
            decoration: _dateDecoration(),
          ),
          const SizedBox(height: 14),
          _dialogLabel('Period end date'),
          const SizedBox(height: 8),
          TextField(
            controller: _endDateCtrl,
            readOnly: true,
            onTap: _pickEndDate,
            style: const TextStyle(color: _dialogText, fontSize: 16),
            decoration: _dateDecoration(),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

enum _SettingsAction { updateReading, renewalDates, yourData }

enum _DataAction { export, restore }

const Color _premiumNavy = Color(0xff0a1f44);
const Color _premiumBlue = Color(0xff175cd3);
const Color _premiumBorder = Color(0xffdde4ee);
const Color _premiumBg = Color(0xfff4f6fa);

InputDecoration _premiumDecoration({
  String? hint,
  Widget? suffixIcon,
  bool highlighted = false,
}) {
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: _dateHintColor, fontSize: 16),
    filled: true,
    fillColor: highlighted ? Colors.white : const Color(0xfff8faff),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
    suffixIcon: suffixIcon,
    suffixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    enabledBorder: border(highlighted ? _premiumBlue : _premiumBorder, highlighted ? 1.8 : 1.2),
    focusedBorder: border(_premiumBlue, 2.2),
    border: border(highlighted ? _premiumBlue : _premiumBorder, highlighted ? 1.8 : 1.2),
  );
}

Widget _premiumFieldLabel(String text) => Text(
      text,
      style: const TextStyle(color: _dialogText, fontSize: 14, fontWeight: FontWeight.w600),
    );

Widget _premiumPrimaryButton({
  required String label,
  required VoidCallback onPressed,
  IconData? icon,
}) {
  return Semantics(
    container: true,
    button: true,
    enabled: true,
    label: label,
    onTap: onPressed,
    excludeSemantics: true,
    child: Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_premiumBlue, Color(0xff0a3d91)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(color: Color(0x33175cd3), blurRadius: 12, offset: Offset(0, 6)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _premiumOutlinedButton({
  required String label,
  required VoidCallback onPressed,
  IconData? icon,
}) {
  return OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor: _dialogText,
      backgroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      side: const BorderSide(color: _premiumBorder, width: 1.2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 20, color: _dialogText),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(label, overflow: TextOverflow.ellipsis),
        ),
      ],
    ),
  );
}

class _PremiumDialogFrame extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget body;
  final String? error;
  final Widget actions;

  const _PremiumDialogFrame({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.body,
    this.error,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: EdgeInsets.zero,
      child: SafeArea(
        child: FractionallySizedBox(
          widthFactor: 0.85,
          heightFactor: 0.85,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final tight = constraints.maxHeight < 260;
              final compact = tight || constraints.maxHeight < 520 || scale > 1.3;
              final horizontal = tight ? 12.0 : (compact ? 14.0 : 20.0);
              final headerVertical = tight ? 6.0 : (compact ? 12.0 : 20.0);
              final headerHeight = tight ? 28.0 : (compact ? 36.0 : 52.0);
              final iconBox = tight ? 24.0 : (compact ? 34.0 : 52.0);
              final iconSize = tight ? 16.0 : (compact ? 20.0 : 28.0);
              final errorMaxHeight = tight
                  ? ((constraints.maxHeight - 102) * 0.6).clamp(0.0, 42.0)
                  : compact
                      ? (constraints.maxHeight * 0.22).clamp(0.0, 72.0)
                      : double.infinity;
              final Widget effectiveActions = compact
                  ? MediaQuery.withClampedTextScaling(
                      maxScaleFactor: tight ? 1.0 : 1.3,
                      child: actions,
                    )
                  : actions;
              return Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: const [
                    BoxShadow(color: Colors.black45, blurRadius: 26, offset: Offset(0, 12)),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: ColoredBox(
                    color: Colors.white,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: horizontal,
                            vertical: headerVertical,
                          ),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [_premiumNavy, _premiumBlue],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: SizedBox(
                            height: headerHeight,
                            child: Row(
                              children: [
                                Container(
                                  width: iconBox,
                                  height: iconBox,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(tight ? 8 : (compact ? 10 : 16)),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.18),
                                    ),
                                  ),
                                  child: Icon(icon, color: Colors.white, size: iconSize),
                                ),
                                SizedBox(width: tight ? 8 : (compact ? 10 : 14)),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          maxLines: 1,
                                          softWrap: false,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 21,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          subtitle,
                                          maxLines: 1,
                                          softWrap: false,
                                          style: TextStyle(
                                            color: Colors.white.withValues(alpha: 0.72),
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            padding: EdgeInsets.fromLTRB(
                              horizontal,
                              tight ? 8 : (compact ? 12 : 18),
                              horizontal,
                              0,
                            ),
                            child: body,
                          ),
                        ),
                        if (error != null)
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              horizontal,
                              tight ? 4 : (compact ? 6 : 10),
                              horizontal,
                              0,
                            ),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(maxHeight: errorMaxHeight),
                              child: SingleChildScrollView(
                                child: MediaQuery.withClampedTextScaling(
                                  maxScaleFactor: tight ? 1.1 : (compact ? 1.5 : 3.0),
                                  child: Text(
                                    error!,
                                    style: const TextStyle(
                                      color: Color(0xffd92d20),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            horizontal,
                            tight ? 4 : (compact ? 8 : 14),
                            horizontal,
                            tight ? 6 : (compact ? 10 : 20),
                          ),
                          child: effectiveActions,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PremiumDateField extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const _PremiumDateField({
    required this.controller,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      readOnly: true,
      onTap: onTap,
      style: const TextStyle(color: _dialogText, fontSize: 16),
      decoration: _premiumDecoration(
        hint: _dateFieldHint,
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onClear != null)
              _labeledIconButton(
                label: 'Clear date',
                icon: Icons.close_rounded,
                onPressed: onClear,
                color: _dialogDim,
                iconSize: 20,
                // Keeps the 20dp glyph at its original center inside the 48dp target.
                padding: const EdgeInsets.only(left: 12),
              ),
            const Padding(
              padding: EdgeInsets.only(right: 14),
              child: Icon(Icons.calendar_today_rounded, color: _premiumBlue, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SettingsTile({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 4)),
        ],
      ),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: _premiumBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: iconColor, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: _dialogText,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(color: _dialogDim, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: _dialogDim, size: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsDialog extends StatelessWidget {
  const _SettingsDialog();

  @override
  Widget build(BuildContext context) {
    return _PremiumDialogFrame(
      icon: Icons.settings_rounded,
      title: 'Settings',
      subtitle: 'My Car',
      actions: SizedBox(
        width: double.infinity,
        child: _premiumOutlinedButton(
          label: 'Close',
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Choose a setting',
            style: TextStyle(color: _dialogText, fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'Manage readings, renewal dates and your saved data.',
            style: TextStyle(color: _dialogDim, fontSize: 13.5, height: 1.35),
          ),
          const SizedBox(height: 16),
          _SettingsTile(
            icon: Icons.speed_rounded,
            iconColor: _premiumBlue,
            iconBg: const Color(0xffe8f0fe),
            title: 'Update reading',
            subtitle: 'Change the current odometer',
            onTap: () => Navigator.pop(context, _SettingsAction.updateReading),
          ),
          const SizedBox(height: 12),
          _SettingsTile(
            icon: Icons.event_repeat_rounded,
            iconColor: const Color(0xff0f766e),
            iconBg: const Color(0xffd8f1ed),
            title: 'Renewal dates',
            subtitle: 'MOT and Permit renewal dates',
            onTap: () => Navigator.pop(context, _SettingsAction.renewalDates),
          ),
          const SizedBox(height: 12),
          _SettingsTile(
            icon: Icons.folder_shared_rounded,
            iconColor: _premiumNavy,
            iconBg: const Color(0xffe3e8f2),
            title: 'Your data',
            subtitle: 'Download or restore a backup',
            onTap: () => Navigator.pop(context, _SettingsAction.yourData),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _UpdateReadingDialog extends StatefulWidget {
  final CarData data;

  const _UpdateReadingDialog({required this.data});

  @override
  State<_UpdateReadingDialog> createState() => _UpdateReadingDialogState();
}

class _UpdateReadingDialogState extends State<_UpdateReadingDialog> {
  late final TextEditingController _ctrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: '${widget.data.odometerMiles}');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _clearError(String _) {
    if (_error != null) setState(() => _error = null);
  }

  void _submit() {
    try {
      final newOdo = CarData.parseMiles(_ctrl.text);
      if (widget.data.oil != null && newOdo < widget.data.oil!.mileageAtChange) {
        throw const FormatException(
          'Odometer is below the oil-change reading. Correct that card first.',
        );
      }
      if (widget.data.insurance != null &&
          newOdo < widget.data.insurance!.periodStartMileage) {
        throw const FormatException(
          'Odometer is below the insurance start reading. Correct that card first.',
        );
      }
      Navigator.pop(context, newOdo);
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('FormatException: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PremiumDialogFrame(
      icon: Icons.speed_rounded,
      title: 'Update reading',
      subtitle: 'Current odometer',
      error: _error,
      actions: Row(
        children: [
          Expanded(
            child: _premiumPrimaryButton(
              label: 'Save',
              icon: Icons.check_rounded,
              onPressed: _submit,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _premiumOutlinedButton(
              label: 'Cancel',
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Odometer reading',
            style: TextStyle(color: _dialogText, fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'Enter the current mileage in miles. The oil and insurance cards update automatically.',
            style: TextStyle(color: _dialogDim, fontSize: 13.5, height: 1.35),
          ),
          const SizedBox(height: 18),
          _premiumFieldLabel('Odometer (miles)'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _premiumBlue, width: 1.2),
            ),
            child: TextField(
              controller: _ctrl,
              keyboardType: TextInputType.number,
              onChanged: _clearError,
              style: const TextStyle(color: _dialogText, fontSize: 17),
              decoration: _premiumDecoration(
                highlighted: true,
                suffixIcon: const Padding(
                  padding: EdgeInsets.only(right: 14),
                  child: Icon(Icons.speed_rounded, color: _premiumBlue, size: 20),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _RenewalDatesResult {
  final DateTime? motRenewal;
  final DateTime? permitRenewal;

  const _RenewalDatesResult({this.motRenewal, this.permitRenewal});
}

class _RenewalDatesDialog extends StatefulWidget {
  final DateTime today;
  final DateTime? motRenewal;
  final DateTime? permitRenewal;

  const _RenewalDatesDialog({
    required this.today,
    this.motRenewal,
    this.permitRenewal,
  });

  @override
  State<_RenewalDatesDialog> createState() => _RenewalDatesDialogState();
}

class _RenewalDatesDialogState extends State<_RenewalDatesDialog> {
  late DateTime? _mot;
  late DateTime? _permit;
  late final TextEditingController _motCtrl;
  late final TextEditingController _permitCtrl;

  @override
  void initState() {
    super.initState();
    _mot = widget.motRenewal;
    _permit = widget.permitRenewal;
    _motCtrl = TextEditingController(text: _mot == null ? '' : _fmtFieldDate(_mot!));
    _permitCtrl = TextEditingController(text: _permit == null ? '' : _fmtFieldDate(_permit!));
  }

  @override
  void dispose() {
    _motCtrl.dispose();
    _permitCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickMot() async {
    final picked = await _pickDialogDate(
      context,
      initialDate: _mot ?? widget.today,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      accent: _premiumBlue,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _mot = picked;
      _motCtrl.text = _fmtFieldDate(picked);
    });
  }

  Future<void> _pickPermit() async {
    final picked = await _pickDialogDate(
      context,
      initialDate: _permit ?? widget.today,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      accent: _premiumBlue,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _permit = picked;
      _permitCtrl.text = _fmtFieldDate(picked);
    });
  }

  void _clearMot() {
    setState(() {
      _mot = null;
      _motCtrl.clear();
    });
  }

  void _clearPermit() {
    setState(() {
      _permit = null;
      _permitCtrl.clear();
    });
  }

  void _submit() {
    Navigator.pop(context, _RenewalDatesResult(motRenewal: _mot, permitRenewal: _permit));
  }

  @override
  Widget build(BuildContext context) {
    return _PremiumDialogFrame(
      icon: Icons.event_repeat_rounded,
      title: 'Renewal dates',
      subtitle: 'MOT and Permit',
      actions: Row(
        children: [
          Expanded(
            child: _premiumPrimaryButton(
              label: 'Save',
              icon: Icons.check_rounded,
              onPressed: _submit,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _premiumOutlinedButton(
              label: 'Cancel',
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Set renewal dates',
            style: TextStyle(color: _dialogText, fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'Pick each renewal date, or clear a date if it does not apply.',
            style: TextStyle(color: _dialogDim, fontSize: 13.5, height: 1.35),
          ),
          const SizedBox(height: 18),
          _premiumFieldLabel('MOT date'),
          const SizedBox(height: 8),
          _PremiumDateField(
            controller: _motCtrl,
            onTap: _pickMot,
            onClear: _mot == null ? null : _clearMot,
          ),
          const SizedBox(height: 16),
          _premiumFieldLabel('Permit date'),
          const SizedBox(height: 8),
          _PremiumDateField(
            controller: _permitCtrl,
            onTap: _pickPermit,
            onClear: _permit == null ? null : _clearPermit,
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _YourDataDialog extends StatelessWidget {
  final _PersistenceStatus status;

  const _YourDataDialog({required this.status});

  @override
  Widget build(BuildContext context) {
    final failed = status == _PersistenceStatus.failed;
    final label = switch (status) {
      _PersistenceStatus.loaded => 'Status: Loaded',
      _PersistenceStatus.saved => 'Status: Saved',
      _PersistenceStatus.failed => 'Status: Save failed',
    };
    return _PremiumDialogFrame(
      icon: Icons.folder_shared_rounded,
      title: 'Your data',
      subtitle: 'Backup and restore',
      actions: SizedBox(
        width: double.infinity,
        child: _premiumOutlinedButton(
          label: 'Close',
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: failed ? const Color(0xfffef3f2) : const Color(0xffeaf7ef),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: failed ? const Color(0xfffecdca) : const Color(0xffbfe5ce),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  failed ? Icons.error_outline_rounded : Icons.check_circle_rounded,
                  color: failed ? const Color(0xffd92d20) : const Color(0xff15803d),
                  size: 26,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: failed ? const Color(0xffd92d20) : _dialogText,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: _premiumPrimaryButton(
              label: 'Download backup',
              icon: Icons.download_rounded,
              onPressed: () => Navigator.pop(context, _DataAction.export),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: _premiumOutlinedButton(
              label: 'Restore from backup',
              icon: Icons.restore_rounded,
              onPressed: () => Navigator.pop(context, _DataAction.restore),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

String _formatExportDate(String? iso) {
  if (iso == null) return '—';
  final d = DateTime.tryParse(iso);
  if (d == null) return '—';
  return fmtDate(DateTime(d.year, d.month, d.day));
}

class _CompareRow extends StatelessWidget {
  final String label;
  final String backup;
  final String current;

  const _CompareRow({
    required this.label,
    required this.backup,
    required this.current,
  });

  @override
  Widget build(BuildContext context) {
    const labelStyle = TextStyle(
      color: _dialogDim,
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
    );
    const valueStyle = TextStyle(
      color: _dialogText,
      fontSize: 14,
      fontWeight: FontWeight.w700,
    );
    final value = '$backup → $current';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;
          if (largeText || constraints.maxWidth < 200) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: labelStyle),
                const SizedBox(height: 2),
                SizedBox(
                  width: double.infinity,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(value, style: valueStyle),
                  ),
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: Text(label, style: labelStyle)),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.55),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(value, style: valueStyle),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _InvalidBackupDialog extends StatelessWidget {
  final String reason;

  const _InvalidBackupDialog({required this.reason});

  @override
  Widget build(BuildContext context) {
    return _PremiumDialogFrame(
      icon: Icons.error_outline_rounded,
      title: 'Invalid backup file',
      subtitle: 'Nothing was changed',
      actions: Row(
        children: [
          Expanded(
            child: _premiumOutlinedButton(
              label: 'Close',
              onPressed: () => Navigator.pop(context, false),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _premiumPrimaryButton(
              label: 'Try another file',
              icon: Icons.file_open_rounded,
              onPressed: () => Navigator.pop(context, true),
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'This file cannot be restored',
            style: TextStyle(color: _dialogText, fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xfffef3f2),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xfffecdca)),
            ),
            child: Text(
              reason,
              style: const TextStyle(
                color: Color(0xffd92d20),
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _RestorePreviewDialog extends StatelessWidget {
  final CarData backup;
  final CarData current;

  const _RestorePreviewDialog({required this.backup, required this.current});

  @override
  Widget build(BuildContext context) {
    return _PremiumDialogFrame(
      icon: Icons.restore_rounded,
      title: 'Restore from backup',
      subtitle: 'Review before restoring',
      actions: Row(
        children: [
          Expanded(
            child: _premiumOutlinedButton(
              label: 'Cancel',
              onPressed: () => Navigator.pop(context, false),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _premiumPrimaryButton(
              label: 'Restore',
              icon: Icons.restore_rounded,
              onPressed: () => Navigator.pop(context, true),
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xfff0f5ff),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xffd6e4ff)),
            ),
            child: Row(
              children: [
                const Icon(Icons.event_rounded, color: _premiumBlue, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Export date: ${_formatExportDate(backup.exportedAt)}',
                    style: const TextStyle(
                      color: _dialogText,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Backup → Current',
            style: TextStyle(color: _dialogText, fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: _premiumBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _premiumBorder),
            ),
            child: Column(
              children: [
                _CompareRow(
                  label: 'Odometer',
                  backup: formatThousands(backup.odometerMiles),
                  current: formatThousands(current.odometerMiles),
                ),
                if (backup.oil != null || current.oil != null)
                  _CompareRow(
                    label: 'Oil miles left',
                    backup: backup.oil == null
                        ? 'Not set'
                        : formatThousands(
                            oilRemainingMiles(
                              backup.odometerMiles,
                              backup.oil!.mileageAtChange,
                            ),
                          ),
                    current: current.oil == null
                        ? 'Not set'
                        : formatThousands(
                            oilRemainingMiles(
                              current.odometerMiles,
                              current.oil!.mileageAtChange,
                            ),
                          ),
                  ),
                if (backup.insurance != null || current.insurance != null)
                  _CompareRow(
                    label: 'Insurance miles left',
                    backup: backup.insurance == null
                        ? 'Not set'
                        : formatThousands(
                            insuranceRemainingMiles(
                              backup.odometerMiles,
                              backup.insurance!.periodStartMileage,
                              backup.insurance!.allowanceMiles,
                            ),
                          ),
                    current: current.insurance == null
                        ? 'Not set'
                        : formatThousands(
                            insuranceRemainingMiles(
                              current.odometerMiles,
                              current.insurance!.periodStartMileage,
                              current.insurance!.allowanceMiles,
                            ),
                          ),
                  ),
              ],
            ),
          ),
          if (backup.odometerMiles < current.odometerMiles) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xfffef3f2),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xfffecdca)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded, color: Color(0xffd92d20), size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Warning: backup odometer is lower than current.',
                      style: TextStyle(
                        color: Color(0xffd92d20),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final bool set;
  final double fraction;
  _RingPainter({required this.set, required this.fraction});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 4.5) / 2;
    final trackPaint = Paint()
      ..color = const Color(0xffd8f1ed)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5;
    if (!set) {
      // dashed ring
      const segments = 20;
      for (int i = 0; i < segments; i++) {
        final start = i * (2 * math.pi / segments);
        final sweep = (2 * math.pi / segments) * 0.5;
        canvas.drawArc(Rect.fromCircle(center: center, radius: radius), start, sweep, false, trackPaint);
      }
      return;
    }
    canvas.drawCircle(center, radius, trackPaint);
    final arcPaint = Paint()
      ..color = const Color(0xff0f766e)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * fraction,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.set != set || old.fraction != fraction;
}

// ---------- json helpers ----------

dynamic _jsonDecode(String s) => jsonDecode(s);

String _jsonEncode(Map<String, dynamic> m) =>
    const JsonEncoder.withIndent('  ').convert(m);
