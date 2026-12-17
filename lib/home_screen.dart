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

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  CarData _data = CarData.empty();
  bool _loading = true;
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

  Future<void> _load() async {
    try {
      final store = await dataStore();
      final d = await store.load();
      if (mounted) {
        setState(() {
          _data = d;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  DateTime get _today =>
      DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);

  Future<void> _save(CarData d) async {
    final store = await dataStore();
    await store.save(d);
    if (mounted) setState(() => _data = d);
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? const Color(0xffd92d20) : null,
    ));
  }

  // ---------- forms ----------

  Future<void> _showUpdateReading() async {
    final ctrl = TextEditingController(text: '${_data.odometerMiles}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update reading'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Odometer (miles)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final newOdo = CarData.parseMiles(ctrl.text);
      if (_data.oil != null && newOdo < _data.oil!.mileageAtChange) {
        throw const FormatException('Odometer is below the oil-change reading. Correct that card first.');
      }
      if (_data.insurance != null && newOdo < _data.insurance!.periodStartMileage) {
        throw const FormatException('Odometer is below the insurance start reading. Correct that card first.');
      }
      final different = newOdo != _data.odometerMiles;
      final updated = different ? _today : _data.odometerUpdated;
      await _save(_data.copyWith(odometerMiles: newOdo, odometerUpdated: updated));
    } catch (e) {
      _snack(e.toString().replaceFirst('FormatException: ', ''), error: true);
    }
  }

  Future<void> _showOilForm() async {
    final result = await showDialog<_OilFormResult>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (_) => _OilChangeDialog(
        currentOdometer: _data.odometerMiles,
        today: _today,
        warnBelowMiles: _data.oil?.warnBelowMiles,
      ),
    );
    if (result == null) return;
    try {
      await _save(_data.copyWith(
        oil: OilData(
          lastChangeDate: result.date,
          mileageAtChange: result.mileageAtChange,
          warnBelowMiles: result.warnBelowMiles,
        ),
      ));
    } catch (e) {
      _snack(e.toString().replaceFirst('FormatException: ', ''), error: true);
    }
  }

  Future<void> _showInsuranceForm() async {
    final ins = _data.insurance;
    final allowanceCtrl = TextEditingController(text: ins == null ? '' : '${ins.allowanceMiles}');
    final startMilesCtrl = TextEditingController(text: ins == null ? '${_data.odometerMiles}' : '${ins.periodStartMileage}');
    final startDateCtrl = TextEditingController(text: ins == null ? '' : fmtDate(ins.periodStart));
    final endDateCtrl = TextEditingController(text: ins == null ? '' : fmtDate(ins.periodEnd));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Insurance allowance'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: allowanceCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Allowance (miles)'),
              ),
              TextField(
                controller: startMilesCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Period start mileage'),
              ),
              TextField(
                controller: startDateCtrl,
                decoration: const InputDecoration(labelText: 'Period start date (DD/MM/YYYY)'),
              ),
              TextField(
                controller: endDateCtrl,
                decoration: const InputDecoration(labelText: 'Period end date (DD/MM/YYYY)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final allowance = CarData.parseMiles(allowanceCtrl.text);
      final startMiles = CarData.parseMiles(startMilesCtrl.text);
      final start = CarData.parseDateDmy(startDateCtrl.text);
      final end = CarData.parseDateDmy(endDateCtrl.text);
      CarData.requireInsuranceValid(allowance, start, end);
      if (_data.odometerMiles > 0 && startMiles > _data.odometerMiles) {
        throw const FormatException('Period start mileage cannot exceed odometer');
      }
      await _save(_data.copyWith(
        insurance: InsuranceData(
          allowanceMiles: allowance,
          periodStartMileage: startMiles,
          periodStart: start,
          periodEnd: end,
        ),
      ));
    } catch (e) {
      _snack(e.toString().replaceFirst('FormatException: ', ''), error: true);
    }
  }

  Future<void> _showRenewalForm() async {
    final motCtrl = TextEditingController(text: _data.motRenewal == null ? '' : fmtDate(_data.motRenewal!));
    final permitCtrl = TextEditingController(text: _data.permitRenewal == null ? '' : fmtDate(_data.permitRenewal!));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Renewal dates'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: motCtrl,
              decoration: const InputDecoration(labelText: 'MOT date (DD/MM/YYYY)'),
            ),
            TextField(
              controller: permitCtrl,
              decoration: const InputDecoration(labelText: 'Permit date (DD/MM/YYYY)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      CarData newData = _data;
      final motText = motCtrl.text.trim();
      if (motText.isEmpty) {
        newData = newData.copyWith(clearMot: true);
      } else {
        newData = newData.copyWith(motRenewal: CarData.parseDateDmy(motText));
      }
      final permitText = permitCtrl.text.trim();
      if (permitText.isEmpty) {
        newData = newData.copyWith(clearPermit: true);
      } else {
        newData = newData.copyWith(permitRenewal: CarData.parseDateDmy(permitText));
      }
      await _save(newData);
    } catch (e) {
      _snack(e.toString().replaceFirst('FormatException: ', ''), error: true);
    }
  }

  Future<void> _showYourData() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Your data'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Status: Saved'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                _exportBackup();
              },
              child: const Text('Download backup'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                Navigator.pop(ctx);
                _restoreBackup();
              },
              child: const Text('Restore from backup'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ],
      ),
    );
  }

  Future<void> _exportBackup() async {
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
      _snack('Export failed: $e', error: true);
    }
  }

  String _encodeJson(Map<String, dynamic> m) {
    // use dart:convert
    // ignore: avoid_dynamic_calls
    return _jsonEncode(m);
  }

  Future<void> _restoreBackup() async {
    try {
      final content = await importDataFile();
      if (content == null) {
        _snack('Restore cancelled');
        return;
      }
      CarData backup;
      try {
        final decoded = _jsonDecode(content);
        backup = CarData.fromJson(decoded);
      } catch (e) {
        if (mounted) _snack('Invalid backup file', error: true);
        return;
      }
      if (!mounted) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Restore from backup'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Export date: ${backup.exportedAt ?? '—'}'),
                const SizedBox(height: 8),
                const Text('Backup → Current', style: TextStyle(fontWeight: FontWeight.w600)),
                _compareLine('Odometer', backup.odometerMiles, _data.odometerMiles),
                if (backup.oil != null || _data.oil != null)
                  _compareLine('Oil miles left', backup.oil == null ? 0 : oilRemainingMiles(backup.odometerMiles, backup.oil!.mileageAtChange), _data.oil == null ? 0 : oilRemainingMiles(_data.odometerMiles, _data.oil!.mileageAtChange)),
                if (backup.insurance != null || _data.insurance != null)
                  _compareLine('Insurance miles left', backup.insurance == null ? 0 : insuranceRemainingMiles(backup.odometerMiles, backup.insurance!.periodStartMileage, backup.insurance!.allowanceMiles), _data.insurance == null ? 0 : insuranceRemainingMiles(_data.odometerMiles, _data.insurance!.periodStartMileage, _data.insurance!.allowanceMiles)),
                const SizedBox(height: 8),
                if (backup.odometerMiles < _data.odometerMiles)
                  const Text(
                    'Warning: backup odometer is lower than current.',
                    style: TextStyle(color: Color(0xffd92d20)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Restore')),
          ],
        ),
      );
      if (confirm != true) return;
      await _save(backup);
      if (mounted) _snack('Restored');
    } catch (e) {
      _snack('Restore failed: $e', error: true);
    }
  }

  Widget _compareLine(String label, int backup, int current) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text('$label: ${formatThousands(backup)} → ${formatThousands(current)}'),
    );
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
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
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
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Odometer', style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    formatThousands(data.odometerMiles),
                    style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 6),
                  const Text('miles', style: TextStyle(color: Colors.white70, fontSize: 16)),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                data.odometerUpdated == null ? 'Updated —' : 'Updated ${fmtDate(data.odometerUpdated!)}',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 14),
              ),
            ],
          ),
          Positioned(
            top: 0,
            right: 0,
            child: SizedBox(
              width: 48,
              height: 48,
              child: PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: Colors.white),
                onSelected: (v) {
                  if (v == 'update') _showUpdateReading();
                  if (v == 'renewals') _showRenewalForm();
                  if (v == 'data') _showYourData();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'update', child: Text('Update reading')),
                  PopupMenuItem(value: 'renewals', child: Text('Renewal dates')),
                  PopupMenuItem(value: 'data', child: Text('Your data')),
                ],
              ),
            ),
          ),
        ],
      ),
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
    final warning = !empty && oilWarningActive(data.odometerMiles, oil.mileageAtChange, oil.warnBelowMiles);
    final deep = warning ? const Color(0xffb54708) : const Color(0xffc2410c);
    final fill = warning ? const Color(0xfffef3c7) : const Color(0xfffde8d8);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.water_drop, color: deep),
              const SizedBox(width: 6),
              Text('Oil change', style: TextStyle(color: deep, fontWeight: FontWeight.w600)),
              const Spacer(),
              SizedBox(
                width: 40,
                height: 40,
                child: IconButton(
                  onPressed: _showOilForm,
                  tooltip: 'Oil change',
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.more_vert, color: deep, size: 20),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                figure,
                style: TextStyle(color: deep, fontSize: 29, fontWeight: FontWeight.w600),
              ),
              if (!empty) ...[
                const SizedBox(width: 8),
                _statusPill(status),
              ],
            ],
          ),
          const SizedBox(height: 8),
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
              Text(usage, style: TextStyle(color: deep, fontSize: 13)),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(() => _oilExpanded = !_oilExpanded),
                child: Icon(
                  _oilExpanded ? Icons.expand_less : Icons.expand_more,
                  color: deep,
                ),
              ),
            ],
          ),
          if (_oilExpanded) ...[
            const SizedBox(height: 8),
            if (empty)
              Text('Not set', style: TextStyle(color: deep, fontSize: 13))
            else ...[
              Text('Last change ${fmtDate(oil.lastChangeDate)}', style: TextStyle(color: deep, fontSize: 13)),
              Text('Due at ${formatThousands(oil.mileageAtChange + oilLimitMiles)} miles', style: TextStyle(color: deep, fontSize: 13)),
            ],
          ],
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.shield, color: deep),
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
              SizedBox(
                width: 40,
                height: 40,
                child: PopupMenuButton<String>(
                  icon: Icon(Icons.more_vert, color: deep, size: 20),
                  onSelected: (_) => _showInsuranceForm(),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Insurance allowance')),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                figure,
                style: TextStyle(color: deep, fontSize: 29, fontWeight: FontWeight.w600),
              ),
              if (!empty) ...[
                const SizedBox(width: 8),
                _statusPill(status),
              ],
            ],
          ),
          const SizedBox(height: 8),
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
              Text(usage, style: TextStyle(color: deep, fontSize: 13)),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(() => _insExpanded = !_insExpanded),
                child: Icon(
                  _insExpanded ? Icons.expand_less : Icons.expand_more,
                  color: deep,
                ),
              ),
            ],
          ),
          if (_insExpanded) ...[
            const SizedBox(height: 8),
            if (empty)
              Text('Not set', style: TextStyle(color: deep, fontSize: 13))
            else ...[
              // period time bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(fmtDate(ins.periodStart), style: TextStyle(color: deep, fontSize: 12)),
                  Text('${insuranceTimePercent(ins.periodStart, ins.periodEnd, today)}%', style: TextStyle(color: deep, fontSize: 12)),
                  Text(fmtDate(ins.periodEnd), style: TextStyle(color: deep, fontSize: 12)),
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
              Text('Limit at ${formatThousands(ins.periodStartMileage + ins.allowanceMiles)} miles', style: TextStyle(color: deep, fontSize: 13)),
            ],
          ],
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
    return Column(
      children: [
        SizedBox(
          width: 134,
          height: 134,
          child: CustomPaint(
            painter: _RingPainter(set: has, fraction: fraction),
            child: Center(
              child: has
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (expired)
                          Text('Expired', style: TextStyle(color: deep, fontSize: 16, fontWeight: FontWeight.w600))
                        else ...[
                          Text('$days', style: TextStyle(color: deep, fontSize: 22, fontWeight: FontWeight.w600)),
                          const Text('days left', style: TextStyle(color: Color(0xff0f766e), fontSize: 11)),
                        ],
                      ],
                    )
                  : const Text('Not set', style: TextStyle(color: Color(0xff5b6b82), fontSize: 14)),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(title, style: const TextStyle(color: Color(0xff0f1b2d), fontSize: 14)),
        Text(has ? fmtDate(date) : 'Not set', style: const TextStyle(color: Color(0xff5b6b82), fontSize: 14)),
      ],
    );
  }
}

class _OilFormResult {
  final DateTime date;
  final int mileageAtChange;
  final int? warnBelowMiles;

  const _OilFormResult({
    required this.date,
    required this.mileageAtChange,
    this.warnBelowMiles,
  });
}

class _OilChangeDialog extends StatefulWidget {
  final int currentOdometer;
  final DateTime today;
  final int? warnBelowMiles;

  const _OilChangeDialog({
    required this.currentOdometer,
    required this.today,
    this.warnBelowMiles,
  });

  @override
  State<_OilChangeDialog> createState() => _OilChangeDialogState();
}

class _OilChangeDialogState extends State<_OilChangeDialog> {
  static const _deep = Color(0xffc2410c);
  static const _fill = Color(0xfffde8d8);
  static const _edge = Color(0xfff2b99a);
  static const _text = Color(0xff0f1b2d);
  static const _dim = Color(0xff5b6b82);

  late DateTime _date;
  late final TextEditingController _dateCtrl;
  late final TextEditingController _milesCtrl;
  late final TextEditingController _warnCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _date = DateTime(widget.today.year, widget.today.month, widget.today.day);
    _dateCtrl = TextEditingController(text: _fmtFieldDate(_date));
    _milesCtrl = TextEditingController(text: '${widget.currentOdometer}');
    _warnCtrl = TextEditingController(
      text: widget.warnBelowMiles == null ? '' : '${widget.warnBelowMiles}',
    );
  }

  @override
  void dispose() {
    _dateCtrl.dispose();
    _milesCtrl.dispose();
    _warnCtrl.dispose();
    super.dispose();
  }

  String _fmtFieldDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')} / ${d.month.toString().padLeft(2, '0')} / ${d.year}';

  void _clearError(String _) {
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      builder: (ctx, child) {
        final theme = Theme.of(ctx);
        return Theme(
          data: theme.copyWith(
            colorScheme: theme.colorScheme.copyWith(primary: _deep, onPrimary: Colors.white),
          ),
          child: child!,
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = DateTime(picked.year, picked.month, picked.day);
      _dateCtrl.text = _fmtFieldDate(_date);
      _error = null;
    });
  }

  void _submit() {
    try {
      final miles = CarData.parseMiles(_milesCtrl.text);
      if (miles > widget.currentOdometer) {
        throw const FormatException('Mileage at change cannot exceed odometer');
      }
      final warnText = _warnCtrl.text.trim();
      final warn = warnText.isEmpty ? null : CarData.parseMiles(warnText);
      Navigator.pop(
        context,
        _OilFormResult(date: _date, mileageAtChange: miles, warnBelowMiles: warn),
      );
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('FormatException: ', ''));
    }
  }

  InputDecoration _decoration({String? hint, Widget? suffixIcon, bool highlighted = false}) {
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xff8a97a8), fontSize: 16),
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      suffixIcon: suffixIcon,
      enabledBorder: border(highlighted ? _deep : _edge, highlighted ? 1.8 : 1.2),
      focusedBorder: border(_deep, 2.2),
      border: border(highlighted ? _deep : _edge, highlighted ? 1.8 : 1.2),
    );
  }

  Widget _label(String text) => Text(
        text,
        style: const TextStyle(color: _text, fontSize: 14, fontWeight: FontWeight.w500),
      );

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: EdgeInsets.zero,
      child: FractionallySizedBox(
        widthFactor: 0.8,
        heightFactor: 0.8,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          decoration: BoxDecoration(
            color: _fill,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _edge, width: 1.2),
            boxShadow: const [
              BoxShadow(color: Colors.black26, blurRadius: 18, offset: Offset(0, 8)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.water_drop_outlined, color: _deep, size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Oil change',
                      style: TextStyle(color: _text, fontSize: 20, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const Icon(Icons.more_vert, color: _dim, size: 22),
                ],
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Divider(height: 1, thickness: 1, color: _edge),
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Set up oil tracking',
                        style: TextStyle(color: _text, fontSize: 18, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'The next change is due ${formatThousands(oilLimitMiles)} miles after this one.',
                        style: const TextStyle(color: _dim, fontSize: 13.5, height: 1.35),
                      ),
                      const SizedBox(height: 18),
                      _label('Date of change'),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: _deep, width: 1.2),
                        ),
                        child: TextField(
                          controller: _dateCtrl,
                          readOnly: true,
                          onTap: _pickDate,
                          style: const TextStyle(color: _text, fontSize: 16),
                          decoration: _decoration(
                            highlighted: true,
                            suffixIcon: const Padding(
                              padding: EdgeInsets.only(right: 12),
                              child: Icon(Icons.calendar_today_outlined, color: _text, size: 20),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _label('Mileage at change'),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _milesCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: _clearError,
                        style: const TextStyle(color: _text, fontSize: 16),
                        decoration: _decoration(),
                      ),
                      const SizedBox(height: 16),
                      _label('Warn me below (miles left)'),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _warnCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: _clearError,
                        style: const TextStyle(color: _text, fontSize: 16),
                        decoration: _decoration(hint: 'Optional'),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Optional. The card turns amber at this level. Leave blank for no warning.',
                        style: TextStyle(color: _dim, fontSize: 12.5, height: 1.35),
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            _error!,
                            style: const TextStyle(color: Color(0xffd92d20), fontSize: 13),
                          ),
                        ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton(
                    onPressed: _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: _deep,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    child: const Text('Save oil change'),
                  ),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: _text,
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                      side: const BorderSide(color: _edge, width: 1.2),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ],
          ),
        ),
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
