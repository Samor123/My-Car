import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _MemoryStore extends DataStore {
  _MemoryStore(this.data) : super(Directory.systemTemp);

  AppData data;
  int saveCalls = 0;
  Object? saveError;

  @override
  Future<AppData> load() async => AppData.fromLiveJson(data.toJson());

  @override
  Future<void> save(AppData next) async {
    final error = saveError;
    if (error != null) throw error;
    data = AppData.fromLiveJson(next.toJson());
    saveCalls++;
  }
}

AppData _savedData({String plate = 'TST 101'}) => AppData.single(
  CarData.fromJson(<String, dynamic>{
    'plate': plate,
    'odometerMiles': 3200,
    'odometerUpdated': '2026-03-01',
    'oil': <String, dynamic>{
      'lastChangeDate': '2026-01-20',
      'mileageAtChange': 2500,
    },
    'insurance': <String, dynamic>{
      'allowanceMiles': 6400,
      'periodStartMileage': 1500,
      'periodStart': '2026-01-01',
      'periodEnd': '2027-01-01',
    },
    'renewals': <String, dynamic>{'mot': '2027-02-01', 'permit': null},
  }),
  dataRevision: 1,
);

void _setView(WidgetTester tester, {Size size = const Size(430, 932)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _pumpHome(
  WidgetTester tester,
  _MemoryStore store, {
  double textScale = 1.0,
}) async {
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

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
}

Future<void> _tapSettingsTile(WidgetTester tester, String title) async {
  final tile = find.descendant(
    of: find.byType(Dialog),
    matching: find.text(title),
  );
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

Future<void> _openPlatePage(WidgetTester tester) async {
  await _openSettings(tester);
  await _tapSettingsTile(tester, 'Number plate');
}

Finder _inDialog(Finder finder) =>
    find.descendant(of: find.byType(Dialog), matching: finder);

TextField _plateField(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField));

void main() {
  group('Number plate Settings page flow', () {
    testWidgets('is the first Settings tile with plate/count description', (
      tester,
    ) async {
      _setView(tester);
      await _pumpHome(tester, _MemoryStore(_savedData()));
      await _openSettings(tester);

      expect(_inDialog(find.text('Choose a setting')), findsOneWidget);

      final title = _inDialog(find.text('Number plate'));
      final subtitle = _inDialog(find.text('TST 101 · 1 car'));
      final updateReading = _inDialog(find.text('Update reading'));
      expect(title, findsOneWidget);
      expect(subtitle, findsOneWidget);
      expect(updateReading, findsOneWidget);
      expect(
        tester.getTopLeft(title).dy,
        lessThan(tester.getTopLeft(updateReading).dy),
      );
      final subtitleWidget = tester.widget<Text>(subtitle);
      expect(subtitleWidget.maxLines, 1);
      expect(subtitleWidget.overflow, TextOverflow.ellipsis);

      final carIcon = _inDialog(find.byIcon(Icons.directions_car_outlined));
      expect(carIcon, findsOneWidget);
      expect(tester.widget<Icon>(carIcon).color, const Color(0xff0a1f44));
      expect(
        find.ancestor(
          of: carIcon,
          matching: find.byWidgetPredicate((widget) {
            if (widget is! Container) return false;
            final decoration = widget.decoration;
            return decoration is BoxDecoration &&
                decoration.color == const Color(0xffe3e8f2);
          }),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'opens full page, uppercases live, trims at save, keeps focus and does not switch',
      (tester) async {
        _setView(tester);
        final store = _MemoryStore(_savedData());
        await _pumpHome(tester, store);

        await _openPlatePage(tester);

        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Number plate · TST 101'), findsOneWidget);
        expect(find.text('Car registration'), findsOneWidget);
        expect(find.byType(BackButton), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(_plateField(tester).controller!.text, isEmpty);
        expect(_plateField(tester).maxLines, 1);
        expect(_plateField(tester).maxLength, isNull);
        expect(
          _plateField(tester).textCapitalization,
          TextCapitalization.characters,
        );
        expect(_plateField(tester).autocorrect, isFalse);
        expect(find.text('Enter a plate number'), findsOneWidget);

        await tester.enterText(find.byType(TextField), '  ab 12  ');
        await tester.pump();
        expect(_plateField(tester).controller!.text, '  AB 12  ');
        expect(find.text('Enter a plate number'), findsNothing);

        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();

        expect(store.saveCalls, 1);
        expect(store.data.cars.map((c) => c.plate).toList(), <String>[
          'TST 101',
          'AB 12',
        ]);
        expect(store.data.selected, 'TST101');
        expect(store.data.dataRevision, 2);
        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Number plate · TST 101'), findsOneWidget);
        expect(find.text('AB 12'), findsOneWidget);
        expect(find.text('Current'), findsOneWidget);
        expect(find.text('Added AB 12'), findsOneWidget);
        expect(store.data.selectedCar!.odometerMiles, 3200);
        expect(store.data.cars[1].odometerMiles, 0);
        expect(_plateField(tester).controller!.text, isEmpty);
        expect(
          tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
          isTrue,
        );

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.text('Choose a setting'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        await _openPlatePage(tester);
        expect(_plateField(tester).controller!.text, isEmpty);
      },
    );

    testWidgets(
      'invalid input, duplicate and three-car limit show shared reasons without saving',
      (tester) async {
        _setView(tester);
        final store = _MemoryStore(_savedData());
        final before = store.data.toJson();
        await _pumpHome(tester, store);

        await _openPlatePage(tester);
        await tester.enterText(find.byType(TextField), 'ab-12');
        await tester.pump();
        expect(
          find.text('Use only Latin letters, digits and one space'),
          findsOneWidget,
        );
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();
        expect(store.saveCalls, 0);
        expect(store.data.toJson(), before);

        await tester.enterText(find.byType(TextField), 'tst101');
        await tester.pump();
        expect(find.text('This plate is already added'), findsOneWidget);
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();
        expect(store.saveCalls, 0);

        await tester.enterText(find.byType(TextField), 'a');
        await tester.pump();
        expect(
          find.text('Plate must be 2 to 7 characters, up to 8 with a space'),
          findsOneWidget,
        );

        final full = AppData.empty()
            .addCar('AA 11')
            .addCar('BB 22')
            .addCar('CC 33');
        final fullStore = _MemoryStore(full);
        await _pumpHome(tester, fullStore);
        await _openPlatePage(tester);
        await tester.enterText(find.byType(TextField), 'dd 44');
        await tester.pump();
        expect(find.text('You can add up to 3 cars'), findsOneWidget);
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();
        expect(fullStore.saveCalls, 0);
        expect(fullStore.data.cars.length, 3);
      },
    );

    testWidgets(
      'failed save keeps the page and input, shows safe message and recovers',
      (tester) async {
        _setView(tester);
        final store = _MemoryStore(_savedData());
        final before = store.data.toJson();
        await _pumpHome(tester, store);

        store.saveError = const FileSystemException(
          'Write failed',
          'C:\\secret\\data.json.tmp',
        );
        await _openPlatePage(tester);
        await tester.enterText(find.byType(TextField), 'new 34');
        await tester.pump();
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();

        expect(
          find.text('Could not save your changes. Please try again.'),
          findsOneWidget,
        );
        expect(find.textContaining('secret'), findsNothing);
        expect(find.textContaining('Write failed'), findsNothing);
        expect(store.saveCalls, 0);
        expect(store.data.toJson(), before);
        expect(find.text('Number plate · TST 101'), findsOneWidget);
        expect(_plateField(tester).controller!.text, 'NEW 34');

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        store.saveError = null;
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();

        expect(store.saveCalls, 1);
        expect(store.data.cars.map((c) => c.plate).toList(), <String>[
          'TST 101',
          'NEW 34',
        ]);
        expect(find.text('NEW 34'), findsOneWidget);
        expect(_plateField(tester).controller!.text, isEmpty);
      },
    );

    testWidgets('back arrow and system back return to the Settings dialog', (
      tester,
    ) async {
      _setView(tester);
      await _pumpHome(tester, _MemoryStore(_savedData()));

      await _openPlatePage(tester);
      expect(find.text('Number plate · TST 101'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Choose a setting'), findsOneWidget);
      expect(find.text('Number plate · TST 101'), findsNothing);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      await _openPlatePage(tester);
      await tester.binding.handlePopRoute();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Choose a setting'), findsOneWidget);
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Number plate · TST 101'), findsNothing);
    });

    testWidgets(
      'all seven Settings tiles stay reachable at short height and narrow width',
      (tester) async {
        for (final size in <Size>[const Size(640, 360), const Size(320, 300)]) {
          for (final scale in <double>[1.5, 2.0]) {
            _setView(tester, size: size);
            await _pumpHome(
              tester,
              _MemoryStore(_savedData()),
              textScale: scale,
            );
            await _openSettings(tester);
            expect(tester.takeException(), isNull);

            const titles = <String>[
              'Number plate',
              'Car brand',
              'Update reading',
              'Oil change',
              'Insurance allowance',
              'Renewal dates',
              'Your data',
            ];
            for (final title in titles) {
              final tile = _inDialog(find.text(title));
              expect(tile, findsOneWidget);
              await tester.ensureVisible(tile);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            }

            await _tapSettingsTile(tester, 'Number plate');
            expect(find.byType(Dialog), findsNothing);
            expect(find.text('Car registration'), findsOneWidget);
            expect(tester.takeException(), isNull);
            await tester.tap(find.byType(BackButton));
            await tester.pumpAndSettle();
            expect(find.text('Choose a setting'), findsOneWidget);
            expect(tester.takeException(), isNull);
            await tester.tap(find.text('Close'));
            await tester.pumpAndSettle();
            expect(find.byType(Dialog), findsNothing);
          }
        }
      },
    );

    testWidgets(
      'card shows the saved plate while Settings copy stays off the home page',
      (tester) async {
        _setView(tester);
        await _pumpHome(tester, _MemoryStore(_savedData(plate: 'TST 101')));
        expect(find.text('Number plate'), findsNothing);
        expect(find.text('TST 101'), findsOneWidget);
        expect(find.text('Odometer'), findsOneWidget);
        expect(find.text('Oil change'), findsOneWidget);
        final bars = find.byType(LinearProgressIndicator);
        expect(bars, findsNWidgets(2));
        expect(find.byTooltip('Expand details'), findsNWidgets(2));
        await tester.tap(find.byTooltip('Expand details').first);
        await tester.pumpAndSettle();
        expect(find.text('Last change 20/01/2026'), findsOneWidget);
        await tester.tap(find.byTooltip('Collapse details'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Expand details'), findsNWidgets(2));
      },
    );
  });
}
