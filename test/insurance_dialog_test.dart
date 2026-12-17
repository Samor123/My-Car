import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mycar/home_screen.dart';

void main() {
  Future<void> openDialog(
    WidgetTester tester, {
    required int currentOdometer,
  }) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => InsuranceSetupDialog(
                  currentOdometer: currentOdometer,
                  today: DateTime(2026, 1, 15),
                ),
              ),
              child: const Text('Open insurance'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open insurance'));
    await tester.pumpAndSettle();
  }

  testWidgets('zero odometer rejects positive start with odometer-first guidance',
      (tester) async {
    await openDialog(tester, currentOdometer: 0);

    await tester.enterText(find.byType(TextField).at(0), '6000');
    await tester.enterText(find.byType(TextField).at(1), '250');
    await tester.tap(find.text('Save insurance'));
    await tester.pump();

    expect(
      find.text(
        'Update the odometer reading first, then enter the insurance start mileage',
      ),
      findsOneWidget,
    );
    expect(find.text('Save insurance'), findsOneWidget);
  });

  testWidgets('zero odometer still accepts a zero start reading',
      (tester) async {
    await openDialog(tester, currentOdometer: 0);

    await tester.enterText(find.byType(TextField).at(0), '6000');
    await tester.tap(find.text('Save insurance'));
    await tester.pump();

    expect(
      find.text(
        'Update the odometer reading first, then enter the insurance start mileage',
      ),
      findsNothing,
    );
    expect(find.text('Period end date is required'), findsOneWidget);
  });

  testWidgets('positive odometer rejects start above odometer',
      (tester) async {
    await openDialog(tester, currentOdometer: 1000);

    await tester.enterText(find.byType(TextField).at(0), '6000');
    await tester.enterText(find.byType(TextField).at(1), '1500');
    await tester.tap(find.text('Save insurance'));
    await tester.pump();

    expect(
      find.text('Period start mileage cannot exceed odometer'),
      findsOneWidget,
    );
  });
}
