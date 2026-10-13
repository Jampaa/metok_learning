# Legacy app (retired)

The original "Tashi's Tibetan Adventure" app, kept for reference after the
Phase 10 cutover to Yonten (`../yonten`, `../functions`):

- `frontend/`: React + Vite web app
- `backend/`: FastAPI server (Gemini + Monlam). Its Gemini and Monlam code
  was ported to `../functions/`.
- `hardware/`: ESP32 NFC toy
- `docs/`: the old app's API, database, design and game docs

Nothing in Yonten depends on this folder. Firebase Hosting now serves
`yonten/build/web`. If the FastAPI backend is still deployed anywhere
(e.g. Render), it can be shut down. Yonten never calls it.
