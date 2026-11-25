import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'cupertino_spanish.dart';
import 'data/audio.dart';
import 'data/samples.dart';
import 'data/store.dart';
import 'home/home_screen.dart';
import 'lock/lock.dart';
import 'strings.dart';
import 'theme.dart';

/// `--dart-define=SKY_STATS=true` shows frame timings over the sky.
const bool skyStats = bool.fromEnvironment('SKY_STATS');

/// `--dart-define=SKY_DEMO=true` steps to the next blessing every 3 seconds.
const bool skyDemo = bool.fromEnvironment('SKY_DEMO');

/// `--dart-define=SKY_START=listening` opens a recording and presses Begin once the sky loads.
const String skyStart = String.fromEnvironment('SKY_START');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // an iPad names itself in the app's words (strings_ipad.dart)
  Strings.iPad = Strings.detectIPad();
  // the app's words follow the phone's first language (iOS restarts the app when it changes;
  // Android does not, so FollowLanguage follows a change while the app runs)
  Strings.use(UiLanguage.forLocales(WidgetsBinding.instance.platformDispatcher.locales));
  // iPhone stays upright and iPad turns freely: Info.plist says which, per device (ruled 2026-11-16).
  SystemChrome.setSystemUIOverlayStyle(systemBars);
  // Android: the sky under the status and navigation bars, whose sizes come as padding (as on iPhone)
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  // liquid glass on home's capsule and buttons (package:liquid_glass_widgets): its shaders loaded
  // before the first frame, and its glass dark, as the app is
  await LiquidGlassWidgets.initialize();
  runApp(glassScope(FollowLanguage(child: UponThyHeadApp(store: await openAppStore(seed: seedSamplesFlag, dense: seedSamples == 'dense')))));
}

/// The app's words follow the phone's language while the app runs. Android keeps the app running
/// when the phone's language or the app's own (Settings > Apps > Language) changes, and only tells
/// Flutter; without this the words stayed in the old language until the app was closed. Every
/// screen reads its words from [Strings] as it builds, so each one is built again, keeping its state
/// (a recording in progress goes on).
class FollowLanguage extends StatefulWidget {
  const FollowLanguage({super.key, required this.child});

  final Widget child;

  @override
  State<FollowLanguage> createState() => _FollowLanguageState();
}

class _FollowLanguageState extends State<FollowLanguage> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    final l = UiLanguage.forLocales(locales ?? WidgetsBinding.instance.platformDispatcher.locales);
    if (l == Strings.language || !mounted) return;
    Strings.use(l);
    void again(Element e) {
      e.markNeedsBuild();
      e.visitChildren(again);
    }

    (context as Element).visitChildren(again);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The liquid glass package's scope around the app: its glass always the dark kind, as the app is,
/// and Reduce Motion and Reduce Transparency honoured (the package reads them).
Widget glassScope(Widget app) =>
    LiquidGlassWidgets.wrap(child: app, theme: const GlassThemeData(brightness: Brightness.dark));

/// The store in the documents folder; with [seed], the five samples (or with
/// [dense], the 120) go into it if it is empty.
Future<BlessingStore> openAppStore({bool seed = false, bool dense = false}) async {
  final store = SqliteBlessingStore.open(await SqliteBlessingStore.defaultPath(), audioDir: await defaultAudioDir());
  if (seed) await seedSamplesIfEmpty(store, dense: dense);
  return store;
}

class UponThyHeadApp extends StatelessWidget {
  const UponThyHeadApp({super.key, required this.store, this.stats = skyStats, this.demo = skyDemo, this.start = skyStart, this.lock});

  final BlessingStore store;

  /// The app lock; null for the real one (on by default). Tests pass one that starts unlocked.
  final AppLock? lock;
  final bool stats, demo;
  final String start;

  @override
  Widget build(BuildContext context) {
    const palette = Palette.lamplight;
    return CupertinoApp(
      title: 'Upon Thy Head',
      debugShowCheckedModeBanner: false,
      // the words in strings.dart are chosen in main(); this makes iOS's own pieces (the text
      // selection menu, VoiceOver's language) agree with them
      locale: Strings.locale,
      supportedLocales: [for (final l in UiLanguage.values) l.locale],
      // (the Material ones for Android's own copy and paste menu, review_screen.dart)
      localizationsDelegates: appLocalizationsDelegates,
      theme: CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: palette.light,
        scaffoldBackgroundColor: palette.ground,
      ),
      home: HomeScreen(palette: palette, store: store, showStats: stats, demo: demo, start: start, lock: lock),
    );
  }
}
