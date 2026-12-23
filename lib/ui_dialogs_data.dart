part of 'home_screen.dart';

enum _DataAction { export, restore }
const Color _premiumBg = Color(0xfff4f6fa);

class _YourDataDialog extends StatelessWidget {
  final _PersistenceStatus status;
  final String? plate;

  const _YourDataDialog({required this.status, this.plate});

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
      title: _withPlate('Your data', plate),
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

String _restoreDateValue(DateTime? date) =>
    date == null ? 'Not set' : fmtDate(date);

class _CompareRow extends StatelessWidget {
  final String label;
  final String backup;
  final String? current;
  final bool changed;

  const _CompareRow({
    required this.label,
    required this.backup,
    this.current,
    this.changed = false,
  });

  @override
  Widget build(BuildContext context) {
    const labelStyle = TextStyle(
      color: _dialogDim,
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
    );
    final valueStyle = TextStyle(
      color: changed ? _premiumBlue : _dialogText,
      fontSize: 14,
      fontWeight: FontWeight.w700,
    );
    final value = current == null ? backup : '$backup → $current';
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

Widget _restoreMessageBox(
  String text, {
  IconData icon = Icons.warning_amber_rounded,
  bool warning = true,
}) {
  final accent = warning ? const Color(0xffd92d20) : _premiumBlue;
  final background = warning ? const Color(0xfffef3f2) : const Color(0xfff0f5ff);
  final border = warning ? const Color(0xfffecdca) : const Color(0xffd6e4ff);
  return Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: border),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: accent, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: warning ? accent : _dialogText,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
        ),
      ],
    ),
  );
}

bool _sameCarOrder(AppData a, AppData b) {
  if (a.cars.length != b.cars.length) return false;
  for (var i = 0; i < a.cars.length; i++) {
    if (a.cars[i].canonicalPlate != b.cars[i].canonicalPlate) return false;
  }
  return true;
}

bool _sameCarSet(AppData a, AppData b) {
  if (a.cars.length != b.cars.length) return false;
  final canonicals = a.cars.map((c) => c.canonicalPlate).toSet();
  if (canonicals.length != a.cars.length) return false;
  return b.cars.every((c) => canonicals.contains(c.canonicalPlate));
}

String _carOilDate(CarData car) => _restoreDateValue(car.oil?.lastChangeDate);
String _carOilMileage(CarData car) =>
    car.oil == null ? 'Not set' : formatThousands(car.oil!.mileageAtChange);
String _carOilLeft(CarData car) => car.oil == null
    ? 'Not set'
    : formatThousands(
        oilRemainingMiles(car.odometerMiles, car.oil!.mileageAtChange),
      );
String _carInsuranceAllowance(CarData car) => car.insurance == null
    ? 'Not set'
    : formatThousands(car.insurance!.allowanceMiles);
String _carInsuranceStartMileage(CarData car) => car.insurance == null
    ? 'Not set'
    : formatThousands(car.insurance!.periodStartMileage);
String _carInsuranceStartDate(CarData car) =>
    _restoreDateValue(car.insurance?.periodStart);
String _carInsuranceEndDate(CarData car) =>
    _restoreDateValue(car.insurance?.periodEnd);
String _carInsuranceLeft(CarData car) => car.insurance == null
    ? 'Not set'
    : formatThousands(
        insuranceRemainingMiles(
          car.odometerMiles,
          car.insurance!.periodStartMileage,
          car.insurance!.allowanceMiles,
        ),
      );

class _RestoreCarCard extends StatelessWidget {
  final CarData car;
  final CarData? shared;
  final bool isSelectedAfterRestore;
  final List<RestoreWarning> warnings;

  const _RestoreCarCard({
    required this.car,
    required this.shared,
    required this.isSelectedAfterRestore,
    required this.warnings,
  });

  List<Widget> _rows() {
    final other = shared;
    final rows = <Widget>[];
    void add(String label, String backup, String? current) {
      rows.add(
        _CompareRow(
          label: label,
          backup: backup,
          current: current,
          changed: current != null && backup != current,
        ),
      );
    }

    if (other != null && car.plate != other.plate) {
      add('Number plate', car.plate, other.plate);
    }
    if (car.brand != null || other?.brand != null) {
      add(
        'Car brand',
        car.brand?.name ?? 'Not set',
        other == null ? null : (other.brand?.name ?? 'Not set'),
      );
    }
    add(
      'Odometer',
      formatThousands(car.odometerMiles),
      other == null ? null : formatThousands(other.odometerMiles),
    );
    if (other != null) {
      final backupUpdated = _restoreDateValue(car.odometerUpdated);
      final currentUpdated = _restoreDateValue(other.odometerUpdated);
      if (backupUpdated != currentUpdated) {
        add('Odometer updated', backupUpdated, currentUpdated);
      }
    } else if (car.odometerUpdated != null) {
      add('Odometer updated', fmtDate(car.odometerUpdated!), null);
    }
    if (car.oil != null || other?.oil != null) {
      add('Oil last change', _carOilDate(car), other == null ? null : _carOilDate(other));
      add(
        'Oil mileage at change',
        _carOilMileage(car),
        other == null ? null : _carOilMileage(other),
      );
      add('Oil miles left', _carOilLeft(car), other == null ? null : _carOilLeft(other));
    }
    if (car.insurance != null || other?.insurance != null) {
      add(
        'Insurance allowance',
        _carInsuranceAllowance(car),
        other == null ? null : _carInsuranceAllowance(other),
      );
      add(
        'Insurance start mileage',
        _carInsuranceStartMileage(car),
        other == null ? null : _carInsuranceStartMileage(other),
      );
      add(
        'Insurance start date',
        _carInsuranceStartDate(car),
        other == null ? null : _carInsuranceStartDate(other),
      );
      add(
        'Insurance end date',
        _carInsuranceEndDate(car),
        other == null ? null : _carInsuranceEndDate(other),
      );
      add(
        'Insurance miles left',
        _carInsuranceLeft(car),
        other == null ? null : _carInsuranceLeft(other),
      );
    }
    add(
      'MOT renewal',
      _restoreDateValue(car.motRenewal),
      other == null ? null : _restoreDateValue(other.motRenewal),
    );
    add(
      'Permit renewal',
      _restoreDateValue(car.permitRenewal),
      other == null ? null : _restoreDateValue(other.permitRenewal),
    );
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _premiumBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _premiumBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  car.plate,
                  style: const TextStyle(
                    color: _dialogText,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (isSelectedAfterRestore)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: _premiumBlue.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Current',
                    style: TextStyle(
                      color: _premiumBlue,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          ..._rows(),
          for (final warning in warnings) ...[
            const SizedBox(height: 8),
            _restoreMessageBox(warning.message),
          ],
        ],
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
  final BackupData backup;
  final AppData? current;

  const _RestorePreviewDialog({required this.backup, this.current});

  @override
  Widget build(BuildContext context) {
    final backupData = backup.data;
    final backupCars = backupData.cars;
    final currentData = current;
    final unreadable = currentData == null;
    final currentCars = currentData?.cars ?? const <CarData>[];
    final backupSelected = backupData.selectedCar;
    final currentSelected = currentData?.selectedCar;
    final warnings = currentData == null
        ? const <RestoreWarning>[]
        : restoreRegressionWarnings(backup, currentData);
    final selectedChanged =
        currentData != null && backupData.selected != currentData.selected;
    final orderChanged = currentData != null &&
        _sameCarSet(backupData, currentData) &&
        !_sameCarOrder(backupData, currentData);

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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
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
                const SizedBox(height: 10),
                const Text(
                  'Restore will replace all current data.',
                  style: TextStyle(
                    color: _dialogText,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  unreadable
                      ? 'Backup cars: ${backupCars.length}'
                      : 'Current cars: ${currentCars.length} · Backup cars: ${backupCars.length}',
                  style: const TextStyle(
                    color: _dialogDim,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Selected plate after restore: ${backupSelected?.plate ?? 'None'}',
                  style: const TextStyle(
                    color: _dialogText,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (selectedChanged) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Selected plate changes from ${currentSelected?.plate ?? 'None'} to ${backupSelected?.plate ?? 'None'}.',
                    style: const TextStyle(
                      color: _dialogDim,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (backupCars.isEmpty) ...[
            const SizedBox(height: 12),
            _restoreMessageBox(
              'Warning: this backup contains no cars. Restoring it will erase all current data.',
            ),
          ],
          if (unreadable) ...[
            const SizedBox(height: 12),
            _restoreMessageBox(
              'Warning: the current saved data could not be read and will be replaced. The unreadable file will be kept under a dated archive name.',
            ),
          ],
          if (orderChanged) ...[
            const SizedBox(height: 12),
            _restoreMessageBox(
              'Car order changes. Current order: ${currentCars.map((c) => c.plate).join(', ')} · After restore: ${backupCars.map((c) => c.plate).join(', ')}',
              icon: Icons.swap_vert_rounded,
              warning: false,
            ),
          ],
          if (currentData != null && backupCars.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              'Backup → Current',
              style: TextStyle(
                color: _dialogText,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            for (final car in backupCars)
              _RestoreCarCard(
                car: car,
                shared: currentData.carWithCanonical(car.canonicalPlate),
                isSelectedAfterRestore: backupData.selected == car.canonicalPlate,
                warnings: warnings
                    .where((w) => w.canonical == car.canonicalPlate)
                    .toList(growable: false),
              ),
          ],
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
