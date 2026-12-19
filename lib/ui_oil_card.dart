part of 'home_screen.dart';

const double _oilCardBorderWidth = 0.8;
const double _oilCardBaseInnerWidth = 398.0 - 2 * _oilCardBorderWidth;
const Color _oilCardInk = Color(0xffa65a00);
const Color _oilCardUsageInk = Color(0xff4a2a17);
const Color _oilCardTrack = Color(0xffeee7f0);
const Color _oilCardProgress = Color(0xffd95504);
const Color _oilCardSurface = Color(0xfffdf3e3);

// Worst-case info-surface contrast (WCAG 2.x): the ivory veil (#fffaf3 at
// 90.2%) over the darkest gold-over-base layering before it composites to
// #fef7ec (luminance 0.936). Even the conservative bound #fbf2e2 (luminance
// 0.895) keeps title/figure/chevron/icon #a65a00 at 4.63:1, usage/expanded
// text #4a2a17 at 11.56:1, and progress fill #d95504 over track #eee7f0 at
// 3.30:1.
// The unchanged shared status pill keeps its inherited colors: its surface is
// lighter than the old pale-peach fill (luminance 0.8355), so neither pill
// state loses contrast against today's rendering.

extension _OilCardExt on _HomeScreenState {
  Widget _oilCard(CarData data, DateTime today) {
    final oil = data.oil;
    final empty = oil == null;
    int remaining = 0;
    int used = 0;
    double fraction = 0;
    String figure = 'Not set';
    String usage = 'Not set';
    String status = '';
    if (!empty) {
      used = oilUsedMiles(data.odometerMiles, oil.mileageAtChange);
      remaining = oilRemainingMiles(data.odometerMiles, oil.mileageAtChange);
      fraction = oilFraction(data.odometerMiles, oil.mileageAtChange);
      final over = oilOverMiles(data.odometerMiles, oil.mileageAtChange);
      if (remaining > 0) {
        figure = '${formatThousands(remaining)} miles left';
      } else if (remaining == 0) {
        figure = '0 miles left';
      } else {
        figure = '$over over';
      }
      status = oilStatus(data.odometerMiles, oil.mileageAtChange);
      usage =
          '${formatThousands(used)} of ${formatThousands(oilLimitMiles)} miles';
    }
    return Container(
      key: const Key('oil-card'),
      decoration: BoxDecoration(
        color: _oilCardSurface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x297a4a16),
            blurRadius: 16,
            offset: Offset(0, 7),
          ),
          BoxShadow(
            color: Color(0x33dc9a3e),
            blurRadius: 9,
            spreadRadius: 0.5,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            const Positioned.fill(
              child: CustomPaint(painter: _OilCardBackdropPainter()),
            ),
            const Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _OilCardBorderPainter()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(_oilCardBorderWidth),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final innerWidth = constraints.maxWidth.isFinite
                      ? constraints.maxWidth
                      : _oilCardBaseInnerWidth;
                  final scale = (innerWidth / _oilCardBaseInnerWidth).clamp(
                    0.92,
                    3.0,
                  );
                  final iconSlotWidth = innerWidth * 0.228;
                  final dividerColumnWidth = 4.0 * scale;
                  final infoGap = innerWidth * 0.030;
                  final rightPad = 16.0 * scale;
                  final stackWidth = math.max(
                    0.0,
                    innerWidth - iconSlotWidth - dividerColumnWidth - infoGap,
                  );
                  final contentWidth = math.max(0.0, stackWidth - rightPad);
                  final iconWidth = math.min(
                    (innerWidth * 0.205).clamp(40.0, 320.0) * 0.85,
                    math.max(0.0, iconSlotWidth - 4.0 * scale),
                  );
                  final iconHeight = iconWidth * 339.0 / 250.0;
                  final dividerHeight = 100.0 * scale;
                  final usageGap = 4.0 * scale;
                  // The 48dp toggle sits 4dp from the card edge, so the
                  // usage row reserves enough trailing space to stay clear of
                  // its target at every scale.
                  final trailingSlotWidth = math.max(
                    24.0 * scale,
                    54.0 - rightPad - usageGap,
                  );
                  final availableUsageWidth = math.max(
                    0.0,
                    contentWidth - usageGap - trailingSlotWidth,
                  );
                  final textScaler = MediaQuery.textScalerOf(context);
                  final defaultStyle = DefaultTextStyle.of(context).style;
                  final textDirection = Directionality.of(context);

                  final figureStyle = TextStyle(
                    color: _oilCardInk,
                    fontSize: 29.0 * 0.8 * 1.1 * scale,
                    fontWeight: FontWeight.w700,
                  );
                  final figureLabelStyle = TextStyle(
                    color: _oilCardInk,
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
                  final figurePainter = TextPainter(
                    text: TextSpan(
                      style: defaultStyle.merge(figureStyle),
                      children: <InlineSpan>[figureSpan],
                    ),
                    maxLines: 1,
                    textDirection: textDirection,
                    textScaler: textScaler,
                  )..layout();
                  final figureHeight = figurePainter.height;

                  final usageStyle = TextStyle(
                    color: _oilCardUsageInk,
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
                  final expandedReserve = math.max(0.0, 54.0 - rightPad);
                  final detailStyle = TextStyle(
                    color: _oilCardUsageInk,
                    fontSize: 13.0 * scale,
                  );

                  Widget detailLine(String text) {
                    final painter = TextPainter(
                      text: TextSpan(
                        text: text,
                        style: defaultStyle.merge(detailStyle),
                      ),
                      maxLines: 1,
                      textDirection: textDirection,
                      textScaler: textScaler,
                    )..layout();
                    return Padding(
                      padding: EdgeInsets.only(right: expandedReserve),
                      child: SizedBox(
                        height: painter.height,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            text,
                            maxLines: 1,
                            softWrap: false,
                            style: detailStyle,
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
                              image: const AssetImage('assets/oil.png'),
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                              excludeFromSemantics: true,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        key: const Key('oil-divider'),
                        width: dividerColumnWidth,
                        child: Center(
                          child: _oilCardDivider(
                            height: dividerHeight,
                            scale: scale,
                          ),
                        ),
                      ),
                      SizedBox(width: infoGap),
                      Expanded(
                        child: Column(
                          key: const Key('oil-info'),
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
                                        SizedBox(
                                          width: 24.0 * scale,
                                          height: 24.0 * scale,
                                          child: Center(
                                            child: Icon(
                                              Icons.water_drop,
                                              color: _oilCardInk,
                                              size: 18.0 * scale,
                                            ),
                                          ),
                                        ),
                                        SizedBox(width: 5.0 * scale),
                                        Expanded(
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              'Oil change',
                                              maxLines: 1,
                                              softWrap: false,
                                              style: TextStyle(
                                                color: _oilCardInk,
                                                fontSize: 14.0 * scale,
                                                fontWeight: FontWeight.w600,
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
                                          value: empty ? 0 : fraction,
                                          minHeight: 8.0 * scale,
                                          backgroundColor: _oilCardTrack,
                                          valueColor:
                                              const AlwaysStoppedAnimation<
                                                Color
                                              >(_oilCardProgress),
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
                                      if (_oilExpanded) ...[
                                        SizedBox(height: 8.0 * scale),
                                        if (empty)
                                          detailLine('Not set')
                                        else ...[
                                          detailLine(
                                            'Last change ${fmtDate(oil.lastChangeDate)}',
                                          ),
                                          detailLine(
                                            'Due at ${formatThousands(oilDueMiles(oil.mileageAtChange))} miles',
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
                                    expanded: _oilExpanded,
                                    color: _oilCardInk,
                                    onTap: _toggleOilExpanded,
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

Widget _oilCardDivider({required double height, required double scale}) {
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
                Color(0x00e7a554),
                Color(0x4de2a04f),
                Color(0x00e7a554),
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
                Color(0x00d88b32),
                Color(0xb8d4822b),
                Color(0x99d4822b),
                Color(0x00d88b32),
              ],
              stops: [0.0, 0.22, 0.78, 1.0],
            ),
          ),
        ),
      ],
    ),
  );
}

class _OilCardBackdropPainter extends CustomPainter {
  const _OilCardBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;

    // Warm ivory glass base.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xfffffcf5), Color(0xfffdf3e3), Color(0xfffbe9d1)],
          stops: [0.0, 0.52, 1.0],
        ).createShader(rect),
    );

    // Amber luminance pooled behind the oil droplet on the left.
    final glowCenter = Offset(w * 0.11, h * 0.52);
    final glowRadius = math.max(h * 0.78, w * 0.25);
    canvas.drawCircle(
      glowCenter,
      glowRadius,
      Paint()
        ..shader = RadialGradient(
          colors: const [
            Color(0x80f1b55c),
            Color(0x33f7cf8c),
            Color(0x00fff5e4),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: glowCenter, radius: glowRadius)),
    );

    // Broad golden sweep rising from the lower-left around the droplet.
    final goldSweep = Path()
      ..moveTo(-w * 0.06, h * 1.04)
      ..cubicTo(w * 0.02, h * 0.55, w * 0.12, h * 0.10, w * 0.38, -h * 0.04)
      ..lineTo(w * 0.52, -h * 0.04)
      ..cubicTo(w * 0.28, h * 0.18, w * 0.20, h * 0.58, w * 0.16, h * 1.04)
      ..close();
    canvas.drawPath(
      goldSweep,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x4de0a24a), Color(0x59edbb6c), Color(0x1af0bd72)],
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
          colors: [Color(0x33ffffff), Color(0x80fffaf1), Color(0xccfff9ef)],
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
          colors: [Color(0x00ffffff), Color(0x99ffffff), Color(0x00fff5e0)],
          stops: [0.0, 0.48, 1.0],
        ).createShader(rect),
    );

    // Lower warm reflection feathering along the bottom.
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
          colors: [Color(0x55eeb05a), Color(0x26f5c681), Color(0x1ff0b766)],
        ).createShader(rect),
    );

    // Soft ivory veil across the information column keeps text surfaces
    // consistently light while the left side, edges and border stay warm.
    final veilLeft = w * 0.18;
    final veilRect = Rect.fromLTWH(veilLeft, 0, w - veilLeft, h);
    canvas.drawRect(
      veilRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0x00fffaf3), Color(0xe6fffaf3), Color(0xe6fffaf3)],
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

    // Warm edge light confined to the outer right rim, beyond the text area.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0x00e8aa52), Color(0x00e8aa52), Color(0x40e2a04a)],
          stops: [0.0, 0.96, 1.0],
        ).createShader(rect),
    );

    // Subtle golden feather along the bottom edge.
    final bottomRect = Rect.fromLTWH(0, h - h * 0.06, w, h * 0.06);
    canvas.drawRect(
      bottomRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00efb35f), Color(0x33e6a64e)],
        ).createShader(bottomRect),
    );

    // Soft upper-left glass reflection behind the droplet.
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
  bool shouldRepaint(covariant _OilCardBackdropPainter oldDelegate) => false;
}

class _OilCardBorderPainter extends CustomPainter {
  const _OilCardBorderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.5),
      const Radius.circular(15.5),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xffffe7b8),
            Color(0xffedb45d),
            Color(0xffd89236),
            Color(0xfff2c474),
          ],
          stops: [0.0, 0.30, 0.68, 1.0],
        ).createShader(rect),
    );
    final inner = RRect.fromRectAndRadius(
      rect.deflate(1.6),
      const Radius.circular(14.4),
    );
    canvas.drawRRect(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x99fff5dd), Color(0x00fff5dd)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _OilCardBorderPainter oldDelegate) => false;
}
