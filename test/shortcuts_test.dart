import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/screens/widgets/app_shortcuts.dart';

/// Les raccourcis clavier.
void main() {
  testWidgets('Ctrl+F, Ctrl+E et Échap', (tester) async {
    final List<String> log = []; // les raccourcis déclenchés, dans l'ordre
    await tester.pumpWidget(MaterialApp(
      home: AppShortcuts(
        onSearch: () => log.add('recherche'),
        onToggleEdit: () => log.add('édition'),
        onEscape: () => log.add('échap'),
        child: const Scaffold(body: TextField(autofocus: true)),
      ),
    ));

    Future<void> ctrl(LogicalKeyboardKey key, {bool withAlt = false}) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (withAlt) await tester.sendKeyDownEvent(LogicalKeyboardKey.altRight);
      await tester.sendKeyEvent(key);
      if (withAlt) await tester.sendKeyUpEvent(LogicalKeyboardKey.altRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump(const Duration(seconds: 1));
    }

    await ctrl(LogicalKeyboardKey.keyF);
    await ctrl(LogicalKeyboardKey.keyE);
    await ctrl(LogicalKeyboardKey.keyE, withAlt: true); // AltGr+E écrit « € »
    await ctrl(LogicalKeyboardKey.keyN); // pas prévu sur cet écran
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE); // une simple lettre
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(log, ['recherche', 'édition', 'échap']);

    // Une fenêtre est ouverte : l'écran derrière ne réagit plus
    showDialog<void>(
        context: tester.element(find.byType(Scaffold)), builder: (_) => const Dialog());
    await tester.pumpAndSettle();
    await ctrl(LogicalKeyboardKey.keyF);
    expect(log.length, 3);
  });
}
