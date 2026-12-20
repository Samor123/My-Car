import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/calc.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _MemoryStore extends DataStore {
  _MemoryStore(this.data) : super(Directory.systemTemp);

  CarData data;

  @override
  Future<CarData> load() async => CarData.fromJson(data.toJson());

  @override
  Future<void> save(CarData next) async {
    data = CarData.fromJson(next.toJson());
  }
}

// Test-only mirrors of the documented palette in lib/ui_renewal_circles.dart.
const Color _glassLight = Color(0xfffbfefe);
const Color _glassEdge = Color(0xffe6f5f4);
const Color _trackColor = Color(0xffbfdfde);
const Color _arcStart = Color(0xff0a7683);
const Color _arcEnd = Color(0xff0c8593);
const Color _textStrong = Color(0xff0a5661);
const Color _textSoft = Color(0xff0f6b75);
const Color _textMuted = Color(0xff3f626b);
const Color _pageBackground = Color(0xfff4f6fa);
const Color _labelPrimary = Color(0xff0f1b2d);
const Color _labelSecondary = Color(0xff5b6b82);

const Key _boundaryKey = Key('renewal-circles-test-boundary');

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

CarData _synthetic(DateTime today, {DateTime? mot, DateTime? permit}) =>
    CarData.fromJson(<String, dynamic>{
      'schemaVersion': CarData.knownSchemaVersion,
      'exportedAt': null,
      'plateNumber': 'SYN 42',
      'odometerMiles': 54321,
      'odometerUpdated': '2031-05-09',
      'oil': <String, dynamic>{
        'lastChangeDate': '2031-03-11',
        'mileageAtChange': 50111,
      },
      'insurance': <String, dynamic>{
        'allowanceMiles': 7000,
        'periodStartMileage': 48901,
        'periodStart': '2031-01-10',
        'periodEnd': '2032-01-10',
      },
      'renewals': <String, dynamic>{
        'mot': mot == null ? null : _iso(mot),
        'permit': permit == null ? null : _iso(permit),
      },
    });

Finder _ringFinder() => find.byWidgetPredicate(
  (widget) =>
      widget is CustomPaint &&
      widget.painter != null &&
      widget.painter.runtimeType.toString() == '_RingPainter',
);

Finder _odometerCard() => find.byWidgetPredicate(
  (widget) =>
      widget is CustomPaint &&
      widget.painter != null &&
      widget.painter.runtimeType.toString() == '_OdometerBackdropPainter',
);

Finder _scopeOf(Finder ring) =>
    find.ancestor(of: ring, matching: find.byType(LayoutBuilder)).first;

Future<void> _pumpHome(
  WidgetTester tester,
  CarData data, {
  double width = 430,
  double height = 1000,
  double textScale = 1.0,
  bool captureBoundary = false,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  final app = MaterialApp(
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: _pageBackground,
      colorScheme: const ColorScheme.light(
        primary: Color(0xff175cd3),
        onPrimary: Colors.white,
        surface: Color(0xffffffff),
        onSurface: Color(0xff0f1b2d),
        error: Color(0xffd92d20),
      ),
      textTheme: const TextTheme(
        bodyMedium: TextStyle(color: Color(0xff0f1b2d)),
      ),
    ),
    builder: (context, child) {
      final media = MediaQuery.of(context);
      return MediaQuery(
        data: media.copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      );
    },
    home: HomeScreen(key: UniqueKey(), store: _MemoryStore(data)),
  );
  await tester.pumpWidget(
    captureBoundary ? RepaintBoundary(key: _boundaryKey, child: app) : app,
  );
  await tester.pumpAndSettle();
}

class _Capture {
  _Capture(this.width, this.height, this.rgba);

  final int width;
  final int height;
  final Uint8List rgba;

  Color pixel(int x, int y) {
    final px = x.clamp(0, width - 1);
    final py = y.clamp(0, height - 1);
    final i = (py * width + px) * 4;
    return Color.fromARGB(rgba[i + 3], rgba[i], rgba[i + 1], rgba[i + 2]);
  }

  Color pixelAt(Offset logical) =>
      pixel(logical.dx.floor(), logical.dy.floor());

  _Capture crop(Rect logicalRect) {
    final x0 = logicalRect.left.floor().clamp(0, width - 1);
    final y0 = logicalRect.top.floor().clamp(0, height - 1);
    final x1 = logicalRect.right.ceil().clamp(0, width);
    final y1 = logicalRect.bottom.ceil().clamp(0, height);
    final w = x1 - x0;
    final h = y1 - y0;
    final out = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      final src = ((y0 + y) * width + x0) * 4;
      out.setRange(y * w * 4, (y + 1) * w * 4, rgba, src);
    }
    return _Capture(w, h, out);
  }
}

Future<_Capture> _capture(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_boundaryKey),
  );
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1.0));
  final raw = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
  );
  final bytes = Uint8List.fromList(
    raw!.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes),
  );
  final width = image!.width;
  final height = image.height;
  image.dispose();
  return _Capture(width, height, bytes);
}

int _r(Color c) => (c.toARGB32() >> 16) & 0xff;
int _g(Color c) => (c.toARGB32() >> 8) & 0xff;
int _b(Color c) => c.toARGB32() & 0xff;

int _maxDiff(Color a, Color b) => <int>[
  (_r(a) - _r(b)).abs(),
  (_g(a) - _g(b)).abs(),
  (_b(a) - _b(b)).abs(),
].reduce(math.max);

bool _closeTo(Color a, Color b, [int tolerance = 8]) =>
    _maxDiff(a, b) <= tolerance;

double _relativeLuminance(Color color) {
  final argb = color.toARGB32();
  double linear(int component) {
    final c = component / 255.0;
    return c <= 0.04045
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * linear((argb >> 16) & 0xff) +
      0.7152 * linear((argb >> 8) & 0xff) +
      0.0722 * linear(argb & 0xff);
}

double _contrastRatio(Color first, Color second) {
  final a = _relativeLuminance(first);
  final b = _relativeLuminance(second);
  final lighter = math.max(a, b);
  final darker = math.min(a, b);
  return (lighter + 0.05) / (darker + 0.05);
}

double _hueDegrees(Color c) {
  final r = _r(c) / 255.0;
  final g = _g(c) / 255.0;
  final b = _b(c) / 255.0;
  final maxValue = math.max(r, math.max(g, b));
  final minValue = math.min(r, math.min(g, b));
  final delta = maxValue - minValue;
  if (delta == 0) return 0;
  double hue;
  if (maxValue == r) {
    hue = 60 * (((g - b) / delta) % 6);
  } else if (maxValue == g) {
    hue = 60 * (((b - r) / delta) + 2);
  } else {
    hue = 60 * (((r - g) / delta) + 4);
  }
  return hue < 0 ? hue + 360 : hue;
}

double _saturation(Color c) {
  final maxValue = math.max(_r(c), math.max(_g(c), _b(c))) / 255.0;
  final minValue = math.min(_r(c), math.min(_g(c), _b(c))) / 255.0;
  return maxValue == 0 ? 0 : (maxValue - minValue) / maxValue;
}

bool _isArcColor(Color c) => _relativeLuminance(c) < 0.45;

bool _isTrackColor(Color c) => _closeTo(c, _trackColor, 10);

Offset _polar(Rect ringRect, double radiusRatio, double angle) {
  final radius = ringRect.width * radiusRatio;
  return ringRect.center +
      Offset(math.cos(angle) * radius, math.sin(angle) * radius);
}

class _PaletteStats {
  _PaletteStats(this.meanHue, this.badFraction, this.saturatedCount);

  final double meanHue;
  final double badFraction;
  final int saturatedCount;
}

_PaletteStats _paletteStats(_Capture crop) {
  var count = 0;
  var bad = 0;
  var sumHue = 0.0;
  for (var i = 0; i < crop.rgba.length; i += 4) {
    final c = Color.fromARGB(
      crop.rgba[i + 3],
      crop.rgba[i],
      crop.rgba[i + 1],
      crop.rgba[i + 2],
    );
    if (_saturation(c) < 0.05) continue;
    final hue = _hueDegrees(c);
    count++;
    sumHue += hue;
    if (hue < 155 || hue > 215) bad++;
  }
  expect(count, greaterThan(0));
  return _PaletteStats(sumHue / count, bad / count, count);
}

Set<String> _subtreeWidgetTypes(Element root) {
  final types = <String>{};
  void visit(Element element) {
    types.add(element.widget.runtimeType.toString());
    element.visitChildren(visit);
  }

  visit(root);
  return types;
}

int _countCustomPaintRing(Element root) {
  var count = 0;
  void visit(Element element) {
    final widget = element.widget;
    if (widget is CustomPaint &&
        widget.painter != null &&
        widget.painter.runtimeType.toString() == '_RingPainter') {
      count++;
    }
    element.visitChildren(visit);
  }

  visit(root);
  return count;
}

void main() {
  testWidgets(
    'renders all renewal states from synthetic dates with existing copy and typography',
    (tester) async {
      final today = _today();

      await _pumpHome(
        tester,
        _synthetic(
          today,
          mot: addCalendarDays(today, 120),
          permit: addCalendarDays(today, 400),
        ),
      );
      expect(tester.takeException(), isNull);
      var rings = _ringFinder();
      expect(rings, findsNWidgets(2));
      final motScope = _scopeOf(rings.at(0));
      final permitScope = _scopeOf(rings.at(1));
      expect(find.text('MOT Renewal'), findsOneWidget);
      expect(find.text('Permit Renewal'), findsOneWidget);
      expect(
        find.descendant(of: motScope, matching: find.text('120')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: motScope, matching: find.text('days left')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: motScope,
          matching: find.text(fmtDate(addCalendarDays(today, 120))),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: permitScope, matching: find.text('400')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: permitScope, matching: find.text('days left')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: permitScope,
          matching: find.text(fmtDate(addCalendarDays(today, 400))),
        ),
        findsOneWidget,
      );

      final numberText = tester.widget<Text>(
        find.descendant(of: motScope, matching: find.text('120')),
      );
      expect(numberText.style?.fontSize, 22);
      expect(numberText.style?.fontWeight, FontWeight.w600);
      expect(numberText.style?.color, _textStrong);
      final daysText = tester.widget<Text>(
        find.descendant(of: motScope, matching: find.text('days left')),
      );
      expect(daysText.style?.fontSize, 11);
      expect(daysText.style?.fontWeight, isNull);
      expect(daysText.style?.color, _textSoft);
      final titleText = tester.widget<Text>(find.text('MOT Renewal'));
      expect(titleText.style?.fontSize, 14);
      expect(titleText.style?.color, _labelPrimary);
      final dateText = tester.widget<Text>(
        find.text(fmtDate(addCalendarDays(today, 120))),
      );
      expect(dateText.style?.fontSize, 14);
      expect(dateText.style?.color, _labelSecondary);

      await _pumpHome(
        tester,
        _synthetic(
          today,
          mot: addCalendarDays(today, 1),
          permit: addCalendarDays(today, -10),
        ),
      );
      expect(tester.takeException(), isNull);
      rings = _ringFinder();
      final singularScope = _scopeOf(rings.at(0));
      final expiredScope = _scopeOf(rings.at(1));
      expect(
        find.descendant(of: singularScope, matching: find.text('1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: singularScope, matching: find.text('day left')),
        findsOneWidget,
      );
      final singularDays = tester.widget<Text>(
        find.descendant(of: singularScope, matching: find.text('day left')),
      );
      expect(singularDays.style?.fontSize, 11);
      expect(singularDays.style?.color, _textSoft);
      final expiredText = tester.widget<Text>(
        find.descendant(of: expiredScope, matching: find.text('Expired')),
      );
      expect(expiredText.style?.fontSize, 16);
      expect(expiredText.style?.fontWeight, FontWeight.w600);
      expect(expiredText.style?.color, _textStrong);
      expect(
        find.descendant(
          of: expiredScope,
          matching: find.text(fmtDate(addCalendarDays(today, -10))),
        ),
        findsOneWidget,
      );

      await _pumpHome(tester, _synthetic(today, mot: today, permit: null));
      expect(tester.takeException(), isNull);
      rings = _ringFinder();
      final zeroScope = _scopeOf(rings.at(0));
      final unsetRing = rings.at(1);
      final unsetScope = _scopeOf(unsetRing);
      expect(
        find.descendant(of: zeroScope, matching: find.text('0')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: zeroScope, matching: find.text('days left')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: zeroScope, matching: find.text(fmtDate(today))),
        findsOneWidget,
      );
      final centerNotSet = find.descendant(
        of: unsetRing,
        matching: find.text('Not set'),
      );
      expect(centerNotSet, findsOneWidget);
      final notSetText = tester.widget<Text>(centerNotSet);
      expect(notSetText.style?.fontSize, 14);
      expect(notSetText.style?.color, _textMuted);
      expect(
        find.descendant(of: unsetScope, matching: find.text('Not set')),
        findsNWidgets(2),
      );
      expect(find.text('MOT Renewal'), findsOneWidget);
      expect(find.text('Permit Renewal'), findsOneWidget);
    },
  );

  testWidgets(
    'matching states render pixel-identical medallions and mixed states stay one teal palette',
    (tester) async {
      final today = _today();
      for (final state in <(String, DateTime?)>[
        ('active', addCalendarDays(today, 120)),
        ('expired', addCalendarDays(today, -10)),
        ('unset', null),
      ]) {
        await _pumpHome(
          tester,
          _synthetic(today, mot: state.$2, permit: state.$2),
          captureBoundary: true,
        );
        expect(tester.takeException(), isNull);
        final capture = await _capture(tester);
        final rings = _ringFinder();
        final rect0 = tester.getRect(rings.at(0));
        final rect1 = tester.getRect(rings.at(1));
        final crop0 = capture.crop(rect0);
        final crop1 = capture.crop(rect1);
        expect(crop0.width, crop1.width, reason: state.$1);
        expect(crop0.height, crop1.height, reason: state.$1);
        expect(crop0.rgba, orderedEquals(crop1.rgba), reason: state.$1);
        final glass = capture.pixelAt(
          Offset(rect0.center.dx, rect0.top + rect0.height * 0.80),
        );
        expect(_g(glass) - _r(glass), greaterThanOrEqualTo(8));
        expect(_b(glass) - _r(glass), greaterThanOrEqualTo(8));
      }

      final mixedPairs = <(DateTime?, DateTime?)>[
        (addCalendarDays(today, 120), addCalendarDays(today, -10)),
        (null, addCalendarDays(today, 120)),
        (addCalendarDays(today, 400), addCalendarDays(today, 1)),
      ];
      for (final pair in mixedPairs) {
        await _pumpHome(
          tester,
          _synthetic(today, mot: pair.$1, permit: pair.$2),
          captureBoundary: true,
        );
        expect(tester.takeException(), isNull);
        final capture = await _capture(tester);
        final rings = _ringFinder();
        final rects = <Rect>[
          tester.getRect(rings.at(0)),
          tester.getRect(rings.at(1)),
        ];
        Color? glassReference;
        for (final rect in rects) {
          final stats = _paletteStats(capture.crop(rect));
          expect(stats.meanHue, inInclusiveRange(165, 205));
          expect(stats.badFraction, lessThan(0.01));
          final glass = capture.pixelAt(
            Offset(rect.center.dx, rect.top + rect.height * 0.80),
          );
          expect(_g(glass) - _r(glass), greaterThanOrEqualTo(8));
          expect(_b(glass) - _r(glass), greaterThanOrEqualTo(8));
          glassReference ??= glass;
          expect(_maxDiff(glass, glassReference), lessThanOrEqualTo(2));
        }
      }
    },
  );

  testWidgets(
    'rendered ring geometry shows only the expected arc, round caps, full ring, dashes and proportional scale',
    (tester) async {
      final today = _today();
      const centerlineRatio = 0.4275;
      const strokeRatio = 0.045;

      // Roughly quarter fraction: 91 / 365, arc clockwise from top to just
      // before the right side, with round caps extending past both ends.
      final quarterDate = addCalendarDays(today, 274);
      final quarterFraction = renewalRingFraction(quarterDate, today);
      expect(quarterFraction, closeTo(91 / 365, 1e-9));
      await _pumpHome(
        tester,
        _synthetic(today, mot: quarterDate, permit: quarterDate),
        captureBoundary: true,
      );
      expect(tester.takeException(), isNull);
      var capture = await _capture(tester);
      var rings = _ringFinder();
      var rect = tester.getRect(rings.at(0));
      const start = -math.pi / 2;
      final end = start + 2 * math.pi * quarterFraction;
      final capAngle = (strokeRatio / 2) / centerlineRatio;

      expect(
        _isArcColor(capture.pixelAt(_polar(rect, centerlineRatio, -1.3))),
        isTrue,
      );
      expect(
        _isArcColor(capture.pixelAt(_polar(rect, centerlineRatio, -0.7))),
        isTrue,
      );
      expect(
        _isTrackColor(capture.pixelAt(_polar(rect, centerlineRatio, 0.5))),
        isTrue,
      );
      expect(
        _isTrackColor(capture.pixelAt(_polar(rect, centerlineRatio, -1.8))),
        isTrue,
      );
      // Round caps extend beyond the geometric arc ends; the wider soft glow
      // cap extends proportionally farther than the core stroke cap.
      expect(
        _isArcColor(
          capture.pixelAt(_polar(rect, centerlineRatio, end + capAngle * 0.35)),
        ),
        isTrue,
      );
      expect(
        _isTrackColor(
          capture.pixelAt(_polar(rect, centerlineRatio, end + capAngle * 3.4)),
        ),
        isTrue,
      );
      expect(
        _isArcColor(
          capture.pixelAt(
            _polar(rect, centerlineRatio, start - capAngle * 0.35),
          ),
        ),
        isTrue,
      );
      expect(
        _isTrackColor(
          capture.pixelAt(
            _polar(rect, centerlineRatio, start - capAngle * 3.4),
          ),
        ),
        isTrue,
      );

      // Fraction zero: a complete track with no stray dot or arc.
      await _pumpHome(
        tester,
        _synthetic(
          today,
          mot: addCalendarDays(today, 400),
          permit: addCalendarDays(today, 500),
        ),
        captureBoundary: true,
      );
      expect(tester.takeException(), isNull);
      capture = await _capture(tester);
      rings = _ringFinder();
      rect = tester.getRect(rings.at(0));
      expect(renewalRingFraction(addCalendarDays(today, 400), today), 0);
      for (var i = 0; i < 24; i++) {
        final angle = -math.pi + i * (2 * math.pi / 24);
        final color = capture.pixelAt(_polar(rect, centerlineRatio, angle));
        expect(_isTrackColor(color), isTrue, reason: 'angle $angle');
        expect(_isArcColor(color), isFalse, reason: 'angle $angle');
      }

      // Fraction one: seamless full ring, no cap bump or gap at the top.
      for (final fullDate in <DateTime>[today, addCalendarDays(today, -10)]) {
        expect(renewalRingFraction(fullDate, today), 1.0);
        await _pumpHome(
          tester,
          _synthetic(today, mot: fullDate, permit: fullDate),
          captureBoundary: true,
        );
        expect(tester.takeException(), isNull);
        capture = await _capture(tester);
        rings = _ringFinder();
        rect = tester.getRect(rings.at(0));
        for (var i = 0; i < 24; i++) {
          final angle = -math.pi + i * (2 * math.pi / 24);
          final color = capture.pixelAt(_polar(rect, centerlineRatio, angle));
          expect(_isArcColor(color), isTrue, reason: 'angle $angle');
          expect(_isTrackColor(color), isFalse, reason: 'angle $angle');
        }
        final topColor = capture.pixelAt(
          _polar(rect, centerlineRatio, -math.pi / 2),
        );
        final bottomColor = capture.pixelAt(
          _polar(rect, centerlineRatio, math.pi / 2),
        );
        expect(_closeTo(topColor, _arcStart, 12), isTrue, reason: '$topColor');
        expect(
          _closeTo(bottomColor, _arcEnd, 12),
          isTrue,
          reason: '$bottomColor',
        );
        for (final angle in <double>[-math.pi / 2, math.pi]) {
          final inner = capture.pixelAt(
            _polar(rect, centerlineRatio - strokeRatio / 2 + 0.004, angle),
          );
          final outer = capture.pixelAt(
            _polar(rect, centerlineRatio + strokeRatio / 2 - 0.004, angle),
          );
          final outsideInner = capture.pixelAt(
            _polar(rect, centerlineRatio - strokeRatio / 2 - 0.012, angle),
          );
          final outsideOuter = capture.pixelAt(
            _polar(rect, centerlineRatio + strokeRatio / 2 + 0.012, angle),
          );
          expect(_isArcColor(inner), isTrue, reason: 'inner $angle');
          expect(_isArcColor(outer), isTrue, reason: 'outer $angle');
          expect(_isArcColor(outsideInner), isFalse, reason: 'in $angle');
          expect(_isArcColor(outsideOuter), isFalse, reason: 'out $angle');
        }
      }

      // Unset: evenly dashed pale track ring with no solid fill or arc.
      await _pumpHome(
        tester,
        _synthetic(today, mot: null, permit: null),
        captureBoundary: true,
      );
      expect(tester.takeException(), isNull);
      capture = await _capture(tester);
      rings = _ringFinder();
      rect = tester.getRect(rings.at(0));
      const samples = 720;
      final trackMask = <bool>[];
      var minRed = 255;
      for (var i = 0; i < samples; i++) {
        final angle = -math.pi + i * (2 * math.pi / samples);
        final color = capture.pixelAt(_polar(rect, centerlineRatio, angle));
        final red = _r(color);
        minRed = math.min(minRed, red);
        trackMask.add(red < 212);
      }
      expect(minRed, greaterThan(150));
      final runs = <(bool, int)>[];
      var runStart = 0;
      for (var i = 1; i <= samples; i++) {
        if (i == samples || trackMask[i] != trackMask[runStart]) {
          runs.add((trackMask[runStart], i - runStart));
          runStart = i;
        }
      }
      if (runs.length > 1 && runs.first.$1 == runs.last.$1) {
        final merged = (runs.first.$1, runs.first.$2 + runs.last.$2);
        runs
          ..removeLast()
          ..removeAt(0)
          ..insert(0, merged);
      }
      final dashRuns = runs
          .where((run) => run.$1)
          .map((run) => run.$2)
          .toList();
      final gapRuns = runs
          .where((run) => !run.$1)
          .map((run) => run.$2)
          .toList();
      expect(dashRuns.length, 20);
      expect(gapRuns.length, 20);
      final dashAverage = dashRuns.reduce((a, b) => a + b) / dashRuns.length;
      final gapAverage = gapRuns.reduce((a, b) => a + b) / gapRuns.length;
      for (final length in dashRuns) {
        expect((length - dashAverage).abs(), lessThanOrEqualTo(3));
      }
      for (final length in gapRuns) {
        expect((length - gapAverage).abs(), lessThanOrEqualTo(3));
      }

      // Proportional medallion/ring geometry at 134dp and 118dp slots.
      final sizes = <(double, double, double, double)>[
        (430, 1000, 1.0, 134),
        (280, 1400, 1.5, 118),
      ];
      final glasses = <Color>[];
      for (final entry in sizes) {
        await _pumpHome(
          tester,
          _synthetic(
            today,
            mot: addCalendarDays(today, 400),
            permit: addCalendarDays(today, 400),
          ),
          width: entry.$1,
          height: entry.$2,
          textScale: entry.$3,
          captureBoundary: true,
        );
        expect(tester.takeException(), isNull);
        capture = await _capture(tester);
        rings = _ringFinder();
        rect = tester.getRect(rings.at(0));
        expect(rect.width, entry.$4);
        expect(rect.height, entry.$4);
        expect(
          _isTrackColor(
            capture.pixelAt(_polar(rect, centerlineRatio, math.pi)),
          ),
          isTrue,
        );
        final glass = capture.pixelAt(
          Offset(rect.center.dx, rect.top + rect.height * 0.80),
        );
        expect(
          _relativeLuminance(glass),
          greaterThanOrEqualTo(_relativeLuminance(_glassEdge) - 0.005),
        );
        glasses.add(glass);
        final shadow = capture.pixelAt(
          Offset(rect.center.dx, rect.top + rect.height * 0.965),
        );
        expect(
          _relativeLuminance(shadow),
          lessThan(_relativeLuminance(_pageBackground) - 0.01),
        );
        expect(_hueDegrees(shadow), inInclusiveRange(160, 215));
        for (var i = 0; i < 24; i++) {
          final angle = -math.pi + i * (2 * math.pi / 24);
          final outside = capture.pixelAt(_polar(rect, 0.495, angle));
          expect(
            _maxDiff(outside, _pageBackground),
            lessThanOrEqualTo(2),
            reason: 'outside slot angle $angle',
          );
        }
      }
      expect(_maxDiff(glasses[0], glasses[1]), lessThanOrEqualTo(4));
    },
  );

  testWidgets(
    'circle subtree is a static painter inside the slot with no card, tap target or extra semantics',
    (tester) async {
      final today = _today();
      await _pumpHome(
        tester,
        _synthetic(
          today,
          mot: addCalendarDays(today, 120),
          permit: addCalendarDays(today, -10),
        ),
      );
      expect(tester.takeException(), isNull);
      final rings = _ringFinder();
      expect(rings, findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        final ring = rings.at(i);
        final scope = _scopeOf(ring);
        final scopeElement = tester.element(scope);
        expect(_countCustomPaintRing(scopeElement), 1);
        final types = _subtreeWidgetTypes(scopeElement);
        for (final forbidden in <String>[
          'Container',
          'DecoratedBox',
          'Card',
          'Material',
          'PhysicalModel',
          'ClipRRect',
          'ClipOval',
          'Opacity',
          'ColorFiltered',
          'ShaderMask',
          'BackdropFilter',
          'ImageFiltered',
          'GestureDetector',
          'InkWell',
          'Semantics',
          'Image',
        ]) {
          expect(
            types.contains(forbidden),
            isFalse,
            reason: '$forbidden in circle $i',
          );
        }
        final slot = find
            .ancestor(of: ring, matching: find.byType(SizedBox))
            .first;
        final slotWidget = tester.widget<SizedBox>(slot);
        expect(slotWidget.width, 134);
        expect(slotWidget.height, 134);
        expect(tester.getSize(slot), const Size(134, 134));
      }

      final beforeTexts = <String>[
        'MOT Renewal',
        'Permit Renewal',
        '120',
        'days left',
        'Expired',
      ];
      for (final text in beforeTexts) {
        expect(find.text(text), findsOneWidget);
      }
      await tester.tapAt(tester.getCenter(rings.at(0)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      for (final text in beforeTexts) {
        expect(find.text(text), findsOneWidget);
      }

      final handle = tester.ensureSemantics();
      try {
        await tester.pump();
        for (final text in beforeTexts) {
          expect(
            tester.getSemantics(find.text(text)),
            isSemantics(label: text, isButton: false, hasTapAction: false),
          );
        }
        final ringRect = tester.getRect(rings.at(0));
        final node = tester
            .binding
            .renderViews
            .first
            .owner!
            .semanticsOwner!
            .rootSemanticsNode!;
        var insideRingNodes = 0;
        void visit(SemanticsNode semanticsNode, Matrix4 parentTransform) {
          final transform = semanticsNode.transform;
          final globalTransform = transform == null
              ? parentTransform
              : parentTransform.multiplied(transform);
          final data = semanticsNode.getSemanticsData();
          final globalRect = MatrixUtils.transformRect(
            globalTransform,
            data.rect,
          );
          if (globalRect.overlaps(ringRect) && data.label.isNotEmpty) {
            insideRingNodes++;
            expect(data.flagsCollection.isButton, isFalse);
            expect(data.hasAction(SemanticsAction.tap), isFalse);
          }
          semanticsNode.visitChildren((child) {
            visit(child, globalTransform);
            return true;
          });
        }

        visit(node, Matrix4.identity());
        expect(insideRingNodes, 2);
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets(
    'documented text, arc and track contrast bounds hold against the worst-case glass',
    (tester) async {
      final today = _today();
      await _pumpHome(
        tester,
        _synthetic(today, mot: addCalendarDays(today, 1), permit: null),
        captureBoundary: true,
      );
      expect(tester.takeException(), isNull);
      final rings = _ringFinder();
      final singularScope = _scopeOf(rings.at(0));
      final numberColor = tester
          .widget<Text>(
            find.descendant(of: singularScope, matching: find.text('1')),
          )
          .style!
          .color!;
      final daysColor = tester
          .widget<Text>(
            find.descendant(of: singularScope, matching: find.text('day left')),
          )
          .style!
          .color!;
      final notSetColor = tester
          .widget<Text>(
            find.descendant(of: rings.at(1), matching: find.text('Not set')),
          )
          .style!
          .color!;
      expect(numberColor, _textStrong);
      expect(daysColor, _textSoft);
      expect(notSetColor, _textMuted);
      expect(
        tester.widget<Text>(find.text('MOT Renewal')).style?.color,
        _labelPrimary,
      );
      expect(
        tester.widget<Text>(find.text('Permit Renewal')).style?.color,
        _labelPrimary,
      );

      for (final entry in <(Color, double)>[
        (numberColor, 4.5),
        (daysColor, 4.5),
        (notSetColor, 4.5),
      ]) {
        expect(
          _contrastRatio(entry.$1, _glassEdge),
          greaterThanOrEqualTo(entry.$2),
          reason: '${entry.$1} on worst-case glass',
        );
      }
      expect(
        _contrastRatio(_labelPrimary, _pageBackground),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(_labelSecondary, _pageBackground),
        greaterThanOrEqualTo(4.5),
      );
      for (final stop in <Color>[_arcStart, _arcEnd]) {
        expect(
          _contrastRatio(stop, _trackColor),
          greaterThanOrEqualTo(3.0),
          reason: '$stop vs track',
        );
        expect(
          _contrastRatio(stop, _glassEdge),
          greaterThanOrEqualTo(3.0),
          reason: '$stop vs glass',
        );
      }
      expect(
        _contrastRatio(_trackColor, _glassEdge),
        greaterThanOrEqualTo(1.25),
      );
      expect(
        _relativeLuminance(_glassLight),
        greaterThanOrEqualTo(_relativeLuminance(_glassEdge)),
      );

      // Decoded rendered pixels match the documented track, arc stops and
      // glass worst-case floor.
      await _pumpHome(
        tester,
        _synthetic(
          today,
          mot: addCalendarDays(today, 400),
          permit: addCalendarDays(today, 400),
        ),
        captureBoundary: true,
      );
      var capture = await _capture(tester);
      var rect = tester.getRect(_ringFinder().at(0));
      final renderedTrack = capture.pixelAt(_polar(rect, 0.4275, math.pi));
      expect(
        _closeTo(renderedTrack, _trackColor, 6),
        isTrue,
        reason: '$renderedTrack',
      );

      await _pumpHome(
        tester,
        _synthetic(today, mot: today, permit: today),
        captureBoundary: true,
      );
      capture = await _capture(tester);
      rect = tester.getRect(_ringFinder().at(0));
      final renderedStart = capture.pixelAt(_polar(rect, 0.4275, -math.pi / 2));
      final renderedEnd = capture.pixelAt(_polar(rect, 0.4275, math.pi / 2));
      expect(
        _closeTo(renderedStart, _arcStart, 10),
        isTrue,
        reason: '$renderedStart',
      );
      expect(
        _closeTo(renderedEnd, _arcEnd, 10),
        isTrue,
        reason: '$renderedEnd',
      );
      final renderedGlass = capture.pixelAt(
        Offset(rect.center.dx, rect.top + rect.height * 0.80),
      );
      expect(
        _relativeLuminance(renderedGlass),
        greaterThanOrEqualTo(_relativeLuminance(_glassEdge) - 0.005),
      );
    },
  );

  test('renewal circle palette is private, documented and free of forbidden wrappers', () {
    const newLiterals = <String>[
      '0xfffbfefe',
      '0xffe6f5f4',
      '0xffbfdfde',
      '0xff8fc4c3',
      '0xff0a7683',
      '0xff0c8593',
      '0xff22d3ee',
      '0xffe8fbff',
      '0xff0a5661',
      '0xff0f6b75',
      '0xff3f626b',
      '0xff0b3a4a',
      '0xffd9f4f2',
    ];
    const sharedLiterals = <String>[
      '0xfffde8d8',
      '0xffc2410c',
      '0xfff2b99a',
      '0xffd9f2e3',
      '0xff1a7f4b',
      '0xffacdcbc',
    ];
    final circleSource = File('lib/ui_renewal_circles.dart').readAsStringSync();
    final circleLower = circleSource.toLowerCase();
    for (final literal in newLiterals) {
      expect(circleLower.contains(literal), isTrue, reason: literal);
    }
    for (final literal in sharedLiterals) {
      expect(circleLower.contains(literal), isFalse, reason: literal);
    }
    for (final forbidden in <String>[
      'withOpacity',
      'Opacity(',
      'ColorFiltered',
      'ShaderMask',
      'BackdropFilter',
      'ImageFiltered',
      'MaskFilter',
      'BoxShadow',
      'TextPainter',
    ]) {
      expect(circleSource.contains(forbidden), isFalse, reason: forbidden);
    }
    expect(circleSource, contains('#e6f5f4'));
    expect(circleSource, contains('#bfdfde'));
    expect(circleSource, contains('#f4f6fa'));

    final insuranceSource = File('lib/ui_insurance_card.dart')
        .readAsStringSync()
        .toLowerCase();
    final insuranceLiterals = RegExp(r'0x[0-9a-f]{8}')
        .allMatches(insuranceSource)
        .map((match) => match.group(0)!)
        .where((literal) => literal.substring(4) != 'ffffff')
        .where((literal) => literal.substring(4) != '000000')
        .toSet();
    for (final literal in insuranceLiterals) {
      expect(circleLower.contains(literal), isFalse, reason: literal);
    }

    final files = Directory('lib')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      if (name == 'ui_renewal_circles.dart') continue;
      final source = file.readAsStringSync().toLowerCase();
      for (final literal in newLiterals) {
        expect(
          source.contains(literal),
          isFalse,
          reason: '$literal leaked into $name',
        );
      }
    }
  });

  testWidgets(
    'footprint, gaps, labels and scroll extent match the recorded baseline',
    (tester) async {
      final today = _today();
      await _pumpHome(
        tester,
        _synthetic(
          today,
          mot: addCalendarDays(today, 120),
          permit: addCalendarDays(today, 200),
        ),
      );
      expect(tester.takeException(), isNull);
      final rings = _ringFinder();
      expect(rings, findsNWidgets(2));
      final ring0 = tester.getRect(rings.at(0));
      final ring1 = tester.getRect(rings.at(1));
      final insurance = tester.getRect(find.byKey(const Key('insurance-card')));
      final oil = tester.getRect(find.byKey(const Key('oil-card')));
      final odometer = tester.getRect(_odometerCard());
      final motLabel = tester.getRect(find.text('MOT Renewal'));
      final permitLabel = tester.getRect(find.text('Permit Renewal'));
      final motDate = tester.getRect(
        find.text(fmtDate(addCalendarDays(today, 120))),
      );
      final permitDate = tester.getRect(
        find.text(fmtDate(addCalendarDays(today, 200))),
      );
      final circlesRow = find
          .ancestor(of: rings.first, matching: find.byType(Row))
          .first;
      final gap12 = tester.getRect(
        find.descendant(
          of: circlesRow,
          matching: find.byWidgetPredicate(
            (w) => w is SizedBox && w.width == 12 && w.height == null,
          ),
        ),
      );
      final scrollable = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      expect(ring0.size, const Size(134, 134));
      expect(ring1.size, const Size(134, 134));
      expect(
        math.min(ring0.top, ring1.top) - insurance.bottom,
        closeTo(20.0, 0.1),
      );
      expect(gap12.width, closeTo(12.0, 0.01));
      expect(motLabel.top - ring0.bottom, closeTo(6.0, 0.1));
      expect(permitLabel.top - ring1.bottom, closeTo(6.0, 0.1));
      expect(motDate.top, closeTo(motLabel.bottom, 0.1));
      expect(permitDate.top, closeTo(permitLabel.bottom, 0.1));
      // Values recorded from the pre-edit synthetic baseline harness at
      // 430dp/scale 1.0.
      expect(ring0, _rectCloseTo(_baselineRing0));
      expect(ring1, _rectCloseTo(_baselineRing1));
      expect(insurance, _rectCloseTo(_baselineInsurance));
      expect(oil, _rectCloseTo(_baselineOil));
      expect(odometer, _rectCloseTo(_baselineOdometer));
      expect(motLabel, _rectCloseTo(_baselineMotLabel));
      expect(permitLabel, _rectCloseTo(_baselinePermitLabel));
      expect(motDate, _rectCloseTo(_baselineMotDate));
      expect(permitDate, _rectCloseTo(_baselinePermitDate));
      expect(gap12, _rectCloseTo(_baselineGap12));
      expect(
        scrollable.position.maxScrollExtent,
        closeTo(_baselineMaxScrollExtent, 0.1),
      );
      expect(
        scrollable.position.viewportDimension,
        closeTo(_baselineViewportDimension, 0.1),
      );
    },
  );

  testWidgets(
    'responsive sizes and all states keep text clear of the ring without overflow',
    (tester) async {
      final today = _today();
      final states = <(String, DateTime?, DateTime?)>[
        (
          'far-future',
          addCalendarDays(today, 400),
          addCalendarDays(today, 366),
        ),
        ('active', addCalendarDays(today, 120), addCalendarDays(today, 183)),
        ('singular', addCalendarDays(today, 1), addCalendarDays(today, 1)),
        ('zero-day', today, today),
        ('expired', addCalendarDays(today, -10), addCalendarDays(today, -10)),
        ('unset', null, null),
        ('mixed', addCalendarDays(today, 120), addCalendarDays(today, -10)),
      ];
      final sizes = <(double, double, double, double)>[
        (280, 1400, 1.0, 118),
        (280, 1400, 1.5, 118),
        (320, 1600, 1.5, 134),
        (320, 1600, 2.0, 134),
        (430, 1000, 1.0, 134),
        (800, 1400, 1.0, 134),
      ];
      for (final size in sizes) {
        for (final state in states) {
          await _pumpHome(
            tester,
            _synthetic(today, mot: state.$2, permit: state.$3),
            width: size.$1,
            height: size.$2,
            textScale: size.$3,
          );
          expect(
            tester.takeException(),
            isNull,
            reason: '${state.$1} at ${size.$1}/${size.$3}',
          );
          final rings = _ringFinder();
          expect(rings, findsNWidgets(2));
          for (var i = 0; i < 2; i++) {
            final ringRect = tester.getRect(rings.at(i));
            expect(ringRect.width, closeTo(size.$4, 0.01));
            expect(ringRect.height, closeTo(size.$4, 0.01));
            final innerClearance = ringRect.width * (0.45 - 0.045 - 0.025);
            final texts = find.descendant(
              of: rings.at(i),
              matching: find.byType(Text),
            );
            final count = texts.evaluate().length;
            expect(count, greaterThan(0));
            for (var j = 0; j < count; j++) {
              final textRect = tester.getRect(texts.at(j));
              for (final corner in <Offset>[
                textRect.topLeft,
                textRect.topRight,
                textRect.bottomLeft,
                textRect.bottomRight,
              ]) {
                final distance = (corner - ringRect.center).distance;
                expect(
                  distance,
                  lessThanOrEqualTo(innerClearance + 0.05),
                  reason: '${state.$1} ${size.$1}/${size.$3} ring $i text $j',
                );
              }
            }
          }
        }
      }
    },
  );

  testWidgets('painter repaints only when set or fraction changes', (
    tester,
  ) async {
    final today = _today();
    await _pumpHome(
      tester,
      _synthetic(
        today,
        mot: addCalendarDays(today, 400),
        permit: addCalendarDays(today, 500),
      ),
    );
    var rings = _ringFinder();
    var painter0 = tester.widget<CustomPaint>(rings.at(0)).painter!;
    var painter1 = tester.widget<CustomPaint>(rings.at(1)).painter!;
    expect(painter1.shouldRepaint(painter0), isFalse);
    expect(painter0.shouldRepaint(painter1), isFalse);

    await _pumpHome(
      tester,
      _synthetic(today, mot: null, permit: addCalendarDays(today, 400)),
    );
    rings = _ringFinder();
    final unsetPainter = tester.widget<CustomPaint>(rings.at(0)).painter!;
    final farPainter = tester.widget<CustomPaint>(rings.at(1)).painter!;
    expect(farPainter.shouldRepaint(unsetPainter), isTrue);
    expect(unsetPainter.shouldRepaint(farPainter), isTrue);
    expect(painter0.shouldRepaint(farPainter), isFalse);

    await _pumpHome(
      tester,
      _synthetic(
        today,
        mot: addCalendarDays(today, 120),
        permit: addCalendarDays(today, -10),
      ),
    );
    rings = _ringFinder();
    painter0 = tester.widget<CustomPaint>(rings.at(0)).painter!;
    painter1 = tester.widget<CustomPaint>(rings.at(1)).painter!;
    expect(painter1.shouldRepaint(painter0), isTrue);
  });
}

Matcher _rectCloseTo(List<double> values) => isA<Rect>()
    .having((r) => r.left, 'left', closeTo(values[0], 0.01))
    .having((r) => r.top, 'top', closeTo(values[1], 0.01))
    .having((r) => r.width, 'width', closeTo(values[2], 0.01))
    .having((r) => r.height, 'height', closeTo(values[3], 0.01));

// Values recorded from the pre-edit synthetic baseline harness.
const List<double> _baselineRing0 = <double>[45.5, 585.3404, 134.0, 134.0];
const List<double> _baselineRing1 = <double>[250.5, 575.3404, 134.0, 134.0];
const List<double> _baselineInsurance = <double>[16.0, 402.7404, 398.0, 152.6];
const List<double> _baselineOil = <double>[16.0, 243.1404, 398.0, 147.6];
const List<double> _baselineOdometer = <double>[16.0, 68.0, 398.0, 155.1404];
const List<double> _baselineMotLabel = <double>[34.125, 725.3404, 156.75, 20.0];
const List<double> _baselinePermitLabel = <double>[
  221.0,
  715.3404,
  193.0,
  40.0,
];
const List<double> _baselineMotDate = <double>[41.25, 745.3404, 142.5, 20.0];
const List<double> _baselinePermitDate = <double>[
  246.25,
  755.3404,
  142.5,
  20.0,
];
const List<double> _baselineGap12 = <double>[209.0, 675.3404, 12.0, 0.0];
const double _baselineMaxScrollExtent = 0.0;
const double _baselineViewportDimension = 723.3404;
