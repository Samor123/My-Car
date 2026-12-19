part of 'home_screen.dart';

Widget _renewalCircle(String title, DateTime? date, DateTime today) {
  final has = date != null;
  int days = 0;
  double fraction = 0;
  bool expired = false;
  if (has) {
    days = daysLeft(date, today);
    expired = days < 0;
    fraction = renewalRingFraction(date, today);
  }
  final deep = const Color(0xff0f766e);
  return LayoutBuilder(
    builder: (context, constraints) {
      final diameter = constraints.maxWidth.isFinite
          ? math.min(134.0, constraints.maxWidth)
          : 134.0;
      return Column(
        children: [
          SizedBox(
            width: diameter,
            height: diameter,
            child: CustomPaint(
              painter: _RingPainter(set: has, fraction: fraction),
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(diameter * 0.14),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: has
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (expired)
                                Text('Expired', style: TextStyle(color: deep, fontSize: 16, fontWeight: FontWeight.w600))
                              else ...[
                                Text('$days', style: TextStyle(color: deep, fontSize: 22, fontWeight: FontWeight.w600)),
                                Text(days == 1 ? 'day left' : 'days left', style: const TextStyle(color: Color(0xff0f766e), fontSize: 11)),
                              ],
                            ],
                          )
                        : const Text('Not set', style: TextStyle(color: Color(0xff5b6b82), fontSize: 14)),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xff0f1b2d), fontSize: 14),
          ),
          Text(
            has ? fmtDate(date) : 'Not set',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xff5b6b82), fontSize: 14),
          ),
        ],
      );
    },
  );
}

class _RingPainter extends CustomPainter {
  final bool set;
  final double fraction;
  _RingPainter({required this.set, required this.fraction});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 4.5) / 2;
    final trackPaint = Paint()
      ..color = const Color(0xffd8f1ed)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5;
    if (!set) {
      // dashed ring
      const segments = 20;
      for (int i = 0; i < segments; i++) {
        final start = i * (2 * math.pi / segments);
        final sweep = (2 * math.pi / segments) * 0.5;
        canvas.drawArc(Rect.fromCircle(center: center, radius: radius), start, sweep, false, trackPaint);
      }
      return;
    }
    canvas.drawCircle(center, radius, trackPaint);
    final arcPaint = Paint()
      ..color = const Color(0xff0f766e)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * fraction,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.set != set || old.fraction != fraction;
}
