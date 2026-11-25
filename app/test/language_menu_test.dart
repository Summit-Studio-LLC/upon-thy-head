// The iOS language button is a clear UIButton over the words (ios/Runner/LanguageMenu.swift).
// VoiceOver reads its accessibilityLabel. That label is passed when the view is created; choosing
// another language must pass the new one again on `select`, or VoiceOver keeps the first language.
// Begin and Settings each host the same button.
//
//   flutter test test/language_menu_test.dart

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upon_thy_head/record/language_menu.dart';
import 'package:upon_thy_head/record/transcriber.dart';
import 'package:upon_thy_head/settings/settings_screen.dart';
import 'package:upon_thy_head/strings.dart';
import 'package:upon_thy_head/theme.dart';

void main() {
  final calls = <MethodCall>[];

  setUp(() => calls.clear());

  /// Pump [home] as on iOS, and let the platform view be created so the control's channel exists.
  /// Messages the control then sends on `upon_thy_head/language_menu/<id>` land in [calls].
  /// The caller sets [debugDefaultTargetPlatformOverride] and clears it before returning: the
  /// framework checks that override before tearDown runs.
  Future<void> mount(WidgetTester t, Widget home) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform_views, (call) async {
      if (call.method == 'create') {
        final id = (call.arguments as Map)['id'];
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel('upon_thy_head/language_menu/$id'), (menu) async {
          calls.add(menu);
          return null;
        });
      }
      return null;
    });
    await t.pumpWidget(CupertinoApp(home: Center(child: home)));
    await t.pump();
  }

  testWidgets('Begin: select carries the VoiceOver label the control builds now', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await mount(t, const _BeginHost());
      t.state<_BeginHostState>(find.byType(_BeginHost)).choose(SpeechLanguage.spanish);
      await t.pump();

      final label = (t.widget<UiKitView>(find.byType(UiKitView)).creationParams! as Map)['label'];
      expect(label, Strings.languageLabel(SpeechLanguage.spanish));
      final select = calls.where((c) => c.method == 'select').toList();
      expect(select, hasLength(1), reason: 'choosing a language tells the native button through select');
      expect(select.single.arguments, {'code': 'es', 'label': label});
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Settings: select carries the VoiceOver label the control builds now', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await mount(t, const _SettingsHost());
      t.state<_SettingsHostState>(find.byType(_SettingsHost)).choose('es');
      await t.pump();

      final label = (t.widget<UiKitView>(find.byType(UiKitView)).creationParams! as Map)['label'];
      expect(label, '${Strings.recordingLanguage}: ${Strings.languageName(SpeechLanguage.spanish)}');
      final select = calls.where((c) => c.method == 'select').toList();
      expect(select, hasLength(1), reason: 'choosing a language tells the native button through select');
      expect(select.single.arguments, {'code': 'es', 'label': label});
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

class _BeginHost extends StatefulWidget {
  const _BeginHost();

  @override
  State<_BeginHost> createState() => _BeginHostState();
}

class _BeginHostState extends State<_BeginHost> {
  SpeechLanguage language = SpeechLanguage.english;

  void choose(SpeechLanguage next) => setState(() => language = next);

  @override
  Widget build(BuildContext context) {
    return LanguageControl(palette: Palette.lamplight, language: language, onChanged: choose);
  }
}

class _SettingsHost extends StatefulWidget {
  const _SettingsHost();

  @override
  State<_SettingsHost> createState() => _SettingsHostState();
}

class _SettingsHostState extends State<_SettingsHost> {
  String? code = 'en';

  void choose(String? next) => setState(() => code = next);

  @override
  Widget build(BuildContext context) {
    return SettingsLanguageControl(palette: Palette.lamplight, code: code, onChanged: choose);
  }
}
