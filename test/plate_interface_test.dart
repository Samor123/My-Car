import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _MemoryStore extends DataStore {
  _MemoryStore(this.data) : super(Directory.systemTemp);

  AppData data;
  int saveCalls = 0;
  Object? saveError;
  Object? loadError;

  @override
  Future<AppData> load() async {
    final error = loadError;
    if (error != null) throw error;
    return AppData.fromLiveJson(data.toJson());
  }

  @override
  Future<void> save(AppData next) async {
    final error = saveError;
    if (error != null) throw error;
    data = AppData.fromLiveJson(next.toJson());
    saveCalls++;
  }
}

class _GatedStore extends DataStore {
  _GatedStore(this.data) : super(Directory.systemTemp);

  AppData data;
  final List<Completer<void>> gates = <Completer<void>>[];
  final List<Object?> gateErrors = <Object?>[];
  int completedSaves = 0;

  @override
  Future<AppData> load() async => AppData.fromLiveJson(data.toJson());

  void failGate(int index, Object error) {
    while (gateErrors.length <= index) {
      gateErrors.add(null);
    }
    gateErrors[index] = error;
  }

  @override
  Future<void> save(AppData next) async {
    final index = gates.length;
    final gate = Completer<void>();
    gates.add(gate);
    await gate.future;
    final error = index < gateErrors.length ? gateErrors[index] : null;
    if (error != null) throw error;
    data = AppData.fromLiveJson(next.toJson());
    completedSaves++;
  }
}

class _MediaHarness extends StatefulWidget {
  final DataStore store;
  final double textScale;
  final double keyboardInset;
  final Future<String?> Function()? importBackup;

  const _MediaHarness({
    super.key,
    required this.store,
    this.textScale = 1.0,
    this.keyboardInset = 0,
    this.importBackup,
  });

  @override
  State<_MediaHarness> createState() => _MediaHarnessState();
}

class _MediaHarnessState extends State<_MediaHarness> {
  late double textScale = widget.textScale;
  late double keyboardInset = widget.keyboardInset;

  void updateMedia({double? textScale, double? keyboardInset}) {
    setState(() {
      this.textScale = textScale ?? this.textScale;
      this.keyboardInset = keyboardInset ?? this.keyboardInset;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: TextScaler.linear(textScale),
            viewInsets: media.viewInsets.copyWith(bottom: keyboardInset),
          ),
          child: child!,
        );
      },
      home: HomeScreen(store: widget.store, importBackup: widget.importBackup),
    );
  }
}

const String _plateA = 'AAA 111';
const String _plateB = 'BBB 222';
const String _plateC = 'CCC 333';
const String _canonA = 'AAA111';
const String _canonB = 'BBB222';
const String _canonC = 'CCC333';

CarData _carA() => CarData.fromJson(<String, dynamic>{
  'plate': _plateA,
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
});

CarData _carB() => CarData.fromJson(<String, dynamic>{
  'plate': _plateB,
  'odometerMiles': 4100,
  'odometerUpdated': '2026-04-02',
  'oil': <String, dynamic>{
    'lastChangeDate': '2026-02-10',
    'mileageAtChange': 3600,
  },
  'insurance': <String, dynamic>{
    'allowanceMiles': 7000,
    'periodStartMileage': 3000,
    'periodStart': '2026-02-01',
    'periodEnd': '2027-02-01',
  },
  'renewals': <String, dynamic>{'mot': '2027-03-01', 'permit': '2027-05-01'},
});

CarData _carC({int odometer = 2500}) => CarData.fromJson(<String, dynamic>{
  'plate': _plateC,
  'odometerMiles': odometer,
  'odometerUpdated': '2026-02-15',
  'oil': null,
  'insurance': null,
  'renewals': <String, dynamic>{'mot': null, 'permit': null},
});

CarData _blankCar(String plate) => CarData.blank(plate);

AppData _appData(List<CarData> cars, {String? selected, int revision = 1}) {
  final data = AppData(
    cars: cars,
    selected: selected ?? cars.first.canonicalPlate,
    dataRevision: revision,
  );
  data.validateInvariants();
  return data;
}

Future<GlobalKey<_MediaHarnessState>> _pumpHome(
  WidgetTester tester,
  DataStore store, {
  Size size = const Size(430, 932),
  double textScale = 1.0,
  double keyboardInset = 0,
  Future<String?> Function()? importBackup,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  final harnessKey = GlobalKey<_MediaHarnessState>();
  await tester.pumpWidget(
    _MediaHarness(
      key: harnessKey,
      store: store,
      textScale: textScale,
      keyboardInset: keyboardInset,
      importBackup: importBackup,
    ),
  );
  await tester.pumpAndSettle();
  return harnessKey;
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 60 && !condition(); i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  expect(condition(), isTrue);
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openSettings(WidgetTester tester) async {
  await _tapVisible(tester, find.byTooltip('Settings'));
}

Future<void> _tapSettingsTile(WidgetTester tester, String title) async {
  final tile = find.descendant(
    of: find.byType(Dialog),
    matching: find.text(title),
  );
  await _tapVisible(tester, tile);
}

Future<void> _openSettingsTile(WidgetTester tester, String title) async {
  await _openSettings(tester);
  await _tapSettingsTile(tester, title);
}

Future<void> _openPlatePage(WidgetTester tester) async {
  await _openSettingsTile(tester, 'Number plate');
}

Future<void> _closeSettings(WidgetTester tester) async {
  await tester.tap(find.text('Close'));
  await tester.pumpAndSettle();
}

Finder _inDialog(Finder finder) =>
    find.descendant(of: find.byType(Dialog), matching: finder);

Future<void> _openPlateMenu(
  WidgetTester tester,
  String plate,
  String action,
) async {
  final button = find.byTooltip('Options for $plate');
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
  await tester.tap(find.text(action));
  await tester.pumpAndSettle();
}

void _expectDialogTitle(WidgetTester tester, String expected) {
  final title = _inDialog(find.text(expected));
  expect(title, findsOneWidget);
  final text = tester.widget<Text>(title);
  expect(text.maxLines, 1);
  expect(text.softWrap, isFalse);
  expect(
    find.ancestor(of: title, matching: find.byType(FittedBox)),
    findsWidgets,
  );
}

Finder _rowFinder(String canonical) =>
    find.byKey(ValueKey('plate-row-$canonical'));

String _fieldText(WidgetTester tester, int index) =>
    tester.widget<TextField>(find.byType(TextField).at(index)).controller!.text;

void main() {
  group('Settings inputs tied to the selected plate', () {
    testWidgets(
      'dialog titles carry the selected plate and edits land on that car alone',
      (tester) async {
        final store = _MemoryStore(
          _appData(<CarData>[_carA(), _carB()], selected: _canonA),
        );
        await _pumpHome(tester, store);
        await _openSettings(tester);
        expect(_inDialog(find.text('AAA 111 · 2 cars')), findsOneWidget);

        await _tapSettingsTile(tester, 'Update reading');
        _expectDialogTitle(tester, 'Update reading · AAA 111');
        expect(_fieldText(tester, 0), '3200');
        await tester.enterText(find.byType(TextField), '3600');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(store.saveCalls, 1);
        expect(store.data.carWithCanonical(_canonA)!.odometerMiles, 3600);
        expect(store.data.carWithCanonical(_canonB)!.odometerMiles, 4100);

        await _openSettingsTile(tester, 'Oil change');
        _expectDialogTitle(tester, 'Oil change · AAA 111');
        expect(_fieldText(tester, 0), '20 / 01 / 2026');
        expect(_fieldText(tester, 1), '2500');
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        await _openSettingsTile(tester, 'Insurance allowance');
        _expectDialogTitle(tester, 'Insurance · AAA 111');
        expect(_fieldText(tester, 0), '6400');
        expect(_fieldText(tester, 1), '1500');
        expect(_fieldText(tester, 2), '01 / 01 / 2026');
        expect(_fieldText(tester, 3), '01 / 01 / 2027');
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        await _openSettingsTile(tester, 'Renewal dates');
        _expectDialogTitle(tester, 'Renewal dates · AAA 111');
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        await _openSettingsTile(tester, 'Your data');
        _expectDialogTitle(tester, 'Your data · AAA 111');
        await _closeSettings(tester);

        await _openPlatePage(tester);
        expect(find.text('Number plate · AAA 111'), findsOneWidget);
        await tester.tap(find.text(_plateB));
        await tester.pumpAndSettle();
        expect(find.text('Odometer'), findsOneWidget);
        expect(store.data.selected, _canonB);
        expect(store.data.carWithCanonical(_canonA)!.odometerMiles, 3600);
        expect(store.data.carWithCanonical(_canonB)!.odometerMiles, 4100);
        store.saveCalls = 0;

        await _openSettings(tester);
        expect(_inDialog(find.text('BBB 222 · 2 cars')), findsOneWidget);
        await _tapSettingsTile(tester, 'Oil change');
        _expectDialogTitle(tester, 'Oil change · BBB 222');
        expect(_fieldText(tester, 0), '10 / 02 / 2026');
        expect(_fieldText(tester, 1), '3600');
        await tester.enterText(find.byType(TextField).at(1), '3700');
        await tester.tap(find.text('Save oil change'));
        await tester.pumpAndSettle();
        expect(store.saveCalls, 1);
        expect(
          store.data.carWithCanonical(_canonB)!.oil!.mileageAtChange,
          3700,
        );
        expect(
          store.data.carWithCanonical(_canonA)!.oil!.mileageAtChange,
          2500,
        );
        expect(store.data.carWithCanonical(_canonA)!.odometerMiles, 3600);
        expect(
          store.data.carWithCanonical(_canonB)!.insurance!.allowanceMiles,
          7000,
        );

        await _openSettingsTile(tester, 'Insurance allowance');
        _expectDialogTitle(tester, 'Insurance · BBB 222');
        expect(_fieldText(tester, 0), '7000');
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        await _openSettingsTile(tester, 'Renewal dates');
        _expectDialogTitle(tester, 'Renewal dates · BBB 222');
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        await _openSettingsTile(tester, 'Your data');
        _expectDialogTitle(tester, 'Your data · BBB 222');
      },
    );

    testWidgets(
      'zero-odometer oil and insurance guidance names the selected plate',
      (tester) async {
        final blank = _blankCar(_plateC);
        final store = _MemoryStore(
          _appData(<CarData>[_carA(), blank], selected: _canonC),
        );
        await _pumpHome(tester, store);
        await _openSettingsTile(tester, 'Oil change');
        _expectDialogTitle(tester, 'Oil change · CCC 333');
        expect(_fieldText(tester, 1), '0');
        await tester.enterText(find.byType(TextField).at(1), '250');
        await tester.tap(find.text('Save oil change'));
        await tester.pump();
        expect(
          find.text(
            'Update the odometer reading first, then enter the oil-change mileage',
          ),
          findsOneWidget,
        );
        expect(_inDialog(find.text('Oil change · CCC 333')), findsOneWidget);
        expect(store.saveCalls, 0);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        await _openSettingsTile(tester, 'Insurance allowance');
        _expectDialogTitle(tester, 'Insurance · CCC 333');
        await tester.enterText(find.byType(TextField).at(0), '6400');
        await tester.enterText(find.byType(TextField).at(1), '250');
        await tester.tap(find.text('Save insurance'));
        await tester.pump();
        expect(
          find.text(
            'Update the odometer reading first, then enter the insurance start mileage',
          ),
          findsOneWidget,
        );
        expect(_inDialog(find.text('Insurance · CCC 333')), findsOneWidget);
        expect(store.saveCalls, 0);
      },
    );

    testWidgets(
      'failed save keeps the input dialog open with values and blocks duplicate submit',
      (tester) async {
        final store = _MemoryStore(_appData(<CarData>[_carA()]));
        await _pumpHome(tester, store);

        store.saveError = const FileSystemException(
          'Write failed',
          'C:\\secret\\data.json.tmp',
        );
        await _openSettingsTile(tester, 'Update reading');
        await tester.enterText(find.byType(TextField), '3700');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(
          find.text('Could not save your changes. Please try again.'),
          findsOneWidget,
        );
        expect(find.textContaining('secret'), findsNothing);
        expect(find.textContaining('Write failed'), findsNothing);
        expect(
          _inDialog(find.text('Update reading · AAA 111')),
          findsOneWidget,
        );
        expect(_fieldText(tester, 0), '3700');
        expect(store.data.selectedCar!.odometerMiles, 3200);
        store.saveError = null;
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(store.data.selectedCar!.odometerMiles, 3700);
        expect(store.saveCalls, 1);

        final gated = _GatedStore(_appData(<CarData>[_carA()]));
        await _pumpHome(tester, gated);
        await _openSettingsTile(tester, 'Update reading');
        await tester.enterText(find.byType(TextField), '3800');
        await tester.tap(find.text('Save'));
        await _pumpUntil(tester, () => gated.gates.length == 1);
        expect(
          _inDialog(find.text('Update reading · AAA 111')),
          findsOneWidget,
        );
        await tester.tap(find.text('Save'), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 50));
        expect(gated.gates.length, 1);
        gated.gates[0].complete();
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(gated.completedSaves, 1);
        expect(gated.data.selectedCar!.odometerMiles, 3800);
      },
    );

    testWidgets(
      'stale revision form is refused with a clear message and keeps its value',
      (tester) async {
        final gated = _GatedStore(_appData(<CarData>[_carA()]));
        await _pumpHome(tester, gated);

        await _openPlatePage(tester);
        await tester.enterText(find.byType(TextField), 'new 12');
        await tester.pump();
        await tester.tap(find.text('Add'));
        await _pumpUntil(tester, () => gated.gates.length == 1);

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.text('Choose a setting'), findsOneWidget);
        await _closeSettings(tester);

        await _openSettingsTile(tester, 'Update reading');
        _expectDialogTitle(tester, 'Update reading · AAA 111');
        await tester.enterText(find.byType(TextField), '3500');
        await tester.pump();

        gated.gates[0].complete();
        await tester.pumpAndSettle();
        expect(gated.data.cars.length, 2);
        expect(gated.data.dataRevision, 2);
        expect(
          _inDialog(find.text('Update reading · AAA 111')),
          findsOneWidget,
        );

        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'This car changed in the meantime. Close this form and try again.',
          ),
          findsOneWidget,
        );
        expect(
          _inDialog(find.text('Update reading · AAA 111')),
          findsOneWidget,
        );
        expect(_fieldText(tester, 0), '3500');
        expect(gated.data.carWithCanonical(_canonA)!.odometerMiles, 3200);
        expect(gated.completedSaves, 1);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await _openSettingsTile(tester, 'Update reading');
        await tester.enterText(find.byType(TextField), '3500');
        await tester.tap(find.text('Save'));
        await _pumpUntil(tester, () => gated.gates.length == 2);
        gated.gates[1].complete();
        await tester.pumpAndSettle();
        expect(gated.data.carWithCanonical(_canonA)!.odometerMiles, 3500);
      },
    );
  });

  group('Number plate page', () {
    testWidgets(
      'rows draw yellow plates, mark Current and expose separate 48dp controls',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final store = _MemoryStore(
          _appData(<CarData>[_carA(), _carB()], selected: _canonA),
        );
        await _pumpHome(tester, store);
        await _openPlatePage(tester);
        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Number plate · AAA 111'), findsOneWidget);
        expect(find.byType(BackButton), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter != null &&
                widget.painter.runtimeType.toString() == '_UnionJackPainter',
          ),
          findsNWidgets(2),
        );
        expect(find.text('Current'), findsOneWidget);
        expect(find.byType(Dismissible), findsNothing);
        expect(find.byType(ReorderableListView), findsNothing);

        final currentRow = tester.getSemantics(
          find.bySemanticsLabel('AAA 111, Current, tap to select'),
        );
        expect(
          currentRow,
          isSemantics(
            label: 'AAA 111, Current, tap to select',
            isButton: true,
            hasTapAction: true,
          ),
        );
        final otherRow = tester.getSemantics(
          find.bySemanticsLabel('BBB 222, Not current, tap to select'),
        );
        expect(
          otherRow,
          isSemantics(
            label: 'BBB 222, Not current, tap to select',
            isButton: true,
            hasTapAction: true,
          ),
        );

        for (final plate in <String>[_plateA, _plateB]) {
          final button = find.byTooltip('Options for $plate');
          expect(button, findsOneWidget);
          expect(tester.getSize(button), const Size(48, 48));
          expect(
            tester.getSemantics(button),
            isSemantics(
              label: 'Options for $plate',
              isButton: true,
              hasTapAction: true,
            ),
          );
        }
        await _openPlateMenu(tester, _plateB, 'Correct plate');
        expect(find.text('Correct plate · BBB 222'), findsOneWidget);
        expect(
          find.text(
            'The data stays with this car. To add a genuinely new plate, use Add from the plate list.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        semantics.dispose();
      },
    );

    testWidgets(
      'Add saves then clears with focus, Enter adds, and repeated presses are idempotent',
      (tester) async {
        final gated = _GatedStore(
          _appData(<CarData>[_carA(), _carB()], selected: _canonA),
        );
        await _pumpHome(tester, gated);
        await _openPlatePage(tester);
        final field = find.byType(TextField);
        await tester.enterText(field, 'x');
        await tester.pump();
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
        expect(
          find.text('Plate must be 2 to 7 characters, up to 8 with a space'),
          findsOneWidget,
        );

        await tester.enterText(field, 'new 12');
        await tester.pump();
        expect(_fieldText(tester, 0), 'NEW 12');

        await tester.testTextInput.receiveAction(TextInputAction.done);
        await _pumpUntil(tester, () => gated.gates.length == 1);
        expect(_fieldText(tester, 0), 'NEW 12');
        expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.tap(find.text('Add'), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 50));
        expect(gated.gates.length, 1);

        gated.gates[0].complete();
        await tester.pumpAndSettle();
        expect(gated.completedSaves, 1);
        expect(gated.data.cars.map((c) => c.plate).toList(), <String>[
          _plateA,
          _plateB,
          'NEW 12',
        ]);
        expect(gated.data.selected, _canonA);
        expect(_fieldText(tester, 0), isEmpty);
        expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
        expect(find.text('Current'), findsOneWidget);
        expect(find.text('Added NEW 12'), findsOneWidget);
        expect(find.byKey(const Key('plate-add-confirmation')), findsOneWidget);
        final row = tester.widget<Container>(_rowFinder('NEW12'));
        final rowDecoration = row.decoration! as BoxDecoration;
        expect(rowDecoration.color, const Color(0xffe8f0fe));

        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump(const Duration(milliseconds: 50));
        expect(gated.gates.length, 1);
      },
    );

    testWidgets(
      'typing during a pending Add is kept instead of being cleared',
      (tester) async {
        final gated = _GatedStore(
          _appData(<CarData>[_carA(), _carB()], selected: _canonA),
        );
        await _pumpHome(tester, gated);
        await _openPlatePage(tester);
        final field = find.byType(TextField);
        await tester.enterText(field, 'new 12');
        await tester.pump();
        await tester.tap(find.text('Add'));
        await _pumpUntil(tester, () => gated.gates.length == 1);
        await tester.enterText(field, 'xyz 34');
        await tester.pump();

        gated.gates[0].complete();
        await tester.pumpAndSettle();
        expect(gated.data.cars.map((c) => c.plate).toList(), <String>[
          _plateA,
          _plateB,
          'NEW 12',
        ]);
        expect(_fieldText(tester, 0), 'XYZ 34');
        expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      },
    );

    testWidgets(
      'small screen and keyboard keep a declared list height and fixed confirmation without overflow',
      (tester) async {
        final harnessKey = await _pumpHome(
          tester,
          _MemoryStore(
            _appData(<CarData>[_carA(), _carB()], selected: _canonA),
          ),
          size: const Size(320, 300),
          textScale: 2.0,
        );
        await _openPlatePage(tester);
        expect(find.byType(Dialog), findsNothing);
        expect(tester.takeException(), isNull);

        harnessKey.currentState!.updateMedia(keyboardInset: 120);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final list = find.byKey(const Key('plate-list'));
        expect(list, findsOneWidget);
        expect(tester.getSize(list).height, greaterThanOrEqualTo(96.0));
        expect(find.text('AAA 111 · 2 cars'), findsNothing);

        final field = find.byType(TextField);
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.enterText(field, 'new 12');
        await tester.pump();
        final add = find.text('Add');
        await tester.ensureVisible(add);
        await tester.pumpAndSettle();
        await tester.tap(add);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Added NEW 12'), findsOneWidget);
        expect(find.byKey(const Key('plate-list')), findsOneWidget);
      },
    );

    testWidgets(
      'Add does not switch selection and tapping a plate returns home with order fixed',
      (tester) async {
        final store = _MemoryStore(
          _appData(<CarData>[_carA(), _carB()], selected: _canonA),
        );
        await _pumpHome(tester, store);
        await _openPlatePage(tester);
        await tester.enterText(find.byType(TextField), 'ccc 333');
        await tester.pump();
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();
        expect(store.data.cars.map((c) => c.plate).toList(), <String>[
          _plateA,
          _plateB,
          _plateC,
        ]);
        expect(store.data.selected, _canonA);
        expect(find.text('Number plate · AAA 111'), findsOneWidget);
        expect(find.text('Current'), findsOneWidget);
        final revisionAfterAdd = store.data.dataRevision;

        await tester.tap(find.text(_plateC));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Number plate'), findsNothing);
        expect(find.text('Odometer'), findsOneWidget);
        expect(find.text(_plateC), findsOneWidget);
        expect(store.data.selected, _canonC);
        expect(store.data.cars.map((c) => c.plate).toList(), <String>[
          _plateA,
          _plateB,
          _plateC,
        ]);
        expect(store.data.dataRevision, revisionAfterAdd);
      },
    );

    testWidgets(
      'correction dialog targets its plate, allows display-only change without revision bump and refuses collisions',
      (tester) async {
        final store = _MemoryStore(
          _appData(<CarData>[_carA(), _carB()], selected: _canonA),
        );
        await _pumpHome(tester, store);
        await _openPlatePage(tester);
        final beforeRevision = store.data.dataRevision;

        await _openPlateMenu(tester, _plateB, 'Correct plate');
        _expectDialogTitle(tester, 'Correct plate · BBB 222');
        final field = _inDialog(find.byType(TextField));
        expect(tester.widget<TextField>(field).controller!.text, _plateB);
        expect(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.byWidgetPredicate(
              (widget) => widget is Text && widget.data == _plateB,
            ),
          ),
          findsOneWidget,
        );
        expect(find.text('No change'), findsOneWidget);
        await tester.tap(find.text('Save'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(store.saveCalls, 0);
        expect(find.text('Correct plate · BBB 222'), findsOneWidget);

        await tester.enterText(field, 'bbb222');
        await tester.pump();
        expect(tester.widget<TextField>(field).controller!.text, 'BBB222');
        expect(find.text('No change'), findsNothing);
        expect(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.byWidgetPredicate(
              (widget) => widget is Text && widget.data == 'BBB222',
            ),
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Number plate · AAA 111'), findsOneWidget);
        expect(store.saveCalls, 1);
        expect(store.data.dataRevision, beforeRevision);
        expect(store.data.cars.map((c) => c.plate).toList(), <String>[
          _plateA,
          'BBB222',
        ]);
        expect(store.data.selected, _canonA);
        expect(find.text('Current'), findsOneWidget);

        await _openPlateMenu(tester, 'BBB222', 'Correct plate');
        _expectDialogTitle(tester, 'Correct plate · BBB222');
        final collisionField = _inDialog(find.byType(TextField));
        await tester.enterText(collisionField, 'aaa111');
        await tester.pump();
        expect(find.text('This plate is already added'), findsOneWidget);
        await tester.tap(find.text('Save'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(store.saveCalls, 1);
        await tester.enterText(collisionField, 'bad-1');
        await tester.pump();
        expect(
          find.text('Use only Latin letters, digits and one space'),
          findsOneWidget,
        );
        await tester.enterText(collisionField, 'x');
        await tester.pump();
        expect(
          find.text('Plate must be 2 to 7 characters, up to 8 with a space'),
          findsOneWidget,
        );
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        await _openPlateMenu(tester, _plateA, 'Correct plate');
        _expectDialogTitle(tester, 'Correct plate · AAA 111');
        await tester.enterText(_inDialog(find.byType(TextField)), 'new 12');
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Number plate · NEW 12'), findsOneWidget);
        expect(store.data.selected, 'NEW12');
        expect(store.data.dataRevision, beforeRevision + 1);
        expect(store.data.cars.map((c) => c.plate).toList(), <String>[
          'NEW 12',
          'BBB222',
        ]);
        expect(store.data.carWithCanonical('NEW12')!.odometerMiles, 3200);
      },
    );

    testWidgets(
      'correction execution failure keeps the dialog open with input and error',
      (tester) async {
        final store = _MemoryStore(_appData(<CarData>[_carB()]));
        await _pumpHome(tester, store);
        await _openPlatePage(tester);
        await _openPlateMenu(tester, _plateB, 'Correct plate');
        store.saveError = const FileSystemException('disk');
        await tester.enterText(_inDialog(find.byType(TextField)), 'new 12');
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(
          find.text('Could not save your changes. Please try again.'),
          findsOneWidget,
        );
        expect(find.text('Correct plate · BBB 222'), findsOneWidget);
        expect(
          tester
              .widget<TextField>(_inDialog(find.byType(TextField)))
              .controller!
              .text,
          'NEW 12',
        );
        expect(store.saveCalls, 0);
        expect(store.data.cars.single.plate, _plateB);
      },
    );

    testWidgets(
      'deletion confirmation targets its plate, shows figures and Cancel changes nothing',
      (tester) async {
        final store = _MemoryStore(
          _appData(<CarData>[_carA(), _carB()], selected: _canonA),
        );
        await _pumpHome(tester, store);
        await _openPlatePage(tester);
        await _openPlateMenu(tester, _plateB, 'Delete plate');
        _expectDialogTitle(tester, 'Delete plate · BBB 222');
        expect(find.text('Delete BBB 222?'), findsOneWidget);
        expect(
          find.text('All figures for this plate will be deleted.'),
          findsOneWidget,
        );
        expect(find.text('4,100 miles'), findsOneWidget);
        expect(find.text('3,600 miles on 10/02/2026'), findsOneWidget);
        expect(
          find.text('7,000 miles from 01/02/2026 to 01/02/2027'),
          findsOneWidget,
        );
        expect(find.text('01/03/2027'), findsOneWidget);
        expect(find.text('01/05/2027'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(store.saveCalls, 0);
        expect(store.data.cars.length, 2);
        expect(find.text('Number plate · AAA 111'), findsOneWidget);

        await _openPlateMenu(tester, _plateB, 'Delete plate');
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(store.saveCalls, 1);
        expect(store.data.cars.map((c) => c.plate).toList(), <String>[_plateA]);
        expect(store.data.selected, _canonA);
        expect(find.text('Number plate · AAA 111'), findsOneWidget);
        expect(find.text(_plateB), findsNothing);
      },
    );

    testWidgets(
      'deleting selected cars moves Current next then previous then zero with announcements',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final announcements = <Object?>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockDecodedMessageHandler<Object?>(
              SystemChannels.accessibility,
              (message) async {
                announcements.add(message);
                return null;
              },
            );
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockDecodedMessageHandler<Object?>(
                SystemChannels.accessibility,
                null,
              );
        });
        final store = _MemoryStore(
          _appData(<CarData>[_carA(), _carB(), _carC()], selected: _canonB),
        );
        await _pumpHome(tester, store);
        await _openPlatePage(tester);
        expect(find.text('Number plate · BBB 222'), findsOneWidget);

        await _openPlateMenu(tester, _plateB, 'Delete plate');
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(store.data.cars.map((c) => c.plate).toList(), <String>[
          _plateA,
          _plateC,
        ]);
        expect(store.data.selected, _canonC);
        expect(find.text('Number plate · CCC 333'), findsOneWidget);
        expect(find.text('Current'), findsOneWidget);
        expect(
          find.bySemanticsLabel('CCC 333, Current, tap to select'),
          findsOneWidget,
        );
        expect(
          announcements.any((a) => a.toString().contains('CCC 333')),
          isTrue,
        );

        await _openPlateMenu(tester, _plateC, 'Delete plate');
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(store.data.cars.map((c) => c.plate).toList(), <String>[_plateA]);
        expect(store.data.selected, _canonA);
        expect(find.text('Number plate · CCC 333'), findsNothing);
        expect(find.text('Number plate · AAA 111'), findsOneWidget);
        expect(
          announcements.any((a) => a.toString().contains('AAA 111')),
          isTrue,
        );

        await _openPlateMenu(tester, _plateA, 'Delete plate');
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(store.data.cars, isEmpty);
        expect(store.data.selected, isNull);
        expect(find.text('Number plate'), findsOneWidget);
        expect(find.byType(BackButton), findsNothing);
        expect(find.text('Restore from backup'), findsOneWidget);
        expect(find.text('Add'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Number plate'), findsOneWidget);
        expect(find.byType(BackButton), findsNothing);
        expect(store.data.cars, isEmpty);
        semantics.dispose();
      },
    );

    testWidgets(
      'deletion verifies dataRevision at execution and repeats confirmation when advanced',
      (tester) async {
        final gated = _GatedStore(
          _appData(<CarData>[_carA(), _carB()], selected: _canonA),
        );
        await _pumpHome(tester, gated);
        await _openPlatePage(tester);
        await tester.enterText(find.byType(TextField), 'ccc 333');
        await tester.pump();
        await tester.tap(find.text('Add'));
        await _pumpUntil(tester, () => gated.gates.length == 1);

        await _openPlateMenu(tester, _plateB, 'Delete plate');
        expect(find.text('Delete plate · BBB 222'), findsOneWidget);
        await tester.tap(find.text('Delete'));
        await tester.pump(const Duration(milliseconds: 50));
        expect(gated.gates.length, 1);

        gated.gates[0].complete();
        await tester.pumpAndSettle();
        expect(gated.data.cars.map((c) => c.plate).toList(), <String>[
          _plateA,
          _plateB,
          _plateC,
        ]);
        expect(gated.data.dataRevision, 2);
        expect(
          find.text('This car changed. Review the confirmation and try again.'),
          findsOneWidget,
        );
        expect(find.text('Delete plate · BBB 222'), findsOneWidget);
        expect(gated.gates.length, 1);

        await tester.tap(find.text('Delete'));
        await _pumpUntil(tester, () => gated.gates.length == 2);
        gated.gates[1].complete();
        await tester.pumpAndSettle();
        expect(gated.data.cars.map((c) => c.plate).toList(), <String>[
          _plateA,
          _plateC,
        ]);
        expect(gated.data.selected, _canonA);
        expect(find.text('Delete plate · BBB 222'), findsNothing);
        expect(find.text('Number plate · AAA 111'), findsOneWidget);
        expect(gated.completedSaves, 2);
      },
    );
  });

  group('Top-card car switching', () {
    testWidgets(
      'single car slot is not a switch control; multi-car slot is 48dp with semantics and chevron without layout shift',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final storeOne = _MemoryStore(_appData(<CarData>[_carA()]));
        await _pumpHome(tester, storeOne);
        final oneCardRect = tester.getRect(
          find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter != null &&
                widget.painter.runtimeType.toString() ==
                    '_OdometerBackdropPainter',
          ),
        );
        final oneHeading = tester.getRect(find.text('Odometer'));
        final oneOil = tester.getRect(find.text('Oil change'));
        expect(find.byKey(const Key('odometer-plate-switch')), findsNothing);
        expect(find.byIcon(Icons.expand_more_rounded), findsNothing);
        await tester.tap(find.text(_plateA));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);

        await _pumpHome(
          tester,
          _MemoryStore(
            _appData(<CarData>[_carA(), _carB()], selected: _canonA),
          ),
        );
        final twoCardRect = tester.getRect(
          find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter != null &&
                widget.painter.runtimeType.toString() ==
                    '_OdometerBackdropPainter',
          ),
        );
        final twoHeading = tester.getRect(find.text('Odometer'));
        final twoOil = tester.getRect(find.text('Oil change'));
        expect(twoCardRect, oneCardRect);
        expect(twoHeading, oneHeading);
        expect(twoOil, oneOil);

        final switchControl = find.byKey(const Key('odometer-plate-switch'));
        expect(switchControl, findsOneWidget);
        final size = tester.getSize(switchControl);
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
        expect(
          tester.getSemantics(switchControl),
          isSemantics(
            label: 'Current plate AAA 111. Tap to choose another car',
            isButton: true,
            hasTapAction: true,
          ),
        );
        expect(find.bySemanticsLabel('AAA 111'), findsNothing);
        expect(find.byIcon(Icons.expand_more_rounded), findsOneWidget);
        expect(
          find.ancestor(
            of: find.byIcon(Icons.expand_more_rounded),
            matching: find.byKey(const Key('odometer-plate-switch')),
          ),
          findsNothing,
        );
        semantics.dispose();
      },
    );

    testWidgets(
      'chooser lists cars in order, marks Current, switches and closes while preserving scroll and expansion',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final store = _MemoryStore(
          _appData(<CarData>[_carA(), _carB(), _carC()], selected: _canonA),
        );
        await _pumpHome(tester, store, size: const Size(430, 700));
        await tester.tap(find.byTooltip('Expand details').first);
        await tester.pumpAndSettle();
        expect(find.text('Last change 20/01/2026'), findsOneWidget);
        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -20),
        );
        await tester.pumpAndSettle();
        final homeScroll = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        final offsetBefore = homeScroll.position.pixels;
        expect(offsetBefore, greaterThan(0));

        await tester.tap(find.byKey(const Key('odometer-plate-switch')));
        await tester.pumpAndSettle();
        expect(find.text('Choose car'), findsOneWidget);
        final rowsInDialog = <String>[_plateA, _plateB, _plateC];
        final positions = <double>[];
        for (final plate in rowsInDialog) {
          final text = _inDialog(find.text(plate));
          expect(text, findsOneWidget);
          positions.add(tester.getTopLeft(text).dy);
        }
        expect(positions[1], greaterThan(positions[0]));
        expect(positions[2], greaterThan(positions[1]));
        expect(_inDialog(find.text('Current')), findsOneWidget);
        expect(
          tester.getSemantics(
            find.bySemanticsLabel('AAA 111, Current, tap to switch'),
          ),
          isSemantics(
            label: 'AAA 111, Current, tap to switch',
            isButton: true,
            hasTapAction: true,
          ),
        );
        expect(
          find.bySemanticsLabel('BBB 222, Not current, tap to switch'),
          findsOneWidget,
        );

        await tester.tap(_inDialog(find.text(_plateB)));
        await tester.pumpAndSettle();
        expect(find.text('Choose car'), findsNothing);
        expect(find.text('Odometer'), findsOneWidget);
        expect(find.text(_plateB), findsOneWidget);
        expect(store.data.selected, _canonB);
        expect(store.data.dataRevision, 1);
        expect(find.text('Last change 10/02/2026'), findsOneWidget);
        final scrollAfter = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        expect(scrollAfter.position.pixels, closeTo(offsetBefore, 0.1));
        expect(find.byType(PageView), findsNothing);
        expect(find.byType(Dismissible), findsNothing);
        semantics.dispose();
      },
    );

    testWidgets(
      'failed switch returns to saved selection with a notice naming both plates',
      (tester) async {
        final gated = _GatedStore(
          _appData(<CarData>[_carA(), _carB()], selected: _canonA),
        );
        await _pumpHome(tester, gated);
        await tester.tap(find.byKey(const Key('odometer-plate-switch')));
        await tester.pumpAndSettle();
        await tester.tap(_inDialog(find.text(_plateB)));
        await tester.pumpAndSettle();
        await _pumpUntil(tester, () => gated.gates.length == 1);
        expect(find.text(_plateB), findsOneWidget);
        gated.failGate(0, StateError('write failed'));
        gated.gates[0].complete();
        await tester.pumpAndSettle();
        expect(find.text(_plateA), findsOneWidget);
        expect(find.text(_plateB), findsNothing);
        expect(
          find.text('Could not switch to BBB 222. Showing AAA 111.'),
          findsOneWidget,
        );
        expect(gated.data.selected, _canonA);
      },
    );

    testWidgets(
      'only the latest switch request may roll back and failure notices name the two plates',
      (tester) async {
        final gated = _GatedStore(
          _appData(<CarData>[_carA(), _carB(), _carC()], selected: _canonA),
        );
        await _pumpHome(tester, gated);
        await tester.tap(find.byKey(const Key('odometer-plate-switch')));
        await tester.pumpAndSettle();
        await tester.tap(_inDialog(find.text(_plateB)));
        await tester.pumpAndSettle();
        await _pumpUntil(tester, () => gated.gates.length == 1);
        expect(find.text(_plateB), findsOneWidget);

        await tester.tap(find.byKey(const Key('odometer-plate-switch')));
        await tester.pumpAndSettle();
        expect(_inDialog(find.text('Current')), findsOneWidget);
        await tester.tap(_inDialog(find.text(_plateC)));
        await tester.pumpAndSettle();
        expect(find.text(_plateC), findsOneWidget);

        gated.failGate(0, StateError('first write failed'));
        gated.gates[0].complete();
        await _pumpUntil(tester, () => gated.gates.length == 2);
        expect(find.text(_plateC), findsOneWidget);
        expect(
          find.textContaining('Could not switch to BBB 222'),
          findsNothing,
        );

        gated.failGate(1, StateError('second write failed'));
        gated.gates[1].complete();
        await tester.pumpAndSettle();
        expect(find.text(_plateA), findsOneWidget);
        expect(
          find.text('Could not switch to CCC 333. Showing AAA 111.'),
          findsOneWidget,
        );
        expect(gated.data.selected, _canonA);
        expect(gated.completedSaves, 0);
      },
    );

    testWidgets(
      'an open input dialog stays bound to its captured plate when a switch fails underneath it',
      (tester) async {
        final gated = _GatedStore(
          _appData(<CarData>[_carA(), _carB()], selected: _canonA),
        );
        await _pumpHome(tester, gated);
        await tester.tap(find.byKey(const Key('odometer-plate-switch')));
        await tester.pumpAndSettle();
        await tester.tap(_inDialog(find.text(_plateB)));
        await tester.pumpAndSettle();
        await _pumpUntil(tester, () => gated.gates.length == 1);

        await _openSettingsTile(tester, 'Update reading');
        _expectDialogTitle(tester, 'Update reading · BBB 222');
        await tester.enterText(find.byType(TextField), '4500');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(gated.gates.length, 1);

        gated.failGate(0, StateError('switch failed'));
        gated.gates[0].complete();
        await _pumpUntil(tester, () => gated.gates.length == 2);
        expect(
          _inDialog(find.text('Update reading · BBB 222')),
          findsOneWidget,
        );
        expect(_fieldText(tester, 0), '4500');
        expect(
          find.text('Could not switch to BBB 222. Showing AAA 111.'),
          findsOneWidget,
        );
        expect(find.text(_plateA), findsOneWidget);

        gated.gates[1].complete();
        await tester.pumpAndSettle();
        expect(find.text('Update reading · BBB 222'), findsNothing);
        expect(gated.data.selected, _canonA);
        expect(gated.data.carWithCanonical(_canonA)!.odometerMiles, 3200);
        expect(gated.data.carWithCanonical(_canonB)!.odometerMiles, 4500);
        expect(gated.completedSaves, 1);
      },
    );

    testWidgets(
      'edit opened for A saves to A after saved selection moves to B',
      (tester) async {
        final gated = _GatedStore(
          _appData(<CarData>[_carA(), _carB()], selected: _canonA),
        );
        await _pumpHome(tester, gated);

        await tester.tap(find.byKey(const Key('odometer-plate-switch')));
        await tester.pumpAndSettle();
        await tester.tap(_inDialog(find.text(_plateB)));
        await tester.pumpAndSettle();
        await _pumpUntil(tester, () => gated.gates.length == 1);
        expect(find.text(_plateB), findsOneWidget);

        // Queue a return to A while B's switch is still in flight.
        await tester.tap(find.byKey(const Key('odometer-plate-switch')));
        await tester.pumpAndSettle();
        expect(_inDialog(find.text('Current')), findsOneWidget);
        await tester.tap(_inDialog(find.text(_plateA)));
        await tester.pumpAndSettle();
        expect(find.text(_plateA), findsOneWidget);

        await _openSettingsTile(tester, 'Update reading');
        _expectDialogTitle(tester, 'Update reading · AAA 111');
        await tester.enterText(find.byType(TextField), '3500');
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pump();
        expect(gated.gates.length, 1);

        // B's switch completes first, so the saved selection becomes B.
        gated.gates[0].complete();
        await _pumpUntil(tester, () => gated.gates.length == 2);
        expect(gated.data.selected, _canonB);
        expect(_inDialog(find.text('Update reading · AAA 111')), findsOneWidget);

        // The queued switch back to A fails; selection stays B and the dialog
        // remains open with the user's value.
        gated.failGate(1, StateError('switch failed'));
        gated.gates[1].complete();
        await _pumpUntil(tester, () => gated.gates.length == 3);
        expect(
          find.text('Could not switch to AAA 111. Showing BBB 222.'),
          findsOneWidget,
        );
        expect(
          _inDialog(find.text('Update reading · AAA 111')),
          findsOneWidget,
        );
        expect(_fieldText(tester, 0), '3500');

        // The edit is still written to the plate it was opened for.
        gated.gates[2].complete();
        await tester.pumpAndSettle();
        expect(gated.data.selected, _canonB);
        expect(gated.data.carWithCanonical(_canonA)!.odometerMiles, 3500);
        expect(gated.data.carWithCanonical(_canonB)!.odometerMiles, 4100);
        expect(find.text('Update reading · AAA 111'), findsNothing);
        expect(find.text(_plateB), findsOneWidget);
      },
    );

    testWidgets(
      'choosing a plate in Settings returns home and preserves scroll and expanded state',
      (tester) async {
        final store = _MemoryStore(
          _appData(<CarData>[_carA(), _carB()], selected: _canonA),
        );
        await _pumpHome(tester, store, size: const Size(430, 700));
        await tester.tap(find.byTooltip('Expand details').first);
        await tester.pumpAndSettle();
        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -120),
        );
        await tester.pumpAndSettle();
        final scroll = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        final offsetBefore = scroll.position.pixels;
        expect(offsetBefore, greaterThan(0));
        expect(find.text('Last change 20/01/2026'), findsOneWidget);

        await _openPlatePage(tester);
        await tester.tap(find.text(_plateB));
        await tester.pumpAndSettle();
        expect(find.text('Number plate'), findsNothing);
        expect(find.text('Odometer'), findsOneWidget);
        expect(find.text(_plateB), findsOneWidget);
        expect(store.data.selected, _canonB);
        expect(find.text('Last change 10/02/2026'), findsOneWidget);
        final scrollAfter = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        expect(scrollAfter.position.pixels, closeTo(offsetBefore, 1.0));
      },
    );
  });
}
