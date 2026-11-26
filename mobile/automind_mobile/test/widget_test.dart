import 'package:automind_mobile/main.dart';
import 'package:automind_mobile/services/api_service.dart';
import 'package:automind_mobile/widgets/bottom_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App boots in demo mode and every tab renders its data', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 860)); // phone-sized
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(AutoMindApp(api: ApiService(useMock: true)));
    await tester.pump(const Duration(seconds: 1)); // demo data latency

    expect(find.byType(AppBottomNavigation), findsOneWidget);
    expect(find.textContaining('DEMO DATA'), findsOneWidget); // honest header
    expect(find.textContaining('STATUS: CRITICAL'), findsOneWidget);
    expect(find.text('118.5'), findsOneWidget); // coolant card from demo data

    await tester.tap(find.text('Alerts').last);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('High Coolant Temperature'), findsOneWidget);
    expect(find.text('Unusual Sensor Pattern (ML)'), findsOneWidget);
    expect(find.text('2'), findsOneWidget); // badge counts faults only, not the event
    await tester.tap(find.text('EVENTS'));
    await tester.pump();
    expect(find.text('Engine Started'), findsOneWidget); // info event via the filter
    expect(find.text('High Coolant Temperature'), findsNothing);

    await tester.tap(find.text('Maintenance').last);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Battery test'), findsWidgets); // Last Service tile + history list
    expect(find.text('OIL DUE'), findsOneWidget);

    await tester.tap(find.text('AI Assistant').last);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Why is there an alert right now?'), findsOneWidget);
    expect(find.text('DEMO'), findsWidgets); // docs badge is honest in demo mode

    // No layout overflow anywhere on the way.
    expect(tester.takeException(), isNull);

    // Dispose the tree so the periodic refresh timers are cancelled.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
