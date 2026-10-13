# Yonten: developer commands

## Run the app

```sh
cd yonten
flutter run -d chrome --web-port 8080                    # production Firebase (tashi-learn)
flutter run -d chrome --web-port 8080 --dart-define=USE_EMULATORS=true   # local emulators
```

The developer gallery is at `http://localhost:8080/#/gallery`. It shows
where data comes from (Firestore or local) and has buttons to complete the
current lesson, load the spec's demo state, or start over.

## Checks

| What | Command |
|---|---|
| Lint, unit and widget tests | `cd yonten && flutter analyze && flutter test` |
| Web build | `cd yonten && flutter build web` |
| Security rules | `cd firebase/tests && npm install && npm test` |
| Cloud Functions unit tests | `cd functions && venv/bin/python -m pytest -q tests` |
| Real Firestore code against the emulators | see "Emulator smoke check" below |

The emulators need **Java 21** (`brew install openjdk@21`). Before any
`firebase emulators:*` command, run
`export PATH="/opt/homebrew/opt/openjdk@21/bin:$PATH"`.

## Emulators

Ports are in `firebase.json`:

| Service | Port |
|---|---|
| Auth | 9099 |
| Firestore | 8085 (8080 is Flutter's web port) |
| Storage | 9199 |
| Emulator UI | 4000 |

| Functions | 5001 |

```sh
# macOS: these two variables stop the Python Functions emulator crashing (D44)
export OBJC_DISABLE_INITIALIZE_FORK_SAFETY=YES no_proxy='*'
firebase emulators:start --only auth,firestore,storage,functions --project tashi-learn
functions/venv/bin/python -I functions/seed_curriculum.py --emulator
functions/venv/bin/python -I functions/seed_vocab.py --emulator
functions/venv/bin/python -I functions/seed_sentences.py --emulator
```

The Functions emulator reads secrets from `functions/.secret.local`
(git-ignored):

```
GEMINI_API_KEY=...
MONLAM_API_KEY=...
```

Run the app against all emulators (real Gemini, local everything else):
`flutter run -d chrome --dart-define=USE_EMULATORS=true`. To demo scanning
with no backend at all, add `--dart-define=VISION_MOCK=true`.

### Emulator smoke check

`yonten/integration/emulator_check.dart` runs the real repositories in
Chrome against the emulators. It checks sign-in, curriculum read,
lessons, chest sticker, scans, XP and streak, plus server rule rejections
and the offline fallback. Every line should say PASS.

```sh
cd yonten && flutter run -d chrome --web-port 8081 -t integration/emulator_check.dart
```

## Seed data

`yonten/assets/data/curriculum.json`, `vocab_seed.json` and
`sentences_seed.json` are the single source of truth. The app bundles them
as its offline fallback, and the seed scripts upload them.

Common-word catalog (D69): 2,000 English words with categories in
`functions/data/common_words.tsv`, translated by Monlam into
`functions/data/vocab_translations.json` (resumable), then uploaded:

```sh
functions/venv/bin/python -I functions/translate_vocab.py --limit 20   # trial
functions/venv/bin/python -I functions/translate_vocab.py              # all; re-run to resume or redo pending words
functions/venv/bin/python -I functions/translate_vocab.py --report     # rewrite data/review_report.tsv
functions/venv/bin/python -I functions/translate_vocab.py --upload --project tashi-learn
```

`--upload` needs a Firebase Admin key at `functions/service-account.json`
(git-ignored; Firebase console > Project settings > Service accounts >
Generate new private key), or `GOOGLE_APPLICATION_CREDENTIALS`.

Sentences (D64): add one only with Tibetan from the owner or a fluent
speaker, as `{"id", "wordId", "english", "tibetan", "approved": true,
"source": "owner"}` (plus `"word"` if the word is written differently in
the sentence). `seed_sentences.py --dry-run` checks the file; the app and
pytest check it too.

```sh
/opt/homebrew/bin/python3.13 -m venv functions/venv && functions/venv/bin/pip install -r functions/requirements.txt pytest
functions/venv/bin/python -I functions/seed_curriculum.py --dry-run
GOOGLE_APPLICATION_CREDENTIALS=key.json functions/venv/bin/python -I functions/seed_curriculum.py --project tashi-learn
```

## Deploy functions (needs the Blaze plan)

```sh
firebase functions:secrets:set GEMINI_API_KEY --project tashi-learn
firebase functions:secrets:set MONLAM_API_KEY --project tashi-learn
firebase deploy --only functions --project tashi-learn
GOOGLE_APPLICATION_CREDENTIALS=key.json functions/venv/bin/python -I functions/seed_vocab.py --project tashi-learn
GOOGLE_APPLICATION_CREDENTIALS=key.json functions/venv/bin/python -I functions/seed_sentences.py --project tashi-learn
```

Once the Monlam key has quota, speaker buttons start working with no app
change: `get_word_audio` and `get_sentence_audio` generate each file on
first tap. Re-running the seed scripts pre-generates them.

## Deploy the web app (Firebase Hosting)

```sh
cd yonten && flutter build web --release && cd ..
firebase deploy --only hosting --project tashi-learn
```

Hosting serves `yonten/build/web` on two sites in the `tashi-learn`
project: **https://yonten.web.app** (the address to share) and the
original https://tashi-learn.web.app. `firebase deploy --only hosting`
updates both; `--only hosting:yonten` updates just one (D78). Images, fonts and the renderer are
cached long-term; `index.html`, the service worker and `main.dart.js`
always revalidate, so updates reach children on their next open.

## App Check (D52)

1. Google Cloud console: create a reCAPTCHA Enterprise key for the
   Hosting domains, then register it under App Check in the Firebase
   console for the web app. Register Play Integrity and App Attest for the
   Android and iOS apps (Phase 11).
2. Build with the key, which is public, not a secret:
   `flutter build web --release --dart-define=APP_CHECK_SITE_KEY=<key>`,
   then deploy Hosting.
3. Watch the App Check metrics in the console for a few days, until
   nearly all requests are verified.
4. Enforce: switch on enforcement for Firestore and Storage in the console,
   set `ENFORCE_APP_CHECK=true` in `functions/.env`, and redeploy the
   functions.

## Deploy rules

Only after the rules tests pass. The legacy app's rules are gone, so
deploy these together with Hosting.

```sh
firebase deploy --only firestore:rules,storage --project tashi-learn
```
