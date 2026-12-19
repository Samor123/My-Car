import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/calc.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _MemoryStore extends DataStore {
  _MemoryStore(this.data) : super(Directory.systemTemp);

  CarData data;
  int saveCalls = 0;

  @override
  Future<CarData> load() async => CarData.fromJson(data.toJson());

  @override
  Future<void> save(CarData next) async {
    data = CarData.fromJson(next.toJson());
    saveCalls++;
  }
}

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

CarData _synthetic({
  int odometer = 54321,
  int oilMileage = 52000,
  String oilDate = '2031-04-17',
  int? insuranceAllowance = 7000,
  int? insuranceStartMileage = 52000,
  DateTime? insuranceStart,
  DateTime? insuranceEnd,
}) => CarData.fromJson(<String, dynamic>{
  'schemaVersion': CarData.knownSchemaVersion,
  'exportedAt': null,
  'plateNumber': null,
  'odometerMiles': odometer,
  'odometerUpdated': '2031-05-09',
  'oil': <String, dynamic>{
    'lastChangeDate': oilDate,
    'mileageAtChange': oilMileage,
  },
  'insurance': insuranceAllowance == null
      ? null
      : <String, dynamic>{
          'allowanceMiles': insuranceAllowance,
          'periodStartMileage': insuranceStartMileage,
          'periodStart': _iso(insuranceStart ?? DateTime(2031, 1, 1)),
          'periodEnd': _iso(insuranceEnd ?? DateTime(2032, 1, 1)),
        },
  'renewals': <String, dynamic>{'mot': '2032-03-02', 'permit': '2032-05-04'},
});

CarData _longData() => CarData.fromJson(<String, dynamic>{
  'schemaVersion': CarData.knownSchemaVersion,
  'exportedAt': null,
  'plateNumber': null,
  'odometerMiles': maxMiles,
  'odometerUpdated': '2031-12-31',
  'oil': null,
  'insurance': <String, dynamic>{
    'allowanceMiles': 1000,
    'periodStartMileage': 0,
    'periodStart': '1955-02-03',
    'periodEnd': '2088-04-05',
  },
  'renewals': <String, dynamic>{'mot': '2099-11-30', 'permit': null},
});

CarData _maxLimitData() => CarData.fromJson(<String, dynamic>{
  'schemaVersion': CarData.knownSchemaVersion,
  'exportedAt': null,
  'plateNumber': null,
  'odometerMiles': maxMiles,
  'odometerUpdated': '2031-12-31',
  'oil': null,
  'insurance': <String, dynamic>{
    'allowanceMiles': maxMiles,
    'periodStartMileage': maxMiles,
    'periodStart': '2031-01-01',
    'periodEnd': '2032-01-01',
  },
  'renewals': <String, dynamic>{'mot': null, 'permit': null},
});

Future<_MemoryStore> _pumpHome(
  WidgetTester tester, {
  required CarData data,
  double width = 430,
  double height = 1000,
  double textScale = 1.0,
  _MemoryStore? store,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  final actualStore = store ?? _MemoryStore(data);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      home: HomeScreen(key: UniqueKey(), store: actualStore),
    ),
  );
  await tester.pumpAndSettle();
  return actualStore;
}

Finder _insuranceCardFinder() => find.byKey(const Key('insurance-card'));

Finder _inIns(Finder matching) =>
    find.descendant(of: _insuranceCardFinder(), matching: matching);

Finder _oilCardFinder() => find.byKey(const Key('oil-card'));

Finder _inOil(Finder matching) =>
    find.descendant(of: _oilCardFinder(), matching: matching);

Finder _insuranceImage() => _inIns(
  find.byWidgetPredicate(
    (widget) =>
        widget is Image &&
        widget.image is AssetImage &&
        (widget.image as AssetImage).assetName == 'assets/insurance.png',
  ),
);

Finder _insuranceBars() => _inIns(find.byType(LinearProgressIndicator));

Finder _insuranceBar() => _insuranceBars().first;

Finder _headerRichText() => _inIns(
  find.byWidgetPredicate(
    (widget) =>
        widget is RichText &&
        widget.text.toPlainText().startsWith('Insurance · '),
  ),
);

String _headerPlain(WidgetTester tester) =>
    tester.widget<RichText>(_headerRichText()).text.toPlainText();

Rect _insuranceRect(WidgetTester tester) =>
    tester.getRect(_insuranceCardFinder());

Rect _oilRect(WidgetTester tester) => tester.getRect(_oilCardFinder());

Rect _cardRectFromDescendant(WidgetTester tester, Finder descendant) {
  for (final element
      in find
          .ancestor(of: descendant, matching: find.byType(Container))
          .evaluate()) {
    final render = element.renderObject;
    if (render is! RenderBox) continue;
    final rect = render.localToGlobal(Offset.zero) & render.size;
    if ((rect.width - 398).abs() < 2 && rect.height > 80) return rect;
  }
  throw StateError('Card container not found');
}

bool _inside(Rect outer, Rect inner) {
  const tolerance = 0.05;
  return inner.left >= outer.left - tolerance &&
      inner.top >= outer.top - tolerance &&
      inner.right <= outer.right + tolerance &&
      inner.bottom <= outer.bottom + tolerance;
}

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

Color _compositeOver(Color foreground, Color background) {
  final fg = foreground.toARGB32();
  final bg = background.toARGB32();
  final alpha = ((fg >> 24) & 0xff) / 255.0;
  int blend(int f, int b) => (f * alpha + b * (1 - alpha)).round();
  return Color.fromARGB(
    255,
    blend((fg >> 16) & 0xff, (bg >> 16) & 0xff),
    blend((fg >> 8) & 0xff, (bg >> 8) & 0xff),
    blend(fg & 0xff, bg & 0xff),
  );
}

double _contrastRatio(Color first, Color second) {
  final a = _relativeLuminance(first);
  final b = _relativeLuminance(second);
  final lighter = math.max(a, b);
  final darker = math.min(a, b);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  testWidgets(
    'two synthetic insurance records update every displayed value without stale text',
    (tester) async {
      final today = _today();
      final firstStart = addCalendarDays(today, -100);
      final firstEnd = addCalendarDays(today, 265);
      await _pumpHome(
        tester,
        data: _synthetic(insuranceStart: firstStart, insuranceEnd: firstEnd),
      );
      expect(tester.takeException(), isNull);

      final firstDays = daysLeftPhrase(firstEnd, today);
      final firstPercent = insuranceTimePercent(firstStart, firstEnd, today);
      expect(_inIns(find.text('4,679 miles left')), findsOneWidget);
      expect(_inIns(find.text('2,321 of 7,000 miles')), findsOneWidget);
      expect(_headerPlain(tester), 'Insurance · $firstDays');
      expect(_inIns(find.text('On track')), findsNothing);
      expect(_inIns(find.text('Used up')), findsNothing);
      expect(_inIns(find.text('Over limit')), findsNothing);
      var bar = tester.widget<LinearProgressIndicator>(_insuranceBar());
      expect(
        bar.value,
        closeTo(insuranceMilesFraction(54321, 52000, 7000), 1e-9),
      );
      expect(bar.value, closeTo(2321 / 7000, 1e-9));

      await tester.tap(_inIns(find.byTooltip('Expand details')));
      await tester.pumpAndSettle();
      expect(_inIns(find.text(fmtDate(firstStart))), findsOneWidget);
      expect(_inIns(find.text('$firstPercent%')), findsOneWidget);
      expect(_inIns(find.text(fmtDate(firstEnd))), findsOneWidget);
      expect(_inIns(find.text('Limit at 59,000 miles')), findsOneWidget);

      final secondStart = addCalendarDays(today, -30);
      final secondEnd = addCalendarDays(today, 335);
      await _pumpHome(
        tester,
        data: _synthetic(
          odometer: 61500,
          insuranceAllowance: 9000,
          insuranceStart: secondStart,
          insuranceEnd: secondEnd,
        ),
      );
      expect(tester.takeException(), isNull);
      final secondDays = daysLeftPhrase(secondEnd, today);
      final secondPercent = insuranceTimePercent(secondStart, secondEnd, today);
      expect(secondDays, isNot(firstDays));
      expect(secondPercent, isNot(firstPercent));
      expect(_headerPlain(tester), 'Insurance · $secondDays');
      expect(
        _inIns(
          find.byWidgetPredicate(
            (widget) =>
                widget is RichText &&
                widget.text.toPlainText() == 'Insurance · $firstDays',
          ),
        ),
        findsNothing,
      );
      expect(_inIns(find.text('500 over')), findsOneWidget);
      expect(_inIns(find.text('9,500 of 9,000 miles')), findsOneWidget);
      expect(_inIns(find.text('Over limit')), findsOneWidget);
      expect(_inIns(find.text('On track')), findsNothing);
      bar = tester.widget<LinearProgressIndicator>(_insuranceBar());
      expect(
        bar.value,
        closeTo(insuranceMilesFraction(61500, 52000, 9000), 1e-9),
      );
      expect(bar.value, 1.0);

      expect(_inIns(find.text('4,679 miles left')), findsNothing);
      expect(_inIns(find.text('2,321 of 7,000 miles')), findsNothing);
      expect(_inIns(find.text(fmtDate(firstStart))), findsNothing);
      expect(_inIns(find.text('$firstPercent%')), findsNothing);
      expect(_inIns(find.text(fmtDate(firstEnd))), findsNothing);
      expect(_inIns(find.text('Limit at 59,000 miles')), findsNothing);

      await tester.tap(_inIns(find.byTooltip('Expand details')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(_inIns(find.text(fmtDate(secondStart))), findsOneWidget);
      expect(_inIns(find.text('$secondPercent%')), findsOneWidget);
      expect(_inIns(find.text(fmtDate(secondEnd))), findsOneWidget);
      expect(_inIns(find.text('Limit at 61,000 miles')), findsOneWidget);
      expect(_inIns(find.text('Limit at 59,000 miles')), findsNothing);
    },
  );

  testWidgets(
    'empty state shows plain Insurance, Not set, empty bar and no pill',
    (tester) async {
      await _pumpHome(tester, data: CarData.empty());
      expect(tester.takeException(), isNull);
      expect(_inIns(find.text('Insurance')), findsOneWidget);
      expect(_headerRichText(), findsNothing);
      expect(_inIns(find.text('Not set')), findsNWidgets(2));
      expect(_inIns(find.text('Used up')), findsNothing);
      expect(_inIns(find.text('Over limit')), findsNothing);
      final bar = tester.widget<LinearProgressIndicator>(_insuranceBar());
      expect(bar.value, 0.0);

      await tester.tap(_inIns(find.byTooltip('Expand details')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(_inIns(find.text('Not set')), findsNWidgets(3));
      expect(_inIns(find.textContaining('Limit at')), findsNothing);
      expect(_inIns(find.textContaining('%')), findsNothing);
    },
  );

  testWidgets(
    'header title icons are absent and figure typography matches the oil card',
    (tester) async {
      await _pumpHome(tester, data: _synthetic());
      expect(tester.takeException(), isNull);
      expect(_inOil(find.byIcon(Icons.water_drop)), findsNothing);
      expect(_inIns(find.byIcon(Icons.shield)), findsNothing);
      expect(_inIns(find.byIcon(Icons.shield_outlined)), findsNothing);

      final oilFigure = tester.widget<Text>(
        _inOil(find.text('2,679 miles left')),
      );
      final insFigure = tester.widget<Text>(
        _inIns(find.text('4,679 miles left')),
      );
      final oilSpans = (oilFigure.textSpan! as TextSpan).children!
          .cast<TextSpan>();
      final insSpans = (insFigure.textSpan! as TextSpan).children!
          .cast<TextSpan>();
      expect(insSpans.map((span) => span.text).join(), '4,679 miles left');
      expect(insSpans.first.text, '4,679');
      expect(insSpans.last.text, ' miles left');
      expect(insFigure.style!.fontSize, closeTo(25.52, 0.001));
      expect(insFigure.style!.fontSize, oilFigure.style!.fontSize);
      expect(insFigure.style!.fontWeight, oilFigure.style!.fontWeight);
      expect(insSpans.last.style!.fontSize, closeTo(22.04, 0.001));
      expect(insSpans.last.style!.fontSize, oilSpans.last.style!.fontSize);
      expect(insSpans.last.style!.fontWeight, oilSpans.last.style!.fontWeight);
      expect(insSpans.last.style!.color, insFigure.style!.color);
    },
  );

  testWidgets(
    'used-up, over-limit, expired and singular-day variants preserve copy, pill and progress',
    (tester) async {
      final today = _today();

      await _pumpHome(
        tester,
        data: _synthetic(
          odometer: 59000,
          insuranceAllowance: 7000,
          insuranceStartMileage: 52000,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(_inIns(find.text('0 miles left')), findsOneWidget);
      expect(_inIns(find.text('7,000 of 7,000 miles')), findsOneWidget);
      expect(_inIns(find.text('Used up')), findsOneWidget);
      expect(_inIns(find.text('Over limit')), findsNothing);
      expect(
        tester.widget<LinearProgressIndicator>(_insuranceBar()).value,
        1.0,
      );

      await _pumpHome(
        tester,
        data: _synthetic(
          odometer: 59500,
          insuranceAllowance: 7000,
          insuranceStartMileage: 52000,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(_inIns(find.text('500 over')), findsOneWidget);
      expect(_inIns(find.text('7,500 of 7,000 miles')), findsOneWidget);
      expect(_inIns(find.text('Over limit')), findsOneWidget);
      expect(_inIns(find.text('Used up')), findsNothing);
      expect(
        tester.widget<LinearProgressIndicator>(_insuranceBar()).value,
        1.0,
      );

      await _pumpHome(
        tester,
        data: _synthetic(
          insuranceStart: addCalendarDays(today, -30),
          insuranceEnd: addCalendarDays(today, -1),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(_headerPlain(tester), 'Insurance · Expired');
      expect(_headerPlain(tester).contains('days left'), isFalse);

      await _pumpHome(
        tester,
        data: _synthetic(
          insuranceStart: addCalendarDays(today, -10),
          insuranceEnd: addCalendarDays(today, 1),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(_headerPlain(tester), 'Insurance · 1 day left');

      await _pumpHome(
        tester,
        data: _synthetic(
          insuranceStart: addCalendarDays(today, -10),
          insuranceEnd: today,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(_headerPlain(tester), 'Insurance · 0 days left');
    },
  );

  testWidgets(
    'progress value, left-to-right direction and clamping stay unchanged',
    (tester) async {
      await _pumpHome(tester, data: _longData());
      expect(tester.takeException(), isNull);
      final bar = tester.widget<LinearProgressIndicator>(_insuranceBar());
      expect(bar.value, 1.0);
      expect(bar.value, insuranceMilesFraction(maxMiles, 0, 1000));
      expect(bar.minHeight, 8.0);
      expect(bar.backgroundColor, const Color(0xffd9eaf0));
      expect(
        (bar.valueColor! as AlwaysStoppedAnimation<Color>).value,
        const Color(0xff1f8a5f),
      );
      expect(
        Directionality.of(tester.element(_insuranceBar())),
        TextDirection.ltr,
      );

      await _pumpHome(tester, data: _maxLimitData());
      expect(tester.takeException(), isNull);
      final maxBar = tester.widget<LinearProgressIndicator>(_insuranceBar());
      expect(maxBar.value, 0.0);
      expect(_inIns(find.text('9,999,999 miles left')), findsOneWidget);
      expect(_inIns(find.text('0 of 9,999,999 miles')), findsOneWidget);
      expect(_inIns(find.text('Over limit')), findsNothing);
      await tester.tap(_inIns(find.byTooltip('Expand details')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(_inIns(find.text('Limit at 19,999,998 miles')), findsOneWidget);
    },
  );

  testWidgets(
    'fold/collapse uses the existing tooltip, one glyph toggle and a 48dp target with no text overlap',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpHome(tester, data: _synthetic());
      expect(tester.takeException(), isNull);

      final expandOil = _inOil(find.byTooltip('Expand details'));
      final expandIns = _inIns(find.byTooltip('Expand details'));
      expect(expandOil, findsOneWidget);
      expect(expandIns, findsOneWidget);
      expect(find.byTooltip('Expand details'), findsNWidgets(2));
      expect(
        tester.getTopLeft(expandOil).dy,
        lessThan(tester.getTopLeft(expandIns).dy),
      );
      expect(tester.getSize(expandIns), const Size(48, 48));
      expect(
        tester.getSemantics(expandIns),
        isSemantics(
          label: 'Expand details',
          isButton: true,
          hasTapAction: true,
        ),
      );
      expect(_inIns(find.byIcon(Icons.expand_more)), findsOneWidget);
      expect(_inIns(find.byIcon(Icons.expand_less)), findsNothing);

      final card = _insuranceRect(tester);
      final toggleRect = tester.getRect(expandIns);
      final usageRect = tester.getRect(
        _inIns(find.text('2,321 of 7,000 miles')),
      );
      expect(_inside(card, toggleRect), isTrue);
      expect(toggleRect.overlaps(usageRect), isFalse);
      expect(toggleRect.center.dy, closeTo(usageRect.center.dy, 0.75));

      // Expanding the oil card leaves the unqualified expand_more icon
      // resolving solely to the still-folded insurance card.
      await tester.tap(expandOil);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.expand_more), findsOneWidget);
      expect(_inIns(find.byIcon(Icons.expand_more)), findsOneWidget);
      expect(_inOil(find.byIcon(Icons.expand_less)), findsOneWidget);
      await tester.tap(_inOil(find.byTooltip('Collapse details')));
      await tester.pumpAndSettle();

      await tester.tap(expandIns);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final expandedCard = _insuranceRect(tester);
      final collapse = _inIns(find.byTooltip('Collapse details'));
      expect(collapse, findsOneWidget);
      expect(find.byTooltip('Collapse details'), findsOneWidget);
      expect(tester.getSize(collapse), const Size(48, 48));
      expect(
        tester.getSemantics(collapse),
        isSemantics(
          label: 'Collapse details',
          isButton: true,
          hasTapAction: true,
        ),
      );
      expect(_inIns(find.byIcon(Icons.expand_less)), findsOneWidget);
      expect(_inIns(find.byIcon(Icons.expand_more)), findsNothing);
      final collapseRect = tester.getRect(collapse);
      expect(_inside(expandedCard, collapseRect), isTrue);
      final expandedUsage = tester.getRect(
        _inIns(find.text('2,321 of 7,000 miles')),
      );
      expect(collapseRect.overlaps(expandedUsage), isFalse);
      expect(collapseRect.center.dy, closeTo(expandedUsage.center.dy, 0.75));
      for (final finder in <Finder>[
        _inIns(find.text('01/01/2031')),
        _inIns(find.textContaining('%')),
        _inIns(find.text('01/01/2032')),
        _inIns(find.text('Limit at 59,000 miles')),
      ]) {
        expect(finder, findsOneWidget);
        final rect = tester.getRect(finder);
        expect(collapseRect.overlaps(rect), isFalse);
        expect(_inside(expandedCard, rect), isTrue);
      }

      await tester.tap(collapse);
      await tester.pumpAndSettle();
      expect(_inIns(find.text('Limit at 59,000 miles')), findsNothing);
      expect(_inIns(find.byTooltip('Expand details')), findsOneWidget);
      expect(_inIns(find.byIcon(Icons.expand_more)), findsOneWidget);
      expect(_inIns(find.byIcon(Icons.expand_less)), findsNothing);
      semantics.dispose();
    },
  );

  testWidgets(
    'shield icon is the untouched decorative asset with BoxFit.contain, high filter quality and no effects',
    (tester) async {
      await _pumpHome(tester, data: _synthetic());
      expect(tester.takeException(), isNull);
      final iconFinder = _insuranceImage();
      expect(iconFinder, findsOneWidget);
      final image = tester.widget<Image>(iconFinder);
      expect(image.image, isA<AssetImage>());
      expect((image.image as AssetImage).assetName, 'assets/insurance.png');
      expect(image.fit, BoxFit.contain);
      expect(image.filterQuality, FilterQuality.high);
      expect(image.color, isNull);
      expect(image.colorBlendMode, isNull);
      expect(image.opacity, isNull);
      expect(image.excludeFromSemantics, isTrue);

      final iconSize = tester.getSize(iconFinder);
      expect(iconSize.width, greaterThan(60));
      expect(iconSize.width / iconSize.height, closeTo(250 / 285, 0.005));

      final iconAncestry = <Widget>[];
      tester.element(iconFinder).visitAncestorElements((element) {
        final widget = element.widget;
        if (widget is Row) return false;
        iconAncestry.add(widget);
        return true;
      });
      for (final type in <Type>[
        Opacity,
        ColorFiltered,
        ShaderMask,
        DecoratedBox,
        Container,
        ClipOval,
        PhysicalModel,
        CircleAvatar,
        GestureDetector,
        InkWell,
      ]) {
        expect(
          iconAncestry.whereType<Object>().where((w) => w.runtimeType == type),
          isEmpty,
          reason: '$type must not wrap the insurance icon',
        );
      }

      final card = _insuranceCardFinder();
      for (final type in <Type>[
        Opacity,
        ColorFiltered,
        ShaderMask,
        BackdropFilter,
        ImageFiltered,
      ]) {
        expect(
          find.descendant(of: card, matching: find.byType(type)),
          findsNothing,
          reason: '$type must not appear in the insurance card',
        );
      }

      await tester.tap(iconFinder, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(_inIns(find.byTooltip('Expand details')), findsOneWidget);
    },
  );

  testWidgets(
    'narrow, scaled and tablet widths render folded and expanded without overflow or collisions',
    (tester) async {
      final longPercent =
          '${insuranceTimePercent(DateTime(1955, 2, 3), DateTime(2088, 4, 5), _today())}%';
      const cases =
          <({String label, double width, double height, double scale})>[
            (label: '280dp @1.0', width: 280, height: 1600, scale: 1.0),
            (label: '280dp @1.5', width: 280, height: 1600, scale: 1.5),
            (label: '320dp @1.5', width: 320, height: 1800, scale: 1.5),
            (label: '320dp @2.0', width: 320, height: 1800, scale: 2.0),
            (label: '430dp @1.0', width: 430, height: 1100, scale: 1.0),
            (label: '800dp @1.0', width: 800, height: 1400, scale: 1.0),
          ];
      for (final c in cases) {
        await _pumpHome(
          tester,
          data: _longData(),
          width: c.width,
          height: c.height,
          textScale: c.scale,
        );
        expect(tester.takeException(), isNull, reason: c.label);
        final card = _insuranceRect(tester);
        expect(card.left, closeTo(16, 0.05), reason: c.label);
        expect(card.right, closeTo(c.width - 16, 0.05), reason: c.label);
        expect(card.width, closeTo(c.width - 32, 0.05), reason: c.label);

        final iconRect = tester.getRect(_insuranceImage());
        final dividerFinder = _inIns(
          find.byKey(const Key('insurance-divider')),
        );
        final infoFinder = _inIns(find.byKey(const Key('insurance-info')));
        final dividerRect = tester.getRect(dividerFinder);
        final infoRect = tester.getRect(infoFinder);
        final titleFinder = _headerRichText();
        final figureFinder = _inIns(find.text('9998999 over'));
        final usageFinder = _inIns(find.text('9,999,999 of 1,000 miles'));
        final pillFinder = _inIns(find.text('Over limit'));
        final expandFinder = _inIns(find.byTooltip('Expand details'));
        final chevronFinder = _inIns(find.byIcon(Icons.expand_more));
        expect(iconRect.width, greaterThan(0), reason: c.label);
        expect(titleFinder, findsOneWidget, reason: c.label);
        expect(figureFinder, findsOneWidget, reason: c.label);
        expect(usageFinder, findsOneWidget, reason: c.label);
        expect(pillFinder, findsOneWidget, reason: c.label);
        expect(expandFinder, findsOneWidget, reason: c.label);
        expect(chevronFinder, findsOneWidget, reason: c.label);

        final titleRect = tester.getRect(titleFinder);
        final figureRect = tester.getRect(figureFinder);
        final usageRect = tester.getRect(usageFinder);
        final pillRect = tester.getRect(pillFinder);
        final toggleRect = tester.getRect(expandFinder);
        final chevronRect = tester.getRect(chevronFinder);
        expect(
          tester.getSize(expandFinder),
          const Size(48, 48),
          reason: c.label,
        );

        for (final rect in <Rect>[
          iconRect,
          dividerRect,
          infoRect,
          titleRect,
          figureRect,
          usageRect,
          pillRect,
          toggleRect,
          chevronRect,
        ]) {
          expect(
            _inside(card, rect),
            isTrue,
            reason: '${c.label}: $rect in $card',
          );
        }

        expect(iconRect.overlaps(dividerRect), isFalse, reason: c.label);
        expect(iconRect.overlaps(infoRect), isFalse, reason: c.label);
        expect(iconRect.overlaps(figureRect), isFalse, reason: c.label);
        expect(iconRect.overlaps(pillRect), isFalse, reason: c.label);
        expect(dividerRect.overlaps(infoRect), isFalse, reason: c.label);
        expect(dividerRect.overlaps(pillRect), isFalse, reason: c.label);
        expect(dividerRect.overlaps(chevronRect), isFalse, reason: c.label);
        expect(pillRect.overlaps(toggleRect), isFalse, reason: c.label);
        expect(pillRect.overlaps(chevronRect), isFalse, reason: c.label);
        expect(usageRect.overlaps(toggleRect), isFalse, reason: c.label);
        expect(usageRect.overlaps(chevronRect), isFalse, reason: c.label);
        expect(figureRect.overlaps(pillRect), isFalse, reason: c.label);
        expect(figureRect.overlaps(toggleRect), isFalse, reason: c.label);
        expect(titleRect.overlaps(pillRect), isFalse, reason: c.label);
        expect(chevronRect.overlaps(toggleRect), isTrue, reason: c.label);
        expect(
          iconRect.right,
          lessThanOrEqualTo(dividerRect.left + 0.05),
          reason: c.label,
        );
        expect(
          infoRect.left,
          greaterThanOrEqualTo(dividerRect.right - 0.05),
          reason: c.label,
        );

        final titleWidget = tester.widget<RichText>(titleFinder);
        expect(titleWidget.maxLines, 1, reason: c.label);
        expect(titleWidget.softWrap, isFalse, reason: c.label);
        for (final finder in <Finder>[titleFinder, figureFinder, usageFinder]) {
          final paragraph = tester.renderObject<RenderParagraph>(finder);
          expect(paragraph.didExceedMaxLines, isFalse, reason: c.label);
        }

        await tester.tap(expandFinder);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${c.label} expanded');
        final expandedCard = _insuranceRect(tester);
        expect(expandedCard.top, closeTo(card.top, 0.01), reason: c.label);
        expect(expandedCard.width, closeTo(card.width, 0.01), reason: c.label);
        expect(expandedCard.height, greaterThan(card.height), reason: c.label);
        final collapseFinder = _inIns(find.byTooltip('Collapse details'));
        expect(collapseFinder, findsOneWidget, reason: c.label);
        final collapseRect = tester.getRect(collapseFinder);
        expect(
          tester.getSize(collapseFinder),
          const Size(48, 48),
          reason: c.label,
        );
        expect(_inside(expandedCard, collapseRect), isTrue, reason: c.label);

        final startFinder = _inIns(find.text('03/02/1955'));
        final percentFinder = _inIns(find.text(longPercent));
        final endFinder = _inIns(find.text('05/04/2088'));
        final limitFinder = _inIns(find.text('Limit at 1,000 miles'));
        final expandedUsageRect = tester.getRect(usageFinder);
        expect(startFinder, findsOneWidget, reason: c.label);
        expect(percentFinder, findsOneWidget, reason: c.label);
        expect(endFinder, findsOneWidget, reason: c.label);
        expect(limitFinder, findsOneWidget, reason: c.label);
        final startRect = tester.getRect(startFinder);
        final percentRect = tester.getRect(percentFinder);
        final endRect = tester.getRect(endFinder);
        final limitRect = tester.getRect(limitFinder);
        for (final rect in <Rect>[startRect, percentRect, endRect, limitRect]) {
          expect(
            _inside(expandedCard, rect),
            isTrue,
            reason: '${c.label}: $rect in $expandedCard',
          );
          expect(collapseRect.overlaps(rect), isFalse, reason: c.label);
          expect(iconRect.overlaps(rect), isFalse, reason: c.label);
          expect(dividerRect.overlaps(rect), isFalse, reason: c.label);
        }
        expect(
          collapseRect.overlaps(expandedUsageRect),
          isFalse,
          reason: c.label,
        );
        expect(startRect.overlaps(percentRect), isFalse, reason: c.label);
        expect(percentRect.overlaps(endRect), isFalse, reason: c.label);
        expect(startRect.overlaps(endRect), isFalse, reason: c.label);
        expect(limitRect.overlaps(startRect), isFalse, reason: c.label);
        expect(limitRect.overlaps(percentRect), isFalse, reason: c.label);
        expect(limitRect.overlaps(endRect), isFalse, reason: c.label);
        for (final rect in <Rect>[startRect, percentRect, endRect, limitRect]) {
          expect(rect.overlaps(expandedUsageRect), isFalse, reason: c.label);
          expect(rect.overlaps(pillRect), isFalse, reason: c.label);
        }
        for (final finder in <Finder>[
          startFinder,
          percentFinder,
          endFinder,
          limitFinder,
        ]) {
          final paragraph = tester.renderObject<RenderParagraph>(finder);
          expect(paragraph.didExceedMaxLines, isFalse, reason: c.label);
        }
      }
    },
  );

  testWidgets(
    'tablet width scales the shield, divider, text and card proportionally',
    (tester) async {
      await _pumpHome(tester, data: _synthetic());
      final phoneCard = _insuranceRect(tester);
      final phoneIcon = tester.getSize(_insuranceImage());
      final phoneDivider = tester.getRect(
        _inIns(find.byKey(const Key('insurance-divider'))),
      );
      final phoneFigure = tester.widget<Text>(
        _inIns(find.text('4,679 miles left')),
      );

      await _pumpHome(tester, data: _synthetic(), width: 800, height: 1400);
      expect(tester.takeException(), isNull);
      final tabletCard = _insuranceRect(tester);
      final tabletIcon = tester.getSize(_insuranceImage());
      final tabletDivider = tester.getRect(
        _inIns(find.byKey(const Key('insurance-divider'))),
      );
      final tabletFigure = tester.widget<Text>(
        _inIns(find.text('4,679 miles left')),
      );

      final iconScale = tabletIcon.width / phoneIcon.width;
      final cardHeightScale = tabletCard.height / phoneCard.height;
      final dividerScale = tabletDivider.height / phoneDivider.height;
      final textScale =
          tabletFigure.style!.fontSize! / phoneFigure.style!.fontSize!;
      expect(iconScale, greaterThan(1.5));
      expect(cardHeightScale, greaterThan(1.5));
      expect(dividerScale, greaterThan(1.5));
      expect(textScale, greaterThan(1.5));
      expect(iconScale, closeTo(cardHeightScale, 0.05));
      expect(iconScale, closeTo(dividerScale, 0.02));
      expect(iconScale, closeTo(textScale, 0.02));
      expect(phoneIcon.width / phoneIcon.height, closeTo(250 / 285, 0.005));
      expect(tabletIcon.width / tabletIcon.height, closeTo(250 / 285, 0.005));
      expect(
        tabletCard.height / tabletCard.width,
        closeTo(phoneCard.height / phoneCard.width, 0.01),
      );
      expect(tabletCard.width, 768);
      expect(phoneCard.width, 398);
    },
  );

  testWidgets(
    'folded card keeps baseline height, full width and neighbour gaps; expanding grows downward',
    (tester) async {
      await _pumpHome(tester, data: _synthetic());
      expect(tester.takeException(), isNull);
      final insurance = _insuranceRect(tester);
      // Recorded pre-edit footprint at 430dp/scale 1.0 with production fonts:
      // 398 x 152.6 folded, expanding by 62.0 while keeping top and width.
      expect(insurance.width, closeTo(398.0, 0.01));
      expect(insurance.left, closeTo(16.0, 0.01));
      expect(insurance.right, closeTo(414.0, 0.01));
      expect(insurance.height, closeTo(152.6, 0.5));

      final oil = _oilRect(tester);
      final odometerBackdrop = find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint &&
            widget.painter != null &&
            widget.painter.runtimeType.toString() == '_OdometerBackdropPainter',
      );
      expect(odometerBackdrop, findsOneWidget);
      final odometer = tester.getRect(odometerBackdrop);
      expect(oil.top - odometer.bottom, closeTo(20.0, 0.1));
      expect(insurance.top - oil.bottom, closeTo(12.0, 0.1));

      final rings = find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint &&
            widget.painter != null &&
            widget.painter.runtimeType.toString() == '_RingPainter',
      );
      expect(rings, findsNWidgets(2));
      final ringTopBefore = math.min(
        tester.getRect(rings.first).top,
        tester.getRect(rings.last).top,
      );
      expect(ringTopBefore - insurance.bottom, closeTo(20.0, 0.1));

      final descendantInsurance = _cardRectFromDescendant(
        tester,
        find.byTooltip('Expand details').last,
      );
      expect(descendantInsurance, insurance);

      await tester.tap(_inIns(find.byTooltip('Expand details')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final expanded = _insuranceRect(tester);
      expect(expanded.top, closeTo(insurance.top, 0.01));
      expect(expanded.width, closeTo(insurance.width, 0.01));
      expect(expanded.height - insurance.height, closeTo(62.0, 0.6));
      final ringTopAfter = math.min(
        tester.getRect(rings.first).top,
        tester.getRect(rings.last).top,
      );
      expect(ringTopAfter - expanded.bottom, closeTo(20.0, 0.1));
      expect(ringTopAfter - ringTopBefore, closeTo(62.0, 0.6));

      await tester.tap(_inIns(find.byTooltip('Collapse details')));
      await tester.pumpAndSettle();
      expect(_insuranceRect(tester).height, closeTo(insurance.height, 0.01));
      expect(
        _cardRectFromDescendant(tester, find.byTooltip('Expand details').last),
        insurance,
      );
    },
  );

  testWidgets(
    'text, chevron and progress contrast meet the documented worst-case bounds',
    (tester) async {
      await _pumpHome(tester, data: _synthetic(odometer: 59500));
      expect(tester.takeException(), isNull);
      // Conservative worst-case composited info surface documented in
      // lib/ui_insurance_card.dart (luminance 0.8997).
      const worstCaseBackground = Color(0xffe5f8ee);
      const oldPaleMint = Color(0xffd9f2e3);
      final titleSpan =
          (tester.widget<RichText>(_headerRichText()).text as TextSpan);
      final titleColor = titleSpan.style!.color!;
      final daysColor = (titleSpan.children!.last as TextSpan).style!.color!;
      final figureColor = tester
          .widget<Text>(_inIns(find.text('500 over')))
          .style!
          .color!;
      final usageColor = tester
          .widget<Text>(_inIns(find.text('7,500 of 7,000 miles')))
          .style!
          .color!;
      final chevronColor = tester
          .widget<Icon>(_inIns(find.byIcon(Icons.expand_more)))
          .color!;
      expect(titleColor, figureColor);
      expect(chevronColor, titleColor);
      expect(_inIns(find.byIcon(Icons.shield)), findsNothing);
      expect(_inIns(find.byIcon(Icons.shield_outlined)), findsNothing);
      expect(daysColor, const Color(0xff1a7f4b));
      for (final pair in <(Color, double)>[
        (titleColor, 4.5),
        (figureColor, 3.0),
        (usageColor, 4.5),
        (chevronColor, 3.0),
        (daysColor, 4.5),
      ]) {
        expect(
          _contrastRatio(pair.$1, worstCaseBackground),
          greaterThanOrEqualTo(pair.$2),
          reason: '${pair.$1} on worst-case surface',
        );
      }

      await tester.tap(_inIns(find.byTooltip('Expand details')));
      await tester.pumpAndSettle();
      for (final finder in <Finder>[
        _inIns(find.text('01/01/2031')),
        _inIns(find.textContaining('%')),
        _inIns(find.text('01/01/2032')),
        _inIns(find.text('Limit at 59,000 miles')),
      ]) {
        final color = tester.widget<Text>(finder).style!.color!;
        expect(
          _contrastRatio(color, worstCaseBackground),
          greaterThanOrEqualTo(4.5),
        );
      }

      final bar = tester.widget<LinearProgressIndicator>(_insuranceBar());
      expect(
        _contrastRatio(
          (bar.valueColor! as AlwaysStoppedAnimation<Color>).value,
          bar.backgroundColor!,
        ),
        greaterThanOrEqualTo(3.0),
      );

      // Inherited pill exception: the unchanged 12% tint keeps neither state
      // at 4.5:1, but the lighter new surface never reduces contrast versus
      // the old pale-mint surface.
      expect(_relativeLuminance(oldPaleMint), closeTo(0.8380, 0.0005));
      expect(
        _relativeLuminance(worstCaseBackground),
        greaterThanOrEqualTo(_relativeLuminance(oldPaleMint)),
      );
      for (final entry in <(Color, Color)>[
        (const Color(0xffb54708), const Color(0xffb54708)),
        (const Color(0xffd92d20), const Color(0xffd92d20)),
      ]) {
        final fg = entry.$1;
        final tint = entry.$2.withValues(alpha: 0.12);
        final oldPillBg = _compositeOver(tint, oldPaleMint);
        final newPillBg = _compositeOver(tint, worstCaseBackground);
        expect(
          _contrastRatio(fg, newPillBg),
          greaterThanOrEqualTo(_contrastRatio(fg, oldPillBg)),
        );
      }
    },
  );

  testWidgets(
    'surrounding odometer, oil card, circles, Settings and data flows stay unchanged',
    (tester) async {
      final store = _MemoryStore(_synthetic());
      await _pumpHome(tester, data: store.data, store: store);
      expect(tester.takeException(), isNull);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.painter != null &&
              widget.painter.runtimeType.toString() ==
                  '_OdometerBackdropPainter',
        ),
        findsOneWidget,
      );
      expect(find.text('Odometer'), findsOneWidget);
      expect(find.text('54,321'), findsOneWidget);
      expect(find.text('Updated 09/05/2031'), findsOneWidget);
      expect(_oilCardFinder(), findsOneWidget);
      expect(_inOil(find.text('Oil change')), findsOneWidget);
      expect(_inOil(find.text('2,679 miles left')), findsOneWidget);
      expect(
        _inOil(
          find.byWidgetPredicate(
            (widget) =>
                widget is Image &&
                widget.image is AssetImage &&
                (widget.image as AssetImage).assetName == 'assets/oil.png',
          ),
        ),
        findsOneWidget,
      );
      final rings = find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint &&
            widget.painter != null &&
            widget.painter.runtimeType.toString() == '_RingPainter',
      );
      expect(rings, findsNWidgets(2));
      expect(tester.getSize(rings.at(0)), const Size(134, 134));
      expect(tester.getSize(rings.at(1)), const Size(134, 134));
      expect(find.text('MOT Renewal'), findsOneWidget);
      expect(find.text('Permit Renewal'), findsOneWidget);
      expect(find.text('02/03/2032'), findsOneWidget);
      expect(find.text('04/05/2032'), findsOneWidget);

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      final dialog = find.byType(Dialog);
      expect(dialog, findsOneWidget);
      const titles = <String>[
        'Number plate',
        'Update reading',
        'Oil change',
        'Insurance allowance',
        'Renewal dates',
        'Your data',
      ];
      for (final title in titles) {
        final tile = find.descendant(of: dialog, matching: find.text(title));
        expect(tile, findsOneWidget);
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
      }
      final updateTile = find.descendant(
        of: dialog,
        matching: find.text('Update reading'),
      );
      await tester.ensureVisible(updateTile);
      await tester.pumpAndSettle();
      await tester.tap(updateTile);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '55000');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(store.saveCalls, 1);
      expect(store.data.odometerMiles, 55000);
      expect(find.text('55,000'), findsOneWidget);
      expect(_inIns(find.text('4,000 miles left')), findsOneWidget);
      expect(_inIns(find.text('3,000 of 7,000 miles')), findsOneWidget);
    },
  );

  test('insurance card palette stays private and avoids every shared palette literal', () async {
    const sharedLiterals = <String>[
      '0xfffde8d8',
      '0xffc2410c',
      '0xfff2b99a',
      '0xffd9f2e3',
      '0xff1a7f4b',
      '0xffacdcbc',
    ];
    final insuranceFile = File('lib/ui_insurance_card.dart');
    final insuranceSource = insuranceFile.readAsStringSync();
    final insuranceLower = insuranceSource.toLowerCase();
    for (final literal in sharedLiterals) {
      expect(insuranceLower.contains(literal), isFalse, reason: literal);
    }
    expect(
      RegExp(r'const\s+Color\s+_insuranceCardInk\b').hasMatch(insuranceSource),
      isTrue,
    );

    final colorLiterals = RegExp(r'0x[0-9a-f]{8}')
        .allMatches(insuranceLower)
        .map((match) => match.group(0)!)
        .where((literal) => literal.substring(4) != 'ffffff')
        .where((literal) => literal.substring(4) != '000000')
        .toSet();
    expect(colorLiterals, isNotEmpty);
    final files = Directory('lib')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      if (name == 'ui_insurance_card.dart') continue;
      final source = file.readAsStringSync().toLowerCase();
      for (final literal in colorLiterals) {
        expect(
          source.contains(literal),
          isFalse,
          reason: '$literal leaked into $name',
        );
      }
    }
  });
}
