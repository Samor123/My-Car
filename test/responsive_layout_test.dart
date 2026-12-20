import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _MemoryStore extends DataStore {
  _MemoryStore(this.data) : super(Directory.systemTemp);

  AppData data;
  int saveCalls = 0;

  @override
  Future<AppData> load() async => AppData.fromLiveJson(data.toJson());

  @override
  Future<void> save(AppData next) async {
    final validated = AppData.fromLiveJson(next.toJson());
    data = validated;
    saveCalls++;
  }
}

AppData longValueData() => AppData.single(
      CarData.fromJson(<String, dynamic>{
        'plate': 'TST 101',
        'odometerMiles': 9876543,
        'odometerUpdated': '2026-12-31',
        'oil': <String, dynamic>{
          'lastChangeDate': '2024-01-01',
          'mileageAtChange': 0,
        },
        'insurance': <String, dynamic>{
          'allowanceMiles': 9999999,
          'periodStartMileage': 0,
          'periodStart': '1955-02-03',
          'periodEnd': '2088-04-05',
        },
        'renewals': <String, dynamic>{
          'mot': '2099-11-30',
          'permit': '1902-03-04',
        },
      }),
      dataRevision: 1,
    );

AppData currentBackupSource() => AppData.single(
      CarData.fromJson(<String, dynamic>{
        'plate': 'TST 101',
        'odometerMiles': 1234567,
        'odometerUpdated': '2026-01-15',
        'oil': <String, dynamic>{
          'lastChangeDate': '2026-01-01',
          'mileageAtChange': 1200000,
        },
        'insurance': <String, dynamic>{
          'allowanceMiles': 9999999,
          'periodStartMileage': 0,
          'periodStart': '2026-01-01',
          'periodEnd': '2027-01-01',
        },
        'renewals': <String, dynamic>{
          'mot': null,
          'permit': null,
        },
      }),
      dataRevision: 1,
    );

Map<String, dynamic> longBackupPayload() => <String, dynamic>{
      'schemaVersion': 2,
      'type': 'backup',
      'exportedAt': '2026-03-09',
      'selected': 'SYN123',
      'cars': <dynamic>[
        <String, dynamic>{
          'plate': 'SYN 123',
          'odometerMiles': 9999999,
          'odometerUpdated': '2026-03-09',
          'oil': <String, dynamic>{
            'lastChangeDate': '2026-02-01',
            'mileageAtChange': 0,
          },
          'insurance': <String, dynamic>{
            'allowanceMiles': 9999999,
            'periodStartMileage': 0,
            'periodStart': '2026-02-01',
            'periodEnd': '2027-02-01',
          },
          'renewals': <String, dynamic>{
            'mot': null,
            'permit': null,
          },
        },
      ],
    };

void setNarrowView(WidgetTester tester, {double width = 320, double height = 1200}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> pumpHome(
  WidgetTester tester,
  DataStore store, {
  double textScale = 1.0,
  Future<String?> Function()? importBackup,
}) async {
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) {
      final media = MediaQuery.of(context);
      return MediaQuery(
        data: media.copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      );
    },
    home: HomeScreen(store: store, importBackup: importBackup),
  ));
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder renewalRingFinder() => find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter != null &&
          widget.painter.runtimeType.toString() == '_RingPainter',
    );

void main() {
  for (final scale in <double>[1.5, 2.0]) {
    testWidgets('home rows fit at 320dp width, text scale $scale and long values',
        (tester) async {
      setNarrowView(tester, width: 320, height: 1600);
      await pumpHome(tester, _MemoryStore(longValueData()), textScale: scale);

      expect(tester.takeException(), isNull);
      expect(find.text('9,876,543'), findsOneWidget);
      expect(find.text('Over limit'), findsOneWidget);
      expect(find.text('123,456 miles left'), findsOneWidget);
      expect(find.text('9,876,543 of 9,999,999 miles'), findsOneWidget);
      final rings = renewalRingFinder();
      expect(rings, findsNWidgets(2));
      expect(tester.getSize(rings.first), const Size(134, 134));

      await tapVisible(tester, find.byIcon(Icons.expand_more).first);
      expect(tester.takeException(), isNull);
      await tapVisible(tester, find.byIcon(Icons.expand_more).first);
      expect(tester.takeException(), isNull);

      expect(find.text('Due at 5,000 miles'), findsOneWidget);
      expect(find.text('03/02/1955'), findsOneWidget);
      expect(find.text('05/04/2088'), findsOneWidget);
      expect(find.text('Limit at 9,999,999 miles'), findsOneWidget);
    });
  }

  testWidgets('renewal circles shrink responsively on a 280dp wide screen',
      (tester) async {
    setNarrowView(tester, width: 280, height: 1400);
    await pumpHome(tester, _MemoryStore(longValueData()), textScale: 1.5);

    expect(tester.takeException(), isNull);
    final rings = renewalRingFinder();
    expect(rings, findsNWidgets(2));
    expect(tester.getSize(rings.at(0)), const Size(118, 118));
    expect(tester.getSize(rings.at(1)), const Size(118, 118));
  });

  for (final scale in <double>[1.5, 2.0]) {
    testWidgets(
        'restore preview rows fit at 320dp width, text scale $scale and long values',
        (tester) async {
      setNarrowView(tester, width: 320, height: 1000);
      final store = _MemoryStore(currentBackupSource());
      await pumpHome(
        tester,
        store,
        textScale: scale,
        importBackup: () async => jsonEncode(longBackupPayload()),
      );

      await tapVisible(tester, find.byTooltip('Settings'));
      await tapVisible(tester, find.text('Your data'));
      await tapVisible(tester, find.text('Restore from backup'));

      expect(tester.takeException(), isNull);
      expect(find.text('Export date: 09/03/2026'), findsOneWidget);
      expect(find.text('9,999,999 → 1,234,567'), findsOneWidget);
      expect(find.text('Number plate'), findsOneWidget);
      expect(find.text('SYN 123 → TST 101'), findsOneWidget);
      expect(find.text('-9,994,999 → -29,567'), findsOneWidget);
      expect(find.text('0 → 8,765,432'), findsOneWidget);
      expect(store.saveCalls, 0);
    });
  }
}
