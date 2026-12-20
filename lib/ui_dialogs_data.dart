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
  final BackupData backup;
  final AppData current;

  const _RestorePreviewDialog({required this.backup, required this.current});

  @override
  Widget build(BuildContext context) {
    final backupCar = backup.data.selectedCar;
    final currentCar = current.selectedCar;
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
                  backup: backupCar == null
                      ? 'Not set'
                      : formatThousands(backupCar.odometerMiles),
                  current: currentCar == null
                      ? 'Not set'
                      : formatThousands(currentCar.odometerMiles),
                ),
                if (backupCar != null || currentCar != null)
                  _CompareRow(
                    label: 'Number plate',
                    backup: backupCar?.plate ?? 'Not set',
                    current: currentCar?.plate ?? 'Not set',
                  ),
                if (backupCar?.oil != null || currentCar?.oil != null)
                  _CompareRow(
                    label: 'Oil miles left',
                    backup: backupCar?.oil == null
                        ? 'Not set'
                        : formatThousands(
                            oilRemainingMiles(
                              backupCar!.odometerMiles,
                              backupCar.oil!.mileageAtChange,
                            ),
                          ),
                    current: currentCar?.oil == null
                        ? 'Not set'
                        : formatThousands(
                            oilRemainingMiles(
                              currentCar!.odometerMiles,
                              currentCar.oil!.mileageAtChange,
                            ),
                          ),
                  ),
                if (backupCar?.insurance != null ||
                    currentCar?.insurance != null)
                  _CompareRow(
                    label: 'Insurance miles left',
                    backup: backupCar?.insurance == null
                        ? 'Not set'
                        : formatThousands(
                            insuranceRemainingMiles(
                              backupCar!.odometerMiles,
                              backupCar.insurance!.periodStartMileage,
                              backupCar.insurance!.allowanceMiles,
                            ),
                          ),
                    current: currentCar?.insurance == null
                        ? 'Not set'
                        : formatThousands(
                            insuranceRemainingMiles(
                              currentCar!.odometerMiles,
                              currentCar.insurance!.periodStartMileage,
                              currentCar.insurance!.allowanceMiles,
                            ),
                          ),
                  ),
              ],
            ),
          ),
          if (backupCar != null &&
              currentCar != null &&
              backupCar.odometerMiles < currentCar.odometerMiles) ...[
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
