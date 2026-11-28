import 'dart:ui' show Locale, PlatformDispatcher;

import 'data/given.dart';
import 'lock/lock.dart';
import 'not_yet.dart';
import 'record/transcriber.dart';

part 'strings_ipad.dart';

/// The language the app's own words are in. It follows the phone's first language and has no
/// switch of its own; the language a blessing is recorded in is a separate setting.
enum UiLanguage {
  english(Locale('en', 'US')),
  spanish(Locale('es', 'US'));

  const UiLanguage(this.locale);
  final Locale locale;

  /// Spanish when the phone's first language is any Spanish; English otherwise.
  static UiLanguage forLocales(List<Locale> locales) =>
      locales.isNotEmpty && locales.first.languageCode == 'es' ? UiLanguage.spanish : UiLanguage.english;
}

/// Every word the app shows, in one place.
///
/// [Words] holds the English; [_Spanish] `implements` it, so a Spanish string left out does not
/// compile. [Strings] is how the rest of the app reads them: `Strings.forMe` is the current
/// language's. Sentences are written whole for each language, never assembled from the other's
/// pieces.
class Strings {
  const Strings._();

  static Words _w = const Words();

  /// The words for [l]. main() sets it from the phone before the first frame.
  static void use(UiLanguage l) => _w = wordsFor(l);
  static UiLanguage get language => _w.language;
  static Locale get locale => _w.language.locale;
  static Words wordsFor(UiLanguage l) => switch (l) {
        UiLanguage.english => iPad ? const _IPadEnglish() : const Words(),
        UiLanguage.spanish => iPad ? const _IPadSpanish() : const _Spanish(),
      };

  /// Running on an iPad: the sentences that name the device say "iPad" (strings_ipad.dart). main()
  /// sets it before the first frame, from [detectIPad].
  static bool iPad = false;

  /// An iPad, told by its screen (never its window, which a Split View third makes phone-sized):
  /// no iPhone's screen is 600 points across its short side, every iPad's is.
  static bool detectIPad() {
    if (!Phone.ios) return false;
    final d = PlatformDispatcher.instance;
    for (final s in d.displays) {
      if (s.devicePixelRatio > 0 && s.size.shortestSide / s.devicePixelRatio >= 600) return true;
    }
    // no display reported: a window's long side is never shorter than an iPad's screen is tall
    for (final v in d.views) {
      if (v.devicePixelRatio > 0 && v.physicalSize.longestSide / v.devicePixelRatio >= 1000) return true;
    }
    return false;
  }

  /// Whether [title] is the title a blessing carries until it is reviewed, in either language
  /// (a draft keeps the word it was made with when the phone's language changes).
  static bool isUntitled(String title) => UiLanguage.values.any((l) => wordsFor(l).untitled == title);

  /// A whole ring's link keeps its label as written when it was made ("Emma’s ring", "El anillo de
  /// Emma"); Your links shows it in the phone's language now. A label in neither form, or one that
  /// reads as either ("El anillo de Emma’s ring"), is shown as kept.
  static String ringShown(String stored) {
    final names = <String>[];
    for (final l in UiLanguage.values) {
      final mark = wordsFor(l).ringOf('\u0000'), at = mark.indexOf('\u0000');
      final before = mark.substring(0, at), after = mark.substring(at + 1);
      if (stored.length > before.length + after.length && stored.startsWith(before) && stored.endsWith(after)) {
        names.add(stored.substring(before.length, stored.length - after.length));
      }
    }
    return names.length == 1 ? ringOf(names.single) : stored;
  }

  // ---- the current language's words, one line each ----
  static List<String> get months => _w.months;
  static List<String> get days => _w.days;
  static String longDate(DateTime d) => _w.longDate(d);
  static String shortDate(DateTime d) => _w.shortDate(d);
  static String timeOfDay(DateTime d) => _w.timeOfDay(d);
  static String dayAndTime(DateTime d) => _w.dayAndTime(d);
  static String dayMonthLong(DateTime d) => _w.dayMonthLong(d);
  static String dayMonth(DateTime d) => _w.dayMonth(d);
  static String givenLong(DateTime d, DatePrecision p) => _w.givenLong(d, p);
  static String givenShort(DateTime d, DatePrecision p) => _w.givenShort(d, p);
  static String monthYear(DateTime d) => _w.monthYear(d);
  static String get enterPast => _w.enterPast;
  static String get enterPastHint => _w.enterPastHint;
  static String get givenField => _w.givenField;
  static String get whenGiven => _w.whenGiven;
  static String get givenHint => _w.givenHint;
  static String get typeOrPaste => _w.typeOrPaste;
  static String get paste => _w.paste;
  static String get pasteHint => _w.pasteHint;
  static String get fullDateChoice => _w.fullDateChoice;
  static String get monthAndYear => _w.monthAndYear;
  static String get yearOnly => _w.yearOnly;
  static String get monthWheel => _w.monthWheel;
  static String get dayWheel => _w.dayWheel;
  static String get yearWheel => _w.yearWheel;
  static String precisionNote(DatePrecision p, DateTime d) => _w.precisionNote(p, d);
  static String get enteredNote => _w.enteredNote;
  static String get doneNeedsDateAndWords => _w.doneNeedsDateAndWords;
  static String get forMe => _w.forMe;
  static String get showAsList => _w.showAsList;
  static String get showAsSky => _w.showAsSky;
  static String get readBlessing => _w.readBlessing;
  static String get earlier => _w.earlier;
  static String get later => _w.later;
  static String get rulerLabel => _w.rulerLabel;
  static String get newBlessing => _w.newBlessing;
  static String from(String name) => _w.from(name);
  static String get firstRun => _w.firstRun;
  static String toReview(int n) => _w.toReview(n);
  static String toReviewLabel(int n) => _w.toReviewLabel(n);
  static String get notReviewedNote => _w.notReviewedNote;
  static String countLine(int n, DateTime first, {bool yearOnly = false}) => _w.countLine(n, first, yearOnly: yearOnly);
  static String get searchBlessings => _w.searchBlessings;
  static String get clearSearch => _w.clearSearch;
  static String get searchEmpty => _w.searchEmpty;
  static String get searchNoMatches => _w.searchNoMatches;
  static String get searchUnavailable => _w.searchUnavailable;
  static String searchToggle(int n, {required bool expanded}) => _w.searchToggle(n, expanded: expanded);
  static String get close => _w.close;
  static String get begin => _w.begin;
  static String get beginLabel => _w.beginLabel;
  static String get nothingRecorded => _w.nothingRecorded;
  static String get couldNotStart => _w.couldNotStart;
  static String get listening => _w.listening;
  static String get discard => _w.discard;
  static String get amen => _w.amen;
  static String get holdToDiscard => _w.holdToDiscard;
  static String get holdToFinish => _w.holdToFinish;
  static String get discardLabel => _w.discardLabel;
  static String get amenLabel => _w.amenLabel;
  static String get amenTapHint => _w.amenTapHint;
  static String get discardTapHint => _w.discardTapHint;
  static String get discardTitle => _w.discardTitle;
  static String get discardBody => _w.discardBody;
  static String get keepListening => _w.keepListening;
  static String get paused => _w.paused;
  static String languageName(SpeechLanguage l) => _w.languageName(l);
  static String languageLabel(SpeechLanguage l) => _w.languageLabel(l);
  static String refused({required bool microphone, required bool speech}) => _w.refused(microphone: microphone, speech: speech);
  static String get openSettings => _w.openSettings;
  static String get untitled => _w.untitled;
  static String get wordsKept => _w.wordsKept;
  static String get writingWords => _w.writingWords;
  static String get recordingKeptBody => _w.recordingKeptBody;
  static String get noWordsHeard => _w.noWordsHeard;
  static String get recordingKept => _w.recordingKept;
  static String get unlockToSeeIt => _w.unlockToSeeIt;
  static String get wordsNotWrittenYet => _w.wordsNotWrittenYet;
  static String get wordsNotWritten => _w.wordsNotWritten;
  static String get reviewNow => _w.reviewNow;
  static String get saveForLater => _w.saveForLater;
  static String recoveredTitle(int n) => _w.recoveredTitle(n);
  static String recoveredBody(List<DateTime> began) => _w.recoveredBody(began);
  static String get recoveredLater => _w.recoveredLater;
  static String get back => _w.back;
  static String get edit => _w.edit;
  static String blessingFrom(String name) => _w.blessingFrom(name);
  static String forName(String name) => _w.forName(name);
  static String get asSpoken => _w.asSpoken;
  static String get noWords => _w.noWords;
  static String overheadNote(DateTime local, {required bool daylight}) => _w.overheadNote(local, daylight: daylight);
  static String get ringNote => _w.ringNote;
  static String get editTitle => _w.editTitle;
  static String get titleField => _w.titleField;
  static String get fromField => _w.fromField;
  static String get save => _w.save;
  static String get cancel => _w.cancel;
  static String get done => _w.done;
  static String get review => _w.review;
  static String get reviewThis => _w.reviewThis;
  static String get notReviewed => _w.notReviewed;
  static String get backFromReview => _w.backFromReview;
  static String get titlePlaceholder => _w.titlePlaceholder;
  static String get titleLabel => _w.titleLabel;
  static String get forField => _w.forField;
  static String get fromLabel => _w.fromLabel;
  static String get forLabel => _w.forLabel;
  static String get namePlaceholder => _w.namePlaceholder;
  static String get tags => _w.tags;
  static String get addTag => _w.addTag;
  static String removeTag(String t) => _w.removeTag(t);
  static String suggestTag(String t) => _w.suggestTag(t);
  static String get play => _w.play;
  static String get pause => _w.pause;
  static String get back10 => _w.back10;
  static String get playbackPosition => _w.playbackPosition;
  static String elapsed(String at, String of) => _w.elapsed(at, of);
  static String get wordsLabel => _w.wordsLabel;
  static String get wordsNotWrittenHere => _w.wordsNotWrittenHere;
  static String get noWordsHeardHere => _w.noWordsHeardHere;
  static String get typeWords => _w.typeWords;
  static String get finishTitle => _w.finishTitle;
  static String get finishBody => _w.finishBody;
  static String get finish => _w.finish;
  static String get notYet => _w.notYet;
  static String get deleteBlessing => _w.deleteBlessing;
  static String get deleteTitle => _w.deleteTitle;
  static String get deleteBody => _w.deleteBody;
  static String get delete => _w.delete;
  static String get keep => _w.keep;
  static String get polishWords => _w.polishWords;
  static String get polishWordsHint => _w.polishWordsHint;
  static String get nothingToPolish => _w.nothingToPolish;
  static String get spokenWords => _w.spokenWords;
  static String get polishedForReading => _w.polishedForReading;
  static String changes(int n) => _w.changes(n);
  static String keptOf(int k, int n) => _w.keptOf(k, n);
  static String get originalWords => _w.originalWords;
  static String polishedRow(int kept, int n) => _w.polishedRow(kept, n);
  static String get restoreAll => _w.restoreAll;
  static String get usePolished => _w.usePolished;
  static String get restoreOriginal => _w.restoreOriginal;
  static String get next => _w.next;
  static String get original => _w.original;
  static String get polished => _w.polished;
  static String get leftOut => _w.leftOut;
  static String get previousChange => _w.previousChange;
  static String get nextChange => _w.nextChange;
  static String stepOf(int i, int n) => _w.stepOf(i, n);
  static String get sizeLight => _w.sizeLight;
  static String get sizeModerate => _w.sizeModerate;
  static String get sizeHeavy => _w.sizeHeavy;
  static String get changeLight => _w.changeLight;
  static String get changeModerate => _w.changeModerate;
  static String get changeHeavy => _w.changeHeavy;
  static String get kindFiller => _w.kindFiller;
  static String get kindRepeat => _w.kindRepeat;
  static String get kindReworded => _w.kindReworded;
  static String get kindGrammar => _w.kindGrammar;
  static String get kindPunctuation => _w.kindPunctuation;
  static String get kindWord => _w.kindWord;
  static String get kindCapital => _w.kindCapital;
  static String get kindParagraph => _w.kindParagraph;
  static String get polishing => _w.polishing;
  static String get polishWordsHintModel => _w.polishWordsHintModel;
  static String changeLabel(String size, String kind, String was, String now, bool kept) => _w.changeLabel(size, kind, was, now, kept);
  static String polishedFrom(int kept) => _w.polishedFrom(kept);
  static String get reviewChanges => _w.reviewChanges;
  static String get locked => _w.locked;
  static String get unlock => _w.unlock;
  static String get unlockReason => _w.unlockReason;
  static String get turnOffLockReason => _w.turnOffLockReason;
  static String get more => _w.more;
  static String get settings => _w.settings;
  static String get backFromSettings => _w.backFromSettings;
  static String get appLock => _w.appLock;
  static String lockHint(LockMethod m) => NotYet.android ? _w.lockHintAndroid(m) : _w.lockHint(m);
  static String get noPasscode => NotYet.android ? _w.noScreenLock : _w.noPasscode;
  static String get recordingLanguage => _w.recordingLanguage;
  static String get recordingLanguageHint => _w.recordingLanguageHint;
  static String get sameAsPhone => Phone.android ? _w.sameAsPhoneAndroid : _w.sameAsPhone;
  static String get whereGiven => _w.whereGiven;
  static String get nearTemple => _w.nearTemple;
  static String near(double lat, double lon) => _w.near(lat, lon);
  static String get whereHint => _w.whereHint;
  static String get useMyLocation => _w.useMyLocation;
  static String get about => _w.about;
  static String get aboutBody => Phone.android ? _w.aboutBodyAndroid : _w.aboutBody;
  static String get privacy => _w.privacy;
  static String get terms => _w.terms;
  static String get credits => _w.credits;
  static String get creditsAndroid => _w.creditsAndroid;
  static String version(String v) => _w.version(v);
  static String fullDate(DateTime d) => _w.fullDate(d);
  static String get share => _w.share;
  static String get shareTitle => _w.shareTitle;
  static String get asText => _w.asText;
  static String get asTextHint => _w.asTextHint;
  static String get asPdf => _w.asPdf;
  static String get asPdfHint => _w.asPdfHint;
  static String get shareNote => _w.shareNote;
  static String pageOf(int n, int total) => _w.pageOf(n, total);
  static String get asFile => _w.asFile;
  static String get asFileHint => NotYet.android ? _w.asFileHintAndroid : _w.asFileHint;
  static String get aBlessing => _w.aBlessing;
  static String get receiveAsk => _w.receiveAsk;
  static String get receiveKeep => _w.receiveKeep;
  static String get notNow => _w.notNow;
  static String get alreadyHave => _w.alreadyHave;
  static String get alreadyDifferent => _w.alreadyDifferent;
  static String get replaceMine => _w.replaceMine;
  static String get keepMine => _w.keepMine;
  static String get fileNewer => _w.fileNewer;
  static String get fileUnreadable => _w.fileUnreadable;
  static String get ok => _w.ok;

  // ---- sending by link (share/links.dart) and passing it along ----
  static String get sendBlessing => _w.sendBlessing;
  static String get keepNote => _w.keepNote;
  static String get onlyWords => _w.onlyWords;
  static String get textChip => _w.textChip;
  static String get pdfChip => _w.pdfChip;
  static String get shareFoot => _w.shareFoot;
  static String get linkMaking => _w.linkMaking;
  static String get linkMade => _w.linkMade;
  static String get linkLine => _w.linkLine;
  static String get linkLine2 => _w.linkLine2;
  static String get sendLink => _w.sendLink;
  static String get copyLink => _w.copyLink;
  static String get linkCopied => _w.linkCopied;
  static String get yourLinks => _w.yourLinks;
  static String get offLine => _w.offLine;
  static String get sendFile => _w.sendFile;
  static String get fileNote => _w.fileNote;
  static String get linkSlowDown => _w.linkSlowDown;
  static String get linkFull => _w.linkFull;
  static String get linkTooBig => _w.linkTooBig;
  static String get linkUnavailable => _w.linkUnavailable;
  static String get fileNotSent => _w.fileNotSent;
  static String get linksLede => _w.linksLede;
  static String get linksNone => _w.linksNone;
  static String get stop => _w.stop;
  static String get stopQ => _w.stopQ;
  static String get stopBody => _w.stopBody;
  static String get stopRingBody => _w.stopRingBody;
  static String get stopLink => _w.stopLink;
  static String get stopOffline => _w.stopOffline;
  static String get stopFailed => _w.stopFailed;
  static String get linkStoppedTitle => _w.linkStoppedTitle;
  static String get linkStoppedBody => _w.linkStoppedBody;
  static String get onItsWay => _w.onItsWay;
  static String get onItsWayBody => _w.onItsWayBody;
  static String get linkNoKey => _w.linkNoKey;
  static String get linkNoKeyBody => _w.linkNoKeyBody;
  static String get linkNotNow => _w.linkNotNow;
  static String get linkNotNowBody => _w.linkNotNowBody;
  static String get linkUnreadable => _w.linkUnreadable;
  static String get deleteLiveBody => _w.deleteLiveBody;
  static String get deleteStopOffline => _w.deleteStopOffline;
  static String get forMeChoice => _w.forMeChoice;
  static String get passingAlong => _w.passingAlong;
  static String get toPassAlong => _w.toPassAlong;
  static String get toPassAlongLede => _w.toPassAlongLede;
  static String get toPassAlongNone => _w.toPassAlongNone;
  static String get notSentYet => _w.notSentYet;
  static String get sentTitle => _w.sentTitle;
  static String get sentBody => _w.sentBody;
  static String get sentDeleteNote => _w.sentDeleteNote;
  static String get sentFileDeleteNote => _w.sentFileDeleteNote;
  static String get passingDeleteBody => _w.passingDeleteBody;
  static String get whoFor => _w.whoFor;
  static String linkSentStops(DateTime sent, DateTime stops, DateTime now) => _w.linkSentStops(sent, stops, now);
  static String linkStoppedOn(DateTime d) => _w.linkStoppedOn(d);
  static String linkEndedOn(DateTime d) => _w.linkEndedOn(d);
  static String sentOn(DateTime d) => _w.sentOn(d);

  // ---- the first run (onboarding/) ----
  static String get appName => _w.appName;
  static String get welcome1 => _w.welcome1;
  static String get welcome2 => _w.welcome2;
  static String get welcome3 => _w.welcome3;
  static String get welcomeFree => _w.welcomeFree;
  static String get continueLabel => _w.continueLabel;
  static String get permsTitle => _w.permsTitle;
  static String get permsLede => NotYet.android ? _w.permsLedeAndroid : _w.permsLede;
  static String get microphone => _w.microphone;
  static String get microphoneWhy => _w.microphoneWhy;
  static String get speechRecognition => _w.speechRecognition;
  static String get speechWhy => _w.speechWhy;
  static String get location => _w.location;
  static String get locationWhy => Phone.android ? _w.locationWhyAndroid : _w.locationWhy;
  static String get faceIdWhy => NotYet.android ? _w.lockWhyAndroid : _w.faceIdWhy;
  static String get requiredMark => _w.requiredMark;
  static String get optionalMark => _w.optionalMark;
  static String get allowLabel => _w.allowLabel;
  static String get settingsButton => _w.settingsButton;
  static String get notAnswered => _w.notAnswered;
  static String get locationOff => _w.locationOff;
  static String get allowed => _w.allowed;
  static String get askingNow => _w.askingNow;
  static String get tryTitle => _w.tryTitle;
  static String get tryBody => _w.tryBody;
  static String get tryIt => _w.tryIt;
  static String get practice => _w.practice;
  static String get practiceListening => _w.practiceListening;
  static String get practiceHint => _w.practiceHint;
  static String get phoneWrote => _w.phoneWrote;
  static String get practiceKept => _w.practiceKept;
  static String get practiceWriting => _w.practiceWriting;
  static String get practiceUnavailable => _w.practiceUnavailable;
  static String get practiceSilent => _w.practiceSilent;
  static String get practiceFailed => _w.practiceFailed;
  static String get sharedWithYou => _w.sharedWithYou;
  static String get faceIdKeepReason => _w.faceIdKeepReason;
  static String offWord({bool feminine = false, bool plural = false}) => _w.offWord(feminine: feminine, plural: plural);
  static String allowFor(String name) => _w.allowFor(name);
  static String settingsFor(String name) => _w.settingsFor(name);
  static String stillNeeded({required bool microphone, required bool speech}) => _w.stillNeeded(microphone: microphone, speech: speech);

  // ---- Android: its own names for its own things, and what it cannot do yet (not_yet.dart) ----
  static String get notifications => _w.notifications;
  static String get notificationsWhy => _w.notificationsWhy;
  static String get screenLock => _w.screenLock;
  static String get fingerprintOrScreenLock => _w.fingerprintOrScreenLock;
  static String get setScreenLock => _w.setScreenLock;
  static String get settingsForScreenLock => _w.settingsForScreenLock;
  static String get wordsLater => _w.wordsLater;
  static String get wordsLaterHere => _w.wordsLaterHere;
  static String get finishBodyLater => _w.finishBodyLater;
  static String get finishBodyNoWords => _w.finishBodyNoWords;
  static String get modelTitle => _w.modelTitle;
  static String modelBody(int mb) => _w.modelBody(mb);
  static String get download => _w.download;
  static String get laterButton => _w.laterButton;
  static String get modelMetered => _w.modelMetered;
  static String modelProgress(int got, int total) => _w.modelProgress(got, total);
  static String get modelWaiting => _w.modelWaiting;
  static String get modelChecking => _w.modelChecking;
  static String get modelReady => _w.modelReady;
  static String modelNoRoom(int mb) => _w.modelNoRoom(mb);
  static String get modelChecksum => _w.modelChecksum;
  static String get modelServer => _w.modelServer;
  static String get tryAgain => _w.tryAgain;
  static String piecesWritten(int done, int total) => _w.piecesWritten(done, total);
  static String get writingQuiet => _w.writingQuiet;
  static String carriedOn(int piece) => _w.carriedOn(piece);
  static String get wordsCheck => _w.wordsCheck;
  static String get modelSetting => _w.modelSetting;
  static String modelOnPhone(int mb) => _w.modelOnPhone(mb);
  static String get modelNotDownloaded => _w.modelNotDownloaded;
  static String get remove => _w.remove;
  static String get microphoneRefusedAndroid => _w.microphoneRefusedAndroid;
  static String get microphoneSettingsAndroid => _w.microphoneSettingsAndroid;
  static String get allowMicrophone => _w.allowMicrophone;

  // ---- family members: a ring for each (people/) ----
  static String forPerson(String name) => _w.forPerson(name);
  static String skySwitchLabel(String shown) => _w.skySwitchLabel(shown);
  static String get addFamilyMember => _w.addFamilyMember;
  static String get manageFamily => _w.manageFamily;
  static String get addFamilyLede => _w.addFamilyLede;
  static String get personName => _w.personName;
  static String get born => _w.born;
  static String get bornNotSet => _w.bornNotSet;
  static String get bornNote => _w.bornNote;
  static String get add => _w.add;
  static String get noDate => _w.noDate;
  static String emptyRing(String name) => _w.emptyRing(name);
  static String get manageLede => _w.manageLede;
  static String get manageNone => _w.manageNone;
  static String removePerson(String name) => _w.removePerson(name);
  static String removeTitle(String name) => _w.removeTitle(name);
  static String removeBody(String name, int blessings) => _w.removeBody(name, blessings);
  static String removeUnfinished(int n, {required int of}) => _w.removeUnfinished(n, of: of);
  static String removeNotSent(int n, {required int of}) => _w.removeNotSent(n, of: of);
  static String get welcomeFamily => _w.welcomeFamily;
  static String bornOn(DateTime d) => _w.bornOn(d);
  static String get editPersonLede => _w.editPersonLede;

  // ---- handing a ring to its own phone (share/ring_file.dart, people/hand_over_sheet.dart) ----
  static String handOverRow(String name) => _w.handOverRow(name);
  static String ringOf(String name) => _w.ringOf(name);
  static String get keptByLabel => _w.keptByLabel;
  static String get keptByHint => _w.keptByHint;
  static String sendRing(String name) => _w.sendRing(name);
  static String ringKeepNote(String name) => _w.ringKeepNote(name);
  static String get ringFoot => _w.ringFoot;
  static String get ringSent => _w.ringSent;
  static String keepOrDelete(String name) => _w.keepOrDelete(name);
  static String keepOrDeleteBody(String name) => _w.keepOrDeleteBody(name);
  static String ringNotSentYet(String name) => _w.ringNotSentYet(name);
  static String ringTooBig(String name) => _w.ringTooBig(name);
  static String handedOn(String name, DateTime d, {DateTime? now}) => _w.handedOn(name, d, now: now);
  static String get ringWelcome => _w.ringWelcome;
  static String ringWelcomeBody(String keptBy, int n, DateTime first, {bool yearOnly = false}) => _w.ringWelcomeBody(keptBy, n, first, yearOnly: yearOnly);
  static String ringMore(int n) => _w.ringMore(n);
  static String ringMoreBody(String keptBy, DateTime first, DateTime last, {bool firstYearOnly = false, bool lastYearOnly = false, bool one = false}) =>
      _w.ringMoreBody(keptBy, first, last, firstYearOnly: firstYearOnly, lastYearOnly: lastYearOnly, one: one);
  static String ofTotal(int i, int n) => _w.ofTotal(i, n);
  static String get keepThem => _w.keepThem;
  static String get keepIt => _w.keepIt;
  static String get ringAlreadyHave => _w.ringAlreadyHave;
  static String keptForYouBy(List<String> names) => _w.keptForYouBy(names);
  static String keptByLine(String name) => _w.keptByLine(name);
}

/// Every fixed string by name, for tests that look for English left on a Spanish screen and for
/// docs/spanish-strings.md. (The functions are checked by their own tests.)
extension WordsCatalogue on Words {
  Map<String, String> get catalogue => {
        'forMe': forMe,
        'showAsList': showAsList,
        'showAsSky': showAsSky,
        'readBlessing': readBlessing,
        'earlier': earlier,
        'later': later,
        'rulerLabel': rulerLabel,
        'newBlessing': newBlessing,
        'firstRun': firstRun,
        'notReviewedNote': notReviewedNote,
        'searchBlessings': searchBlessings,
        'clearSearch': clearSearch,
        'searchEmpty': searchEmpty,
        'searchNoMatches': searchNoMatches,
        'searchUnavailable': searchUnavailable,
        'close': close,
        'begin': begin,
        'beginLabel': beginLabel,
        'nothingRecorded': nothingRecorded,
        'couldNotStart': couldNotStart,
        'listening': listening,
        'discard': discard,
        'amen': amen,
        'holdToDiscard': holdToDiscard,
        'holdToFinish': holdToFinish,
        'discardLabel': discardLabel,
        'amenLabel': amenLabel,
        'amenTapHint': amenTapHint,
        'discardTapHint': discardTapHint,
        'discardTitle': discardTitle,
        'discardBody': discardBody,
        'keepListening': keepListening,
        'paused': paused,
        'openSettings': openSettings,
        'untitled': untitled,
        'wordsKept': wordsKept,
        'writingWords': writingWords,
        'recordingKeptBody': recordingKeptBody,
        'noWordsHeard': noWordsHeard,
        'recordingKept': recordingKept,
        'unlockToSeeIt': unlockToSeeIt,
        'wordsNotWrittenYet': wordsNotWrittenYet,
        'wordsNotWritten': wordsNotWritten,
        'reviewNow': reviewNow,
        'saveForLater': saveForLater,
        'recoveredLater': recoveredLater,
        'back': back,
        'edit': edit,
        'asSpoken': asSpoken,
        'noWords': noWords,
        'ringNote': ringNote,
        'editTitle': editTitle,
        'titleField': titleField,
        'fromField': fromField,
        'save': save,
        'cancel': cancel,
        'done': done,
        'review': review,
        'reviewThis': reviewThis,
        'notReviewed': notReviewed,
        'backFromReview': backFromReview,
        'titlePlaceholder': titlePlaceholder,
        'titleLabel': titleLabel,
        'forField': forField,
        'fromLabel': fromLabel,
        'forLabel': forLabel,
        'namePlaceholder': namePlaceholder,
        'tags': tags,
        'addTag': addTag,
        'play': play,
        'pause': pause,
        'back10': back10,
        'playbackPosition': playbackPosition,
        'wordsLabel': wordsLabel,
        'wordsNotWrittenHere': wordsNotWrittenHere,
        'noWordsHeardHere': noWordsHeardHere,
        'typeWords': typeWords,
        'finishTitle': finishTitle,
        'finishBody': finishBody,
        'finish': finish,
        'notYet': notYet,
        'deleteBlessing': deleteBlessing,
        'deleteTitle': deleteTitle,
        'deleteBody': deleteBody,
        'delete': delete,
        'keep': keep,
        'polishWords': polishWords,
        'polishWordsHint': polishWordsHint,
        'nothingToPolish': nothingToPolish,
        'spokenWords': spokenWords,
        'polishedForReading': polishedForReading,
        'originalWords': originalWords,
        'restoreAll': restoreAll,
        'usePolished': usePolished,
        'restoreOriginal': restoreOriginal,
        'next': next,
        'original': original,
        'polished': polished,
        'leftOut': leftOut,
        'previousChange': previousChange,
        'nextChange': nextChange,
        'sizeLight': sizeLight,
        'sizeModerate': sizeModerate,
        'sizeHeavy': sizeHeavy,
        'changeLight': changeLight,
        'changeModerate': changeModerate,
        'changeHeavy': changeHeavy,
        'kindFiller': kindFiller,
        'kindRepeat': kindRepeat,
        'kindReworded': kindReworded,
        'kindGrammar': kindGrammar,
        'kindPunctuation': kindPunctuation,
        'kindWord': kindWord,
        'kindCapital': kindCapital,
        'kindParagraph': kindParagraph,
        'polishing': polishing,
        'polishWordsHintModel': polishWordsHintModel,
        'reviewChanges': reviewChanges,
        'locked': locked,
        'unlock': unlock,
        'unlockReason': unlockReason,
        'turnOffLockReason': turnOffLockReason,
        'more': more,
        'settings': settings,
        'backFromSettings': backFromSettings,
        'appLock': appLock,
        'noPasscode': noPasscode,
        'recordingLanguage': recordingLanguage,
        'recordingLanguageHint': recordingLanguageHint,
        'sameAsPhone': sameAsPhone,
        'whereGiven': whereGiven,
        'nearTemple': nearTemple,
        'whereHint': whereHint,
        'useMyLocation': useMyLocation,
        'about': about,
        'aboutBody': aboutBody,
        'privacy': privacy,
        'terms': terms,
        'credits': credits,
        'share': share,
        'shareTitle': shareTitle,
        'asText': asText,
        'asTextHint': asTextHint,
        'asPdf': asPdf,
        'asPdfHint': asPdfHint,
        'shareNote': shareNote,
        'asFile': asFile,
        'asFileHint': asFileHint,
        'aBlessing': aBlessing,
        'receiveAsk': receiveAsk,
        'receiveKeep': receiveKeep,
        'notNow': notNow,
        'alreadyHave': alreadyHave,
        'alreadyDifferent': alreadyDifferent,
        'replaceMine': replaceMine,
        'keepMine': keepMine,
        'fileNewer': fileNewer,
        'fileUnreadable': fileUnreadable,
        'sendBlessing': sendBlessing,
        'keepNote': keepNote,
        'onlyWords': onlyWords,
        'textChip': textChip,
        'pdfChip': pdfChip,
        'shareFoot': shareFoot,
        'linkMaking': linkMaking,
        'linkMade': linkMade,
        'linkLine': linkLine,
        'linkLine2': linkLine2,
        'sendLink': sendLink,
        'copyLink': copyLink,
        'linkCopied': linkCopied,
        'yourLinks': yourLinks,
        'offLine': offLine,
        'sendFile': sendFile,
        'fileNote': fileNote,
        'linkSlowDown': linkSlowDown,
        'linkFull': linkFull,
        'linkTooBig': linkTooBig,
        'linkUnavailable': linkUnavailable,
        'fileNotSent': fileNotSent,
        'linksLede': linksLede,
        'linksNone': linksNone,
        'stop': stop,
        'stopQ': stopQ,
        'stopBody': stopBody,
        'stopRingBody': stopRingBody,
        'stopLink': stopLink,
        'stopOffline': stopOffline,
        'stopFailed': stopFailed,
        'linkStoppedTitle': linkStoppedTitle,
        'linkStoppedBody': linkStoppedBody,
        'onItsWay': onItsWay,
        'onItsWayBody': onItsWayBody,
        'linkNoKey': linkNoKey,
        'linkNoKeyBody': linkNoKeyBody,
        'linkNotNow': linkNotNow,
        'linkNotNowBody': linkNotNowBody,
        'linkUnreadable': linkUnreadable,
        'deleteLiveBody': deleteLiveBody,
        'deleteStopOffline': deleteStopOffline,
        'forMeChoice': forMeChoice,
        'passingAlong': passingAlong,
        'toPassAlong': toPassAlong,
        'toPassAlongLede': toPassAlongLede,
        'toPassAlongNone': toPassAlongNone,
        'notSentYet': notSentYet,
        'sentTitle': sentTitle,
        'sentBody': sentBody,
        'sentDeleteNote': sentDeleteNote,
        'sentFileDeleteNote': sentFileDeleteNote,
        'passingDeleteBody': passingDeleteBody,
        'whoFor': whoFor,
        'appName': appName,
        'welcome1': welcome1,
        'welcome2': welcome2,
        'welcome3': welcome3,
        'welcomeFree': welcomeFree,
        'continueLabel': continueLabel,
        'permsTitle': permsTitle,
        'permsLede': permsLede,
        'permsLedeAndroid': permsLedeAndroid,
        'microphone': microphone,
        'microphoneWhy': microphoneWhy,
        'speechRecognition': speechRecognition,
        'speechWhy': speechWhy,
        'location': location,
        'locationWhy': locationWhy,
        'locationWhyAndroid': locationWhyAndroid,
        'faceIdWhy': faceIdWhy,
        'requiredMark': requiredMark,
        'optionalMark': optionalMark,
        'allowLabel': allowLabel,
        'settingsButton': settingsButton,
        'notAnswered': notAnswered,
        'locationOff': locationOff,
        'allowed': allowed,
        'askingNow': askingNow,
        'tryTitle': tryTitle,
        'tryBody': tryBody,
        'tryIt': tryIt,
        'practice': practice,
        'practiceListening': practiceListening,
        'practiceHint': practiceHint,
        'phoneWrote': phoneWrote,
        'practiceKept': practiceKept,
        'practiceWriting': practiceWriting,
        'practiceUnavailable': practiceUnavailable,
        'practiceSilent': practiceSilent,
        'practiceFailed': practiceFailed,
        'sharedWithYou': sharedWithYou,
        'faceIdKeepReason': faceIdKeepReason,
        'sameAsPhoneAndroid': sameAsPhoneAndroid,
        'aboutBodyAndroid': aboutBodyAndroid,
        'creditsAndroid': creditsAndroid,
        'notifications': notifications,
        'notificationsWhy': notificationsWhy,
        'screenLock': screenLock,
        'fingerprintOrScreenLock': fingerprintOrScreenLock,
        'setScreenLock': setScreenLock,
        'settingsForScreenLock': settingsForScreenLock,
        'noScreenLock': noScreenLock,
        'lockWhyAndroid': lockWhyAndroid,
        'wordsLater': wordsLater,
        'wordsLaterHere': wordsLaterHere,
        'finishBodyLater': finishBodyLater,
        'finishBodyNoWords': finishBodyNoWords,
        'modelTitle': modelTitle,
        'modelBody': modelBody(60),
        'download': download,
        'laterButton': laterButton,
        'modelMetered': modelMetered,
        'modelProgress': modelProgress(12, 60),
        'modelWaiting': modelWaiting,
        'modelChecking': modelChecking,
        'modelReady': modelReady,
        'modelNoRoom': modelNoRoom(30),
        'modelChecksum': modelChecksum,
        'modelServer': modelServer,
        'tryAgain': tryAgain,
        'piecesWritten': piecesWritten(3, 8),
        'writingQuiet': writingQuiet,
        'carriedOn': carriedOn(4),
        'wordsCheck': wordsCheck,
        'modelSetting': modelSetting,
        'modelOnPhone': modelOnPhone(60),
        'modelNotDownloaded': modelNotDownloaded,
        'remove': remove,
        'microphoneRefusedAndroid': microphoneRefusedAndroid,
        'microphoneSettingsAndroid': microphoneSettingsAndroid,
        'allowMicrophone': allowMicrophone,
        'forPerson': forPerson('Emma'),
        'skySwitchLabel': skySwitchLabel(forPerson('Emma')),
        'addFamilyMember': addFamilyMember,
        'manageFamily': manageFamily,
        'addFamilyLede': addFamilyLede,
        'personName': personName,
        'born': born,
        'bornNotSet': bornNotSet,
        'bornNote': bornNote,
        'add': add,
        'noDate': noDate,
        'emptyRing': emptyRing('Emma'),
        'manageLede': manageLede,
        'manageNone': manageNone,
        'removePerson': removePerson('Emma'),
        'removeTitle': removeTitle('Emma'),
        'removeBody': removeBody('Emma', 7),
        'removeUnfinished': removeUnfinished(2, of: 3),
        'removeUnfinishedOne': removeUnfinished(1, of: 1),
        'removeNotSent': removeNotSent(2, of: 3),
        'removeNotSentOne': removeNotSent(1, of: 1),
        'welcomeFamily': welcomeFamily,
        'editPersonLede': editPersonLede,
        'handOverRow': handOverRow('Emma'),
        'ringOf': ringOf('Emma'),
        'keptByLabel': keptByLabel,
        'keptByHint': keptByHint,
        'sendRing': sendRing('Emma'),
        'ringKeepNote': ringKeepNote('Emma'),
        'ringFoot': ringFoot,
        'ringSent': ringSent,
        'keepOrDelete': keepOrDelete('Emma'),
        'keepOrDeleteBody': keepOrDeleteBody('Emma'),
        'ringNotSentYet': ringNotSentYet('Emma'),
        'ringTooBig': ringTooBig('Emma'),
        'ringWelcome': ringWelcome,
        'ringWelcomeBody': ringWelcomeBody('Dad', 7, DateTime(2008, 8, 10)),
        'ringMore': ringMore(4),
        'ringMoreBody': ringMoreBody('Mom', DateTime(2014, 8, 1), DateTime(2024, 5, 1)),
        'ofTotal': ofTotal(1, 7),
        'keepThem': keepThem,
        'keepIt': keepIt,
        'ringAlreadyHave': ringAlreadyHave,
        'keptForYouBy': keptForYouBy(['Dad', 'Mom']),
        'keptByLine': keptByLine('Dad'),
        'enterPast': enterPast,
        'enterPastHint': enterPastHint,
        'givenField': givenField,
        'whenGiven': whenGiven,
        'givenHint': givenHint,
        'typeOrPaste': typeOrPaste,
        'paste': paste,
        'pasteHint': pasteHint,
        'fullDateChoice': fullDateChoice,
        'monthAndYear': monthAndYear,
        'yearOnly': yearOnly,
        'monthWheel': monthWheel,
        'dayWheel': dayWheel,
        'yearWheel': yearWheel,
        'enteredNote': enteredNote,
        'doneNeedsDateAndWords': doneNeedsDateAndWords,
      };
}

/// The English words; [_Spanish] gives every one of them in Spanish.
class Words {
  const Words();

  UiLanguage get language => UiLanguage.english;

  // ---- dates ----
  List<String> get months => const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  List<String> get days => const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  /// "Tuesday, March 3, 2026"
  String longDate(DateTime d) => '${days[d.weekday - 1]}, ${months[d.month - 1]} ${d.day}, ${d.year}';

  /// "Mar 3, 2026"
  String shortDate(DateTime d) => '${months[d.month - 1].substring(0, 3)} ${d.day}, ${d.year}';

  /// "9:40 in the morning", "7:40 in the evening", "11:30 at night"
  String timeOfDay(DateTime d) {
    final h = d.hour, h12 = h % 12 == 0 ? 12 : h % 12, mm = d.minute.toString().padLeft(2, '0');
    final part = h >= 3 && h < 12
        ? 'in the morning'
        : h >= 12 && h < 17
            ? 'in the afternoon'
            : h >= 17 && h < 21
                ? 'in the evening'
                : 'at night';
    return '$h12:$mm $part';
  }

  /// "Tuesday, March 3, 9:40 in the morning"
  String dayAndTime(DateTime d) => '${days[d.weekday - 1]}, ${months[d.month - 1]} ${d.day}, ${timeOfDay(d)}';

  /// "Saturday, November 15"
  String dayMonthLong(DateTime d) => '${days[d.weekday - 1]}, ${months[d.month - 1]} ${d.day}';

  /// "Oct 4", in the list.
  String dayMonth(DateTime d) => '${months[d.month - 1].substring(0, 3)} ${d.day}';

  /// "August 1998"
  String monthYear(DateTime d) => '${months[d.month - 1]} ${d.year}';

  /// A blessing's date, as much as is known: "Sunday, August 23, 1998", "August 1998", "1998".
  String givenLong(DateTime d, DatePrecision p) => switch (p) {
        DatePrecision.month => monthYear(d),
        DatePrecision.year => '${d.year}',
        DatePrecision.day || DatePrecision.unset => longDate(d),
      };

  /// The same, short (by a light): "Aug 23, 1998", "Aug 1998", "1998".
  String givenShort(DateTime d, DatePrecision p) => switch (p) {
        DatePrecision.month => '${months[d.month - 1].substring(0, 3)} ${d.year}',
        DatePrecision.year => '${d.year}',
        DatePrecision.day || DatePrecision.unset => shortDate(d),
      };

  // ---- entering a past blessing ----
  String get enterPast => 'Enter a past blessing';
  String get enterPastHint => 'Type or paste the words of a blessing written down';
  String get givenField => 'Given';
  String get whenGiven => 'When was it given?';
  String get givenHint => 'Opens the date';
  String get typeOrPaste => 'Type the words here, or paste them in one go.';
  String get paste => 'Paste';
  String get pasteHint => 'Puts in the words you copied';
  String get fullDateChoice => 'Full date';
  String get monthAndYear => 'Month and year';
  String get yearOnly => 'Year only';
  String get monthWheel => 'Month';
  String get dayWheel => 'Day';
  String get yearWheel => 'Year';

  /// Under the wheels, when less than the day is known.
  String precisionNote(DatePrecision p, DateTime d) => switch (p) {
        DatePrecision.month => 'Only the month is known. Its light sits at mid-${monthYear(d)}.',
        DatePrecision.year => 'Only the year is known. Its light sits at mid-${d.year}.',
        _ => '',
      };

  /// On the reading page of one entered, where a recording's says "The words as they were spoken."
  String get enteredNote => 'Entered from a written copy, not recorded.';

  /// VoiceOver, on a dimmed Done.
  String get doneNeedsDateAndWords => 'Needs a date and the words';

  /// "One", "Two" ... "Twelve", then digits.
  String count(int n) {
    const words = ['No', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Eleven', 'Twelve'];
    return n < words.length ? words[n] : '$n';
  }

  // ---- home ----
  String get forMe => 'For me';
  String get showAsList => 'Show as a list';
  String get showAsSky => 'Show as a sky';
  String get readBlessing => 'Read this blessing';
  String get earlier => 'Earlier blessing';
  String get later => 'Later blessing';
  /// VoiceOver: the ruler of months, a slider over the blessings (swipe up or down to turn).
  String get rulerLabel => 'Blessings by date';
  String get newBlessing => 'New blessing';
  String from(String name) => 'From $name';

  /// The home screen before the first blessing.
  String get firstRun => 'When a blessing is recorded, a light appears here.';

  /// The badge under the count line while drafts wait: "1 to review", "3 to review".
  String toReview(int n) => '$n to review';
  String toReviewLabel(int n) => n == 1 ? 'One blessing to review. Opens it.' : '$n blessings to review. Opens the oldest.';

  /// Under a draft's "From" line in the list.
  String get notReviewedNote => 'Not reviewed';

  /// "Five blessings since June 2024"; "since 1998" when only the year of the first is known.
  String countLine(int n, DateTime first, {bool yearOnly = false}) {
    if (n == 0) return 'No blessings yet';
    return '${count(n)} ${n == 1 ? 'blessing' : 'blessings'} since ${yearOnly ? '${first.year}' : '${months[first.month - 1]} ${first.year}'}';
  }

  // ---- search ----
  String get searchBlessings => 'Search blessings';
  String get clearSearch => 'Clear search';
  String get searchEmpty => 'Type to search';
  String get searchNoMatches => 'No matches';
  String get searchUnavailable => 'Search is unavailable';
  String searchToggle(int n, {required bool expanded}) => expanded ? 'Hide $n matches' : 'Show $n matches';

  // ---- recording ----
  String get close => 'Close';
  String get begin => 'Begin';
  String get beginLabel => 'Begin. Nothing is recorded until you press';
  String get nothingRecorded => 'Nothing is recorded until you press.';
  String get couldNotStart => 'The microphone could not be started, so nothing was recorded. Try again in a moment.';
  String get listening => 'Listening';
  String get discard => 'Discard';
  String get amen => 'Amen';
  String get holdToDiscard => 'Hold to discard';
  String get holdToFinish => 'Hold to finish';
  String get discardLabel => 'Discard. Hold to discard this recording';
  String get amenLabel => 'Amen. Hold to finish';
  /// TalkBack: "Double-tap to …" on the ring (a screen reader's double-tap does what the hold does).
  String get amenTapHint => 'finish the recording';
  String get discardTapHint => 'choose whether to discard';
  String get discardTitle => 'Discard this recording?';
  String get discardBody => 'Nothing from it will be kept. It keeps listening while you decide.';
  String get keepListening => 'Keep listening';

  /// Instead of "Listening" while the phone has taken the microphone (a call); it carries on after.
  String get paused => 'Paused';

  // ---- language ----
  /// Each language in its own name, as the menu shows it, whatever the app's language.
  String languageName(SpeechLanguage l) => switch (l) {
        SpeechLanguage.english => 'English',
        SpeechLanguage.spanish => 'Español',
      };
  String languageLabel(SpeechLanguage l) => 'Language of the blessing: ${languageName(l)}';

  // ---- permission ----
  /// One calm line on the ready screen when something needed was refused.
  String refused({required bool microphone, required bool speech}) => microphone && speech
      ? 'The microphone and speech recognition are turned off for Upon Thy Head.'
      : microphone
          ? 'The microphone is turned off for Upon Thy Head.'
          : 'Speech recognition is turned off for Upon Thy Head.';
  String get openSettings => 'Open Settings';

  /// The title a blessing carries until it is reviewed.
  String get untitled => 'Blessing';

  // ---- after amen ----
  String get wordsKept => 'The words are kept';
  String get writingWords => 'Writing the words…';
  String get recordingKeptBody => 'The recording stays on this phone until you have reviewed the words. Then it is erased.';
  String get noWordsHeard => 'No words were heard';
  String get recordingKept => 'The recording is kept';
  // under it, after Amen while locked: nothing of what was heard, written or when (rule 5)
  String get unlockToSeeIt => 'Unlock to see it.';
  String get wordsNotWrittenYet => 'The words could not be written on this phone yet. The recording stays here until they can be.';
  String get wordsNotWritten => 'The words could not be written this time. The recording stays on this phone.';
  String get reviewNow => 'Review now';
  String get saveForLater => 'Save for later';

  // ---- a recording kept when the app closed ----
  String recoveredTitle(int n) => n == 1 ? 'A recording was kept' : '${count(n)} recordings were kept';

  /// [began]: when each recording began, local to where it was given.
  String recoveredBody(List<DateTime> began) => began.length == 1
      ? 'The app closed while a blessing was being recorded on ${dayMonthLong(began.first)}, ${timeOfDay(began.first)}. '
          'What had been recorded is saved.'
      : 'The app closed while ${count(began.length).toLowerCase()} blessings were being recorded. What had been recorded is saved.';
  String get recoveredLater => 'Later';

  // ---- reading ----
  String get back => 'Back to the sky';
  String get edit => 'Edit';
  String blessingFrom(String name) => 'A blessing from $name';
  String forName(String name) => 'For $name';
  String get asSpoken => 'The words as they were spoken.';
  String get noWords => 'No words have been kept for this blessing yet.';

  /// The closing line under a blessing whose light sits where the sky was overhead.
  String overheadNote(DateTime local, {required bool daylight}) =>
      'Its light keeps the place in the sky that was straight overhead at ${timeOfDay(local)}${daylight ? ', behind the daylight.' : '.'}';

  /// The closing line under a blessing whose light sits on the ring (see RingPlacement).
  String get ringNote => 'Its light keeps its place in time on the ring of sky overhead.';

  // ---- editing ----
  String get editTitle => 'Edit this blessing';
  String get titleField => 'Title';
  String get fromField => 'From';
  String get save => 'Save';
  String get cancel => 'Cancel';

  // ---- review ----
  String get done => 'Done';
  String get review => 'Review';
  String get reviewThis => 'Review this blessing';
  String get notReviewed => 'Not yet reviewed. The recording stays on this phone until you finish.';
  String get backFromReview => 'Back. Everything typed is kept';
  String get titlePlaceholder => 'Blessing';
  String get titleLabel => 'Title';
  String get forField => 'For';
  String get fromLabel => 'From: who gave the blessing';
  String get forLabel => 'For: who it was given to';
  String get namePlaceholder => 'Name';
  String get tags => 'Tags';
  String get addTag => 'Add a tag';
  String removeTag(String t) => 'Remove tag $t';
  String suggestTag(String t) => 'Add tag $t';
  String get play => 'Play the recording';
  String get pause => 'Pause';
  String get back10 => 'Back ten seconds';
  /// VoiceOver: the listen bar's line, a slider (swipe up or down: ten seconds).
  String get playbackPosition => 'Playback position';
  String elapsed(String at, String of) => '$at of $of';
  String get wordsLabel => 'The words';
  String get wordsNotWrittenHere => 'The words could not be written on this phone. Listen to the recording and type them here.';
  String get noWordsHeardHere => 'No words were heard. Listen to the recording and type them here.';
  String get typeWords => 'Type the words';
  String get finishTitle => 'Finished reviewing?';
  String get finishBody => 'The recording will be erased from this phone. The words stay.';
  String get finish => 'Finish';
  String get notYet => 'Not yet';

  // ---- deleting ----
  String get deleteBlessing => 'Delete this blessing';
  String get deleteTitle => 'Delete this blessing?';
  String get deleteBody => 'Its words will be removed from this phone. This cannot be undone.';
  String get delete => 'Delete';
  String get keep => 'Keep';

  // ---- polish ----
  String get polishWords => 'Polish the words';
  String get polishWordsHint => 'Leaves out filler sounds and stumbled-over words. Every change can be undone.';
  String get nothingToPolish => 'Nothing to polish.';
  String get spokenWords => 'The spoken words';
  String get polishedForReading => 'Polished for reading';
  String changes(int n) => n == 1 ? '1 change' : '$n changes';
  String keptOf(int k, int n) => '$k of $n kept';
  String get originalWords => 'Original words';

  /// The review page's row once the words are polished.
  /// With none kept the words read as spoken, so the row says so.
  String polishedRow(int kept, int n) => kept == n ? changes(n) : kept == 0 ? originalWords : keptOf(kept, n);
  String get restoreAll => 'Restore all';
  String get usePolished => 'Use polished';
  String get restoreOriginal => 'Restore original';
  String get next => 'Next';
  String get original => 'Original';
  String get polished => 'Polished';
  String get leftOut => 'Left out';
  String get previousChange => 'Previous change';
  String get nextChange => 'Next change';
  String stepOf(int i, int n) => '$i of $n';
  String get sizeLight => 'light';
  String get sizeModerate => 'moderate';
  String get sizeHeavy => 'heavy';
  String get changeLight => 'Light change';
  String get changeModerate => 'Moderate change';
  String get changeHeavy => 'Heavy change';
  String get kindFiller => 'Filler removed';
  String get kindRepeat => 'Repeated word removed';
  String get kindReworded => 'Reworded';
  String get kindGrammar => 'Grammar corrected';
  String get kindPunctuation => 'Punctuation';
  String get kindWord => 'Word corrected';
  String get kindCapital => 'Capital letter';
  String get kindParagraph => 'New paragraph';

  /// While the phone's own model polishes the words; leaving the page stops it.
  String get polishing => 'Polishing…';

  /// "Polish the words" on a phone whose own model polishes as well as the rules.
  String get polishWordsHintModel => 'Leaves out filler sounds and stumbled-over words, adds punctuation, and puts right words that were misheard. Every change can be undone.';

  /// VoiceOver, for a marked change in the words.
  String changeLabel(String size, String kind, String was, String now, bool kept) =>
      '$size. $kind. Original: $was. Polished: ${now.isEmpty ? leftOut : now}. ${kept ? 'Polished words in use' : 'Original words restored'}.';
  String polishedFrom(int kept) =>
      'Polished from the spoken words, with $kept ${kept == 1 ? 'small change' : 'small changes'}. The original is kept beside it.';
  String get reviewChanges => 'Review changes';

  // ---- the app lock ----
  String get locked => 'Locked';
  String get unlock => 'Unlock';
  String get unlockReason => 'Unlock your blessings';
  String get turnOffLockReason => 'Turn off the app lock';
  String get more => 'Settings';

  // ---- settings ----
  String get settings => 'Settings';
  String get backFromSettings => 'Back to the sky';
  String get appLock => 'App lock';

  /// Named for what this phone has.
  String lockHint(LockMethod m) => 'Asks for ${switch (m) {
        LockMethod.faceId => 'Face ID',
        LockMethod.touchId => 'Touch ID',
        LockMethod.opticId => 'Optic ID',
        _ => 'your passcode',
      }} when you open the app. Recording never waits for it.';
  String get noPasscode => 'Set a passcode on this iPhone to lock your blessings.';
  String get recordingLanguage => 'Language for recording';
  String get recordingLanguageHint => 'The language new recordings start in. Choosing one on the Begin screen changes it here too.';
  String get sameAsPhone => 'Same as this iPhone';
  String get whereGiven => 'Where blessings are given';
  String get nearTemple => 'Near Salt Lake Temple';
  String near(double lat, double lon) =>
      'Near ${lat.abs().toStringAsFixed(1)}° ${lat < 0 ? 'S' : 'N'}, ${lon.abs().toStringAsFixed(1)}° ${lon < 0 ? 'W' : 'E'}';
  String get whereHint => 'Decides which ring of sky the lights sit on. Only a rough place is kept.';
  String get useMyLocation => 'Use my location';
  String get about => 'About';
  String get aboutBody => 'Your words stay on this iPhone. Nothing leaves it unless you share it.';
  String get privacy => 'Privacy';
  String get terms => 'Terms';
  /// What the app ships that others made, as their licences ask (the HYG Database's CC BY-SA asks for credit).
  String get credits => 'The sky is the real one. Stars and their names: the HYG Database by David Nash, CC BY-SA 4.0. '
      'Constellation figures: d3-celestial by Olaf Frohn, BSD 3-Clause License. '
      'The Milky Way: NASA/Goddard Space Flight Center Scientific Visualization Studio, with Gaia data from ESA/Gaia/DPAC. '
      'Typeface: Newsreader by Production Type, SIL Open Font License 1.1.';
  String version(String v) => 'Version $v';

  // ---- sharing (share/share.dart) ----
  /// "March 3, 2026": the date in a shared file's name.
  String fullDate(DateTime d) => '${months[d.month - 1]} ${d.day}, ${d.year}';
  String get share => 'Share';
  String get shareTitle => 'Share this blessing';
  String get asText => 'As text';
  String get asTextHint => 'The words, to paste or send in a message.';
  String get asPdf => 'As a PDF';
  String get asPdfHint => 'A page to print or keep.';
  String get shareNote => 'Once it leaves this phone, it is no longer private to it.';

  /// The PDF's footer from its second page: "2 of 3".
  String pageOf(int n, int total) => '$n of $total';

  // ---- the blessing file (share/blessing_file.dart, share/receive.dart) ----
  String get asFile => 'As a blessing file';
  String get asFileHint => 'Opens in Upon Thy Head on another iPhone.';
  String get asFileHintAndroid => 'Opens in Upon Thy Head on another phone.';
  String get aBlessing => 'A blessing';
  String get receiveAsk => 'Keep it with your blessings?';
  String get receiveKeep => 'Keep';
  String get notNow => 'Not now';
  String get alreadyHave => 'You already have this blessing.';
  String get alreadyDifferent => 'You already have this blessing, and this copy is different.';
  String get replaceMine => 'Replace mine';
  String get keepMine => 'Keep mine';
  String get fileNewer => 'This blessing was made with a newer version of Upon Thy Head. Update the app to open it.';
  String get fileUnreadable => 'This file could not be read.';
  String get ok => 'OK';

  // ---- sending by link, and passing it along ----
  String get sendBlessing => 'Send this blessing';
  String get keepNote => 'They can keep it in Upon Thy Head.';
  String get onlyWords => 'Only the words';
  String get textChip => 'Text';
  String get pdfChip => 'PDF';
  String get shareFoot => 'This sends a link. Anyone who has it can read the blessing.';
  String get linkMaking => 'Making the link…';
  String get linkMade => 'Link made';
  String get linkLine => 'Anyone with this link can read it. It stops working in 30 days.';
  String get linkLine2 => 'It is locked on this phone before it leaves. The server keeps the locked copy, never the key.';
  String get sendLink => 'Send the link';
  String get copyLink => 'Copy link';
  String get linkCopied => 'Copied';
  String get yourLinks => 'Your links';
  String get offLine => 'No internet, so a link cannot be made now.';
  String get sendFile => 'Send as a file';
  String get fileNote => 'It opens only in Upon Thy Head.';
  String get linkSlowDown => 'Too many links were made from this network just now. Try again in a few minutes.';
  String get linkFull => 'No more links can be made today. Try again tomorrow.';
  String get linkTooBig => 'This blessing is too long for a link.';
  String get linkUnavailable => 'A link cannot be made just now.';

  /// The file could not be written or handed to the share sheet (the app's sheet comes back to try again).
  String get fileNotSent => 'This blessing could not be sent as a file just now.';
  String get linksLede => 'Each link stops working on its date. You can stop one sooner.';
  String get linksNone => 'No links yet. Each one you send will be here.';
  String get stop => 'Stop';
  String get stopQ => 'Stop this link?';
  String get stopBody => 'It will no longer open, and the locked copy is erased. Anyone who kept the blessing still has it.';
  /// Stopping a whole ring's link: it held many blessings.
  String get stopRingBody => 'It will no longer open, and the locked copy is erased. Anyone who saved blessings from this link still has them.';
  String get stopLink => 'Stop link';
  String get stopOffline => 'No internet, so the link was not stopped. It still works.';
  String get stopFailed => 'The link could not be stopped just now. Try again later.';
  String get linkStoppedTitle => 'This link has stopped working.';
  String get linkStoppedBody => 'Links last 30 days, or less if the sender stops one. Ask them to send it again.';
  String get onItsWay => 'This blessing is on its way.';
  String get onItsWayBody => 'Connect to the internet and open the link again.';
  String get linkNoKey => 'This link is not complete.';
  String get linkNoKeyBody => 'Part of it is missing. Ask for it to be sent again.';
  String get linkNotNow => 'This blessing could not be fetched just now.';
  String get linkNotNowBody => 'Open the link again in a little while.';
  String get linkUnreadable => 'This link could not be opened.';
  String get deleteLiveBody => 'Its link still works. Deleting the blessing stops the link too, and it cannot be undone.';
  String get deleteStopOffline => 'No internet, so its link could not be stopped. Nothing was deleted.';
  String get forMeChoice => 'For me';
  String get passingAlong => 'Passing it along';
  String get toPassAlong => 'To pass along';
  String get toPassAlongLede => 'Blessings recorded for someone else. They have no light in your sky.';
  String get toPassAlongNone => 'Nothing to pass along.';
  String get notSentYet => 'Not sent yet';
  String get sentTitle => 'Sent';
  String get sentBody => 'Keep a copy on this phone, or delete it now?';
  String get sentDeleteNote => 'Its link keeps working until it stops.';
  /// Sent only as a file: there is no link, and the file sent is the other person's to keep.
  String get sentFileDeleteNote => 'Deleting this copy does not remove the shared file.';
  String get passingDeleteBody => 'It is removed from this phone. A link already sent keeps working until it stops.';
  String get whoFor => 'Whose blessing';
  String linkSentStops(DateTime sent, DateTime stops, DateTime now) => '${_sameDay(sent, now) ? 'Sent today' : 'Sent ${months[sent.month - 1]} ${sent.day}'} · stops ${months[stops.month - 1]} ${stops.day}';
  String linkStoppedOn(DateTime d) => 'Stopped ${months[d.month - 1]} ${d.day}';
  String linkEndedOn(DateTime d) => 'Stopped working ${months[d.month - 1]} ${d.day}';
  String sentOn(DateTime d) => 'Sent ${months[d.month - 1]} ${d.day}';
  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  // ---- the first run (onboarding/) ----
  String get appName => 'Upon Thy Head';
  String get welcome1 => 'Record a blessing as it is given.';
  String get welcome2 => 'The words are written on this phone. Nothing leaves it unless you share it.';
  String get welcome3 => 'The words as they were spoken are always kept.';
  String get welcomeFree => 'Free. No account. No ads.';
  String get continueLabel => 'Continue';
  String get permsTitle => 'A few things first';
  String get permsLede => 'Tap Allow beside each, and the phone will ask.';
  String get permsLedeAndroid => 'Tap Allow, and the phone will ask.';
  String get microphone => 'Microphone';
  String get microphoneWhy => 'To hear the blessing as it is given.';
  String get speechRecognition => 'Speech recognition';
  String get speechWhy => 'To write the words down, on this phone.';
  String get location => 'Location';
  String get locationWhy => 'To find the sky above you, not the Salt Lake Temple\'s. Allow Once is enough.';
  String get locationWhyAndroid => 'To find the sky above you, not the Salt Lake Temple\'s. Only this time is enough.';
  String get faceIdWhy => 'To keep your blessings locked.';
  String get locationOff => 'The sky above the Salt Lake Temple will be used.';
  String get requiredMark => 'Required';
  String get optionalMark => 'Optional';
  String get allowLabel => 'Allow';
  String get settingsButton => 'Settings';
  String get notAnswered => 'Not answered yet';
  String get allowed => 'Allowed';
  String get askingNow => 'The phone is asking now';
  String get tryTitle => 'Try a few words first?';
  String get tryBody => 'Say anything, then hold Amen. You will see what the phone wrote. Nothing is kept.';
  String get tryIt => 'Try it';
  String get practice => 'Practice';
  String get practiceListening => 'Listening, for practice';
  String get practiceHint => 'This is only practice. Nothing is kept.';
  String get phoneWrote => 'What the phone wrote';
  String get practiceKept => 'Nothing from the practice is kept.';
  String get practiceWriting => 'Writing the words…';
  String get practiceUnavailable => 'This phone cannot write down words in this language yet. A real recording is still kept, and its words are written when the phone can.';
  String get practiceSilent => 'Nothing was heard. Try again when you record a blessing.';
  String get practiceFailed => 'The words could not be written this time.';
  String get sharedWithYou => 'A blessing has been shared with you.';
  String get faceIdKeepReason => 'Keep your blessings locked';
  /// [feminine] and [plural] agree with the row's name in Spanish (Ubicación, Notificaciones).
  String offWord({bool feminine = false, bool plural = false}) => 'Off';
  String allowFor(String name) => 'Allow ${_lowerName(name)}';
  String settingsFor(String name) => 'Open Settings to allow ${_lowerName(name)}';
  String stillNeeded({required bool microphone, required bool speech}) => microphone && speech
      ? 'Allow the microphone and speech recognition to go on.'
      : microphone
          ? 'Allow the microphone to go on.'
          : 'Allow speech recognition to go on.';

  // ---- Android (docs/android-plan.md 9; the iPhone's strings above stay as they are) ----
  String get sameAsPhoneAndroid => 'Same as this phone';
  String get aboutBodyAndroid => 'Your words stay on this phone. Nothing leaves it unless you share it.';
  /// Android writes the words on the phone with these; the iPhone uses its own speech recognition.
  String get creditsAndroid => 'Speech on Android: whisper.cpp, OpenAI Whisper and Silero VAD, MIT License.';
  String get notifications => 'Notifications';
  String get notificationsWhy => 'So you can see that it is still recording when the phone is locked.';
  String get screenLock => 'Screen lock';
  /// The lock's name when the phone reports a strong fingerprint (face unlock often does not count).
  String get fingerprintOrScreenLock => 'Fingerprint or screen lock';
  String get lockWhyAndroid => 'To keep your blessings locked. Allow turns it on and asks once.';
  /// A phone with no screen lock at all: the app cannot lock, and says so.
  String get noScreenLock => 'This phone has no screen lock, so anyone can open this app. Set one to lock your blessings.';
  String get setScreenLock => 'Set a screen lock';
  String get settingsForScreenLock => 'Open Settings to set a screen lock';
  String lockHintAndroid(LockMethod m) =>
      'Asks for ${m == LockMethod.fingerprint ? 'your fingerprint or screen lock' : 'your screen lock'} when you open the app. Recording never waits for it.';
  /// After Amen, and on the review page in place of the words, while the speech model is not yet on
  /// this Android phone (the person tapped Later, or the download has not finished).
  String get wordsLater => 'The words will be written on this phone once its one-time download is done. The recording stays here until then.';
  String get wordsLaterHere =>
      'The words will be written on this phone once its one-time download is done. The recording is kept until then. You can also type them here.';
  /// The Done question, for a recording whose words are still to come: it is not erased (the audio rule).
  String get finishBodyLater => 'The recording stays on this phone until its words are written. Then it is erased.';
  /// The Done question when the box is empty: nothing stays but the blessing's title and date.
  String get finishBodyNoWords => 'The recording will be erased from this phone. No words were written from it.';
  /// Android's speech model (lib/record/words_model.dart): the first-run step, After Amen, Settings.
  String get modelTitle => 'Writing the words down';
  String modelBody(int mb) => 'A one-time download of $mb MB lets this phone write your blessings in words. Your voice never leaves the phone.';
  String get download => 'Download';
  /// The button beside Download ("Later" alone elsewhere means a later blessing).
  String get laterButton => 'Later';
  String get modelMetered => 'This will use mobile data.';
  String modelProgress(int got, int total) => 'Downloading… $got of $total MB';
  String get modelWaiting => 'Waiting for a connection. The download carries on by itself.';
  String get modelChecking => 'Checking the download…';
  String get modelReady => 'Ready. This phone can write your blessings in words.';
  String modelNoRoom(int mb) => 'This phone needs $mb MB more free space for the download. Free some space, then try again.';
  String get modelChecksum => 'The download was not complete or not right, so it was not used. Try again.';
  String get modelServer => 'The download could not be found. Try again later.';
  String get tryAgain => 'Try again';
  /// While Android writes the words, piece by piece.
  String piecesWritten(int done, int total) => total == 1 ? '$done of 1 part written' : '$done of $total parts written';
  String get writingQuiet => 'Writing goes on while the app is open. If you leave, it carries on from here next time.';
  String carriedOn(int piece) => 'Carried on from part $piece, where it stopped.';
  /// The review page, above words written on an Android phone.
  String get wordsCheck => 'Written on this phone. Listen back to check them: a word can be missed.';
  String get modelSetting => 'Writing the words';
  String modelOnPhone(int mb) => 'On this phone, $mb MB';
  String get modelNotDownloaded => 'Not downloaded';
  String get remove => 'Remove';
  String get microphoneRefusedAndroid => 'The microphone is not allowed for Upon Thy Head.';
  String get microphoneSettingsAndroid => 'In Settings, tap Permissions, then Microphone.';
  String get allowMicrophone => 'Allow the microphone';

  // ---- family members: a ring for each (people/) ----
  /// The capsule at the top of home, and each row of its menu: "For Emma".
  String forPerson(String name) => 'For $name';

  /// What VoiceOver says of the capsule.
  String skySwitchLabel(String shown) => '$shown. Choose whose blessings are shown';
  String get addFamilyMember => 'Add a family member';
  String get manageFamily => 'Manage family';
  String get addFamilyLede => 'For a child, or anyone in your family. Their blessings are kept on this phone, on a ring of their own.';
  String get personName => 'Name';
  String get born => 'Born';
  String get bornNotSet => 'Add the day';
  String get bornNote => 'Optional. Their ring begins on this day.';
  String get add => 'Add';
  String get noDate => 'No date';

  /// An empty ring: "When a blessing is recorded for Clara, a light appears here."
  String emptyRing(String name) => 'When a blessing is recorded for $name, a light appears here.';
  String get manageLede => 'Each has a ring of their own. Open one to change the name or birth date.';
  String get manageNone => 'No family members yet.';
  String removePerson(String name) => 'Remove $name';
  String removeTitle(String name) => 'Remove $name?';

  /// Says plainly what leaves the phone: "Seven blessings leave this phone with Emma's ring."
  String removeBody(String name, int blessings) => switch (blessings) {
        0 => "$name's ring leaves this phone. There are no blessings on it.",
        1 => "One blessing leaves this phone with $name's ring. This cannot be undone.",
        _ => "${count(blessings)} blessings leave this phone with $name's ring. This cannot be undone.",
      };

  /// After [removeBody], when some of them are not finished (drafts, entries with no date): those
  /// are never sent when a ring is handed over, so deleting it after sending deletes them for good.
  String removeUnfinished(int n, {required int of}) => of == 1
      ? 'It is not finished yet. Unfinished blessings are never sent when a ring is handed over.'
      : n == 1
      ? 'One of them is not finished yet. Unfinished blessings are never sent when a ring is handed over.'
      : '${count(n)} of them are not finished yet. Unfinished blessings are never sent when a ring is handed over.';

  /// After [removeBody], once their ring was sent from here: those not in that link (finished or
  /// added since it was made).
  String removeNotSent(int n, {required int of}) => of == 1
      ? 'It was not in the ring you sent.'
      : n == 1
          ? 'One of them was not in the ring you sent.'
          : '${count(n)} of them were not in the ring you sent.';

  /// The welcome's line about family members.
  String get welcomeFamily => 'Keep blessings for yourself, and for your children.';

  /// "Born August 3, 2008"
  String bornOn(DateTime d) => 'Born ${months[d.month - 1]} ${d.day}, ${d.year}';
  String get editPersonLede => 'Their ring begins on the day they were born, when it is given.';

  // ---- handing a ring to its own phone ----
  /// The quiet row on a family member's page in Manage family.
  String handOverRow(String name) => 'Hand over $name’s blessings';
  String ringOf(String name) => '$name’s ring';
  String get keptByLabel => 'Kept by';
  String get keptByHint => 'Your name';
  String sendRing(String name) => 'Send $name’s ring';
  String ringKeepNote(String name) => '$name can keep them in Upon Thy Head.';
  String get ringFoot => 'This sends a link. Anyone who has it can read these blessings.';
  String get ringSent => 'Sent';
  String keepOrDelete(String name) => 'Keep $name’s ring on this phone, or delete it now?';
  String keepOrDeleteBody(String name) => 'If you keep it, blessings added later can be sent to $name too.';
  String ringNotSentYet(String name) => 'The link is made. Send it to $name when you are ready.';
  String ringTooBig(String name) => '$name’s ring is too large to send as one link.';

  /// On the family member's page once handed over: "Handed to Emma on November 16".
  String handedOn(String name, DateTime d, {DateTime? now}) =>
      'Handed to $name on ${months[d.month - 1]} ${d.day}${d.year == (now ?? DateTime.now()).year ? '' : ', ${d.year}'}';
  String _since(DateTime d, bool yearOnly) => yearOnly ? '${d.year}' : monthYear(d);

  /// The receiving phone.
  String get ringWelcome => 'Your blessings were kept for you.';
  String ringWelcomeBody(String keptBy, int n, DateTime first, {bool yearOnly = false}) {
    final what = n == 1 ? 'one blessing' : '${count(n).toLowerCase()} blessings';
    final them = n == 1 ? 'it' : 'them';
    return keptBy.isEmpty
        ? '${n == 1 ? 'One blessing was' : '${count(n)} blessings were'} kept for you, from ${_since(first, yearOnly)}. Read $them first, then keep $them.'
        : '$keptBy kept $what for you, from ${_since(first, yearOnly)}. Read $them first, then keep $them.';
  }

  String ringMore(int n) => n == 1 ? 'One more of your blessings' : '${count(n)} more of your blessings';
  /// [one]: a single new blessing ("It joins your ring by its date. Read it first, then keep it.").
  String ringMoreBody(String keptBy, DateTime first, DateTime last, {bool firstYearOnly = false, bool lastYearOnly = false, bool one = false}) {
    final a = _since(first, firstYearOnly), b = _since(last, lastYearOnly);
    final range = a == b ? a : '$a to $b';
    final rest = one ? 'It joins your ring by its date. Read it first, then keep it.' : 'They join your ring by their dates. Read them first, then keep them.';
    return '${keptBy.isEmpty ? range : 'Kept by $keptBy, $range'}. $rest';
  }

  /// "1 of 7"
  String ofTotal(int i, int n) => '$i of $n';
  String get keepThem => 'Keep them';
  String get keepIt => 'Keep it';
  String get ringAlreadyHave => 'You already have these blessings.';

  /// Under the count on the person's own sky: "Kept for you by Dad", "… by Dad and Mom".
  String keptForYouBy(List<String> names) => 'Kept for you by ${_and(names)}';
  String _and(List<String> n) => n.length <= 1 ? n.join() : '${n.take(n.length - 1).join(', ')} and ${n.last}';

  /// On the reading page of one that came with a ring: "Kept by Dad".
  String keptByLine(String name) => 'Kept by $name';
}

/// Every word in Spanish: plain, warm Latin American Spanish as used in the United States,
/// addressing the person as "tú". docs/spanish-strings.md lists each beside its English for a
/// native speaker to check.
class _Spanish implements Words {
  const _Spanish();

  @override
  UiLanguage get language => UiLanguage.spanish;

  // ---- dates ----
  @override
  List<String> get months =>
      const ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
  static const _shortMonths = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sept', 'oct', 'nov', 'dic'];
  @override
  List<String> get days => const ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

  /// "domingo, 15 de noviembre de 2026"
  @override
  String longDate(DateTime d) => '${days[d.weekday - 1]}, ${d.day} de ${months[d.month - 1]} de ${d.year}';

  /// "15 nov 2026"
  @override
  String shortDate(DateTime d) => '${d.day} ${_shortMonths[d.month - 1]} ${d.year}';

  /// "9:40 de la mañana", "3:15 de la tarde", "10:23 de la noche", "2:10 de la madrugada"
  /// (midnight to six is "la madrugada" in Spanish; "2:10 de la noche" reads oddly)
  @override
  String timeOfDay(DateTime d) {
    final h = d.hour, h12 = h % 12 == 0 ? 12 : h % 12, mm = d.minute.toString().padLeft(2, '0');
    final part = h < 6
        ? 'de la madrugada'
        : h < 12
            ? 'de la mañana'
            : h < 19
                ? 'de la tarde'
                : 'de la noche';
    return '$h12:$mm $part';
  }

  /// "a las 9:40 de la mañana", "a la 1:15 de la tarde"
  String _atTime(DateTime d) => '${d.hour % 12 == 1 ? 'a la' : 'a las'} ${timeOfDay(d)}';

  /// "martes, 3 de marzo, 9:40 de la mañana"
  @override
  String dayAndTime(DateTime d) => '${dayMonthLong(d)}, ${timeOfDay(d)}';

  /// "sábado, 15 de noviembre"
  @override
  String dayMonthLong(DateTime d) => '${days[d.weekday - 1]}, ${d.day} de ${months[d.month - 1]}';

  /// "4 oct"
  @override
  String dayMonth(DateTime d) => '${d.day} ${_shortMonths[d.month - 1]}';

  /// "agosto de 1998"
  @override
  String monthYear(DateTime d) => '${months[d.month - 1]} de ${d.year}';

  @override
  String givenLong(DateTime d, DatePrecision p) => switch (p) {
        DatePrecision.month => monthYear(d),
        DatePrecision.year => '${d.year}',
        DatePrecision.day || DatePrecision.unset => longDate(d),
      };

  /// "23 ago 1998", "ago 1998", "1998"
  @override
  String givenShort(DateTime d, DatePrecision p) => switch (p) {
        DatePrecision.month => '${_shortMonths[d.month - 1]} ${d.year}',
        DatePrecision.year => '${d.year}',
        DatePrecision.day || DatePrecision.unset => shortDate(d),
      };

  // ---- entering a past blessing ----
  @override
  String get enterPast => 'Anotar una bendición pasada';
  @override
  String get enterPastHint => 'Escribe o pega las palabras de una bendición que tienes por escrito';
  @override
  String get givenField => 'Fecha';
  @override
  String get whenGiven => '¿Cuándo se dio?';
  @override
  String get givenHint => 'Abre la fecha';
  @override
  String get typeOrPaste => 'Escribe aquí las palabras, o pégalas de una vez.';
  @override
  String get paste => 'Pegar';
  @override
  String get pasteHint => 'Pone las palabras que copiaste';
  @override
  String get fullDateChoice => 'Fecha exacta';
  @override
  String get monthAndYear => 'Mes y año';
  @override
  String get yearOnly => 'Solo el año';
  @override
  String get monthWheel => 'Mes';
  @override
  String get dayWheel => 'Día';
  @override
  String get yearWheel => 'Año';
  @override
  String precisionNote(DatePrecision p, DateTime d) => switch (p) {
        DatePrecision.month => 'Solo se sabe el mes. Su luz se sitúa a mediados de ${monthYear(d)}.',
        DatePrecision.year => 'Solo se sabe el año. Su luz se sitúa a mediados de ${d.year}.',
        _ => '',
      };
  @override
  String get enteredNote => 'Anotada de una copia escrita, no grabada.';
  @override
  String get doneNeedsDateAndWords => 'Necesita una fecha y las palabras';

  /// Feminine, for "bendición" and "grabación": "Una", "Dos" ... "Doce", then digits.
  @override
  String count(int n) {
    const words = ['Ninguna', 'Una', 'Dos', 'Tres', 'Cuatro', 'Cinco', 'Seis', 'Siete', 'Ocho', 'Nueve', 'Diez', 'Once', 'Doce'];
    return n < words.length ? words[n] : '$n';
  }

  // ---- home ----
  @override
  String get forMe => 'Para mí';
  @override
  String get showAsList => 'Ver como lista';
  @override
  String get showAsSky => 'Ver como cielo';
  @override
  String get readBlessing => 'Leer esta bendición';
  @override
  String get earlier => 'Bendición anterior';
  @override
  String get later => 'Bendición siguiente';
  @override
  String get rulerLabel => 'Bendiciones por fecha';
  @override
  String get newBlessing => 'Nueva bendición';
  @override
  String from(String name) => 'De $name';
  @override
  String get firstRun => 'Cuando se grabe una bendición, una luz aparecerá aquí.';
  @override
  String toReview(int n) => '$n por revisar';
  @override
  String toReviewLabel(int n) =>
      n == 1 ? 'Una bendición por revisar. Ábrela.' : '$n bendiciones por revisar. Abre la más antigua.';
  @override
  String get notReviewedNote => 'Sin revisar';

  /// "Cinco bendiciones desde junio de 2024", "Una bendición desde junio de 2024"
  @override
  String countLine(int n, DateTime first, {bool yearOnly = false}) {
    if (n == 0) return 'Todavía no hay bendiciones';
    return '${count(n)} ${n == 1 ? 'bendición' : 'bendiciones'} desde ${yearOnly ? '${first.year}' : '${months[first.month - 1]} de ${first.year}'}';
  }

  // ---- search ----
  @override
  String get searchBlessings => 'Buscar bendiciones';
  @override
  String get clearSearch => 'Borrar búsqueda';
  @override
  String get searchEmpty => 'Escribe para buscar';
  @override
  String get searchNoMatches => 'Sin coincidencias';
  @override
  String get searchUnavailable => 'No se puede buscar';
  @override
  String searchToggle(int n, {required bool expanded}) => expanded ? 'Ocultar $n coincidencias' : 'Mostrar $n coincidencias';

  // ---- recording ----
  @override
  String get close => 'Cerrar';
  @override
  String get begin => 'Comenzar';
  @override
  String get beginLabel => 'Comenzar. No se graba nada hasta que lo presiones';
  @override
  String get nothingRecorded => 'No se graba nada hasta que lo presiones.';
  @override
  String get couldNotStart => 'No se pudo activar el micrófono, así que no se grabó nada. Inténtalo de nuevo en un momento.';
  @override
  String get listening => 'Escuchando';
  @override
  String get discard => 'Descartar';
  @override
  String get amen => 'Amén';
  @override
  String get holdToDiscard => 'Mantén presionado para descartar';
  @override
  String get holdToFinish => 'Mantén presionado para terminar';
  @override
  String get discardLabel => 'Descartar. Mantén presionado para descartar esta grabación';
  @override
  String get amenLabel => 'Amén. Mantén presionado para terminar';
  @override
  String get amenTapHint => 'terminar la grabación';
  @override
  String get discardTapHint => 'elegir si descartar';
  @override
  String get discardTitle => '¿Descartar esta grabación?';
  @override
  String get discardBody => 'No se guardará nada de ella. Sigue escuchando mientras decides.';
  @override
  String get keepListening => 'Seguir escuchando';
  @override
  String get paused => 'En pausa';

  // ---- language ----
  @override
  String languageName(SpeechLanguage l) => switch (l) {
        SpeechLanguage.english => 'English',
        SpeechLanguage.spanish => 'Español',
      };
  @override
  String languageLabel(SpeechLanguage l) => 'Idioma de la bendición: ${languageName(l)}';

  // ---- permission ----
  @override
  String refused({required bool microphone, required bool speech}) => microphone && speech
      ? 'El micrófono y el reconocimiento de voz están desactivados para Upon Thy Head.'
      : microphone
          ? 'El micrófono está desactivado para Upon Thy Head.'
          : 'El reconocimiento de voz está desactivado para Upon Thy Head.';

  /// The iPhone's own Settings app, by the name Latin American iOS gives it.
  @override
  String get openSettings => 'Abrir Configuración';
  @override
  String get untitled => 'Bendición';

  // ---- after amen ----
  @override
  String get wordsKept => 'Las palabras están guardadas';
  @override
  String get writingWords => 'Escribiendo las palabras…';
  @override
  String get recordingKeptBody => 'La grabación se queda en este teléfono hasta que hayas revisado las palabras. Después se borra.';
  @override
  String get noWordsHeard => 'No se oyeron palabras';
  @override
  String get recordingKept => 'La grabación está guardada';
  @override
  String get unlockToSeeIt => 'Desbloquea para verla.';
  @override
  String get wordsNotWrittenYet =>
      'Todavía no se pudieron escribir las palabras en este teléfono. La grabación se queda aquí hasta que se pueda.';
  @override
  String get wordsNotWritten => 'Esta vez no se pudieron escribir las palabras. La grabación se queda en este teléfono.';
  @override
  String get reviewNow => 'Revisar ahora';
  @override
  String get saveForLater => 'Guardar para después';

  // ---- a recording kept when the app closed ----
  @override
  String recoveredTitle(int n) => n == 1 ? 'Se guardó una grabación' : 'Se guardaron ${count(n).toLowerCase()} grabaciones';

  /// "La app se cerró mientras se grababa una bendición el sábado 15 de noviembre, a las 9:40 de la noche. ..."
  @override
  String recoveredBody(List<DateTime> began) {
    final d = began.first;
    return began.length == 1
        ? 'La app se cerró mientras se grababa una bendición el ${days[d.weekday - 1]} ${d.day} de ${months[d.month - 1]}, '
            '${_atTime(d)}. Lo que se había grabado está guardado.'
        : 'La app se cerró mientras se grababan ${count(began.length).toLowerCase()} bendiciones. '
            'Lo que se había grabado está guardado.';
  }

  @override
  String get recoveredLater => 'Más tarde';

  // ---- reading ----
  @override
  String get back => 'Volver al cielo';
  @override
  String get edit => 'Editar';
  @override
  String blessingFrom(String name) => 'Una bendición de $name';
  @override
  String forName(String name) => 'Para $name';
  @override
  String get asSpoken => 'Las palabras tal como se dijeron.';
  @override
  String get noWords => 'Todavía no se han guardado palabras para esta bendición.';
  @override
  String overheadNote(DateTime local, {required bool daylight}) =>
      'Su luz guarda el lugar del cielo que estaba justo encima ${_atTime(local)}${daylight ? ', detrás de la luz del día.' : '.'}';
  @override
  String get ringNote => 'Su luz guarda su lugar en el tiempo, en el anillo del cielo que está en lo alto.';

  // ---- editing ----
  @override
  String get editTitle => 'Editar esta bendición';
  @override
  String get titleField => 'Título';
  @override
  String get fromField => 'De';
  @override
  String get save => 'Guardar';
  @override
  String get cancel => 'Cancelar';

  // ---- review ----
  @override
  String get done => 'Listo';
  @override
  String get review => 'Revisar';
  @override
  String get reviewThis => 'Revisar esta bendición';
  @override
  String get notReviewed => 'Todavía sin revisar. La grabación se queda en este teléfono hasta que termines.';
  @override
  String get backFromReview => 'Atrás. Todo lo que escribiste se guarda';
  @override
  String get titlePlaceholder => 'Bendición';
  @override
  String get titleLabel => 'Título';
  @override
  String get forField => 'Para';
  @override
  String get fromLabel => 'De: quién dio la bendición';
  @override
  String get forLabel => 'Para: a quién se le dio';
  @override
  String get namePlaceholder => 'Nombre';
  @override
  String get tags => 'Etiquetas';
  @override
  String get addTag => 'Agregar una etiqueta';
  @override
  String removeTag(String t) => 'Quitar la etiqueta $t';
  @override
  String suggestTag(String t) => 'Agregar la etiqueta $t';
  @override
  String get play => 'Reproducir la grabación';
  @override
  String get pause => 'Pausar';
  @override
  String get back10 => 'Retroceder diez segundos';
  @override
  String get playbackPosition => 'Posición de reproducción';
  @override
  String elapsed(String at, String of) => '$at de $of';
  @override
  String get wordsLabel => 'Las palabras';
  @override
  String get wordsNotWrittenHere =>
      'No se pudieron escribir las palabras en este teléfono. Escucha la grabación y escríbelas aquí.';
  @override
  String get noWordsHeardHere => 'No se oyeron palabras. Escucha la grabación y escríbelas aquí.';
  @override
  String get typeWords => 'Escribe las palabras';
  @override
  String get finishTitle => '¿Terminaste de revisar?';
  @override
  String get finishBody => 'La grabación se borrará de este teléfono. Las palabras se quedan.';
  @override
  String get finish => 'Terminar';
  @override
  String get notYet => 'Todavía no';

  // ---- deleting ----
  @override
  String get deleteBlessing => 'Eliminar esta bendición';
  @override
  String get deleteTitle => '¿Eliminar esta bendición?';
  @override
  String get deleteBody => 'Sus palabras se quitarán de este teléfono. Esto no se puede deshacer.';
  @override
  String get delete => 'Eliminar';
  @override
  String get keep => 'Conservar';

  // ---- polish ----
  @override
  String get polishWords => 'Pulir las palabras';
  @override
  String get polishWordsHint => 'Quita las muletillas y las palabras repetidas sin querer. Cada cambio se puede deshacer.';
  @override
  String get nothingToPolish => 'No hay nada que pulir.';
  @override
  String get spokenWords => 'Las palabras dichas';
  @override
  String get polishedForReading => 'Pulidas para leer';
  @override
  String changes(int n) => n == 1 ? '1 cambio' : '$n cambios';
  @override
  String keptOf(int k, int n) => k == 1 ? 'Se conserva 1 de $n' : 'Se conservan $k de $n';
  @override
  String get originalWords => 'Palabras originales';
  @override
  String polishedRow(int kept, int n) => kept == n ? changes(n) : kept == 0 ? originalWords : keptOf(kept, n);
  @override
  String get restoreAll => 'Restaurar todo';
  @override
  String get usePolished => 'Usar pulidas';
  @override
  String get restoreOriginal => 'Restaurar original';
  @override
  String get next => 'Siguiente';
  @override
  String get original => 'Original';
  @override
  String get polished => 'Pulido';
  @override
  String get leftOut => 'Omitido';
  @override
  String get previousChange => 'Cambio anterior';
  @override
  String get nextChange => 'Cambio siguiente';
  @override
  String stepOf(int i, int n) => '$i de $n';
  @override
  String get sizeLight => 'leve';
  @override
  String get sizeModerate => 'moderado';
  @override
  String get sizeHeavy => 'grande';
  @override
  String get changeLight => 'Cambio leve';
  @override
  String get changeModerate => 'Cambio moderado';
  @override
  String get changeHeavy => 'Cambio grande';
  @override
  String get kindFiller => 'Muletilla quitada';
  @override
  String get kindRepeat => 'Palabra repetida quitada';
  @override
  String get kindReworded => 'Reformulado';
  @override
  String get kindGrammar => 'Gramática corregida';
  @override
  String get kindPunctuation => 'Puntuación';
  @override
  String get kindWord => 'Palabra corregida';
  @override
  String get kindCapital => 'Mayúscula';
  @override
  String get kindParagraph => 'Párrafo nuevo';
  @override
  String get polishing => 'Puliendo…';
  @override
  String get polishWordsHintModel => 'Quita las muletillas y las palabras repetidas sin querer, añade la puntuación y corrige las palabras que se oyeron mal. Cada cambio se puede deshacer.';
  @override
  String changeLabel(String size, String kind, String was, String now, bool kept) =>
      '$size. $kind. Original: $was. Pulido: ${now.isEmpty ? leftOut : now}. '
      '${kept ? 'Se usan las palabras pulidas' : 'Se restauraron las palabras originales'}.';
  @override
  String polishedFrom(int kept) =>
      'Pulidas a partir de las palabras dichas, con $kept ${kept == 1 ? 'pequeño cambio' : 'pequeños cambios'}. '
      'Las originales se guardan junto a ellas.';
  @override
  String get reviewChanges => 'Revisar los cambios';

  // ---- the app lock ----
  @override
  String get locked => 'Bloqueado';
  @override
  String get unlock => 'Desbloquear';
  @override
  String get unlockReason => 'Desbloquea tus bendiciones';
  @override
  String get turnOffLockReason => 'Desactivar el bloqueo de la app';
  @override
  String get more => 'Configuración';

  // ---- settings ----
  @override
  String get settings => 'Configuración';
  @override
  String get backFromSettings => 'Volver al cielo';
  @override
  String get appLock => 'Bloqueo de la app';
  @override
  String lockHint(LockMethod m) => 'Pide ${switch (m) {
        LockMethod.faceId => 'Face ID',
        LockMethod.touchId => 'Touch ID',
        LockMethod.opticId => 'Optic ID',
        _ => 'tu código',
      }} al abrir la app. Para grabar nunca hace falta.';
  @override
  String get noPasscode => 'Configura un código en este iPhone para bloquear tus bendiciones.';
  @override
  String get recordingLanguage => 'Idioma para grabar';
  @override
  String get recordingLanguageHint =>
      'El idioma en que empiezan las grabaciones nuevas. Si eliges uno en la pantalla Comenzar, también cambia aquí.';
  @override
  String get sameAsPhone => 'Igual que este iPhone';
  @override
  String get whereGiven => 'Dónde se dan las bendiciones';
  @override
  String get nearTemple => 'Cerca del Templo de Salt Lake';
  @override
  String near(double lat, double lon) =>
      'Cerca de ${lat.abs().toStringAsFixed(1)}° ${lat < 0 ? 'S' : 'N'}, ${lon.abs().toStringAsFixed(1)}° ${lon < 0 ? 'O' : 'E'}';
  @override
  String get whereHint => 'Decide en qué anillo del cielo quedan las luces. Solo se guarda un lugar aproximado.';
  @override
  String get useMyLocation => 'Usar mi ubicación';
  @override
  String get about => 'Acerca de';
  @override
  String get aboutBody => 'Tus palabras se quedan en este iPhone. Nada sale de él a menos que lo compartas.';
  @override
  String get privacy => 'Privacidad';
  @override
  String get terms => 'Términos';
  @override
  String get credits => 'El cielo es el cielo real. Las estrellas y sus nombres: la base de datos HYG de David Nash, CC BY-SA 4.0. '
      'Las figuras de las constelaciones: d3-celestial de Olaf Frohn, licencia BSD de 3 cláusulas. '
      'La Vía Láctea: NASA/Goddard Space Flight Center Scientific Visualization Studio, con datos de Gaia de ESA/Gaia/DPAC. '
      'Tipografía: Newsreader de Production Type, SIL Open Font License 1.1.';
  @override
  String version(String v) => 'Versión $v';

  // ---- compartir ----
  /// "3 de marzo de 2026"
  @override
  String fullDate(DateTime d) => '${d.day} de ${months[d.month - 1]} de ${d.year}';
  @override
  String get share => 'Compartir';
  @override
  String get shareTitle => 'Compartir esta bendición';
  @override
  String get asText => 'Como texto';
  @override
  String get asTextHint => 'Las palabras, para pegar o enviar en un mensaje.';
  @override
  String get asPdf => 'Como PDF';
  @override
  String get asPdfHint => 'Una página para imprimir o guardar.';
  @override
  String get shareNote => 'Una vez que sale de este teléfono, ya no es privada.';
  @override
  String pageOf(int n, int total) => '$n de $total';

  // ---- el archivo de bendición ----
  @override
  String get asFile => 'Como archivo de bendición';
  @override
  String get asFileHint => 'Se abre en Upon Thy Head en otro iPhone.';
  @override
  String get asFileHintAndroid => 'Se abre en Upon Thy Head en otro teléfono.';
  @override
  String get aBlessing => 'Una bendición';
  @override
  String get receiveAsk => '¿Guardarla con tus bendiciones?';
  @override
  String get receiveKeep => 'Guardar';
  @override
  String get notNow => 'Ahora no';
  @override
  String get alreadyHave => 'Ya tienes esta bendición.';
  @override
  String get alreadyDifferent => 'Ya tienes esta bendición, y esta copia es diferente.';
  @override
  String get replaceMine => 'Reemplazar la mía';
  @override
  String get keepMine => 'Conservar la mía';
  @override
  String get fileNewer => 'Esta bendición se hizo con una versión más reciente de Upon Thy Head. Actualiza la app para abrirla.';
  @override
  String get fileUnreadable => 'No se pudo leer este archivo.';
  @override
  String get ok => 'OK';

  // ---- enviar por enlace, y para entregar ----
  @override
  String get sendBlessing => 'Enviar esta bendición';
  @override
  String get keepNote => 'Podrán guardarla en Upon Thy Head.';
  @override
  String get onlyWords => 'Solo las palabras';
  @override
  String get textChip => 'Texto';
  @override
  String get pdfChip => 'PDF';
  @override
  String get shareFoot => 'Esto envía un enlace. Quien lo tenga puede leer la bendición.';
  @override
  String get linkMaking => 'Creando el enlace…';
  @override
  String get linkMade => 'Enlace creado';
  @override
  String get linkLine => 'Quien tenga este enlace puede leerla. Deja de funcionar en 30 días.';
  @override
  String get linkLine2 => 'Se cierra en este teléfono antes de salir. El servidor guarda la copia cerrada, nunca la llave.';
  @override
  String get sendLink => 'Enviar el enlace';
  @override
  String get copyLink => 'Copiar enlace';
  @override
  String get linkCopied => 'Copiado';
  @override
  String get yourLinks => 'Tus enlaces';
  @override
  String get offLine => 'Sin internet no se puede crear un enlace ahora.';
  @override
  String get sendFile => 'Enviar como archivo';
  @override
  String get fileNote => 'Solo se abre en Upon Thy Head.';
  @override
  String get linkSlowDown => 'Se crearon demasiados enlaces desde esta red. Inténtalo de nuevo en unos minutos.';
  @override
  String get linkFull => 'Hoy ya no se pueden crear más enlaces. Inténtalo mañana.';
  @override
  String get linkTooBig => 'Esta bendición es demasiado larga para un enlace.';
  @override
  String get linkUnavailable => 'Ahora no se puede crear un enlace.';
  @override
  String get fileNotSent => 'Ahora no se pudo enviar esta bendición como archivo.';
  @override
  String get linksLede => 'Cada enlace deja de funcionar en su fecha. Puedes detenerlo antes.';
  @override
  String get linksNone => 'Todavía no hay enlaces. Cada uno que envíes estará aquí.';
  @override
  String get stop => 'Detener';
  @override
  String get stopQ => '¿Detener este enlace?';
  @override
  String get stopBody => 'Ya no se abrirá y se borra la copia cerrada. Quien ya guardó la bendición la conserva.';
  @override
  String get stopRingBody => 'Ya no se abrirá y se borra la copia cerrada. Quien ya guardó bendiciones de este enlace las conserva.';
  @override
  String get stopLink => 'Detener';
  @override
  String get stopOffline => 'Sin internet no se detuvo el enlace. Todavía funciona.';
  @override
  String get stopFailed => 'No se pudo detener el enlace ahora. Inténtalo más tarde.';
  @override
  String get linkStoppedTitle => 'Este enlace dejó de funcionar.';
  @override
  String get linkStoppedBody => 'Los enlaces duran 30 días, o menos si quien lo envió lo detiene. Pídele que lo vuelva a enviar.';
  @override
  String get onItsWay => 'Esta bendición va en camino.';
  @override
  String get onItsWayBody => 'Conéctate a internet y vuelve a abrir el enlace.';
  @override
  String get linkNoKey => 'Este enlace está incompleto.';
  @override
  String get linkNoKeyBody => 'Le falta una parte. Pide que te lo envíen de nuevo.';
  @override
  String get linkNotNow => 'No se pudo traer esta bendición ahora.';
  @override
  String get linkNotNowBody => 'Vuelve a abrir el enlace en un rato.';
  @override
  String get linkUnreadable => 'No se pudo abrir este enlace.';
  @override
  String get deleteLiveBody => 'Su enlace todavía funciona. Al eliminar la bendición también se detiene el enlace, y no se puede deshacer.';
  @override
  String get deleteStopOffline => 'Sin internet no se pudo detener su enlace. No se eliminó nada.';
  @override
  String get forMeChoice => 'Para mí';
  @override
  String get passingAlong => 'Para entregar';
  @override
  String get toPassAlong => 'Para entregar';
  @override
  String get toPassAlongLede => 'Bendiciones grabadas para otra persona. No tienen luz en tu cielo.';
  @override
  String get toPassAlongNone => 'Nada para entregar.';
  @override
  String get notSentYet => 'Aún no enviada';
  @override
  String get sentTitle => 'Enviada';
  @override
  String get sentBody => '¿Guardar una copia en este teléfono o eliminarla ahora?';
  @override
  String get sentDeleteNote => 'Su enlace sigue funcionando hasta que se detenga.';
  @override
  String get sentFileDeleteNote => 'Eliminar esta copia no borra el archivo compartido.';
  @override
  String get passingDeleteBody => 'Se quita de este teléfono. Un enlace ya enviado sigue funcionando hasta que se detenga.';
  @override
  String get whoFor => 'De quién es';
  @override
  String linkSentStops(DateTime sent, DateTime stops, DateTime now) => '${_sameDay(sent, now) ? 'Enviado hoy' : 'Enviado el ${sent.day} de ${months[sent.month - 1]}'} · hasta el ${stops.day} de ${months[stops.month - 1]}';
  @override
  String linkStoppedOn(DateTime d) => 'Detenido el ${d.day} de ${months[d.month - 1]}';
  @override
  String linkEndedOn(DateTime d) => 'Dejó de funcionar el ${d.day} de ${months[d.month - 1]}';
  @override
  String sentOn(DateTime d) => 'Enviada el ${d.day} de ${months[d.month - 1]}';
  @override
  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  // ---- la primera vez ----
  @override
  String get appName => 'Upon Thy Head';
  @override
  String get welcome1 => 'Graba una bendición mientras se da.';
  @override
  String get welcome2 => 'Las palabras se escriben en este teléfono. Nada sale de él si tú no lo compartes.';
  @override
  String get welcome3 => 'Las palabras tal como se dijeron siempre se guardan.';
  @override
  String get welcomeFree => 'Gratis. Sin cuenta. Sin anuncios.';
  @override
  String get continueLabel => 'Continuar';
  @override
  String get permsTitle => 'Primero, unas cosas';
  @override
  String get permsLede => 'Toca Permitir junto a cada una y el teléfono te preguntará.';
  @override
  String get permsLedeAndroid => 'Toca Permitir y el teléfono te preguntará.';
  @override
  String get microphone => 'Micrófono';
  @override
  String get microphoneWhy => 'Para oír la bendición mientras se da.';
  @override
  String get speechRecognition => 'Reconocimiento de voz';
  @override
  String get speechWhy => 'Para escribir las palabras, en este teléfono.';
  @override
  String get location => 'Ubicación';
  @override
  String get locationWhy => 'Para encontrar el cielo sobre ti, no el del Templo de Salt Lake. Con «Permitir una vez» basta.';
  @override
  String get locationWhyAndroid => 'Para encontrar el cielo sobre ti, no el del Templo de Salt Lake. Con «Solo esta vez» basta.';
  @override
  String get faceIdWhy => 'Para mantener tus bendiciones bloqueadas.';
  @override
  String get locationOff => 'Se usará el cielo sobre el Templo de Salt Lake.';
  @override
  String get requiredMark => 'Obligatorio';
  @override
  String get optionalMark => 'Opcional';
  @override
  String get allowLabel => 'Permitir';
  @override
  String get settingsButton => 'Configuración';
  @override
  String get notAnswered => 'Sin responder';
  @override
  String get allowed => 'Permitido';
  @override
  String get askingNow => 'El teléfono está preguntando';
  @override
  String get tryTitle => '¿Probar primero con unas palabras?';
  @override
  String get tryBody => 'Di cualquier cosa y luego mantén presionado Amén. Verás lo que escribió el teléfono. No se guarda nada.';
  @override
  String get tryIt => 'Probar';
  @override
  String get practice => 'Práctica';
  @override
  String get practiceListening => 'Escuchando, de práctica';
  @override
  String get practiceHint => 'Es solo una práctica. No se guarda nada.';
  @override
  String get phoneWrote => 'Lo que escribió el teléfono';
  @override
  String get practiceKept => 'No se guarda nada de la práctica.';
  @override
  String get practiceWriting => 'Escribiendo las palabras…';
  @override
  String get practiceUnavailable => 'Este teléfono todavía no puede escribir las palabras en este idioma. Una grabación de verdad sí se guarda, y sus palabras se escriben cuando el teléfono pueda.';
  @override
  String get practiceSilent => 'No se oyó nada. Inténtalo de nuevo cuando grabes una bendición.';
  @override
  String get practiceFailed => 'Esta vez no se pudieron escribir las palabras.';
  @override
  String get sharedWithYou => 'Alguien compartió una bendición contigo.';
  @override
  String get faceIdKeepReason => 'Mantener tus bendiciones bloqueadas';
  @override
  String offWord({bool feminine = false, bool plural = false}) => '${feminine ? 'Desactivada' : 'Desactivado'}${plural ? 's' : ''}';
  @override
  String allowFor(String name) => 'Permitir ${_lowerName(name)}';
  @override
  String settingsFor(String name) => 'Abrir Configuración para permitir ${_lowerName(name)}';
  @override
  String stillNeeded({required bool microphone, required bool speech}) => microphone && speech
      ? 'Permite el micrófono y el reconocimiento de voz para seguir.'
      : microphone
          ? 'Permite el micrófono para seguir.'
          : 'Permite el reconocimiento de voz para seguir.';

  @override
  String get sameAsPhoneAndroid => 'Igual que este teléfono';
  @override
  String get aboutBodyAndroid => 'Tus palabras se quedan en este teléfono. Nada sale de él a menos que lo compartas.';
  @override
  String get creditsAndroid => 'La voz en Android: whisper.cpp, OpenAI Whisper y Silero VAD, licencia MIT.';
  @override
  String get notifications => 'Notificaciones';
  @override
  String get notificationsWhy => 'Para que veas que sigue grabando cuando el teléfono está bloqueado.';
  @override
  String get screenLock => 'Bloqueo de pantalla';
  @override
  String get fingerprintOrScreenLock => 'Huella digital o bloqueo de pantalla';
  @override
  String get lockWhyAndroid => 'Para mantener tus bendiciones bloqueadas. Permitir lo activa y lo pide una vez.';
  @override
  String get noScreenLock =>
      'Este teléfono no tiene bloqueo de pantalla, así que cualquiera puede abrir esta app. Configura uno para bloquear tus bendiciones.';
  @override
  String get setScreenLock => 'Configurar un bloqueo de pantalla';
  @override
  String get settingsForScreenLock => 'Abrir Configuración para configurar un bloqueo de pantalla';
  @override
  String lockHintAndroid(LockMethod m) =>
      'Pide ${m == LockMethod.fingerprint ? 'tu huella digital o tu bloqueo de pantalla' : 'tu bloqueo de pantalla'} al abrir la app. Para grabar nunca hace falta.';
  @override
  String get wordsLater =>
      'Las palabras se escribirán en este teléfono cuando termine su descarga única. La grabación se queda aquí hasta entonces.';
  @override
  String get wordsLaterHere =>
      'Las palabras se escribirán en este teléfono cuando termine su descarga única. La grabación se guarda hasta entonces. También puedes escribirlas aquí.';
  @override
  String get finishBodyLater => 'La grabación se queda en este teléfono hasta que se escriban sus palabras. Después se borra.';
  @override
  String get finishBodyNoWords => 'La grabación se borrará de este teléfono. No se escribió ninguna palabra a partir de ella.';
  @override
  String get modelTitle => 'Escribir las palabras';
  @override
  String modelBody(int mb) =>
      'Una descarga única de $mb MB permite que este teléfono escriba tus bendiciones en palabras. Tu voz nunca sale del teléfono.';
  @override
  String get download => 'Descargar';
  @override
  String get laterButton => 'Más tarde';
  @override
  String get modelMetered => 'Esto usará datos móviles.';
  @override
  String modelProgress(int got, int total) => 'Descargando… $got de $total MB';
  @override
  String get modelWaiting => 'Esperando una conexión. La descarga sigue sola.';
  @override
  String get modelChecking => 'Comprobando la descarga…';
  @override
  String get modelReady => 'Listo. Este teléfono ya puede escribir tus bendiciones en palabras.';
  @override
  String modelNoRoom(int mb) => 'Este teléfono necesita $mb MB más de espacio libre para la descarga. Libera espacio y vuelve a intentarlo.';
  @override
  String get modelChecksum => 'La descarga no llegó completa o no era correcta, así que no se usó. Vuelve a intentarlo.';
  @override
  String get modelServer => 'No se encontró la descarga. Vuelve a intentarlo más tarde.';
  @override
  String get tryAgain => 'Volver a intentar';
  @override
  String piecesWritten(int done, int total) => total == 1 ? '$done de 1 parte escrita' : '$done de $total partes escritas';
  @override
  String get writingQuiet => 'Se sigue escribiendo mientras la app está abierta. Si sales, continúa desde aquí la próxima vez.';
  @override
  String carriedOn(int piece) => 'Continuó desde la parte $piece, donde se había quedado.';
  @override
  String get wordsCheck => 'Escritas en este teléfono. Escucha la grabación para revisarlas: alguna palabra puede faltar.';
  @override
  String get modelSetting => 'Escribir las palabras';
  @override
  String modelOnPhone(int mb) => 'En este teléfono, $mb MB';
  @override
  String get modelNotDownloaded => 'Sin descargar';
  @override
  String get remove => 'Quitar';
  @override
  String get microphoneRefusedAndroid => 'El micrófono no está permitido para Upon Thy Head.';
  @override
  String get microphoneSettingsAndroid => 'En Configuración, toca Permisos y luego Micrófono.';
  @override
  String get allowMicrophone => 'Permitir el micrófono';

  // ---- familiares: un anillo para cada uno (people/) ----
  @override
  String forPerson(String name) => 'Para $name';
  @override
  String skySwitchLabel(String shown) => '$shown. Elige de quién son las bendiciones que se muestran';
  @override
  String get addFamilyMember => 'Agregar a un familiar';
  @override
  String get manageFamily => 'Administrar la familia';
  @override
  String get addFamilyLede => 'Para un hijo, una hija o cualquier persona de tu familia. Sus bendiciones se guardan en este teléfono, en un anillo propio.';
  @override
  String get personName => 'Nombre';
  @override
  String get born => 'Nació';
  @override
  String get bornNotSet => 'Agregar el día';
  @override
  String get bornNote => 'Opcional. Su anillo comienza ese día.';
  @override
  String get add => 'Agregar';
  @override
  String get noDate => 'Sin fecha';
  @override
  String emptyRing(String name) => 'Cuando se grabe una bendición para $name, una luz aparecerá aquí.';
  @override
  String get manageLede => 'Cada uno tiene su propio anillo. Abre uno para cambiar el nombre o la fecha de nacimiento.';
  @override
  String get manageNone => 'Todavía no hay familiares.';
  @override
  String removePerson(String name) => 'Quitar a $name';
  @override
  String removeTitle(String name) => '¿Quitar a $name?';
  @override
  String removeBody(String name, int blessings) => switch (blessings) {
        0 => 'El anillo de $name se quitará de este teléfono. No tiene bendiciones.',
        1 => 'La única bendición del anillo de $name se irá de este teléfono. Esto no se puede deshacer.',
        _ => 'Las ${count(blessings).toLowerCase()} bendiciones del anillo de $name se irán de este teléfono. Esto no se puede deshacer.',
      };
  @override
  String removeUnfinished(int n, {required int of}) => of == 1
      ? 'Aún no está terminada. Las bendiciones sin terminar nunca se envían al entregar un anillo.'
      : n == 1
      ? 'Una de ellas aún no está terminada. Las bendiciones sin terminar nunca se envían al entregar un anillo.'
      : '${count(n)} de ellas aún no están terminadas. Las bendiciones sin terminar nunca se envían al entregar un anillo.';
  @override
  String removeNotSent(int n, {required int of}) => of == 1
      ? 'No iba en el anillo que enviaste.'
      : n == 1
          ? 'Una de ellas no iba en el anillo que enviaste.'
          : '${count(n)} de ellas no iban en el anillo que enviaste.';
  @override
  String get welcomeFamily => 'Guarda bendiciones para ti y para tus hijos.';
  @override
  String bornOn(DateTime d) => 'Nació el ${d.day} de ${months[d.month - 1]} de ${d.year}';
  @override
  String get editPersonLede => 'Su anillo comienza el día en que nació, si se indica.';

  // ---- entregar un anillo a su propio teléfono ----
  @override
  String handOverRow(String name) => 'Entregar las bendiciones de $name';
  @override
  String ringOf(String name) => 'El anillo de $name';
  @override
  String get keptByLabel => 'Guardadas por';
  @override
  String get keptByHint => 'Tu nombre';
  @override
  String sendRing(String name) => 'Enviar el anillo de $name';
  @override
  String ringKeepNote(String name) => '$name podrá guardarlas en Upon Thy Head.';
  @override
  String get ringFoot => 'Esto envía un enlace. Quien lo tenga puede leer estas bendiciones.';
  @override
  String get ringSent => 'Enviado';
  @override
  String keepOrDelete(String name) => '¿Guardar el anillo de $name en este teléfono o eliminarlo ahora?';
  @override
  String keepOrDeleteBody(String name) => 'Si lo guardas, las bendiciones que agregues después también se pueden enviar a $name.';
  @override
  String ringNotSentYet(String name) => 'El enlace está listo. Envíaselo a $name cuando quieras.';
  @override
  String ringTooBig(String name) => 'El anillo de $name es demasiado grande para enviarlo en un solo enlace.';
  @override
  String handedOn(String name, DateTime d, {DateTime? now}) =>
      'Entregado a $name el ${d.day} de ${months[d.month - 1]}${d.year == (now ?? DateTime.now()).year ? '' : ' de ${d.year}'}';
  @override
  String _since(DateTime d, bool yearOnly) => yearOnly ? '${d.year}' : monthYear(d);
  @override
  String get ringWelcome => 'Tus bendiciones se guardaron para ti.';
  @override
  String ringWelcomeBody(String keptBy, int n, DateTime first, {bool yearOnly = false}) {
    final since = _since(first, yearOnly);
    if (n == 1) {
      return keptBy.isEmpty
          ? 'Se guardó una bendición para ti, desde $since. Léela primero y luego guárdala.'
          : '$keptBy guardó una bendición para ti, desde $since. Léela primero y luego guárdala.';
    }
    final what = '${count(n).toLowerCase()} bendiciones';
    return keptBy.isEmpty
        ? 'Se guardaron $what para ti, desde $since. Léelas primero y luego guárdalas.'
        : '$keptBy guardó $what para ti, desde $since. Léelas primero y luego guárdalas.';
  }

  @override
  String ringMore(int n) => n == 1 ? 'Una bendición más para ti' : '${count(n)} bendiciones más para ti';
  @override
  String ringMoreBody(String keptBy, DateTime first, DateTime last, {bool firstYearOnly = false, bool lastYearOnly = false, bool one = false}) {
    final a = _since(first, firstYearOnly), b = _since(last, lastYearOnly);
    final range = a == b ? a : 'de $a a $b';
    // una bendición: singular and feminine, as the plural is
    final kept = one ? 'Guardada' : 'Guardadas';
    final rest = one ? 'Se une a tu anillo según su fecha. Léela primero y luego guárdala.' : 'Se unen a tu anillo según sus fechas. Léelas primero y luego guárdalas.';
    return '${keptBy.isEmpty ? '${range[0].toUpperCase()}${range.substring(1)}' : '$kept por $keptBy, $range'}. $rest';
  }

  @override
  String ofTotal(int i, int n) => '$i de $n';
  @override
  String get keepThem => 'Guardarlas';
  @override
  String get keepIt => 'Guardarla';
  @override
  String get ringAlreadyHave => 'Ya tienes estas bendiciones.';
  @override
  String keptForYouBy(List<String> names) => 'Guardadas para ti por ${_and(names)}';
  @override
  String _and(List<String> n) => n.length <= 1 ? n.join() : '${n.take(n.length - 1).join(', ')} ${_eBefore(n.last) ? 'e' : 'y'} ${n.last}';

  /// "y" is "e" before a word that begins with the sound of i ("Ana e Isabel", "Ana e Hilda"), but
  /// not where that i glides into the next vowel ("Ana y Hiedra", "Ana y Ian") or is a Y ("y Yolanda").
  static bool _eBefore(String name) {
    // what is said first: past any opening quotation mark or bracket ("«Isabel»")
    final w = name.trim().toLowerCase().replaceFirst(RegExp(r'^[^\p{L}]+', unicode: true), '');
    if (RegExp(r'^h?í').hasMatch(w)) return true;
    return RegExp(r'^h?i').hasMatch(w) && !RegExp(r'^h?i[aeouáéóú]').hasMatch(w);
  }
  @override
  String keptByLine(String name) => 'Guardada por $name';
}

/// A row's name inside a sentence: "Microphone" reads "microphone"; "Face ID" stays as it is.
String _lowerName(String name) => name.substring(1) == name.substring(1).toLowerCase() ? name[0].toLowerCase() + name.substring(1) : name;
