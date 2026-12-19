part of 'home_screen.dart';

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
      usage = '${formatThousands(used)} of ${formatThousands(oilLimitMiles)} miles';
    }
    final deep = const Color(0xffc2410c);
    final fill = const Color(0xfffde8d8);
    return Container(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _oilEdge, width: 0.8),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 3)),
          BoxShadow(color: Color(0xccf2b99a), blurRadius: 8, spreadRadius: 0.5),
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
                        Icon(Icons.water_drop, color: deep),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text('Oil change', style: TextStyle(color: deep, fontWeight: FontWeight.w600)),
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
                  label: 'Oil change',
                  icon: Icons.more_vert,
                  onPressed: _showOilForm,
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
                        value: empty ? 0 : fraction,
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
                    if (_oilExpanded) ...[
                      const SizedBox(height: 8),
                      if (empty)
                        Text('Not set', style: TextStyle(color: deep, fontSize: 13))
                      else ...[
                        Text('Last change ${fmtDate(oil.lastChangeDate)}', style: TextStyle(color: deep, fontSize: 13)),
                        Text('Due at ${formatThousands(oilDueMiles(oil.mileageAtChange))} miles', style: TextStyle(color: deep, fontSize: 13)),
                      ],
                    ],
                  ],
                ),
              ),
              Positioned(
                top: 2,
                right: 4,
                child: _detailsToggle(
                  expanded: _oilExpanded,
                  color: deep,
                  onTap: _toggleOilExpanded,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
