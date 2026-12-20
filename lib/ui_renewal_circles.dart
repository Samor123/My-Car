part of 'home_screen.dart';

// Renewal medallion palette and worst-case contrast (WCAG 2.x):
// - The glass base is #e6f5f4 lightened by a #fbfefe radial wash and white
//   highlights, giving a gradient from #fbfefe through #f1faf9 to #e6f5f4.
//   Every overlay behind the ring's inner edge and center text is lighter
//   than #e6f5f4 (the #d9f4f2 counter-light sits only at the outer rim),
//   so #e6f5f4 (luminance 0.8997) is the worst-case darkest composited
//   glass behind the ring and center text.
// - Track #bfdfde on #e6f5f4 = 1.26:1 (>= 1.25:1); the #8fc4c3 groove
//   edge and outer white light keep the pale band visible and layered.
// - Arc core stops #0a7683 and #0c8593 on track #bfdfde = 3.77:1 and
//   3.09:1; on #e6f5f4 = 4.76:1 and 3.91:1 (all >= 3:1). The #22d3ee
//   glow (<= 0.30 alpha) and inner highlight are decorative only.
// - Center text #0a5661, #0f6b75 and #3f626b on #e6f5f4 = 7.44:1,
//   5.54:1 and 5.91:1 (all >= 4.5:1). The unchanged label rows #0f1b2d
//   and #5b6b82 on page background #f4f6fa = 15.98:1 and 5.02:1.
//
// The medallion gradients are painted as deterministic bands of solid
// colour instead of shader gradients: Skia's gradient dithering shifts
// identical gradients by 1-3 levels between the two circle positions,
// while solid composited bands keep matching medallions pixel-identical.
const double _renewalMedallionRatio = 0.90;
const double _renewalStrokeRatio = 0.045;
const double _renewalTextBoundsRatio = 0.53;
const double _renewalTextPaddingRatio = (1.0 - _renewalTextBoundsRatio) / 2.0;
const double _renewalShadowExtentRatio = 0.484;
const double _renewalContactOffsetRatio = 0.026;
const double _renewalContactExtentRatio = 0.468;
const double _renewalGlowStrokeRatio = 2.6;
const double _renewalRimStrokeRatio = 0.012;
const double _renewalReflectionRadiusRatio = 0.78;
const double _renewalReflectionStrokeRatio = 0.085;

const Color _renewalGlassLight = Color(0xfffbfefe);
const Color _renewalGlassEdge = Color(0xffe6f5f4);
const Color _renewalTrack = Color(0xffbfdfde);
const Color _renewalTrackGroove = Color(0xff8fc4c3);
const Color _renewalArcStart = Color(0xff0a7683);
const Color _renewalArcEnd = Color(0xff0c8593);
const Color _renewalArcGlow = Color(0xff22d3ee);
const Color _renewalArcInnerHighlight = Color(0xffe8fbff);
const Color _renewalTextStrong = Color(0xff0a5661);
const Color _renewalTextSoft = Color(0xff0f6b75);
const Color _renewalTextMuted = Color(0xff3f626b);
const Color _renewalShadowColor = Color(0xff0b3a4a);
const Color _renewalRimCounterLight = Color(0xffd9f4f2);

Color _renewalLerpColor(Color a, Color b, double t) {
  final k = t.clamp(0.0, 1.0);
  final aa = (a.toARGB32() >> 24) & 0xff;
  final ab = (b.toARGB32() >> 24) & 0xff;
  final ar = (a.toARGB32() >> 16) & 0xff;
  final br = (b.toARGB32() >> 16) & 0xff;
  final ag = (a.toARGB32() >> 8) & 0xff;
  final bg = (b.toARGB32() >> 8) & 0xff;
  final abl = a.toARGB32() & 0xff;
  final bbl = b.toARGB32() & 0xff;
  return Color.fromARGB(
    (aa + (ab - aa) * k).round(),
    (ar + (br - ar) * k).round(),
    (ag + (bg - ag) * k).round(),
    (abl + (bbl - abl) * k).round(),
  );
}

double _renewalSampleProfile(
  List<double> stops,
  List<double> values,
  double t,
) {
  if (t <= stops.first) return values.first;
  if (t >= stops.last) return values.last;
  for (var i = 1; i < stops.length; i++) {
    if (t <= stops[i]) {
      final span = stops[i] - stops[i - 1];
      final f = span <= 0 ? 0.0 : (t - stops[i - 1]) / span;
      return values[i - 1] + (values[i] - values[i - 1]) * f;
    }
  }
  return values.last;
}

Color _renewalSampleColor(List<double> stops, List<Color> colors, double t) {
  if (t <= stops.first) return colors.first;
  if (t >= stops.last) return colors.last;
  for (var i = 1; i < stops.length; i++) {
    if (t <= stops[i]) {
      final span = stops[i] - stops[i - 1];
      final f = span <= 0 ? 0.0 : (t - stops[i - 1]) / span;
      return _renewalLerpColor(colors[i - 1], colors[i], f);
    }
  }
  return colors.last;
}

/// Paints a radial alpha fade using nested solid circles whose combined
/// alpha follows [stops]/[alphas]. The outermost band has zero alpha so the
/// fade reaches zero before [maxExtent].
void _renewalPaintRadialAlpha(
  Canvas canvas,
  Offset center,
  double maxExtent,
  Color color,
  List<double> stops,
  List<double> alphas, {
  int steps = 32,
}) {
  var cumulative = 0.0;
  for (var k = steps; k >= 1; k--) {
    final t = k / steps;
    final target = _renewalSampleProfile(stops, alphas, t);
    if (target <= cumulative) continue;
    final denominator = 1.0 - cumulative;
    if (denominator <= 0) break;
    final alpha = ((target - cumulative) / denominator).clamp(0.0, 1.0);
    cumulative = target;
    if (alpha <= 0) continue;
    canvas.drawCircle(
      center,
      maxExtent * t,
      Paint()..color = color.withValues(alpha: alpha),
    );
  }
}

void _renewalPaintFadingArc(
  Canvas canvas,
  Offset center,
  double radius,
  double strokeWidth,
  double startAngle,
  double sweep,
  Color color,
  List<double> stops,
  List<double> alphas, {
  int steps = 32,
}) {
  final rect = Rect.fromCircle(center: center, radius: radius);
  for (var i = 0; i < steps; i++) {
    final t0 = i / steps;
    final t1 = (i + 1) / steps;
    final alpha = _renewalSampleProfile(stops, alphas, (t0 + t1) / 2);
    if (alpha <= 0) continue;
    canvas.drawArc(
      rect,
      startAngle + sweep * t0,
      sweep * (t1 - t0),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt
        ..color = color.withValues(alpha: alpha.clamp(0.0, 1.0)),
    );
  }
}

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
                  padding: EdgeInsets.all(diameter * _renewalTextPaddingRatio),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: has
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (expired)
                                const Text(
                                  'Expired',
                                  style: TextStyle(
                                    color: _renewalTextStrong,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                )
                              else ...[
                                Text(
                                  '$days',
                                  style: const TextStyle(
                                    color: _renewalTextStrong,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  days == 1 ? 'day left' : 'days left',
                                  style: const TextStyle(
                                    color: _renewalTextSoft,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ],
                          )
                        : const Text(
                            'Not set',
                            style: TextStyle(
                              color: _renewalTextMuted,
                              fontSize: 14,
                            ),
                          ),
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
    final d = math.min(size.width, size.height);
    final center = Offset(size.width / 2, size.height / 2);
    final medallionRadius = d * _renewalMedallionRatio / 2;
    final stroke = d * _renewalStrokeRatio;
    final ringRadius = medallionRadius - stroke / 2;
    final clampedFraction = fraction.clamp(0.0, 1.0).toDouble();

    _paintShadow(canvas, center, d);
    _paintGlass(canvas, center, d, medallionRadius);
    _paintRing(canvas, center, stroke, ringRadius, clampedFraction);
  }

  void _paintShadow(Canvas canvas, Offset center, double d) {
    const steps = 56;
    final ambientExtent = d * _renewalShadowExtentRatio * steps / (steps - 1);
    _renewalPaintRadialAlpha(
      canvas,
      center,
      ambientExtent,
      _renewalShadowColor,
      const [0.0, 0.60, 1.0],
      const [0.26, 0.24, 0.0],
      steps: steps,
    );

    final contactCenter = Offset(
      center.dx,
      center.dy + d * _renewalContactOffsetRatio,
    );
    final contactExtent = d * _renewalContactExtentRatio * steps / (steps - 1);
    _renewalPaintRadialAlpha(
      canvas,
      contactCenter,
      contactExtent,
      _renewalShadowColor,
      const [0.0, 0.60, 1.0],
      const [0.32, 0.30, 0.0],
      steps: steps,
    );
  }

  void _paintGlass(
    Canvas canvas,
    Offset center,
    double d,
    double medallionRadius,
  ) {
    final glassRect = Rect.fromCircle(center: center, radius: medallionRadius);
    canvas.save();
    canvas.clipPath(Path()..addOval(glassRect));

    canvas.drawRect(glassRect, Paint()..color = _renewalGlassEdge);

    // Radial light wash from top-left #fbfefe through #f1faf9 to the
    // bottom-right pale aqua edge #e6f5f4.
    final lightCenter = Offset(
      center.dx - medallionRadius * 0.36,
      center.dy - medallionRadius * 0.42,
    );
    const lightSteps = 96;
    final lightExtent = medallionRadius * 1.56 * lightSteps / (lightSteps - 1);
    _renewalPaintRadialAlpha(
      canvas,
      lightCenter,
      lightExtent,
      _renewalGlassLight,
      const [0.0, 0.5, 1.0],
      const [1.0, 0.55, 0.0],
      steps: lightSteps,
    );

    final reflectionRadius = medallionRadius * _renewalReflectionRadiusRatio;
    _renewalPaintFadingArc(
      canvas,
      center,
      reflectionRadius,
      medallionRadius * _renewalReflectionStrokeRatio,
      -2.62,
      0.92,
      Colors.white,
      const [0.0, 0.5, 1.0],
      const [0.0, 0.30, 0.0],
      steps: 28,
    );

    final rimWidth = d * _renewalRimStrokeRatio;
    final rimRadius = medallionRadius - rimWidth / 2;
    _renewalPaintFadingArc(
      canvas,
      center,
      rimRadius,
      rimWidth,
      -2.95,
      1.75,
      Colors.white,
      const [0.0, 0.45, 1.0],
      const [0.0, 0.88, 0.0],
      steps: 48,
    );
    _renewalPaintFadingArc(
      canvas,
      center,
      rimRadius,
      rimWidth * 0.7,
      0.18,
      1.50,
      _renewalRimCounterLight,
      const [0.0, 0.5, 1.0],
      const [0.0, 0.55, 0.0],
      steps: 32,
    );

    canvas.restore();
  }

  void _paintRing(
    Canvas canvas,
    Offset center,
    double stroke,
    double ringRadius,
    double clampedFraction,
  ) {
    final ringRect = Rect.fromCircle(center: center, radius: ringRadius);
    if (!set) {
      final dashPaint = Paint()
        ..color = _renewalTrack
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      const segments = 20;
      const dashDuty = 0.32;
      for (var i = 0; i < segments; i++) {
        final start = -math.pi / 2 + i * (2 * math.pi / segments);
        final sweep = (2 * math.pi / segments) * dashDuty;
        canvas.drawArc(ringRect, start, sweep, false, dashPaint);
      }
      return;
    }

    canvas.drawCircle(
      center,
      ringRadius,
      Paint()
        ..color = _renewalTrack
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    canvas.drawCircle(
      center,
      ringRadius - stroke * 0.36,
      Paint()
        ..color = _renewalTrackGroove.withValues(alpha: 0.30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 0.16,
    );
    canvas.drawCircle(
      center,
      ringRadius + stroke * 0.38,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 0.10,
    );

    if (clampedFraction <= 0) return;

    final isFull = clampedFraction >= 1.0;
    final arcSweep = 2 * math.pi * clampedFraction;

    // Layered solid glow arcs approximate a soft radial cyan halo.
    const glowLayers = 12;
    final glowWidth = stroke * _renewalGlowStrokeRatio;
    final glowPeak = 0.30;
    var glowCumulative = 0.0;
    for (var k = glowLayers; k >= 1; k--) {
      final target = glowPeak * (1.0 - (k - 0.5) / glowLayers);
      if (target <= glowCumulative) continue;
      final denominator = 1.0 - glowCumulative;
      if (denominator <= 0) break;
      final alpha = ((target - glowCumulative) / denominator).clamp(0.0, 1.0);
      glowCumulative = target;
      final layerWidth = glowWidth * k / glowLayers;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = layerWidth
        ..strokeCap = StrokeCap.round
        ..color = _renewalArcGlow.withValues(alpha: alpha);
      if (isFull) {
        canvas.drawCircle(center, ringRadius, paint);
      } else {
        canvas.drawArc(ringRect, -math.pi / 2, arcSweep, false, paint);
      }
    }

    _paintArcCore(
      canvas,
      center,
      ringRect,
      ringRadius,
      stroke,
      clampedFraction,
      isFull,
      arcSweep,
    );

    final highlightRadius = ringRadius - stroke * 0.28;
    final highlightPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 0.16
      ..strokeCap = StrokeCap.round
      ..color = _renewalArcInnerHighlight.withValues(alpha: 0.62);
    if (isFull) {
      canvas.drawCircle(center, highlightRadius, highlightPaint);
    } else {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: highlightRadius),
        -math.pi / 2,
        arcSweep,
        false,
        highlightPaint,
      );
    }
  }

  void _paintArcCore(
    Canvas canvas,
    Offset center,
    Rect ringRect,
    double ringRadius,
    double stroke,
    double clampedFraction,
    bool isFull,
    double arcSweep,
  ) {
    const startAngle = -math.pi / 2;
    if (isFull) {
      const segments = 96;
      final segmentSweep = 2 * math.pi / segments;
      for (var i = 0; i < segments; i++) {
        final t0 = i / segments;
        final t1 = (i + 1) / segments;
        final color = _renewalSampleColor(
          const [0.0, 0.5, 1.0],
          const [_renewalArcStart, _renewalArcEnd, _renewalArcStart],
          (t0 + t1) / 2,
        );
        canvas.drawArc(
          ringRect,
          startAngle + 2 * math.pi * t0,
          segmentSweep + 0.01,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..strokeCap = StrokeCap.butt
            ..color = color,
        );
      }
      return;
    }

    final segments = math.max(10, (96 * clampedFraction).ceil());
    final segmentSweep = arcSweep / segments;
    for (var i = 0; i < segments; i++) {
      final t0 = i / segments;
      final t1 = (i + 1) / segments;
      final color = _renewalLerpColor(
        _renewalArcStart,
        _renewalArcEnd,
        (t0 + t1) / 2,
      );
      canvas.drawArc(
        ringRect,
        startAngle + arcSweep * t0,
        segmentSweep + 0.01,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.butt
          ..color = color,
      );
    }
    final startPoint =
        center +
        Offset(math.cos(startAngle), math.sin(startAngle)) * ringRadius;
    final endAngle = startAngle + arcSweep;
    final endPoint =
        center + Offset(math.cos(endAngle), math.sin(endAngle)) * ringRadius;
    final capPaint = Paint();
    canvas.drawCircle(
      startPoint,
      stroke / 2,
      capPaint..color = _renewalArcStart,
    );
    canvas.drawCircle(endPoint, stroke / 2, capPaint..color = _renewalArcEnd);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.set != set || old.fraction != fraction;
}
