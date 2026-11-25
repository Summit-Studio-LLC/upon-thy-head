import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/cupertino_spanish.dart';

/// Selects the word in a [CupertinoTextField] and opens the iOS selection toolbar.
Future<void> _showToolbar(WidgetTester tester, Locale locale) async {
  // This Mac offers a system edit menu. With the platform forced to iOS, Flutter then
  // skips its own toolbar, which is where the bad translation is drawn.
  tester.platformDispatcher.supportsShowingSystemContextMenu = false;
  addTearDown(tester.platformDispatcher.resetSupportsShowingSystemContextMenu);
  // Wide enough that "Mirar hacia arriba" is on the first page of the toolbar.
  tester.view.physicalSize = const Size(2400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final controller = TextEditingController(text: 'Test');
  addTearDown(controller.dispose);

  await tester.pumpWidget(
    CupertinoApp(
      locale: locale,
      supportedLocales: const [Locale('en', 'US'), Locale('es', 'US')],
      localizationsDelegates: appLocalizationsDelegates,
      home: Center(
        child: CupertinoTextField(
          controller: controller,
          spellCheckConfiguration: SpellCheckConfiguration.disabled(),
        ),
      ),
    ),
  );
  // The delegates load on a future. Nothing is animating yet, so this settles on the field.
  await tester.pumpAndSettle();

  // A collapsed cursor does not offer Look Up. Focus, select the word, then open the toolbar.
  await tester.tap(find.byType(CupertinoTextField));
  await tester.pump();
  controller.selection = const TextSelection(baseOffset: 0, extentOffset: 4);
  await tester.pump();
  expect(tester.state<EditableTextState>(find.byType(EditableText)).showToolbar(), isTrue);
  // The buttons wait until the clipboard is known.
  await tester.pump();
}

void main() {
  testWidgets(
    'Spanish Look Up on the toolbar reads Consultar',
    (WidgetTester tester) async {
      await _showToolbar(tester, const Locale('es', 'US'));
      expect(find.text('Consultar'), findsOneWidget);
      expect(find.text('Mirar hacia arriba'), findsNothing);
      expect(find.text('Copiar'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'English Look Up stays Look Up',
    (WidgetTester tester) async {
      await _showToolbar(tester, const Locale('en', 'US'));
      expect(find.text('Look Up'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
