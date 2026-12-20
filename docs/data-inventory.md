# Data inventory

The source of truth for the privacy policy (`yonten/assets/legal/privacy.md`, shown in the app and at yonten.web.app/privacy),
Apple's App Privacy details and Google Play's Data safety form. Update it
whenever the app starts storing something new.

| Data | Collected | Linked to the child's account | Used for tracking | Purpose | Storage | Deletion |
|---|---|---|---|---|---|---|
| Anonymous user ID | Always | Yes | No | App functionality | Firebase Auth | Parent Settings → Delete everything |
| Progress, words, stickers, quests, word activities done each day, streak, XP, active days | Always | Yes | No | App functionality | Firestore `users/{uid}/**` | Delete everything |
| Photos (JPEG, at most 1024 px) | Every shutter press | Yes | No | App functionality: object recognition, word cards | Device (Hive), Storage `users/{uid}/photos/`, records in Firestore | Delete all photos, or Delete everything |
| Child's first name (optional) | If a parent types it | Yes | No | App functionality | Firestore | Delete everything, or edit it |
| Parent email (optional) | If a parent links email or Google/Apple | Yes | No | Account restore | Firebase Auth | Delete everything (needs a recent sign-in) |
| Settings | Always | Yes | No | App functionality | Firestore, device | Delete everything |
| Word audio | Not personal | No | No | Playback | Storage `audio/` (shared) | n/a |
| Crash, analytics, ad IDs | **Not collected** | | | | | |

## Store form answers

**Apple App Privacy**
- Data used to track you: none.
- Data linked to you:
  - Photos (App Functionality)
  - User Content: progress (App Functionality)
  - Identifiers: User ID (App Functionality)
  - Contact Info: email, optional (App Functionality)
- Kids Category: no third-party analytics or advertising. Parental gate
  before Parent Settings (hold, then a multiplication question).

**Google Play Data safety**
- Collected:
  - Photos (app functionality, not shared)
  - App activity (app functionality)
  - Personal info: name and email, optional (account management)
- Encrypted in transit: yes.
- Users can request deletion: yes, in the app.
- Families policy: no ads SDKs, and Gemini is used only server-side.

## Processors

| Processor | What it receives |
|---|---|
| Google Firebase / Cloud | All of the above |
| Google Gemini API | One photo per scan, via Cloud Functions; not stored by us |
| Monlam AI | English and Tibetan words only (dictionary, Melong, TTS) |
