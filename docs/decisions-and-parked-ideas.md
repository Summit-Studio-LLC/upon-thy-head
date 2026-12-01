# Upon Thy Head: decisions, parked ideas, open questions

Kept so nothing said in conversation is lost. Newest decisions first. Dates are when Noah decided.

## Decisions

### 2026-12-01

- **Everything pushed and released (Noah: "merge it in, get everything done, and clean up our slate so that everything is pushed and out in production").**
  - **GitHub:** `master` is pushed and matches `origin/master`. The push deployed the website.
  - **Website:** the push's last commit did not touch `website/`, and Vercel's ignored-build step (`git diff --quiet HEAD^ HEAD -- .`) cancelled that build. A website commit then deployed it all, including PR #1's link-service hardening.
    - *Claude's choice, open to change:* a "Get it on Google Play" button now sits beside the App Store's on the home page (`9ee4caa`). The description and the Free card say "on iPhone, iPad and Android", and `stores.js` holds the Play address, so a shared blessing opened on an Android phone offers Google Play.
    - A flaky test was fixed (`248a246`): the file-store fault test failed about 1 run in 3 because create's late tallies refilled the folder it was erasing. It now retries the erase, and passed 8 runs of 8.
  - **PRs #1, #2 and #3 are closed.** Each has a thank-you comment from Noah's account listing what was taken (with commits), what was already on master and what was left out. Noah's personal account lacks rights to close PRs in the repo, so the Summit-Studio-Dot-Dev account closed them.
  - **Android 1.2 (build 18) is published.** Noah pressed Publish after Google approved it.
  - **iPhone 1.2 is live.** Apple approved it on 2026-11-30 and it released itself.
  - **Version 1.3.0 (build 19), OsintOwl's work with the voice glow and Android locked playback (`013f90d`):**
    - **iPhone:** built and uploaded with `tool/testflight.sh --upload`. App Store version 1.3 was created with build 19 and its What's New (en-US, es-MX, es-ES; the glow, headphones pausing, a copied link staying local, smaller fixes). It was submitted to review and releases automatically on approval.
    - **Android:** the bundle was made with `tool/play_bundle.sh` and released to production as "19 (1.3.0)" (full rollout, no devices lost). Notes are in en-US, es-419, es-ES and es-US: locked listening, the glow, smaller fixes. It is sent to Google's review; managed publishing holds it after approval until someone presses Publish.
    - **Play's foreground-service declaration:** media playback is now declared, with the film `https://uponthyhead.app/play/listening-locked.mp4` (`website/public/play/`, cut from the PR #3 emulator film). The microphone declaration ("background audio input", `recording-locked.mp4`) from 1.1 still stands.
    - A fresh locked-recording film was made for the declaration but not needed: `design/sim/play/play-fgs-microphone.mp4` (git-ignored). The words written after Amen include a paragraph fed in only while the phone was locked.
  - **The 1.3 release notes are Claude's wording, for Noah to overrule.** They are kept in the stores.

### 2026-11-30

- **A link copied on iPhone stays on the phone (Claude's choice, following up PR #2's idea; open to change).** The link holds its key, and until now iOS copied it as plain text that Universal Clipboard syncs to the person's other devices. `Share.swift` gains a `copy` method that writes the link local only, and `share_sheet.dart` now calls it on both platforms (Android already marked it sensitive), falling back to the plain clipboard if the channel is missing. Unlike PR #2, there is no 2-minute expiry: Android sets none, and pasting can take longer. Proven: `flutter build ios --simulator` builds, and analyze is clean. Not proven: on a phone, that the link stays off a Mac's clipboard.
- **The coordinator's gate on all of 2026-11-30's work:** analyze clean (after removing one unused import left by the copy change); `flutter test` 1,170 passed and 1 skipped; Gradle unit tests passed; website `pnpm test` 116 of 116; iOS simulator build clean.

- **OsintOwl's PR #3 (Android locked playback, phone check, voice-reactive recording glow, native and shared hardening) ported onto master as fresh commits (Noah's brief to the pr3 lane).** It branched from `0692bd9` (2026-11-18), 184 commits behind. Nothing was merged, rebased, pushed or commented on GitHub. Each ported commit credits OsintOwl as co-author. **The PR says it was installed and verified on a physical Android phone (the contributor's claim, not checked here):** it would be the first time any of this code ran on one. Everything below was seen on the Pixel 3a emulator (Android 14) and the iPhone 17 Pro simulator only.
  - **Taken:**
    - Android locked playback, task 18 (`PlaybackService.kt`, `PlayerChannel.kt`): `4913bfb`. A media-playback foreground service runs while the review page plays. Its notification says only "Listening to a recording" / "Escuchando una grabación": no title, name, date, length or words, and no MediaSession. Leaving the app no longer pauses. Headphones coming out, a call or another player, the end, or a swipe from recent apps do. *Claude's changes to the PR:* a **Pause** button on the notification (the PR had none); a notification sound only ducks it rather than pausing it; load errors stay terse in release. *And `17368ef`:* the channel is default importance with no sound or vibration, like the recording's, because a Pixel hides a low-importance notification on the lock screen.
    - Android phone check, behind `--dart-define=PHONE_CHECK=true` (`PhoneCheck.kt`, Android branches in `lib/check/checks.dart`): `83f5a4d`. *Claude's change:* the two prepared recordings go only into debug and profile builds, so a release build can never carry them. `unzip -l`: a plain debug apk has no `phone_check/`; a PHONE_CHECK debug apk has `en.m4a` and `es.m4a`. The release side was not built (the brief forbids release builds), so it rests on the build file. `NotYet.lockedListening` went (unused).
    - `file://` dropped from the two VIEW filters, and refused in code for View and Share: `045bb8c`.
    - The RecordingService start/stop race (a stop before the service is up no longer crashes the app): `18c22a9`.
    - One process-wide thread for SpeechChannel's joins: `268b247` (the rest of "process-scoped channels" is already on master, below).
    - Cancel closes the model download's open connection: `90c35a0`.
    - A start failure logs only the kind of error in release (it could name the recording's file): `54c6995`.
    - The blessing reader: 64-bit extremes in `offset` and a change's `at` refused, not crashing; `restart` read as reworded; a month or year in this month or year accepted wherever its light sits. Also "Kept by" held to the full clean-text rule: `0b6708a`, in step with the website's `7c74af2` (pr12 lane).
    - Polish: a filler never takes a paragraph break or half a quote with it. *Claude's addition:* a closing quote before the filler stays too: `affbceb`. Rule 3 holds: only the filler and its own spacing are removed.
    - Settings written to a temp file and renamed, one write after another; a wrong type on disk reads as its default. `AppLock.init` stays locked when the phone cannot say what lock it has (if the lock is wanted). The Settings switch does nothing while a prompt is up: `40ba029`.
    - Noto Color Emoji named as a fallback after Apple Color Emoji: `96233d5`. A family name only; **no font is bundled, so the app does not grow.**
    - `WORDS_TRACE` gating: a debug build no longer writes spoken words to logcat or `words_text/` unless built with `--dart-define=WORDS_TRACE=true`, which `tool/android_words.sh` now passes. AndroidWords job dedup: the same recording is never written twice at once: `a74d90e`.
    - Deleting a blessing deletes Android's words-in-progress place file at once. Done here by the store itself, not through AndroidWords: `9605216`.
    - A recorder that starts after a Discard or a close is stopped again: `858065c`.
    - Reduce Motion in `Fade`: `5cd48da`. The review player never polls after its page is gone: `74c3bf4`. The finish sheet hides the page beneath from a screen reader: `8d4dfa0`.
    - **The voice-reactive recording glow, in its own two commits so it can be reverted alone:** `28bdb40` (Dart) and `4d933a8` (Android and iPhone loudness). The level is its own ValueNotifier, read by the sky's ticker through two engine values. There is no `notifyListeners` at each reading, and a test checks that. Loudness is sent only while listening with the app in front: never with the screen off, the phone locked or the app out of sight; -160 at a pause. With Reduce Motion the reach holds still and only the brightness follows. In silence the glow is a little smaller and dimmer than before (the PR's numbers), which leaves room for the voice.
    - A test that a delete whose links are still stopping when the lock comes on shows nothing: `2e9be66` (the guard itself was already on master).
  - **Already on master:**
    - Precision-aware writing of a month or year: `b83dffe` (the PR's reader side is taken above).
    - The phone check's turn and close races: `9472338`, `17652b0`, `adf7d70`. A failed mic start and "could not start": `3eb43e3`, `1c603db`, `a6ac98a`.
    - Back closes the family menu: `a2a6720`. The lock cover on a new activity, and hidden from TalkBack: `0a0f74a`, `5b313a9`. One words channel, keep-awake on a new activity, quiet release logs: `2f5858c`, `8648ac2`, `55285c6`.
    - Targeted SQL for the words and the recording, live copies updated, no erase while words are being written (the PR's `saveTranscript`, `_applyTranscript` and in-flight erase): `84ecff8`, `1f317ee`, `e02769b`. The hand-over removal when not every blessing travelled: `e02769b`; master names what the link did not carry, where the PR withheld Delete.
    - Hand-over and share-sheet late-link races, and the share file name's byte cap (in Dart): `13ad576`. A ring adding one speaks of one: `ce8c632`.
    - Year labels on a long date bar: `2d2db3d`. `_dating` reset on close: `d8149e8`. ListenBar at the largest text: `b206ce0`. A name ending `.blessing` with many dots (`pathSuffix`): `1a4561b`.
    - Play Integrity: no pass is kept any more, and the provider is shared: `a69fb84`.
    - The model download's 416, range and size handling, and a Cancel that never waits: master's own ModelStore rewrite (the brief's `f02fa5d` to `6c0c668`). Only the socket close was missing, taken above.
    - PIN, pattern or password unlock (`DEVICE_CREDENTIAL`): in the base and proven in task 11.
  - **Left out (Claude's choices, open to change):**
    - **The idle sky pause** (stopping the sky's ticker once settled). The stars twinkle with the clock, so it would freeze them on the home sky, a change to its look.
    - **The streaming Whisper resample and the JNI checks in `uth_whisper.cpp`.** The two depend on each other (the streaming code needs the nullable native `resample`). Taking them means rebuilding the prebuilt libraries with `tool/android_whisper.sh` and a words check on the emulator showing the same samples. Worth its own task: the memory saving is real for long blessings (question 42).
    - The rest of the PR's LockChannel rewrite (a set of prompts, `lastAuthAt`). The PIN screen never stopped the activity on either emulator (task 11).
    - LinkChannel's Keystore key recovery. LocationChannel's several waiters. SegmentRecorder's write-failure, encoder-stall and end-of-stream flush changes. WordsChannel's `cannot`/`abort` changes. Adts tweaks. `proguard-rules.pro`: Flutter's release build already keeps native methods and manifest components, and Android 1.1 runs live.
    - TextPainter disposal in the changes screen: hygiene only, with a risk of use after dispose.
    - Thinning the date bar's ticks: a look change nobody asked for. `popUntil(PopupRoute)` on lock: only the language menus use one, and they hold nothing of a blessing.
    - Moving a draft to the person's own ring when the lock comes before Begin: it would move a blessing someone meant for Emma after an ordinary unlock.
    - `copySensitive` on iPhone: needs PR #2's Swift side, which pr12 did not port.
    - The PR's own edits to AGENTS.md and the docs (this entry replaces them).
  - **Proven:**
    - `flutter analyze` clean. Focused `flutter test`: 316 pass across the touched files, including the PR's tests adapted (`recording_glow_test`, the blessing file, polish, settings and lock, AndroidWords, the late-start test), each new one seen failing without its fix. `:app:testDebugUnitTest`: 17 pass, including the new "Cancel closes the connection".
    - Pixel 3a: recorded with known speech fed in place of the microphone. The glow lifts with the voice. On the review page, play, then the power button: playback goes on. The lock screen shows only "Listening to a recording"; expanded, Pause. Tapping it paused the player (it held at 0:13 of 0:20 once unlocked). An earlier run played a 33 s recording to its end with the phone locked. With "Remove animations" on, the read page shows and goes at once.
    - iPhone 17 Pro simulator: builds, records Begin to Amen and keeps the file after the `SpeechChannel.swift` change. The glow follows loudness sent through the Swift channel's `debugLevel`.
    - Films and stills are in `design/sim/pr3/` (`visual-changes.txt` gives the times).
  - **Not proven:** anything on a real phone.
    - A real voice on iPhone: the Mac's lid was closed, so the simulator's microphone heard silence and no words were written. Its glow was driven by `debugLevel`.
    - The emoji fallback by eye: an emoji cannot be typed into the emulator by script, and Flutter may already fall back to the system font.
    - The release side of the phone-check audio rule (no release build made).
    - Headphones unplugged while locked, and the notification with TalkBack.
    - The Play Console "media playback" foreground-service declaration still needs its form and video.
  - **For Noah:**
    - **The voice glow is a look to judge** (`design/sim/pr3/android-visual-changes.mp4`, 13–33 s; `ios-visual-changes.mp4`, 10–37 s). Claude recommends **keep**: it makes the screen feel like it is listening, stays gentle, and stills under Reduce Motion. A real voice on a real phone has not been seen; `28bdb40` and `4d933a8` revert it alone.
    - **The emoji fallback:** keep. It costs nothing (a name only).
    - **Section 14, question 4** is now built as described: a playback notification on Android, here with one Pause button and nothing of the blessing. Fine?

- **OsintOwl's PRs #1 (website) and #2 (iOS) ported onto master as fresh commits (Noah's brief to the pr12 lane).** Both branched from `0692bd9` (2026-11-18), 184 commits behind. Nothing was merged, rebased, pushed or commented on GitHub, and no website deploy was made. Each ported commit credits OsintOwl.
  - **PR #1, taken:**
    - Env limits fall back to their defaults when empty, mistyped, zero or negative (`positiveInt`): `ac0e241`.
    - A legacy pass also has 3 MiB a day (PROTOCOL.md updated): `0d5d317`.
    - App Attest refuses a leaf that is a CA, and gives every certificate's start date a minute's grace for clock skew: `443ef61`.
    - Play Integrity signs in again once on a 401: `485eccd`.
    - A body cut off mid-stream is read as empty and refused, not thrown to Next's log: `4a88390`.
    - `nosniff`, `no-referrer` and `X-Frame-Options: DENY` on every page except `/api` and `/b`, which set their own: `a4e2881`. Checked on a local production build: `/.well-known` still answers JSON, and the browser test passed (73 checks).
    - The shared page opens a month or year an older app wrote at its light, checked by local month or year; docs list `reworded`: `7c74af2`. The app side is `0b6708a` (PR #3 lane).
    - PROTOCOL fixes (a ring record's version; Neon does not erase at expiry) and the Play example's package casing in `stores.js`: `92aea7b`.
  - **PR #1, already on master:**
    - The newcomer bypass in the limiter, hashed bearer compare and `/api/status` closed without `CRON_SECRET`: `92f6666`.
    - Proof admission shared by challenge and prove (`proof-newcomers` plus a `proof-work` ceiling) and the ASN.1 tags in the nonce (`appAttestNonce`), both `8c095f3`.
    - A conditional daily spend in every store and 503 on storage failures: `46cbe98`.
    - One Play sign-in shared, and 429/5xx answered 503: `8c095f3`.
    - The 415 media-type check: `8c095f3`.
    - The assetlinks package casing: `e90ad98`.
    - The browser test's 512 KiB oversize: `ef126c7`.
    - C1 controls refused in `keptBy`: `clean()` already did it.
  - **PR #1, left out (Claude's choices, open to change):**
    - The limiter's `peek`/`takeAll`/`ceiling` rewrite. `92f6666` already closed the bypass, and create now takes its allowance before reading the body, on purpose.
    - Refunding the budget after three id collisions, and after a failed alert. A 128-bit collision does not happen. An alert refund brings no retry, because the next request does not cross the line again.
    - The read-only `spent()` for `/api/status`. The owner-only call writes an empty day row, which is swept after three days.
    - Tolerating Postgres `23505` in table creation. The tables exist in production, and a lost race answers one 503, then retries.
    - The failed-guess limit on `/api/status` and `/api/sweep`. The compare is constant-time on hashes of a random secret, and an in-memory, per-instance count adds little.
    - The App Attest AT flag. Apple's signed nonce already binds every byte of authData, and the credential id is checked, so the flag adds no protection and could only refuse a real phone.
    - Chains longer than two, and caching Apple's root.
    - Permissions-Policy: named in the PR text, absent from its code.
  - **PR #2, taken:**
    - A PDF's temporary name is its last part only, and never `.` or `..`: `1751df8`.
    - A file handed to the app is read off the main thread, one at a time in order; Inbox goes once empty: `c643b78`.
    - The lock cover takes touches, so a tap never reaches the hidden page: `c5c1864`.
    - A second location ask joins the first, so the prompt count cannot stick above zero and stop the cover: `dbd6376`.
    - Headphones unplugged pause playback, and the finish is told to Dart on the main thread: `2324dd3`.
    - The speech word-range guard, and cancelling the result task when the new engine fails: `4313dae`.
  - **PR #2, already on master:**
    - Inbox cleanup that never leaves Inbox, and its sweep by age: `9ca67e1`.
    - The read capped one byte past the limit.
    - `debugItems` debug-only: `9ca67e1`.
    - The `.blessing` temp file written with complete protection and only its last name part. The PDF already was written with complete protection.
    - tmp/share cleaned at launch (`home_screen.dart`).
    - The lock cover's epoch and fail-closed return: `0a0f74a`.
    - `accessibilityViewIsModal`, the page hidden from VoiceOver, and the screen-changed notices: `5b313a9`.
    - The speech trace debug-only: `80cb56b`.
  - **PR #2, left out (Claude's choices, open to change):**
    - The swipe-down dismissal delegate and the re-polling completion handler. On master a swiped-down sheet already closes, answers Dart and removes tmp/share: proven in 2026-11-16's share acceptance, and again today on the iPhone 17 Pro simulator with this code (a drag down from the sheet's top edge; tmp/share gone). Taking over UIActivityViewController's presentation delegate risks its own behaviour.
    - The extra `applicationState` checks in the cover. Master's `asked` counter already stops an old answer lifting a newer cover.
    - The `NSLock` round the speech trace. It runs in debug builds only. The PR's text also names a lock on the recogniser's finish callbacks, which is not in its code, and that callback runs on one queue anyway.
    - Protecting the share folder itself. The files in it are protected.
    - **The clipboard `copy` method (local-only, gone after 120 s).** It is not taken: iOS Dart copies a link with `Clipboard.setData`, and only Android calls `copySensitive`. See the question below.
  - **Proven:**
    - Website: `pnpm test` passes 116 of 116, the new tests each failing without their fix, and `pnpm build` is clean.
    - iOS: `flutter build ios --simulator --debug` built, compiling PR #2's Swift for the first time.
    - Focused Dart tests passed (share, share race, receive, lock return, lock place: 59).
    - The swipe-down look on the simulator, described above.
    - A film of the one visible change, the shared page opening a "December 2026" written as the 15th (refused before, opened after; "January 2027" still refused). It is in `design/sim/pr12/ios-visual-changes.mp4` (git-ignored), with times in `visual-changes.txt`.
  - **Not proven:**
    - Headphone unplug: a simulator has none.
    - A real iCloud-held file handed over while it downloads.
    - A tap on the cover during a return that may lock.
    - The App Attest skew against Apple's real certificates.
    - The Play 401 retry against Google.
    - The headers on Vercel itself.
    - The full Flutter suite and `flutter analyze`: left to the coordinator's gate.
  - **Question for Noah:**
    - Should a copied link on iPhone stay off Universal Clipboard and expire? The link holds the key.
    - Claude's recommendation: local-only, with no 2-minute expiry (Android sets no expiry either, and a person may take longer than two minutes to paste). That needs the Swift `copy` method plus a one-line Dart change in `share_sheet.dart`.

- **Android 1.2.0 (build 18), with search, is sent to Google's review (Noah: "please publish it and also prepare 1.2 with search for publishing as well").**
  - **Bundle:** built from `765d276` with `tool/play_bundle.sh` (49 MB, signed with the upload key). The code is the same as iPhone build 18; the full check had passed on it (analyze clean, 1,152 passed and 1 skipped). Uploaded in Play Console as a new production release "18 (1.2.0)": full rollout, all targeted countries, and the 4,322 phones and 3,401 tablets that 1.1 supports (no device lost).
  - **Release notes, in en-US, es-419, es-ES and es-US (Claude's wording, for Noah to overrule):** search leads, then one line on the rest (recordings kept until their words are saved, a sturdier speech download, less shown while locked, smaller fixes). The Spanish was cut to 485 characters to fit Play's 500. Polish's numbers and ordinals line from the iPhone notes was left out, because the phone's own model behind that check runs only on iPhone.
  - **State:** "Changes in review", after Play's quick checks (up to 14 minutes). Managed publishing is still on, so an approved 1.2 waits in Publishing overview until someone presses Publish.
  - **Not proven:** search on a real Android phone. Only the Pixel 3a emulator has run it.
- **Android 1.1.0 (build 17) is published (Noah: "please publish it").** It passed Google's review: submission 1, sent 2026-11-24 9:27 am, showed "Ready to publish". Claude pressed "Publish 15 changes" on 2026-11-30; Play Console then showed "Last published on November 30, 2026", and production holds 17 (1.1.0) as active in 177 countries / regions. Google says changes usually appear on Play within an hour.
  - **Seen in Play Console, left alone:** a recommendation that "Edge-to-edge may not display for all users", and the trader status declaration due 2027-02-01. The app's own trader declaration was part of the published changes, so the one due in February is probably the account-wide one. Not checked.

- **iPhone and iPad 1.2 (build 18) is submitted to Apple (Noah: "Looks good to me, let's push it for distribution").** Done through Apple's API on 2026-11-30 at 20:53 UTC. The new App Store version "1.2" has build 18 attached. Review submission `04064a06-645b-41ce-9a4d-9170687c05cb` is waiting for review.
  - **"What's New", in English and Spanish (Claude's wording, for Noah to overrule):** search leads (the magnifying glass at the top of the sky, matches grouped by blessing, small typing mistakes allowed, related words in both languages, all on the device). Then four lines on the other changes since 1.1: a recording is kept until its words are saved; polish keeps numbers, names and Spanish ordinals; less shows while locked; fixes to sending and receiving. es-MX and es-ES share the Spanish text.
  - **Release: automatically after approval (Claude's choice).** Noah's "push it for distribution" was taken as the word to release, so 1.2 does not wait as 1.0 and 1.1 did. To hold it instead, set the version to manual release in App Store Connect before Apple approves it.
  - **Carried over from 1.1:** the 42 captioned pictures (7 iPhone and 7 iPad per locale), the description, keywords, promotional text and review details. The build declares no non-exempt encryption.
  - **Not included:** Android. Its 1.1.0 build 17 is still in Google's review with managed publishing, and no Android 1.2 bundle was built. Nothing was pushed to git.

### 2026-11-28

- **TestFlight: version 1.2.0, build 18, with search (Noah: "push the test flight").** Uploaded from `c4eaa0a` with `tool/testflight.sh --upload`. Apple's check and the upload both passed (delivery `70537d3e-2960-4adb-85e2-8c694d511392`, 29 MB). Before it, the full check on `2923cc0`: analyze clean, 1,152 passed and 1 skipped.
  - **The coordinator's choice:** version 1.2.0 rather than 1.1.1. 1.1 is live in the App Store, so Apple takes no new builds for 1.1.0, and search is a new feature. Android's 1.1.0 build 17 in Google's review is untouched. Nothing was pushed to git and nothing was submitted for App Store review.
  - **Apple's warning:** from April 2027, uploads must be built with the iOS 27 SDK (Xcode 27). This build used the iOS 26.2 SDK.
  - **Not proven:** search and its fades on a real iPhone, in a release build. That is what this build is for.

- **Search fades in and out, and its small changes fade too (Noah: "It needs to have an animation as well, so that when we click it, the thing fades in. Also, all of the micro-interactions for that search should feel crisp and clean, but not overly jarring.").** Built by a Claude implementation agent from the coordinator's brief (`322f039`, `2469ca6`, `07bcae1`, `905c575`). Nothing was pushed, built for release or submitted.
  - **Why Noah saw no fade before:** the card had a 220 ms fade, but the dimmed sky behind it appeared at once and the head vanished at once, so the cut hid the fade. The app's own ease-out curve (`easeOut` in `theme.dart`, Cubic .22, 1, .36, 1) also does about two-thirds of its change in the first fifth of the time. Filmed on the iPhone simulator, a 240 ms fade on that curve was over in about 50 ms and read as a cut.
  - **What a person sees now:**
    - **Opening:** the dimmed sky and the panel fade in together while the head fades out under them. The panel settles 8 points down and grows from 96% to full size, from about where the search button sits (the left of the three). The field is focused at once, so the keyboard rises with the fade.
    - **Closing** (Close, a tap on the dimmed sky, Escape, a pull down, Android's Back, a screen reader's dismiss, a result opened) fades it all out a little faster, with the keyboard going down at the same time, and the head fades back in. From the moment it starts to fade, the panel takes no touch and says nothing to a screen reader. The sky and head under it answer instead, so search can be opened again mid-fade. It then comes back as a fresh, empty search, fading in from where the fade had got to.
    - **The lock** removes search in the very next frame, with no fade, even mid-fade (rule 5). A file arriving and a launcher shortcut also still close it at once, as before.
    - **Groups** unfold and fold away: the matches beneath fade and the group's height follows. The count pill's ▴ turns to ▾ instead of being swapped. Folded rows are gone for a screen reader at once.
    - **The clear button** fades in at the first letter and out when cleared. It is gone for a screen reader the moment it starts to go.
    - **The status and the results** cross-fade ("Type to search", "No matches", "Search is unavailable", the groups). At the first letter, "Type to search" fades but keeps its room until the first answer, so the panel no longer shrinks and then grows. Results still stay until the next answer replaces them, kept in place so a screen reader's place is kept. The panel takes each new height smoothly, growing only downwards at its full width.
    - **Pressed states:** the result rows (`OpenRow`) and the count pill (`PillBtn`) already had them. Nothing new was needed.
    - **Reduce Motion:** everything is instant, as before.
  - **Durations and curves (the agent's choices, nobody ruled on them):**
    - Opening 260 ms, closing 180 ms, every small change 160 ms (`SearchPanel.opening`, `.closing`, `.quick`).
    - Fades and the change of height use the standard ease-out, `Curves.easeOut` (0, 0, .58, 1), already used in `polish_light.dart`. The close plays it backwards, so it answers the finger at once and settles.
    - The arrow's turn keeps the app's sharper `easeOut`.
    - No bounce or overshoot anywhere. No new colours, components or dependencies. `PillBtn` gained an optional `trailing` widget for the turning arrow.
  - **Proven:**
    - **Focused widget tests:** `search_panel_test.dart`, `home_search_test.dart` and `screen_reader_test.dart`, 54 of 54. `flutter analyze` is clean. The coordinator runs the full gate. The new tests check that:
      - opening animates (card and dimmed sky part-way at 60 ms, equal, then 1) with the field focused at once;
      - closing animates, then unmounts and calls back;
      - taps on a fading panel (a match, Close, the sky) do nothing;
      - a fading panel is out of the semantics tree at once, and the head's buttons are back in it at once;
      - opening mid-fade gives a fresh, focused, empty search, starting from the fade's opacity;
      - a match opened fades the panel out over its page;
      - the lock removes search in the next frame, both while it is open and mid-fade;
      - Reduce Motion is instant both ways;
      - the clear button, status, results and folding rows fade, the panel keeps its height at the first letter and keeps its full width as results arrive (this last check failed before `905c575`).
    - **The older tests changed:** the screen-reader dismiss now checks the panel is gone for a screen reader at once and from the tree after its fade. The toggle test checks the arrow's turn, not a swapped character.
    - **iPhone simulator** (iPhone 17 Pro, `tool/search_shot.sh` then `tool/search_walkthrough.sh`, on `905c575`, debug build): both passed, including the new check that the lock leaves no panel in the next frame. Screenshots and the film are in `design/sim/search/ios/`, kept out of git.
    - **Android emulator** (Pixel 3a, API 34, given a screen-lock PIN for the run and cleared after): both passed. Screenshots and the film are in `design/sim/search/android/`.
    - **The films, frame by frame** (ffmpeg: the brightness of the middle of the screen per frame, and frame strips):
      - On iPhone, a reopen fades over about 200 ms in 6 steps, and a close over 80–135 ms in 4–7 steps (the rest of the curve's tail is below what the film's brightness can tell).
      - Folding and unfolding a group takes 160–180 ms in 9–10 steps.
      - The first results fade in at full width, with no clipping, and the panel grows over 7 frames.
      - Clearing cross-fades the matches to "Type to search" while the × fades out, then the panel shrinks.
      - The lock is a single-frame cut.
      - The walkthrough now closes and reopens search near the start, and locks with search open, so each can be watched.
  - **Not proven:**
    - A real phone, or a release build. Every film is a debug build.
    - The first open after launch drops most of its frames (2 steps in 83 ms on the simulator): it is the first keyboard and the panel's first build in a debug build. Whether a release build on a phone shows the whole fade the first time is unproven.
    - The Android emulator's screen recorder keeps only a few frames of each fade, so Android's smoothness is judged from the iPhone film.
    - VoiceOver and TalkBack themselves (the semantics tree only).
  - **Question for Noah:** do 260 ms in and 180 ms out feel right on your phone? The agent's recommendation is to keep them. Each is one constant in `SearchPanel`.

### 2026-11-27

- **Search, stage 1: keyword and fuzzy search over the blessings on the phone, from the sky (from the coordinator's brief; Noah's design).** A search glass at the top right of home opens a Spotlight-like field and results panel over the dimmed sky. Results come as the person types, grouped by blessing, each match a short stretch of the exact words with the match marked. Codex workers built the store, the engine, the screen and the word list. The Claude lane lead built the fixes from the reviews. Each piece was reviewed by a provider that did not build it: Claude Opus reviewed Codex's work, Codex reviewed the lead's. Nothing was pushed, built for release or submitted. Meaning-based search is a separate trial (see "Research: search by meaning" below) and is not built here.
  - **What a person sees:**
    - **The icon.** A search glyph joins "more" and the list toggle in the head's liquid glass, in the existing colours. It shows whenever the sky is unlocked, the list too (tapping it there closes the list).
    - **Opening.** The field expands, focused, with the keyboard up. The head under it is hidden.
    - **Results** come about 120 ms after the last letter, best first, at most 40 blessings. Each group's head shows the title, the date and who it was for ("For Alma", "For Emma" on Emma's ring, "To pass along"), with "Not reviewed" on a draft. A match in the title is marked in the head itself.
    - **Under the head,** up to 4 matches, indented, each the exact stored words with an ellipsis outside them where they were cut. A match only in the words as spoken (a misheard word polish mended) says "The spoken words". A match in a tag, the giver, the recipient or the family member's name says which ("Tags", "From", "For", "Whose blessing").
    - **Collapsing.** A group with several matches starts open; its count pill collapses and opens it.
    - **Tapping a match in the words** opens the reading page scrolled to that paragraph, for that one visit (Edit and back, or a later visit, starts at the top). Tapping the head, or a match elsewhere, opens the page at the top. A blessing on a family member's ring opens on that ring, and home stays there after.
    - **Closing:** the × clears the field; Close, a tap on the dimmed sky, a drag down on the panel, Escape, Android's Back and the screen reader's go-back all close it. A file arriving or a launcher shortcut closes it and goes on.
    - **Locked:** the panel is not built. Locking closes search and empties the query and results; nothing of them is in the widget or semantics tree, and after the unlock search is closed and empty.
    - **Private:** the keyboard is told not to learn (no autocorrect, suggestions or personalised learning). No query or result is logged, announced or given to the system's search.
  - **How it works:**
    - **Store, migration 11** (`c00248f`, `f0920cb`, `716d73f`, `c10c026`; `lib/data/store.dart`): an FTS5 index, `unicode61 remove_diacritics 2` with prefix indexes 2 and 3, over the title (not the untitled "Blessing"/"Bendición", which a test holds to `Strings`), the polished words, the words as spoken, the giver, the recipient, the tags and the family member's name.
      - It is contentless: it holds no copy of the words, only the index. Snippets are cut in Dart from the blessing itself.
      - SQL triggers keep it with every write, edit and delete, cascades and family removal included. A save with its tags unchanged no longer touches the tags.
      - A delete merges the index at once (FTS5's secure-delete does not apply to a contentless table), so a deleted blessing's words leave the index's own pages, not only the search.
      - Migration 11 works `polished_text` out again for every blessing first: nothing read it before, and older stores could hold a stale copy.
      - On 500 blessings of about 600 words each (this Mac): migration 261 ms; the index adds 8.9 MB to a 6.3 MB store; a save 2.3 ms; a delete with its merge 56 ms.
    - **Engine** (`8aa8fa1`, `546be9e`, `20c40c8`, `c10c026`, `da31db7`; `lib/search/search.dart`): every typed word must match, each also as the start of a longer word ("heal" finds "healing"). The ranking is in tiers, each below the one before:
      1. the words as typed (bm25, title weighted highest);
      2. typos: only for a word no indexed word starts with, one edit from 5 letters and two from 9 ("prieshtood" finds "priesthood"). A word in more than half the blessings is offered only for two letters swapped, a letter missing or added from 8 letters, or any edit from 9, so "peace" does not find "place", "heart" "hear", "sealing" "healing" nor "fathers" "father", and a store of one blessing still mends "prieshtood" and "melchisedek";
      3. the word list (below).
    - **The word list** (`lib/search/related_words.dart`, 70 groups, about 5.9 KB, Noah's ruling of 2026-11-27): English and Spanish words that should find each other, on the general topics of blessings (health and healing, comfort, peace, fear, grief, mission, family, marriage and sealing, children and birth, work, school, protection, faith, prayer, scripture, repentance, priesthood, temple, the Saviour, Heavenly Father, the Holy Ghost, lineage, service, and so on). "health" finds "salud", "sanidad" and "healing", and the reverse.
      - It only widens the query: stored words and snippets are never changed, and the mark is on the stored word that matched ("Salud").
      - A group is reached only by a whole typed word; its words match whole words (a few stems are marked, as "enfermedad*"), and only in the title, the words and the tags, never people's names (Paz, Consuelo, Esperanza).
      - The set phrases of nearly every blessing never count: a father or child word inside "Heavenly Father", "Padre Celestial", "child of God", "daughter of your Heavenly Father" or "hija de nuestro Padre Celestial" is not a list match (the word typed still is), and "seal", "born" and "Jesus Christ" are not in the list. Without this, "dad", "children", "sealing" and "savior" found every blessing.
    - **A seam for meaning search:** `SearchSource` and `mergeRanked` (reciprocal rank fusion). The keyword index is one source; another can join without the screen changing.
    - **Speed** (500 blessings, this Mac, end to end): prefix 7.0 ms, typo 11.6 ms, word list 15.5 ms median. The index's vocabulary is cached until the store changes.
    - **Screen** (`99a1664`, `6128aa1`, `ec60d31`, `ad457e1`, `4794467`; `lib/search/search_panel.dart`, `lib/home/home_screen.dart`, `lib/home/head_buttons.dart`, `lib/widgets/icons.dart`, `lib/read/read_screen.dart`): the app's own widgets; the text field follows the review page's field. It holds at the largest text size and is a centred column on iPad.
  - **The schema is now 11.** ES-7 option A, proposed as "a v11 migration", would now be **v12**. If it changes how an untitled blessing is stored, v12 must also recreate the `blessing_search_fields` view and refill the index's titles (the triggers name the view and need no change).
  - **Choices nobody ruled on (the lane lead's and the workers', open to change):**
    - **Everything on the phone is searched:** drafts (marked "Not reviewed") and blessings passed along (marked "To pass along"). Entries still being written, with no date yet, are left out: they have no reading page.
    - **Ranking:** bm25 with column weights title 10, giver, recipient and family 4, tags 5, words 1, spoken 0.6; the three tiers above.
    - **How many:** at most 40 blessings, 4 matches shown under each.
    - **Empty and no-match states:** "Type to search" / "Escribe para buscar" and "No matches" / "Sin coincidencias".
    - **The icon shows on every unlocked sky,** even an empty one and the list.
    - **After closing a page opened from search,** search stays closed.
    - **The word list's contents** were chosen by the lane lead and a Codex worker, from the trial's list and the topic outline in the brief, then tightened after the review found loose groups ("gift", "work", "rest" and bare "spirit" were dropped; "daughter" was split from "child"; the set-phrase words were taken out after the re-check). Noah has not reviewed it.
    - **"Sin coincidencias"** is marked in `docs/spanish-strings.md` for a native speaker.
  - **Proven:**
    - **Store:**
      - A version 10 store opens as 11 with every record unchanged, and every field of every blessing already there is findable.
      - The index follows create, edit, words written, tags, a family member renamed or removed, delete and the cascades; a deleted blessing is not found, and its words are gone from the index's pages.
    - **Engine:**
      - Accents fold both ways, prefixes and typos work, and a title match outranks a words-only one.
      - The reviewers' false matches (more than 35 cases: "fear" by "hear", "family" by "familiar", "hope" by the name Esperanza, "dad" by "Heavenly Father", among others) are tests over stores whose blessings share real opening and closing wording in English and Spanish.
      - Every snippet is the exact stored words at its offset and paragraph. The reviewer checked this over 150 random stores, NFD text and surrogate pairs.
    - **Screen** (`test/home_search_test.dart`, over the real home screen and a real SQLite store):
      - opening, typing, grouping and collapsing;
      - tapping through to the right paragraph and to the top, on the person's own ring, a family member's ring and passed along;
      - Back closes search first;
      - a lock with results up leaves nothing in the widget or semantics tree;
      - an edit to a passed-along draft opened from search is kept.
      - Each fix from the reviews has a test that failed before it and passes after.
    - **Screen reader:** the screen-reader test opens search, collapses a group, opens a result and closes search through semantics actions only.
    - **Largest text and iPad:** the head and panel hold at 3.2× text, at 375 pt and on an iPad.
    - **Focused tests at the end:** 408 of 408 across the search, store, home, screen-reader, largest-text, iPad, lock, receiving and strings files (one opt-in benchmark skipped). `flutter analyze` on every touched file is clean. The coordinator runs the gate.
    - **iPhone simulator** (iPhone 17 Pro, a fresh install, `integration_test/search_shot_test.dart` run by `tool/search_shot.sh`, on `716d73f`; the last two engine commits change no screen): the icon, the field, matches grouped, a group collapsed, a match read at its paragraph, Back closing search, and a lock with results up leaving nothing in the widget or semantics tree. Screenshots in `design/sim/search/ios/`.
    - **Android emulator** (Pixel 3a, API 34, the same test; the emulator was given a screen-lock PIN for the run, since the app lock is on only with a passcode, and it was cleared after): the same steps, all passing. Screenshots in `design/sim/search/android/`.
    - **Films to watch** (on `da31db7`, `integration_test/search_walkthrough_test.dart`, `tool/search_walkthrough.sh`; about 37 seconds each, at the coordinator's ask, kept in git though `design/sim/` otherwise is not): `design/sim/search/ios/search-walkthrough.mp4` and `design/sim/search/android/search-walkthrough.mp4`. They show "heal" typed letter by letter, a group collapsed and opened, a match read at its paragraph, "salud" finding English blessings, Close and the lock.
  - **Not proven:**
    - Anything on a real phone: VoiceOver and TalkBack themselves, a real keyboard's learning, speed on a phone, the bundled SQLite build on a device (3.53.4 on this Mac; contentless delete needs 3.43 or later).
    - Search on the Pixel 10 Pro emulator: its storage is full, so the app would not install.
    - That a file arriving while search was opened again shows its sheet in front (the fix was reasoned from the reviewer's reproduction; no test drives a held file fetch).
  - **Left open:**
    - **A deleted blessing's words stay in the store file's free pages** (and the WAL until a checkpoint) until SQLite reuses them or a vacuum. They cannot be searched or read through the app. It was already so for every table before search; `PRAGMA secure_delete` and a checkpoint after a delete would close it for the whole store.
    - **If the index merge after a delete fails** (another writer holds the file), the merge is not retried; the blessing is still never found, and the next merge drops its words.
    - **Set phrases, from the last review (low):**
      - "Father in Heaven" and "Padre en los cielos" are not treated as set phrases, so "dad" finds a blessing whose only father is "your Father in Heaven". With the punctuation gone it reads the same as "your father. In heaven…", which must be found.
      - A set phrase split across two paragraphs ("Heavenly" ending one, "Father" opening the next) can still be marked in a snippet.
      - A blessing renamed in the moment a list search reads its candidates can be missed by that one search; the next one finds it.
      - "dad" on a store of 500 blessings that nearly all say "Heavenly Father" takes about 150 ms on this Mac, as each candidate is read to look past the phrase. Precomputing which blessings use the words outside a set phrase would make it fast.
    - **"blesing"** (7 letters, one missing) is not mended in a store where most blessings say "blessing": it has the shape of a real word one letter off a common one ("sealing", "healing").
    - **Newer emoji** (🥰 🤍 🥺) count as letters in SQLite's tokenizer, so "🤍Sanidad" typed or pasted is not found by "sanidad". Speech never writes emoji.
    - **A delete that fails** now throws only its code (as do the store's reads), but the reading page does not yet tell the person; this predates search.
  - **Questions for Noah:**
    - Whether drafts and blessings passed along should be in the results (they are now, marked).
    - The word list: whether its groups are the ones families would want, and whether any belong out (it lives in one file, `lib/search/related_words.dart`).
    - "Sin coincidencias" or "No se encontraron coincidencias".

- **The seven findings left open from the review of the speech lane's last two commits are fixed: four in polish's check and three in the Android model download (from the coordinator's brief).** Codex workers built the first fixes. Each round then had a review by a provider that had not built it: Claude Opus reviewed Codex's work, and Codex reviewed the follow-ups the Claude lane lead built. Nothing was pushed, built for release or submitted.
  - **Polish (`lib/polish/model_check.dart`, `lib/polish/model.dart`):**
    - **A rotation wholly inside one homophone group is a move** (`c50567d`). "write … right … rite" becomes "right … rite … write" is refused. Mending two words both ways round ("your"↔"you're") still passes.
    - **Signs and symbols beside a number stay** (`4124bd4`, `8f267fc`, `654ecbf`, `5bdb59d`). This covers:
      - a minus with a space before the digit ("- 5");
      - a dash typed as a minus ("–5", "—5");
      - a minus before a bracket ("–(5)", "–( 5)");
      - any gap that held a symbol ("5%", "$5").
    - **Joined Spanish ordinals are numbers** (`a8f95fb`, `8f267fc`, `654ecbf`). Examples: "vigesimoprimer", "decimotercera", "vigesimoctavo", "decimoctava". "Primer", "tercer" and "nono" are numbers too.
    - **Two neighbouring words both replaced are a phrase, and both stay as spoken** (`50edb20`, `654ecbf`). "a safe harbor" becomes "a sane barber" is refused. The rule also holds when the new words are names from the details. "Real peace" is one letter from Neal Pearce.
    - **The neighbour rule holds across the cut between the model's pieces** (`5bdb59d`, `43d4baf`). The check now says whether an answer replaces the first and the last word of a piece. When the words either side of a cut are both replaced, neither change stays.
  - **Android model download (`ModelStore.kt`):**
    - The download now has its first JVM tests. A `Platform` seam carries the Android parts and checkpoint hooks pause a worker at the gaps (`e874354`). The only new dependency is JUnit, as `testImplementation`; it never ships.
    - **A replaced worker never touches the new download's piece** (`2ef009b`). Each delete, open, write and rename by a worker happens under the download's lock, straight after an ownership check. Cancel hands ownership over at once and no longer waits up to 3 seconds for the old thread.
    - **A finishing worker cannot clear its replacement** (`4c158e9`).
    - **A wrong-size answer stops** (`2da078d`, `03386cb`, `c9553b7`, `f02fa5d`):
      - A 200 with no length that ends cleanly short stops as a server problem.
      - Five answers in a row that end short without getting further than any before also stop. Tries that get no answer, and failed writes on the phone, do not count. The count starts again after the one 416 start-over.
      - A sized 200 that ends short is resumed.
    - **What the screen shows comes only from the worker that owns the download** (`03386cb`, `c9553b7`, `f02fa5d`). A snapshot taken before a Cancel, Remove or new Download is never shown after it. Remove no longer says "ready" just before the model goes.
  - **The lane lead's choices (open to change):**
    - **A full name misheard in both words stays as spoken** ("anna gonsalez" stays; the person can mend it by hand). One misheard word of a name is still mended ("anna Gonzalez" becomes "Ana Gonzalez"). Letting names through side by side let ordinary words become names, so strictness won.
    - **One case is left as it is:** a misheard word beside a word only capitalised, both in the details ("real peace" becomes "Neal Peace" with Neal and Peace in the details). It has the same shape as the full-name mend polish exists for. The Codex reviewer agreed.
    - **A spelling mend beside any proposed replacement is refused, even one the check refuses itself** (the Codex worker's boundary, accepted by the Opus review).
    - **Five answers in a row that get no further stop the download (`STALLS = 5`).** The piece and the remembered Download are kept, so Try again or the next launch carries on.
    - **The final flush is not under the lock,** so Download on the main thread never waits for it.
  - **Proven:**
    - Each fix has a test that replays the reported case. Each failed on its parent and passes after.
    - The ModelStore tests force each interleaving with latches and checkpoint hooks, never sleeps. All 16 passed in three runs, two of them full reruns.
    - The polish files pass: `polish_model_test`, `polish_test`, `polish_light_test` and `polish_model_widget_test`, 156 tests, with every existing test unchanged. `flutter analyze lib/polish` is clean.
    - The coordinator runs the broad gate.
  - **Not proven:** nothing ran on a phone or an emulator. Two things were reasoned, not tested:
    - the HTTP framing claims (that Android's stack reports a cut-off sized or chunked body as an error);
    - a failed write being retried, because the JVM cannot fail a file write without a new seam.
  - **Left open:**
    - **Polish, from the last re-check of `43d4baf`:** where edge words at a cut are both replaced, a good mend merged into the same change is lost with them ("my hop child real, | (peace)" loses "hope"). This refuses too much and never changes meaning, so I left it under the strictness ruling (the lane lead's call).
    - **Polish, pre-existing, low:**
      - A cut between pieces at "–( | 5)" can still lose the minus.
      - A capital word at the start of a piece cut mid-sentence ("with | Sarah") is judged as if it began a sentence.
      - A piece the model mostly rewrote gives no report on its edge words.
      - A piece of punctuation only, lying between two neighbouring words, hides them from each other.
      - A homophone beside a spelling mend inside one piece ("sage peace" becomes "safe piece") keeps "piece".
    - **Model download:**
      - A replaced worker can still read, never change, the new piece while hashing.
      - Remove does not report a file it failed to delete.

### 2026-11-25

- **A defect sweep of the app and the website (from the coordinator's brief: find and fix real defects before families do).** Eight Codex reviews read the app and website by area and reported 71 findings. Claude lane leads reproduced each one and fixed what they confirmed, and a provider that did not build each fix reviewed it. About 105 commits, after `37548fc` up to `f13f4d2`, wait on local `master` for the next release. Nothing was pushed, built for release or submitted; the link service is still off.
  - **What was fixed** (findings by id; commits are in `git log 37548fc..f13f4d2`):
    - **Recordings:**
      - A failed join at Amen keeps the parts, and the draft gets its recording back (AND-1).
      - A kill during cleanup no longer replaces a whole recording with its last part (REC-4).
      - A file that won't open is never deleted: on iOS it is kept aside and the rest is rebuilt; on Android every file is kept.
      - "Listening" shows only once the microphone has started (REC-3).
      - Review now opens a recovered draft on its own ring (REC-7).
      - A recording is erased only once its blessing has words, and a failed or empty writing is retried (STORE-2, SPEECH-2).
    - **Words:**
      - Late words never write back an old title, ring or draft state (STORE-5).
      - An undated entry reopened keeps its words (STORE-1).
      - Android loop cutting keeps real words (SPEECH-4).
      - The polish check refuses moved words and changed numbers, ordinals and signs (SPEECH-6).
      - Spanish "este" as a direction stays (SPEECH-9).
    - **Privacy:**
      - Nothing of a blessing shows while locked: the after-Amen screen, the first-run preview, the recording's light and the lock cover to screen readers (REC-5, HOME-2, HOME-8, AND-3/STORE-4).
      - Each shared file on Android has its own address (AND-2).
      - A late link never goes out as another blessing (SHARE-1).
      - The browser tab never holds a blessing's title (WEB-1).
      - Release logs carry no ids, durations, counts, words or titles.
      - The Android model download sends no device details (SPEECH-7).
    - **Sharing:**
      - The app never sends a blessing its own reader refuses (SHARE-8).
      - iOS reads every file of a batch, and its Inbox sweep keeps files still to come (SHARE-9).
      - A long emoji title can be sent as a file, or the app says it failed (SHARE-10).
      - Stop survives a fast clock (SHARE-7).
      - Removing a family member counts and removes only what it warned about (SHARE-3/HOME-3).
      - A slow incoming link never takes over a recording (SHARE-5).
    - **Website:**
      - Storage failures answer 503 (WEB-2).
      - A refused link spends nothing of the day's budget (WEB-3).
      - A corrected link opens in the same tab (WEB-4).
      - The landing page says Android is coming soon (WEB-8).
      - The privacy page says a shared blessing carries its rough place inside the locked copy (WEB-7).
    - **Spanish and layout:**
      - The largest-text delete button and the long changes panel now fit (ES-2, ES-3).
      - The wording after sending only a file is right (ES-5).
      - Ring names in Your links follow the phone's language (ES-6).
      - "Consultar" (ES-8).
      - Agreement, singulars and "e" before i (ES-10–13, SHARE-11).
      - The language buttons tell VoiceOver the chosen language (SPEECH-11).
    - **Home and other:**
      - The date bar no longer crashes at New Year (HOME-7).
      - A moved undated draft is counted once (HOME-6).
      - "For" follows a move, and a typed name is never changed (HOME-9).
      - The screen reader's go-back closes an open sheet first (HOME-10).
      - Android follows a language change while running (AND-7).
      - "Open with" offers every `.blessing` name (AND-9).
      - The model download stops looping on 416 (SPEECH-8).
      - Phone check leaves a real recording alone (SPEECH-3).
  - **Coordinator's rulings (open to change):**
    - **While locked, after Amen:** the screen shows only "The recording is kept. Unlock to see it." / "La grabación está guardada. Desbloquea para verla." (rule 5).
    - **A recording file that has bytes but won't open is never deleted.** It is kept aside, and everything readable is still recovered.
    - **A shared or handed-over blessing still waiting for its words is unfinished:** it is not sent.
  - **Lane leads' choices (open to change):**
    - **Hand-over and removal:**
      - Deleting after a hand-over is still allowed, and the warning names what the link did not carry.
      - A blessing autosaved during its family member's removal survives on the person's own ring.
    - **"For" names:** an auto-filled "For" name is remembered only while the app runs; after a relaunch it counts as typed.
    - **Polish check:** it is deliberately strict, and may refuse a good mend rather than risk moved words.
    - **Model download:** the User-Agent is "UponThyHead".
  - **Proven:**
    - Each fix has a test that fails before and passes after. Most tests drive the real home screen over a real SQLite store; others run on the iOS simulator, the Android emulator or the local website.
    - **Website gate:** 111 tests, tsc, build, HTTP proof and the browser checks all pass.
    - **App checkpoint at `614a05d`:** analyze clean, 1,025 of 1,025 tests.
    - **Final app gate on `f13f4d2`:** see the final report in the coordinator's thread.
  - **Not proven:**
    - Anything on a real phone: a real call, a real full disk, a real kill, TalkBack and VoiceOver themselves, Play-installed or AirDrop/Mail file hand-offs, release-build logs.
    - Android REC-4 on a device (the emulator's storage was full).
  - **Left unfinished (patches outside the repo):**
    - **Android:** the lock-cover focus and window gaps, a writer outlasting Amen, and rebuilding from readable parts. The review rated that routine broken.
    - **Home:** a blessing kept during a review missing from the sky on some ways home, and the camera's aim.
    - **iOS Inbox:** linked folders and file counts in the receive logs.
  - **Review of the speech lane's last two commits (`55a6de3` polish, `9d768e1` Android model download), by Codex, after the gate; seven should-fix findings, none fixed:**
    - **Polish's checks (`lib/polish/model_check.dart`), each reproduced against `55a6de3`; the phone's model could change meaning:**
      - Words swapped wholly within a homophone group pass. For example, "write with your right hand during the rite" becomes "right … rite … write".
      - A minus with a space before the digit ("- 5 degrees") can be dropped. So can a "%" after a number ("5% each year" becomes "5 each year").
      - Compound Spanish ordinals are not recognised. "vigesimoprimer" (21st) can become "trigesimoprimer" (31st).
      - Neighbouring single-word changes are each judged alone, so a phrase can be rewritten. "a safe harbor" becomes "a sane barber".
    - **Android model download (`ModelStore.kt`), from reading the code:**
      - After Cancel, a worker that was replaced can delete the new download's `.part`, or truncate it on a `200`. The delete and the open happen outside the lock.
      - An old worker's `thread = null` in `finally` can stop the worker that replaced it.
      - A short chunked `200` with no `Content-Length` is retried for ever.
  - **Known risks recorded:** see the lane reports. They include Replace mine then Finish while words are pending, removal reporting failure after it committed, and the sent-link record held in memory only.
  - **Questions for Noah:**
    - **ES-7:** a typed "Blessing"/"Bendición" title reads as untitled. Option A is a v11 migration; option B is to document it.
    - **AND-4/SHARE-4:** whether Android, which cannot know a send happened, should still offer Keep/Delete.
    - **SPEECH-5:** the older iOS recogniser can drop words across a pause, and choosing a rule needs a real voice on an older iPhone.
    - **WEB-6:** Spanish website pages.
    - **Location wording:** "Your location, once" on the privacy page and in the permission prompt.
    - **Hand-over Delete:** what it guarantees across a relaunch.
    - **The model download's User-Agent:** "UponThyHead" names the app to the model host.
    - **The iOS receive logs:** whether they keep their file counts.
    - **Android's per-app language picker.**
    - **HOME-9:** remembering an auto-filled "For" across relaunches, which would need a migration.
    - **Retrying:** whether a recording that never yields words is retried for ever.

- **Each link is proven on its own, so turning the link service on is configuration, not a build (built from the coordinator's brief: the code-side items of "Before the link goes live").** Nothing is pushed or deployed. The live service is still off (503).
  - **What was built:**
    - **The service** (`8c095f3`, `2e48079`; `website/lib/links/proof.ts`, `service.ts`, `store.ts`, `app/api/b/`, `app/api/proof/challenge/`; contract in `website/PROTOCOL.md` §4–5):
      - `POST /api/proof/challenge?for=create` hands out a five-minute challenge good for one link.
      - The proof is bound to `POST /api/b`, the challenge and the SHA-256 of the locked bytes, so it cannot be moved to other bytes.
      - `POST /api/b` takes JSON `{locked, proof}`:
        - iPhone, first time: an App Attest attestation. The service answers with a signed 30-day key pass naming the key and its public key, kept nowhere.
        - iPhone, after that: an App Attest assertion with that key.
        - Android: a Play Integrity standard-request token for that link.
      - The challenge is claimed once, by its hash only, after the proof verifies and before the copy is stored. A second use is `409 replay`.
      - Refusals: no proof `403 proof`; a proof that does not verify `400 proof`, counted by reason; a bad or expired key pass `401 key`.
      - The old way (octet-stream, optional `Blessing-Pass`, `POST /api/proof`) still works until `LINKS_REQUIRE_PROOF=1`, then is refused `403`. The live iOS 1.1 uses it.
    - **Limits and the owner's endpoints** (`92f6666` and `8c095f3`):
      - A refused newcomer no longer counts inside the limiter.
      - `/api/status` and `/api/sweep` refuse every request when `CRON_SECRET` is unset, and compare the bearer in constant time.
      - Challenge handouts and proof checks are limited separately.
      - Calls to Google to decode a token are capped at 40 per network a day per instance.
      - Development App Attest keys are refused on Vercel production.
      - A spent challenge is kept one minute past its life, for clock skew.
    - **The app** (`a69fb84`, `2f64830`; `lib/share/link_service.dart`, `lib/share/proof.dart`, `ios/Runner/Proof.swift`, `android/…/ProofChannel.kt`; adds `crypto`):
      - iPhone: attests a key once, keeps the key id and key pass in the Keychain (this device only), then signs an assertion for each link.
      - Android: asks Play for a token per link, only when the app was installed by the Play Store.
      - The old pass is deleted on first launch.
      - The 6-second limit still holds. A debug build pointed at this Mac, the simulator (no App Attest there), and an Android app not installed from Play all send no proof.
    - **Checks:** `bd46d7d` lets `tool/link_acceptance.sh` and `tool/android_share.sh` be pointed at a built website copy and a shots folder.
  - **Coordinator's choices (open to change):**
    - Attest once and assert per link, rather than a new attested key per link: Apple advises against attesting for every request.
    - While proof is not required, a phone whose proof fails (for example a rooted Android phone) still shares, without proof, after one retry. This follows the order decided on 2026-11-16 and 2026-11-18, and weakens nothing, since anyone may send without proof until `LINKS_REQUIRE_PROOF=1`.
  - **Lane leads' choices (open to change):**
    - The key pass lasts 30 days, to keep calls to Apple rare.
    - The Play signing certificate is not pinned (the package and `PLAY_RECOGNIZED` are checked), so a change of Google's signing key needs no server change.
    - The service also accepts an App Attest assertion signed over the nonce (ES256), not only the direct digest.
    - At most one retry per link, whatever the refusal: at most two challenges, two proven posts and one post without proof.
    - On iPhone a new key is kept only after a 201. If Apple says the key is gone, a new one is attested in the same call.
  - **Proven:**
    - **Over HTTP against a local production build of the website** (`website/tests/request-proof.http.ts`; rerun from `website/` with Node 24: `heavy node --experimental-strip-types tests/request-proof.http.ts`). It uses an App Attest attestation and assertion in Apple's formats (from a test root) and Play's `decodeIntegrityToken` answer from a local stand-in for Google.
      - Accepted: an iPhone attestation (with key pass), an assertion with that pass, and Android.
      - Refused: two uses of one challenge (one 201, then 409; Google not asked again); wrong app id and wrong package; an expired challenge; a changed byte in the attestation, the assertion or the locked bytes (400 proof); a changed key pass (401); no proof (403); old-way links with require-proof on (403).
      - A link made with proof opened, and the existing protocol code decrypted it with the key from the `#`.
      - With Vercel production simulated, the test root, the test key pass and the stand-in for Google had no effect.
    - **Final gate:**
      - website `pnpm test` 103 of 103, and `pnpm build` (with its type check) after `2e48079`; the website has no linter configured;
      - `flutter analyze` clean, `flutter test` 892 of 892, and `test/link_proof_test.dart` 23 of 23 after `2f64830`;
      - Android debug APK, iOS simulator build and iOS device build (unsigned) all build.
      - Reviews: Claude Opus security review of the service and of `92f6666`; Claude Sonnet of the harness fix; Codex of the app, twice.
    - **The existing link flows, against the local website at `8c095f3`.** Both phones took the way without proof, as they should: the build pointed at this Mac sends none, the simulator has no App Attest, and the emulator install is not from Play.
      - Android emulator, `tool/android_share.sh --only 1,5,3`: 19 of 19.
      - iPhone simulator, `tool/link_acceptance.sh` phases 1–2: links made, opened back with every field whether the app was closed, locked, in front or behind, stopped, 22 refusals as the contract says, no key leaked.
  - **Not proven:**
    - A real App Attest or a real Play Integrity token: the simulator has none, and Play answers only for a Play install.
    - Apple's real root against a real attestation.
    - The new challenges table on the real Neon database.
    - The proof path in the app against a running service: it runs only for `https://uponthyhead.app`.
    - The one-line SHA-256 in Swift and Kotlin (only real phones exercise it).
  - **Known:**
    - Google's Play Integrity library (1.4.0) can log the request hash on an internal error: a hash of the challenge and the locked bytes' digest, nothing of a blessing.
    - A plain `xcodebuild -sdk iphoneos` build fails before Swift compiles, on an older mismatch (the generated plugin package says iOS 13, `liquid_glass_widgets` needs 15). Flutter's own device build is fine.
  - **To turn the service on (configuration only):** see "Before the link goes live" below; the go-live steps are listed there.

### 2026-11-24

- **iPhone and iPad 1.1 (build 16) is live on the App Store** since 2026-11-24 15:10 UTC, with the captioned pictures. Claude did not release it; the version was set to manual release, so it was released from App Store Connect by someone else (not yet confirmed who). The two checks that were to come before release (polish with the phone's own model on Noah's iPhone Air; the scripts that play speech aloud) had not been done.
- **Android is sent to Google's review (Noah: "ok, i made the choice, keep going").**
  - **AI asset declaration: "Don't label assets".** Noah chose it himself in Play Console. (Claude had recommended labelling the icon, which came from an image generator.)
  - **Countries:** everywhere Play offers, including "rest of world", except China, as on the App Store.
  - **The production release** is build 1.1.0 (17), a full rollout, with first-release notes in English and Spanish.
  - **Managed publishing is on** (it could be switched on once the release was drafted). An approved app waits in Publishing overview until someone presses Publish; it does not go live by itself. Publishing is at Noah's word.
  - Sent as 15 changes on 2026-11-24. Google says a first review usually finishes within 7 days.

### 2026-11-23

- **Version 1.1 (build 16) is submitted to Apple with the captioned pictures (Noah: "let's push these, they look great").** Created through Apple's API with "What's New" in English and Spanish, build 16 attached, the 42 captioned pictures in place of the plain ones (the Spanish set serves es-MX and es-ES). Release is manual: after approval it waits for Noah's word.
  - **Submitted without two checks that were to come first:** Noah has not tried polish with the phone's own model on his iPhone Air, and the scripts that play speech aloud (Spanish, review, polish, drafts, recovery, the speech tests, the integration tests) have not run on this build. Holding the release after approval leaves room for both.
- **Android goes to Google Play (Noah: "work on our android release").**
  - **The app exists in Play Console** on Summit Studio's organisation account: "Upon Thy Head", package `dev.summitstudio.uponthyhead` (fixed for ever), a free app, category Lifestyle, public contact `hello@summitstudio.dev` and `https://uponthyhead.app`.
  - **Signing:** an upload key made this day, `important/upload-keystore.jks` (the folder is git-ignored; `important/readme.txt` says what each file is). `android/key.properties` points Gradle at it; without that file a release build falls back to the debug key. `tool/play_bundle.sh` builds the bundle and refuses one not signed with the upload key. Google Play signs the app phones get (Play App Signing).
  - **Build 1.1.0 (16) is on the internal testing track,** with no testers chosen. The version code is the iPhone's build number; Play refuses a code it has seen.
  - **Links open in the app:** the website's `/.well-known/assetlinks.json` names the package with Play's signing key (`BE:D9:…:92:F7`) and our upload key.
  - **Google's declarations, as answered (Claude's answers, for Noah to overrule):** privacy policy `https://uponthyhead.app/privacy`; no ads; no advertising ID; sign-in details "restricted" with the note that there is no account and the only gate is the optional app lock on the device's own screen lock; content rating questionnaire all "no" (Everyone, PEGI 3), including "users exchange content with each other", because a shared blessing travels through other apps as a link and the app has no messages, no list of people and no inbox; target age 13 and over; data safety "no data collected, none shared", because a shared link holds only a locked copy we cannot read (Google exempts end-to-end encrypted data) and nothing else of the person's leaves the phone; not a government, financial or health app; trader status applies (Summit Studio LLC), terms `https://uponthyhead.app/terms`.
  - **The listing** is in English and in Spanish three times over (Latin America, Spain, United States), with Play's own text: the App Store description with "fingerprint or screen lock" for Face ID, no mention of iPhone, and a paragraph on the one-time 60 MB download that writing the words needs on Android.
  - **Pictures for Play:** phone pictures must be 9:16 there, so the Android frames are 1350 by 2400, drawn by the same generator from Android screenshots (`tool/store_shots_android.sh`, `tool/store_frames/build.mjs android`); the feature graphic and 512 icon by `tool/store_frames/play.mjs`, into `design/store/play/`.
  - **Still to do before it can go to review:** the listing's "AI asset declaration" (Noah's answer: the icon came from an image generator); then the production release, at Noah's word. Managed publishing could not be switched on yet ("You can't turn on managed publishing right now").
  - **The Android final evaluation (the one full check before Play; an Opus evaluator, about two hours, Pixel 10 Pro on Android 17 and Pixel 3a on Android 14).**
    - **Works:** the release build as Play shrinks it, including writing the words (never run before: 1.9 words wrong per hundred on the 38-second English blessing, 13.7 s from Amen to words) and the speech model's download from its real host; a fresh install end to end; `android_tests.sh`, `android_record.sh` (31 of 31) and `android_lock.sh`; `android_share.sh` 37 of 38 and `android_words.sh` 13 of 14, the two misses being the known PDF title and a text match in the test itself; every feature built since Android was last looked at (the family menu, entering a past blessing, the hand-over sheet, polish and its glint, the changes screen, Your links, credits, pull down to go back, Edit, Delete, launcher shortcuts, the glass controls); the main path in Spanish and at the largest text.
    - **Fixed, in build 17:** the recording's notification was filed as silent, which a Pixel hides on the lock screen, so a locked phone gave no sign it was recording (a new channel at default importance, still without sound or vibration); Back with the family menu open sent the app to the background (it now closes the menu).
    - **Also in build 17 (the coordinator):** 64-bit only. The speech engine has no 32-bit build, so a 32-bit phone could have installed the app and never written a word; Play no longer offers it to those 603 device models.
    - **Known and left:** at the largest font and display size the family menu cuts off "Add a family member"; an unfinished typed-in blessing's page says "The recording stays on this phone until you finish" though it has no recording (the wording is shared with iPhone); the polish glint runs a little past the changed word.
    - **Not proven without a phone:** a real microphone in a real room; the lock-screen notification under other makers' settings; the speed of writing the words on a slow phone.
  - **Build 1.1.0 (17) replaced 16 on the internal testing track.** The declaration for the microphone with the screen locked is filed as "background audio input", with the film at `https://uponthyhead.app/play/recording-locked.mp4` (`website/public/play/`, made on the emulator from build 17's code).
  - **Later:** Play Integrity (a Google Cloud project linked in Play Console, a service account, two values in Vercel); proof that links open in the Play-signed app, which needs a phone or an emulator signed in to Google as a tester.

### 2026-11-22

- **The App Store pictures become captioned frames (Noah, after two plainer tries: "all the same shape and forgettable … cross over two screenshots … different colors and shapes to highlight what's important").** The seven pictures are drawn as one strip and cut apart, so the home screen sits across pictures 1 and 2 and its ring runs out of the phone on both sides; the ring does the same from the family screen in 6. Two night-sky pairs, one gold panel, one black, one cream. The piece that matters in each screen is drawn again large: the Listening pill, the spoken words with the left-out words struck, the two family cards, the Send button.
  - **Wording** is the website's own headings, and the Spanish follows the Spanish store text. Noah turned down "One light for each blessing" as a cliché; picture 2 reads "Every blessing, where you can find it."
  - **Made by** `app/tool/store_frames/build.mjs` from the plain screenshots (`tool/store_shots.sh`), into `design/store/framed/<lang>/<device>/`. iPhone and iPad, English and Spanish.
  - **Not real captures:** the enlarged pieces, the lights at 2019, 2021 and 2023, and the small background stars are drawn to match the app. The screens inside the phones are real.
  - **Left out:** typing in an old blessing (screenshot 6 of the plain set) has no frame. They go to Apple with version 1.1, at Noah's word.

### 2026-11-21

- **Your links: the Stop button crushed the title (found by Noah watching the simulator; in the released build 12).** A pill button was held to 420 points wide for the iPad on 2026-11-18. Beside other things in a row that made it 420 points wide, so on Your links a live link's title was squeezed into a one-letter column. A pill now takes that limit only where its space has an edge; in a row it keeps its own width (`widgets/buttons.dart`, `test/pill_width_test.dart`). Seen right on a simulator in English and Spanish. The link script had passed with this fault on screen: the scripts take pictures but do not fail on an overflow.
- **The rest of the final evaluation, on `master`:** link, share, shortcut, file, the changes, cover and Your links walks and the store restart test pass. The file test's "newer version" file was marked version 2, which the app has read since build 8; it now uses one above whatever the app reads. **Not run:** Spanish, review, polish, drafts, recovery, the speech tests and the general integration tests. They play prepared speech through the Mac's speakers, and Noah asked for that to stop; they wait until the simulator is muted or he is away. Two delegated evaluators stopped with a provider error after one script each, so the scripts were run from the organising thread.

- **Version 1.0 (build 12) is released (Noah: "let's release first, and then push an update tomorrow").** Apple approved it the same day it was submitted; it was released through Apple's API and reads "Ready for Distribution". The store page is `https://apps.apple.com/app/id6836352663`; Apple can take up to a day to show it everywhere.
  - **Released with known faults,** all fixed on `master` for the update: the Spanish family menu's count line is cut off, the date bar's year labels run together on a ring spanning many years, Continue on the welcome is below the screen at large text, and the largest-text layout faults.
  - **Released before the rest of the final evaluation had run.** The link, share, Spanish, review, polish, drafts, recovery, file and shortcut scripts were started after approval and run on `master`; any fault they find that build 12 shares goes into the update.
  - **The update (1.1):** build 13's layout fixes, polish with the phone's own model, and the polish animation. Not to be submitted until Noah has tried the model on his iPhone Air.
  - **Owed on the website once the store page is live:** the download button (`download` in `website/app/content.ts`) and the link page's "coming to iPhone and Android" wording.

- **Polish's light over the words (built 2026-11-21; Noah: "polishing should have a nice loading animation").** No spinner: the progress is shown on the blessing's own words on the review page (`lib/review/polish_light.dart`).
  - **While the model works:** the piece of the words with it (the same pieces of up to 1,200 characters it is sent in) carries a slow, soft band of gold light passing over it, a little downhill, behind the letters and warming them toward gold; between passes the piece keeps a faint steady glow. Pieces not yet reached are dimmed toward the page (36%); finished pieces are as always. Each change of piece fades over about a second. `Polish.runWithModel` and `ModelSource.find` now take `onPiece(index, pieces)`: each piece as it is sent, then `pieces.length` when all are answered; never after a cancel or with no model.
  - **The label:** a small gold light, drawn like a blessing's light on the sky, breathing four seconds in and six out (the sky's own breath), before "Polishing…". It grows with the text size, to twice its size at most.
  - **The finish:** the words polish changed (each change's original words) glint gold once, about 1.5 seconds rising and settling; the row reads "Polished for reading" at once; **the changes screen now opens when the glint has settled, about 1.5 seconds later than before** (it used to open at once and would have hidden the glint). Rules-only polish (older phones, Android) gets the glint and nothing else, with no waiting state. Nothing found: everything settles, no glint.
  - **Reduce Motion** (`MediaQuery.disableAnimations`, as elsewhere): no band and no breathing; the piece being worked on has a steady soft tint; the glint is a fade in and out. Those fades use `AnimationBehavior.preserve`, because Flutter otherwise cuts an animation to a twentieth of its length under the system's Reduce Motion and the fade was lost.
  - **How it is drawn:** it only paints, over and under the existing `CupertinoTextField`. It reads where the words are from the field's own laid-out text (`RenderEditable.getBoxesForSelection`, kept until the words or the width change), so it stays on the right words as the page scrolls, at any text size, and when words are corrected while the model works. It is its own repaint boundary over the field's kept picture; a frame of the band repaints that layer alone and lays out nothing. Every ticker stops on finish, cancel, leaving the page, and disposal. Editing, selection and the screen-reader node are untouched; the light adds nothing to be read; the live "Polishing…" announcement stays.
  - **Also fixed:** "Polishing…" and "Nothing to polish." sat in fixed 44-point boxes, which cut the words off at the largest text sizes; they are now at least 44 points.
  - **My choices (not ruled on):** the band's speed (a 4.2-second pass, then 1.4 seconds of rest), its brightness (17% gold behind, letters warmed up to about 60%), the 36% dimming, the light before the label rather than after, the 1.5-second glint and holding the changes screen for it, and glinting the original words of each change (the field shows the spoken words).
  - **Proven:** `test/polish_light_test.dart` (the pieces reported in order and then the end, none after a cancel or with no model; the band on pieces one, two and three in turn; every ticker stopped and no frame scheduled after finishing, leaving, and taking the page away; Reduce Motion with no moving band, no breathing and the glint still a full fade; rules-only with no waiting state; nothing to polish with no glint). On iPhone 17 Pro (clean) with a stand-in model (`integration_test/stand_in_model.dart`, under integration_test/ so no app build can reach it; about three seconds a piece on film so the walk's scrolling keeps up) by `tool/polish_light_walk.sh`: a three-piece blessing filmed from press to the changes screen, again with Reduce Motion, and once in Spanish at the largest text size (`design/sim/polish-light/`).
  - **Not proven:** the real model's pace (a few seconds a piece is expected). On this simulator, Reduce Motion written to its settings did not reach the app even after a restart; that run sets Flutter's own flag instead, as `reduce_motion_test.dart` does. Not seen on a phone or on Android.
  - **Seen in passing, not touched:** at the largest text size in Spanish the changes screen's "1 de 3" overlaps "Mayúscula" under "Cambio leve".

- **Polish with the phone's own model (built 2026-11-21, iPhone and iPad; Noah: use the phone's AI to polish better than rules can).** Apple's on-device model (Foundation Models, iOS 26, Apple Intelligence on) is a second source beside the rules. Android stays rules only.
  - **Only when Polish is pressed.** A correction afterwards runs the rules again, never the model. Rules and model both run; where both change the same words, the rules' change wins.
  - **The app does not trust the model** (`lib/polish/model_check.dart`). Its text is lined up word by word with the spoken words. Kept: punctuation, capitals, paragraph breaks (made a blank line), and one word for one word when it was plainly misheard (a sound-alike pair, a near spelling, accents) or is a name spelled as the blessing's details spell it. Dropped without a word: words added, left out or moved, a phrase for a phrase, numbers, names the details do not hold, a paragraph joined, markup, and any change to scripture language ("thee", "thou", "unto", "-eth"/"-est" forms; "vosotros", "os", "vuestro", the "-áis"/"-éis" forms). A piece where under 70% of the words come back the same is dropped whole.
  - **Sizes:** punctuation, capitals and paragraphs measure light; a corrected word moderate (the existing `measureSize`). Nothing the model can make measures heavy. Stored with the existing kinds `punctuation` and `grammar`, so files and the website opener need no change; the changes screen names them "Punctuation", "Capital letter", "New paragraph", "Word corrected".
  - **Long blessings** are cut into pieces of at most 1,200 characters at a paragraph, a sentence end, a comma, or between words, and each piece goes in a session of its own. Apple's model reads 4,096 tokens at once for instructions, piece and answer together (TN3193); 1,200 characters is about 400 tokens. Each piece has 25 seconds; a refused, failed or late piece gets the rules alone and the rest carries on.
  - **While it works** the Polish line reads "Polishing…". Leaving the page cancels the work and nothing is added. With no model (older phone, Apple Intelligence off, model not ready, language not taken, Android), polish is exactly as before; the hint under the button mentions punctuation only when the model is there.
  - **Nothing leaves the phone:** only `SystemLanguageModel` is used, with no tools. The framework's cloud model is a separate type the app never names. Nothing of a blessing is logged, not even in an error.
  - **The phone check** now reports the model's availability and reason (Speech engines item).
  - **My choices (not ruled on):** Apple's "permissive content transformations" guardrails, since blessings speak of illness and death; greedy sampling; the 70% and 25-second limits; capitals may be added anywhere but taken away only at a sentence start, never from "I" or a mid-sentence name; a paragraph already in the words is never joined; FoundationModels is weakly linked so iOS 17-25 phones still launch.
  - **Proven:** the check against a stand-in model in 35 unit tests (`test/polish_model_test.dart`: punctuation only, a paragraph, "there" to "their", "thee" to "you" dropped, rewording, an added sentence, words removed, a full rewrite, empty answers, an introduction line, Spanish accents and opening marks; after every kept change only allowed differences remain), stitching across 30 sentences in several pieces, and the review page with a stand-in model (`test/polish_model_widget_test.dart`). On the simulator the model reports `modelNotReady`, and `tool/polish_acceptance.sh` passed unchanged on iPhone 17 Pro (clean). A release build for a phone compiles, with FoundationModels weakly linked.
  - **Not proven:** anything the real model does. Its answers, speed, refusals and Spanish support can only be seen on a phone with Apple Intelligence (Noah's iPhone Air, by TestFlight).

- **Version 1.0 (build 12) was submitted to Apple at 12:54 am Central** and is waiting for review. Release is manual. The final evaluation was stopped early so the submission could go in; it ran the entry, family, hand-over, iPad, first-run and lock scripts and the looks by eye, and found nothing a reviewer would hit in normal English use. The scripts it did not reach (link, share, Spanish, shortcut, file, review, polish, drafts, recovery and the older ones) are still owed before release.

- **The evaluation's faults, fixed for build 13 (Noah: "You're working on these?").** Two builders, one on home and the family menu, one on the other screens.
  - **Date bar:** the year labels no longer run together. The bar picks the smallest step from 1, 2, 5, 10, 20, 50 that keeps 8 points between labels, and above a step of 2 it names round years only. Rings of five years or more that fitted before still name every second year.
  - **Family menu:** a row whose name or count line does not fit on one line draws its own words and wraps, at any text size. This is what every Spanish user saw cut off at normal size. English at normal size is unchanged when the line fits.
  - **Home caption:** the bottom of home may not rise above a line just under the ring; the caption grows with the text size until it fills that room, then stops. The ring is not shrunk.
  - **First run:** Continue is pinned at the bottom of the welcome and the words scroll above it. This was a fault in the app, not in the test: at large text Continue was below the screen and nothing showed that the page scrolled.
  - **Titles and labels never break inside a word.** Large titles stop growing at twice their size and shrink when one word is still too wide (`widgets/whole_words.dart`, also built into the balanced-text widget). Applied to every large title, not only the four the evaluation named.
  - **Recording start, Unlock, the hand-over sheet, "Use my location":** fixed heights became minimum heights or a scrolling column, so nothing overlaps or is cut at the largest text.
  - **Settings and the person page:** a night-sky shade covers the strip under the clock and back arrow once the page is scrolled. It is hidden at rest. Home is untouched.
  - **Proven:** analyzer clean, 831 unit and widget tests pass, every fault screen looked at on a simulator before and after in English and Spanish at the largest text, and normal-size English screens compared with before. **Not proven:** nothing was run on a real phone; the rest of the evaluation scripts have not run on these changes.
  - **Left as they are:** at the largest text in Spanish the date sheet's Done is below the fold (it scrolls); the date wheel's day, month and year sit tight; home's date line can touch a star name such as "Castor", which also happens at normal size.

### 2026-11-20

- **Six fixes before the store build; the app is now 1.0.0 (build 12).**
  - **Review page:** at the largest text on a narrow phone the listen row's time goes under the line instead of overflowing. The iPad layout test had been skipping this case; the skip is gone.
  - **iPad in landscape:** home measures where its top controls end and, on a screen wider than it is tall, zooms the sky just enough for the ring to pass 16 points below them. Portrait screens are untouched. Limit (the builder's choice): never more than about 3.3×, so above roughly 60° latitude the line can still reach the controls.
  - **Glass menu at large text:** the pinned glass package holds the count line to one line, so at large text the app draws the name and count itself and the count wraps as far as it needs (it can be three lines on a phone).
  - **Reduce Motion:** when a blessing is kept, the camera goes straight to home's framing and the lights fade in.
  - **Privacy and Terms in Settings, under About.** App Review guideline 5.1.1(i) asks that the privacy policy be reachable inside the app. Only the name "privacy" or "terms" crosses the lock channel; the two addresses are in the Swift and Kotlin code, so the channel can open nothing else. The browser loads the page; the app still makes no network call but the link service.
  - **Credits in Settings, under About:** the HYG Database (CC BY-SA 4.0, which requires the credit), d3-celestial's constellation figures (BSD 3-Clause), NASA's Milky Way with Gaia data, Newsreader; on Android also whisper.cpp, Whisper and Silero VAD (MIT).
  - **Proven:** analyzer clean, 638 unit and widget tests pass, one look at the iPad in landscape on a simulator. **Not proven:** the Kotlin change was not compiled; Privacy and Terms were not opened on a device; the Reduce Motion fade was not seen by eye.
  - **Open:** BSD 3-Clause asks for its notice and licence text, not only a credit line; a licences page (in the app or on the website) would settle it. The Milky Way picture's source is taken from the prototype's own credits; the file carries none.

- **Getting ready for Apple's review (Noah: "please get on it. let's open up the browser and begin submitting things").** Asked whether the app was ready for review, the answer was no: the listing in App Store Connect was empty, the website had no privacy or help page, and the final evaluation had not run.
  - **Website:** `/privacy` and `/support` added (Apple requires both addresses). They are plain reading pages like `/terms`; the three share `website/app/plain-page.tsx`, and their words are in `website/app/content.ts`. Every sentence on the privacy page describes what the app and the link service do today, so the code and that page change together.
  - **The listing, filled through Apple's API** (scripts kept in the session's scratch folder, not the repo): description, promotional text and keywords in English (U.S.), Spanish (Mexico) and Spanish (Spain); subtitle "Keep your priesthood blessings" / "Guarda tus bendiciones"; support, marketing and privacy addresses; copyright "2026 Summit Studio, LLC"; review notes that walk the reviewer through recording, entering and family, and say what leaves the phone.
  - **Choices nobody ruled on (mine; each can be changed in App Store Connect):**
    - Categories: Lifestyle first, Productivity second.
    - Age rating: every answer "none", which gives 4+. Sharing a blessing by link with a person you choose was not counted as user-generated content or messaging.
    - Price: free. Countries: all 174 except China mainland, which now asks every new app for a security assessment and a filing on generated content.
    - Release: held for Noah's button after approval, not automatic.
    - Content rights: "uses third-party content, with the rights", because the app ships the HYG star catalogue (CC BY-SA 4.0) and NASA's Milky Way.
    - Keywords include "LDS" and "SUD", which people search for although the Church asks that they not be used as names. They are never shown on the page.
    - App Privacy: "No, we do not collect data from this app", saved but not published. Apple's own definition of "collect" is data sent off the device and stored "in a readable form"; the only thing the service stores is a locked copy it cannot read. Publishing is a declaration in Noah's name, so the Publish button is left to him.
  - **Found while doing it, and sent to the builder:** the app showed no credit for the star data (the licence requires one) and had no link to the privacy policy inside the app (App Review guideline 5.1.1(i) requires one). Both go in Settings, under About.
  - **Left for Noah:** the review contact (name, phone, email), the App Privacy Publish button, the Digital Services Act status (Apple shows this app as "non-trader"; an LLC offering an app is probably a trader, and a trader's address, phone and email are shown to people in the European Union), and Submit.

### 2026-11-18

- **Pull down on a blessing's reading page to go home (Noah: "it needs to be intentional").**
  - **What was built (`app/lib/read/read_screen.dart`):** a pull down that begins with the page resting at its very top moves the page down with the finger and fades the page by up to half, so the sky shows through. Let go past the distance, or past a shorter distance with a firm flick, and it goes home exactly as Back does (`onBack`); the page stays where it was let go while the usual close fade takes it, so it is one motion. Short of that it springs back in 260 ms and nothing changes. The scroll is held still while a pull has it, and the release does not bounce.
  - **Numbers (mine):** the page moves 0.6 of the finger's travel. It goes home at 120 points of page movement (about 200 points of finger, under a quarter of an iPhone 17 Pro's height), or at 48 points (about 80 of finger) if let go at 1,100 points a second or faster. "At rest" means scroll offset 0 and no scroll movement (scroll, coast or bounce) in the last 400 ms.
  - **Other choices (mine):** a touch that stays still for the long-press time (500 ms) before moving is never a pull, so selecting text is left alone. A drag that is more across than down is not a pull, so the left-edge swipe is unaffected. A second finger cancels it. Nothing happens while any sheet or question is up (`Sheet.anyUp`), or when the touch starts on the Back, Share or Edit buttons. Reduce Motion: the page does not follow; a pull that qualifies just goes back with the normal fade. No haptic, because the app uses none elsewhere. Nothing new for screen readers. It is only on the reading page, not on Edit or review. The code is shared, so iPad and Android behave the same.
  - **Proven:** `app/test/pull_down_test.dart` (9 widget tests). A long pull follows with resistance and goes home. A short slow pull settles back. A short flick goes home. A drag begun scrolled down that carries past the top stays. A fling from mid-page, and a pull made while it is still coasting in, both stay. A scroll up from the top scrolls. A short blessing can be pulled away. Nothing happens with the share sheet up. Reduce Motion works. `flutter analyze` is clean and the whole `flutter test` suite passes (620, including the unchanged iPhone goldens). One look on the iPhone 17 Pro simulator through `integration_test/pull_down_shot_test.dart`: `design/sim/pull-down/01-mid-pull.png` (page about 100 points down, held) and `02-after-letting-go.png` (home).
  - **Not looked at:** a real finger on a real phone (whether 200 points of travel feels right is Noah's call), iPad, Android, Spanish, largest text, VoiceOver.

- **Handing a family member's whole ring to their own phone (design/entry-and-rings, B1 rows 9–16 and "Two parents"; Noah's rulings of 2026-11-18).**
  - **What was built:** one quiet row, "Hand over Emma's blessings", on Emma's own page in Manage family (not on the add page, not for someone with no blessings). It opens the sending sheet in the share sheet's card: Emma's ring and its count, a **Kept by** row (filled from the ring's most common From name; the name typed is remembered for next time), "Send Emma's ring", "Emma can keep them in Upon Thy Head.", and "This sends a link. Anyone who has it can read these blessings." It goes out through the system share sheet, is listed in Your links as "Emma's ring" (so it can be stopped), and lasts 30 days. Once sent, the sheet asks "Keep Emma's ring on this phone, or delete it now?" with Keep as the gold button; kept, Emma's page says when it was handed over. It can be handed over again at any time and always sends the whole ring. On the receiving phone the link opens "Your blessings were kept for you." (or "Four more of your blessings" when the phone already keeps some), then each new one to read, oldest first ("1 of 5"), then Not now / Keep them. Kept blessings join "For me" by their dates; under the count, "Kept for you by Dad" (after a second parent, "Kept for you by Dad and Mom"); each one's reading page says "Kept by Dad". A blessing the phone already has is kept once, as it is. Nothing shows while locked. In a browser the link's page shows the ring readable, oldest first, and says they can be kept in Upon Thy Head. English and Spanish; iPad sentence for "on this iPad".
  - **Data and format:** record `version` 3 with `"kind": "ring"`, `keptBy` and `blessings` (up to 2,000), only ever inside the locked copy (website/PROTOCOL.md §2, docs/blessing-file.md). The store goes to version 10: `blessings.kept_by` and `people.handed_at_ms`. Settings key `keptBy`. Your links stores a ring under `ring:<personId>`.
  - **Limits (website/lib/links/service.ts):** a locked copy may now be 512 KiB (was 64 KiB), so a ring of 100–150 ordinary blessings fits; the whole service's day budget is 12 MiB (was 6; thirty days is 360 MiB, inside Neon's free 0.5 GB); new: one client may make 3 MiB of copies a day. The app keeps a **single** blessing's link to 64 KiB as before, so every single-blessing link still opens in an older app.
  - **Claude's choices (open to change):**
    - Version 3 rather than a new format name, so an app or page made before rings says "made with a newer version, update the app".
    - Delete after sending goes through the existing "remove Emma" confirmation (one more tap, the same words as removing her).
    - Removing a person does not stop their ring's link; it is stopped from Your links.
    - No blessing-file fallback for a ring: if it cannot be sent (offline, too big) the sheet says why and the button stays to try again.
    - One full-screen receiving flow for a first and a later hand-over; only the welcome's words change.
    - A ring that brings nothing new opens no screen: the phone switches to "For me" and says it already has them.
  - **Proven:** `test/hand_over_test.dart` (23 tests: the bundle's round trip with precision and entered; older readers say "newer"; refusals; the same blessing twice kept once; 512 KiB accepted, one byte over refused; a ring too big refused before sending; a ring link carries no name or title outside the locked bytes and opens to the new ones; an old single-blessing link still opens; joining "For me" by date; a second parent adds only what is new and names both; "Kept for you by" with one and two names and "Kept by" in English and Spanish; the store migration from 9; both sheets in English and Spanish at normal and the largest text, nothing overflowing). Website: 81 of 81, with ring reading and the per-client byte limit. `flutter analyze` clean; the whole `flutter test` ran once (5 failures from this change, all fixed and rerun). One look on a temporary iPhone 17 Pro simulator against the website run locally: `design/sim/handover/01-sending-sheet.png`, `02-ring-arrives.png`, `03-reading-oldest-first.png`, `04-kept-for-you-by.png` (`tool/hand_over_shot.sh`). That look fixed the receiving screen showing the empty sky's line through it.
  - **Not looked at:** the link reached the app on the simulator as iOS's own "incoming" message, not through `simctl openurl` and the "Open in" alert; the browser page for a ring (tested in code only); Spanish, the largest text, the screen reader and iPad on a real screen; Android; the Keep/Delete step and "handed over" line on the simulator (widget tests only); locked arrival (unchanged path, not rerun).
  - **Questions for Noah:**
    1. An app made before rings shows a ring over 64 KiB (roughly 20+ long blessings) as "This link could not be opened." rather than "update the app". Fine, or should rings stay under 64 KiB until most phones have updated?
    2. A ring always joins the receiver's "For me", even if the receiver is the other parent rather than the child. Right?
    3. Should removing a family member also stop their ring's link?

- **Liquid glass on home's head (Noah: "use this for liquid glass elements and menu. the user dropdown in the top left, and the menu collection in the top right": package `liquid_glass_widgets`).**
  - **What changed:** `liquid_glass_widgets: 1.17.5` (pinned exactly) and `cupertino_icons` added. `main.dart` loads its shaders before the first frame and wraps the app in its scope (`glassScope`, glass pinned dark). The capsule at the top left (`people/sky_switch.dart`) is now a `GlassButton.custom` that morphs into the package's `GlassMenu`: the same rows, counts, tick, Add a family member and Manage family (once someone is added), each doing what it did. "More" and the list toggle at the top right are one `GlassButtonGroup` (`home/head_buttons.dart`). Locked, the head is still the plain "For me · Locked": the capsule and any open menu leave the tree at once (the old `Navigator.pop` on lock is gone, as the menu is no longer a route). Keys kept: `sky-switch`, `sky-switch-label`, `pull-down-<code>`, `more`, `list`. The menu panel no longer has its own `pull-down` key, so `integration_test/family_test.dart` now looks for the `pull-down-me` row.
  - **Claude's choices (open to change):**
    - Neither top-right button opened a menu, so there is no top-right menu. Nothing was invented.
    - The tick and plus stay **before** the name (the app's own glyphs, in the item's leading slot), where iPhone's own menus put the tick, not in `trailing`.
    - The package's default dark glass ("iOS 27" dark), with the touch glow turned off on the menu and a faint ink selection. No tint of our own.
    - Like iPhone's glass menus, the menu grows **over** the capsule from its top leading corner, rather than hanging under it. The package keeps it 16 pt inside the safe area, so on iPhone it starts about 19 pt below the capsule's top, clear of the Dynamic Island.
    - Each row's height is computed in the app, so the package sizes the menu to fit its rows. At large text (over 1.3×) the menu takes the full width and names wrap to two lines.
  - **What the package could not do:** a row's count line is one line at most (the package fixes it), so at the largest text a long count line ends in "…". The full line is still read by VoiceOver (the row's value). There is also no key on the menu panel (see above).
  - **Looked at:** `flutter analyze` clean, the whole `flutter test` passed (588; people_widgets and screen_reader updated for the new controls, covering Spanish and the largest text). One look on "iPhone 17 Pro (clean)": `design/sim/glass/1-home-capsule-and-buttons.png`, `2-person-menu-open.png` (`integration_test/glass_shot_test.dart`). The Android release APK builds. **Not looked at:** Android on a device (glass vs. its fallback), iPad in either orientation, Spanish and the largest text on a device, Reduce Motion and Reduce Transparency on a device, and the morph's motion itself.
  - **Questions for Noah:** should the other controls follow (list in the report: New blessing, the caption's arrow, Unlock, the drafts badge, the back button over the sky, the language pull-downs)? Is the menu growing over the capsule (iPhone's way) right, rather than under it as before?

- **Proof of the app and warnings for the link service (built from the coordinator's brief; Noah: "let's add the attester for ios and android and add warning limits, and call it done").**
  - **What was built:**
    - **The service** (`website/lib/links/proof.ts`, `service.ts`, `store.ts`, `alerts.ts`; routes `app/api/proof/`, `app/api/proof/challenge/`, `app/api/status/`): a stateless five-minute challenge signed with `LINKS_PASS_SECRET`; `POST /api/proof` verifies an App Attest attestation (chain to Apple's App Attest root, nonce, key id, app id hash, zero counter, production environment) or a Play Integrity token (decoded by Google with a service account; package, requestHash, timestamp, `PLAY_RECOGNIZED`, `MEETS_DEVICE_INTEGRITY`) and answers with a seven-day pass, signed and kept nowhere. `POST /api/b` takes it in `Blessing-Pass`. A bad or expired pass is `401 pass`; no pass is still accepted unless `LINKS_REQUIRE_PROOF=1` (`403 proof`). Day counts with nothing about who: links with and without proof, proofs that verified and failed (by reason). `GET /api/status` (Bearer `CRON_SECRET`) shows today and yesterday. Warnings by Resend at 50% and 90% of the day's links or bytes, once each a day, sent after the answer (Next's `after()`). The full contract is in `website/PROTOCOL.md` §4, "Proof of the app".
    - **The app:** `lib/share/proof.dart` and the pass handling in `lib/share/link_service.dart`; native `ios/Runner/Proof.swift` (DCAppAttestService, pass in the Keychain on this device only) and `android/…/ProofChannel.kt` (Play Integrity standard request, pass in private preferences, which are never backed up). Entitlement `com.apple.developer.devicecheck.appattest-environment` = production. Gradle dependency `com.google.android.play:integrity:1.4.0`.
  - **The database:** one new table, `link_counts (day, what, n)`, made by the service with `CREATE TABLE IF NOT EXISTS` on first use, like the other two. Nothing existing changes. Swept with the day totals after three days.
  - **Claude's choices (open to change):**
    - The pass id comes from what was proven (the one-time App Attest key, or the challenge a Play token was bound to), not fresh randomness, so a replayed proof gives the same pass id and not another allowance. It is still kept nowhere.
    - A pass is limited per pass id (10 in 10 minutes, 40 a day) **as well as** the network's own limits, not instead of them.
    - The Android Cloud project number comes from the service with the challenge (`PLAY_INTEGRITY_PROJECT_NUMBER`), so setting Play Integrity up needs no new app build.
    - The pass is kept natively (Keychain / private preferences), so it outlives a launch and a phone attests about once a week, not at every launch.
    - The app gives proof at most 6 seconds, then makes the link without a pass. A pass with under an hour left is renewed before use.
    - The proof service runs only for the real https address; a debug build pointed at the website on this Mac sends no proof.
    - The status endpoint also shows which proof settings are on, and the count of each failure reason, so a failed proof on a real phone says why.
  - **Proven:** website tests 76 of 76 (18 new: challenge and pass signing and expiry; App Attest against a test attestation made with openssl from a test root, every check refusing its case; Play verdict checks; the Google decoder's sign-in and call against a fake; the require-proof switch; the per-pass limit; the counts; each warning threshold once, a failing warning breaking nothing; the status answer; rate limits). Dart: `test/link_proof_test.dart` (11: pass got, kept across a new service object, renewed when near expiry, renewed once on a refusal, sharing with no proof, a slow proof not holding sharing up, require-proof refusal, the Android project handed through), the whole `flutter test` with only another builder's mid-edit file failing to load. `flutter analyze` clean in these files. iOS simulator build and Android release APK both build.
  - **Not proven:** a real App Attest on a phone (the simulator has none): the coordinator proves it from a TestFlight build with `GET /api/status` (`proof:ios:ok` and `links:proven` should rise). Play Integrity on any device (it answers only for an app installed from Play). Apple's real root against a real attestation (only a test root was used). The new table and counts on the real Neon database (not run against it). A Resend email actually sent.
  - **The owner must set up:**
    - Vercel: `LINKS_PASS_SECRET` (a random string of 32 or more characters; changing it makes every pass be proven again); `RESEND_API_KEY`, `ALERT_TO`, `ALERT_FROM` (a sender on a domain verified in Resend) for warnings. Later, `LINKS_REQUIRE_PROOF=1` once both apps with proof are in the stores. `APP_ATTEST_ALLOW_DEVELOPMENT=1` only to try an Xcode-installed build.
    - Apple: switch on **App Attest** for the App ID `dev.summitstudio.uponThyHead` (Certificates, Identifiers & Profiles → Identifiers). `tool/testflight.sh` exports with `-allowProvisioningUpdates`, which makes a new App Store profile carrying it.
    - Google, for Android: link a Google Cloud project to the app in Play Console (App integrity → Play Integrity API), enable the Play Integrity API in that project, make a service account with a JSON key, then set `PLAY_INTEGRITY_PROJECT_NUMBER` and `PLAY_INTEGRITY_SERVICE_ACCOUNT` (the JSON, as is or base64) in Vercel.

- **The iPad pass (from the coordinator's brief: make the app right on iPad, without changing the iPhone).**
  - **Faults found** (11-inch simulator, portrait; `design/sim/ipad/before/`): every page and form spanned the full width, so lines ran 700–1000 pt (Add a family member, Manage family, Settings, Your links, the reading page, review, after Amen). Pills stretched to the width ("Review now" about 900 pt). Home's caption and its Read button were about 800 pt apart, and the ruler spanned the screen. The list hugged the left edge. Every sheet and confirmation was a full-width slab at the bottom. The system share sheet floated at the bottom middle with no arrow, pointing at nothing. The app said "this phone" or "this iPhone" on an iPad ("Same as this iPhone", "Your words stay on this iPhone", the recording "kept on this phone", and the iOS microphone and speech questions). Touch ID was already named correctly on a Touch ID iPad.
  - **Changes:**
    - `lib/widgets/measure.dart` holds the widths and a `Measure` wrapper. Each margin is `max(phone margin, (width − measure) / 2)`, so a phone's margins are exactly what they were.
    - The reading page and review are centred columns of 620 pt; the Settings, family and over-sky pages, 600 pt. Home's foot (caption, ruler, New blessing) is a centred 600-pt column, and the list is centred at 620 pt. After Amen keeps to the reading column.
    - Pills stop at 420 pt. Sheets and confirmations are centred 560-pt cards, floating above the bottom edge, once the screen is 700 pt wide; narrower (every phone, a Split View third) they are as before.
    - The system share sheet (text, PDF, file, link) is a popover anchored to the Share button that opened it (`share.dart` sends its rect; `Share.swift` puts an anchor view there, which stays with the button across a turn). Without a rect it falls back to the old place.
    - On an iPad, whole sentences name the iPad instead of the phone, in English and Spanish (`lib/strings_ipad.dart`; `Strings.iPad` is set at launch). `Info.plist` and both `InfoPlist.strings` files have `~ipad` microphone and speech questions.
    - The reading page's Share and Edit pair shrinks rather than overflowing in a 320-pt window at the largest text.
    - The review page's side margins: two exact edits in `review_screen.dart` (the other builder's file), nothing else touched there.
  - **Claude's choices (open to change):**
    - The measures: reading 620, forms 600, foot 600, cards 560 (from a 700-pt screen), pills 420.
    - Home's foot and the list are centred columns, not split to the sides.
    - The share popover points at the Share button and follows it on a turn.
    - "Opens in Upon Thy Head on another iPhone or iPad" for a file.
    - An iPad is told by its screen (iOS, shortest side at least 600 pt), so the iPad wording is never shown on an iPhone.
    - On iPad, VoiceOver's outline of a pill is the column's width, not the pill's (the cap sits inside the button's semantics so tests and VoiceOver still find the button).
    - The three named simulators did not exist on this Mac, so three temporary ones were made ("… ipad-pass") and deleted at the end.
  - **Proven on the simulator** (`app/tool/ipad_acceptance.sh`, iPad Air 11-inch (M3), iOS 26; screenshots in `design/sim/ipad/`): in English, portrait then landscape with real rotations:
    - first run (welcome, permissions naming Touch ID, practice);
    - home, the capsule menu, the list; adding Emma and her sky; the recording start, recording, the discard question, after Amen;
    - review with the keyboard up (the field typed in stays visible in both orientations);
    - typed words surviving two turns mid-review, in both orientations;
    - the finish question, the reading page, Edit, the delete question;
    - share as text and as PDF, through the real system sheet, anchored with its arrow on Share;
    - Settings, Your links, Manage family, change person, the remove question;
    - lock and unlock with Touch ID;
    - a turn on the sky keeping the same blessing in focus.
  - **Proven by host tests only** (`test/ipad_layout_test.dart`, `test/strings_ipad_test.dart`):
    - reading, review, Settings, a confirmation, the share sheet, the receiving sheet and Manage family at 11- and 13-inch portrait and landscape, and 320- and 375-pt windows: no overflow, no line over 680 pt, nothing off-screen;
    - all of the above in Spanish, and at the largest text (3.1×);
    - a confirmation is a centred card;
    - no iPad sentence names a phone, in either language;
    - the iPhone 17 Pro draws reading, review, Settings, the confirmation, both sheets and Manage family pixel for pixel as before the pass (goldens in `test/goldens/iphone/`, made from the code before it).
  - **Not proven:**
    - the 13-inch on the simulator (stopped by the owner);
    - Spanish and the largest text on the simulator (the run was stopped);
    - a real Split View window (simctl cannot make one; host tests only);
    - the iOS permission questions in their iPad wording, seen on screen;
    - hardware Escape and Return;
    - the file and link share popovers (same code path as text and PDF);
    - home on the iPhone pixel for pixel (it is not in the golden set; its foot's margin is `max(0, …)`, unchanged on a phone);
    - landscape "before" screenshots (my changes were already in the shared checkout).
  - **Left:**
    - At the largest text, narrower than 400 pt, review's listen row (`review_screen.dart:1117`) overflows by up to 236 pt. That includes a 375-pt iPhone, so it predates this pass; skipped in the test, left for the other builder.
    - Across two turns with the keyboard up, review's scroll moved about 23 pt (87 → 64 portrait, 510 → 487 landscape); the words and the field stayed.
  - **Questions for the owner:**
    - Are the measures right (620 reading, 600 forms, 560 cards, 420 pills), or should the iPad use more of its width?
    - Should home's foot stay one centred column on a wide landscape iPad, or spread out?
    - Should the review page keep its exact scroll position across a turn with the keyboard up, or is keeping the field in view enough?
    - Who fixes the review listen row at the largest text?

- **Enter a past blessing: type or paste a written blessing, placed on the ring by its date (built from Noah's brief; design/entry-and-rings Part A).**
  - **What was built:** a quiet "Enter a past blessing" line at the foot of the recording start (also when the microphone was refused; on a family member's sky it enters for them; not offered while locked or in the practice). It opens the review page as the entry page: "Given · When was it given?" first, empty words with "Type the words here, or paste them in one go." and a Paste chip, no listen bar, no polish. The date sheet (drawn by the app, the same on iPhone and Android) offers Full date / Month and year / Year only with wheels to match, no date after today, and a line saying where the light sits (noon of the day, the 15th, July 2). Done stays dim, and says why to a screen reader, until there is a year and some words. Saving goes home with the sky on the new light; the ring's start moves back. The reading page says "Entered from a written copy, not recorded." with a page icon ("Anotada de una copia escrita, no grabada."). Edit changes the date. Dates read by what is known everywhere: caption, list, count line ("since 1998"), ruler and its screen-reader value, reading page, shared text, PDF and its file name, the blessing file, the website page.
  - **The data:** the store migrates from version 8 to 9: `date_precision` ('day', 'month', 'year', 'unset'; existing rows 'day') and `entered` (0/1; existing rows 0). The blessing file and the link's record carry `precision` and `entered` and are written as record version 2 only when one of them says something; a recorded blessing on a known day is still version 1, byte for byte as before. Every version 1 file and link reads as a full date, as spoken. **An older app** given a version 2 file or link says "made with a newer version, update the app" (its existing refusal) rather than showing a wrong date. The website reads 1 and 2. `docs/blessing-file.md` and `website/PROTOCOL.md` say so; the protocol vectors were regenerated (the "newer" refusal is now record version 3).
  - **Claude's choices:**
    - Nothing typed is lost because the entry is a draft row in the store from the moment it opens, saved by the review page's own 400 ms autosave (and on going to the background). No separate draft file.
    - Before it has a date an entry has no light and is on no ring; it counts in the "to review" badge and reopens from it. An entry left with nothing in it is deleted on Back and at launch.
    - Entered words are kept exactly; each line break starts a paragraph on the reading page, the shared text and PDF, and the website (a recording still splits only at blank lines).
    - In the list a month-only row shows "Aug" with the year under it; a year-only row shows "1998" alone.
    - The date sheet opens on today, Full date; the wheels run month, day, year in English and día, mes, año in Spanish.
    - Done on a new entry goes home to its light; Done after Edit goes back to the reading page.
    - While the date sheet is up, the page behind it is hidden from screen readers, so there is only one Done to land on.
    - Reduce Motion: the light simply appears in place (the sky engine's existing jump); there is no separate cross-fade yet.
  - **Proven on the simulator** (`app/tool/entry_acceptance.sh`, a new iPhone 17 Pro (clean), the old one had been deleted; screenshots in `design/sim/entry/`): a multi-paragraph blessing put on the simulator's clipboard with `simctl pbcopy`, Paste, iOS's own "would like to paste" question answered Allow Paste, the words in exactly with their paragraphs; a line typed after it, no date, the app killed on that page: after relaunch all 377 characters were back and it waited in "to review". Then Given, Year only, the wheel turned to 1998, Done: saved as year only on July 2, 1998, five paragraphs; back home the count line read "Six blessings since 1998" and the caption "1998". The walk then stopped on a fault in the test itself (it read the ruler's value from the wrong semantics node, empty before the save too), so **the ruler, the reading page, the share text and PDF, and the link's browser page were not reached on the simulator.** Per Noah's cut the script was not chased further.
  - **Proven only by tests:** the upgrade (migration 8→9 and an old file and link read as full dates, as spoken: `test/entry_test.dart`, `test/blessing_file_test.dart`; the store from 51932fd was also upgraded on the simulator in the first phase, with every blessing still a full date and "as spoken"); formatting in both languages, ordering, where the light sits, the file round trip, the share text, PDF date and file name (`test/entry_test.dart`); the entry page and date sheet, in English and Spanish and at the largest text (`test/entry_widgets_test.dart`); every new control pressable by VoiceOver and TalkBack (`test/screen_reader_test.dart`); an entry on a family member's sky on her ring only (`test/entry_test.dart`); the website page showing "1998" and the entered line (`website/tests/format.test.mjs`).
  - **Not proven:** on a device, the ruler reaching 1998, the reading page's "1998" and entered line, the share text, PDF and link page (all covered by unit and website tests only); the month-and-year and full-date entries on home, list and reading page on a device; Edit changing the date on a device; the main path in Spanish and at the largest text on a device; Android (no emulator pass); Reduce Motion.
  - **Questions for Noah:**
    1. iOS asks "“Upon Thy Head” would like to paste from …" every time the Paste chip is pressed with words copied in another app. Fine, or should the chip be the system's own Paste button (no question asked; iOS 16 and later)?
    2. "Fecha" for "Given" and "Anotar" for "Enter" in Spanish (starred in `docs/spanish-strings.md`).
    3. Should an entry ever ask for a place? It uses the phone's kept place, as the brief said.
- **How the app is built from here: rapid development, one final evaluation (Noah, evening: "your automated test pipelines are long an onerous. please consider rapid development. and then an eval that is final before we push to app store to be released").**
  - **During development:** a feature is built with the unit tests its logic needs, a clean analyzer and one quick look that it works on the simulator, then goes to TestFlight for Noah to try. No acceptance script per feature, and no replays in Spanish, at the largest text, on other device sizes, on Android or as an upgrade install.
  - **Before a build is submitted to the App Store or Play:** the full gate runs once, as the final evaluation: every acceptance script in `app/tool/`, both languages, the largest text, iPhone, iPad and Android, and the checks only a real phone can make.
  - **What this means for entries below and above:** "Not proven" lists will be longer from now on. They are the final evaluation's to-do list, not faults.

- **The link service gets proof that a request comes from the real app, and warnings (Noah, evening: "let's add the attester for ios and android and add warning limits, and call it done").**
  - **Why:** the app has no account, so the service cannot tell the app from a script: anyone can make links. Nobody's blessing can be read (only locked copies are held), and the daily allowance caps the cost, but a script could use the allowance up and switch link sharing off for real people for the rest of a day. Noah's line: only his app should reach his server.
  - **What is to be built:** Apple's App Attest on iPhone and iPad and Google's Play Integrity on Android, checked by the service before it makes a link. Opening a link needs no proof. Plus a warning to Noah when the day's allowance is being used up.
  - **The order (so Android keeps working):** build both proofs with the service accepting proof but not demanding it; ship both apps; only then have the service refuse a request with no proof.
  - **Claude's choices, open to change:** the service should keep nothing about a device, as now, so it checks the proof and hands back a short-lived pass rather than storing a key for each install. Warnings go by email through Resend (what Noah's other projects use), once he has said which address.
  - **Known limits:** App Attest does not run on the simulator, so Noah's phone is the test. Play Integrity only answers for an app installed from Play, so Android's proof cannot be proven until the app is on Play's internal testing track.
  - **Not started yet:** it waits for one of the two builders now running (entering a past blessing, the iPad pass) to finish.

- **Family members: parents keep blessings for their children (built from Noah's brief; design B1, one ring per person).**
  - **What was built:** a glass capsule at the top left of home ("For me ⌄", "For Emma ⌄"), drawn by the app the same on iPhone and Android, opens a pull-down from its leading edge: For me and each family member with their count line and a tick on the one showing, then "Add a family member", then "Manage family". Each person has their own sky: ring, count line, ruler, dates, reading pages, list, drafts and the to-review badge. New blessing on a person's sky records for them, and the recording and review screens say whose it is. Review has a row of names (For me · Emma · James · Passing it along), and a finished blessing moves to someone else through Edit and the same row. Manage family lists each person with their count; opening one changes the name or birth date or removes them. Removing someone with blessings says how many leave the phone with them, on the sheet the app already uses for deleting a blessing. The welcome has one new line: "Keep blessings for yourself, and for your children." ("Guarda bendiciones para ti y para tus hijos.")
  - **The data:** a person is a random 128-bit id, a name and an optional birth date (stored as the calendar day). Each blessing records the person's id ('' for me), and a passed-along blessing never has one. Existing blessings stay For me. The blessing file format and the link protocol are unchanged: a blessing sent or received carries no person, and a received one is For me. The store migrates from version 7 to 8 (a `people` table and a `person_id` column).
  - **Claude's choices:**
    - Locked, the head is the plain "For me · Locked" with no capsule, so nothing looks tappable. A locked recording is For me.
    - A recording cut short comes back to the person it was started for, or to For me if they have since been removed.
    - Adding someone opens their empty ring at once.
    - Changing a name or birth date takes an explicit Save; Back leaves it unchanged.
    - "Manage family" appears only once someone has been added.
    - A birth date earlier than the first blessing moves the ring's start and the ruler back to it. The count line still says "since" the first blessing.
    - The menu's count lines say nothing of drafts waiting (review, same day): the badge on home does, and it made the For me row wrap. At large text the menu takes the full width between the margins, each line wraps to two lines at most, the tick sits beside the name's first line, and a menu taller than the screen scrolls with its bar showing.
    - An empty ring's line is drawn smaller at large text so it keeps to the lower fifth of the screen, between the count line and New blessing. The New blessing pill's words stop growing at 1.6× (as the capsule's), and the pill grows with them; before, its words overflowed it at the largest text.
    - On review, choosing a family member fills an empty "For" with their name; switching away clears it while it still holds only that name. A name typed (or heard in the recording) is never changed.
    - Removing someone first stops any live links of theirs, and is refused while offline (the same rule as deleting one blessing).
    - The capsule's text stops growing at 1.6× so it stays on one line; longer names are cut with an ellipsis.
    - The sky follows a blessing that is moved, so the person moving it sees where it went.
    - The page for adding someone says nothing about handing anything over.
  - **Left for the hand-over round:** giving a ring to another phone, merging two parents' copies of a ring (the ids are ready for it), and what a received ring looks like.
  - **Proven** (`app/tool/family_acceptance.sh`, simulator iPhone 17 Pro; screenshots in `design/sim/family/`, Spanish in `es/`, the largest text in `ax/`): an upgrade from the app at 58341dc keeps its six blessings For me; adding Emma with a birth date opens her empty ring; a real recording on her sky is hers, and its light is on her ring only; switching skies, adding James, and moving a blessing to James and back; locked after 65 s away on Emma's sky, no name, count or menu shows, and after Face ID the app is on her sky again; rename, a new birth date, and removal (the sheet names the count, Keep keeps, Remove removes only hers); the app reopens on the sky last showing; the welcome line on a first run; the main path in Spanish and at the largest text size. On the emulator (Pixel 10 Pro): the capsule, the menu, adding someone, an empty ring, a blessing moved to them, and their sky with its one light. Unit and widget tests: `test/people_test.dart`, `test/people_widgets_test.dart`.
  - **Not proven:** the hand-over (not built); a removal while live links of theirs are open (unit-tested only); Android in Spanish and at the largest text.
  - **Questions for Noah:**
    - The capsule's and the New blessing pill's text stop at 1.6× the normal size. Fine, or should it grow with the rest?
- **Spotlight and launcher shortcuts (built from Noah's ask: someone who types "blessing" into Spotlight is offered the app and lands somewhere useful).**
  - **iPhone:** two App Shortcuts (`app/ios/Runner/Shortcuts.swift`), listed under the app in Spotlight, Siri and the Shortcuts app from install with nothing to set up: "Record a blessing" (the recording start, the screen New blessing opens; the microphone waits for Begin) and "Open my blessings" (home, the night sky). Titles and phrases in English and Spanish ("Grabar una bendición", "Abrir mis bendiciones"), in `en.lproj`/`es.lproj` `AppShortcuts.strings` and `Localizable.strings`. Plus two Core Spotlight entries, written at each launch (see the follow-up below): "Record a blessing" (the recording start) and "My blessings" (home), each with one line and fixed keywords in the phone's language.
  - **Android:** the same two as static launcher shortcuts (`res/xml/shortcuts.xml`, a long press on the icon), English and Spanish labels.
  - **How it reaches the app:** the way a blessing link does. The native side queues `{shortcut: "record" | "home"}` in the share channel's inbox (`BlessingInbox` in `Share.swift`; `ShareChannel.shortcut` on Android) until Dart asks with `receiving`, or sends it with `incoming` if the app is running. `home_screen.dart` goes there only when it may: unlocked, not asking to unlock, back in front, no first run and no sheet in the way. A recording under way, the screen after Amen, the review page and the changes screen are never left: the app just comes to the front where it was. A fresh install opens on the first run, whatever shortcut opened it.
  - **Privacy rule (not negotiable):** nothing of any blessing is given to Spotlight, Siri, the Shortcuts app or the launcher: no names, dates, titles, words, counts or places. Only the fixed strings above. No `NSUserActivity` is donated for a blessing, and no blessing is indexed.
  - **The lock:** a shortcut never gets round it. Locked, the app asks exactly as from its icon, and the destination is reached only after a successful unlock; a refused face leaves it locked with nothing shown.
  - **Proven** (simulator iPhone 17 Pro, emulator Pixel 10 Pro): real Spotlight on the simulator lists both actions under "Upon Thy Head" for "blessing", and tapping them goes where they should (`app/tool/shortcut_acceptance.sh`, screenshots in `design/sim/shortcuts/`): cold and locked to "Record a blessing" asks for Face ID, stays locked on a refused face, and opens the recording start after a match; cold and locked to "Open my blessings" opens home after a match; warm from a reading page and from Settings to the recording start; warm from the recording start to home. The built `Metadata.appintents` lists both actions with English and Spanish phrases. On Android both shortcuts are registered and each lands on its screen, cold and warm.
  - **Not proven:** Siri by voice; the Core Spotlight entry's own row (Spotlight shows the app itself for "blessing"; whether the entry's keywords bring it up for "patriarchal blessing" was not seen); the Android shortcuts started from the launcher's own long-press menu (they were started with the same intent and flags the launcher uses); the Android lock with a shortcut. After a fresh install and one open, Spotlight listed the actions after 22 to 92 s (four runs).
  - **Follow-up, same day: Spotlight entries that answer plain words.** On Noah's iPhone (TestFlight build 2) "blessing" and "bless" seemed to show nothing of the app. Tested on the simulator (iPhone 17 Pro, iOS 26): the old entry ("Upon Thy Head", content type `.application`) was indexed without error, but Spotlight matched it only on its title. "Upon Thy" found it; "priesthood", "patriarchal" and a phrase from its description ("keep its words") found nothing, and "bless" showed nothing of the app. **Changed** (`Shortcuts.swift`, `Share.swift`, `Localizable.strings`): the one entry is replaced by two, with content type `.text` and stable ids `dev.summitstudio.uponThyHead.record` / `.home`. "Record a blessing" / "Grabar una bendición" opens the recording start and "My blessings" / "Mis bendiciones" opens home. Each has a one-line description and keywords in the phone's language. The old id is deleted from the index first (proven on an upgrade install: its row was gone). A tap goes through `BlessingInbox.receiveShortcut`, so the lock and the never-leave-work rules are those of the App Shortcuts. The indexing result is logged (`spotlight: indexed 2 entries`). Still fixed strings only.
    - **Changed in review (Claude, same day, open to change):** the second entry's title is "My priesthood blessings" / "Mis bendiciones del sacerdocio", not "My blessings", so that "priesthood" is a title word and can be matched. Not retested on the simulator after the rename; Noah's phone is the test (build 3).
    - **Proven after the family build (Claude, same day, build 4, `app/tool/shortcut_acceptance.sh`, all cases passed):** for "blessing" the simulator's Spotlight now lists the two entries first, above the dictionary and web results: "Record a blessing" and "My priesthood blessings" (so the rename works). They take the place of the App Shortcuts' own rows; "Open my blessings" is no longer listed for that word. Tapped from Spotlight: cold and locked, "Record a blessing" asks for the face, and after a refused face the app stays locked and shows the recording start with nothing of any blessing (Noah's ruling); cold and locked, "My priesthood blessings" reaches home only after a match; warm from a reading page, from the recording start and from Settings each land where they should. Indexing took 83 s and 241 s on two fresh installs. The script and its tapping tool were updated for the new rows (a Core Spotlight row's label is its title, a comma and its description).
    - **The broad gate on build 4 (same day):** analyze clean, 386 unit and widget tests, the integration suite, lock, recovery, incoming files and incoming links all pass. Recovery first failed its last case because the family script's Spanish pass had left Spanish as the app's remembered recording language on the simulator (which has no Spanish speech engine); `recovery_acceptance.sh` now starts from an empty app.
    - **Proven** (one clean run on a fresh boot and fresh install, opened once; screenshots in `design/sim/shortcuts/spotlight-entries/`): "bless" lists both entries 121 s after the first open (28 s on an upgrade install). "blessing" lists both. From cold and locked, tapping "Record a blessing" asked for Face ID, then opened the recording start after a match. Warm, tapping "My blessings" from the recording start opened home.
    - **Spotlight does not match keywords.** "priesthood" and "patriarchal" bring up no entry of the app. Tried: `keywords`, the same words as `textContent`, and `alternateNames` ("Priesthood blessing", which Spotlight then printed in the row but still did not match). Only words in a title, or their prefixes, work. To answer "priesthood", a title would have to say it (for example "Record a priesthood blessing"): Noah's call.
    - **Ranking:** for "bless" and "blessing" the app's section comes after web suggestions, websites and images, below the fold: you have to scroll to see it. On the phone that probably reads as "not shown at all". Apple does not let an app raise its rank. Not proven: whether Spotlight raises it after the entries are used, and whether the phone behaves as the simulator does. That needs the next TestFlight build on Noah's iPhone.
    - **Siri:** an App Shortcut phrase must contain the app's name (`\(.applicationName)`). Xcode refuses a phrase without it, Xcode 26 / iOS 26 included (Apple DTS, developer.apple.com/forums/thread/799864). So "Hey Siri, record a blessing" cannot reach the app, on iOS 17 or now. That phrase made Siri create a note. Alternative names (`INAlternativeAppNames`, or names given to the App Store) may stand in for the name, but the phrase still has to say one of them (WWDC22 "Design App Shortcuts"; an Apple engineer on the forums). Not changed: there is no documented gain, and a short alternative name such as "Blessings" is Noah's call.
  - **The lock and "Record a blessing" (Noah, 2026-11-18):** the shortcut goes straight to the recording start while the app is locked, exactly as the locked sky's own New blessing does: only the new recording's light is in the sky, nothing of any blessing or family member is shown, and the recording is For me until the person unlocks and says otherwise. "Open my blessings" still waits for the unlock, and a recording under way, the screen after Amen, review and changes are still never left. This replaces the rule above for "Record a blessing" (`app/lib/home/locked.dart`, `test/locked_shortcut_test.dart`). Claude's choice: it still waits while the phone is asking for Face ID (the app asks on its own as the locked sky appears), so nothing opens behind the system's sheet; a match goes to the recording start of the sky showing, and a refused face to the locked one. Case 1 of `app/tool/shortcut_acceptance.sh` still expects the old rule (no recording screen after a refused face) and has not been changed or rerun.
  - **Siri's name for the app (Noah, 2026-11-18):** asked whether the app should have a short spoken name for Siri, he said "skip". The app keeps one name, so every Siri phrase has "Upon Thy Head" in it.

- **Screen readers could not press the app's own buttons (fixed 2026-11-18).**
  - **The fault:** most of the app's own controls were labelled for VoiceOver inside `Semantics(excludeSemantics: true)`, which also hid the gesture's tap. They were announced but had no tap action, so a TalkBack double-tap did nothing (Flutter sends a click only to a node with a tap action). Whether iOS's fallback touch at the element's centre rescued some of them under VoiceOver was not checked. Broken: PillBtn, TextBtn, LightTextBtn, New blessing, Unlock, the drafts badge, the list's rows, Begin, the opening and the first run's Allow / Settings pills, OpenRow (Settings and Your links rows), the Settings switch, the Settings words ("Use my location"), both language pull-downs on Android, the reading page's quiet buttons (Edit, Delete), review's quiet actions, polished row, tag chips (remove and suggested) and For me / Passing it along, the changes page's Restore all, the share sheet's Send, Text, PDF, Copy link and Your links, the family page's buttons and its Born row. Already fine: IconBtn (every chevron, Back, Share, Settings, play / back ten seconds), the capsule and its menu rows, the "Whose blessing" chips, and the changes page's marked words.
  - **The fix:** each such `Semantics` now carries the same `onTap` as its gesture; nothing changes for touch. A PillBtn with no action is said to be unavailable. The months ruler is a slider ("Blessings by date"; its value the date and title in focus; a swipe up or down turns to the next or previous blessing). The listen bar's line is a slider too ("Playback position", ten seconds a step). New strings in English and Spanish: those two names and the ring's two TalkBack hints.
  - **The hold rings (Claude's choice):** a screen reader cannot hold. A double-tap on Amen finishes, as the hold does. A double-tap on Discard (the first ten seconds) does not discard: it opens the same "Discard this recording?" question as the Discard word at the top right. TalkBack's double-tap-and-hold (the long-press action) is the hold itself, and VoiceOver's own pass-through hold (double-tap and keep the finger down) still reaches the ring as a touch. The labels are unchanged ("Amen. Hold to finish"), because the acceptance scripts find the ring by them.
  - **Left as they are:** the sky itself has no screen-reader node. Its lights are reached through the caption, Read, Earlier / Later and the ruler. The dimmed area behind a sheet (a tap outside closes it) is not a button; the sheet's own buttons close it.
  - **Tests:** `app/test/screen_reader_test.dart` (helpers in `app/test/support/semantics.dart`) presses every control above through the semantics tree, in English and Spanish; all 24 fail on the code before this change and pass after. `app/integration_test/screen_reader_test.dart` (now in `tool/integration_tests.sh`) walks New blessing, Begin, the ring, Keep listening, Amen and Save for later in the real app on the simulator only by semantics actions, then locks the app and checks the whole semantics tree (home and the locked recording screen) against every sample blessing's title, giver, recipient, tags and first words, and a family member's name.
  - **Not proven:** VoiceOver itself was not run. XCUITest's `tap()` (as `apptap` uses it) sends a touch to the element's frame, not an accessibility activation, so the simulator cannot prove the real screen-reader path; the semantics actions above are what Flutter's iOS and Android bridges send, and the owner's phone is the test.

### 2026-11-16

- **Link sharing (Noah, morning):** "yes, anyone holding the link can read the blessing." The link is to be built as the brief describes. Claude's reading: the brief's "stays between the two devices" may therefore be reworded to say plainly that whoever holds the link can read it.
- **The app icon (Noah, morning):** "let's use codex to create designs, NOT SVG. let's start with images and work our way simpler, 2d, flat. black and white. We'll add color later today." Codex makes the concepts as generated images, each taken in steps from a rich picture to a flat two-dimensional mark, black and white first. Rounds are kept in `design/icon/`.
- **First commit (Noah, morning):** everything is committed to `master` (2343944). Simulator screenshots and films in `design/sim/` (about 850 MB) are left out of git by Claude's choice, because the test scripts write them again; they stay on disk.
- **Icon directions (Noah, after round 1):** "i like the crown of lights middle one (simpler) most. but i also like the hands laying on. let's iterate in those directions". So: the crown of lights at its middle level of simplicity (`design/icon/round-1/6-crown-B.png`), and hands laid on a head. Round 2 (flat marks of the ring, hands and an arc over a head) was started by Claude before this and read as eyes and signal symbols; round 3 follows his two directions.
- **Icon, after round 3 (Noah):** "k7 is best" for the crown of lights (`design/icon/round-3/K7.png`: the sphere large and low, a thin arch with three lights that fades into the dark at its ends). For the hands: no gradients, flat, no 3D, just 2D; he was emphatic. The round 3 hands were soft three-dimensional renders and are rejected as a look. Round 4 was cancelled unfinished; round 5 follows this.
- **The icon's design (Noah, after round 5):** "let's go with G4." `design/icon/round-5/G4.png`: the softly lit sphere with the arch of three lights above it, at the soft level, filling the square a little more than K7. The hands are set aside. Colour comes next, in the Lamplight palette (round 6).
- **The icon is chosen (Noah, after rounds 6 and 7):** "we do need the icons to be bigger", then "M5 is it". `design/icon/round-7/M5.png`: G4 in the Lamplight colours, filling more of the square, lights and arch twice as heavy, the middle light the largest. The master is `design/icon/final/icon-1024.png` (the same image with its ground set to the app's #0B0907; the image tool had drifted to about #080604). It is installed in `app/ios/Runner/Assets.xcassets/AppIcon.appiconset` in every size. Not done yet: the dark and tinted variants newer iOS versions can use, and a favicon for the website.
- **Onboarding (Noah, same message):** "When the app first loads, the flow needs to be: 1. An opening screen 2. A welcome 3. Permissions 4. Getting them in. That's the flow we need to get worked out." Not designed yet; today the app opens straight onto the sky and asks for permissions at the first recording. Claude's first draft is in `design/onboarding/`.
- **The domain (Noah, later that morning):** "let's purchase the domain via cloudflare." `uponthyhead.app` was registered at Cloudflare on 2026-11-16 for one year ($8.20; renewal $14.20), with contact privacy on and auto-renew on, matching his other domains there (auto-renew is Claude's choice; say if it should be off). No app by this name is on the US App Store. The closest other app found is "LDS BlessingKeeper" ($9.99, July 2026, no ratings): it stores blessings typed, recorded or uploaded; nothing found records and writes the words on the phone.
- **The website (Noah, same message):** one landing page only, "simple, clean, elegant", design-led, with placeholders for pictures of the app, built with Next.js for Vercel. It is being built by a separate Fable thread in `website/`.
- **Phone:** the app was installed on the iPhone Air on 2026-11-16 by `tool/phone.sh`; Xcode added the phone to the signing profile, so the sign-in works, on iOS 27.3 with Xcode 26.2.
- **Rulings from Noah's numbered answers (2026-11-16, about noon).** He answered Claude's list of 25 questions; his numbers ran one behind the list after the first, so each is matched here to the question it answers.
  - **Onboarding, step 4:** "I would like to try the rehearsal and see how that goes. I'll probably give you feedback afterwards." Build the optional practice recording.
  - **Onboarding, permissions:** asked at first run, but not the moment the app opens: "we shouldn't immediately push it as soon as the app opens. We need to say, 'Hey, there are a couple of things we need,' and explain why we need each of them in quick succession. Should be simple and elegant."
  - **A shared blessing on first launch:** "Read first, I guess." Face ID is asked only when it is kept. "Not now" keeps nothing and the file can be opened again.
  - **The opening screen:** first launch only. Only the ring, no light ("I'll give feedback as we see it").
  - **The welcome's last line** ("Free. No account. No ads."): stays ("I guess that works").
  - **Someone who gives blessings:** "If the person is giving blessings, they shouldn't be able to have them. They would only have them if they were recording themselves and then handing it to the person who is receiving the blessing." Claude's reading: a blessing recorded for someone else is held only so that it can be handed to that person; it is not the recorder's to keep, has no light in their sky, and there is no "giver's sky". Not yet confirmed: whether it is removed from the recorder's phone once handed over.
  - **Tinted icon variant:** yes. **Auto-renew on the domain:** stays on.
  - **Commits:** "I don't care when you commit. You get to decide that." Claude may commit to `master` at sensible points without asking each time. (Pushing is still only on his word.)
  - **`design/sim/` stays out of git.**
  - **"Ajustes" or "Configuración":** Claude's pick, which is "Configuración".
  - **iPad:** "iPad and iPhone." The app is for both. Nothing has been checked on an iPad yet.
  - **The blessing file carries the place:** "both parties were part of it. Location can be shared, and that's fine." (This reverses the first build of the file, which left the place out.) A received blessing is marked as the receiver's own.
  - **A phone with no passcode:** what Settings says is enough. **After moving house:** "Use my location" in Settings is enough. **A recording killed in its first two seconds:** silence is right.
  - **Polish:** "ah" as a filler and Spanish "que que" left alone are both fine. **An unnamed blessing** shows as "Blessing" or "Bendición" by the phone's language.
  - **Put off, to be asked again:** finishing the phone check ("Please check up on me about that later"); skipping the speech permission on the new engine and offering the model on those phones (after the phone check); who the native Spanish speaker is ("Ask me later"); the PDF's details ("I'll review that later").
- **Permissions screen, icons (Noah, 2026-11-16, early afternoon):** "For the permissions, use some icons to the left of the titles of each permission for better hierarchy and scanability." Each of the four rows on "A few things first" gets a small line icon at its left, in the app's own icon style.
- **A blessing recorded for someone else, after it is handed over (Noah, 2026-11-16, about 1:30 pm):** "They get the option: they can have it stay on their phone or delete it." So once a blessing marked "Passing it along" has been shared, the app asks whether to keep it on this phone or delete it. It never has a light in the recorder's sky. This unblocks "Passing it along" and the list of everything recorded.
- **Launching the website (Noah, same message):** "You're welcome to launch it when you're done developing. Whether that's today or tomorrow doesn't matter. No one will visit it unless we start driving traffic to it." Claude may deploy the site to Vercel and point `uponthyhead.app` at it once it is finished, without asking again.
- **Android now (Noah, 2026-11-16, about 2 pm):** asked whether Android is still "later", he answered "the answer is no: we are doing Android now." The Android app is in scope now, alongside iPhone and iPad. A research task writes `docs/android-plan.md` first (what each native piece needs on Android, above all on-device speech); building follows once the onboarding task is out of the app. This Mac has the Android SDK and three emulators; no Android phone is connected.
- **How a blessing is handed over (Noah, same conversation):** his plan stands: "our own file format and try to use Bluetooth". The `.blessing` file through the system share sheet is that plan: AirDrop between iPhones, Quick Share between Android phones, and the AirDrop and Quick Share bridge (some Android phones only, as of 2026) or an attachment between the two. Building our own Bluetooth handoff inside the app is parked until the bridge is seen to fall short. Whether the share sheet also offers "As a link" is still open: he had not understood the question.
- **The share sheet (Noah, 2026-11-16, mid-afternoon):** "We should use icons as much as we can and avoid using text" and "We should encourage using a blessing file rather than just using text, which I feel people are going to try to do as much as they can." The sheet is to be redrawn: icons carry the choices, the blessing itself is the first and plainest choice, text and PDF are quiet. A mock is being made in `design/share/`.
- **The link, reopened (same message):** he first said to leave "As a link" out for now, then asked what happens when a blessing file reaches someone without the app, and said: "I feel like the whole point of having the link was that it would use the app clip. ... Maybe we still do the link, but we just do it in a secure way. I'm not sure." Undecided. The fact: a blessing file is a dead end for someone without the app. The mock draws both ways (file only, and a short link whose server holds only a locked copy) so he can choose.
- **Android rulings (Noah, 2026-11-16, later afternoon):**
  - **No real Android phone for testing:** "we won't test Android. We will let our users test them. As unfortunate as that is, we will do our best beforehand." So everything is proven on the emulators as far as they go, and what they cannot prove (above all real speech, real calls, Quick Share and AirDrop between phones) is listed plainly as unproven at release.
  - **Google Play account:** Summit Studio LLC already has an organisation developer account; Starcard was released on it. No 12-tester closed test and no D-U-N-S wait apply. The runbook to copy is `starcard/docs/release/play-store.md`.
  - **Google's speech library sends Google usage statistics** (never audio or words): acceptable. "That's their device. They've already accepted or decided that themselves. That's not on us." It still has to be declared on the Play listing.
  - **A Spanish model download on Android:** "We'll figure that out later."
  - **Minimum Android 13.**
  - **Launch together (Noah, a few minutes later):** "I will relaunch Android alongside iPhone." Claude reads "relaunch" as "launch": iPhone and Android go out at the same time, so the iPhone release waits for Android to be ready.
- **Sharing and the promise (same message):** "the words do stay on your phone, and it's understandable that if you share them, they're no longer on your phone." The promise does not need rewording for sharing. And handing a blessing from one phone with the app to another by Bluetooth needs no internet; internet matters only for a link.
- **Sharing is by link, for everyone (Noah, 2026-11-16, about 3 pm):** "I wonder if we just use the link for everything, because sharing the file directly might cause problems if the receiving end doesn't have the file. That's completely mitigated by our app link, universal links, and all the other stuff that points it to our app." So the main way to send a blessing is a short link. The phone locks the blessing before it leaves; a server (the website) holds only the locked copy for a limited time; the key is in the part of the link after `#`. With the app, the link opens the app; without it, a web page shows the blessing. The share sheet is layout **S3** from `design/share/` (Noah: "I like S3"): a small card of the blessing, the gold "Send this blessing" button, and "Only the words" with small Text and PDF buttons. Claude's choices, open to change: a link works for 30 days and the sender can stop it sooner; the blessing file is offered only when there is no internet, and never otherwise (Noah, later: "only if no internet, then yes"). The contract between app and server is `website/PROTOCOL.md`. This replaces the earlier "whole blessing inside the link" design and the "no link" answer given earlier the same day.
- **The permissions screen, second round (Noah, 2026-11-16, mid-afternoon, on seeing it built):**
  - "The icons on the permission screen need to be moved down a little bit because they're too high. They need to be positioned lower and sit more squarely. Every single one of them is positioned too high."
  - "Rather than just having a Continue button, every single one should have an Allow button. The only one that is required, I believe, is Microphone. Speech Recognition is required as well, but we should have Allow buttons to the side of each permission. Clearly mark which ones are required, and they can't continue until after they're handled, but they can skip the others."
  - So: each row has its own Allow button at its right; Microphone and Speech recognition are marked required; Continue works only once both required rows have been answered; Location and Face ID may be skipped. Claude's readings, open to change: "handled" means answered, so a required permission that was refused still lets the person continue (the row then says it is off and offers Settings; the app can still receive and read blessings); skipping Location uses the Salt Lake Temple; skipping Face ID leaves the lock on by default, asked for at the first unlock.
  - Keep the real sky behind the opening. A first launch from a shared blessing getting the permissions screen next time is fine.
- **First look at the first run on the real iPhone (Noah, 2026-11-16, about 3:45 pm; build de30c74, profile mode):**
  - "when i open the app, i immediately get the Allow .. to find devices on local networks?" That question comes from Flutter's profile-mode tooling, not the app, and is absent from a release build. From now on builds put on his phone are release builds.
  - "There is a sharp transition from that to the 'Record a blessing as it is given' screen." The opening ran out underneath that system question. The opening must pause while the app is not active, and hand over softly to the welcome.
  - "When transition from that screen to the permissions screen, there needs to be an animation where the old fades/moves left, and the new does the opposite from the right." Forward steps in the first run slide and fade: old out to the left, new in from the right.
- **The empty sky's line (Noah, 2026-11-16, about 3:50 pm):** "New copy. When a blessing is recorded, 'a' light appears here." It was "its light". Spanish follows: "Cuando se grabe una bendición, una luz aparecerá aquí."
- **Swipe to go back (Noah, 2026-11-16, about 3:55 pm, from his iPhone):** "the settings screen should allow for swipe from left to right to dismiss and go back." Settings goes back with the edge swipe. Claude's extension, open to change: the same on every page with a back chevron (reading, review, pages under Settings); never on the recording screen, in the first run, or while a sheet is up.
- **After an evening with the app on his iPhone (Noah, 2026-11-16, about 10 pm; a build with the first run, the S3 share sheet and "Passing it along"):** "Tested out the app, everything is working great. There are a few UI refinements I'll go over tomorrow."
  - **Entering a past blessing:** "the big thing is allowing an entry from a previous blessing that has been transcribed and entered into here. That kind of entry as a method." A blessing can be added without recording it: its words typed or pasted, with the date it was given. To be built; a drawing is being made in `design/entry-and-rings/`.
  - **A ring kept for a child:** "we still need to go through the idea about parents holding onto 'a ring of blessings' and eventually passing them off to their children as they age up." Not decided. Three ways it could work are being drawn in the same folder for him to compare.
  - First real-phone result: the first run, recording, review, sharing and the new screens worked for him on the iPhone Air (iOS 27.3). He has not yet said how well speech was written down, or run the phone check.
- **Test phone:** the iPhone Air on iOS 27.3 is the one plugged in. Developer Mode was off on it at the first try.

### 2026-11-15

**Recording and transcription**
- Speech engine: use Apple's new on-device engine where the phone supports it. Where it does not, Apple's older recogniser comes first, with a downloadable speech model as an optional upgrade the person must agree to before anything is downloaded (Noah, evening of 2026-11-15). Which model is still to be measured on a phone; the research below suggests WhisperKit.
- Recording continues while the phone is locked. Keep it (Noah, evening of 2026-11-15).
- A recording cut short by the app being killed must be recovered into a blessing. Build it now, not later (Noah, evening of 2026-11-15).
- Testing on a real phone: Noah's own iPhone, from 2026-11-16.
- Minimum iOS version: 17 (Noah, night of 2026-11-15, on Claude's recommendation).
- Drafts waiting for review: show a badge on the home screen when there are any (Noah, night of 2026-11-15). Where it sits and what it opens is Claude's to design.
- Listening back on the review page keeps playing while the phone is locked (Noah, night of 2026-11-15).
- Tags are capitalised automatically (Noah, night of 2026-11-15).
- Chosen by Claude within Noah's rulings, open to change (2026-11-15): the drafts badge is a quiet gold pill under the count line on the home screen ("3 to review"), opening the oldest draft; when several recordings are recovered, "Review now" opens the oldest; words that could not be written are tried again quietly at launch and when the review page opens (Noah, night of 2026-11-15), because the screen already promises the recording "stays here until they can be"; no Now Playing information on the lock screen during playback; polish by rule is deliberately cautious (filler sounds, a short function word said twice; never "holy, holy, holy" or anything that could be meant); the legend on the changes screen shows only the sizes of change that occur.
- More of Claude's choices, open to change (2026-11-15, late): "ah" is not a filler (it can be meant); with no change kept the review row reads "Original words"; Spanish "que que" is left alone; the changes sheet shows only the words that changed.
- App lock, location and settings, as briefed by Claude (2026-11-15, late; none of this is Noah's ruling beyond "lock on by default" and "ask for location, else the Salt Lake Temple"): recording never waits for the lock, and "Review now" asks to unlock; the locked screen shows the sky with no lights, dates or count; it locks at launch and after 60 seconds away; the app switcher shows plain sky; location is asked once, at the first recording, approximate only, stored to one decimal of a degree, and reused for later blessings; a settings page behind a "more" icon holds App lock, Language for recording, Where blessings are given, and About.
- The language picked on the Begin screen is remembered, and is the same setting the Settings page shows (Claude, 2026-11-16; the lock task had made it last for one recording only, which would make a Spanish-speaking family on an English phone choose every time). Open to change.
- Spanish, settled by Claude after review (2026-11-16), open to change: midnight to 5:59 reads "de la madrugada" ("2:10 de la noche" is not how Spanish says it); language names stay in their own language ("English", "Español") in both interfaces, as iOS lists them. Still Noah's or a native speaker's to settle: "Ajustes" or "Configuración"; see `docs/spanish-strings.md`.
- Sharing as text and as a PDF, as briefed by Claude (2026-11-16; the product brief asks for both, the details are Claude's and open to change): only a finished blessing can be shared, never a draft; a share icon on the reading page opens the app's sheet with "As text" and "As a PDF" and the line "Once it leaves this phone, it is no longer private to it."; what is shared is what the reading page shows; the PDF is black on white in Newsreader with no logo or app name, and tags are not printed. Sharing as a blessing file and as a link wait for Noah's answers on "Passing it along" and link sharing.
- The reading page's line "Exactly as it was spoken. Nothing has been changed." is reworded so it stays true after corrections; no link to the first transcript (Noah, night of 2026-11-15). Claude's wording: "The words as they were spoken." The first transcript stays saved underneath.
- Audio is kept on the phone until the person has finished reviewing the blessing, then deleted. It never leaves the device.
- Language: follow the phone's language, with an iOS-style pull-down picker to change it.
- Starting: nothing is recorded until Begin is pressed.
- First ten seconds: the bottom ring is Discard. Press and hold to discard, with no confirmation; it returns to Begin. A tap does nothing.
- After ten seconds: the ring is Amen (hold to finish). Discard moves to the top right and asks first.
- While listening: constellations near the look point are drawn slowly, star to star.

**The sky**
- Placement: a ring. Lights are spaced by time along one line round the sky, the timeline in 3D. Lights are not fixed; they may slide as blessings are added. Zooming is the answer to bunching.
  - Details chosen by Claude within that ruling, open to change: the line starts at the point of sky that was overhead at the first blessing; later is to the right; it grows 24 degrees a year (two degrees a month) until the span to now would pass 300 degrees, at about twelve and a half years, then the whole span is fitted into 300 (first built at 45 and 340; slowed so a few blessings are seen together, and the gap widened so the oldest never sit beside the newest); neighbours keep at least half a degree apart; date labels that would overlap are hidden until you zoom in. Built 2026-11-15, with zoom down to a 15 degree view.
- No separate "way back" control after dragging the sky. The ruler and arrows at the bottom are the way back.
- Dates matter most. Faint star names are fine.
- Pinch to zoom.
- Location: ask for it, suggesting "Allow Once". If refused, use the Salt Lake Temple. (With the ring, location only decides which ring of sky is used and where it starts.)

**Data**
- Full create, read, edit and delete, built and tested. Delete is part of this.
- Demo data: Noah will supply real blessings. The five samples appear only behind a test flag.

**Who does what**
- Claude Opus builds the app. Claude (this assistant) organises the work, writes the briefs and checks the designs. Grok and Codex may be used where useful.

### Earlier

- Name: Upon Thy Head. Domain `.app`, not registered yet.
- Design direction: Firmament (a real night sky). Palette: Lamplight.
- Flutter, iOS first, Android later. English and Spanish at launch.
- The product brief's principles stand: never summarise; words stay on the device; exact words always recoverable; simple; reverent; free with no ads.

## Parked ideas (not now, do not lose)

- **Fill constellations.** Each blessing lights the next star of a constellation, in date order; when a constellation is finished, the next begins. Noah's idea, and his favourite after the ring. Pictures: `design/prototype/placement-constellations.png`.
  - Noah has already said yes to: the recording screen draws the constellation in progress, with the line reaching for the next star.
  - Still to decide when it comes back: which constellation comes first and next (Claude suggested the one overhead when its first blessing is given); whether a light ever moves when a blessing is added late or deleted (suggested: never); whether to hint at the unlit rest of a figure or mark a finished one (suggested: neither).
  - Known problems from the pictures: date labels crowd in tight figures; small constellations bunch the lights, so the camera should zoom to fit.
- **Spiral up to the zenith.** Noah's backup to constellations: round the compass by date, higher each year, above a horizon. Pictures: `design/prototype/placement-options.png` (panel 1).
- **Keep audio for a month after review**, on the device, in case the person wants to recover it. Noah's idea for later.
- **Vigil palette**, kept as the alternate to Lamplight.
- **The rosette** (a slowly turning ring of twelve circles) as an alternate recording animation. Still in the web prototype behind `#rec=rose`.
- **Sharper Milky Way when zoomed in.** The app uses a half-size image to save memory; a larger or tiled image would hold detail at full zoom.

## Research: search by meaning, with nothing extra to download (2026-11-27, no code)

The question: could search by meaning ("the one about my mission", "comfort when I was sick", "health" finding "salud", "sanidad" finding "healing") work with what each phone already has? Noah's rule is "Nothing extra to download". And would it add enough over Stage 1, the keyword and fuzzy search in `lib/search/search.dart`?

**Answer: what the phones already have is not good enough.** Apple's own models do worse than keyword search, and Android has nothing usable. Meaning search is worth building only with one model shipped inside the app on both platforms. The person downloads nothing extra, but every install grows by about 70–210 MB.

How it was measured (on this Mac, an M3 Max; no phone, simulator or emulator):
- **Corpus:** 16 fictional blessings, 9 English and 7 Spanish, 60–318 words each, with made-up names. Two of them are patriarchal blessings. They are shorter than real patriarchal blessings.
- **Queries, two sets.** Expected blessings were marked by hand.
  - 30 written by the lane lead: paraphrases, topics, cross-language, names, misspellings.
  - 24 "held-out" ones written by a separate model that saw only the corpus, never the synonym list or any results.
- **Method:** each paragraph is embedded, and a blessing scores as its best paragraph (cosine).
- Scripts, corpus and raw results are in the lane's scratchpad (`…/85fa6309…/scratchpad/meaning/`), not the repo.
- **Keyword baseline:** FTS5 with `unicode61 remove_diacritics 2`, bm25, prefix match, words joined by OR, and a small stop list.
  - "Fuzzy" also tries vocabulary words within edit distance 2.
  - It searches paragraphs only. Stage 1 also searches titles, names and tags, so it will do better on names than this baseline.

Hits at 1 and 3 (the right blessing first, or in the top three). "Index" is the time to embed the whole corpus (70 paragraphs, 2,142 words) on one core of this Mac, and "query" is per search.

| Option | Mine @1 | Mine @3 | Held-out @1 | Held-out @3 | Cross-language @3 | Size in the app | Index / query |
|---|---|---|---|---|---|---|---|
| FTS5, every word (AND) | 11/30 | 11/30 | 6/24 | 6/24 | 2/18 | 0 | instant |
| FTS5 + fuzzy (about Stage 1) | 19/30 | 19/30 | 10/24 | 15/24 | 4/18 | 0 | instant / 2 ms |
| FTS5 + fuzzy + bilingual topic list (37 word groups, no model) | 22/30 | 28/30 | 13/24 | 20/24 | 15/18 | ~5 KB | instant / 2 ms |
| iPhone: `NLEmbedding.sentenceEmbedding`, query's own language only | 13/30 | 19/30 | 6/24 | 11/24 | 3/18 | 0 (the OS's) | 0.9 s / 4 ms |
| iPhone: `NLEmbedding.sentenceEmbedding`, both languages | 9/30 | 18/30 | 6/24 | 11/24 | 8/18 | 0 (the OS's) | 0.9 s / 5 ms |
| iPhone: `NLContextualEmbedding`, mean of token vectors | 10/30 | 13/30 | 3/24 | 5/24 | 3/18 | 0 (an OS download, below) | 0.9 s / 9 ms |
| Bundled: blink-multilingual-64M-int8 (static, no ML runtime) | 20/30 | 28/30 | 16/24 | 19/24 | 13/18 | ~71 MB | 0.01 s / <1 ms |
| Bundled: multilingual-e5-small int8 | 21/30 | 27/30 | 16/24 | 18/24 | 11/18 | ~130 MB + runtime | 0.7 s / 3 ms |
| Bundled: paraphrase-multilingual-MiniLM-L12-v2 int8 | 25/30 | 27/30 | 17/24 | 20/24 | 16/18 | ~135 MB + runtime | 0.7 s / 2 ms |
| **MiniLM, rare keyword hits first** (below) | **26/30** | **30/30** | **18/24** | **21/24** | **17/18** | ~135 MB + runtime | 0.7 s / 4 ms |
| Bundled: EmbeddingGemma-300m q4 | 26/30 | 29/30 | 22/24 | 23/24 | 16/18 | ~215 MB + runtime | 3.2 s / 17 ms |
| **Bundled: EmbeddingGemma 2 q4** | **26/30** | **29/30** | **23/24** | **24/24** | **17/18** | ~180–205 MB + runtime | 10.6 s / 64 ms |

### iPhone: what Apple's NaturalLanguage gives

- **`NLEmbedding.sentenceEmbedding(for:)`:**
  - **Availability:** iOS 14 and later, so fine for the app's iOS 17.
  - **Languages:** one model per language, and they do not share a space. English vectors have 512 numbers and Spanish 640, so an English search cannot be compared with a Spanish blessing at all. Cross-language search is impossible by construction.
  - **Download:** on this Mac it returned models for English, Spanish, French and German. Italian, Portuguese and Chinese returned none. The sentence models sit in OS-managed language packs (`/System/Library/AssetsV2/com_apple_MobileAsset_LinguisticData`, downloaded by the system), so whether a given iPhone has the Spanish one depends on what Apple has installed. *Not checked on a phone.*
  - **Quality:** even in one language it is weak. It finds 5 of 8 held-out paraphrases in the top three, where keyword fuzzy finds 5.
- **`NLContextualEmbedding`:**
  - **Availability:** iOS 17 and later.
  - **Languages:** one model for all Latin-script languages (20 of them, English and Spanish included), so the two do share a space.
  - **Download:** it needs `requestAssets`. On this Mac the Latin-script pack is a 111 MB system download (`mul_Latn`, an mBERT model), already present here. The Cyrillic and Chinese packs report no assets. On a phone without it, that is an extra download by Apple, which breaks Noah's rule. Whether new iPhones already have it was *not checked*.
  - **Quality:** it gives one vector per word piece, meant for training your own models, not for similarity. Averaged, they barely rank by meaning (5 of 24 held-out in the top three, 0 of 6 cross-language). Subtracting the corpus average helped only a little (8 of 24).

### Android: what exists with nothing downloaded

- **System API:** ML Kit's GenAI Embeddings API (`genai-embedding:1.0.0-alpha1`, EmbeddingGemma 2 through AICore). It fails both rules:
  - AICore downloads the model on first use.
  - It needs Android 14 or later and is open only to devices enrolled in the AICore Developer Preview (Pixel 9–11, Galaxy S25/S26).
  - ML Kit sends usage metrics to Google, including per-install identifiers, with no documented way to turn that off.
- **ML Kit** has no other text embedding API.
- **MediaPipe Text Embedder** offers:
  - Universal Sentence Encoder: 6 MB, English only.
  - EmbeddingGemma-300m: 184 MB.
  - Telemetry: MediaPipe's public source uses a do-nothing stats logger. Whether the published library matches that source is *unconfirmed*.
- **Bundled in the APK:** this is the only route that meets both rules. Candidates and sizes are in the table above.
  - EmbeddingGemma 2 also comes as a 165 MB LiteRT-LM file, but no Android library for LiteRT-LM was found.
  - ONNX Runtime's documentation says its telemetry exists only in Windows builds. That was seen as a search snippet; the page itself would not load.
  - ONNX Runtime adds about 16 MB on arm64, or about 4 MB as a minimal custom build (from version 1.18's documentation).
  - The app has the `INTERNET` permission for the link service, so the manifest cannot be the guarantee here. The library itself must not phone home. Checking that on a device is still to do.
- **Measured on this Mac, Android path:** the same ONNX files the APK would carry, run with ONNX Runtime 1.32 on the CPU. ONNX Runtime also ships for iOS, so one model and one engine would give the same order on both phones, apart from rounding. *Not run on any phone.*

### What the numbers say

- **Meaning search earns its place on the searches keyword search cannot do.**
  - **Situations told in the person's own words:** "cuando me quedé sin chamba", "blessing after grandpa's crash". Held-out paraphrases at @1: keyword 0/8, MiniLM 4/8, EmbeddingGemma 2 8/8.
  - **Cross-language:** keyword 4 of 18 in the top three, a bundled model 16–17 of 18.
- **The bilingual topic list costs almost nothing and gets much of the cross-language gain (15/18 in the top three).** But it seldom puts the right blessing first (held-out paraphrase @1: 1 of 8). Being written by hand, it also misses any word nobody thought of ("chamba", "crash").
- **Fusing the two lists by rank made things worse** (RRF, the "rrf" row in the raw results: 14/24 held-out @1). Common words in a keyword hit outvote the meaning order.
- **What worked was a plain rule:** if keyword search finds only one or two blessings, they come first, then the meaning order. That catches names and misspellings the models fumble ("Brandvol", "Manasseh"/"Manasés"). It was decided before the held-out set existed and not tuned. It needs only `mergeRanked` in `lib/search/search.dart` to put a short keyword list first.
- **A model always returns something**, so the screen must read as "closest", not "found". A cut-off score was *not measured*.
- **Time on a real shelf** (*estimated*): 200 blessings of about 600 words is 120,000 words. On one core of this Mac, the first indexing takes about 35 s with MiniLM, 3 min with EmbeddingGemma-300m and 10 min with EmbeddingGemma 2. Four cores cut that by roughly 2–3.5×. A phone core is perhaps 2–4× slower again (*inferred*). It is a one-time job in the background, and then a few seconds for each new blessing. Stored vectors are about 4–8 MB.

### Recommendation (inferred from this corpus, not proven on phones)

- **Build meaning search as Stage 2**, a second source behind Stage 1's `SearchSource`, with keyword's short list first.
- **One bundled model on both platforms, not Apple's.**
  - **Model:** EmbeddingGemma 2 (Apache-2.0) gave the best results: 23/24 held-out first, 17/18 cross-language. Ship it in int4 with its 4.7 MB SentencePiece tokenizer rather than the 32 MB JSON one, about 180 MB in all.
  - **Lighter alternative:** if that install size is too much, MiniLM with the keyword-first rule gives most of the gain at about 135 MB and is about 15× faster to index. blink at about 71 MB needs no ML runtime but is weaker on cross-language.
  - **Runtime:** ONNX Runtime on both platforms, so results match. One more option, *not measured*: the app already carries whisper.cpp on Android, and llama.cpp from the same family runs embedding models, which might make a smaller engine.
- **Before building:**
  - Measure indexing time and memory on a real mid-range Android phone and an older iPhone.
  - Rerun this test on a real shelf of a few hundred longer blessings. More blessings means more near misses, so the hit rates above will drop.
  - Check that the runtime makes no network call.

**Needs Noah:**
- **Install size.** "Nothing extra to download" means the model ships inside the app, so every install grows by about 180 MB (EmbeddingGemma 2), 135 MB (MiniLM) or 71 MB (blink), whether or not the person ever searches. The other choice is to add no model and give Stage 1 the small bilingual topic list (0 MB), which gets much of the cross-language gain but little of the paraphrase gain.
- **Downloaded later?** Should the model be offered as an optional download, like the Android speech model? That would break the rule as he set it.

Sources:
- Apple: [NLEmbedding](https://developer.apple.com/documentation/naturallanguage/nlembedding), [NLContextualEmbedding](https://developer.apple.com/documentation/naturallanguage/nlcontextualembedding). Language lists, sizes and the asset location were measured on this Mac (macOS 15.7).
- Android system: https://developers.google.com/ml-kit/genai/embedding/android ; https://developers.google.com/ml-kit/genai/aicore-dev-preview ; https://developers.google.com/ml-kit/android-data-disclosure ; https://developers.google.com/ml-kit/terms
- MediaPipe: https://developers.google.com/edge/mediapipe/solutions/text/text_embedder ; `mediapipe/tasks/java/com/google/mediapipe/tasks/core/logging/TasksStatsDummyLogger.java` in https://github.com/google-ai-edge/mediapipe
- ONNX Runtime: https://onnxruntime.ai/docs/tutorials/mobile/ ; https://repo1.maven.org/maven2/com/microsoft/onnxruntime/onnxruntime-android/1.32.0/ ; telemetry note in `docs/Privacy.md` of https://github.com/microsoft/onnxruntime (seen as a snippet)
- Models: https://huggingface.co/google/embeddinggemma-2 and https://huggingface.co/onnx-community/embeddinggemma-2-ONNX ; https://huggingface.co/onnx-community/embeddinggemma-300m-ONNX (Gemma Terms) ; https://huggingface.co/Xenova/paraphrase-multilingual-MiniLM-L12-v2 (Apache-2.0) ; https://huggingface.co/Xenova/multilingual-e5-small (MIT) ; https://huggingface.co/minishlab/blink-multilingual-64M-int8 (MIT) ; https://huggingface.co/litert-community/embeddinggemma-2-text-270m-litert-lm

## Research: a downloadable speech model (2026-11-15, no code)

Why it matters: Apple's engines write Spanish on the device only once Apple's Spanish dictation asset is installed. A fresh simulator and a Mac without it report Spanish as server-only. A model the app downloads would make Spanish work on any recent phone, whatever Apple has installed. Both options below run OpenAI's Whisper models, which are released with their code under the MIT licence.

| | WhisperKit (Argmax) | whisper.cpp (ggml) |
|---|---|---|
| What it is | Swift package; Whisper converted to Core ML, runs on the Neural Engine | C/C++ library; optional Core ML encoder for the Neural Engine, Metal for the rest |
| Licence | MIT for the open framework; Argmax's "Pro" SDK is under a separate commercial licence | MIT |
| Model sizes | tiny ~40 MB, base ~75 MB, small ~250 MB, large-v3 4-bit ~626 MB, large-v3-turbo 4-bit ~632 MB (*the first three unconfirmed; the 626/632 MB names are in Argmax's model repo*) | ggml files about the same as Whisper's (base ~140 MB, small ~460 MB in full precision, smaller quantised) (*unconfirmed*); the Core ML encoder is an extra download on top |
| Speed, recent iPhone | base: a 15-minute file in 51 s on an iPhone 15 Pro, release build (one write-up). Real-time factors on an iPhone 15 Pro of ~0.1 tiny, ~0.3 small, ~0.7 medium (*aggregator, unconfirmed*) | small.en Q5_1 on an iPhone 15 Pro: real-time factor ~0.4–0.5 (*community guide, unconfirmed*) |
| Speed, older iPhone | No primary figures found | small.en Q5_1 on an iPhone 11: ~0.8, "just keeps up" (*community guide, unconfirmed*) |
| Minimum iOS | iOS 17 in Argmax's own comparison; iOS 16 elsewhere (*conflicting*) | Core ML path iOS 15 or later |
| First run | Core ML models compile for the device on first use, which takes a while (*reported*) | Same for the Core ML encoder |

Spanish accuracy: large-v3-turbo is large-v3 with the decoder cut from 32 to 4 layers (1.55 B to 809 M parameters). Community scores on Common Voice 17 Spanish disagree (6.9 % and 15.4 % word error rate) because they normalise text differently. No official figure was found; *unconfirmed*.

Recommendation (inferred, not measured on a phone): if a model is added, use **WhisperKit with large-v3-turbo 4-bit (~632 MB)** on phones with 6 GB or more, and **small (~250 MB)** on older ones. Download it only when someone chooses Spanish and the phone has no on-device Spanish of its own, over Wi-Fi, with a plain "about 600 MB" before it starts. Whisper writes punctuation and does not restart after pauses, so it would also fix the two faults of Apple's older recogniser found below. Measure on a real older iPhone before deciding: none of the speed figures above were checked.

Sources:
- WhisperKit: https://github.com/argmaxinc/WhisperKit ; models https://huggingface.co/argmaxinc/whisperkit-coreml (626 MB / turbo 632 MB folders); Argmax on Apple's engine https://www.argmaxinc.com/blog/apple-and-argmax ; iPhone 15 Pro base timing https://note.com/shu223/n/ne61389edccf6 ; sizes and real-time factors (aggregator) https://mintlify.wiki/argmaxinc/WhisperKit/resources/faq
- whisper.cpp: https://github.com/ggml-org/whisper.cpp (Core ML, Neural Engine >3× encoder speed-up, first-run compile); Core ML on iOS 15 https://www.mintlify.com/mybigday/whisper.rn/platform-guides/ios ; iPhone figures https://jvoltci.github.io/mosaic/edge-ai/multimodal/whisper-cpp
- Whisper licence and turbo: https://github.com/openai/whisper ; https://superlinked.com/models/openai-whisper-large-v3-turbo.md ; Spanish scores https://huggingface.co/adriszmar/whisper-large-v3-turbo-es and https://huggingface-proxy.pages.dev/surus-ai/whisper-large-v3-turbo-latam

## Before the link goes live (found by the security reviews of the website, 2026-11-16)

*2026-11-17: the landing page went live at uponthyhead.app at Noah's request, as a coming-soon page, with the link service deliberately off (no storage, so it answers 503). Everything below still has to be done before storage is added. **Changed the same day by Noah: "we should be sharing the link on the live site."** So the link service goes on now, with `CRON_SECRET` set and a Firewall rate limit staged (300 requests a minute per address on `/api/b`), and **without** proof that a request comes from the real app (App Attest / Play Integrity), which is still to be built. Until then it is held by the service's own limits and daily budget. Noah then asked for Neon in place of Upstash ("We use neon with Vercel all the time"), so the copies are kept in Neon Postgres (`PostgresStore` in `website/lib/links/store.ts`), proved by the whole-life test against the real database. Coordinator's choices on the page, open to change: the button reads "Coming soon to iPhone and Android" and is not a link; the sharing words now say a link; the picture for "The words are written" shows two real mis-heard words ("pieces", "You're heavenly father").*

- Add proof that a request to make a link comes from the real app (Apple's App Attest, Google's Play Integrity). Without it the service is open to anyone on the internet, held only by rate limits and a daily budget. **Code built 2026-11-25** (see that entry): each link proven on its own. What is left is configuration and proof on real phones:
  - Vercel: `LINKS_PASS_SECRET` (random, 32 characters or more), `CRON_SECRET`, and for warnings `RESEND_API_KEY`, `ALERT_TO`, `ALERT_FROM`; then the Neon integration for `DATABASE_URL`. For Android, `PLAY_INTEGRITY_PROJECT_NUMBER` and `PLAY_INTEGRITY_SERVICE_ACCOUNT`.
  - Apple: App Attest on for the App ID `dev.summitstudio.uponThyHead` (Certificates, Identifiers & Profiles → Identifiers).
  - Google: in Play Console, Play Integrity API → link a Cloud project; enable the API there; make a service account with a JSON key; check the decode quota.
  - Then a release of the website and app builds containing `a69fb84` and `2f64830`. Only after both of those builds are in the stores, `LINKS_REQUIRE_PROOF=1`; `/api/status` then shows `proof.required`.
- Add a Vercel Firewall rate-limit rule on `POST /api/b` and `GET /api/b/*`, and set `CRON_SECRET`. **Code side done 2026-11-25** (the owner's endpoints refuse every request without `CRON_SECRET`). Still to do: the Firewall rule, 300 requests per IP per 60 seconds, answering 429, on `POST /api/b` and `GET` paths starting `/api/b/`.
- Accepted trade in the limiter (`website/lib/links/service.ts`): during a flood from very many addresses, someone opening or making a link for the first time may be told to wait. People already being counted are not affected, and a sender can always stop a link.
- Test on a real iPhone that a link opened into the app arrives with its key (the part after `#`). The feature rests on it.
- If someone took over the server they could change the receiver's page to read blessings opened in a browser from then on (not stored copies, not ones opened in the app). Noah has been told; no ruling yet.

## Open questions for Noah

1. (Answered: Noah's iPhone, from 2026-11-16. Still untested until then: the new engine, Spanish, background recording, a real call, a real voice.)
2. (Answered: older recogniser first, model as an optional upgrade with consent.) Still open: should the model upgrade also be offered on phones that have Apple's new engine?
3. App lock is on by default. Should starting a recording skip Face ID, like the camera from the lock screen, with only reading locked?
4. (Answered 2026-11-16: yes, anyone holding the link can read the blessing.) Link sharing: anyone holding the link can read the blessing, and it passes through whatever app carries it. Is that acceptable, and may the brief's "stays between the two devices" be reworded?
5. A giver's home screen: only "For me" blessings appear in the sky, so someone who only gives blessings has an empty one. What should they see?
6. Words for the last line of the reading page, now that the light's place is the ring. Placeholder: "Its light keeps its place in time on the ring of sky overhead."
7. Listening back during review: Claude took "keep the audio until review is finished" to mean the person can play it, and the review page has a listen bar. Or was it meant only as a safety copy?
8. "For me / Passing it along" is not on the review page yet, because a blessing marked "Passing it along" would appear nowhere: the sky and list show only "For me". It is planned to arrive with the list of everything recorded, which still needs a design.
9. The prototype's "heavy change" example rewords a sentence for style, which the brief forbids. Polish will be built to the brief (fillers, repeats, grammar). Still show three levels of change, or two?
10. (Answered by 2: the older recogniser's missing "um" and punctuation are accepted, with the model as the upgrade.)
11. (Answered: keep recording while locked.)
12. (Answered: build recovery now.)
13. (Answered: iOS 17.)

14. (Answered: a badge on the home screen when there are drafts.)
15. (Answered: reword the line only; no link to the first transcript.)
16. (Answered: let it play while the phone is locked.)
17. (Answered: capitalise tags automatically.)

18. Still open: a recording killed in its first two seconds or so leaves no audio, so nothing is kept and nothing is said. Is silence right there, or should the app say "a recording was started but nothing was kept"?
19. (Answered: "Review now" opens the oldest.)
20. (Answered: words that could not be written are tried again quietly at launch and when the review page opens.)

New from the polish build (2026-11-15), most important first:

21. Polish finds only filler sounds and a short word said twice. The prototype's sheet shows three sizes of change (light, medium, heavy); rules alone only ever make light changes, so the legend shows one size. Keep three sizes for a future source (a model on the phone), or settle on two? (Also question 9.)
22. (Settled by Claude, see Decisions; open to change.) When some or all changes are restored, the review row reads "Polished for reading · 1 of 2 kept", and with none kept "0 of 2 kept" (the reading page then shows the words as spoken). Is "0 of 2 kept" right, or should the row say something like "Original words in use"?
23. (Settled by Claude, see Decisions; open to change.) Fillers include "ah" as well as "um", "uh", "er", "erm", "hmm" (Spanish: "eh", "em", "este" between commas, and similar). "Ah" can be meant ("Ah, my daughter"). Leave it in the list, or drop it?
24. (Settled by Claude, see Decisions; open to change.) Spanish "que que" is never treated as a stumble, because "que que" can be grammatical. Agreed?
25. (Settled by Claude, see Decisions; open to change.) The changes sheet shows the original trimmed to the words that changed ("um") rather than the prototype's raw stretch (", um, right now,"). The underline still marks the same place. Fine?
26. How big a change is (light, medium, heavy) is measured by how many words it touches and whether meaning words change. Rules only produce light. The thresholds are Claude's: worth a look when a second source arrives.

New from the lock, location and settings build (2026-11-16), most important first:

27. A phone with no passcode cannot be locked at all (Face ID needs one). The app then opens unlocked and Settings says "Set a passcode on this iPhone to lock your blessings." Nothing else is shown at launch. Should the app say anything more than that, once?
28. Allow Once: iOS forgets it when the app is closed, so the place is found once and then kept (rounded). Later recordings reuse the kept place and never ask again. If the person moves house, Settings' "Use my location" is the only way to update it. Fine?
29. (Settled by Claude: the choice on Begin is remembered again; see Decisions.) The Begin pull-down now changes only that one recording; the default lives in Settings ("Language for recording"). Before this build, a choice on Begin was remembered for next time. Agreed?
30. (Done in the Spanish task, 2026-11-16: the launch screen is the sky's dark ground colour.) The launch screen (the white flash before the sky) is still Flutter's plain white. It is not part of this brief, but it shows on every launch, now also before the lock. Make it the ground colour?
31. The lock does not cover a notification, because the app sends none. If reminders ever arrive, they must say nothing about a blessing.
32. Found in passing, not part of this build: on iOS 26 the speech-recognition question shows Apple's own words, "Speech data from this app will be sent to Apple to process your requests…", not the app's line ("…Nothing is sent anywhere."). The app asks for on-device recognition, so nothing is sent, but the system question says otherwise, right after Settings' "Nothing is sent anywhere." Worth checking on Noah's iPhone; there may be nothing the app can change.

New from the Spanish build (2026-11-16), most important first:

33. "Ajustes" or "Configuración"? The brief says Settings = "Ajustes", and the app's page is called that. Latin American iOS calls the iPhone's own Settings app "Configuración" ("Ajustes" is Spain's), so the button that sends the person there says "Abrir Configuración". One app now uses both words. Use "Configuración" for the app's page too?
34. Spanish wordings Claude is least sure of are starred in docs/spanish-strings.md for the native speaker: "Pulir" for polish, "Muletilla" for filler, "Mantén presionado para descartar" (long), the reading page's last line, the hint "Para grabar nunca hace falta", "de la noche" from 7 pm (no "evening"; should small hours be "de la madrugada"?), "sept" for September.
35. A blessing nobody has named carries the title "Blessing" (or "Bendición") in the store. It is now shown in the phone's language whichever language it was made in. A typed title is never changed. Fine?

New from the phone-readiness build (2026-11-16), most important first:

36. Speech permission and the new engine. Apple says the speech-recognition question "only applies to speech recognition using SFSpeechRecognizer", and that "SpeechAnalyzer transcriber modules don't send audio data of the user's voice to Apple's servers". On a phone with the new engine, the app could skip that question entirely. That would also remove open question 32's misleading system wording. The phone check (check 4) proves whether it works on the phone. If it does, should the app stop asking for speech recognition where the new engine runs, and ask only where it falls back to the older recogniser?
37. Only the iPhone 12 is in the signing profile. A different phone needs Xcode's sign-in to work (it is broken on this Mac today; see docs/phone-session.md step 1). The phone on iOS 27.3 may need a newer Xcode than 26.2.
38. The iPad keeps all four orientations, because Apple requires them for an iPad app that is not full-screen only. The iPhone is now portrait only. Is the app meant for iPad at all? If not, set it to iPhone only.
39. (Answered 2026-11-16: M5, installed; see Decisions.) (In hand 2026-11-16: Codex is making concepts as images, black and white first, colour later; see Decisions.) The app icon is still Flutter's default (the blue "F"), so that is what the home screen shows today. It needs a design. Until then, should it at least be the sky's ground colour with a single light?

New from the sharing build (2026-11-16), most important first:

40. The PDF is made with a thin rule about an inch and a third long under the heading, not across the page, and the footer (from page 2) is a mid-grey rather than black, so it recedes when printed. Both are Claude's; say if either should change.
41. Shared text and PDFs carry the long date with its weekday ("Tuesday, March 3, 2026"), as the reading page does; the file name has no weekday ("Comfort before surgery, March 3, 2026.pdf"). Fine?
42. Spanish "Una vez que sale de este teléfono, ya no es privada." drops the English "to it". Starred for the native speaker in docs/spanish-strings.md.
43. Tags and the line about the light in the sky are left out of both the text and the PDF, as briefed. A recipient appears as "For Emma" in the heading, not at the foot as on the reading page.

New from the blessing-file build (2026-11-16), most important first:

44. (Answered 2026-11-16: yes; the serif now falls back to Apple Color Emoji, built in the first-run task.) An emoji in a blessing's words shows as an empty box on the reading page (the Newsreader serif has no emoji, and the app's serif style names no fallback). The words themselves are kept exactly; only the drawing is wrong (`design/sim/file/19-es-already-have-same.png`, the 🙏 after "camino"). This was not caused by the file; it is true of any blessing whose words hold an emoji, and dictation does write them. Should the serif style fall back to Apple's emoji font? The change touches every serif text in the app, so it was not made unasked.
45. The link: see the verdict in docs/blessing-file.md. It never fits an App Clip Code, a QR code only to about 800–1,000 words, and Mail risks breaking it past about 150 words. Which way? (a) a short link to a server that holds only ciphertext, the key after the `#`; (b) a link only for short blessings, the file otherwise; (c) no link, the file and the PDF only.
46. (Answered 2026-11-16: the file carries the place, built; see docs/blessing-file.md.) A received blessing takes the receiver's place (or the Salt Lake Temple when the place is unknown), because the file carries no place, as briefed. Its light sits on the ring by its time, exactly where it was. The place matters only if it becomes the earliest blessing on the ring, whose place sets where the ring starts and its height. Fine?
47. (Answered 2026-11-16: keep it; Replace mine now keeps the recording kept with the person's own copy.) Replace mine erases any recording kept with the old copy, since the words it was reviewed against are gone. Should it keep the recording instead?
48. A received blessing is always the person's own ("For me"). If the same blessing is already on this phone as one they passed on, "You already have this blessing." is said, but its page does not open (the sky shows one side at a time). Should a received one ever be filed as passed on?
49. (Fixed by Claude 2026-11-16: a tap on the dimmed sky now does nothing on the receiving sheet; a shared blessing is declined only by its button.) A tap in the half second while the sheet rises lands on the dimmed sky, which counts as Not now. Should the sky ignore taps until the sheet is up?
50. The system share sheet offers Upon Thy Head itself as a place to send the file; choosing it only says "You already have this blessing." Leave it, or hide the app from its own sheet?
51. (Answered 2026-11-16: the chosen icon is installed.) In Files the file shows the app's icon, which is still Flutter's default (question 39).
New from the first-run build (2026-11-16):

52. The first run's Face ID row: the simulator never shows iOS's "Do you want to allow … to use Face ID?" question and goes straight to the scan, so the row's asking-then-answered sequence has only been seen with the scan. On a phone the consent question comes first and the scan after it. One look on a phone before release?
53. The opening's sky is the real sky overhead at the place and time, so the Milky Way is there only when it is overhead (the mock showed it always). Keep the real sky, or always turn the camera to the Milky Way for the opening?
54. The practice listens in the language the recording screen would use (the one set in Settings, else the phone's). A Spanish speaker on an English phone practises in English until they change it. Offer the language pull-down on the practice too?
55. After a first launch from a blessing file, the rest of the first run starts at the permissions screen at the next launch, with no opening or welcome, since the person has already seen the sky. Or should they get the welcome too?
56. Touch ID phones get no question (iOS asks none), so the row shows as on, named Touch ID. A phone with no Face ID or Touch ID set up shows the passcode line and is not asked. Both are drawn from the brief's cases but untested on hardware (the simulator is Face ID). Fine?
57. The row icons: a microphone, lines of writing with a pencil (for speech turned into text), the location arrow, and the Face ID corners with a face (Touch ID and passcode rows use the lock). Writing, or a waveform, for speech?
58. "Permitido" on the Spanish rows agrees with "permiso", not with each row's noun (micrófono, reconocimiento de voz, ubicación, Face ID). Keep the one word, or agree per row ("Permitida" for ubicación)?
59. (Fixed by Claude 2026-11-16.) A location question was seen over the opening in one acceptance run (c1-01, 13:20). Nothing in the app asks for location before Continue on the permissions screen: the only other ask is the recording screen's, after its microphone and speech questions, which the first run never reaches. Reproduced: a location question left up when an earlier run killed the app stays on the simulator's screen through an uninstall and a reinstall, and shows over the next install's black opening. The acceptance run now clears such a leftover before each install and fails if any system question is on screen at any moment during the opening or the welcome. Nothing to decide; noted so it is not chased again.
60. (Fixed by Claude 2026-11-16.) A sheet that is off is slid below the screen but still built, and VoiceOver could reach it: on the sky with no sheet up, "A recording was kept" and "Later" were readable, and on the recording screen "Discard" and "Keep listening". Every sheet (lib/widgets/sheet.dart) is now out of VoiceOver's reach while off (test/sheet_test.dart). Worth a VoiceOver pass on a phone across the app.
61. **The app crashes at launch on the iOS 17.4 simulator** (iPad Pro 11-inch (M4), the only iOS 17 simulator here), in every build, the seeded one too, so it is not the first run: Impeller segfaults drawing the sky's shader (`RuntimeEffectContents` → `PipelineDescriptor::GetHash`, a pipeline that was never made). On iOS 26.3 (the iPhone 17 Pro and an iPad Air 11-inch (M3)) it runs. The app's minimum is iOS 17. Is an iOS 17 device on hand to check whether a real phone does the same, or should the minimum go up to 18 (or Impeller be looked at for the sky shader on iOS 17)?

## Things found that the brief did not know

- **Polish (built 2026-11-15, tier 1: rules only, English and Spanish).**
  - Changes are stored one row each (schema version 6, table `blessing_changes`): position in the spoken words, was, now, kind, size, kept, and which source made them. The sample's five edits were moved into it on upgrade, tested. Version 5 capitalised existing tags.
  - Sources are pluggable (`ChangeSource` in lib/polish/rules.dart). The rules are the first; a model on the phone would be another, stored and shown the same way.
  - The person's own corrections after polish: a change whose words were not touched survives, keeping kept or restored; a change whose words were edited is dropped; the rules run again on save and new finds are added as kept.
  - The reading page shows the polished words when any change is kept, and the original otherwise. The original is always kept beside them.
  - The changes screen follows the prototype (05-review-changes.png): the same underlines, caret for a cut, sheet, step buttons, Restore all, motion. With Reduce Motion it changes instantly. With VoiceOver each change is a button that says its size, kind, both versions and whether it is in use (tested in a widget test, not yet with VoiceOver on a phone).
  - Real speech on the simulator wrote "with with" itself and missed some punctuation, so rules had real things to find. The older recogniser drops "um", so the test puts one back by hand to have a filler.
  - The phone in the simulator is 402 points wide and the prototype 390, so lines wrap at different words; that is the main difference in the side-by-side (design/sim/polish/17-side-by-side.png).
  - Not provable on the simulator: playback with the screen actually locked (the Settings app stood in for the background), that no Now Playing card appears, a real phone call stopping it.

- Apple's new speech engine does not run in the simulator and reports itself unavailable on some phones that run the newest iOS (one report: iPhone 11 Pro). Apple publishes no device list.
- It is not confirmed that an App Clip receives the part of a link after the `#`, where the brief puts the encrypted blessing. Needs a test on a device.
- Flutter cannot run release builds on the simulator, so speed has only been measured on a Mac. A real iPhone is the test.
- **Which engine runs where (measured 2026-11-15).**
  - iOS 26.3 simulator: the new engine (SpeechTranscriber) reports itself unavailable everywhere. The older recogniser writes en-US on the device.
  - On a fresh simulator, es-US, es-MX and es-ES are "server only", so the app keeps Spanish blessings as audio and says the words could not be written yet.
  - A simulator set to Spanish (es-US region and keyboard, Spanish dictation turned on) got on-device es-US after a reboot. The prepared Spanish file then came back with 5 of 48 words wrong, in 1.3 s for 24 s of audio.
  - So Spanish works on the device once Apple's Spanish dictation asset is there. A phone gets that asset when Spanish dictation is turned on (*inferred from the simulator*).
  - A macOS 15.7 Mac without that asset is English-only.
- **Real microphone, simulator, Mac speakers into the Mac microphone (measured, two runs):**
  - 63 and 67 of 106 words wrong.
  - Whole stretches were lost, and two stretches were written twice; the repeat is now fixed.
  - The same audio as a file gives 8 of 106 wrong, so most of the loss is the speaker-to-microphone path in a room (*inferred*).
  - A real voice into a phone has not been tried.
- **Locale order for Spanish:** es-US, then es-MX, then es-ES, chosen by what the device supports on-device. On a fresh simulator none qualified; on the Spanish one, es-US was chosen.
- **The older recogniser restarts after each pause of a few seconds** and never sends the words before it as final. The app keeps each stretch and starts a new paragraph there.
  - Punctuation is mostly lost in restarted stretches.
  - Fillers such as "um" are dropped.
  - That is not "exact words". The audio is kept until review for this reason.
- **Downloads from Apple:** where the new engine is present, the app asks the system to download the language model when the recording screen opens. Apple serves the model; no audio leaves the phone.
- **Apple has a second new-engine module, DictationTranscriber**, closer to the older recogniser's behaviour. It is not used. It is a possible fallback if SpeechTranscriber is missing on a phone where dictation works.
- **Recording keeps going when the screen locks or the app goes to the background.** The app declares background audio for this. Apple's review may ask why: the answer is "recording a blessing in progress".
- **Recordings are excluded from iCloud and iTunes backups**, in Application Support/audio, so they stay on this phone only. A blessing restored from a backup will have its words but not its audio.
- **Interruptions:** a phone call or Siri closes the current part of the recording. The screen says "Paused" and the clock stops. Recording resumes in a new part when the microphone comes back or the app returns, and the parts are joined at Amen.
- **Recovery after the app is killed (built 2026-11-15).**
  - Measured before: a recording part being written as .m4a when the app is killed cannot be opened at all (86 KB on disk after 23 s, "moov atom not found"). The audio was there but unreadable.
  - Now each part is written as ADTS AAC (`<id>.partN.aac`), which has no index at the end, so a cut-off part reads up to its last whole frame. Parts are joined into `<id>.m4a` at Amen or at the next launch, by copying the frames, not encoding again.
  - The recorder writes to disk every 64 AAC frames, so the sample rate sets what a kill can lose: 4.2 s at 16 kHz, 2.4 s at 32 kHz. Recording is now 32 kHz at the same 24 kbit/s, so the same file size (about 11 MB an hour) and at most about 2.5 s lost. At 16 kHz a 4-second recording would have left an empty file.
  - At Begin a small note (`<id>.recording.json`) is written beside the audio: id, time and clock offset, place, language. The parts are found on disk by name, not listed in the note, so nothing is rewritten while recording.
  - At launch, before the sky: each note becomes a draft at its true time, the words are written as after Amen, and a sheet says "A recording was kept" once. Then every file in the audio folder that belongs to no blessing is removed.
  - A recording killed before anything reached disk (the first ~2.5 s) leaves nothing: there is no audio to keep.
  - The store now records whether the words were written (schema version 4: pending, written, could not be written on this phone, failed). A draft saved at Amen whose words were not yet written gets them at the next launch. The review page can now tell "no words were heard" from "could not be written".
  - Not provable on the simulator: the battery dying, iOS ending the app in the background, a real phone call. Data the app had written survives a process kill; whether it survives sudden power loss is up to iOS. To try on Noah's iPhone.
- **Review page (built 2026-11-15).**
  - The corrected words replace the transcript. The words as the phone first wrote them are kept in a separate field, `first_text`, which the store never overwrites once set (schema version 3; existing databases copy their words into it on upgrade, tested).
  - A blessing recorded before this version has its old words as its "first" words, because there was no earlier copy.
  - Playback uses Apple's spoken-audio session and does not mix with other audio, so a phone call always wins: a call pauses it, and it does not resume by itself.
  - Typing is saved 0.4 s after the last key, and at once when the page closes or the app leaves the screen. The acceptance run found and fixed a bug here where the delayed save never happened.
  - If the review page is opened before the words are written, it shows "Writing the words…" in place of the box; the title, names and tags can be filled in meanwhile, and the words drop into the box when they arrive without disturbing them.
  - The "could not be written" notice cannot tell an older draft that heard nothing from one whose engine failed; both show the empty box with the listen bar.
  - The five sample blessings now carry tags, so tag suggestions have something to show behind the test flag.
  - The language pull-down on Begin now hangs below its control.
- **App lock, location and Settings (built 2026-11-16).**
  - The lock uses Apple's "device owner" check: Face ID, Touch ID or Optic ID, with the passcode as the fallback, all drawn by iOS. The app has no lockout of its own. Settings names the method the phone has ("Asks for Face ID when you open the app…", or "your passcode" when no face or finger is enrolled).
  - Locked, the sky engine is given no blessings at all, and the caption, list, count, badge, reading page and recovered-recording sheet are not built. Only stars, the Milky Way, "For me · Locked", Unlock and New blessing are drawn.
  - The app switcher picture is a native cover (a still of the plain sky, `assets/sky/cover.jpg`, made by `tool/cover_shot.sh` from the app's own sky) put over the app the moment it stops being active. It is lifted only after Flutter has hidden what must be hidden, so the picture iOS takes never shows a blessing. It is not put up for the app's own system questions (Face ID, permissions), so those do not flash the cover.
  - Time away is measured natively, from leaving to coming back. More than 60 s locks, except while recording or while the review page plays.
  - Location is asked for "approximate" only (`NSLocationDefaultAccuracyReduced`), after the microphone and speech questions, and only once ever. The place is rounded to a tenth of a degree (about 11 km) before it is kept. A blessing keeps the place it was given with, and the ring takes its latitude and start from the first blessing, so a place found later never moves a light.
  - The integration tests start as if just unlocked (`AppLock(startUnlocked: true)` in `integration_test/support.dart`); the lock itself stays on. Real users get the default.
  - `tool/alerts/` is a tiny UI test that answers the system's own questions (permissions, "Face Not Recognized", Home, the app switcher) for `tool/lock_acceptance.sh`. Simulator only; Xcode is the only thing it needs.
  - A simulator always has a passcode in iOS's eyes: with Face ID removed it still answers "passcode", and it cannot be removed. So the no-passcode case was run with only that answer replaced; the launch and the Settings page were real.
  - Acceptance run 2026-11-16 (`tool/lock_acceptance.sh`): all nine cases passed. Mexico City was kept as 19.4, -99.1 and the ring sits at 19.4°; refused location kept 40.7704, -111.8919 and said nothing; 70 s away locked, 20 s did not, 70 s away during a recording did not (still recording at 73 s); the switcher cover was up natively while in the switcher and lifted on return.
  - Not provable on a simulator: a real face, Touch ID and the passcode fallback; a phone with no passcode; Allow Once across real launches; how far the approximate location wanders; when iOS takes its switcher picture on a phone.

- **Spanish (built 2026-11-16).**
  - The app's words follow the phone's first language: any Spanish gives Spanish, anything else English. There is no switch in the app. The language a blessing is recorded in is still its own setting.
  - `lib/strings.dart` has an English class and a Spanish one that must implement every member, so a missing Spanish string does not compile. A unit test also checks that every fixed string has Spanish that differs from the English.
  - iOS words the system's permission questions by the phone's own language, not the app's. A per-app language (iOS Settings > the app > Language, or `-AppleLanguages "(es)"`) gives a Spanish app with English permission questions. On a phone set to Spanish they are Spanish (`app/ios/Runner/es.lproj/InfoPlist.strings`, checked on a temporary Spanish simulator by `tool/spanish_prompts.sh`). The Face ID / passcode reason comes from the app, so it follows the app.
  - The launch screen is now the sky's ground colour (#0B0907) with nothing on it, and so is the view behind Flutter's first frame. A recorded cold launch is dark from the first frame of the opening zoom until the sky (`design/sim/spanish/launch.mp4`, frames in `launch-first-frames.png`).
  - At the first accessibility text size the longer Spanish broke six places, and some of them broke in English too: the recording header (title over Descartar), pill buttons (two-line labels clipped), the changes sheet's "Original" label (split mid-word), "Comenzar" in the Begin circle, the list's count line (ran into the timeline) and its dates ("3 / mar"). Each now keeps to one line: a pill label, the Begin word, a list date and the count line shrink to fit when they would not fit (`FittedBox` scale-down, so nothing changes at normal size), the pair labels widen, and the recording header stops growing past 1.2× as iOS's own navigation bars do. Longer text elsewhere wraps cleanly.

- **Ready for a real phone (built 2026-11-16).**
  - `flutter build ios --release` and `--profile` both build, with and without `--no-codesign`, and sign with the team's development profile. Sizes: release 22.5 MB (Dart code 4.8 MB), profile 30.5 MB, profile with the phone check 30.9 MB.
  - Fixed for device builds:
    - A privacy manifest (`ios/Runner/PrivacyInfo.xcprivacy`): no tracking, nothing collected, file timestamps (C617.1) and disk space (85F4.1).
    - The display name is set ("Upon Thy Head").
    - The iPhone is portrait only.
    - The twelve Swift warnings from APIs deprecated since iOS 17 are fixed: microphone permission is now through AVAudioApplication, and asset loading uses `load(...)`.
  - Checked, nothing to change: no shaders of the app's own (Impeller draws everything); no `kDebugMode` paths that matter on a phone; background audio and the purpose strings in Info.plist. The test audio and the sample blessings are behind build flags.
  - Profile builds ask "find devices on your local network" because of Flutter's tooling. Release builds do not.
  - **Phone check** (`--dart-define=PHONE_CHECK=true` only): the last row of Settings. Ten checks run one by one, each on its own time limit: the phone, the speech engines, the prepared recordings through each engine, permissions, the microphone, a cut-off recording, the sky's speed, the lock, location and storage. The report is copied as text, printed to the app's log between `===== UPON THY HEAD PHONE CHECK BEGIN =====` and `... END =====`, and saved as Documents/phone-check.txt. A normal build has no page, no audio and none of its strings (checked in the built app). The native half (`ios/Runner/PhoneCheck.swift`) answers only when the bundle holds the `phone_check` folder, which only a check build has.
  - **Speech permission and the new engine (Apple):** "This process only applies to speech recognition using SFSpeechRecognizer. … SpeechAnalyzer transcriber modules don't send audio data of the user's voice to Apple's servers." Source: Asking permission to use speech recognition, https://developer.apple.com/documentation/speech/asking-permission-to-use-speech-recognition . WWDC25 session 277 (https://developer.apple.com/videos/play/wwdc2025/277/) mentions only the microphone for SpeechAnalyzer. Check 4 runs the new engine with speech permission not asked or refused, and reports whether it wrote words and whether any question appeared. The simulator has no new engine, so this is unproven until the phone.
  - **`tool/phone.sh`:** builds, installs and opens the app on a plugged-in iPhone with Xcode's own `devicectl`. With no phone, it says what to do. With several, it lists them. It explains the usual first-run failures in one line each. If the phone is not in the signing profile, it tries to register it through Xcode. Steps for the session: docs/phone-session.md.
  - Simulator run of the phone check, 2026-11-16 (debug, iPhone 17 Pro, iOS 26.3.1): every check answered.
    - Speech: no new engine. English through the older recogniser had 8 of 106 words wrong, 2.1 s for 37.9 s of audio. Spanish could not be written.
    - Microphone: AAC, 32 kHz, peak −36 dB, played back.
    - Cut-off recording: 9.6 of 10.3 s readable.
    - Sky: 0 slow frames at 60 Hz with 5 and with 120 blessings.
    - Lock: Face ID. Location: rounded 4.1 km. Storage: the audio folder is excluded from backups, schema 6.
  - Not provable without a phone: install and launch through devicectl, `--log`, registering a new phone, the new engine and its download, the new engine without speech permission, a 120 Hz screen, and real speed.

- **Sharing as text and as a PDF (built 2026-11-16).**
  - A share icon (iOS's square with an arrow, drawn in the app's own 1.5 stroke) sits left of "Edit" on a finished blessing's reading page; a draft has none. It opens the app's own sheet ("Share this blessing", "As text", "As a PDF", and the line that it is no longer private once it leaves). Each row opens the system share sheet with that one item and nothing else. Code: `lib/share/share.dart`, `ios/Runner/Share.swift`.
  - The text is the title, the long date, "A blessing from …" and "For …" when known, a blank line, then the words in paragraphs. The words are the reading page's (polished when any change is kept). Labels and date follow the phone's language; the title, names and words never change. The share sheet's subject and header are the title (through LinkPresentation, a system framework).
  - The PDF is drawn natively with Core Text from the Newsreader fonts in the Flutter assets, at the app's settings (weight 400, optical size following the size). Quartz embeds each optical size as its own TrueType subset ("Newsreader16pt-Regular_wght_opsz…"), with MacRoman encoding, so its text is real, selectable and searchable without a ToUnicode table; Spanish accents are in MacRoman. A character outside MacRoman (a ligature, an emoji) would make Quartz use a different font type; not tested.
  - Paper: US Letter for the regions CLDR lists as Letter (US, Canada, Mexico, Chile, Colombia, Costa Rica, Guatemala, Panama, Philippines, Puerto Rico, El Salvador, Venezuela, Nicaragua, Belize), A4 everywhere else. iOS has no paper-size setting of its own to read.
  - Pages: a one-inch margin, the words at 12.5 pt on 20.5 pt lines, half a line between paragraphs. Lines are laid out one by one, so a paragraph's first line is never left alone at the foot of a page and its last never alone at the head (a two-line paragraph moves whole). Footer from page 2: the title (cut with "…" if long) and "2 of 3".
  - The file lives in the app's tmp/share/ only while the sheet is up. It is removed when the sheet closes, when the app locks with the sheet up (the sheet is dismissed first), and at the next launch after the app was killed. The document's information holds only the title; iOS adds its own "Producer" (the iOS version and "Quartz PDFContext"). No app name.
  - The app switcher: the existing cover goes over the system share sheet too (checked natively and in a screenshot, `design/sim/share/05-en-switcher-with-sheet.png`).
  - iOS 26's share sheet has no Close button: it closes with a tap outside it or a swipe down. "Copy" with text puts exactly the text on the pasteboard.
  - Acceptance: `tool/share_acceptance.sh` (integration_test/share_test.dart) with `tool/pdf_check.swift`, which checks a PDF on the Mac with PDFKit and Core Graphics (nothing to install): name, title, paper, page count, fonts and their embedding, the words in order, margins, footers, stranded lines; it renders each page at 144 dpi.
  - Acceptance run 2026-11-16 (run 6 of `tool/share_acceptance.sh`, iPhone 17 Pro (clean), iOS 26.3.1): every case passed. The icon is on "Comfort before surgery" and not on a draft. Copy puts exactly the expected text on the pasteboard: 531 characters in English and 537 in Spanish. Sample, long, minimal and long-title PDFs all pass `pdf_check` (Letter). The long blessing (2,491 words) runs to 6 pages, with footers "2 of 6" to "6 of 6" and no stranded lines. The long title with "/" and ":" gives the file name "Before the move for the children their school, their friends, and the long road between the old…, May 18, 2025.pdf". The Spanish sample passes, as "Comfort before surgery, 3 de marzo de 2026.pdf". With the region set to en_GB the pages are A4, 595 × 842 pt. tmp/share is removed after every close. After a kill -9 with a file prepared, the file was still there, and the relaunch removed it. Away 70 s with the sheet up: locked, the sheet gone, the file removed; Face ID unlocked afterwards.
  - Found while testing: the clean simulator had no Face ID enrolled, so unlocking fell back to the passcode. The share run now enrols a face (`notifyutil … BiometricKit.enrollmentChanged`) before it starts. On the Spanish simulator, some of the system share sheet's own labels stay in English ("Preview", "More", "Save to Files"). That is the simulator's localisation, not the app's.

- **The first run (built 2026-11-16).** The opening, the welcome, one permissions screen, the rehearsal and "Read first" for a fresh install opened by a blessing file, in English and Spanish, iPhone and iPad.
  - Code: `lib/onboarding/first_run.dart` (where a launch begins, the permission rows, the questions in order), `lib/onboarding/first_run_screens.dart` (the layers), the `Onboard` steps in `lib/home/home_screen.dart`, the four icons in `lib/widgets/icons.dart`. Tests: `test/first_run_test.dart`. Acceptance: `tool/first_run_acceptance.sh` (iOS's real questions answered by `tool/alerts`; the app's own buttons pressed by their VoiceOver labels).
  - Where a launch is, kept in the settings file as `firstRun`: none (fresh), `permissions`, `rehearsal`, `rest` (after a shared first launch: the permissions and rehearsal at the next launch), `done`, `existing` (an install that had blessings before it existed, and the seeded build). A kill on the permissions screen comes back to it with no opening; a kill in the practice comes back to "Try a few words first?" with the practice's audio removed.
  - Nothing is locked while the first run is shown on an empty store (there is nothing to lock). A shared first launch that keeps a blessing turns the lock on; the rest then waits until it is unlocked.
  - The recording screen asks iOS's questions only on an install that has not been through the first run (`recordScreenMayAsk`); after it, its refused lines and Open Settings are the only way back.
  - The practice is a `RecordSession(practice: true)`: Amen from the start, no recording note (so nothing can ever be rebuilt from it), audio in `tmp/practice`, emptied after every practice and at every launch. No light is put in the sky.
  - The opening's ring is drawn at the place's latitude, sweeping left to right; the sky is the real sky overhead now, so the Milky Way is there only when it is overhead (the mock showed it always).
  - The permissions screen: each row has its icon at the left (microphone; lines of writing with a pencil for speech recognition; the location arrow; the Face ID corners and face; the lock for Touch ID, Optic ID or a passcode-only phone). 22 points, the 1.5 stroke, the second ink at rest and the gold while its question is up; the icon keeps its size at every text size and stays centred on the title's first line. The icons are not read by VoiceOver; the row's label says the name and its state.
  - After the last answer the screen stays about two seconds, so the last mark is seen after Face ID's own scan has gone, then moves on by itself.
  - Found while testing: the simulator never shows iOS's "Do you want to allow … to use Face ID?" question; Face ID goes straight to its scan, and nothing in TCC records a consent. On a phone the question comes first (question 52). An "Allow Once" location reads as unanswered at the next launch, so the app remembers it asked (`locationAsked`) and does not ask twice. A per-app language written with `simctl spawn … defaults write <bundle> AppleLanguages` outlives an uninstall; a Spanish phase that ends while the simulator is shut down leaves it behind (the file run did, and the record test then ran in Spanish). The alert tapper's queries on the app hang for good once the app has been terminated and launched again by simctl, so the first-run script starts a fresh tapper before every launch. The record integration test needs the permissions granted first (`tool/sim_permissions.sh grant`).

- **A blessing as a `.blessing` file (built 2026-11-16); a blessing in a link (written and measured, no screen).**
  - The format, the reading rules, how a file arrives, the link's design, its lengths, what a link meets (with sources) and the verdict are in docs/blessing-file.md.
  - Type `dev.summitstudio.uponThyHead.blessing`, exported and owned; conforms to data and content, not JSON or text. iOS reports the identifier in lower case ("dev.summitstudio.uponthyhead.blessing"); identifiers compare without case.
  - It arrives through the scene's URL contexts, at a cold launch and while running. A tap in Files and `simctl openurl file://…` both log "receive: launched/opened with 1 file(s)" and take the same path. Files' own copy stays in Files; the copy iOS puts in Documents/Inbox is deleted once read; nothing is left in the app's folders (checked after every case).
  - File names on disk come back decomposed (an accent as its own character), so "Para Lucía…" is not byte-equal to the name the app gave. Nothing reads the name, so it does not matter.
  - The sheet held back while locked is also hidden from VoiceOver, and Reduce Motion now makes every sheet in the app appear and go without sliding (lib/widgets/sheet.dart).
  - Acceptance: `tool/file_acceptance.sh` (integration_test/file_test.dart). The test is built into the app and runs at each launch, because iOS must launch the app for a file, which `flutter drive` cannot do; it talks to the script through files in the app's container. The alert tapper got `files <name>` (open a file from Files' On My iPhone).
  - Acceptance run 2026-11-16 (run 10 of `tool/file_acceptance.sh`, iPhone 17 Pro (clean), iOS 26.3.1): every case passed. The share sheet was handed one file, "Comfort before surgery, March 3, 2026.blessing", 1,542 bytes, not JSON, not text. Tapped in Files with the app closed: the lock first, nothing shown before Face ID; the sheet; Keep; title, date, giver, recipient, tags, words and all five changes identical, the light at exactly the same place (difference 0). The same file: "You already have this blessing.", still one. An edited copy: Keep mine left it, Replace mine took the edit. The changes screen works on the received one, and restoring a change brought back ", um, right now,". From the background: the 2,491-word blessing with accents, emoji and 19 paragraphs, exact. Locked after 70 s away: Face ID first. Newer, rubbish, 600 KB and no title: the right lines, nothing saved. Not now: nothing saved, nothing left. At the first accessibility size nothing is clipped. A file opened during a recording waited through the recording and the page after Amen, and came after Save for later. Spanish, launched by a file: the whole of it again. Screenshots in `design/sim/file/`, the film of step 2 in `design/sim/file/step2-files-tap.mov`.
  - Found while testing: a tap on Keep before the sheet has finished rising lands on the dimmed sky and counts as Not now (question 49); holding the ring in a recording's first ten seconds is Discard, not Amen (as designed, but a test must wait).
