part of 'home_screen.dart';

const Color _dialogText = Color(0xff0f1b2d);
const Color _dialogDim = Color(0xff5b6b82);
const Color _dateHintColor = Color(0xff8a97a8);
const String _dateFieldHint = 'dd / mm / yyyy';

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
  bool busy = false,
}) {
  return Wrap(
    spacing: 10,
    runSpacing: 8,
    children: [
      FilledButton(
        onPressed: busy ? null : onSave,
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
        onPressed: busy ? null : () => Navigator.pop(context),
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

const Color _premiumNavy = Color(0xff0a1f44);
const Color _premiumBlue = Color(0xff175cd3);
const Color _premiumBorder = Color(0xffdde4ee);

Widget _premiumFieldLabel(String text) => Text(
      text,
      style: const TextStyle(color: _dialogText, fontSize: 14, fontWeight: FontWeight.w600),
    );

Widget _premiumPrimaryButton({
  required String label,
  required VoidCallback? onPressed,
  IconData? icon,
}) {
  final enabled = onPressed != null;
  return Semantics(
    container: true,
    button: true,
    enabled: enabled,
    label: label,
    onTap: onPressed,
    excludeSemantics: true,
    child: Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: enabled
              ? const [_premiumBlue, Color(0xff0a3d91)]
              : const [Color(0xffb6c3d9), Color(0xffa4b3cc)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: enabled
            ? const [
                BoxShadow(color: Color(0x33175cd3), blurRadius: 12, offset: Offset(0, 6)),
              ]
            : const <BoxShadow>[],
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
  required VoidCallback? onPressed,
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
