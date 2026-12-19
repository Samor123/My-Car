import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _MemoryStore extends DataStore {
  _MemoryStore(this.data) : super(Directory.systemTemp);

  CarData data;
  int saveCalls = 0;
  Object? saveError;

  @override
  Future<CarData> load() async => CarData.fromJson(data.toJson());

  @override
  Future<void> save(CarData next) async {
    final error = saveError;
    if (error != null) throw error;
    data = CarData.fromJson(next.toJson());
    saveCalls++;
  }
}

Map<String, dynamic> _validJson({
  bool includePlate = false,
  Object? plateNumber,
}) =>
    <String, dynamic>{
      'schemaVersion': CarData.knownSchemaVersion,
      'exportedAt': null,
      if (includePlate) 'plateNumber': plateNumber,
      'odometerMiles': 3200,
      'odometerUpdated': '2026-03-01',
      'oil': <String, dynamic>{
        'lastChangeDate': '2026-01-20',
        'mileageAtChange': 2500,
      },
      'insurance': <String, dynamic>{
        'allowanceMiles': 6000,
        'periodStartMileage': 1500,
        'periodStart': '2026-01-01',
        'periodEnd': '2027-01-01',
      },
      'renewals': <String, dynamic>{
        'mot': '2027-02-01',
        'permit': null,
      },
    };

CarData _savedData({String? plateNumber}) => CarData.fromJson(
      _validJson(includePlate: plateNumber != null, plateNumber: plateNumber),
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

Future<void> _openNumberPlateDialog(WidgetTester tester) async {
  await _openSettings(tester);
  await _tapSettingsTile(tester, 'Number plate');
}

Finder _inDialog(Finder finder) =>
    find.descendant(of: find.byType(Dialog), matching: finder);

TextField _plateField(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField));

void main() {
  group('CarData number plate', () {
    test('missing and null keys load as null and toJson keeps the key', () {
      final missing = CarData.fromJson(_validJson());
      expect(missing.plateNumber, isNull);
      expect(missing.toJson().containsKey('plateNumber'), isTrue);
      expect(missing.toJson()['plateNumber'], isNull);

      final explicitNull = CarData.fromJson(
        _validJson(includePlate: true, plateNumber: null),
      );
      expect(explicitNull.plateNumber, isNull);
      expect(explicitNull.toJson()['plateNumber'], isNull);
    });

    test('trims outer whitespace and preserves internal content and case', () {
      final data = CarData.fromJson(
        _validJson(includePlate: true, plateNumber: '  Ab 12-É  '),
      );
      expect(data.plateNumber, 'Ab 12-É');
      expect(data.toJson()['plateNumber'], 'Ab 12-É');
      expect(CarData.normalizePlateNumber('  Ab  12-É  '), 'Ab  12-É');
    });

    test('empty and whitespace-only values normalize to null', () {
      expect(CarData.normalizePlateNumber(''), isNull);
      expect(CarData.normalizePlateNumber('   '), isNull);
      expect(
        CarData.fromJson(_validJson(includePlate: true, plateNumber: '')).plateNumber,
        isNull,
      );
      expect(
        CarData.fromJson(
          _validJson(includePlate: true, plateNumber: '   '),
        ).plateNumber,
        isNull,
      );
    });

    test('copyWith sets and clears the plate without touching other fields', () {
      final base = CarData.fromJson(_validJson(includePlate: true, plateNumber: 'Ab 12'));
      final withPlate = base.copyWith(plateNumber: 'Cd 34');
      expect(withPlate.plateNumber, 'Cd 34');
      expect(withPlate.odometerMiles, base.odometerMiles);
      expect(withPlate.odometerUpdated, base.odometerUpdated);
      expect(withPlate.oil!.mileageAtChange, base.oil!.mileageAtChange);
      expect(withPlate.insurance!.allowanceMiles, base.insurance!.allowanceMiles);
      expect(withPlate.motRenewal, base.motRenewal);

      final unchanged = withPlate.copyWith(odometerMiles: 3300);
      expect(unchanged.plateNumber, 'Cd 34');

      final cleared = withPlate.copyWith(clearPlateNumber: true);
      expect(cleared.plateNumber, isNull);
      expect(cleared.odometerMiles, base.odometerMiles);
      expect(cleared.odometerUpdated, base.odometerUpdated);
      expect(cleared.oil!.mileageAtChange, base.oil!.mileageAtChange);
      expect(cleared.insurance!.allowanceMiles, base.insurance!.allowanceMiles);
      expect(cleared.motRenewal, base.motRenewal);
    });

    test('accepts 24 code points and rejects more than 24', () {
      final maxPlate = 'AB 12-${'x' * 18}';
      expect(maxPlate.runes.length, 24);
      expect(CarData.normalizePlateNumber('  $maxPlate  '), maxPlate);

      final nonBmpPlate = '${'A' * 20}${'𝐀' * 4}';
      expect(nonBmpPlate.runes.length, 24);
      expect(nonBmpPlate.length, greaterThan(24));
      expect(CarData.normalizePlateNumber(nonBmpPlate), nonBmpPlate);

      final tooLong = '${maxPlate}y';
      expect(tooLong.runes.length, 25);
      expect(
        () => CarData.normalizePlateNumber(tooLong),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'Number plate cannot exceed 24 characters',
          ),
        ),
      );
      expect(
        () => CarData.fromJson(
          _validJson(includePlate: true, plateNumber: tooLong),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'Number plate cannot exceed 24 characters',
          ),
        ),
      );
    });

    test('rejects control characters before trimming', () {
      final rawValues = <String>[
        'Ab 12\n',
        '\tAb 12',
        'Ab\u000012',
        'Ab 12\u001f',
        '  Ab 12\u007f  ',
      ];
      for (final raw in rawValues) {
        expect(
          () => CarData.normalizePlateNumber(raw),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'Number plate must be a single line',
            ),
          ),
          reason: 'raw value ${raw.codeUnits} must be rejected before trim',
        );
        expect(
          () => CarData.fromJson(
            _validJson(includePlate: true, plateNumber: raw),
          ),
          throwsFormatException,
        );
      }
    });

    test('rejects non-string JSON values', () {
      final rawValues = <Object?>[
        123,
        true,
        1.5,
        <String>['Ab 12'],
        <String, dynamic>{'plate': 'Ab 12'},
      ];
      for (final raw in rawValues) {
        expect(
          () => CarData.normalizePlateNumber(raw),
          throwsFormatException,
          reason: 'raw value $raw must be rejected',
        );
        expect(
          () => CarData.fromJson(
            _validJson(includePlate: true, plateNumber: raw),
          ),
          throwsFormatException,
        );
      }
    });

    test('unknown fields stay ignored with a plate present', () {
      final json = _validJson(includePlate: true, plateNumber: ' Ab 12 ')
        ..['unknownPlateField'] = 'ignored';
      final data = CarData.fromJson(json);
      expect(data.plateNumber, 'Ab 12');
      expect(data.toJson().containsKey('unknownPlateField'), isFalse);
    });
  });

  group('plate storage and round-trip', () {
    late Directory dir;
    late DataStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('mycar_plate_');
      store = DataStore(dir);
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    File dataFile() => File('${dir.path}/data.json');

    Future<List<String>> folderNames() async => dir
        .list()
        .map((e) => e.path.split(Platform.pathSeparator).last)
        .toList();

    test('DataStore rejects invalid plates before writing', () async {
      final good = _savedData();
      await store.save(good);
      final before = await dataFile().readAsString();

      final invalidPlates = <String>[
        'Ab\n12',
        'AB 12\u007f',
        'A' * 25,
      ];
      for (final plate in invalidPlates) {
        await expectLater(
          store.save(good.copyWith(plateNumber: plate)),
          throwsFormatException,
        );
        expect(await dataFile().readAsString(), before);
        expect(await folderNames(), <String>['data.json']);
      }

      final otherDir = await Directory.systemTemp.createTemp('mycar_plate_empty_');
      addTearDown(() async {
        if (await otherDir.exists()) await otherDir.delete(recursive: true);
      });
      final emptyStore = DataStore(otherDir);
      await expectLater(
        emptyStore.save(good.copyWith(plateNumber: 'A' * 25)),
        throwsFormatException,
      );
      expect(await File('${otherDir.path}/data.json').exists(), isFalse);
      expect(await otherDir.list().toList(), isEmpty);
    });

    test('DataStore canonicalizes an untrimmed plate on write', () async {
      final untrimmed = _savedData().copyWith(plateNumber: '  Ab 12-Cd  ');
      expect(untrimmed.plateNumber, '  Ab 12-Cd  ');

      await store.save(untrimmed);

      final disk = jsonDecode(await dataFile().readAsString())
          as Map<String, dynamic>;
      expect(disk['plateNumber'], 'Ab 12-Cd');
      expect((await store.load()).plateNumber, 'Ab 12-Cd');
      expect(await folderNames(), <String>['data.json']);
    });

    test('exported JSON restores the normalized plate round-trip', () async {
      final saved = _savedData(plateNumber: '  Ab 12-Cd  ');
      await store.save(saved);

      final exported = (await store.load()).copyWith(
        schemaVersion: CarData.knownSchemaVersion,
        exportedAt: '2026-03-09',
      );
      final json = jsonEncode(exported.toJson());
      final decoded = jsonDecode(json) as Map<String, dynamic>;
      expect(decoded['plateNumber'], 'Ab 12-Cd');

      final restored = CarData.fromJson(decoded);
      expect(restored.toJson(), exported.toJson());
      expect(restored.plateNumber, 'Ab 12-Cd');

      final otherDir = await Directory.systemTemp.createTemp('mycar_restore_');
      addTearDown(() async {
        if (await otherDir.exists()) await otherDir.delete(recursive: true);
      });
      final otherStore = DataStore(otherDir);
      await otherStore.save(restored);
      expect((await otherStore.load()).toJson(), exported.toJson());
    });
  });

  group('Number plate Settings flow', () {
    testWidgets('is the first Settings tile with exact copy, icon and colors', (
      tester,
    ) async {
      _setView(tester);
      await _pumpHome(tester, _MemoryStore(_savedData(plateNumber: 'Ab 12')));
      await _openSettings(tester);

      expect(_inDialog(find.text('Choose a setting')), findsOneWidget);
      expect(
        _inDialog(find.text(
          'Manage your number plate, readings, oil, insurance, renewal dates and your saved data.',
        )),
        findsNothing,
      );

      final title = _inDialog(find.text('Number plate'));
      final subtitle = _inDialog(find.text('Add or change the car plate number'));
      final updateReading = _inDialog(find.text('Update reading'));
      expect(title, findsOneWidget);
      expect(subtitle, findsOneWidget);
      expect(updateReading, findsOneWidget);
      expect(tester.getTopLeft(title).dy, lessThan(tester.getTopLeft(updateReading).dy));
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

    testWidgets('opens prefilled from saved data and empty in empty state', (
      tester,
    ) async {
      _setView(tester);
      await _pumpHome(tester, _MemoryStore(_savedData(plateNumber: '  Ab 12-Cd  ')));

      expect(find.text('Number plate'), findsNothing);
      expect(find.text('Ab 12-Cd'), findsOneWidget);

      await _openNumberPlateDialog(tester);

      expect(_inDialog(find.text('Number plate')), findsNWidgets(3));
      expect(_inDialog(find.text('Car registration')), findsOneWidget);
      expect(
        _inDialog(
          find.text("Enter the car's number plate. Leave empty to clear it."),
        ),
        findsOneWidget,
      );
      expect(_inDialog(find.byType(TextField)), findsOneWidget);
      expect(_plateField(tester).controller!.text, 'Ab 12-Cd');
      expect(_plateField(tester).maxLines, 1);
      expect(_plateField(tester).maxLength, isNull);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);

      await _pumpHome(tester, _MemoryStore(CarData.empty()));
      await _openNumberPlateDialog(tester);
      expect(_inDialog(find.text('Number plate')), findsNWidgets(3));
      expect(_plateField(tester).controller!.text, isEmpty);
    });

    testWidgets('Save persists normalized value, reopens with it and keeps other fields', (
      tester,
    ) async {
      _setView(tester);
      final store = _MemoryStore(_savedData());
      final before = store.data.toJson();
      await _pumpHome(tester, store);

      await _openNumberPlateDialog(tester);
      await tester.enterText(find.byType(TextField), '  Ab 12-Cd  ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(store.saveCalls, 1);
      expect(store.data.plateNumber, 'Ab 12-Cd');
      expect(store.data.odometerMiles, before['odometerMiles']);
      expect(store.data.odometerUpdated, DateTime(2026, 3, 1));
      expect(
        store.data.oil!.mileageAtChange,
        (before['oil'] as Map<String, dynamic>)['mileageAtChange'],
      );
      expect(
        store.data.insurance!.allowanceMiles,
        (before['insurance'] as Map<String, dynamic>)['allowanceMiles'],
      );
      expect(store.data.motRenewal, DateTime(2027, 2, 1));
      expect(store.data.permitRenewal, isNull);

      await _openNumberPlateDialog(tester);
      expect(_plateField(tester).controller!.text, 'Ab 12-Cd');
      await tester.enterText(find.byType(TextField), 'New 34-Éf');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(store.saveCalls, 2);
      expect(store.data.plateNumber, 'New 34-Éf');
      expect(store.data.odometerMiles, before['odometerMiles']);
      expect(store.data.odometerUpdated, DateTime(2026, 3, 1));
      expect(
        store.data.oil!.mileageAtChange,
        (before['oil'] as Map<String, dynamic>)['mileageAtChange'],
      );
      expect(
        store.data.insurance!.allowanceMiles,
        (before['insurance'] as Map<String, dynamic>)['allowanceMiles'],
      );
      expect(store.data.motRenewal, DateTime(2027, 2, 1));
      expect(store.data.permitRenewal, isNull);
      expect(find.text('Number plate'), findsNothing);
    });

    testWidgets('saving an empty value clears the plate and nothing else', (
      tester,
    ) async {
      _setView(tester);
      final store = _MemoryStore(_savedData(plateNumber: 'Ab 12-Cd'));
      final before = store.data.toJson();
      await _pumpHome(tester, store);

      await _openNumberPlateDialog(tester);
      expect(_plateField(tester).controller!.text, 'Ab 12-Cd');
      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(store.saveCalls, 1);
      expect(store.data.plateNumber, isNull);
      expect(store.data.toJson()['plateNumber'], isNull);
      expect(store.data.odometerMiles, before['odometerMiles']);
      expect(store.data.odometerUpdated, DateTime(2026, 3, 1));
      expect(
        store.data.oil!.mileageAtChange,
        (before['oil'] as Map<String, dynamic>)['mileageAtChange'],
      );
      expect(
        store.data.insurance!.allowanceMiles,
        (before['insurance'] as Map<String, dynamic>)['allowanceMiles'],
      );
      expect(store.data.motRenewal, DateTime(2027, 2, 1));
      expect(store.data.permitRenewal, isNull);

      await _openNumberPlateDialog(tester);
      expect(_plateField(tester).controller!.text, isEmpty);
    });

    testWidgets('Cancel, barrier dismiss and back change nothing', (tester) async {
      _setView(tester);
      final store = _MemoryStore(_savedData(plateNumber: 'Ab 12-Cd'));
      final before = store.data.toJson();
      await _pumpHome(tester, store);

      await _openNumberPlateDialog(tester);
      await tester.enterText(find.byType(TextField), 'Changed 1');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(store.saveCalls, 0);
      expect(store.data.toJson(), before);

      await _openNumberPlateDialog(tester);
      await tester.enterText(find.byType(TextField), 'Changed 2');
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(store.saveCalls, 0);
      expect(store.data.toJson(), before);

      await _openNumberPlateDialog(tester);
      await tester.enterText(find.byType(TextField), 'Changed 3');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(store.saveCalls, 0);
      expect(store.data.toJson(), before);

      await _openNumberPlateDialog(tester);
      expect(_plateField(tester).controller!.text, 'Ab 12-Cd');
    });

    testWidgets('invalid input shows the error without saving and clears it on change', (
      tester,
    ) async {
      _setView(tester);
      final store = _MemoryStore(_savedData(plateNumber: 'Ab 12-Cd'));
      final before = store.data.toJson();
      await _pumpHome(tester, store);

      await _openNumberPlateDialog(tester);
      await tester.enterText(find.byType(TextField), 'A' * 25);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Number plate cannot exceed 24 characters'), findsOneWidget);
      expect(find.byType(Dialog), findsOneWidget);
      expect(store.saveCalls, 0);
      expect(store.data.toJson(), before);

      await tester.enterText(find.byType(TextField), 'Ab 12-New');
      await tester.pump();
      expect(find.text('Number plate cannot exceed 24 characters'), findsNothing);

      await tester.enterText(find.byType(TextField), 'B' * 24);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(store.saveCalls, 1);
      expect(store.data.plateNumber, 'B' * 24);
      expect(store.data.odometerMiles, before['odometerMiles']);
      expect(store.data.odometerUpdated, DateTime(2026, 3, 1));
    });

    testWidgets('failed save keeps the old plate, shows the message and can recover', (
      tester,
    ) async {
      _setView(tester);
      final store = _MemoryStore(_savedData(plateNumber: 'Ab 12-Cd'));
      final before = store.data.toJson();
      await _pumpHome(tester, store);

      store.saveError = const FileSystemException(
        'Write failed',
        'C:\\secret\\data.json.tmp',
      );
      await _openNumberPlateDialog(tester);
      await tester.enterText(find.byType(TextField), 'New 34');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(
        find.text('Could not save your changes. Please try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('secret'), findsNothing);
      expect(find.textContaining('Write failed'), findsNothing);
      expect(store.saveCalls, 0);
      expect(store.data.toJson(), before);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await _openNumberPlateDialog(tester);
      expect(_plateField(tester).controller!.text, 'Ab 12-Cd');

      store.saveError = null;
      await tester.enterText(find.byType(TextField), 'New 34');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(store.saveCalls, 1);
      expect(store.data.plateNumber, 'New 34');
      expect(store.data.odometerMiles, before['odometerMiles']);
      expect(store.data.odometerUpdated, DateTime(2026, 3, 1));
    });

    testWidgets('all six Settings tiles stay reachable at short height and narrow width', (
      tester,
    ) async {
      for (final size in <Size>[const Size(640, 360), const Size(320, 300)]) {
        for (final scale in <double>[1.5, 2.0]) {
          _setView(tester, size: size);
          await _pumpHome(
            tester,
            _MemoryStore(_savedData(plateNumber: 'Ab 12-Cd')),
            textScale: scale,
          );
          await _openSettings(tester);
          expect(tester.takeException(), isNull);

          const titles = <String>[
            'Number plate',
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
          expect(_inDialog(find.text('Car registration')), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), findsNothing);
        }
      }
    });

    testWidgets('card shows the saved plate with no layout shift and no placeholder when unset', (tester) async {
      _setView(tester);
      final plainStore = _MemoryStore(_savedData());
      await _pumpHome(tester, plainStore);
      final plainOdometer = tester.getTopLeft(find.text('Odometer'));
      final plainOil = tester.getTopLeft(find.text('Oil change'));
      final bars = find.byType(LinearProgressIndicator);
      expect(bars, findsNWidgets(2));
      final plainOilBar = tester.getTopLeft(bars.first);
      final plainInsuranceBar = tester.getTopLeft(bars.last);
      expect(find.text('Number plate'), findsNothing);
      expect(find.textContaining('Ab 12-Cd'), findsNothing);

      final plateStore = _MemoryStore(_savedData(plateNumber: 'Ab 12-Cd'));
      await _pumpHome(tester, plateStore);
      expect(find.text('Number plate'), findsNothing);
      expect(find.text('Ab 12-Cd'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Odometer')), plainOdometer);
      expect(tester.getTopLeft(find.text('Oil change')), plainOil);
      expect(tester.getTopLeft(bars.first), plainOilBar);
      expect(tester.getTopLeft(bars.last), plainInsuranceBar);
      expect(find.byTooltip('Expand details'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Expand details').first);
      await tester.pumpAndSettle();
      expect(find.text('Last change 20/01/2026'), findsOneWidget);
      await tester.tap(find.byTooltip('Collapse details'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Expand details'), findsNWidgets(2));
    });
  });
}
