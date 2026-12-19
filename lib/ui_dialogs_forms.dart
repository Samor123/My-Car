part of 'home_screen.dart';

const Color _oilDeep = Color(0xffc2410c);
const Color _oilFill = Color(0xfffde8d8);
const Color _insDeep = Color(0xff1a7f4b);
const Color _insFill = Color(0xffd9f2e3);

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
