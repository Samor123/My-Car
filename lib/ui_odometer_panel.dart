part of 'home_screen.dart';

// Secondary odometer text uses 96% white (above the 90% floor). Over the
// lightest text-area background — base #1b63d8 plus the brightest flowing
// overlays, compositing to #206ce0 — it keeps 4.65:1 contrast, and pure
// white keeps 4.90:1 (WCAG AA requires 4.5:1 for normal-sized text).
const Color _odometerSecondary = Color(0xf5ffffff);
// Gold brand name close to the logo colour; contrast is >= 4.5:1 on the
// measured brand-area backdrop (and >= 3.7:1 even on the conservative #206ce0
// card highlight), reinforced by a dark halo shadow.
const Color _odometerBrandText = Color(0xffffde7a);
const List<Shadow> _odometerBrandShadow = [
  Shadow(color: Color(0xcc0a1f44), blurRadius: 4, offset: Offset(0, 1)),
  Shadow(color: Color(0x800a1f44), blurRadius: 1.2, offset: Offset(0, 0.5)),
];

const List<Shadow> _odometerNumberShadow = [
  Shadow(color: Color(0x73000a1f), blurRadius: 10, offset: Offset(0, 3)),
];
const List<Shadow> _odometerSoftShadow = [
  Shadow(color: Color(0x4d000a1f), blurRadius: 6, offset: Offset(0, 1)),
];

// Home-card registration plate: 15% wider than the original slot and a
// slightly larger bold number, both anchored to the unchanged plate height.
const double _odometerPlateWidthBoost = 1.15;
const double _odometerPlateFontRatio = 0.62;

Widget _odometerPanel(
  CarData data,
  DateTime today, {
  bool canSwitchPlate = false,
  VoidCallback? onPlateTap,
}) {
  return LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 360.0;
      final textScaler = MediaQuery.textScalerOf(context);
      // Instrument housing is 24% smaller than the reference-derived baseline.
      final baseGauge = (width * 0.28).clamp(66.0, 220.0);
      final gaugeSize = baseGauge * 0.76;
      // Numerals scale down 10% of the baseline; the registration plate keeps
      // its original box and character size.
      final baseNumberFont = (width * 0.088).clamp(24.0, 46.0);
      final numberFont = baseNumberFont * 0.9;
      final headingFont = numberFont * 0.46;
      final milesFont = numberFont * 0.52;
      final updateFont = ((width * 0.033).clamp(12.0, 15.0)) * 0.9;
      final plateHeight = baseNumberFont.clamp(24.0, 44.0);
      final hPad = (width * 0.045).clamp(12.0, 20.0);
      final vPad = (width * 0.04).clamp(10.0, 20.0);
      const dividerWidth = 7.0;
      // Tight gaps keep the gauge, divider and text column far left while the
      // gauge stays centered between the card edge and the divider line.
      final tightGap = (width * 0.012).clamp(4.0, 7.0);
      final leftInset = tightGap + dividerWidth / 2;
      final gaugeGap = tightGap;
      final infoGap = tightGap;
      // Preserve the registration plate's original dimensions regardless of
      // the optical shifts applied to its neighbours.
      final referenceGaugeGap = (width * 0.032).clamp(10.0, 18.0);
      final referenceInfoGap = (width * 0.036).clamp(11.0, 20.0);
      final plateReferenceWidth = math.max(
        0.0,
        width -
            hPad * 2 -
            baseGauge -
            referenceGaugeGap -
            dividerWidth -
            referenceInfoGap,
      );
      final plateWidth =
          (plateReferenceWidth * 0.48).clamp(0.0, 174.0) *
          _odometerPlateWidthBoost;
      // Fine optical adjustments: plate up/right.
      final plateLift = (width * 0.020).clamp(5.0, 9.0);
      final plateRightShift = (width * 0.012).clamp(3.0, 6.0);
      final stripHeight = math.max(
        (width * 0.105).clamp(34.0, 50.0),
        textScaler.scale(updateFont) * 2.0 + 8,
      );
      const radius = 24.0;
      final topInset = gaugeSize * 0.07;
      // The info column always fills the gauge height, so adding or clearing
      // the brand never changes the card height or shifts its neighbours.
      final infoHeight = math.max(0.0, gaugeSize - topInset);
      final brandGap = (plateHeight * 0.06).clamp(0.8, 2.4);
      final brandTop = plateHeight - plateLift + brandGap;
      // The larger logo may use a little of the card's bottom padding while
      // staying clear of the update strip.
      final brandBottomAllowance = math.max(0.0, vPad * 0.8 - 1.5);
      final brandAreaHeight = math.max(
        0.0,
        infoHeight - brandTop + brandBottomAllowance,
      );
      final baseBrandLogo = (width * 0.09).clamp(20.0, 72.0);
      final baseBrandFont = (width * 0.032).clamp(8.0, 18.0);
      final baseBrandLineHeight = baseBrandFont * 1.15;
      final baseBrandLogoGap = (baseBrandLogo * 0.05).clamp(0.6, 2.4);
      final baseBrandArea = math.max(0.0, infoHeight - brandTop);
      final baseVisibleLogo = math.max(
        0.0,
        math.min(
          baseBrandLogo,
          baseBrandArea - baseBrandLineHeight - baseBrandLogoGap,
        ),
      );
      // Logo 15% larger again over the previous version (two 15% steps);
      // the name keeps its reduced size.
      const brandLogoScale = 1.15 * 1.15;
      final brandFont = baseBrandFont * 0.9;
      final brandLineHeight = brandFont * 1.15;
      final brandLogoGap = (baseVisibleLogo * brandLogoScale * 0.05).clamp(
        0.6,
        2.4,
      );
      final brandLogoSize = math.max(
        0.0,
        math.min(
          baseVisibleLogo * brandLogoScale,
          brandAreaHeight - brandLineHeight - brandLogoGap,
        ),
      );
      final numberGap = (numberFont * 0.1).clamp(2.0, 6.0);
      final numberLineHeight = math.max(
        0.0,
        math.min(numberFont * 1.05, infoHeight - plateHeight - numberGap),
      );
      final plateVisualLeft = width - hPad - plateWidth + plateRightShift;
      final plateVisualTop = vPad + topInset - plateLift;
      final hitWidth = math.min(width, math.max(48.0, plateWidth));
      const hitHeight = 48.0;
      final hitLeft = (plateVisualLeft + (plateWidth - hitWidth) / 2)
          .clamp(0.0, math.max(0.0, width - hitWidth))
          .toDouble();
      final hitTop = math.max(
        0.0,
        plateVisualTop + (plateHeight - hitHeight) / 2,
      );
      final updateText = data.odometerUpdated == null
          ? 'Updated —'
          : 'Updated ${fmtDate(data.odometerUpdated!)}';

      return Container(
        decoration: BoxDecoration(
          color: const Color(0xff0a1f44),
          borderRadius: BorderRadius.circular(radius),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33175cd3),
              blurRadius: 20,
              spreadRadius: 0.5,
              offset: Offset(0, 10),
            ),
            BoxShadow(color: Color(0x45000000), blurRadius: 10, offset: Offset(0, 4)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Stack(
            children: [
              const Positioned.fill(
                child: CustomPaint(painter: _OdometerBackdropPainter()),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(leftInset, vPad, hPad, vPad * 0.8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _odometerGauge(gaugeSize),
                        SizedBox(width: gaugeGap),
                        Padding(
                          padding: EdgeInsets.only(top: topInset),
                          child: _odometerDivider(gaugeSize * 0.86),
                        ),
                        SizedBox(width: infoGap),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(top: topInset),
                            child: SizedBox(
                              height: infoHeight,
                              child: _odometerInfo(
                                data: data,
                                headingFont: headingFont,
                                numberFont: numberFont,
                                milesFont: milesFont,
                                plateWidth: plateWidth,
                                plateHeight: plateHeight,
                                plateLift: plateLift,
                                plateRightShift: plateRightShift,
                                showPlateChevron: canSwitchPlate,
                                infoHeight: infoHeight,
                                numberGap: numberGap,
                                numberLineHeight: numberLineHeight,
                                brandTop: brandTop,
                                brandAreaHeight: brandAreaHeight,
                                brandLogoSize: brandLogoSize,
                                brandFont: brandFont,
                                brandLineHeight: brandLineHeight,
                                brandLogoGap: brandLogoGap,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _odometerUpdateStrip(
                    text: updateText,
                    height: stripHeight,
                    fontSize: updateFont,
                    horizontalPadding: hPad,
                  ),
                ],
              ),
              if (canSwitchPlate && onPlateTap != null)
                Positioned(
                  left: hitLeft,
                  top: hitTop,
                  width: hitWidth,
                  height: hitHeight,
                  child: Semantics(
                    key: const Key('odometer-plate-switch'),
                    container: true,
                    button: true,
                    label: 'Current plate ${data.plate}. Tap to choose another car',
                    onTap: onPlateTap,
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onPlateTap,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

Widget _odometerInfo({
  required CarData data,
  required double headingFont,
  required double numberFont,
  required double milesFont,
  required double plateWidth,
  required double plateHeight,
  required double plateLift,
  required double plateRightShift,
  required bool showPlateChevron,
  required double infoHeight,
  required double numberGap,
  required double numberLineHeight,
  required double brandTop,
  required double brandAreaHeight,
  required double brandLogoSize,
  required double brandFont,
  required double brandLineHeight,
  required double brandLogoGap,
}) {
  final plate = data.plate;
  final brand = data.brand;
  return Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: plateHeight,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Odometer',
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: headingFont,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                      height: 1.15,
                      shadows: _odometerSoftShadow,
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(height: numberGap),
            SizedBox(
              height: numberLineHeight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      formatThousands(data.odometerMiles),
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: numberFont,
                        fontWeight: FontWeight.w800,
                        height: 1.05,
                        letterSpacing: -0.4,
                        shadows: _odometerNumberShadow,
                      ),
                    ),
                    SizedBox(width: (numberFont * 0.2).clamp(5.0, 10.0)),
                    Text(
                      'miles',
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        color: _odometerSecondary,
                        fontSize: milesFont,
                        fontWeight: FontWeight.w500,
                        height: 1.1,
                        shadows: _odometerSoftShadow,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      // Fixed right slot keeps the card height and heading position identical
      // whether the plate and brand are set, cleared or carry long values.
      SizedBox(
        width: plateWidth,
        height: infoHeight,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: plateHeight,
              child: Transform.translate(
                offset: Offset(plateRightShift, -plateLift),
                child: ExcludeSemantics(
                  excluding: showPlateChevron,
                  child: _odometerPlate(
                    plate,
                    plateHeight,
                    showChevron: showPlateChevron,
                    fontRatio: _odometerPlateFontRatio,
                  ),
                ),
              ),
            ),
            if (brand != null &&
                brandAreaHeight > 0 &&
                brandLogoSize > 0 &&
                brandLineHeight > 0)
              Positioned(
                // Same horizontal shift as the plate so both centres sit on
                // one vertical axis.
                left: plateRightShift,
                right: -plateRightShift,
                top: brandTop,
                height: brandAreaHeight,
                child: _odometerBrand(
                  brand: brand,
                  logoSize: brandLogoSize,
                  fontSize: brandFont,
                  lineHeight: brandLineHeight,
                  logoGap: brandLogoGap,
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

Widget _odometerBrand({
  required CarBrand brand,
  required double logoSize,
  required double fontSize,
  required double lineHeight,
  required double logoGap,
}) {
  return Column(
    mainAxisAlignment: MainAxisAlignment.center,
    mainAxisSize: MainAxisSize.max,
    children: [
      SizedBox(
        width: logoSize,
        height: logoSize,
        child: Image(
          image: AssetImage(brand.assetPath),
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          excludeFromSemantics: true,
        ),
      ),
      SizedBox(height: logoGap),
      SizedBox(
        height: lineHeight,
        width: double.infinity,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: Text(
            brand.name,
            maxLines: 1,
            softWrap: false,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _odometerBrandText,
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.25,
              height: 1.15,
              shadows: _odometerBrandShadow,
            ),
          ),
        ),
      ),
    ],
  );
}

Widget _odometerPlate(
  String plate,
  double height, {
  bool showChevron = false,
  double fontRatio = 0.56,
}) {
  final border = math.max(1.4, height * 0.05);
  final pad = height * 0.125;
  final innerHeight = math.max(0.0, height - pad * 2 - border * 2);
  final font = height * fontRatio;
  final radius = height * 0.2;
  return Directionality(
    textDirection: TextDirection.ltr,
    child: Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: const Color(0xff15171a), width: border),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xfffff590),
            Color(0xffffdc45),
            Color(0xfff7c800),
            Color(0xffdfae00),
          ],
          stops: [0.0, 0.42, 0.82, 1.0],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0x99000000),
            blurRadius: height * 0.24,
            offset: Offset(0, height * 0.11),
          ),
          const BoxShadow(
            color: Color(0x40ffffff),
            blurRadius: 1.5,
            offset: Offset(0, -1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(math.max(0.0, radius - border)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: EdgeInsets.all(pad),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final flagWidth = math.min(
                    innerHeight * 1.45,
                    constraints.maxWidth * 0.38,
                  );
                  return Row(
                    children: [
                      SizedBox(
                        width: flagWidth,
                        height: innerHeight,
                        child: const CustomPaint(painter: _UnionJackPainter()),
                      ),
                      SizedBox(width: height * 0.1),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.center,
                          child: Text(
                            plate,
                            maxLines: 1,
                            softWrap: false,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              color: const Color(0xff0b0c0e),
                              fontSize: font,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.2,
                              height: 1.0,
                            ),
                          ),
                        ),
                      ),
                      if (showChevron) ...[
                        SizedBox(width: height * 0.06),
                        ExcludeSemantics(
                          child: Icon(
                            Icons.expand_more_rounded,
                            size: innerHeight * 0.56,
                            color: const Color(0xff0b0c0e),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
            // Enamel gloss: a restrained highlight across the top.
            const Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x38ffffff), Color(0x00ffffff)],
                      stops: [0.0, 0.46],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _UnionJackPainter extends CustomPainter {
  const _UnionJackPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(h * 0.18)),
    );
    canvas.drawRect(rect, Paint()..color = const Color(0xff012169));

    final white = Paint()
      ..color = Colors.white
      ..strokeWidth = h * 0.2
      ..style = PaintingStyle.stroke;
    final red = Paint()
      ..color = const Color(0xffc8102e)
      ..strokeWidth = h / 15
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(0, 0), Offset(w, h), white);
    canvas.drawLine(Offset(w, 0), Offset(0, h), white);
    canvas.drawLine(Offset(0, 0), Offset(w, h), red);
    canvas.drawLine(Offset(w, 0), Offset(0, h), red);

    final center = Offset(w / 2, h / 2);
    final whiteCross = Paint()..color = Colors.white;
    final redCross = Paint()..color = const Color(0xffc8102e);
    canvas.drawRect(
      Rect.fromCenter(center: center, width: h / 3, height: h),
      whiteCross,
    );
    canvas.drawRect(
      Rect.fromCenter(center: center, width: w, height: h / 3),
      whiteCross,
    );
    canvas.drawRect(
      Rect.fromCenter(center: center, width: h / 5, height: h),
      redCross,
    );
    canvas.drawRect(
      Rect.fromCenter(center: center, width: w, height: h / 5),
      redCross,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _UnionJackPainter oldDelegate) => false;
}

Widget _odometerGauge(double size) {
  return SizedBox.square(
    dimension: size,
    child: Stack(
      fit: StackFit.expand,
      children: [
        // Outer brushed-metal bezel with blue illumination and drop shadow.
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const SweepGradient(
              colors: [
                Color(0xfff8fbff),
                Color(0xff9fabbe),
                Color(0xffeef3fa),
                Color(0xff67758b),
                Color(0xffdde6f2),
                Color(0xff7c8a9f),
                Color(0xfff8fbff),
              ],
              stops: [0.0, 0.12, 0.28, 0.46, 0.62, 0.82, 1.0],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0x8c1a6dff),
                blurRadius: size * 0.2,
                spreadRadius: size * 0.015,
              ),
              BoxShadow(
                color: const Color(0x80000614),
                blurRadius: size * 0.12,
                offset: Offset(0, size * 0.035),
              ),
            ],
          ),
        ),
        // Secondary chrome ring.
        Padding(
          padding: EdgeInsets.all(size * 0.045),
          child: const DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xfff4f8fd),
                  Color(0xff8f9cb0),
                  Color(0xffdbe5f1),
                  Color(0xff596579),
                ],
              ),
            ),
          ),
        ),
        // Dark navy inner disc behind the transparent PNG corners.
        Padding(
          padding: EdgeInsets.all(size * 0.085),
          child: const DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  Color(0xff15356b),
                  Color(0xff081a3a),
                  Color(0xff030b1c),
                ],
                stops: [0.0, 0.62, 1.0],
              ),
            ),
          ),
        ),
        // Untouched transparent odometer icon, centered and undistorted.
        Padding(
          padding: EdgeInsets.all(size * 0.095),
          child: Image(
            image: const AssetImage('assets/odometer.png'),
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            excludeFromSemantics: true,
          ),
        ),
        const IgnorePointer(
          child: CustomPaint(painter: _GaugeHighlightPainter()),
        ),
      ],
    ),
  );
}

class _GaugeHighlightPainter extends CustomPainter {
  const _GaugeHighlightPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stroke = s * 0.022;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: s / 2 - stroke * 0.72,
    );
    final highlight = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xd9ffffff), Color(0x00ffffff)],
      ).createShader(rect);
    canvas.drawArc(rect, -2.65, 1.15, false, highlight);
    final cyan = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 0.75
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x554fe0ff);
    canvas.drawArc(rect, 0.5, 1.2, false, cyan);
  }

  @override
  bool shouldRepaint(covariant _GaugeHighlightPainter oldDelegate) => false;
}

Widget _odometerDivider(double height) {
  return SizedBox(
    width: 7,
    height: height,
    child: Stack(
      alignment: Alignment.center,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0x00000000), Color(0x333fa9ff), Color(0x00000000)],
            ),
          ),
          child: SizedBox.expand(),
        ),
        Container(
          width: 1.5,
          height: height,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x00ffffff),
                Color(0x99e6f4ff),
                Color(0x4dffffff),
                Color(0x00ffffff),
              ],
              stops: [0.0, 0.25, 0.75, 1.0],
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _odometerUpdateStrip({
  required String text,
  required double height,
  required double fontSize,
  required double horizontalPadding,
}) {
  final iconSize = math.min(height * 0.44, fontSize * 2.0);
  return Container(
    height: height,
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xd90a1c3c), Color(0xc706122a)],
      ),
      border: Border(top: BorderSide(color: Color(0x3dffffff), width: 1)),
    ),
    padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
    child: Row(
      children: [
        Icon(Icons.calendar_today_rounded, color: Colors.white, size: iconSize),
        SizedBox(width: (fontSize * 0.7).clamp(7.0, 12.0)),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                text,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  color: _odometerSecondary,
                  fontSize: fontSize,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.2,
                  shadows: _odometerSoftShadow,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _OdometerBackdropPainter extends CustomPainter {
  const _OdometerBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;

    // Deep royal blue glass base, rising to #1b63d8 on the lit right edge.
    // Under the brightest flow overlays the text area never exceeds #206ce0.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            Color(0xff04112b),
            Color(0xff0a2354),
            Color(0xff1247ab),
            Color(0xff1b63d8),
          ],
          stops: [0.0, 0.33, 0.66, 1.0],
        ).createShader(rect),
    );

    // Large flowing band sweeping from lower-left to upper-right.
    final flow = Path()
      ..moveTo(-w * 0.08, h * 1.08)
      ..cubicTo(w * 0.18, h * 0.78, w * 0.33, h * 0.28, w * 0.66, -h * 0.12)
      ..lineTo(w * 0.86, -h * 0.12)
      ..cubicTo(w * 0.52, h * 0.24, w * 0.4, h * 0.72, w * 0.12, h * 1.1)
      ..close();
    canvas.drawPath(
      flow,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [Color(0x000f3d8f), Color(0x302f7bf0), Color(0x000f3d8f)],
          stops: [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    // Narrower ribbon layered above it for glass depth.
    final ribbon = Path()
      ..moveTo(w * 0.24, h * 1.08)
      ..cubicTo(w * 0.44, h * 0.66, w * 0.58, h * 0.34, w * 0.98, -h * 0.06)
      ..lineTo(w * 1.05, h * 0.12)
      ..cubicTo(w * 0.7, h * 0.42, w * 0.58, h * 0.78, w * 0.42, h * 1.08)
      ..close();
    canvas.drawPath(
      ribbon,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [Color(0x001a5fc9), Color(0x172f9bff), Color(0x001a5fc9)],
        ).createShader(rect),
    );

    // Restrained blue illumination behind the instrument housing; it fades
    // out before the text column so it never lifts the text background.
    final glowCenter = Offset(w * 0.17, h * 0.4);
    final glowRadius = math.max(h * 0.46, w * 0.16);
    canvas.drawCircle(
      glowCenter,
      glowRadius,
      Paint()
        ..shader = RadialGradient(
          colors: const [Color(0x70358dff), Color(0x26175cd3), Color(0x00175cd3)],
          stops: const [0.0, 0.52, 0.86],
        ).createShader(Rect.fromCircle(center: glowCenter, radius: glowRadius)),
    );

    // Lower-left navy shade for depth.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.95, 0.95),
          radius: 0.9,
          colors: [Color(0x73020a1c), Color(0x00020a1c)],
        ).createShader(rect),
    );

    // Luminous sweep above the bottom strip, kept below the text lines.
    final lowerWave = Path()
      ..moveTo(w * 0.3, h * 0.82)
      ..cubicTo(w * 0.52, h * 0.74, w * 0.74, h * 0.68, w * 1.02, h * 0.6)
      ..lineTo(w * 1.02, h * 0.84)
      ..close();
    canvas.drawPath(
      lowerWave,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [Color(0x001f7be8), Color(0x334fa8ff), Color(0x334fd8ff)],
          stops: [0.0, 0.6, 1.0],
        ).createShader(rect),
    );

    // Glass sheen confined to the instrument side.
    final sheen = Path()
      ..moveTo(-w * 0.05, h * 0.02)
      ..lineTo(w * 0.3, 0)
      ..lineTo(w * 0.12, h * 0.72)
      ..lineTo(-w * 0.05, h * 0.72)
      ..close();
    canvas.drawPath(
      sheen,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x30ffffff), Color(0x00ffffff)],
        ).createShader(rect),
    );

    // Top-right corner reflection behind the registration plate, fading
    // before the mileage line.
    final cornerRadius = math.max(h * 0.34, w * 0.1);
    canvas.drawCircle(
      Offset(w, 0),
      cornerRadius,
      Paint()
        ..shader = RadialGradient(
          colors: const [Color(0x30ffffff), Color(0x00ffffff)],
          stops: const [0.0, 0.85],
        ).createShader(
          Rect.fromCircle(center: Offset(w, 0), radius: cornerRadius),
        ),
    );

    // Restrained cyan rim light along the right edge outside the text inset.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0x0000d4ff), Color(0x004fd8ff), Color(0x264fd8ff)],
          stops: [0.0, 0.94, 1.0],
        ).createShader(rect),
    );

    // Thin glassy top highlight below the upper perimeter.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, math.max(6.0, h * 0.055)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x2bbfe9ff), Color(0x00bfe9ff)],
        ).createShader(Rect.fromLTWH(0, 0, w, math.max(6.0, h * 0.055))),
    );

    // Thin illuminated perimeter.
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(0.6), const Radius.circular(23.4)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x80c9ecff), Color(0x1affffff), Color(0x734fd8ff)],
          stops: [0.0, 0.5, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _OdometerBackdropPainter oldDelegate) => false;
}
