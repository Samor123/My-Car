part of 'home_screen.dart';

enum _SettingsAction {
  numberPlate,
  updateReading,
  oilChange,
  insuranceAllowance,
  renewalDates,
  yourData,
}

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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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
            'Manage your number plate, readings, oil, insurance, renewal dates and your saved data.',
            style: TextStyle(color: _dialogDim, fontSize: 13.5, height: 1.35),
          ),
          const SizedBox(height: 16),
          _SettingsTile(
            icon: Icons.directions_car_outlined,
            iconColor: _premiumNavy,
            iconBg: const Color(0xffe3e8f2),
            title: 'Number plate',
            subtitle: 'Add or change the car plate number',
            onTap: () => Navigator.pop(context, _SettingsAction.numberPlate),
          ),
          const SizedBox(height: 12),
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
            icon: Icons.water_drop_outlined,
            iconColor: _oilDeep,
            iconBg: _oilFill,
            title: 'Oil change',
            subtitle: 'Change the oil-change date and mileage',
            onTap: () => Navigator.pop(context, _SettingsAction.oilChange),
          ),
          const SizedBox(height: 12),
          _SettingsTile(
            icon: Icons.verified_user_outlined,
            iconColor: _insDeep,
            iconBg: _insFill,
            title: 'Insurance allowance',
            subtitle: 'Change the insurance allowance and period',
            onTap: () => Navigator.pop(context, _SettingsAction.insuranceAllowance),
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

class _NumberPlateResult {
  final String? plateNumber;

  const _NumberPlateResult(this.plateNumber);
}

class _NumberPlateDialog extends StatefulWidget {
  final String? plateNumber;

  const _NumberPlateDialog({this.plateNumber});

  @override
  State<_NumberPlateDialog> createState() => _NumberPlateDialogState();
}

class _NumberPlateDialogState extends State<_NumberPlateDialog> {
  late final TextEditingController _ctrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.plateNumber ?? '');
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
      final normalized = CarData.normalizePlateNumber(_ctrl.text);
      Navigator.pop(context, _NumberPlateResult(normalized));
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('FormatException: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PremiumDialogFrame(
      icon: Icons.directions_car_outlined,
      title: 'Number plate',
      subtitle: 'Car registration',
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
            'Number plate',
            style: TextStyle(color: _dialogText, fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            "Enter the car's number plate. Leave empty to clear it.",
            style: TextStyle(color: _dialogDim, fontSize: 13.5, height: 1.35),
          ),
          const SizedBox(height: 18),
          _premiumFieldLabel('Number plate'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _premiumBlue, width: 1.2),
            ),
            child: TextField(
              controller: _ctrl,
              maxLines: 1,
              onChanged: _clearError,
              style: const TextStyle(color: _dialogText, fontSize: 17),
              decoration: _premiumDecoration(
                highlighted: true,
                suffixIcon: const Padding(
                  padding: EdgeInsets.only(right: 14),
                  child: Icon(Icons.directions_car_outlined, color: _premiumBlue, size: 20),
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
