part of 'home_screen.dart';

const double _insuranceCardBorderWidth = 0.8;
const double _insuranceCardBaseInnerWidth =
    398.0 - 2 * _insuranceCardBorderWidth;
const double _insuranceCardRadius = 20.0;
const Color _insuranceCardInk = Color(0xff1b6b48);
const Color _insuranceCardUsageInk = Color(0xff24443c);
const Color _insuranceCardTrack = Color(0xffd9eaf0);
const Color _insuranceCardProgress = Color(0xff1f8a5f);
const Color _insuranceCardSurface = Color(0xffe9f9f1);

// Worst-case info-surface contrast (WCAG 2.x): the mint veil (#f3fdf8 at
// 90.2%) over the darkest aqua layering before it composites to at least
// #e5f8ee (luminance 0.8997). Even that conservative bound keeps title,
// figure and chevron ink #1b6b48 at 5.86:1, usage/expanded text #24443c at
// 9.66:1, and progress fill #1f8a5f over track #d9eaf0 at 3.49:1.
// The unchanged shared status pill keeps its inherited colors: its
// composited surface is lighter than _insFill (luminance 0.8380), so
// neither pill state loses contrast against today's rendering.

extension _InsuranceCardExt on _HomeScreenState {
  Widget _insuranceCard(CarData data, DateTime today) {
    final ins = data.insurance;
    final empty = ins == null;
    int remaining = 0;
    int used = 0;
    double milesFraction = 0;
    double timeFraction = 0;
    String figure = 'Not set';
    String usage = 'Not set';
    String status = '';
    String daysPhrase = '';
    if (!empty) {
      used = insuranceUsedMiles(data.odometerMiles, ins.periodStartMileage);
      remaining = insuranceRemainingMiles(
        data.odometerMiles,
        ins.periodStartMileage,
        ins.allowanceMiles,
      );
      milesFraction = insuranceMilesFraction(
        data.odometerMiles,
        ins.periodStartMileage,
        ins.allowanceMiles,
      );
      timeFraction = insuranceTimeFraction(
        ins.periodStart,
        ins.periodEnd,
        today,
      );
      final over = insuranceOverMiles(
        data.odometerMiles,
        ins.periodStartMileage,
        ins.allowanceMiles,
      );
      if (remaining > 0) {
        figure = '${formatThousands(remaining)} miles left';
      } else if (remaining == 0) {
        figure = '0 miles left';
      } else {
        figure = '$over over';
      }
      status = insuranceStatus(
        data.odometerMiles,
        ins.periodStartMileage,
        ins.allowanceMiles,
      );
      usage =
          '${formatThousands(used)} of ${formatThousands(ins.allowanceMiles)} miles';
      daysPhrase = daysLeftPhrase(ins.periodEnd, today);
    }
    return Container(
      key: const Key('insurance-card'),
      decoration: BoxDecoration(
        color: _insuranceCardSurface,
        borderRadius: BorderRadius.circular(_insuranceCardRadius),
        boxShadow: const [
          BoxShadow(
            color: Color(0x302a9d78),
            blurRadius: 15,
            offset: Offset(0, 7),
          ),
          BoxShadow(
            color: Color(0x3a57cfa8),
            blurRadius: 9,
            spreadRadius: 0.5,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_insuranceCardRadius),
        child: Stack(
          children: [
            const Positioned.fill(
              child: CustomPaint(painter: _InsuranceCardBackdropPainter()),
            ),
            const Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _InsuranceCardBorderPainter()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(_insuranceCardBorderWidth),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final innerWidth = constraints.maxWidth.isFinite
                      ? constraints.maxWidth
                      : _insuranceCardBaseInnerWidth;
                  final scale = (innerWidth / _insuranceCardBaseInnerWidth)
                      .clamp(1.0, 3.0);
                  final iconSlotWidth = innerWidth * 0.245;
                  final dividerColumnWidth = 4.0 * scale;
                  final infoGap = innerWidth * 0.030;
                  final rightPad = 16.0 * scale;
                  final stackWidth = math.max(
                    0.0,
                    innerWidth - iconSlotWidth - dividerColumnWidth - infoGap,
                  );
                  final contentWidth = math.max(0.0, stackWidth - rightPad);
                  final iconWidth = math.min(
                    (innerWidth * 0.205).clamp(40.0, 320.0),
                    math.max(0.0, iconSlotWidth - 8.0 * scale),
                  );
                  final iconHeight = iconWidth * 285.0 / 250.0;
                  final dividerHeight = 100.0 * scale;
                  final usageGap = 4.0 * scale;
                  // The 48dp toggle sits 4dp from the card edge, so the
                  // usage row reserves enough trailing space to stay clear of
                  // its target at every scale.
                  final trailingSlotWidth = math.max(
                    24.0 * scale,
                    56.0 - rightPad - usageGap,
                  );
                  final availableUsageWidth = math.max(
                    0.0,
                    contentWidth - usageGap - trailingSlotWidth,
                  );
                  final expandedReserve = math.max(0.0, 56.0 - rightPad);
                  final textScaler = MediaQuery.textScalerOf(context);
                  final defaultStyle = DefaultTextStyle.of(context).style;
                  final textDirection = Directionality.of(context);
                  final ink = _insuranceCardInk;
                  final usageInk = _insuranceCardUsageInk;

                  final headerStyle = TextStyle(
                    color: ink,
                    fontSize: 14.0 * scale,
                    fontWeight: FontWeight.w600,
                  );
                  final daysStyle = TextStyle(
                    color: _insDeep,
                    fontSize: 12.0 * scale,
                    fontWeight: FontWeight.w600,
                  );
                  final figureStyle = TextStyle(
                    color: ink,
                    fontSize: 29.0 * 0.8 * 1.1 * scale,
                    fontWeight: FontWeight.w700,
                  );
                  final figureLabelStyle = TextStyle(
                    color: ink,
                    fontSize: 29.0 * 0.8 * 0.95 * scale,
                    fontWeight: FontWeight.w600,
                  );
                  final TextSpan figureSpan;
                  if (empty) {
                    figureSpan = TextSpan(text: figure);
                  } else {
                    final splitAt = figure.indexOf(' ');
                    figureSpan = TextSpan(
                      children: <InlineSpan>[
                        TextSpan(text: figure.substring(0, splitAt)),
                        TextSpan(
                          text: figure.substring(splitAt),
                          style: figureLabelStyle,
                        ),
                      ],
                    );
                  }
                  // Keep the accepted folded footprint while the figure uses
                  // the oil card's number/label typography.
                  final figureFootprintStyle = TextStyle(
                    color: ink,
                    fontSize: 29.0 * scale,
                    fontWeight: FontWeight.w700,
                  );
                  final figurePainter = TextPainter(
                    text: TextSpan(
                      text: figure,
                      style: defaultStyle.merge(figureFootprintStyle),
                    ),
                    maxLines: 1,
                    textDirection: textDirection,
                    textScaler: textScaler,
                  )..layout();
                  final figureHeight = figurePainter.height;
                  figurePainter.dispose();

                  final usageStyle = TextStyle(
                    color: usageInk,
                    fontSize: 13.0 * scale,
                    fontWeight: FontWeight.w500,
                  );
                  final usagePainter = TextPainter(
                    text: TextSpan(
                      text: usage,
                      style: defaultStyle.merge(usageStyle),
                    ),
                    maxLines: 1,
                    textDirection: textDirection,
                    textScaler: textScaler,
                  )..layout();
                  var fittedUsageHeight = usagePainter.height;
                  if (usagePainter.width > availableUsageWidth &&
                      usagePainter.width > 0) {
                    fittedUsageHeight *=
                        availableUsageWidth / usagePainter.width;
                  }
                  usagePainter.dispose();
                  final usageRowHeight = math.max(
                    24.0 * scale,
                    fittedUsageHeight,
                  );
                  final centeredToggleTop =
                      14.0 * scale + usageRowHeight / 2.0 - 24.0;
                  final toggleTop = math.min(
                    centeredToggleTop,
                    30.0 * scale + usageRowHeight - 48.0,
                  );
                  final detailStyle = TextStyle(
                    color: usageInk,
                    fontSize: 12.0 * scale,
                  );
                  final limitStyle = TextStyle(
                    color: usageInk,
                    fontSize: 13.0 * scale,
                  );
                  double lineHeight(TextStyle style) {
                    final painter = TextPainter(
                      text: TextSpan(
                        text: '00/00/0000',
                        style: defaultStyle.merge(style),
                      ),
                      maxLines: 1,
                      textDirection: textDirection,
                      textScaler: textScaler,
                    )..layout();
                    final height = painter.height;
                    painter.dispose();
                    return height;
                  }

                  final detailLineHeight = lineHeight(detailStyle);
                  final limitLineHeight = lineHeight(limitStyle);

                  Widget detailLine(String text) {
                    return Padding(
                      padding: EdgeInsets.only(right: expandedReserve),
                      child: SizedBox(
                        height: limitLineHeight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            text,
                            maxLines: 1,
                            softWrap: false,
                            style: limitStyle,
                          ),
                        ),
                      ),
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: iconSlotWidth,
                        child: Center(
                          child: SizedBox(
                            width: iconWidth,
                            height: iconHeight,
                            child: Image(
                              image: const AssetImage('assets/insurance.png'),
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                              excludeFromSemantics: true,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        key: const Key('insurance-divider'),
                        width: dividerColumnWidth,
                        child: Center(
                          child: _insuranceCardDivider(
                            height: dividerHeight,
                            scale: scale,
                          ),
                        ),
                      ),
                      SizedBox(width: infoGap),
                      Expanded(
                        child: Column(
                          key: const Key('insurance-info'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                0,
                                16.0 * scale,
                                rightPad,
                                0,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    height: 24.0 * scale,
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.centerLeft,
                                            child: empty
                                                ? Text(
                                                    'Insurance',
                                                    maxLines: 1,
                                                    softWrap: false,
                                                    style: headerStyle,
                                                  )
                                                : RichText(
                                                    maxLines: 1,
                                                    softWrap: false,
                                                    text: TextSpan(
                                                      style: headerStyle,
                                                      children: [
                                                        const TextSpan(
                                                          text: 'Insurance · ',
                                                        ),
                                                        TextSpan(
                                                          text: daysPhrase
                                                              .replaceFirst(
                                                                'Insurance · ',
                                                                '',
                                                              ),
                                                          style: daysStyle,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(height: 8.0 * scale),
                                  SizedBox(
                                    height: figureHeight,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Text.rich(
                                            figureSpan,
                                            maxLines: 1,
                                            softWrap: false,
                                            style: figureStyle,
                                          ),
                                          if (!empty &&
                                              status != 'On track') ...[
                                            SizedBox(width: 8.0 * scale),
                                            _statusPill(status),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: 8.0 * scale),
                                ],
                              ),
                            ),
                            Stack(
                              children: [
                                Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    0,
                                    0,
                                    rightPad,
                                    16.0 * scale,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(
                                          4.0 * scale,
                                        ),
                                        child: LinearProgressIndicator(
                                          value: empty ? 0 : milesFraction,
                                          minHeight: 8.0 * scale,
                                          backgroundColor: _insuranceCardTrack,
                                          valueColor:
                                              const AlwaysStoppedAnimation<
                                                Color
                                              >(_insuranceCardProgress),
                                        ),
                                      ),
                                      SizedBox(height: 6.0 * scale),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                usage,
                                                maxLines: 1,
                                                softWrap: false,
                                                style: usageStyle,
                                              ),
                                            ),
                                          ),
                                          SizedBox(width: usageGap),
                                          SizedBox(
                                            width: trailingSlotWidth,
                                            height: 24.0 * scale,
                                          ),
                                        ],
                                      ),
                                      if (_insExpanded) ...[
                                        SizedBox(height: 8.0 * scale),
                                        if (empty)
                                          detailLine('Not set')
                                        else ...[
                                          Padding(
                                            padding: EdgeInsets.only(
                                              right: expandedReserve,
                                            ),
                                            child: SizedBox(
                                              height: detailLineHeight,
                                              child: Row(
                                                children: [
                                                  Expanded(
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      alignment:
                                                          Alignment.centerLeft,
                                                      child: Text(
                                                        fmtDate(
                                                          ins.periodStart,
                                                        ),
                                                        maxLines: 1,
                                                        softWrap: false,
                                                        style: detailStyle,
                                                      ),
                                                    ),
                                                  ),
                                                  Expanded(
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      alignment:
                                                          Alignment.center,
                                                      child: Text(
                                                        '${insuranceTimePercent(ins.periodStart, ins.periodEnd, today)}%',
                                                        maxLines: 1,
                                                        softWrap: false,
                                                        style: detailStyle,
                                                      ),
                                                    ),
                                                  ),
                                                  Expanded(
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      alignment:
                                                          Alignment.centerRight,
                                                      child: Text(
                                                        fmtDate(ins.periodEnd),
                                                        maxLines: 1,
                                                        softWrap: false,
                                                        style: detailStyle,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          SizedBox(height: 4.0 * scale),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              4.0 * scale,
                                            ),
                                            child: LinearProgressIndicator(
                                              value: timeFraction,
                                              minHeight: 8.0 * scale,
                                              backgroundColor:
                                                  _insuranceCardTrack,
                                              valueColor:
                                                  const AlwaysStoppedAnimation<
                                                    Color
                                                  >(_insuranceCardProgress),
                                            ),
                                          ),
                                          SizedBox(height: 6.0 * scale),
                                          detailLine(
                                            'Limit at ${formatThousands(insuranceLimitMiles(ins.periodStartMileage, ins.allowanceMiles))} miles',
                                          ),
                                        ],
                                      ],
                                    ],
                                  ),
                                ),
                                Positioned(
                                  top: toggleTop,
                                  right: 4,
                                  child: _detailsToggle(
                                    expanded: _insExpanded,
                                    color: ink,
                                    onTap: _toggleInsExpanded,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _insuranceCardDivider({required double height, required double scale}) {
  return SizedBox(
    width: 4.0 * scale,
    height: height,
    child: Stack(
      alignment: Alignment.center,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: const [
                Color(0x0027a57d),
                Color(0x4d2ca57e),
                Color(0x0027a57d),
              ],
            ),
          ),
          child: SizedBox(width: 4.0 * scale, height: height),
        ),
        Container(
          width: 1.4 * scale,
          height: height,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x00f4fffb),
                Color(0xccffffff),
                Color(0xb8e9fff7),
                Color(0x00f4fffb),
              ],
              stops: [0.0, 0.22, 0.78, 1.0],
            ),
          ),
        ),
      ],
    ),
  );
}

class _InsuranceCardBackdropPainter extends CustomPainter {
  const _InsuranceCardBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;

    // Pale mint glass base.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xfff4fef9), Color(0xffe4f8ee), Color(0xffbfead6)],
          stops: [0.0, 0.50, 1.0],
        ).createShader(rect),
    );

    // Aqua luminance pooled behind the shield on the left.
    final glowCenter = Offset(w * 0.12, h * 0.52);
    final glowRadius = math.max(h * 0.78, w * 0.25);
    canvas.drawCircle(
      glowCenter,
      glowRadius,
      Paint()
        ..shader = RadialGradient(
          colors: const [
            Color(0xa6f4fef9),
            Color(0x66adebd3),
            Color(0x00f2fef8),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: glowCenter, radius: glowRadius)),
    );

    // Broad aqua-mint sweep rising from the lower-left around the shield.
    final aquaSweep = Path()
      ..moveTo(-w * 0.06, h * 1.04)
      ..cubicTo(w * 0.02, h * 0.55, w * 0.12, h * 0.10, w * 0.38, -h * 0.04)
      ..lineTo(w * 0.52, -h * 0.04)
      ..cubicTo(w * 0.28, h * 0.18, w * 0.20, h * 0.58, w * 0.16, h * 1.04)
      ..close();
    canvas.drawPath(
      aquaSweep,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x6684d8b8), Color(0x7392dfc4), Color(0x3379d3b1)],
          stops: [0.0, 0.50, 1.0],
        ).createShader(rect),
    );

    // Translucent curved glass sheet flowing across the card.
    final glassSheet = Path()
      ..moveTo(w * 0.14, h * 1.06)
      ..cubicTo(w * 0.25, h * 0.55, w * 0.56, h * 0.10, w * 1.06, h * 0.02)
      ..lineTo(w * 1.06, h * 1.06)
      ..close();
    canvas.drawPath(
      glassSheet,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x40ffffff), Color(0x8cf4fdf9), Color(0xd9f3fdf8)],
          stops: [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    // Curved glass-edge glint following the sheet.
    final glint = Path()
      ..moveTo(w * 0.17, h * 0.94)
      ..cubicTo(w * 0.30, h * 0.48, w * 0.58, h * 0.12, w * 1.02, h * 0.07);
    canvas.drawPath(
      glint,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, w * 0.004)
        ..strokeCap = StrokeCap.round
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0x00ffffff), Color(0xccffffff), Color(0x00eafaf2)],
          stops: [0.0, 0.48, 1.0],
        ).createShader(rect),
    );

    // Lower aqua reflection feathering along the bottom.
    final lowerReflection = Path()
      ..moveTo(-w * 0.04, h * 0.86)
      ..cubicTo(w * 0.18, h * 0.74, w * 0.30, h * 1.02, w * 0.58, h * 0.94)
      ..cubicTo(w * 0.76, h * 0.89, w * 0.90, h * 0.94, w * 1.04, h * 1.04)
      ..lineTo(w * 1.04, h * 1.08)
      ..lineTo(-w * 0.04, h * 1.08)
      ..close();
    canvas.drawPath(
      lowerReflection,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0x6680daba), Color(0x338fe0c3), Color(0x267cd4b2)],
        ).createShader(rect),
    );

    // Soft mint veil across the information column keeps text surfaces
    // consistently light while the shield side, edges and border stay richer.
    final veilLeft = w * 0.24;
    final veilRect = Rect.fromLTWH(veilLeft, 0, w - veilLeft, h);
    canvas.drawRect(
      veilRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0x00f3fdf8), Color(0xe6f3fdf8), Color(0xe6f3fdf8)],
          stops: [0.0, 0.12, 1.0],
        ).createShader(veilRect),
    );

    // Upper glass sheen.
    final sheenRect = Rect.fromLTWH(0, 0, w, math.max(8.0, h * 0.18));
    canvas.drawRect(
      sheenRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x8cffffff), Color(0x00ffffff)],
        ).createShader(sheenRect),
    );

    // Turquoise edge light confined to the outer right rim, beyond the text area.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0x00acead3), Color(0x00acead3), Color(0x40a9e8d0)],
          stops: [0.0, 0.96, 1.0],
        ).createShader(rect),
    );

    // Subtle aqua feather along the bottom edge.
    final bottomRect = Rect.fromLTWH(0, h - h * 0.06, w, h * 0.06);
    canvas.drawRect(
      bottomRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00a8e8cf), Color(0x3394dfc3)],
        ).createShader(bottomRect),
    );

    // Soft upper-left glass reflection behind the shield.
    final cornerRect = Rect.fromLTWH(0, 0, w * 0.28, h * 0.36);
    canvas.drawOval(
      cornerRect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.7, -0.7),
          radius: 0.9,
          colors: [Color(0x66ffffff), Color(0x00ffffff)],
        ).createShader(cornerRect),
    );
  }

  @override
  bool shouldRepaint(covariant _InsuranceCardBackdropPainter oldDelegate) =>
      false;
}

class _InsuranceCardBorderPainter extends CustomPainter {
  const _InsuranceCardBorderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.5),
      const Radius.circular(_insuranceCardRadius - 0.5),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xfff4fffb),
            Color(0xffaeead6),
            Color(0xff54c6a1),
            Color(0xffa9ead0),
          ],
          stops: [0.0, 0.30, 0.68, 1.0],
        ).createShader(rect),
    );
    final inner = RRect.fromRectAndRadius(
      rect.deflate(1.6),
      const Radius.circular(_insuranceCardRadius - 1.6),
    );
    canvas.drawRRect(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xccffffff), Color(0x00ffffff)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _InsuranceCardBorderPainter oldDelegate) =>
      false;
}
