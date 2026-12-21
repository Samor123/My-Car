import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _MemoryStore extends DataStore {
  _MemoryStore(CarData car) : data = AppData.single(car), super(Directory.systemTemp);

  AppData data;
  int saveCalls = 0;

  @override
  Future<AppData> load() async => AppData.fromLiveJson(data.toJson());

  @override
  Future<void> save(AppData next) async {
    data = AppData.fromLiveJson(next.toJson());
    saveCalls++;
  }
}

// Synthetic maximum-length plate (7 canonical characters, 8 with the space).
const String _longPlate = 'AB CDEFG';

CarData _synthetic({
  int odometer = 43210,
  String? updated = '2026-05-09',
  String plate = 'AB 34CD',
}) =>
    CarData.fromJson(<String, dynamic>{
      'plate': plate,
      'odometerMiles': odometer,
      'odometerUpdated': updated,
      'oil': <String, dynamic>{
        'lastChangeDate': '2026-03-11',
        'mileageAtChange': (odometer - 4210).clamp(0, maxMiles),
      },
      'insurance': <String, dynamic>{
        'allowanceMiles': 6400,
        'periodStartMileage': (odometer - 5210).clamp(0, maxMiles),
        'periodStart': '2026-01-10',
        'periodEnd': '2027-01-10',
      },
      'renewals': <String, dynamic>{
        'mot': '2027-04-01',
        'permit': '2027-06-01',
      },
    });

Finder _odometerCard() => find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter != null &&
          widget.painter.runtimeType.toString() ==
              '_OdometerBackdropPainter',
    );

Finder _renewalRing() => find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter != null &&
          widget.painter.runtimeType.toString() == '_RingPainter',
    );

Finder _odometerImage() => find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          widget.image is AssetImage &&
          (widget.image as AssetImage).assetName == 'assets/odometer.png',
    );

Future<void> _pumpHome(
  WidgetTester tester,
  DataStore store, {
  double width = 430,
  double height = 1000,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      home: HomeScreen(key: UniqueKey(), store: store),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('card renders heading, formatted reading, miles, date and plate from data',
      (tester) async {
    await _pumpHome(
      tester,
      _MemoryStore(_synthetic(odometer: 43210, updated: '2026-05-09', plate: 'AB 34CD')),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Odometer'), findsOneWidget);
    expect(find.text('43,210'), findsOneWidget);
    expect(find.text('miles'), findsOneWidget);
    expect(find.text('Updated 09/05/2026'), findsOneWidget);
    expect(find.text('AB 34CD'), findsOneWidget);
    expect(_odometerCard(), findsOneWidget);

    await _pumpHome(
      tester,
      _MemoryStore(_synthetic(odometer: 7654, updated: '2027-01-02', plate: 'TR 56EF')),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Odometer'), findsOneWidget);
    expect(find.text('7,654'), findsOneWidget);
    expect(find.text('43,210'), findsNothing);
    expect(find.text('miles'), findsOneWidget);
    expect(find.text('Updated 02/01/2027'), findsOneWidget);
    expect(find.text('Updated 09/05/2026'), findsNothing);
    expect(find.text('TR 56EF'), findsOneWidget);
    expect(find.text('AB 34CD'), findsNothing);
  });

  testWidgets('empty figures show 0, miles and Updated — with the car plate',
      (tester) async {
    await _pumpHome(
      tester,
      _MemoryStore(_synthetic(odometer: 0, updated: null, plate: 'TST 101')),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Odometer'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('miles'), findsOneWidget);
    expect(find.text('Updated —'), findsOneWidget);
    expect(find.text('TST 101'), findsOneWidget);
    expect(_odometerCard(), findsOneWidget);
  });

  testWidgets('changing the plate never shifts card, heading or neighbours',
      (tester) async {
    final card = _odometerCard();
    final bars = find.byType(LinearProgressIndicator);

    await _pumpHome(tester, _MemoryStore(_synthetic(plate: 'AB 34CD')));
    final firstCard = tester.getRect(card);
    final firstHeading = tester.getTopLeft(find.text('Odometer'));
    final firstOil = tester.getTopLeft(find.text('Oil change'));
    expect(bars, findsNWidgets(2));
    final firstOilBar = tester.getTopLeft(bars.first);
    final firstInsBar = tester.getTopLeft(bars.last);
    final rings = _renewalRing();
    expect(rings, findsNWidgets(2));
    final firstRing = tester.getTopLeft(rings.first);
    expect(find.text('AB 34CD'), findsOneWidget);

    await _pumpHome(tester, _MemoryStore(_synthetic(plate: 'ZZ 99XY')));
    expect(find.text('ZZ 99XY'), findsOneWidget);
    expect(tester.getRect(card), firstCard);
    expect(tester.getTopLeft(find.text('Odometer')), firstHeading);
    expect(tester.getTopLeft(find.text('Oil change')), firstOil);
    expect(tester.getTopLeft(bars.first), firstOilBar);
    expect(tester.getTopLeft(bars.last), firstInsBar);
    expect(tester.getTopLeft(_renewalRing().first), firstRing);

    final plateRect = tester.getRect(find.text('ZZ 99XY'));
    final headingRect = tester.getRect(find.text('Odometer'));
    final numberRect = tester.getRect(find.text('43,210'));
    final milesRect = tester.getRect(find.text('miles'));
    expect(plateRect.left, greaterThanOrEqualTo(firstCard.left));
    expect(plateRect.right, lessThanOrEqualTo(firstCard.right));
    expect(plateRect.top, greaterThanOrEqualTo(firstCard.top));
    expect(plateRect.bottom, lessThanOrEqualTo(firstCard.bottom));
    expect(plateRect.overlaps(headingRect), isFalse);
    expect(plateRect.overlaps(numberRect), isFalse);
    expect(plateRect.overlaps(milesRect), isFalse);
  });

  testWidgets(
    'plate card is 15% wider at the same height with a larger bold number',
    (tester) async {
      Finder plateCard() => find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration! as BoxDecoration).gradient is LinearGradient &&
            ((widget.decoration! as BoxDecoration).gradient! as LinearGradient)
                .colors
                .contains(const Color(0xffffdc45)),
      );
      double widenedWidth(double cardWidth) {
        final hPad = (cardWidth * 0.045).clamp(12.0, 20.0);
        final baseGauge = (cardWidth * 0.28).clamp(66.0, 220.0);
        final gaugeGap = (cardWidth * 0.032).clamp(10.0, 18.0);
        final infoGap = (cardWidth * 0.036).clamp(11.0, 20.0);
        final reference = math.max(
          0.0,
          cardWidth - hPad * 2 - baseGauge - gaugeGap - 7.0 - infoGap,
        );
        return (reference * 0.48).clamp(0.0, 174.0) * 1.15;
      }

      double plateHeight(double cardWidth) =>
          ((cardWidth * 0.088).clamp(24.0, 46.0)).clamp(24.0, 44.0);

      for (final width in <double>[430, 280, 800]) {
        await _pumpHome(
          tester,
          _MemoryStore(_synthetic(plate: 'AB 34CD')),
          width: width,
          height: width == 800 ? 1200 : 1000,
        );
        expect(tester.takeException(), isNull);
        final cardWidth = tester.getSize(_odometerCard()).width;
        final height = plateHeight(cardWidth);
        final rect = tester.getRect(plateCard());
        expect(
          rect.width,
          closeTo(widenedWidth(cardWidth), 0.01),
          reason: '$width',
        );
        expect(rect.height, closeTo(height, 0.01), reason: '$width');
        final text = tester.widget<Text>(find.text('AB 34CD'));
        expect(
          text.style!.fontSize,
          closeTo(height * 0.62, 1e-6),
          reason: '$width',
        );
        expect(text.style!.fontWeight, FontWeight.w900, reason: '$width');
      }
    },
  );

  testWidgets('long values render without overflow at narrow, scaled and tablet widths',
      (tester) async {
    expect(_longPlate.runes.length, 8);
    final maxData = _synthetic(
      odometer: maxMiles,
      updated: '2026-12-31',
      plate: _longPlate,
    );
    const cases = <({String label, double width, double height, double scale})>[
      (label: '320dp @1.5', width: 320, height: 1600, scale: 1.5),
      (label: '320dp @2.0', width: 320, height: 1800, scale: 2.0),
      (label: '280dp @1.0', width: 280, height: 1600, scale: 1.0),
      (label: '800dp @1.0', width: 800, height: 1200, scale: 1.0),
    ];
    for (final c in cases) {
      await _pumpHome(
        tester,
        _MemoryStore(maxData),
        width: c.width,
        height: c.height,
        textScale: c.scale,
      );
      expect(tester.takeException(), isNull, reason: c.label);
      expect(find.text('Odometer'), findsOneWidget, reason: c.label);
      expect(find.text('9,999,999'), findsOneWidget, reason: c.label);
      expect(find.text('miles'), findsOneWidget, reason: c.label);
      expect(find.text(_longPlate), findsOneWidget, reason: c.label);
      expect(find.text('Updated 31/12/2026'), findsOneWidget, reason: c.label);

      final card = tester.getRect(_odometerCard());
      expect(card.left, greaterThanOrEqualTo(16), reason: c.label);
      expect(card.right, lessThanOrEqualTo(c.width - 16), reason: c.label);

      final plateFinder = find.text(_longPlate);
      final paragraph = tester.renderObject<RenderParagraph>(plateFinder);
      expect(paragraph.didExceedMaxLines, isFalse, reason: c.label);
      final plateRect = tester.getRect(plateFinder);
      final headingRect = tester.getRect(find.text('Odometer'));
      final numberRect = tester.getRect(find.text('9,999,999'));
      final milesRect = tester.getRect(find.text('miles'));
      expect(card.contains(plateRect.topLeft), isTrue, reason: c.label);
      expect(
        card.contains(plateRect.bottomRight - const Offset(0.01, 0.01)),
        isTrue,
        reason: c.label,
      );
      expect(plateRect.overlaps(headingRect), isFalse, reason: c.label);
      expect(plateRect.overlaps(numberRect), isFalse, reason: c.label);
      expect(plateRect.overlaps(milesRect), isFalse, reason: c.label);
      expect(numberRect.overlaps(headingRect), isFalse, reason: c.label);
      expect(plateRect.width, greaterThan(0), reason: c.label);
      expect(plateRect.height, greaterThan(0), reason: c.label);
    }
  });

  testWidgets('tablet card scales proportionally instead of stretching flat',
      (tester) async {
    await _pumpHome(tester, _MemoryStore(_synthetic()));
    final phoneCard = tester.getRect(_odometerCard());
    final phoneIcon = tester.getSize(_odometerImage());

    await _pumpHome(tester, _MemoryStore(_synthetic()), width: 800, height: 1200);
    final tabletCard = tester.getRect(_odometerCard());
    final tabletIcon = tester.getSize(_odometerImage());

    expect(tabletCard.height, greaterThan(phoneCard.height * 1.3));
    expect(tabletIcon.width, greaterThan(phoneIcon.width * 1.5));
    expect(phoneCard.height / phoneCard.width, greaterThanOrEqualTo(0.3));
    expect(tabletCard.height / tabletCard.width, greaterThanOrEqualTo(0.3));
  });

  testWidgets('odometer icon uses the declared transparent PNG with BoxFit.contain and no tint',
      (tester) async {
    await _pumpHome(tester, _MemoryStore(_synthetic()));
    expect(tester.takeException(), isNull);
    expect(_odometerImage(), findsOneWidget);
    final image = tester.widget<Image>(_odometerImage());
    expect(image.image, isA<AssetImage>());
    expect((image.image as AssetImage).assetName, 'assets/odometer.png');
    expect(image.fit, BoxFit.contain);
    expect(image.color, isNull);
    expect(image.colorBlendMode, isNull);
    expect(image.opacity, isNull);
    expect(image.excludeFromSemantics, isTrue);

    final iconSize = tester.getSize(_odometerImage());
    expect(iconSize.width, closeTo(iconSize.height, 0.01));
    expect(
      find.ancestor(of: _odometerImage(), matching: find.byType(Opacity)),
      findsNothing,
    );
    expect(
      find.ancestor(of: _odometerImage(), matching: find.byType(ColorFiltered)),
      findsNothing,
    );
    expect(
      find.ancestor(of: _odometerImage(), matching: find.byType(ShaderMask)),
      findsNothing,
    );

    // Decorative only: no tap target or placeholder semantics.
    await tester.tap(_odometerImage());
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Odometer'), findsOneWidget);
  });

  testWidgets('surrounding cards, circles, settings and update flow stay unchanged',
      (tester) async {
    final store = _MemoryStore(_synthetic());
    await _pumpHome(tester, store);
    expect(find.text('Oil change'), findsOneWidget);
    expect(find.text('MOT Renewal'), findsOneWidget);
    expect(find.text('Permit Renewal'), findsOneWidget);
    expect(find.byTooltip('Expand details'), findsNWidgets(2));
    expect(_renewalRing(), findsNWidgets(2));

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final dialog = find.byType(Dialog);
    for (final title in <String>[
      'Number plate',
      'Update reading',
      'Oil change',
      'Insurance allowance',
      'Renewal dates',
      'Your data',
    ]) {
      final tile = find.descendant(of: dialog, matching: find.text(title));
      expect(tile, findsOneWidget);
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
    }
    final updateReading = find.descendant(of: dialog, matching: find.text('Update reading'));
    await tester.ensureVisible(updateReading);
    await tester.pumpAndSettle();
    await tester.tap(updateReading);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '50000');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(store.saveCalls, 1);
    expect(store.data.selectedCar!.odometerMiles, 50000);
    expect(find.text('50,000'), findsOneWidget);
    expect(find.text('Updated ${fmtDate(DateTime.now())}'), findsOneWidget);
  });
}
