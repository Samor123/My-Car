import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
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

Map<String, dynamic> _carJson({
  String plate = 'TST 101',
  String? brand,
  int odometer = 3200,
  String? updated = '2026-03-01',
}) {
  final json = <String, dynamic>{
    'plate': plate,
    'odometerMiles': odometer,
    'odometerUpdated': updated,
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
  };
  if (brand != null) json['brand'] = brand;
  return json;
}

AppData _savedData({String? brand, String plate = 'TST 101'}) => AppData.single(
  CarData.fromJson(_carJson(plate: plate, brand: brand)),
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
  Size size = const Size(430, 932),
  double textScale = 1.0,
  Future<String?> Function()? importBackup,
}) async {
  _setView(tester, size: size);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      home: HomeScreen(
        key: UniqueKey(),
        store: store,
        importBackup: importBackup,
      ),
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

Future<void> _openBrandDialog(WidgetTester tester) async {
  await _openSettings(tester);
  await _tapSettingsTile(tester, 'Car brand');
}

Finder _inDialog(Finder finder) =>
    find.descendant(of: find.byType(Dialog), matching: finder);

Finder _brandImage(String name) => find.byWidgetPredicate(
  (widget) =>
      widget is Image &&
      widget.image is AssetImage &&
      (widget.image as AssetImage).assetName == 'assets/Car Logo/$name.png',
);

Finder _odometerCard() => find.byWidgetPredicate(
  (widget) =>
      widget is CustomPaint &&
      widget.painter != null &&
      widget.painter.runtimeType.toString() == '_OdometerBackdropPainter',
);

Finder _plateContainer() => find.byWidgetPredicate(
  (widget) =>
      widget is Container &&
      widget.decoration is BoxDecoration &&
      (widget.decoration! as BoxDecoration).gradient is LinearGradient &&
      ((widget.decoration! as BoxDecoration).gradient! as LinearGradient).colors
          .contains(const Color(0xffffdc45)),
);

double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('CarBrand data model', () {
    test('catalog matches the PNG logo files one-to-one', () {
      // Every catalog brand must have a matching logo asset.
      final names = carBrands.map((b) => b.name).toSet();
      expect(names.length, carBrands.length);
      final files = Directory('assets/Car Logo')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.toLowerCase().endsWith('.png'))
          .map((f) => f.uri.pathSegments.last.replaceAll('.png', ''))
          .toSet();
      expect(names, files);
      for (final brand in carBrands) {
        expect(File(brand.assetPath).existsSync(), isTrue, reason: brand.name);
        expect(brand.assetPath, 'assets/Car Logo/${brand.name}.png');
      }
    });

    test('brand is optional in v2 JSON and round-trips when set', () {
      final missing = CarData.fromJson(_carJson());
      expect(missing.brand, isNull);
      expect(missing.toJson().containsKey('brand'), isFalse);

      final explicitNull = _carJson()..['brand'] = null;
      expect(CarData.fromJson(explicitNull).brand, isNull);

      for (final brand in carBrands) {
        final car = CarData.fromJson(_carJson(brand: brand.name));
        expect(car.brand, brand);
        final json = car.toJson();
        expect(json['brand'], brand.name);
        final roundTrip = CarData.fromJson(json);
        expect(roundTrip.brand, brand);
        expect(roundTrip.toJson(), json);
      }
    });

    test('copyWith sets and clears brand without changing other fields', () {
      final base = CarData.fromJson(_carJson(brand: 'Vauxhall'));
      final cleared = base.copyWith(clearBrand: true);
      expect(cleared.brand, isNull);
      expect(cleared.toJson().containsKey('brand'), isFalse);
      expect(cleared.plate, base.plate);
      expect(cleared.odometerMiles, base.odometerMiles);
      expect(cleared.oil!.mileageAtChange, base.oil!.mileageAtChange);
      expect(cleared.insurance!.allowanceMiles, base.insurance!.allowanceMiles);
      final changed = base.copyWith(brand: const CarBrand('BMW'));
      expect(changed.brand, const CarBrand('BMW'));
      expect(changed.plate, base.plate);
    });

    test(
      'figure edits change only the targeted car brand and revision rules hold',
      () {
        final cars = <CarData>[
          CarData.fromJson(_carJson(plate: 'AA 11', brand: 'Audi')),
          CarData.fromJson(_carJson(plate: 'BB 22', brand: 'BMW')),
        ];
        final data = AppData(cars: cars, selected: 'AA11', dataRevision: 4);
        final same = data.updateCar(
          'AA11',
          (c) => c.copyWith(brand: const CarBrand('Audi')),
        );
        expect(same.dataRevision, 4);
        expect(same.toJson(), data.toJson());

        final changed = data.updateCar(
          'AA11',
          (c) => c.copyWith(brand: const CarBrand('Toyota')),
        );
        expect(changed.dataRevision, 5);
        expect(
          changed.carWithCanonical('AA11')!.brand,
          const CarBrand('Toyota'),
        );
        expect(changed.carWithCanonical('BB22')!.brand, const CarBrand('BMW'));

        final cleared = changed.updateCar(
          'BB22',
          (c) => c.copyWith(clearBrand: true),
        );
        expect(cleared.dataRevision, 6);
        expect(cleared.carWithCanonical('BB22')!.brand, isNull);
        expect(
          cleared.carWithCanonical('AA11')!.brand,
          const CarBrand('Toyota'),
        );

        final corrected = cleared.correctPlate('AA11', 'ZZ 99');
        expect(
          corrected.carWithCanonical('ZZ99')!.brand,
          const CarBrand('Toyota'),
        );
        expect(corrected.dataRevision, 7);
      },
    );

    test('invalid brand values are refused by the strict reader', () {
      for (final raw in <Object>[5, true, '', 'Ferrari', 'audi', ' Vauxhall']) {
        final json = _carJson()..['brand'] = raw;
        expect(
          () => CarData.fromJson(json),
          throwsFormatException,
          reason: '$raw',
        );
      }
      final live = _savedData(brand: 'Audi').toJson();
      ((live['cars'] as List).first as Map)['brand'] = 'Ferrari';
      expect(() => AppData.fromLiveJson(live), throwsFormatException);

      final backup = BackupData(
        data: _savedData(brand: 'Audi'),
        exportedAt: '2026-01-01T00:00:00.000Z',
      );
      final badBackup = backup.toJson();
      ((badBackup['cars'] as List).first as Map)['brand'] = 'Ferrari';
      expect(() => BackupData.fromJson(badBackup), throwsFormatException);
    });

    test('backup export and restore keep brands and accept old backups', () {
      final data = _savedData(brand: 'Vauxhall');
      final backup = BackupData(
        data: data,
        exportedAt: '2026-01-01T00:00:00.000Z',
      );
      final encoded = jsonEncode(backup.toJson());
      final decoded = BackupData.fromJson(jsonDecode(encoded));
      expect(decoded.data.selectedCar!.brand, const CarBrand('Vauxhall'));
      final restored = AppData.empty().restoreFromBackup(decoded);
      expect(restored.selectedCar!.brand, const CarBrand('Vauxhall'));

      final oldBackup = backup.toJson();
      ((oldBackup['cars'] as List).first as Map).remove('brand');
      final parsedOld = BackupData.fromJson(jsonDecode(jsonEncode(oldBackup)));
      expect(parsedOld.data.selectedCar!.brand, isNull);
      expect(
        parsedOld.data.selectedCar!.toJson().containsKey('brand'),
        isFalse,
      );
    });

    test('DataStore canonicalizes brand writes and rejects invalid brand before writing', () async {
      final dir = Directory.systemTemp.createTempSync('mycar_brand_test_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final store = DataStore(dir);
      final valid = _savedData(brand: 'Honda');
      await store.save(valid);
      expect((await store.load()).selectedCar!.brand, const CarBrand('Honda'));
      final onDisk = jsonDecode(
        await File('${dir.path}/data.json').readAsString(),
      ) as Map<String, dynamic>;
      expect(((onDisk['cars'] as List).first as Map)['brand'], 'Honda');
      final before = await File('${dir.path}/data.json').readAsString();

      final invalidCar = CarData.fromJson(_carJson())
          .copyWith(brand: const CarBrand('Fake'));
      final invalid = AppData(
        cars: <CarData>[invalidCar],
        selected: 'TST101',
        dataRevision: 1,
      );
      await expectLater(store.save(invalid), throwsFormatException);
      expect(await File('${dir.path}/data.json').readAsString(), before);
    });
  });

  group('Car brand Settings flow', () {
    testWidgets(
      'Car brand is second in Settings and opens the picker with saved selection',
      (tester) async {
        final store = _MemoryStore(_savedData(brand: 'Vauxhall'));
        await _pumpHome(tester, store);
        await _openSettings(tester);

        final dialog = find.byType(Dialog);
        Finder inDialog(Finder f) => find.descendant(of: dialog, matching: f);
        final plateTile = inDialog(find.text('Number plate'));
        final brandTile = inDialog(find.text('Car brand'));
        final updateTile = inDialog(find.text('Update reading'));
        expect(plateTile, findsOneWidget);
        expect(brandTile, findsOneWidget);
        expect(updateTile, findsOneWidget);
        expect(
          tester.getTopLeft(brandTile).dy,
          greaterThan(tester.getTopLeft(plateTile).dy),
        );
        expect(
          tester.getTopLeft(updateTile).dy,
          greaterThan(tester.getTopLeft(brandTile).dy),
        );
        expect(inDialog(find.text('Vauxhall · Tap to change')), findsOneWidget);
        expect(
          inDialog(find.byIcon(Icons.workspace_premium_outlined)),
          findsOneWidget,
        );

        await _tapSettingsTile(tester, 'Car brand');
        expect(find.text('Car brand · TST 101'), findsOneWidget);
        expect(find.text('Logo under the plate'), findsOneWidget);
        expect(find.text('Choose the car brand'), findsOneWidget);
        expect(
          find.text(
            'The chosen logo and name appear under the plate. Choose No brand to hide both.',
          ),
          findsOneWidget,
        );
        for (final brand in carBrands) {
          expect(
            _inDialog(find.text(brand.name)),
            findsOneWidget,
            reason: brand.name,
          );
          expect(
            _inDialog(_brandImage(brand.name)),
            findsOneWidget,
            reason: brand.name,
          );
        }
        expect(_inDialog(find.text('No brand')), findsOneWidget);
        expect(_inDialog(find.text('Save')), findsOneWidget);
        expect(_inDialog(find.text('Cancel')), findsOneWidget);

        final semantics = tester.ensureSemantics();
        expect(
          tester.getSemantics(find.bySemanticsLabel('Vauxhall logo and name')),
          isSemantics(
            label: 'Vauxhall logo and name',
            isButton: true,
            isSelected: true,
            hasSelectedState: true,
            hasTapAction: true,
          ),
        );
        semantics.dispose();
      },
    );

    testWidgets(
      'selecting and saving persists; No brand clears; Cancel and dismiss change nothing',
      (tester) async {
        final store = _MemoryStore(_savedData());
        await _pumpHome(tester, store);

        await _openBrandDialog(tester);
        expect(find.text('Car brand · TST 101'), findsOneWidget);
        await tester.tap(_inDialog(find.text('Audi')));
        await tester.pumpAndSettle();
        await tester.tap(_inDialog(find.text('Save')));
        await tester.pumpAndSettle();

        expect(store.saveCalls, 1);
        expect(store.data.selectedCar!.brand, const CarBrand('Audi'));
        expect(find.text('Audi'), findsOneWidget);
        expect(_brandImage('Audi'), findsOneWidget);
        expect(_brandImage('Vauxhall'), findsNothing);

        await _openSettings(tester);
        expect(_inDialog(find.text('Audi · Tap to change')), findsOneWidget);
        await _tapSettingsTile(tester, 'Car brand');
        await tester.tap(_inDialog(find.text('No brand')));
        await tester.pumpAndSettle();
        await tester.tap(_inDialog(find.text('Cancel')));
        await tester.pumpAndSettle();
        expect(store.saveCalls, 1);
        expect(store.data.selectedCar!.brand, const CarBrand('Audi'));
        expect(find.text('Audi'), findsOneWidget);

        await _openBrandDialog(tester);
        await tester.tap(_inDialog(find.text('No brand')));
        await tester.pumpAndSettle();
        await tester.tap(_inDialog(find.text('Save')));
        await tester.pumpAndSettle();
        expect(store.saveCalls, 2);
        expect(store.data.selectedCar!.brand, isNull);
        expect(find.text('Audi'), findsNothing);
        expect(_brandImage('Audi'), findsNothing);
        expect(find.text('No brand'), findsNothing);

        await _openBrandDialog(tester);
        await tester.tap(_inDialog(find.text('Mercedes-Benz')));
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(2, 2));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(store.saveCalls, 2);
        expect(store.data.selectedCar!.brand, isNull);
      },
    );

    testWidgets(
      'failed save keeps the dialog, old brand and shows a safe message',
      (tester) async {
        final store = _MemoryStore(_savedData(brand: 'Vauxhall'));
        await _pumpHome(tester, store);
        await _openBrandDialog(tester);
        await tester.tap(_inDialog(find.text('BMW')));
        await tester.pumpAndSettle();
        store.saveError = const FileSystemException(
          'Write failed',
          'C:\\secret\\data.json.tmp',
        );
        await tester.tap(_inDialog(find.text('Save')));
        await tester.pumpAndSettle();

        expect(find.byType(Dialog), findsOneWidget);
        expect(
          _inDialog(
            find.text('Could not save your changes. Please try again.'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('secret'), findsNothing);
        expect(store.saveCalls, 0);
        expect(store.data.selectedCar!.brand, const CarBrand('Vauxhall'));

        store.saveError = null;
        await tester.tap(_inDialog(find.text('Save')));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(store.saveCalls, 1);
        expect(store.data.selectedCar!.brand, const CarBrand('BMW'));
        expect(find.text('BMW'), findsOneWidget);
        expect(find.text('Vauxhall'), findsNothing);
      },
    );

    testWidgets(
      'brand dialog handles short height, narrow width and enlarged text',
      (tester) async {
        for (final c in <({Size size, double scale})>[
          (size: const Size(640, 360), scale: 1.5),
          (size: const Size(320, 300), scale: 2.0),
        ]) {
          final store = _MemoryStore(_savedData(brand: 'Vauxhall'));
          await _pumpHome(tester, store, size: c.size, textScale: c.scale);
          await _openBrandDialog(tester);
          expect(
            tester.takeException(),
            isNull,
            reason: '${c.size} ${c.scale}',
          );
          final vw = _inDialog(find.text('Volkswagen'));
          await tester.ensureVisible(vw);
          await tester.pumpAndSettle();
          await tester.tap(vw);
          await tester.pumpAndSettle();
          final save = _inDialog(find.text('Save'));
          await tester.ensureVisible(save);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tap(save);
          await tester.pumpAndSettle();
          expect(store.saveCalls, 1);
          expect(store.data.selectedCar!.brand, const CarBrand('Volkswagen'));
        }
      },
    );
  });

  group('Car brand odometer card display', () {
    testWidgets(
      'shows saved logo under the plate with its name beneath and hides both when unset',
      (tester) async {
        final store = _MemoryStore(_savedData(brand: 'Vauxhall'));
        await _pumpHome(tester, store);
        expect(tester.takeException(), isNull);
        expect(find.text('Vauxhall'), findsOneWidget);
        final imageFinder = _brandImage('Vauxhall');
        expect(imageFinder, findsOneWidget);
        final image = tester.widget<Image>(imageFinder);
        expect(
          (image.image as AssetImage).assetName,
          'assets/Car Logo/Vauxhall.png',
        );
        expect(image.fit, BoxFit.contain);
        expect(image.filterQuality, FilterQuality.high);
        expect(image.excludeFromSemantics, isTrue);
        expect(image.color, isNull);
        expect(image.colorBlendMode, isNull);
        expect(image.opacity, isNull);
        expect(
          find.ancestor(of: imageFinder, matching: find.byType(Opacity)),
          findsNothing,
        );
        expect(
          find.ancestor(of: imageFinder, matching: find.byType(ColorFiltered)),
          findsNothing,
        );
        expect(
          find.ancestor(of: imageFinder, matching: find.byType(ShaderMask)),
          findsNothing,
        );

        final card = tester.getRect(_odometerCard());
        final plateRect = tester.getRect(find.text('TST 101'));
        final logoRect = tester.getRect(imageFinder);
        final nameRect = tester.getRect(find.text('Vauxhall'));
        final headingRect = tester.getRect(find.text('Odometer'));
        final numberRect = tester.getRect(find.text('3,200'));
        final milesRect = tester.getRect(find.text('miles'));
        expect(card.contains(logoRect.topLeft), isTrue);
        expect(
          card.contains(logoRect.bottomRight - const Offset(0.01, 0.01)),
          isTrue,
        );
        expect(card.contains(nameRect.topLeft), isTrue);
        expect(
          card.contains(nameRect.bottomRight - const Offset(0.01, 0.01)),
          isTrue,
        );
        expect(logoRect.bottom, lessThanOrEqualTo(nameRect.top + 0.1));
        expect(nameRect.top, greaterThan(plateRect.bottom - 0.5));
        for (final other in <Rect>[
          plateRect,
          headingRect,
          numberRect,
          milesRect,
        ]) {
          expect(logoRect.overlaps(other), isFalse);
          expect(nameRect.overlaps(other), isFalse);
        }

        // Decorative logo is not a tap target.
        await tester.tap(imageFinder);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);

        await _pumpHome(tester, _MemoryStore(_savedData()));
        expect(tester.takeException(), isNull);
        expect(find.text('Vauxhall'), findsNothing);
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is Image &&
                widget.image is AssetImage &&
                (widget.image as AssetImage).assetName.startsWith(
                  'assets/Car Logo/',
                ),
          ),
          findsNothing,
        );
        expect(find.text('No brand'), findsNothing);
      },
    );

    testWidgets(
      'setting, changing and clearing the brand never shifts the card or neighbours',
      (tester) async {
        Future<Map<String, Rect>> layoutFor(_MemoryStore store) async {
          await _pumpHome(tester, store);
          expect(tester.takeException(), isNull);
          final rings = find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter != null &&
                widget.painter.runtimeType.toString() == '_RingPainter',
          );
          return <String, Rect>{
            'card': tester.getRect(_odometerCard()),
            'heading': tester.getRect(find.text('Odometer')),
            'number': tester.getRect(find.text('3,200')),
            'miles': tester.getRect(find.text('miles')),
            'plate': tester.getRect(find.text('TST 101')),
            'oil': tester.getRect(find.byKey(const Key('oil-card'))),
            'insurance': tester.getRect(
              find.byKey(const Key('insurance-card')),
            ),
            'ring0': tester.getRect(rings.first),
            'ring1': tester.getRect(rings.last),
          };
        }

        final unset = await layoutFor(_MemoryStore(_savedData()));
        final vauxhall = await layoutFor(
          _MemoryStore(_savedData(brand: 'Vauxhall')),
        );
        final mercedes = await layoutFor(
          _MemoryStore(_savedData(brand: 'Mercedes-Benz')),
        );
        final cleared = await layoutFor(_MemoryStore(_savedData()));
        for (final entry in unset.entries) {
          expect(
            vauxhall[entry.key],
            entry.value,
            reason: 'Vauxhall ${entry.key}',
          );
          expect(
            mercedes[entry.key],
            entry.value,
            reason: 'Mercedes ${entry.key}',
          );
          expect(
            cleared[entry.key],
            entry.value,
            reason: 'cleared ${entry.key}',
          );
        }
      },
    );

    testWidgets('logo and name centres align with the visual plate centre', (
      tester,
    ) async {
      for (final width in <double>[430, 280]) {
        await _pumpHome(
          tester,
          _MemoryStore(_savedData(brand: 'Vauxhall')),
          size: Size(width, 1000),
        );
        expect(tester.takeException(), isNull, reason: '${width}dp');
        final plateRect = tester.getRect(_plateContainer());
        final logoRect = tester.getRect(_brandImage('Vauxhall'));
        final nameRect = tester.getRect(find.text('Vauxhall'));
        expect(
          logoRect.center.dx,
          closeTo(plateRect.center.dx, 0.5),
          reason: '${width}dp logo',
        );
        expect(
          nameRect.center.dx,
          closeTo(plateRect.center.dx, 0.5),
          reason: '${width}dp name',
        );
        expect(logoRect.bottom, lessThan(nameRect.top));
      }
    });

    testWidgets(
      'long plate, max miles and longest brand fit across widths and text scales',
      (tester) async {
        const longPlate = 'AB CDEFG';
        CarData longCar() => CarData.fromJson(
          _carJson(
            plate: longPlate,
            brand: 'Mercedes-Benz',
            odometer: maxMiles,
            updated: '2026-12-31',
          ),
        );
        const cases =
            <({String label, double width, double height, double scale})>[
              (label: '280dp @1.0', width: 280, height: 900, scale: 1.0),
              (label: '320dp @1.5', width: 320, height: 1000, scale: 1.5),
              (label: '320dp @2.0', width: 320, height: 1200, scale: 2.0),
              (label: '430dp @1.0', width: 430, height: 1000, scale: 1.0),
              (label: '800dp @1.0', width: 800, height: 1200, scale: 1.0),
            ];
        for (final c in cases) {
          await _pumpHome(
            tester,
            _MemoryStore(AppData.single(longCar())),
            size: Size(c.width, c.height),
            textScale: c.scale,
          );
          expect(tester.takeException(), isNull, reason: c.label);
          expect(find.text('Odometer'), findsOneWidget, reason: c.label);
          expect(find.text('9,999,999'), findsOneWidget, reason: c.label);
          expect(find.text('miles'), findsOneWidget, reason: c.label);
          expect(find.text(longPlate), findsOneWidget, reason: c.label);
          expect(find.text('Mercedes-Benz'), findsOneWidget, reason: c.label);
          final imageFinder = _brandImage('Mercedes-Benz');
          expect(imageFinder, findsOneWidget, reason: c.label);
          expect(
            tester.getRect(imageFinder).width,
            greaterThan(0),
            reason: c.label,
          );
          final card = tester.getRect(_odometerCard());
          final plateRect = tester.getRect(find.text(longPlate));
          final headingRect = tester.getRect(find.text('Odometer'));
          final numberRect = tester.getRect(find.text('9,999,999'));
          final milesRect = tester.getRect(find.text('miles'));
          final logoRect = tester.getRect(imageFinder);
          final nameRect = tester.getRect(find.text('Mercedes-Benz'));
          for (final rect in <Rect>[
            logoRect,
            nameRect,
            plateRect,
            headingRect,
            numberRect,
            milesRect,
          ]) {
            expect(card.contains(rect.topLeft), isTrue, reason: c.label);
            expect(
              card.contains(rect.bottomRight - const Offset(0.01, 0.01)),
              isTrue,
              reason: c.label,
            );
          }
          expect(logoRect.overlaps(plateRect), isFalse, reason: c.label);
          expect(logoRect.overlaps(headingRect), isFalse, reason: c.label);
          expect(logoRect.overlaps(numberRect), isFalse, reason: c.label);
          expect(logoRect.overlaps(milesRect), isFalse, reason: c.label);
          expect(nameRect.overlaps(plateRect), isFalse, reason: c.label);
          expect(nameRect.overlaps(headingRect), isFalse, reason: c.label);
          expect(nameRect.overlaps(numberRect), isFalse, reason: c.label);
          expect(nameRect.overlaps(milesRect), isFalse, reason: c.label);
          expect(logoRect.bottom, lessThanOrEqualTo(nameRect.top + 0.1));
          final paragraph = tester.renderObject<RenderParagraph>(
            find.text('Mercedes-Benz'),
          );
          expect(paragraph.didExceedMaxLines, isFalse, reason: c.label);
        }
      },
    );

    test('brand name gold keeps legible contrast on the brand backdrop', () {
      final brandText = const Color(0xffffde7a);
      // Measured average brand-area backdrop of the rendered odometer card.
      final brandBackdrop = const Color(0xff1b57b8);
      expect(_contrast(brandText, brandBackdrop), greaterThanOrEqualTo(4.5));
      // Even on the conservative lightest card highlight (#206ce0) the gold
      // stays >= 3.7:1 and is reinforced by the dark halo shadow.
      final lightest = const Color(0xff206ce0);
      expect(_contrast(brandText, lightest), greaterThanOrEqualTo(3.7));
    });
  });

  group('Car brand backup restore integration', () {
    testWidgets(
      'restore preview compares brands and restoring persists the backup brand',
      (tester) async {
        final current = _savedData(brand: 'Vauxhall');
        final backupData = _savedData(brand: 'Mercedes-Benz');
        final backup = BackupData(
          data: backupData,
          exportedAt: '2026-01-01T00:00:00.000Z',
        );
        final encoded = jsonEncode(backup.toJson());
        final store = _MemoryStore(current);
        await _pumpHome(tester, store, importBackup: () async => encoded);
        await _openSettings(tester);
        await _tapSettingsTile(tester, 'Your data');
        await tester.tap(_inDialog(find.text('Restore from backup')));
        await tester.pumpAndSettle();

        expect(find.text('Restore from backup'), findsOneWidget);
        expect(_inDialog(find.text('Car brand')), findsOneWidget);
        expect(
          _inDialog(find.text('Mercedes-Benz → Vauxhall')),
          findsOneWidget,
        );
        await tester.tap(_inDialog(find.text('Cancel')));
        await tester.pumpAndSettle();
        expect(store.saveCalls, 0);
        expect(store.data.selectedCar!.brand, const CarBrand('Vauxhall'));

        await _openSettings(tester);
        await _tapSettingsTile(tester, 'Your data');
        await tester.tap(_inDialog(find.text('Restore from backup')));
        await tester.pumpAndSettle();
        await tester.tap(_inDialog(find.text('Restore')));
        await tester.pumpAndSettle();
        expect(store.data.selectedCar!.brand, const CarBrand('Mercedes-Benz'));
        expect(find.text('Mercedes-Benz'), findsOneWidget);
        expect(_brandImage('Mercedes-Benz'), findsOneWidget);
        expect(find.text('Vauxhall'), findsNothing);
      },
    );

    testWidgets(
      'old backup without a brand shows clearing in the preview and restores unset',
      (tester) async {
        final current = _savedData(brand: 'Vauxhall');
        final oldBackupJson = BackupData(
          data: _savedData(),
          exportedAt: '2026-01-01T00:00:00.000Z',
        ).toJson();
        ((oldBackupJson['cars'] as List).first as Map).remove('brand');
        final encoded = jsonEncode(oldBackupJson);
        final store = _MemoryStore(current);
        await _pumpHome(tester, store, importBackup: () async => encoded);
        await _openSettings(tester);
        await _tapSettingsTile(tester, 'Your data');
        await tester.tap(_inDialog(find.text('Restore from backup')));
        await tester.pumpAndSettle();
        expect(_inDialog(find.text('Car brand')), findsOneWidget);
        expect(_inDialog(find.text('Not set → Vauxhall')), findsOneWidget);
        await tester.tap(_inDialog(find.text('Restore')));
        await tester.pumpAndSettle();
        expect(store.data.selectedCar!.brand, isNull);
        expect(find.text('Vauxhall'), findsNothing);
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is Image &&
                widget.image is AssetImage &&
                (widget.image as AssetImage).assetName.startsWith(
                  'assets/Car Logo/',
                ),
          ),
          findsNothing,
        );
      },
    );
  });
}
