import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawtrack/screens/splash_screen.dart';

void main() {
  testWidgets('El cierre revela el destino y permite usarlo al terminar',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
        home: SplashScreen(
            child: Scaffold(
                body: TextButton(
                    onPressed: () => taps++,
                    child: const Text('Destino de sesión'))))));
    expect(find.text('Destino de sesión'), findsNothing);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2800));
    await tester.pump();
    expect(find.text('Destino de sesión'), findsOneWidget);
    expect(
        find.image(const AssetImage('assets/images/pawtrack_intro_logo.png')),
        findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();
    await tester.tap(find.text('Destino de sesión'));
    expect(taps, 1);
  });
}
