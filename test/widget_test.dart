import 'package:flutter/material.dart';
import 'package:flutter_application_communication/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets("connecter-a-l'aise s’affiche sur mobile et sur PC", (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in [const Size(390, 844), const Size(1280, 800)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(const MessagingApp());
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.title, "connecter-a-l'aise");
      expect(find.text("connecter-a-l'aise"), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(3));
      final demo = find.text('Démonstration du chiffrement');
      await tester.ensureVisible(demo);
      await tester.tap(demo);
      await tester.pumpAndSettle();
      expect(find.text('Tester le chiffrement'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });
}
