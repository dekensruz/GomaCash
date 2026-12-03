import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goma_cash/core/modals.dart';
import 'package:goma_cash/core/theme.dart';

/// Les modales s'ouvrent sans erreur en feuille (téléphone) et en fenêtre (ordinateur).
void main() {
  for (final width in [375.0, 1280.0]) {
    testWidgets('modales — largeur $width', (tester) async {
      tester.view.physicalSize = Size(width * 3, 812 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Column(children: [
              TextButton(
                onPressed: () => showAppModal(
                  context,
                  title: 'Titre',
                  subtitle: 'Sous-titre',
                  icon: Icons.info,
                  builder: (c) => ModalActions(confirmLabel: 'OK', onConfirm: () => Navigator.pop(c)),
                ),
                child: const Text('modale'),
              ),
              TextButton(
                onPressed: () => showAppSheet(context, builder: (c) => const Padding(padding: EdgeInsets.all(24), child: Text('Feuille'))),
                child: const Text('feuille'),
              ),
            ]),
          ),
        ),
      ));

      await tester.tap(find.text('modale'));
      await tester.pumpAndSettle();
      expect(find.text('Titre'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Titre'), findsNothing);

      await tester.tap(find.text('feuille'));
      await tester.pumpAndSettle();
      expect(find.text('Feuille'), findsOneWidget);
    });
  }
}
