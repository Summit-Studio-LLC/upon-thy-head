// The app's words follow a change of the phone's (or Android's per-app) language while the app
// runs, every screen built again with its state kept (lib/main.dart, FollowLanguage).
//
//   flutter test test/follow_language_test.dart

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/main.dart';
import 'package:upon_thy_head/strings.dart';

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  // stands for a screen's state, such as a recording in progress
  final int made = DateTime.now().microsecondsSinceEpoch;

  @override
  Widget build(BuildContext context) => Text('${Strings.untitled} $made', textDirection: TextDirection.ltr);
}

void main() {
  tearDown(() => Strings.use(UiLanguage.english));

  testWidgets('a change of language while the app runs is followed at once, state kept', (tester) async {
    Strings.use(UiLanguage.english);
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    // const below FollowLanguage, as the app is: nothing above it rebuilds it by itself
    await tester.pumpWidget(const FollowLanguage(child: _Counter()));
    final before = tester.widget<Text>(find.byType(Text)).data!;
    expect(before, startsWith('Blessing '));
    final made = tester.state<_CounterState>(find.byType(_Counter)).made;

    tester.platformDispatcher.localesTestValue = const [Locale('es', 'ES')];
    await tester.pump();
    expect(Strings.language, UiLanguage.spanish);
    expect(tester.widget<Text>(find.byType(Text)).data, 'Bendición $made', reason: 'the same screen, in Spanish');

    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    await tester.pump();
    expect(tester.widget<Text>(find.byType(Text)).data, 'Blessing $made');
  });
}
