import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/data.dart';
import 'package:mycar/home_screen.dart';

class _MemoryStore extends DataStore {
  _MemoryStore(this.data) : super(Directory.systemTemp);

  AppData data;

  @override
  Future<AppData> load() async => AppData.fromLiveJson(data.toJson());

  @override
  Future<void> save(AppData next) async {
    data = AppData.fromLiveJson(next.toJson());
  }
}

AppData _syntheticData() => AppData.single(
      CarData.fromJson(<String, dynamic>{
        'plate': 'TST 101',
        'odometerMiles': 3200,
        'odometerUpdated': '2026-03-01',
        'oil': <String, dynamic>{
          'lastChangeDate': '2026-01-20',
          'mileageAtChange': 2500,
        },
        'insurance': <String, dynamic>{
          'allowanceMiles': 6000,
          'periodStartMileage': 2000,
          'periodStart': '2026-01-01',
          'periodEnd': '2027-01-01',
        },
        'renewals': <String, dynamic>{'mot': '2027-02-01', 'permit': null},
      }),
      dataRevision: 1,
    );

void _setView(WidgetTester tester) {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _pumpHome(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(home: HomeScreen(store: _MemoryStore(_syntheticData()))),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

double _relativeLuminance(Color color) {
  final argb = color.toARGB32();
  double linear(int component) {
    final c = component / 255.0;
    return c <= 0.04045
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * linear((argb >> 16) & 0xff) +
      0.7152 * linear((argb >> 8) & 0xff) +
      0.0722 * linear(argb & 0xff);
}

Color _compositeOver(Color foreground, Color background) {
  final fg = foreground.toARGB32();
  final bg = background.toARGB32();
  final alpha = ((fg >> 24) & 0xff) / 255.0;
  int blend(int f, int b) => (f * alpha + b * (1 - alpha)).round();
  return Color.fromARGB(
    255,
    blend((fg >> 16) & 0xff, (bg >> 16) & 0xff),
    blend((fg >> 8) & 0xff, (bg >> 8) & 0xff),
    blend(fg & 0xff, bg & 0xff),
  );
}

double _contrastRatio(Color first, Color second) {
  final a = _relativeLuminance(first);
  final b = _relativeLuminance(second);
  final lighter = math.max(a, b);
  final darker = math.min(a, b);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  testWidgets(
    'card expand controls expose 48dp tooltips and button semantics',
    (tester) async {
      _setView(tester);
      final semantics = tester.ensureSemantics();
      await _pumpHome(tester);

      final expand = find.byTooltip('Expand details');
      expect(expand, findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        expect(tester.getSize(expand.at(i)), const Size(48, 48));
        expect(
          tester.getSemantics(expand.at(i)),
          isSemantics(
            label: 'Expand details',
            isButton: true,
            hasTapAction: true,
          ),
        );
      }

      await tester.tap(expand.first);
      await tester.pumpAndSettle();
      expect(find.text('Last change 20/01/2026'), findsOneWidget);

      final collapse = find.byTooltip('Collapse details');
      expect(collapse, findsOneWidget);
      expect(tester.getSize(collapse), const Size(48, 48));
      expect(
        tester.getSemantics(collapse),
        isSemantics(
          label: 'Collapse details',
          isButton: true,
          hasTapAction: true,
        ),
      );
      expect(find.byTooltip('Expand details'), findsOneWidget);

      await tester.tap(collapse);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Expand details'), findsNWidgets(2));
      expect(find.byTooltip('Collapse details'), findsNothing);

      await tester.tap(find.byTooltip('Expand details').last);
      await tester.pumpAndSettle();
      expect(find.text('Limit at 8,000 miles'), findsOneWidget);
      expect(find.byTooltip('Collapse details'), findsOneWidget);
      semantics.dispose();
    },
  );

  testWidgets('settings, card menu and date-clear targets are at least 48dp', (
    tester,
  ) async {
    _setView(tester);
    final semantics = tester.ensureSemantics();
    await _pumpHome(tester);

    void expectButton(Finder finder, String label) {
      expect(finder, findsOneWidget);
      final size = tester.getSize(finder);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(
        tester.getSemantics(finder),
        isSemantics(label: label, isButton: true, hasTapAction: true),
      );
    }

    expectButton(find.byTooltip('Settings'), 'Settings');
    expect(find.byTooltip('Oil change'), findsNothing);
    expect(find.byTooltip('Insurance allowance'), findsNothing);
    // The center car plate is shown on the top card, never as a Settings copy.
    expect(find.text('TST 101'), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final settingsDialog = find.byType(Dialog);
    expect(
      find.descendant(of: settingsDialog, matching: find.text('Oil change')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: settingsDialog,
        matching: find.text('Insurance allowance'),
      ),
      findsOneWidget,
    );
    await _tapVisible(
      tester,
      find.descendant(of: settingsDialog, matching: find.text('Oil change')),
    );
    expect(find.text('Save oil change'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await _tapVisible(
      tester,
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Insurance allowance'),
      ),
    );
    expect(find.text('Save insurance'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text('Renewal dates'));

    final clear = find.byTooltip('Clear date');
    expect(clear, findsOneWidget);
    expect(tester.getSize(clear), const Size(48, 48));
    expect(
      tester.getSemantics(clear),
      isSemantics(label: 'Clear date', isButton: true, hasTapAction: true),
    );

    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Clear date'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      isEmpty,
    );
    semantics.dispose();
  });

  testWidgets('premium dialog buttons expose button semantics and labels', (
    tester,
  ) async {
    _setView(tester);
    final semantics = tester.ensureSemantics();
    await _pumpHome(tester);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text('Update reading'));

    final save = find.bySemanticsLabel('Save');
    expect(save, findsOneWidget);
    expect(
      tester.getSemantics(save),
      isSemantics(label: 'Save', isButton: true, hasTapAction: true),
    );
    final cancel = find.bySemanticsLabel('Cancel');
    expect(cancel, findsOneWidget);
    expect(
      tester.getSemantics(cancel),
      isSemantics(label: 'Cancel', isButton: true, hasTapAction: true),
    );

    await tester.enterText(find.byType(TextField), '4000');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('4,000'), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text('Your data'));

    final download = find.bySemanticsLabel('Download backup');
    expect(download, findsOneWidget);
    expect(
      tester.getSemantics(download),
      isSemantics(label: 'Download backup', isButton: true, hasTapAction: true),
    );
    final restore = find.bySemanticsLabel('Restore from backup');
    expect(restore, findsOneWidget);
    expect(
      tester.getSemantics(restore),
      isSemantics(
        label: 'Restore from backup',
        isButton: true,
        hasTapAction: true,
      ),
    );
    final close = find.bySemanticsLabel('Close');
    expect(close, findsOneWidget);
    expect(
      tester.getSemantics(close),
      isSemantics(label: 'Close', isButton: true, hasTapAction: true),
    );
    semantics.dispose();
  });

  testWidgets(
    'odometer secondary text meets 4.5:1 contrast over its lightest background',
    (tester) async {
      _setView(tester);
      await _pumpHome(tester);

      // Lightest text-area background of the glass odometer card: the base
      // #1b63d8 plus the brightest flowing overlays, compositing to #206ce0.
      const lightestLocalBackground = Color(0xff206ce0);
      for (final text in <String>['Odometer', 'miles', 'Updated 01/03/2026']) {
        final widget = tester.widget<Text>(find.text(text));
        final color = widget.style!.color!;
        final alphaByte = (color.toARGB32() >> 24) & 0xff;
        expect(alphaByte, greaterThanOrEqualTo((0.9 * 255).ceil()));

        final ratio = _contrastRatio(
          _compositeOver(color, lightestLocalBackground),
          lightestLocalBackground,
        );
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: '$text contrast ratio was $ratio',
        );
      }
    },
  );
}
