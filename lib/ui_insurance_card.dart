part of 'home_screen.dart';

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
      remaining = insuranceRemainingMiles(data.odometerMiles, ins.periodStartMileage, ins.allowanceMiles);
      milesFraction = insuranceMilesFraction(data.odometerMiles, ins.periodStartMileage, ins.allowanceMiles);
      timeFraction = insuranceTimeFraction(ins.periodStart, ins.periodEnd, today);
      final over = insuranceOverMiles(data.odometerMiles, ins.periodStartMileage, ins.allowanceMiles);
      if (remaining > 0) {
        figure = '${formatThousands(remaining)} miles left';
      } else if (remaining == 0) {
        figure = '0 miles left';
      } else {
        figure = '$over over';
      }
      status = insuranceStatus(data.odometerMiles, ins.periodStartMileage, ins.allowanceMiles);
      usage = '${formatThousands(used)} of ${formatThousands(ins.allowanceMiles)} miles';
      daysPhrase = daysLeftPhrase(ins.periodEnd, today);
    }
    final deep = const Color(0xff1a7f4b);
    final fill = const Color(0xffd9f2e3);
    // title days part colour deep green already
    return Container(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _insEdge, width: 0.8),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 3)),
          BoxShadow(color: Color(0xccacdcbc), blurRadius: 8, spreadRadius: 0.5),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Icon(Icons.shield, color: deep, size: 24),
                              const Icon(Icons.shield_outlined, color: Colors.white, size: 16),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: empty
                              ? Text('Insurance', style: TextStyle(color: deep, fontWeight: FontWeight.w600))
                              : RichText(
                                  text: TextSpan(
                                    style: TextStyle(color: deep, fontWeight: FontWeight.w600, fontSize: 14),
                                    children: [
                                      const TextSpan(text: 'Insurance · '),
                                      TextSpan(
                                        text: daysPhrase.replaceFirst('Insurance · ', ''),
                                        style: const TextStyle(color: Color(0xff1a7f4b), fontSize: 12, fontWeight: FontWeight.w600),
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                        const SizedBox(width: 40, height: 40),
                      ],
                    ),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            figure,
                            style: TextStyle(color: deep, fontSize: 29, fontWeight: FontWeight.w600),
                          ),
                          if (!empty && status != 'On track') ...[
                            const SizedBox(width: 8),
                            _statusPill(status),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: _labeledIconButton(
                  label: 'Insurance allowance',
                  icon: Icons.more_vert,
                  onPressed: _showInsuranceForm,
                  color: deep,
                  iconSize: 20,
                ),
              ),
            ],
          ),
          Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: empty ? 0 : milesFraction,
                        minHeight: 8,
                        backgroundColor: const Color(0xffdde4ee),
                        valueColor: AlwaysStoppedAnimation<Color>(deep),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(usage, style: TextStyle(color: deep, fontSize: 13)),
                        ),
                        const SizedBox(width: 4),
                        const SizedBox(width: 24, height: 24),
                      ],
                    ),
                    if (_insExpanded) ...[
                      const SizedBox(height: 8),
                      if (empty)
                        Text('Not set', style: TextStyle(color: deep, fontSize: 13))
                      else ...[
                        // period time bar
                        Row(
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(fmtDate(ins.periodStart), style: TextStyle(color: deep, fontSize: 12)),
                              ),
                            ),
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.center,
                                child: Text(
                                  '${insuranceTimePercent(ins.periodStart, ins.periodEnd, today)}%',
                                  style: TextStyle(color: deep, fontSize: 12),
                                ),
                              ),
                            ),
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(fmtDate(ins.periodEnd), style: TextStyle(color: deep, fontSize: 12)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: timeFraction,
                            minHeight: 8,
                            backgroundColor: const Color(0xffdde4ee),
                            valueColor: AlwaysStoppedAnimation<Color>(deep),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text('Limit at ${formatThousands(insuranceLimitMiles(ins.periodStartMileage, ins.allowanceMiles))} miles', style: TextStyle(color: deep, fontSize: 13)),
                      ],
                    ],
                  ],
                ),
              ),
              Positioned(
                top: 2,
                right: 4,
                child: _detailsToggle(
                  expanded: _insExpanded,
                  color: deep,
                  onTap: _toggleInsExpanded,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
