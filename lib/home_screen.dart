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
      ),
    );
    if (result == null) return;
    try {
      await _save(_data.copyWith(
        oil: OilData(
          lastChangeDate: result.date,
          mileageAtChange: result.mileageAtChange,
        ),
      ));
    } catch (e) {
      _snack(e.toString().replaceFirst('FormatException: ', ''), error: true);
    }
  }

  Future<void> _showInsuranceForm() async {
    final result = await showDialog<_InsuranceFormResult>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (_) => _InsuranceSetupDialog(
        currentOdometer: _data.odometerMiles,
        today: _today,
        insurance: _data.insurance,
      ),
    );
    if (result == null) return;
    try {
      await _save(_data.copyWith(
        insurance: InsuranceData(
          allowanceMiles: result.allowanceMiles,
          periodStartMileage: result.periodStartMileage,
          periodStart: result.periodStart,
          periodEnd: result.periodEnd,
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
    final deep = const Color(0xffc2410c);
    final fill = const Color(0xfffde8d8);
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
              if (!empty && status != 'On track') ...[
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
                child: IconButton(
                  onPressed: _showInsuranceForm,
                  tooltip: 'Insurance allowance',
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
              if (!empty && status != 'On track') ...[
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

const Color _dialogText = Color(0xff0f1b2d);
const Color _dialogDim = Color(0xff5b6b82);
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
  Color hintColor = const Color(0xff8a97a8),
  Widget? suffixIcon,
  bool highlighted = false,
}) {
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: hintColor, fontSize: 16),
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
  final picked = await showDatePicker(
    context: context,
    initialDate: initialDate,
    firstDate: firstDate,
    lastDate: lastDate,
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
      child: FractionallySizedBox(
        widthFactor: 0.85,
        heightFactor: 0.85,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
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
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: deep, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: _dialogText,
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Icon(Icons.more_vert, color: _dialogDim, size: 22),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Divider(height: 1, thickness: 1, color: edge),
              ),
              Expanded(child: SingleChildScrollView(child: body)),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    error!,
                    style: const TextStyle(color: Color(0xffd92d20), fontSize: 13),
                  ),
                ),
              const SizedBox(height: 12),
              actions,
            ],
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

  const _OilChangeDialog({required this.currentOdometer, required this.today});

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
    _date = DateTime(widget.today.year, widget.today.month, widget.today.day);
    _dateCtrl = TextEditingController(text: _fmtFieldDate(_date));
    _milesCtrl = TextEditingController(text: '${widget.currentOdometer}');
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

class _InsuranceSetupDialog extends StatefulWidget {
  final int currentOdometer;
  final DateTime today;
  final InsuranceData? insurance;

  const _InsuranceSetupDialog({
    required this.currentOdometer,
    required this.today,
    this.insurance,
  });

  @override
  State<_InsuranceSetupDialog> createState() => _InsuranceSetupDialogState();
}

class _InsuranceSetupDialogState extends State<_InsuranceSetupDialog> {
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
      _error = null;
    });
  }

  Future<void> _pickEndDate() async {
    final lastDate = DateTime(2100, 12, 31);
    var firstDate = _startDate == null
        ? DateTime(1900)
        : _startDate!.add(const Duration(days: 1));
    if (firstDate.isAfter(lastDate)) firstDate = lastDate;
    var initialDate = _endDate ??
        (_startDate == null ? widget.today : _startDate!.add(const Duration(days: 365)));
    if (initialDate.isBefore(firstDate)) initialDate = firstDate;
    if (initialDate.isAfter(lastDate)) initialDate = lastDate;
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
      if (widget.currentOdometer > 0 && startMiles > widget.currentOdometer) {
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

  InputDecoration _dateDecoration(String hint) => _dialogDecoration(
        deep: _insDeep,
        edge: _insEdge,
        hint: hint,
        hintColor: _dialogText,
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
            decoration: _dateDecoration('dd / mm / yyyy'),
          ),
          const SizedBox(height: 14),
          _dialogLabel('Period end date'),
          const SizedBox(height: 8),
          TextField(
            controller: _endDateCtrl,
            readOnly: true,
            onTap: _pickEndDate,
            style: const TextStyle(color: _dialogText, fontSize: 16),
            decoration: _dateDecoration('dd / mm / yyyy'),
          ),
          const SizedBox(height: 8),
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
