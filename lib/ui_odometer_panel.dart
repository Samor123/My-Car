part of 'home_screen.dart';

// 90% white over the lightest odometer gradient stop (#175cd3) gives a
// 5.18:1 contrast ratio (WCAG AA requires 4.5:1 for normal-sized text).
const Color _odometerSecondary = Color(0xe6ffffff);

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
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Odometer', style: TextStyle(color: _odometerSecondary, fontSize: 12)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                formatThousands(data.odometerMiles),
                style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 6),
              const Text('miles', style: TextStyle(color: _odometerSecondary, fontSize: 16)),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          data.odometerUpdated == null ? 'Updated —' : 'Updated ${fmtDate(data.odometerUpdated!)}',
          style: const TextStyle(color: _odometerSecondary, fontSize: 14),
        ),
      ],
    ),
  );
}
