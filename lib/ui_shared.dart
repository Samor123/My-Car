part of 'home_screen.dart';

String fmtDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

String _withPlate(String title, String? plate) =>
    plate == null || plate.isEmpty ? title : '$title · $plate';

enum _PersistenceStatus { loaded, saved, failed }

const Color _oilFill = Color(0xfffde8d8);
const Color _oilDeep = Color(0xffc2410c);
const Color _oilEdge = Color(0xfff2b99a);
const Color _insFill = Color(0xffd9f2e3);
const Color _insDeep = Color(0xff1a7f4b);
const Color _insEdge = Color(0xffacdcbc);

Widget _labeledIconButton({
  required String label,
  required IconData icon,
  required VoidCallback? onPressed,
  Color? color,
  double? iconSize,
  EdgeInsetsGeometry padding = EdgeInsets.zero,
}) {
  return Semantics(
    container: true,
    button: true,
    enabled: onPressed != null,
    label: label,
    onTap: onPressed,
    excludeSemantics: true,
    child: IconButton(
      onPressed: onPressed,
      tooltip: label,
      padding: padding,
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      icon: Icon(icon, color: color, size: iconSize),
    ),
  );
}

Widget _detailsToggle({
  required bool expanded,
  required Color color,
  required VoidCallback onTap,
}) {
  return _labeledIconButton(
    label: expanded ? 'Collapse details' : 'Expand details',
    icon: expanded ? Icons.expand_less : Icons.expand_more,
    onPressed: onTap,
    color: color,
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
