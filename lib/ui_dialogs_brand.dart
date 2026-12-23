part of 'home_screen.dart';

class _CarBrandResult {
  final CarBrand? brand;

  const _CarBrandResult(this.brand);
}

class _CarBrandDialog extends StatefulWidget {
  final CarBrand? brand;
  final String? plate;
  final Future<String?> Function(CarBrand? brand)? onSave;

  const _CarBrandDialog({required this.brand, this.plate, this.onSave});

  @override
  State<_CarBrandDialog> createState() => _CarBrandDialogState();
}

class _CarBrandDialogState extends State<_CarBrandDialog> {
  late CarBrand? _selected;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selected = widget.brand;
  }

  void _select(CarBrand? brand) {
    if (_saving) return;
    setState(() {
      _selected = brand;
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_saving) return;
    final selected = _selected;
    final onSave = widget.onSave;
    if (onSave == null) {
      Navigator.pop(context, _CarBrandResult(selected));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    String? saveError;
    try {
      saveError = await onSave(selected);
    } catch (e) {
      saveError = _saveFailureMessage(e);
    }
    if (!mounted) return;
    if (saveError != null) {
      setState(() {
        _saving = false;
        _error = saveError;
      });
      return;
    }
    Navigator.pop(context, _CarBrandResult(selected));
  }

  Widget _tile({
    required CarBrand? brand,
    required double width,
    required double logoSize,
  }) {
    final selected = _selected == brand;
    final label = brand?.name ?? 'No brand';
    final radius = BorderRadius.circular(16);
    final semanticsLabel = brand == null
        ? 'No brand, hide logo and name'
        : '$label logo and name';
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: semanticsLabel,
      onTap: _saving ? null : () => _select(brand),
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Material(
              color: selected ? const Color(0xffeef4ff) : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: radius,
                side: BorderSide(
                  color: selected ? _premiumBlue : _premiumBorder,
                  width: selected ? 2.0 : 1.2,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _saving ? null : () => _select(brand),
                borderRadius: radius,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 10, 6, 9),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: logoSize,
                        height: logoSize,
                        child: brand == null
                            ? Icon(
                                Icons.block_rounded,
                                color: _dialogDim,
                                size: logoSize * 0.64,
                              )
                            : Image(
                                image: AssetImage(brand.assetPath),
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.high,
                                excludeFromSemantics: true,
                              ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 15,
                        width: double.infinity,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.center,
                          child: Text(
                            label,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              color: selected ? _premiumBlue : _dialogText,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (selected)
              const Positioned(
                top: -5,
                right: -5,
                child: ExcludeSemantics(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: _premiumBlue,
                      shape: BoxShape.circle,
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(2.5),
                      child: Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 14,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: _PremiumDialogFrame(
        icon: Icons.workspace_premium_outlined,
        title: _withPlate('Car brand', widget.plate),
        subtitle: 'Logo under the plate',
        error: _error,
        actions: Row(
          children: [
            Expanded(
              child: _premiumPrimaryButton(
                label: 'Save',
                icon: Icons.check_rounded,
                onPressed: _saving ? null : _submit,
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
              'Choose the car brand',
              style: TextStyle(
                color: _dialogText,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'The chosen logo and name appear under the plate. Choose No brand to hide both.',
              style: TextStyle(color: _dialogDim, fontSize: 13.5, height: 1.35),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final available = constraints.maxWidth;
                final columns = available >= 420
                    ? 5
                    : (available >= 300 ? 4 : (available >= 190 ? 3 : 2));
                const spacing = 10.0;
                final tileWidth =
                    (available - spacing * (columns - 1)) / columns;
                final logoSize = (tileWidth * 0.52).clamp(30.0, 56.0);
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing + 2,
                  children: [
                    for (final brand in carBrands)
                      _tile(brand: brand, width: tileWidth, logoSize: logoSize),
                    _tile(brand: null, width: tileWidth, logoSize: logoSize),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
