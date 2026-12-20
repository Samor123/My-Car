part of 'home_screen.dart';

class _AsciiUpperCaseFormatter extends TextInputFormatter {
  const _AsciiUpperCaseFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final upper = PlateNumber.uppercaseForInput(newValue.text);
    if (upper == newValue.text) return newValue;
    return newValue.copyWith(text: upper);
  }
}

class _PlateEntryForm extends StatefulWidget {
  final AppData data;
  final Future<bool> Function(String display) onAdd;
  final bool showRestore;
  final VoidCallback? onRestore;
  final bool autofocus;

  const _PlateEntryForm({
    required this.data,
    required this.onAdd,
    this.showRestore = false,
    this.onRestore,
    this.autofocus = false,
  });

  @override
  State<_PlateEntryForm> createState() => _PlateEntryFormState();
}

class _PlateEntryFormState extends State<_PlateEntryForm> {
  final TextEditingController _ctrl = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _saving = false;
  String? _submitError;

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  PlateIssue? get _issue =>
      widget.data.validateNewPlate(_ctrl.text, allowTrailingSpace: true);

  void _onChanged(String _) {
    setState(() => _submitError = null);
  }

  Future<void> _add() async {
    if (_saving) return;
    final issue = _issue;
    if (issue != null) {
      setState(() => _submitError = issue.message);
      return;
    }
    final String display;
    try {
      display = PlateNumber.normalize(_ctrl.text);
    } on FormatException catch (e) {
      setState(() => _submitError = e.message.toString().trim());
      return;
    }
    setState(() {
      _saving = true;
      _submitError = null;
    });
    var ok = false;
    try {
      ok = await widget.onAdd(display);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _submitError = e is FormatException
              ? e.message.toString().trim()
              : 'Could not save your changes. Please try again.';
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) {
        _ctrl.clear();
      }
    });
    if (ok && widget.autofocus && mounted) {
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final reason = _submitError ?? _issue?.message;
    final canAdd = reason == null && !_saving;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _premiumFieldLabel('Plate number'),
        const SizedBox(height: 8),
        TextField(
          controller: _ctrl,
          focusNode: _focus,
          autofocus: widget.autofocus,
          maxLines: 1,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.done,
          inputFormatters: const <TextInputFormatter>[
            _AsciiUpperCaseFormatter(),
          ],
          onChanged: _onChanged,
          onSubmitted: (_) {
            if (canAdd) _add();
          },
          style: const TextStyle(color: _dialogText, fontSize: 17),
          decoration: _premiumDecoration(
            hint: 'Plate number',
            highlighted: true,
            suffixIcon: const Padding(
              padding: EdgeInsets.only(right: 14),
              child: Icon(
                Icons.directions_car_outlined,
                color: _premiumBlue,
                size: 20,
              ),
            ),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 34),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                reason ?? '',
                style: const TextStyle(
                  color: Color(0xffd92d20),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ),
          ),
        ),
        _premiumPrimaryButton(
          label: 'Add',
          icon: Icons.add_rounded,
          onPressed: canAdd ? _add : null,
        ),
        if (widget.showRestore) ...[
          const SizedBox(height: 6),
          TextButton(
            onPressed: _saving ? null : widget.onRestore,
            style: TextButton.styleFrom(
              foregroundColor: _dialogDim,
              padding: const EdgeInsets.symmetric(vertical: 10),
              textStyle: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text('Restore from backup'),
          ),
        ],
      ],
    );
  }
}

class _ForcedPlatePage extends StatelessWidget {
  final AppData data;
  final Future<bool> Function(String display) onAdd;
  final VoidCallback onRestore;

  const _ForcedPlatePage({
    required this.data,
    required this.onAdd,
    required this.onRestore,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xfff4f6fa),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: _premiumBorder),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xffe8f0fe),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.directions_car_outlined,
                        color: _premiumBlue,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Number plate',
                            style: TextStyle(
                              color: _dialogText,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Car registration',
                            style: TextStyle(color: _dialogDim, fontSize: 13.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  "Enter the car's number plate. The plate alone is required; every other input can be filled in later.",
                  style: TextStyle(
                    color: _dialogDim,
                    fontSize: 13.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 18),
                _PlateEntryForm(
                  data: data,
                  onAdd: onAdd,
                  showRestore: true,
                  onRestore: onRestore,
                  autofocus: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
