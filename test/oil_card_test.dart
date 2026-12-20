import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/calc.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _MemoryStore extends DataStore {
  _MemoryStore(CarData car) : app = AppData.single(car), super(Directory.systemTemp);

  AppData app;
  int saveCalls = 0;

  CarData get data => app.selectedCar!;

  @override
  Future<AppData> load() async => AppData.fromLiveJson(app.toJson());

  @override
  Future<void> save(AppData next) async {
    app = AppData.fromLiveJson(next.toJson());
    saveCalls++;
  }
}

CarData _synthetic({
  int odometer = 68420,
  int? oilMileage = 65000,
  String oilDate = '2031-04-17',
  int? insuranceStartMileage,
}) => CarData.fromJson(<String, dynamic>{
  'plate': 'TST 101',
  'odometerMiles': odometer,
  'odometerUpdated': '2031-05-09',
  'oil': oilMileage == null
      ? null
      : <String, dynamic>{
          'lastChangeDate': oilDate,
          'mileageAtChange': oilMileage,
        },
  'insurance': <String, dynamic>{
    'allowanceMiles': 6000,
    'periodStartMileage': insuranceStartMileage ?? math.max(0, odometer - 2420),
    'periodStart': '2031-01-01',
    'periodEnd': '2032-01-01',
  },
  'renewals': <String, dynamic>{'mot': '2032-03-02', 'permit': '2032-05-04'},
});

CarData _maxData() => CarData.fromJson(<String, dynamic>{
  'plate': 'TST 101',
  'odometerMiles': maxMiles,
  'odometerUpdated': '2031-12-31',
  'oil': <String, dynamic>{
    'lastChangeDate': '2031-01-01',
    'mileageAtChange': 0,
  },
  'insurance': <String, dynamic>{
    'allowanceMiles': 9999999,
    'periodStartMileage': 0,
    'periodStart': '2031-01-01',
    'periodEnd': '2032-01-01',
  },
  'renewals': <String, dynamic>{'mot': '2032-12-31', 'permit': null},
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

Finder _oilCardFinder() => find.byKey(const Key('oil-card'));

Finder _inOil(Finder matching) =>
    find.descendant(of: _oilCardFinder(), matching: matching);

Finder _oilImage() => _inOil(
  find.byWidgetPredicate(
    (widget) =>
        widget is Image &&
        widget.image is AssetImage &&
        (widget.image as AssetImage).assetName == 'assets/oil.png',
  ),
);

Finder _oilBar() => _inOil(find.byType(LinearProgressIndicator));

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
    'two synthetic oil records drive formatted figures, usage, pill and progress',
    (tester) async {
      await _pumpHome(
        tester,
        data: _synthetic(odometer: 68420, oilMileage: 65000),
      );
      expect(tester.takeException(), isNull);
      expect(_inOil(find.text('Oil change')), findsOneWidget);
      expect(_inOil(find.text('1,580 miles left')), findsOneWidget);
      final titleText = tester.widget<Text>(_inOil(find.text('Oil change')));
      final figureText = tester.widget<Text>(
        _inOil(find.text('1,580 miles left')),
      );
      expect(figureText.style!.fontSize, closeTo(25.52, 0.001));
      expect(figureText.style!.color, titleText.style!.color);
      final figureSpans = (figureText.textSpan! as TextSpan).children!
          .cast<TextSpan>();
      expect(figureSpans.map((span) => span.text).join(), '1,580 miles left');
      expect(figureSpans.first.style?.fontSize, isNull);
      expect(figureSpans.last.style!.fontSize, closeTo(22.04, 0.001));
      expect(figureSpans.last.style!.color, titleText.style!.color);
      expect(_inOil(find.byIcon(Icons.water_drop)), findsNothing);
      expect(_inOil(find.text('3,420 of 5,000 miles')), findsOneWidget);
      expect(_inOil(find.text('On track')), findsNothing);
      expect(_inOil(find.text('Used up')), findsNothing);
      expect(_inOil(find.text('Over limit')), findsNothing);
      var bar = tester.widget<LinearProgressIndicator>(_oilBar());
      expect(bar.value, closeTo(oilFraction(68420, 65000), 1e-9));
      expect(bar.value, closeTo(0.684, 1e-9));
      expect(bar.minHeight, 8.0);
      expect(bar.backgroundColor, const Color(0xffeee7f0));
      expect(
        (bar.valueColor! as AlwaysStoppedAnimation<Color>).value,
        const Color(0xffd95504),
      );

      await _pumpHome(
        tester,
        data: _synthetic(odometer: 57410, oilMileage: 54960),
      );
      expect(tester.takeException(), isNull);
      expect(_inOil(find.text('Oil change')), findsOneWidget);
      expect(_inOil(find.text('2,550 miles left')), findsOneWidget);
      expect(_inOil(find.text('2,450 of 5,000 miles')), findsOneWidget);
      expect(_inOil(find.text('1,580 miles left')), findsNothing);
      expect(_inOil(find.text('3,420 of 5,000 miles')), findsNothing);
      expect(_inOil(find.text('Used up')), findsNothing);
      expect(_inOil(find.text('Over limit')), findsNothing);
      bar = tester.widget<LinearProgressIndicator>(_oilBar());
      expect(bar.value, closeTo(oilFraction(57410, 54960), 1e-9));
      expect(bar.value, closeTo(0.49, 1e-9));
    },
  );

  testWidgets('empty state shows Not set, empty progress and no status pill', (
    tester,
  ) async {
    await _pumpHome(tester, data: _synthetic(oilMileage: null));
    expect(tester.takeException(), isNull);
    expect(_inOil(find.text('Oil change')), findsOneWidget);
    expect(_inOil(find.text('Not set')), findsNWidgets(2));
    expect(_inOil(find.text('Used up')), findsNothing);
    expect(_inOil(find.text('Over limit')), findsNothing);
    final bar = tester.widget<LinearProgressIndicator>(_oilBar());
    expect(bar.value, 0.0);

    await tester.tap(_inOil(find.byTooltip('Expand details')));
    await tester.pumpAndSettle();
    expect(_inOil(find.text('Not set')), findsNWidgets(3));
    expect(find.textContaining('Last change'), findsNothing);
    expect(find.textContaining('Due at'), findsNothing);
  });

  testWidgets(
    'used-up and over-limit variants preserve copy, pill and clamped progress',
    (tester) async {
      await _pumpHome(
        tester,
        data: _synthetic(odometer: 61000, oilMileage: 56000),
      );
      expect(tester.takeException(), isNull);
      expect(_inOil(find.text('0 miles left')), findsOneWidget);
      expect(_inOil(find.text('5,000 of 5,000 miles')), findsOneWidget);
      expect(_inOil(find.text('Used up')), findsOneWidget);
      expect(_inOil(find.text('Over limit')), findsNothing);
      expect(tester.widget<LinearProgressIndicator>(_oilBar()).value, 1.0);

      await _pumpHome(
        tester,
        data: _synthetic(odometer: 61550, oilMileage: 56000),
      );
      expect(tester.takeException(), isNull);
      expect(_inOil(find.text('550 over')), findsOneWidget);
      expect(_inOil(find.text('5,550 of 5,000 miles')), findsOneWidget);
      expect(_inOil(find.text('Over limit')), findsOneWidget);
      expect(_inOil(find.text('Used up')), findsNothing);
      expect(tester.widget<LinearProgressIndicator>(_oilBar()).value, 1.0);

      expect(oilFraction(61000, 56000), 1.0);
      expect(oilFraction(61550, 56000), 1.0);
      expect(oilFraction(58400, 56000), closeTo(0.48, 1e-9));
    },
  );

  testWidgets(
    'expanded details fold through the existing tooltip and keep baseline growth',
    (tester) async {
      await _pumpHome(
        tester,
        data: _synthetic(odometer: 68420, oilMileage: 65000),
      );
      final folded = _oilRect(tester);
      expect(_inOil(find.text('Last change 17/04/2031')), findsNothing);
      expect(_inOil(find.text('Due at 70,000 miles')), findsNothing);
      final expand = _inOil(find.byTooltip('Expand details'));
      expect(expand, findsOneWidget);
      final toggleRect = tester.getRect(expand);
      expect(tester.getSize(expand), const Size(48, 48));
      expect(_inside(folded, toggleRect), isTrue);
      final usageRect = tester.getRect(
        _inOil(find.text('3,420 of 5,000 miles')),
      );
      expect(toggleRect.overlaps(usageRect), isFalse);

      await tester.tap(expand);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(_inOil(find.text('Last change 17/04/2031')), findsOneWidget);
      expect(_inOil(find.text('Due at 70,000 miles')), findsOneWidget);
      final expanded = _oilRect(tester);
      expect(expanded.top, closeTo(folded.top, 0.01));
      expect(expanded.height - folded.height, closeTo(46.0, 0.6));
      final collapse = _inOil(find.byTooltip('Collapse details'));
      expect(collapse, findsOneWidget);
      final collapseRect = tester.getRect(collapse);
      expect(tester.getSize(collapse), const Size(48, 48));
      expect(_inside(expanded, collapseRect), isTrue);
      expect(collapseRect.overlaps(usageRect), isFalse);
      expect(
        collapseRect.overlaps(
          tester.getRect(_inOil(find.text('Last change 17/04/2031'))),
        ),
        isFalse,
      );
      expect(
        collapseRect.overlaps(
          tester.getRect(_inOil(find.text('Due at 70,000 miles'))),
        ),
        isFalse,
      );

      await tester.tap(collapse);
      await tester.pumpAndSettle();
      expect(_inOil(find.text('Last change 17/04/2031')), findsNothing);
      expect(_inOil(find.text('Due at 70,000 miles')), findsNothing);
      expect(_oilRect(tester).height, closeTo(folded.height, 0.01));
      expect(_inOil(find.byTooltip('Expand details')), findsOneWidget);
    },
  );

  testWidgets(
    'oil icon is the untouched decorative asset with BoxFit.contain and no effects',
    (tester) async {
      await _pumpHome(
        tester,
        data: _synthetic(odometer: 68420, oilMileage: 65000),
      );
      expect(tester.takeException(), isNull);
      final iconFinder = _oilImage();
      expect(iconFinder, findsOneWidget);
      final image = tester.widget<Image>(iconFinder);
      expect(image.image, isA<AssetImage>());
      expect((image.image as AssetImage).assetName, 'assets/oil.png');
      expect(image.fit, BoxFit.contain);
      expect(image.filterQuality, FilterQuality.high);
      expect(image.color, isNull);
      expect(image.colorBlendMode, isNull);
      expect(image.opacity, isNull);
      expect(image.excludeFromSemantics, isTrue);

      final iconSize = tester.getSize(iconFinder);
      expect(iconSize.width, greaterThan(60));
      // 15% smaller than the previous 81.26dp droplet at 430dp width.
      expect(iconSize.width, closeTo(69.07, 0.05));
      expect(iconSize.width / iconSize.height, closeTo(250 / 339, 0.01));

      for (final type in <Type>[Opacity, ColorFiltered, ShaderMask]) {
        expect(
          find.ancestor(of: iconFinder, matching: find.byType(type)),
          findsNothing,
          reason: '$type must not wrap the oil icon',
        );
      }
      final iconAncestry = <Widget>[];
      tester.element(iconFinder).visitAncestorElements((element) {
        final widget = element.widget;
        if (widget is Row) return false;
        iconAncestry.add(widget);
        return true;
      });
      expect(iconAncestry.whereType<DecoratedBox>(), isEmpty);
      expect(iconAncestry.whereType<Container>(), isEmpty);
      expect(iconAncestry.whereType<ClipOval>(), isEmpty);
      expect(iconAncestry.whereType<PhysicalModel>(), isEmpty);
      expect(iconAncestry.whereType<CircleAvatar>(), isEmpty);
      expect(iconAncestry.whereType<GestureDetector>(), isEmpty);
      expect(iconAncestry.whereType<InkWell>(), isEmpty);

      await tester.tap(iconFinder, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(_inOil(find.text('Oil change')), findsOneWidget);
    },
  );

  testWidgets(
    'narrow, scaled and tablet widths render without overflow or collisions',
    (tester) async {
      const cases =
          <({String label, double width, double height, double scale})>[
            (label: '280dp @1.0', width: 280, height: 1600, scale: 1.0),
            (label: '280dp @1.5', width: 280, height: 1600, scale: 1.5),
            (label: '320dp @1.5', width: 320, height: 1800, scale: 1.5),
            (label: '320dp @2.0', width: 320, height: 1800, scale: 2.0),
            (label: '430dp @1.0', width: 430, height: 1000, scale: 1.0),
            (label: '800dp @1.0', width: 800, height: 1400, scale: 1.0),
          ];
      for (final c in cases) {
        await _pumpHome(
          tester,
          data: _maxData(),
          width: c.width,
          height: c.height,
          textScale: c.scale,
        );
        expect(tester.takeException(), isNull, reason: c.label);
        final card = _oilRect(tester);
        expect(card.left, closeTo(16, 0.05), reason: c.label);
        expect(card.right, closeTo(c.width - 16, 0.05), reason: c.label);
        expect(card.width, closeTo(c.width - 32, 0.05), reason: c.label);

        final iconRect = tester.getRect(_oilImage());
        final dividerFinder = _inOil(find.byKey(const Key('oil-divider')));
        final infoFinder = _inOil(find.byKey(const Key('oil-info')));
        final dividerRect = tester.getRect(dividerFinder);
        final infoRect = tester.getRect(infoFinder);
        final figureFinder = _inOil(find.text('9994999 over'));
        final usageFinder = _inOil(find.text('9,999,999 of 5,000 miles'));
        final pillFinder = _inOil(find.text('Over limit'));
        final expandFinder = _inOil(find.byTooltip('Expand details'));
        final chevronFinder = _inOil(find.byIcon(Icons.expand_more));
        expect(iconRect.width, greaterThan(0), reason: c.label);
        expect(figureFinder, findsOneWidget, reason: c.label);
        expect(usageFinder, findsOneWidget, reason: c.label);
        expect(pillFinder, findsOneWidget, reason: c.label);
        expect(expandFinder, findsOneWidget, reason: c.label);
        expect(chevronFinder, findsOneWidget, reason: c.label);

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

        for (final finder in <Finder>[
          _inOil(find.text('Oil change')),
          figureFinder,
          usageFinder,
        ]) {
          final paragraph = tester.renderObject<RenderParagraph>(finder);
          expect(paragraph.didExceedMaxLines, isFalse, reason: c.label);
        }

        await tester.tap(expandFinder);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${c.label} expanded');
        final expandedCard = _oilRect(tester);
        final collapseFinder = _inOil(find.byTooltip('Collapse details'));
        final collapseRect = tester.getRect(collapseFinder);
        expect(
          tester.getSize(collapseFinder),
          const Size(48, 48),
          reason: c.label,
        );
        expect(_inside(expandedCard, collapseRect), isTrue, reason: c.label);
        expect(collapseRect.overlaps(usageRect), isFalse, reason: c.label);
        final dueFinder = _inOil(find.textContaining('Due at'));
        expect(dueFinder, findsOneWidget, reason: c.label);
        final dueRect = tester.getRect(dueFinder);
        expect(_inside(expandedCard, dueRect), isTrue, reason: c.label);
        expect(dueRect.overlaps(collapseRect), isFalse, reason: c.label);
      }
    },
  );

  testWidgets(
    'tablet width scales the icon, divider, text and card proportionally',
    (tester) async {
      await _pumpHome(
        tester,
        data: _synthetic(odometer: 68420, oilMileage: 65000),
      );
      final phoneCard = _oilRect(tester);
      final phoneIcon = tester.getSize(_oilImage());
      final phoneDivider = tester.getRect(
        _inOil(find.byKey(const Key('oil-divider'))),
      );
      final phoneFigure = tester.widget<Text>(
        _inOil(find.text('1,580 miles left')),
      );

      await _pumpHome(
        tester,
        data: _synthetic(odometer: 68420, oilMileage: 65000),
        width: 800,
        height: 1400,
      );
      expect(tester.takeException(), isNull);
      final tabletCard = _oilRect(tester);
      final tabletIcon = tester.getSize(_oilImage());
      final tabletDivider = tester.getRect(
        _inOil(find.byKey(const Key('oil-divider'))),
      );
      final tabletFigure = tester.widget<Text>(
        _inOil(find.text('1,580 miles left')),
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
      expect(phoneIcon.width / phoneIcon.height, closeTo(250 / 339, 0.01));
      expect(tabletIcon.width / tabletIcon.height, closeTo(250 / 339, 0.01));
      expect(
        tabletCard.height / tabletCard.width,
        closeTo(phoneCard.height / phoneCard.width, 0.01),
      );
      expect(tabletCard.width, 768);
      expect(phoneCard.width, 398);
    },
  );

  testWidgets(
    'folded card keeps full width, compact height and neighbour gaps at 430dp',
    (tester) async {
      await _pumpHome(
        tester,
        data: _synthetic(odometer: 68420, oilMileage: 65000),
      );
      expect(tester.takeException(), isNull);
      final oil = _oilRect(tester);
      // 25.52sp figure number / 22.04sp unit: 398 x 147.6 at 430dp/scale 1.0.
      expect(oil.width, closeTo(398.0, 0.01));
      expect(oil.left, closeTo(16.0, 0.01));
      expect(oil.right, closeTo(414.0, 0.01));
      expect(oil.height, closeTo(147.6, 0.5));

      final odometerBackdrop = find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint &&
            widget.painter != null &&
            widget.painter.runtimeType.toString() == '_OdometerBackdropPainter',
      );
      expect(odometerBackdrop, findsOneWidget);
      final odometer = tester.getRect(odometerBackdrop);
      expect(oil.top - odometer.bottom, closeTo(20.0, 0.1));

      final insurance = _cardRectFromDescendant(
        tester,
        find.byTooltip('Expand details').last,
      );
      expect(oil.bottom - (oil.bottom), 0.0);
      expect(insurance.top - oil.bottom, closeTo(12.0, 0.1));
      expect(insurance.width, closeTo(398.0, 0.01));

      await tester.tap(_inOil(find.byTooltip('Expand details')));
      await tester.pumpAndSettle();
      final expanded = _oilRect(tester);
      expect(expanded.height - oil.height, closeTo(46.0, 0.6));
      expect(expanded.top, closeTo(oil.top, 0.01));
      final movedInsurance = _cardRectFromDescendant(
        tester,
        find.byTooltip('Expand details').last,
      );
      expect(movedInsurance.top - insurance.top, closeTo(46.0, 0.6));
    },
  );

  testWidgets(
    'surrounding cards, circles, Settings, dialogs and data flow stay unchanged',
    (tester) async {
      final store = _MemoryStore(
        _synthetic(odometer: 68420, oilMileage: 65000),
      );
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
      expect(find.text('68,420'), findsOneWidget);
      expect(find.text('Updated 09/05/2031'), findsOneWidget);

      final insuranceCard = find.byKey(const Key('insurance-card'));
      expect(insuranceCard, findsOneWidget);
      final insuranceContainer = tester.widget<Container>(insuranceCard);
      final insuranceDecoration =
          insuranceContainer.decoration! as BoxDecoration;
      expect(insuranceDecoration.borderRadius, BorderRadius.circular(20));
      expect(insuranceDecoration.border, isNull);
      expect(insuranceContainer.child, isA<ClipRRect>());
      expect(
        find.descendant(
          of: insuranceCard,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter != null &&
                widget.painter.runtimeType.toString() ==
                    '_InsuranceCardBackdropPainter',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: insuranceCard,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter != null &&
                widget.painter.runtimeType.toString() ==
                    '_InsuranceCardBorderPainter',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: insuranceCard,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Image &&
                widget.image is AssetImage &&
                (widget.image as AssetImage).assetName ==
                    'assets/insurance.png',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is RichText &&
              widget.text.toPlainText().startsWith('Insurance · '),
        ),
        findsOneWidget,
      );
      expect(find.text('2,420 of 6,000 miles'), findsOneWidget);
      await tester.tap(find.byTooltip('Expand details').last);
      await tester.pumpAndSettle();
      expect(find.text('Limit at 72,000 miles'), findsOneWidget);
      await tester.tap(find.byTooltip('Collapse details'));
      await tester.pumpAndSettle();
      expect(find.text('Limit at 72,000 miles'), findsNothing);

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
      await tester.tap(
        find.descendant(of: dialog, matching: find.text('Oil change')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Save oil change'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(store.saveCalls, 0);

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      final updateTile = find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Update reading'),
      );
      await tester.ensureVisible(updateTile);
      await tester.pumpAndSettle();
      await tester.tap(updateTile);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '69000');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(store.saveCalls, 1);
      expect(store.data.odometerMiles, 69000);
      expect(store.app.selectedCar!.odometerMiles, 69000);
      expect(find.text('69,000'), findsOneWidget);
      expect(_inOil(find.text('1,000 miles left')), findsOneWidget);
      expect(_inOil(find.text('4,000 of 5,000 miles')), findsOneWidget);

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      final dataTile = find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Your data'),
      );
      await tester.ensureVisible(dataTile);
      await tester.pumpAndSettle();
      await tester.tap(dataTile);
      await tester.pumpAndSettle();
      expect(find.text('Download backup'), findsOneWidget);
      expect(find.text('Restore from backup'), findsOneWidget);
      await tester.tap(find.text('Download backup'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('text, chevron and progress contrast meet the documented bounds', (
    tester,
  ) async {
    await _pumpHome(
      tester,
      data: _synthetic(odometer: 61550, oilMileage: 56000),
    );
    expect(tester.takeException(), isNull);
    // Conservative worst-case composited information surface documented in
    // lib/ui_oil_card.dart (luminance 0.895 vs old pale-peach 0.8355).
    const worstCaseBackground = Color(0xfffbf2e2);
    final titleColor = tester
        .widget<Text>(_inOil(find.text('Oil change')))
        .style!
        .color!;
    final figureColor = tester
        .widget<Text>(_inOil(find.text('550 over')))
        .style!
        .color!;
    final usageColor = tester
        .widget<Text>(_inOil(find.text('5,550 of 5,000 miles')))
        .style!
        .color!;
    final chevronColor = tester
        .widget<Icon>(_inOil(find.byIcon(Icons.expand_more)))
        .color!;
    expect(titleColor, figureColor);
    expect(chevronColor, titleColor);
    expect(_inOil(find.byIcon(Icons.water_drop)), findsNothing);
    expect(
      _contrastRatio(titleColor, worstCaseBackground),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(figureColor, worstCaseBackground),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(usageColor, worstCaseBackground),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(chevronColor, worstCaseBackground),
      greaterThanOrEqualTo(3.0),
    );

    await tester.tap(_inOil(find.byTooltip('Expand details')));
    await tester.pumpAndSettle();
    for (final finder in <Finder>[
      _inOil(find.text('Last change 17/04/2031')),
      _inOil(find.text('Due at 61,000 miles')),
    ]) {
      final color = tester.widget<Text>(finder).style!.color!;
      expect(
        _contrastRatio(color, worstCaseBackground),
        greaterThanOrEqualTo(4.5),
      );
    }

    final bar = tester.widget<LinearProgressIndicator>(_oilBar());
    expect(
      _contrastRatio(bar.backgroundColor!, const Color(0xffd95504)),
      greaterThanOrEqualTo(3.0),
    );
    expect(
      _contrastRatio(
        (bar.valueColor! as AlwaysStoppedAnimation<Color>).value,
        bar.backgroundColor!,
      ),
      greaterThanOrEqualTo(3.0),
    );

    // Inherited pill exception: the unchanged 12% tint keeps neither state at
    // 4.5:1, but the lighter new surface never reduces contrast versus the old
    // pale-peach surface.
    expect(
      _relativeLuminance(worstCaseBackground),
      greaterThanOrEqualTo(_relativeLuminance(const Color(0xfffde8d8))),
    );
    for (final entry in <(Color, Color)>[
      (const Color(0xffb54708), const Color(0xffb54708)),
      (const Color(0xffd92d20), const Color(0xffd92d20)),
    ]) {
      final fg = entry.$1;
      final tint = entry.$2.withValues(alpha: 0.12);
      final oldPillBg = _compositeOver(tint, const Color(0xfffde8d8));
      final newPillBg = _compositeOver(tint, worstCaseBackground);
      expect(
        _contrastRatio(fg, newPillBg),
        greaterThanOrEqualTo(_contrastRatio(fg, oldPillBg)),
      );
    }
  });

  test('oil card palette stays private and shared palette constants remain single-declared', () async {
    const constants = <String>[
      '_oilFill',
      '_oilDeep',
      '_oilEdge',
      '_insFill',
      '_insDeep',
      '_insEdge',
    ];
    const literals = <String>[
      '0xfffde8d8',
      '0xffc2410c',
      '0xfff2b99a',
      '0xffd9f2e3',
      '0xff1a7f4b',
      '0xffacdcbc',
    ];
    final files = Directory('lib')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    final declarations = <String, List<String>>{};
    final literalUsage = <String, List<String>>{};
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      final source = file.readAsStringSync();
      final lower = source.toLowerCase();
      for (final constant in constants) {
        if (RegExp('const\\s+Color\\s+$constant\\b').hasMatch(source)) {
          declarations.putIfAbsent(constant, () => <String>[]).add(name);
        }
      }
      for (final literal in literals) {
        if (lower.contains(literal)) {
          literalUsage.putIfAbsent(literal, () => <String>[]).add(name);
        }
      }
    }
    for (final constant in constants) {
      expect(declarations[constant], <String>['ui_shared.dart']);
    }
    for (final literal in literals) {
      expect(literalUsage[literal], <String>['ui_shared.dart']);
    }
    final oilSource = File('lib/ui_oil_card.dart')
        .readAsStringSync()
        .toLowerCase();
    for (final literal in literals) {
      expect(oilSource.contains(literal), isFalse, reason: literal);
    }
    final sharedSource = File('lib/ui_shared.dart').readAsStringSync();
    expect(sharedSource, contains('const Color _oilFill = Color(0xfffde8d8);'));
    expect(sharedSource, contains('const Color _oilDeep = Color(0xffc2410c);'));
    expect(sharedSource, contains('const Color _oilEdge = Color(0xfff2b99a);'));
  });
}
