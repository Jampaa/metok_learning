# Decisions

Assumptions and choices made while building Yonten (`docs/yonten-spec.md`,
phases in `docs/yonten-phases.md`). Add new entries at the bottom, and say
which phase each one came from.

## Phase 0

**D1. Layout.** The Flutter app lives in `yonten/` and the Python Cloud
Functions in `functions/`. `firebase.json` stays at the repo root. The legacy
React app (`frontend/`) and FastAPI server (`backend/`) stay as they are until
the Phase 10 cutover, then move to `legacy/`. Until then, Hosting keeps
serving `frontend/dist`.

**D2. Source of Tibetan words.** Spec §8.1 asks Gemini to return Tibetan; we
don't do that. Gemini returns only `{english, confidence, kid_safe}`. The
Tibetan word comes from the `vocab` catalog first, then from the Monlam
dictionary (ported from `backend/app/services/monlam_dictionary.py`). This
keeps the existing rule in `docs/architecture.md`: AI discovers, the
dictionary teaches, Monlam speaks.

**D3. Verified flag.** The `vocab` docs use the existing `verified: bool`
field, not the spec's `reviewed`. A child only sees Tibetan from a
`verified: true` entry. An unverified find shows the English word and
Yonten's line "Let's learn this one soon!", and the entry waits for a
teacher to check it.

**D4. Seed words.** ཀུ་ཤུ (apple), སྒོ (door), ཆུ (water), ཉི་མ (sun) and the
Unit 1 letters are seeded as `verified: false`. They switch to
`verified: true` only after a fluent speaker confirms them (Phase 6).

**D5. Firebase project.** Reuse `tashi-learn`. It needs the Blaze plan for
Cloud Functions and the default Storage bucket, with a $5 budget alert. The
owner does the upgrade in the console.

**D6. TTS.** Port the working `backend/app/services/monlam_tts.py` behind a
`TtsProvider` interface, with a stub provider for local and emulator runs.

**D7. Gemini model.** The model name is one config value (`GEMINI_MODEL`).
Check the current Flash model ID on Google's model list before Phase 6 sets
it.

**D8. Out of MVP scope.** Letter tracing, the sentence quiz and the NFC toy
aren't in the spec. They're parked in Phase 12.

**D9. App identity.** The Flutter package name is `yonten`. The org /
bundle prefix is `org.gtpn` (bundle id `org.gtpn.yonten`), which can be
changed before the first store upload (Phase 11).

**D10. Platforms.** `flutter create` targets web, iOS and Android only. No
desktop targets.

**D11. iOS Firebase config deferred.** `flutterfire configure` registered
the web and Android apps only. The iOS step needs the `xcodeproj` Ruby gem,
which isn't installed. Run `flutterfire configure` again with `ios` in
Phase 11 (bundle id `org.gtpn.yonten`).

**D12. Material widgets, no Material icons.** `MaterialApp` and the layout
widgets are fine to use. `cupertino_icons` is removed, and no `Icons.*`
glyphs are used (spec §4 bans default icon sets). Icons come from
`InkIcons` and the image pack.

## Phase 1

**D13. Avatar crop.** The spec's avatar crop `(152, 140, 872, 860)` cuts
off the top of Yonten's hair tuft, whose top edge is at y 133. We use
`(152, 126, 872, 846)`: the same 720 px square, moved up 14 px.

**D14. Placeholder art colors.** The palette has no green, so the
`obj-apple` leaf uses yellowDark `#D1A507`. The `obj-door` frame uses
mutedStrong `#3D4357`, standing in for the black trapezoid frame of a
Tibetan doorway. All drawn glyphs are named after the file the brief
expects (`icon-book`, `obj-apple`, ...), so real art can replace them one
by one.

**D15. Progress ticks.** `SegmentedProgress` draws one tick per step up to
10 steps. Larger targets, such as 30 XP, get 10 evenly spaced ticks so the
bar stays readable.

**D16. Gallery as home screen.** Until Phase 2 adds routing, the app opens
on the developer gallery. In Phase 2 it moves to a hidden `/gallery`
route.

**D17. Lamp flame extraction.** Pillow 12's `ImageDraw.floodfill` did
nothing on the single-channel alpha mask, so `prep_images.py` finds the
flame by growing a region with numpy instead (repeated 4-neighbor
dilation, limited to y < 362). The result is the same as the spec's flood
fill: flame and wick only, no sparkles.

## Phase 2

**D18. Active tab label contrast.** The spec sets the active tab label to
#1A8AC1, which is only about 3.9:1 on white, below the spec's own 4.5:1
rule. For now we follow the visual spec. The active state is also shown
by the blue tile, so color isn't the only cue. Phase 9's accessibility
audit decides whether to darken it.

**D19. Reduced motion lives in one place.** `ReducedMotionScope` at the
app root combines `MediaQuery.disableAnimations` with a debug override
(the gallery toggle). Every looping animation goes through `LoopBuilder`,
and the blink clock and nav hop check the same scope, so one switch stops
all motion. Under reduced motion, frame sequences jump straight to their
end state.

**D20. Pose motion pivots.** Explore sways around (50%, 95%), as in the
spec. Think tilts around (50%, 60%), roughly Yonten's neck, so it reads
as a head tilt rather than a whole-body sway.

**D21. Scanner and gallery are full-screen routes** outside the tab
shell, so the nav is hidden there. Close pops back to the tab you came
from. The gallery is reachable only by URL: `/#/gallery`.

**D22. Placeholder numbers.** Until Phase 4 the pills show 3-day streak
and 4 words (`headerStatsProvider`), and the Me tab shows "Explorer" as
the name.

**D23. UI Tibetan strings.** Screen titles (རྒྱབ་ཁུར།, ཉིན་རེའི་ལས་འགན།,
མིག་འཕྲུལ།) are copied verbatim from the spec. They're UI labels, not
vocabulary, but they still go on the fluent-speaker check list with the
seed words (D4).

## Phase 3

**D24. "Start!" instead of "START".** Spec §4 bans uppercase labels and
asks for sentence case, so the bubble says "Start!". It's short enough to
fit at the spec's position (304, 368) without running off the 400 px
frame.

**D25. Chest placement is data, with a config for new chapters.** Chapter
1 is hand-placed exactly as in spec §7 (ཀ ཁ ག ང, chest, ཅ ཆ ཇ ཉ ཏ). A
strict "every 5 nodes" rule would also put a chest at node 10 and push ཏ
to node 11. `CurriculumConfig.chestInterval` (5) and `lettersWithChests()`
are for authoring later chapters. The map draws whatever the data says.

**D26. Map behavior details.**
- Tapping a chest early (demo) completes the chest without moving the
  current lesson, so ང stays active and the chest is skipped later.
  Reaching an unopened chest opens it automatically.
- The map scrolls on open just far enough to show the active node, and
  keeps the sky band in view.
- Later chapters start after a 320 px gap holding a 140 px chapter
  thangka on the side away from the path. The node pattern continues.
- Yonten and the bubble mirror to the other side of the active node when
  it's near the edge.
- "Map opens" replays (Yonten waves, thangka swings) every time the child
  switches back to the Map tab.
- The guidebook button shows which workbook pages the unit matches.
- Opening a chest plays crouch → cheer-jump → cheer-land. Phase 5 adds
  the full celebrate motion.

**D27. Workbook pages are placeholders.** Chapter 1 says workbook chapter
1, pages 1–6. The real chapter and page numbers need to come from the
author's mother's workbook.

**D28. Map progress is in memory for now.** Progress and stickers reset
when the app reloads until Phase 4 stores them in Firestore and Hive. The
gallery has debug buttons to complete the current lesson and to reset
the demo.

## Phase 4

**D29. New children start at ཀ.** A fresh account has nothing done and ཀ
active. The spec's demo state (ཀ ཁ ག done, ང active, four Backpack words)
is one tap away in the gallery ("Load demo") rather than being every
child's starting point.

**D30. One source for seed data.** `yonten/assets/data/curriculum.json`
and `vocab_seed.json` are bundled into the app (offline fallback) and
uploaded by the seed scripts, so Firestore and the app can't drift. The
seed vocab is `verified: false` with empty phonetics, which must come from
a speaker. `vocab` docs may say `verified` or the spec's `reviewed`; the
app accepts both.

**D31. Transactions with an offline fallback.** Lesson and scan updates
run in a Firestore transaction (spec §7). Transactions need the server,
so if one fails or takes more than 3 s, the same change is written as a
merge built from the cached profile. That write applies locally at once
and syncs later. It stays forward-only because completed lessons are
added with arrayUnion. Testing note: in the web SDK, `disableNetwork()`
doesn't block transactions, so the smoke check simulates offline with an
instance pointed at a dead port.

**D32. Rules.** `users/{uid}` is owner-only, and on update
`progress.completedLessonIds` must be a superset of the stored list, so
the server rejects any rewind. Delete is allowed (debug reset, and later
"delete my data"). Yonten's subcollections (`words`, `stickers`,
`quests`) get explicit owner rules instead of a recursive wildcard, so
the legacy `discoveries` subcollection stays admin-only. `curriculum` and
`vocab` are read-only for signed-in users. All legacy rules are kept
until the Phase 10 cutover. Storage: `audio/**` is public to read and
never client-writable; `users/{uid}/**` takes owner-only images up to
2 MB.

**D33. Local mode is per device.** If Firebase or anonymous sign-in
fails at startup (e.g. the very first launch with no connection), the
child plays in local mode and data is saved in Hive (`local.*`). Those
local records aren't merged into a Firestore account later. Phase 9 adds
a retry and a one-time merge.

**D34. Hive stores JSON strings** in one box (`yonten`), so no type
adapters are needed. `cache.profile` mirrors the Firestore profile for an
instant cold start; `cache.audioPaths` is for Phase 6.

**D35. Tooling.** The emulators need Java 21 (Homebrew `openjdk@21`). The
Firestore emulator runs on port 8085 because Flutter web uses 8080. The
rules tests live in `firebase/tests` and use Node's test runner with
`@firebase/rules-unit-testing`. Commands are in `docs/yonten-dev.md`.

## Phases 5 and 6

**D36. Which Tibetan a child may see (revises D3 and D4).** A strict "a
person must check every word" rule would mean a real scan never shows
Tibetan. We follow the legacy backend instead (`backend/app/routes/discovery.py`)
and `docs/architecture.md`, where Monlam's dictionary is the authoritative
source:
- A Monlam dictionary match is `verified: true` (`source: monlam_dictionary`).
- A Monlam LLM guess is stored `verified: false` (`source: monlam_llm`)
  and is never sent to the app: the function blanks unverified Tibetan on
  the server, and the app blanks it again.
- Alphabet letters are `verified: true` (`source: alphabet`); a letter
  isn't a translation.
- The four spec seed words are verified only if Monlam's dictionary agrees
  with the spec's spelling. Otherwise the dictionary's answer is saved as
  `dictionaryTibetan` for a teacher.
- An unverified find still counts (XP, streak, Backpack) and shows English
  plus "We'll learn this one in Tibetan soon!".

**D37. Every photo is kept; cards show only the child's photo (owner's
request, overrides spec §8.1).** Every shutter press, whatever the result,
is saved:
- on the device (Hive, newest 80 kept once uploaded);
- in Storage at `users/{uid}/photos/{photoId}.jpg` (at most 1024 px, JPEG
  quality 82, under the 2 MB rule);
- as a record in `users/{uid}/photos/{photoId}` with status found / retry
  / queued.

A word's card (scanner result card, Backpack in Phase 7) shows the child's
newest photo of that word and nothing else: `WordPhoto` uses the device
copy, then the uploaded copy, then a plain paper tile. Never drawn art.
Older photos of the same word stay in `photos`. The `keepPhotos` parent
setting is removed. Privacy follow-up for Phase 11b: these are photos
taken in a child's home, so the parent area needs a "delete my child's
photos" control, and the privacy policy and store forms must say photos
are stored.

**D38. Photos go to Storage from the app, not through the function.** The
app uploads the photo itself and sends the same JPEG (base64) to
`identify_object`, which never stores it. Uploads that fail wait in a
queue and retry.

**D39. A scan from the map completes the lesson.** The active node opens
the scanner with `?lesson=<id>`. A find (not a retry) completes that
lesson, forward only. The spec has no separate letter-lesson screen; one
can come later (Phase 12).

**D40. Offline and failure behavior.**
- No connection, or the function isn't reachable: the scan is queued
  ("Yonten will check this when we're back online") and retried at startup
  and every 90 s, along with queued photo uploads.
- Low confidence, not kid-safe (people, weapons, medicine, etc.) or any
  server error: "Hmm, let's try again!". The child never sees an error.
- The mock vision service (cycles through starter words) runs only with
  `--dart-define=VISION_MOCK=true` or in tests. It is never a silent
  fallback, because naming the wrong object teaches the wrong word.

**D41. Gemini.** `gemini-3.8-flash` (it's on the key's model list as of
2026-10-09), with `gemini-3.6-flash` as a fallback used only when the
main model answers 503 (busy) or 429. Both are params in `functions/.env`.
Gemini returns only `{english, category, confidence, kid_safe}`, never
Tibetan (D2). The prompt asks for the container, not its contents ("a cup
of tea is 'cup'").

**D42. Audio is WAV, not MP3.** Monlam's TTS only returns `audio/wav`
(checked in its OpenAPI spec), and Cloud Functions has no encoder. A
one-word WAV is small. Files live at `audio/{wordId}.wav` with a one-year
cache header. Only verified words get audio. `TtsProvider` has Monlam and
a stub (silent clip) for when no key is set.

**D43. App Check is not enforced yet.** `ENFORCE_APP_CHECK = False` in
`functions/main.py`. Enforcing it before the web app registers a reCAPTCHA
Enterprise key would block every call. Phase 9 turns it on.

**D44. Functions toolchain.** Python 3.13 venv at `functions/venv` (the
CLI requires that path and the runtime version), runtime `python313`.
Non-secret params are in `functions/.env`; secrets go in Secret Manager in
production, or `functions/.secret.local` (git-ignored) for the emulator.
On macOS the Functions emulator needs `OBJC_DISABLE_INITIALIZE_FORK_SAFETY=YES`
and `no_proxy='*'`, or forked workers crash. Production (Linux) is not
affected.

**D45. Monlam quota (blocking).** As of 2026-10-09 every Monlam endpoint
(dictionary, chat, TTS) returns 402 "Project quota has expired". Until
the owner renews it, scans still find objects in English, but no new word
can be verified and no audio can be generated. Everything retries
automatically once the quota is back. After that, rerun
`seed_vocab.py`.

## Phases 7 and 8

**D46. Quest progress is written with each scan.** The scan transaction
(or its offline fallback) also updates `quests/{today}`, so quests count
the same online, offline and when queued scans catch up:
- Find N things: +1 per find. Any find counts; the app can't tell what
  room the child is in. N = the parent's daily goal (default 3).
- Learn 2 new words: +1 the first time a word is found.
- Earn 30 XP: +10 per find.

Claiming gives +10 XP, which doesn't count toward the XP quest. Quests
reset per local day; the app re-checks the date every 90 s.

**D47. Active days for the butter lamps.** `users/{uid}.activeDates`
keeps the last 14 local dates with a scan or finished lesson, updated
with the streak. The "This week" card lights those days, Monday to
Sunday.

**D48. Transactions don't race a timer (fixes D31).** The offline
fallback runs only after a transaction has failed. With a 3 s timer, a
slow transaction that later committed was counted twice; the emulator
check found it (4 hunts for 2 scans). Offline, a transaction fails fast,
so the fallback still applies at once.

**D49. Parent area.**
- Hold-to-unlock uses raw pointer events. A gesture recognizer handed a
  long hold to its long-press recognizer at 0.5 s and cancelled the
  unlock. Moving the finger (scrolling) also cancels it. Screen readers
  get a long-press action instead of a timed hold.
- Settings: child's name (not in the spec, but the Me tab shows a name),
  account linking (Google and Apple by popup on web, email with
  `linkWithCredential`; same uid, so everything is kept), daily goal 1–10
  (sets the find quest's target from the next new day), and sound on/off
  (the audio service checks it).
- Linking needs the Google, Apple and Email providers switched on in the
  Firebase console, plus Apple's service setup. Until then the parent sees
  "This sign-in method isn't switched on yet".

**D50. Each tappable is its own accessibility node.** `ToyButton`,
`Squishable`, the stat tiles, sticker slots, word cards and lamp days use
`Semantics(container: true)`. Without it, screen readers merged
neighbouring labels into one (found by the widget tests).

**D51. Backpack details.** Unverified words show English only, and
tapping them wiggles the card without playing audio. With no words yet,
a friendly line invites the child to go find something. Sticker slots
are fixed at 3 (`StickerCatalog`); the chorten is the first chest's
sticker.

## Phase 9

**D52. App Check is ready to switch on.** The app activates App Check
when built with `--dart-define=APP_CHECK_SITE_KEY` (reCAPTCHA Enterprise
on web, Play Integrity on Android, App Attest with DeviceCheck fallback on
iOS). The functions read `ENFORCE_APP_CHECK` from `functions/.env` at
deploy time. Turning it on is a console rollout, so it's an owner step:
key, watch the metrics, then enforce (`docs/yonten-dev.md`).

**D53. Local-mode recovery (closes D33).** On the next online launch,
`LocalImport` merges an earlier local-mode session into the account, then
clears `local.*`:
- lessons are replayed in order (forward only; chests grant their
  stickers);
- words go through `recordScan`, and their photos are queued for upload;
- photo records, name and settings are copied.

Quest claims made in local mode aren't carried over. Sign-in isn't
retried mid-session; the next launch handles it.

**D54. Active tab label color.** The spec's #1A8AC1 is 3.85:1 on white,
below the spec's own 4.5:1 rule (D18). The active tab label uses
`YColors.skyText` #167BAD (4.7:1), the nearest passing shade. The tile
stays spec sky blue.

**D55. Automated audits.**
- `test/accessibility_test.dart` runs Flutter's 44 px tap-target, labelled
  tap-target and 4.5:1 contrast guidelines on all five screens, and on the
  scanner result.
- `test/banned_list_test.dart` scans `lib/` for every spec §4 ban.

Both run with `flutter test`. Fixes they forced: the duplicate Scan label
is hidden from screen readers, and the active tab color (D54).

**D56. Rendering performance.**
- Every looping animation sits in its own `RepaintBoundary`.
- The paper grain draws over a boundary, so it no longer repaints whenever
  anything animates.
- `PaperGrain` keeps a fixed widget structure: before, the app remounted
  once when the texture loaded and lost its state.
- Cold start: curriculum and vocab read the Firestore cache first, so
  offline starts don't wait up to 4 s for a server timeout.

Measuring map scrolling on a mid-range Android phone needs a device; it's
listed for Phase 11.

## Phase 10

**D57. Cutover.**
- `frontend/`, `backend/`, `hardware/` and the empty root `assets/` moved
  to `legacy/`, with the old app's docs in `legacy/docs/`. Nothing in the
  repo referenced a Render deployment. If the FastAPI backend runs
  anywhere, Yonten doesn't use it.
- Hosting serves `yonten/build/web`, with long caching for assets and
  `no-cache` for `index.html`, the service worker and `main.dart.js`, plus
  `nosniff`, a referrer policy, and camera-only permissions.
- The legacy Firestore rules are removed, so anything unmatched is denied.
- `functions/.env` (non-secret params) is now tracked, overriding the
  global `.env` ignore.

**D58. PWA.** Icons are generated from Yonten's avatar on sky blue by
`tools/make_icons.py`: any-purpose at 80%, maskable at 62% (inside the
safe circle). The manifest: "Yonten: learn Tibetan", theme #2AB0EE,
background #F7F9FA, portrait, categories education and kids.

## Phase 11

**D59. Kids-app compliance in the app.**
- Parental gate: after the 1.5 s hold, a grown-up must answer a
  single-digit multiplication question (3–9 × 3–9). A wrong answer gives a
  new question. Apple's Kids Category needs a gate a child can't easily
  pass before settings, account linking and external actions.
- Parent Settings → "Your child's data":
  - **Delete all photos:** device copies, upload queue, Storage
    `users/{uid}/photos/`, photo records, and the photo links on word
    cards. Words stay.
  - **Delete everything:** all data, then the Firebase account. A linked
    account may need a recent sign-in first; the parent is told.
  - Both ask for confirmation.
- `docs/privacy-policy.md` (draft for legal review) and
  `docs/data-inventory.md` (answers for the store forms). No analytics, ad
  or tracking SDKs are in the app.

**D60. Native configuration.**
- Bundle ID and package name `org.gtpn.yonten`. The iOS Firebase app is
  registered and `firebase_options.dart` covers web, Android and iOS
  (closes D11).
- Camera and photo-library usage text, plus `INTERNET` and `CAMERA`
  permissions; the camera isn't a required feature, since the picker is
  the fallback.
- Portrait only on phones and tablets. The iPad Info.plist keeps all
  orientations, as Apple requires for multitasking; the app locks portrait
  in code.
- Launcher icons (including Android adaptive icons) and splash screens are
  generated from `tools/make_icons.py` output with
  `flutter_launcher_icons` and `flutter_native_splash`.
- **Verified:** `flutter build apk --debug` builds.
- **Not verified:** the iOS build stops because Xcode 26.6 doesn't have
  the iOS platform component (`xcodebuild -downloadPlatform iOS`, about
  8 GB). Installing it is left to the owner. CocoaPods is installed, and
  the Swift packages resolve.

**D61. CI.** `.github/workflows/ci.yml` runs the app (analyze, test, web
build), functions (pytest) and rules (emulator) checks on every push and
PR. On `v*` tags it also builds an Android APK and an unsigned iOS build.
Release signing, TestFlight and Play upload need the owner's store
accounts. The workflow hasn't run yet; its first push will tell.

## Phase 12a: word activities

**D62. Owner-verified sample words.** The owner, a fluent speaker,
confirmed ཀུ་ཤུ = apple and ཆུ = water on 2026-10-09. Both are
`verified: true, source: "owner"` in `vocab_seed.json` (a speaker's
confirmation counts under D36). `seed_vocab.py` keeps an owner-verified
word verified, whatever the dictionary says. They are the two sample
words for the activities, and "Load demo" puts them in the Backpack. The
Firestore catalog changes only when the owner re-runs `seed_vocab.py`.

**D63. Tracing scores shape, not stroke order.** There's no stroke-order
data for Tibetan, so none is invented: any order and direction is fine.
- **Target:** `TraceTarget` lays out the word or letter in Jomolhari. The
  same `paint` draws the light ghost on screen and the scoring mask
  offscreen (`Picture.toImage`, half resolution), so they can't disagree.
- **Precomputed per target:** an exact distance field to the glyph, its
  Zhang–Suen skeleton, and its median stroke width.
- **Coverage:** the share of the skeleton within 0.9 stroke widths of the
  ink's center line.
- **Precision:** the share of the ink within half an ink width plus 0.3
  stroke widths of the glyph.
- **Why averages aren't enough:** similar letters share most of their
  shape (ཁ drawn on ཀ covered 76%). So the longest untraced part and the
  longest stray run, both in stroke widths, also limit the stars.
- **Stars:**
  - 3: coverage ≥ 0.9, precision ≥ 0.85, gap ≤ 0.5, stray ≤ 1.
  - 2: coverage ≥ 0.7, precision ≥ 0.6, gap ≤ 1, stray ≤ 1.5.
  - 1 otherwise ("Let's try once more!", with blue dots on the untraced
    parts). Never red, never "wrong".
- **Tuning:** against 16 letters. A careful trace and a wobble of 0.6
  stroke widths get 3 stars; a full-pad scribble and half a trace get 1.
  Of 240 wrong-letter pairs, 8 still pass. These are near-twins in
  Jomolhari (པ/བ, ཏ/ཉ, ཕ/བ…), where one letter is the other plus or
  minus a few pixels. Shape coverage at a child's tolerance can't tell
  them apart. The dotted guide still shows any missing part.
- **Input:** one pointer at a time. Second touches and palm-sized
  contacts are ignored, and once a stylus is seen, plain touches are
  treated as a resting hand. Points are resampled every 2.5 px with light
  smoothing; faster lines draw up to 30% thinner.
- **No loops while tracing:** Yonten appears only in the result panel.
- **Letters:** `TraceScreen(text: 'ཀ', letter: true)` works for single
  letters. It isn't wired to the map yet (follow-up).

**D64. Sentences.** `sentences/{id}` holds `{wordId, english, tibetan,
approved, source, word?, audioUrl?}`.
- Clients can read a sentence only if `approved == true`, so queries must
  filter on it. They can never write. Covered by rules tests.
- `sentences_seed.json` is bundled as the offline source and uploaded by
  `seed_sentences.py`. Because it ships inside the app, it may not hold
  unapproved Tibetan. The script, pytest and a Flutter test all check
  this.
- Approved entries need `source: "owner"`, a verified word, and that word
  appearing exactly once (optional `word` gives the form used in the
  sentence).
- The file has no sentences yet: the owner hasn't sent the two sample
  sentences, and none were made up. "Learn a sentence" shows only for a
  word with at least one approved sentence.
- **Fill in the blank:** three Tibetan choices (the word, then other
  verified words from the Backpack, the catalog, then letters). A wrong
  pick says "Try another one!" and greys that choice; a right pick
  celebrates.

**D65. Word page.** Tapping a Backpack card opens `/word/:id`
(full screen, close ×) instead of playing audio (revises D51). The page
shows the child's photo (D37), and Tibetan, the speaker and the
activities only for a verified word. An unverified word shows English
and "We'll learn this one in Tibetan soon!".

**D66. Speakers play Monlam audio only.**
- `AudioService` returns `played`, `notReady` or `soundOff`.
- A speaker looks muted until a stored Monlam URL is known. A tap still
  asks the server (`get_word_audio` / `get_sentence_audio`) and otherwise
  shows "Sound is coming soon". There is no browser TTS or other voice,
  so audio starts working as soon as the Monlam key has quota, with no
  app change.
- `get_sentence_audio` never stores the silent stub that `get_word_audio`
  uses on a keyless emulator. Without Monlam it answers "unavailable".

**D67. Activity XP.** `recordActivity(id)` on both repositories gives
+10 XP the first time each activity (`trace:{wordId}`,
`sentence:{sentenceId}`) is done on a local day. It also marks the day
active (streak and lamps) and adds to the XP quest, like a scan. The
day's ids are kept in `users/{uid}/activities/{date}` (owner-only) or
`local.activities.{date}`. The Firestore version uses a transaction, with
the same cache-based fallback offline (D48). Activity XP earned in local
mode isn't carried over by `LocalImport` (like quest claims, D53).

**D68. Every Backpack starts with the sample words.** At the owner's
request, apple (ཀུ་ཤུ) and water (ཆུ) are added to each child's Backpack
on first launch, so the word page and activities can be tried before the
first scan.
- The words come from the bundled starter list, where the owner verified
  them (D62). The Firestore catalog may not be re-seeded yet.
- Each word is added only if the child doesn't have it, and gives no XP,
  stats or quest progress. Sample cards have no photo, so they show the
  plain paper tile (D37).
- It happens once per child (`samples.added.{uid}` on the device). Words
  the child or a parent removes aren't added back. On Firestore it uses a
  transaction; offline it waits for the next sync rather than risk
  overwriting a found word.

## Common-word catalog

**D69. 2,000 common words, translated by Monlam ahead of time.**
- **List:** `functions/data/common_words.tsv` holds 2,000 everyday English
  words in 34 categories (kitchen, food, home, animals, Tibetan culture,
  colors, actions and more). The categories are for the planned Gallery.
  English only; nothing in it is Tibetan.
- **Translation:** `functions/translate_vocab.py` translates each word
  with Monlam and saves progress in `data/vocab_translations.json`, so it
  can resume. `--upload` then writes the words to Firestore `vocab`.
  Scans look in the catalog first and call Monlam only for words it
  doesn't have, so each word costs Monlam once.
- **Lookup (`MonlamClient.lookup_detail`):** dictionary `suggestions`
  finds every exact sense, then their entries are fetched. With one
  meaning, it's used directly. With several, Melong picks one of the
  dictionary's own entries, and its answer must be one of them. With no
  entry, Melong translates. This makes 2–7 calls a word instead of up to
  10, and the dictionary's top `search` hit (often the wrong sense: pen as
  a fence, table as a chart) is no longer trusted on its own.
- **Headwords:** `headword()` takes the main word out of an entry,
  dropping part-of-speech tags, list markers (ཀཿ ཁཿ), notes in brackets
  and synonyms.
- **Chat model is `melong-2.5`** (`MONLAM_CHAT_MODEL` overrides it). The
  old `melong` model returned a 404 for every request on 2026-10-10,
  including the docs' own example; `melong-2.5` answers at about $0.0004
  a call. If Melong is down, words with several meanings keep the
  dictionary's first meaning (`dictionary_unpicked`) and words with no
  entry wait (`llm_pending`). Re-running the script redoes both. Replies
  may be JSON or just the word; both are accepted.
- **Review report:** `data/review_report.tsv` lists every Melong
  translation, doubtful pick and pending word for the owner, who fixes
  them in Firestore.
- **What's stored:** each word records `source`, `translatedBy`,
  `needsReview` and `dictionaryCandidates`. Dictionary words are
  `verified: true` (D36). Melong translations are stored `verified:
  false` for now. Showing them to children, as the owner wants, changes
  D36 and AGENTS.md, and comes with the scan and Gallery rework.
- **Upload safety:** it never overwrites an owner-set word (apple, water)
  or an existing audio URL.
- **No audio yet:** `get_word_audio` makes each word's audio the first
  time it's played, so the quota goes on translation first.

**D70. Example sentences for the common words, by Melong.**
- **Context first:** `functions/data/word_context.tsv` says which meaning
  of each English word we mean. 105 words with several meanings get a
  specific note (basketball: the game; boots: footwear; August: the
  month); the rest use their category. English only; the owner can edit
  it.
- **Generation:** `functions/generate_sentences.py` gives Melong 2.5 the
  English word, its meaning and our Tibetan word. Melong checks that the
  Tibetan fits that meaning (suggesting a better word if not) and writes
  two very short sentences for 4–8-year-olds, each with an English
  translation. Gemini isn't involved.
- **Checks:** a sentence is kept only if it uses the word exactly once
  (verbs and describing words may drop their པ/བ/པོ suffix), is Tibetan
  script only, is short, and has English.
  When the word is flagged, the old word must not appear. Failures are
  retried once with the problem explained.
- **Self-corrections:** Melong sometimes corrects itself mid-reply; its
  last complete JSON answer is used.
- **Sentence style (owner's request):** picture-book sentences of 2–5
  words ("I like apples." "Let's eat an apple." "This is water."), at
  most 40 characters.
- **Corrections (owner's request):** when Melong says our Tibetan isn't
  the everyday word, its word replaces ours in
  `data/vocab_translations.json` (`method: melong_corrected`). The old
  word stays in `previous_tibetan`, and the word is flagged for review.
- **Results** go to `data/sentences_generated.json`, with status `ok`,
  `corrected` or `failed`.
- **Nothing is shown to children yet.** Under the current rule a
  sentence needs `approved: true` from a person (AGENTS.md). Showing
  Melong sentences directly, as the owner plans, changes that rule
  together with the scan and Gallery rework.

**D71. Photo quality for iPad.** Most users will be on iPad, where the
word page shows a photo at about 800–1,000 pixels. Photos stay at most
1024 px, now at JPEG quality 80 (was 82): about 120–250 KB each, sharp
on iPad. A smaller grid copy and deleting unmatched photos after 30 days
were proposed to the owner, but not done yet.

**D72. Clearing the legacy app's service worker.** The old React app
(`learnwithyak`) was a PWA with a vite-plugin-pwa service worker at
`/sw.js`. After Yonten replaced it on Hosting, browsers that had opened
the old site kept showing it from that cache. `yonten/web/sw.js` is a
clean-up worker: browsers re-check `/sw.js`, install this version, and
it deletes the non-Flutter caches, unregisters itself and reloads open
tabs. `/registerSW.js` is a no-op. Both are served with `no-cache`.

## Scan-first Yonten

**D73. The map is gone; the Gallery is the home screen.** The owner
dropped the Duolingo-style learning path from Yonten to build it as a
separate app.
- **Archive:** the map screen, its widgets and tests moved to
  `archive/learning-path/` (outside the build, with a README listing the
  data pieces still inside Yonten: curriculum, lesson progress, chest
  stickers). The Backpack's sticker row went with it.
- **Tabs:** Gallery | Backpack | [Scan] | Quests | Me. The Gallery shows
  the 34 catalog categories; a category lists its words, ticking the ones
  in the Backpack; a word opens its word page.
- **Word pages for any catalog word:** a word not yet found has no photo
  (a plain tile and "Find one and scan it to add your photo!", D37) but
  can be heard and traced.
- **Catalog bundled offline:** the catalog ships as
  `assets/data/catalog.json` (`translate_vocab.py --export-catalog`),
  and Firestore `vocab` updates it when online.
- **Renames:** the developer screen moved from `/gallery` to `/dev`.
- **Gallery tab icon:** the drawn book glyph; there's no image-pack art
  for it.
- **Contrast:** the inactive tab label colour is now #646E7D. The spec's
  #6B7685 measured 4.42–4.46:1 over the paper grain, below the 4.5:1
  rule.

**D74. Melong's Tibetan is shown to children (owner's decision, revises
D36).**
- **What may be shown:** Tibetan from Monlam's dictionary, Monlam's Melong
  LLM, the owner, a fluent speaker or the alphabet. Melong words carry
  `needsReview: true`, and the owner fixes them in Firestore. Gemini still
  only names objects; Tibetan from anywhere else is blanked on the
  server.
- **Lookup order:** catalog, then dictionary, then Melong. When the
  dictionary has nothing, Melong gives its best everyday word instead of
  "not sure".
- **Missing words:** a word with no Tibetan anywhere is looked up live by
  `lookup_word` (and by `get_word_audio` before making audio), saved to
  `vocab`, and voiced by Monlam TTS. Each word costs Monlam once.
- **AGENTS.md and docs:** updated to this rule.
- **Not changed yet:** Melong's example sentences still need
  `approved: true` before a child sees them (D64, D70).
- **Catalog filled:** the 146 catalog words with no Tibetan were
  re-translated under this rule, so all 2,000 now have Tibetan (961 from
  Melong).
- **Parsing:** Melong sometimes sends a corrected second answer in the
  same reply; `monlam.last_json` takes its last one for both words and
  sentences.
- **Tested live on 2026-10-10:** "peeler" → པགས་བཤུ (Melong, flagged),
  with Monlam audio stored at `audio/peeler.wav`.

**D75. Cheaper Gemini scans.** The owner saw about 0.7 ₹ for 5 scans.
Measured on `gemini-3.8-flash` with one photo:
- **Before:** about 1,500 tokens a scan (1,265 photo + ~200 thinking +
  ~40 answer). The photo at full detail and default thinking were the
  cost; the prompt and answer are tiny.
- **Now:** photo detail "low" and thinking "low", about 550 tokens (455
  photo + ~75 thinking + ~25 answer), roughly 63% cheaper, with the same
  answer and confidence. Thinking can't be switched off entirely on this
  model ("minimal" is rejected).
- **Settings:** `GEMINI_MEDIA_RESOLUTION` and `GEMINI_THINKING_LEVEL` in
  `functions/.env`. A model that rejects them (HTTP 400) is asked again
  without them, so a scan never fails over a setting.
- **Watch:** recognition on cluttered real photos. If it slips, "medium"
  detail (~930 tokens) is the middle step.

**D76. Sign in, guest, the child's name, and other owner requests.**
- **Welcome screen:** shown whenever nobody is signed in: sign in with
  Google or email, or play as a guest (anonymous). The old start signed
  everyone in anonymously.
- **Fresh state per account:** `YontenRoot` follows the signed-in user and
  gives each account a fresh app state (a new ProviderScope), so one child
  never sees another's words.
- **Sign out:** in Parent Settings → Account, behind the parental gate,
  with an in-page confirmation (guests are told their words will be
  lost). It clears this device's cached profile and the scan and photo
  queues before signing out.
- **Sign-in methods:** Google is switched on in Firebase. Email/password
  must be switched on in the console (Authentication → Sign-in method).
- **Name:** after sign-in or guest, the child is asked their name once
  (`UserProfile.hasName`; "Explorer" means unset). The Me tab shows it,
  and the ribbon says "Level N".
- **Me:** "Lessons Done" is removed; three stat tiles remain. A "Put
  Yonten on your home screen" guide covers iPad/iPhone Safari and Android
  Chrome.
- **Backpack:** no sample words (revises D68). Apple and water are taken
  out once from Backpacks that got them, unless they have the child's
  photo.
- **Scanner:**
  - after the shutter, the viewfinder pauses on the photo just taken;
  - Yonten cycles the earlier app's lines ("Looking closely…", "Hmm… what
    did we find?", "Finding the Tibetan word…"), as text, so it also runs
    under reduced motion;
  - the prompt is "Point, snap, and discover a word!" (was "What's in
    your kitchen?"), and Yonten says "Find something to snap!";
  - the quest is "Find N things".
- **Gallery:** never lists a word without Tibetan.

**D77. Audio plays for the word you tapped; learning straight from a
scan.**
- **The bug:** the first play of a word asks Monlam to make its audio,
  which takes a few seconds. If the child moved to another word
  meanwhile, the late reply played over it.
- **Latest tap wins:** every play or stop takes a new ticket, and a sound
  that arrives after a newer tap isn't played. Leaving a word page or a
  Gallery list stops its sound.
- **One request per word:** a second tap while a word's audio is being
  made waits for the same request instead of starting another.
- **Speaker buttons are always tappable** (no more muted look). While the
  sound is being made, the button shows "Making the sound…" (a toast in
  list tiles) and plays as soon as it's ready. "Sound is coming soon"
  shows only if Monlam can't make it right now.
- **Gallery lists:** every word in a category has its own speaker button.
- **After a scan:** tapping the result card, or its "Learn this word"
  button, opens the word page (`/word/:id?from=scan`) with "Back to
  camera". The word page opened any other way has no camera button.

**D78. yonten.web.app.** A second Hosting site, `yonten`, was created in
the `tashi-learn` project on 2026-10-10 at the owner's request.
- **Both sites serve the same build** (`firebase.json` lists both).
  `tashi-learn.web.app` keeps working, because browser data, including a
  guest's account, belongs to the address it was made on.
- **Shared address:** the home-screen guide in Me now says
  yonten.web.app.
- **Google sign-in:** Firebase Auth only allows sign-in from listed
  domains. `yonten.web.app` must be added under Authentication → Settings
  → Authorized domains (an owner step in the console).

**D79. Terms, Privacy Policy and a beta notice.** Added on 2026-10-14 at
the owner's request.
- **The text:** `yonten/assets/legal/terms.md` and `privacy.md` are the
  one copy, shown in the app and at yonten.web.app/terms and /privacy
  (public, no sign-in, for the store listings). `docs/privacy-policy.md`
  moved there. The operator is Tenzin Jampa, an individual, until a
  nonprofit takes over. Contact: jampa2and22@gmail.com. Still needs a
  lawyer's review (Phase 11).
- **Beta notice for grown-ups:** before sign-in on a device's first open.
  It says the app is a test version, that Gemini can name objects wrongly,
  and that Melong words may be wrong until a fluent speaker checks them.
  "I understand" accepts the Terms and Privacy Policy. It shows again when
  `betaNoticeVersion` goes up. Reopen it from Me: "About this beta".
- **Not claimed yet:** the 60-scans-an-hour cap isn't built, so neither
  document mentions it. Add it when it ships.

**D80. Chat model is `melong-2.8` (revises D69).** On 2026-12-21 Monlam
answered 404 for `melong-2.5` ("no longer available, please use
melong-2.8"), so scans could no longer pick between dictionary meanings or
translate a word the dictionary doesn't have. `melong-2.8` answers in the
same format. The local Monlam key was also replaced, because the old one
had no dictionary credits left. Production needs the new key in Secret
Manager and a functions deploy.

## Phase 13: soft launch

The plan: a few families test Yonten, parents review words while using it,
and the owner (later a hired reviewer) handles their reports at `/admin`.

**D81. Nothing a client sends goes into the shared word list.** `vocab` is
shared by every child, but `lookup_word` and `get_word_audio` used to save
the English text the app sent, so any guest could add a word.
- They now take only a word id, always cleaned with `normalize_key`, so an
  id can't reach another file (a crafted one could replace a sentence's
  sound).
- The word must already exist, from a scan or our 2,000-word catalog.
  Anything else is "not found".
- The functions now ship with the catalog (`functions/catalog.py` reads
  `data/vocab_translations.json`), so a Gallery word always gets the Tibetan
  and sound shown on screen, even if the catalog was never uploaded, and
  costs no Monlam lookup.
- A word saved without Tibetan while Monlam was down is looked up again on
  the next scan. Before, it stayed blank.
- `/dev` is left out of release builds: it can wipe a child's data.
- The review report now also lists the 694 words where Melong replaced the
  dictionary's word. It covers all 961 words that need a person.

**D82. Daily limits.** Set in `functions/.env`, counted in `usage/{day}`
(India time) inside a transaction, before Gemini is called.
- **Scans:** 60 per account and 300 for everyone. At about 0.05 ₹ a scan,
  that's at most 15 ₹ a day. The total matters most, because guest accounts
  are free to make. This replaces the 60-an-hour idea in D79.
- **Monlam calls started by the app:** 300 per account, 3,000 in total.
- **Pause switch:** `system/config.scanningOn`, for the admin page.
- **At the limit** the app says "Yonten needs a rest. Come back tomorrow!".
  Scans already waiting in the offline queue stay there.
- **Paying twice:** the app used to give up after 45 s while the server ran
  for 60 s, then queue the same photo again. It now waits 70 s.

**D83. Unsafe photos are never uploaded (changes D37).** A photo used to
upload while Gemini was still looking at it, so a photo of a face was kept
in the cloud. Now a photo is uploaded only after its scan has checked it.
One that isn't kid-safe is deleted from the device too, with no record.
Photos Yonten is simply unsure about are still kept, as D37 says. A photo
taken while Yonten is resting isn't kept, because nobody checked it.

**D84. Word list and legal pages always refresh.** Hosting told browsers to
keep everything under `assets/` for 30 days, so a corrected catalog or
privacy policy could take a month to arrive. Those two folders are now
re-checked on every open.
