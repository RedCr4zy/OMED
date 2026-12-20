import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omed/home.dart';
import 'package:omed/widgets/omed_navigation_bar.dart';

void main() {
  testWidgets('disposes the animation ticker when Home is removed', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: Home()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 11));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('navigation destinations are labeled and accessible', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var selectedIndex = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: OmedNavigationBar(
            selectedIndex: selectedIndex,
            onDestinationSelected: (index) => selectedIndex = index,
          ),
        ),
      ),
    );

    expect(find.text('Synthétiseur'), findsOneWidget);
    expect(find.text('Contrôleur'), findsOneWidget);
    await tester.tap(find.text('Contrôleur'));
    expect(selectedIndex, 1);

    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    semantics.dispose();
  });
}
