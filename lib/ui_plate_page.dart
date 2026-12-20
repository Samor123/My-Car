part of 'home_screen.dart';

const double _plateListMinHeightKeyboard = 96.0;

class _PlateOpResult {
  final String? error;
  final bool stale;

  const _PlateOpResult.ok() : error = null, stale = false;

  const _PlateOpResult.failed(this.error, {this.stale = false});

  bool get ok => error == null;
}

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
  final Future<String?> Function(String display) onAdd;
  final bool showRestore;
  final VoidCallback? onRestore;
  final bool autofocus;
  final bool compact;

  const _PlateEntryForm({
    required this.data,
    required this.onAdd,
    this.showRestore = false,
    this.onRestore,
    this.autofocus = false,
    this.compact = false,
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
  void didUpdateWidget(covariant _PlateEntryForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.data, widget.data)) {
      _submitError = null;
    }
  }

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
      if (_focus.context != null) _focus.requestFocus();
      return;
    }
    final String display;
    try {
      display = PlateNumber.normalize(_ctrl.text);
    } on FormatException catch (e) {
      setState(() => _submitError = e.message.toString().trim());
      if (_focus.context != null) _focus.requestFocus();
      return;
    }
    final submittedText = _ctrl.text;
    setState(() {
      _saving = true;
      _submitError = null;
    });
    String? error;
    try {
      error = await widget.onAdd(display);
    } catch (e) {
      error = e is FormatException
          ? e.message.toString().trim()
          : 'Could not save your changes. Please try again.';
    }
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _submitError = error;
      });
      if (_focus.context != null) _focus.requestFocus();
      return;
    }
    setState(() {
      _saving = false;
      _submitError = null;
      if (_ctrl.text == submittedText) {
        _ctrl.clear();
      }
    });
    if (mounted && _focus.context != null) {
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final reason = _submitError ?? _issue?.message;
    final canAdd = _issue == null && !_saving;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _premiumFieldLabel('Plate number'),
        SizedBox(height: widget.compact ? 6 : 8),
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
          onEditingComplete: () {},
          onSubmitted: (_) {
            if (!_saving) _add();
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
          constraints: BoxConstraints(minHeight: widget.compact ? 28 : 34),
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

class _PlatePage extends StatefulWidget {
  final AppData data;
  final bool showBack;
  final Future<String?> Function(String display) onAdd;
  final VoidCallback onRestore;
  final Future<String?> Function(
    String oldCanonical,
    int revision,
    String display,
  )
  onCorrect;
  final Future<_PlateOpResult> Function(String canonical, int revision)
  onDelete;
  final ({CarData? car, int revision}) Function(String canonical) latestCar;
  final Future<void> Function(String canonical) onSelect;
  final VoidCallback onBack;
  final VoidCallback onFirstPlateAdded;

  const _PlatePage({
    required this.data,
    required this.showBack,
    required this.onAdd,
    required this.onRestore,
    required this.onCorrect,
    required this.onDelete,
    required this.latestCar,
    required this.onSelect,
    required this.onBack,
    required this.onFirstPlateAdded,
  });

  @override
  State<_PlatePage> createState() => _PlatePageState();
}

class _PlatePageState extends State<_PlatePage> {
  final ScrollController _listController = ScrollController();
  String? _highlighted;
  String? _addedCanonical;
  String? _addedConfirmation;

  @override
  void didUpdateWidget(covariant _PlatePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final highlighted = _highlighted;
    if (highlighted != null &&
        widget.data.carWithCanonical(highlighted) == null) {
      _highlighted = null;
    }
    final added = _addedCanonical;
    if (added != null && widget.data.carWithCanonical(added) == null) {
      _addedCanonical = null;
      _addedConfirmation = null;
    }
  }

  @override
  void dispose() {
    _listController.dispose();
    super.dispose();
  }

  Future<String?> _handleAdd(String display) async {
    final wasZero = widget.data.cars.isEmpty;
    final error = await widget.onAdd(display);
    if (error != null) return error;
    if (!mounted) return null;
    final canonical = PlateNumber.canonicalOf(PlateNumber.normalize(display));
    setState(() {
      _highlighted = canonical;
      _addedCanonical = canonical;
      _addedConfirmation = 'Added $display';
    });
    if (wasZero) {
      widget.onFirstPlateAdded();
      return null;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealRow());
    return null;
  }

  void _revealRow() {
    if (!mounted || !_listController.hasClients) return;
    _listController.jumpTo(_listController.position.maxScrollExtent);
  }

  Future<void> _openCorrect(CarData car) async {
    if (!mounted) return;
    final snapshot = widget.latestCar(car.canonicalPlate);
    final current = snapshot.car;
    if (current == null) return;
    final revision = snapshot.revision;
    final otherCanonicals = widget.data.cars
        .where((c) => c.canonicalPlate != current.canonicalPlate)
        .map((c) => c.canonicalPlate)
        .toSet();
    await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _CorrectPlateDialog(
        car: current,
        otherCanonicals: otherCanonicals,
        onSave: (display) =>
            widget.onCorrect(current.canonicalPlate, revision, display),
      ),
    );
  }

  Future<void> _openDelete(CarData car) async {
    if (!mounted) return;
    final snapshot = widget.latestCar(car.canonicalPlate);
    final current = snapshot.car;
    if (current == null) return;
    final revision = snapshot.revision;
    await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _DeletePlateDialog(
        car: current,
        revision: revision,
        onConfirm: widget.onDelete,
        refresh: (canonical) => widget.latestCar(canonical),
      ),
    );
  }

  Widget _buildList(bool zero) {
    final cars = widget.data.cars;
    return ListView.builder(
      key: const Key('plate-list'),
      controller: _listController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 2, bottom: 8),
      itemCount: cars.length,
      itemBuilder: (context, index) {
        final car = cars[index];
        final canonical = car.canonicalPlate;
        return _PlateRow(
          car: car,
          isCurrent: widget.data.selected == canonical,
          highlighted: _highlighted == canonical,
          onSelect: () => widget.onSelect(canonical),
          onCorrect: () => _openCorrect(car),
          onDelete: () => _openDelete(car),
        );
      },
    );
  }

  Widget _header(bool compact, bool tight, bool zero, String title) {
    final iconBox = tight ? 34.0 : (compact ? 38.0 : 44.0);
    return Row(
      children: [
        if (widget.showBack) ...[
          BackButton(color: _dialogText, onPressed: widget.onBack),
          const SizedBox(width: 4),
        ],
        Container(
          width: iconBox,
          height: iconBox,
          decoration: BoxDecoration(
            color: const Color(0xffe8f0fe),
            borderRadius: BorderRadius.circular(compact ? 12 : 14),
          ),
          child: Icon(
            Icons.directions_car_outlined,
            color: _premiumBlue,
            size: tight ? 20 : 24,
          ),
        ),
        const SizedBox(width: 12),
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
                  style: TextStyle(
                    color: _dialogText,
                    fontSize: compact ? 18 : 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Car registration',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(color: _dialogDim, fontSize: 13.5),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final zero = widget.data.cars.isEmpty;
    final selectedCar = widget.data.selectedCar;
    final title = zero
        ? 'Number plate'
        : _withPlate('Number plate', selectedCar?.plate);
    final description = zero
        ? "Enter the car's number plate. The plate alone is required; every other input can be filled in later."
        : 'Add a car or choose a plate. Each car keeps its own figures.';
    return Scaffold(
      backgroundColor: const Color(0xfff4f6fa),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final media = MediaQuery.of(context);
            final keyboardOpen = media.viewInsets.bottom > 0;
            final scale = media.textScaler.scale(14) / 14;
            final compact = constraints.maxHeight < 560 || scale > 1.4;
            final tight = constraints.maxHeight < 340 || scale > 1.9;
            final outerPadding = tight ? 10.0 : (compact ? 12.0 : 16.0);
            final cardPadding = tight ? 12.0 : (compact ? 14.0 : 20.0);
            final scrollWhole =
                constraints.maxHeight < 420 ||
                (keyboardOpen && constraints.maxHeight < 560);
            final listMinHeight = keyboardOpen
                ? _plateListMinHeightKeyboard
                : 0.0;

            final topChildren = <Widget>[
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: tight ? 1.05 : (compact ? 1.35 : 3.0),
                child: _header(compact, tight, zero, title),
              ),
              SizedBox(height: compact ? 10 : 14),
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: tight ? 1.1 : (compact ? 1.4 : 3.0),
                child: Text(
                  description,
                  style: TextStyle(
                    color: _dialogDim,
                    fontSize: compact ? 13 : 13.5,
                    height: 1.35,
                  ),
                ),
              ),
              SizedBox(height: compact ? 12 : 18),
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: tight ? 1.05 : (compact ? 1.35 : 3.0),
                child: _PlateEntryForm(
                  data: widget.data,
                  onAdd: _handleAdd,
                  showRestore: zero,
                  onRestore: widget.onRestore,
                  autofocus: zero,
                  compact: compact,
                ),
              ),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: compact ? 18 : 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _addedConfirmation ?? '',
                    key: const Key('plate-add-confirmation'),
                    style: const TextStyle(
                      color: Color(0xff15803d),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ];

            final cardDecoration = BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(compact ? 22 : 26),
              border: Border.all(color: _premiumBorder),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ],
            );

            if (scrollWhole) {
              final listHeight = math.max(listMinHeight, 150.0);
              return SingleChildScrollView(
                padding: EdgeInsets.all(outerPadding),
                child: Container(
                  padding: EdgeInsets.all(cardPadding),
                  decoration: cardDecoration,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ...topChildren,
                      SizedBox(height: listHeight, child: _buildList(zero)),
                    ],
                  ),
                ),
              );
            }

            return Padding(
              padding: EdgeInsets.all(outerPadding),
              child: Container(
                padding: EdgeInsets.all(cardPadding),
                decoration: cardDecoration,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...topChildren,
                    Expanded(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: listMinHeight),
                        child: _buildList(zero),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

enum _PlateRowAction { correct, delete }

class _PlateRow extends StatelessWidget {
  final CarData car;
  final bool isCurrent;
  final bool highlighted;
  final VoidCallback onSelect;
  final VoidCallback onCorrect;
  final VoidCallback onDelete;

  const _PlateRow({
    required this.car,
    required this.isCurrent,
    required this.highlighted,
    required this.onSelect,
    required this.onCorrect,
    required this.onDelete,
  });

  Future<void> _openMenu(BuildContext buttonContext) async {
    final box = buttonContext.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(buttonContext).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final bottomRight = box.localToGlobal(
      box.size.bottomRight(Offset.zero),
      ancestor: overlay,
    );
    final action = await showMenu<_PlateRowAction>(
      context: buttonContext,
      position: RelativeRect.fromRect(
        Rect.fromPoints(topLeft, bottomRight),
        Offset.zero & overlay.size,
      ),
      items: const [
        PopupMenuItem<_PlateRowAction>(
          value: _PlateRowAction.correct,
          child: Text('Correct plate'),
        ),
        PopupMenuItem<_PlateRowAction>(
          value: _PlateRowAction.delete,
          child: Text('Delete plate'),
        ),
      ],
    );
    if (!buttonContext.mounted) return;
    if (action == _PlateRowAction.correct) {
      onCorrect();
    } else if (action == _PlateRowAction.delete) {
      onDelete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final label =
        '${car.plate}, ${isCurrent ? 'Current' : 'Not current'}, tap to select';
    return Container(
      key: ValueKey('plate-row-${car.canonicalPlate}'),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: highlighted ? const Color(0xffe8f0fe) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: highlighted ? _premiumBlue : _premiumBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              container: true,
              button: true,
              label: label,
              onTap: onSelect,
              excludeSemantics: true,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onSelect,
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 7, 4, 7),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: SizedBox(
                            height: 42,
                            child: _odometerPlate(car.plate, 42),
                          ),
                        ),
                        if (isCurrent) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            flex: 2,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: const Text(
                                'Current',
                                style: TextStyle(
                                  color: _premiumNavy,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Builder(
            builder: (buttonContext) => _labeledIconButton(
              label: 'Options for ${car.plate}',
              icon: Icons.more_vert,
              onPressed: () => _openMenu(buttonContext),
              color: _dialogDim,
            ),
          ),
        ],
      ),
    );
  }
}

class _CarChooserDialog extends StatelessWidget {
  final List<CarData> cars;
  final String? selected;

  const _CarChooserDialog({required this.cars, required this.selected});

  @override
  Widget build(BuildContext context) {
    return _PremiumDialogFrame(
      icon: Icons.directions_car_outlined,
      title: 'Choose car',
      subtitle: 'Tap a plate to switch',
      actions: SizedBox(
        width: double.infinity,
        child: _premiumOutlinedButton(
          label: 'Cancel',
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cars.length; i++) ...[
            _ChooserRow(
              car: cars[i],
              isCurrent: cars[i].canonicalPlate == selected,
            ),
            if (i != cars.length - 1) const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _ChooserRow extends StatelessWidget {
  final CarData car;
  final bool isCurrent;

  const _ChooserRow({required this.car, required this.isCurrent});

  @override
  Widget build(BuildContext context) {
    final canonical = car.canonicalPlate;
    final label =
        '${car.plate}, ${isCurrent ? 'Current' : 'Not current'}, tap to switch';
    return Semantics(
      container: true,
      button: true,
      label: label,
      onTap: () => Navigator.pop(context, canonical),
      excludeSemantics: true,
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: _premiumBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.pop(context, canonical),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: SizedBox(
                    height: 40,
                    child: _odometerPlate(car.plate, 40),
                  ),
                ),
                if (isCurrent) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    flex: 2,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: const Text(
                        'Current',
                        style: TextStyle(
                          color: _premiumNavy,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 4),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: _dialogDim,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CorrectPlateDialog extends StatefulWidget {
  final CarData car;
  final Set<String> otherCanonicals;
  final Future<String?> Function(String display) onSave;

  const _CorrectPlateDialog({
    required this.car,
    required this.otherCanonicals,
    required this.onSave,
  });

  @override
  State<_CorrectPlateDialog> createState() => _CorrectPlateDialogState();
}

class _CorrectPlateDialogState extends State<_CorrectPlateDialog> {
  late final TextEditingController _ctrl;
  bool _saving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.car.plate);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  PlateCheck get _check =>
      PlateNumber.checkInput(_ctrl.text, allowTrailingSpace: true);

  String? _reason() {
    final check = _check;
    if (check.issue != null) return check.issue!.message;
    final display = check.display!;
    if (display == widget.car.plate) return 'No change';
    if (check.canonical != widget.car.canonicalPlate &&
        widget.otherCanonicals.contains(check.canonical)) {
      return PlateIssue.duplicate.message;
    }
    return null;
  }

  String get _previewText => PlateNumber.uppercaseForInput(_ctrl.text).trim();

  Future<void> _submit() async {
    if (_saving) return;
    final reason = _reason();
    if (reason != null) {
      setState(() => _saveError = reason);
      return;
    }
    final display = _check.display!;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    String? error;
    try {
      error = await widget.onSave(display);
    } catch (e) {
      error = _saveFailureMessage(e);
    }
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _saveError = error;
      });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final reason = _saveError ?? _reason();
    final canSave = reason == null && !_saving;
    final preview = _previewText;
    return PopScope(
      canPop: !_saving,
      child: _PremiumDialogFrame(
        icon: Icons.edit_outlined,
        title: _withPlate('Correct plate', widget.car.plate),
        subtitle: 'Plate correction',
        error: reason,
        actions: Row(
          children: [
            Expanded(
              child: _premiumPrimaryButton(
                label: 'Save',
                icon: Icons.check_rounded,
                onPressed: canSave ? _submit : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _premiumOutlinedButton(
                label: 'Cancel',
                onPressed: _saving ? null : () => Navigator.pop(context),
              ),
            ),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Correct the plate number',
              style: TextStyle(
                color: _dialogText,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'The data stays with this car. To add a genuinely new plate, use Add from the plate list.',
              style: TextStyle(color: _dialogDim, fontSize: 13.5, height: 1.35),
            ),
            const SizedBox(height: 18),
            _premiumFieldLabel('Number plate'),
            const SizedBox(height: 8),
            TextField(
              controller: _ctrl,
              readOnly: _saving,
              maxLines: 1,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              inputFormatters: const <TextInputFormatter>[
                _AsciiUpperCaseFormatter(),
              ],
              onEditingComplete: () {},
              onChanged: (_) {
                if (_saveError != null) {
                  setState(() => _saveError = null);
                } else {
                  setState(() {});
                }
              },
              onSubmitted: (_) {
                if (!_saving && _reason() == null) _submit();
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
            const SizedBox(height: 16),
            _premiumFieldLabel('Live preview'),
            const SizedBox(height: 8),
            Center(
              child: SizedBox(
                width: 200,
                height: 46,
                child: _odometerPlate(preview.isEmpty ? ' ' : preview, 46),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class _DeletePlateDialog extends StatefulWidget {
  final CarData car;
  final int revision;
  final Future<_PlateOpResult> Function(String canonical, int revision)
  onConfirm;
  final ({CarData? car, int revision}) Function(String canonical) refresh;

  const _DeletePlateDialog({
    required this.car,
    required this.revision,
    required this.onConfirm,
    required this.refresh,
  });

  @override
  State<_DeletePlateDialog> createState() => _DeletePlateDialogState();
}

class _DeletePlateDialogState extends State<_DeletePlateDialog> {
  late CarData _car;
  late int _revision;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _car = widget.car;
    _revision = widget.revision;
  }

  Future<void> _confirm() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    _PlateOpResult result;
    try {
      result = await widget.onConfirm(_car.canonicalPlate, _revision);
    } catch (e) {
      result = _PlateOpResult.failed(_saveFailureMessage(e));
    }
    if (!mounted) return;
    if (result.ok) {
      Navigator.pop(context, true);
      return;
    }
    if (result.stale) {
      final fresh = widget.refresh(_car.canonicalPlate);
      if (fresh.car != null) {
        setState(() {
          _car = fresh.car!;
          _revision = fresh.revision;
          _saving = false;
          _error = 'This car changed. Review the confirmation and try again.';
        });
        return;
      }
      setState(() {
        _saving = false;
        _error = result.error ?? _missingCarMessage;
      });
      return;
    }
    setState(() {
      _saving = false;
      _error = result.error ?? 'Could not save your changes. Please try again.';
    });
  }

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: _dialogDim,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            style: const TextStyle(
              color: _dialogText,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final oil = _car.oil;
    final insurance = _car.insurance;
    return PopScope(
      canPop: !_saving,
      child: _PremiumDialogFrame(
        icon: Icons.delete_outline_rounded,
        title: _withPlate('Delete plate', _car.plate),
        subtitle: 'Deletion confirmation',
        error: _error,
        actions: Row(
          children: [
            Expanded(
              child: _premiumPrimaryButton(
                label: 'Delete',
                icon: Icons.delete_outline_rounded,
                onPressed: _saving ? null : _confirm,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _premiumOutlinedButton(
                label: 'Cancel',
                onPressed: _saving ? null : () => Navigator.pop(context),
              ),
            ),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Delete ${_car.plate}?',
              style: const TextStyle(
                color: _dialogText,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'All figures for this plate will be deleted.',
              style: TextStyle(color: _dialogDim, fontSize: 13.5, height: 1.35),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: _premiumBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _premiumBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _summaryRow(
                    'Odometer',
                    '${formatThousands(_car.odometerMiles)} miles',
                  ),
                  _summaryRow(
                    'Oil change',
                    oil == null
                        ? 'Not set'
                        : '${formatThousands(oil.mileageAtChange)} miles on ${fmtDate(oil.lastChangeDate)}',
                  ),
                  _summaryRow(
                    'Insurance',
                    insurance == null
                        ? 'Not set'
                        : '${formatThousands(insurance.allowanceMiles)} miles from ${fmtDate(insurance.periodStart)} to ${fmtDate(insurance.periodEnd)}',
                  ),
                  _summaryRow(
                    'MOT Renewal',
                    _car.motRenewal == null
                        ? 'Not set'
                        : fmtDate(_car.motRenewal!),
                  ),
                  _summaryRow(
                    'Permit Renewal',
                    _car.permitRenewal == null
                        ? 'Not set'
                        : fmtDate(_car.permitRenewal!),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
