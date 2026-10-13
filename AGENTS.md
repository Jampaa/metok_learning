# Agent Notes

This repo is **Yonten**, a Flutter + Firebase app. The spec is in
`docs/yonten-spec.md`, and the work is split into phases in
`docs/yonten-phases.md`. `DECISIONS.md` records every place where we
deliberately depart from the spec.

| Path | What |
|---|---|
| `yonten/` | Flutter app (web PWA now, iOS/Android from the same code) |
| `functions/` | Python Cloud Functions (Gemini, Monlam) and seed scripts |
| `firebase/` | Security rules and their tests |
| `legacy/` | Retired React + FastAPI app. Don't build on it. |

Before changing anything, read:

- `docs/architecture.md`: the AI-discovers / dictionary-teaches /
  Monlam-speaks principle. Never wire Gemini directly to a "speak this
  word" action, and never let a component invent a Tibetan translation.
- `docs/yonten-dev.md`: every command (run, test, emulators, seed, deploy).
- Firestore shape: spec §7, as amended by `DECISIONS.md`.
- `docs/yonten-spec.md` §4: Yonten's design tokens live only in
  `yonten/lib/theme/`. Don't hardcode colors or fonts in widgets.

## Workflow

- Work one phase at a time. Tick the phase's checkboxes in
  `docs/yonten-phases.md` when it's done.
- The repo owner makes all git commits. Agents don't commit.

## Non-negotiables

- Tibetan shown to a user comes only from Monlam (its dictionary, or its
  Melong LLM when the dictionary has nothing), the owner or a fluent
  speaker, or the alphabet (DECISIONS.md D74, revising D36). Melong words
  are shown but flagged `needsReview` for the owner. Don't "fill in"
  translations yourself, and never show Tibetan from Gemini.
- Gemini only identifies objects (English name, confidence, kid_safe).
  Tibetan comes from the vocab catalog, then Monlam's dictionary, then
  Melong (DECISIONS.md D74).
- Every photo the child takes is kept, and a word's flash card shows only
  the child's own photo of it, never drawn art (D37).
- Gemini-drafted sentences are never shown to a child until a human sets
  `approved: true` in Firestore.
- No Gemini, Monlam or Firebase Admin secret ever goes in `yonten/`.
  Secrets live only in Cloud Functions secrets (or the git-ignored
  `functions/.secret.local` for the emulator).
- Every feature that depends on an unconfigured external service
  (Firebase, Functions, Monlam, camera) must degrade to a working local
  fallback rather than break the screen.
- Small, incremental changes. The app must always build before a change
  counts as done:
  - `flutter analyze && flutter test && flutter build web` in `yonten/`
  - `venv/bin/python -m pytest -q tests` in `functions/`
  - `npm test` in `firebase/tests` when rules change
