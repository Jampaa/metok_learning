# Architecture

## Principle

```
AI DISCOVERS       Gemini Flash names the object in English, with confidence
                   and a kid-safe flag. Never Tibetan.
DICTIONARY TEACHES The vocab catalog (2,000 common words), then Monlam's
                   English–Tibetan dictionary, then Monlam's Melong LLM
                   when the dictionary has nothing, supplies the Tibetan
                   word. Melong words are shown, flagged for review (D74).
MONLAM SPEAKS      Audio is generated once per word with Monlam TTS, stored
                   in Cloud Storage, and only ever played back from there.
CACHE REMEMBERS    Firestore (offline persistence) and Hive on the device.
GAME MOTIVATES     Treasure map, stickers, quests, streak lamps, XP.
```

A Melong translation (when the dictionary has no entry) is shown to the
child and stored with `needsReview: true` for the owner to check. Tibetan
from anywhere other than Monlam, the owner or the alphabet is blanked on
the server (DECISIONS.md D74).

## Request flow

```
Flutter app (yonten/)
  Firebase Auth          welcome screen: Google, email or guest
                         (anonymous); a guest can link an account later
                         (same uid); sign out in Parent Settings (D76)
  Firestore              users/{uid} + words, stickers, quests, activities,
                         photos (owner-only); curriculum, vocab (read-only);
                         sentences (read-only, approved only, D64)
  Cloud Storage          users/{uid}/photos/*.jpg (every photo the child
                         takes, D37); audio/*.wav (public read)
  Hive                   instant cold start: profile cache, audio URLs,
                         photo bytes, offline scan and upload queues
  callable identify_object (functions/main.py, pipeline.py)
      Gemini -> vocab catalog -> Monlam dictionary -> (Monlam LLM, unverified)
      -> Monlam TTS for verified words -> {status: found | retry}
  callable get_word_audio  vocab/{id}.audioUrl, generating it once
  callable get_sentence_audio  sentences/{id}.audioUrl for an approved
                         sentence, Monlam only (D66)
  callable lookup_word   a Gallery word with no Tibetan: catalog, then
                         Monlam dictionary, then Melong; saved (D74)
```

No server to run: Cloud Functions hold the Gemini and Monlam keys as
secrets. The app never holds a secret.

## Offline and fallbacks

| Situation | What happens |
|---|---|
| Cold start, no connection | Hive profile and the Firestore cache draw the app at once; curriculum reads the cache first, then the bundled `curriculum.json` |
| Firebase or sign-in unavailable at startup | Local mode: everything is saved on the device and merged into the account on a later online launch (D53) |
| Scan while offline, or function unreachable | Photo kept on the device; scan queued ("Yonten will check this when we're back online") and retried at startup and every 90 s |
| Transaction can't reach the server | Same change written as a forward-only merge from the cache (D31, D48) |
| Photo upload fails | Queued and retried; cards show the device copy meanwhile |
| Monlam down or out of quota | Finds still count in English; no Tibetan or audio until verified |
| No Monlam audio for a word or sentence yet | Speaker button looks muted; a tap asks the server again, then says "Sound is coming soon". Never another voice (D66) |
| Word activities offline | Tracing is scored on the device; sentences come from the bundled `sentences_seed.json` |
| No camera or permission | System photo picker |
| Reduced motion (OS setting or gallery toggle) | Every loop stops; sequences jump to their end |

## Child privacy

At the owner's request, every photo a child takes is kept (D37): on the
device, at `users/{uid}/photos/{photoId}.jpg` (owner-only, images up to
2 MB), and as a record in `users/{uid}/photos`. A word's card shows only the
child's own photo. Gemini sees a photo only during `identify_object`, and
the function doesn't store it. Parents can delete the photos, or all the
child's data, from Parent Settings (Phase 11). See `yonten/assets/legal/privacy.md`.

## Security

`firebase/firestore.rules` and `firebase/storage.rules`, tested by
`firebase/tests` against the emulators:
- every `users/{uid}/**` path is owner-only;
- completed lessons can only grow;
- curriculum and vocab are read-only;
- sentences are read-only, and readable only once approved;
- audio is public to read but never client-writable.

App Check is wired in the app and the functions, and is switched on with a
reCAPTCHA Enterprise key (D52).

The old app's architecture is in `legacy/docs/architecture-legacy-app.md`.
