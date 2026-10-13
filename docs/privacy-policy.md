# Yonten privacy policy (DRAFT)

> **Draft for legal review before release.** Fill in the bracketed items.
> Have someone familiar with COPPA (US), GDPR-K (EU/UK) and the Apple Kids
> Category and Google Play Families rules check it. Keep it in sync with
> `docs/data-inventory.md`.

Last updated: [date]

Yonten is a Tibetan-learning app for children aged 4 to 8, made by
[organisation name] ("we"). This policy explains what Yonten collects, why,
and how you, the parent or guardian, stay in control.

## The short version

- Yonten has no ads, no tracking, and no third-party analytics.
- Your child doesn't need to give us a name, an email or any contact
  details to play.
- **Yonten keeps the photos your child takes**, so each word card shows
  your child's own picture. Only your child's account can see them. You
  can delete them at any time.
- You can delete everything, including the account, from Parent Settings.

## What we collect

| What | Why | Where it's kept |
|---|---|---|
| A random account ID, created automatically | To save your child's progress | Google Firebase |
| Learning progress: lessons, words found, stickers, quests, streak, XP | To show the map, Backpack and rewards | Google Firebase (Firestore) |
| **Photos your child takes in the app** | To recognise the object, and to show your child's own photo on the word's card | On the device, and in Google Cloud Storage, private to your child's account |
| A name you type in Parent Settings (optional) | Shown on the Me screen | Google Firebase |
| Your email address, only if you link an account (optional) | So you can restore progress on another device | Google Firebase Authentication |
| Settings (sound, daily goal) | To remember your choices | On the device and in Google Firebase |

We don't collect location, contacts, microphone audio, advertising IDs or
device identifiers for tracking.

## How photos are used

When your child takes a photo, Yonten:

1. keeps it on the device and uploads a copy (at most 1024 pixels) to a
   private folder for your child's account;
2. sends it once to Google's Gemini service, through our server, to find
   the name of the object. Gemini returns only the object's English name.
   Our server doesn't store the photo; the only stored copy is the one in
   your child's private folder.

Photos are never shared, sold, or shown to anyone else, and never used to
train AI models by us. [Confirm Google's terms for the Gemini API plan you
use, and say so here.]

## Who processes data for us

- **Google Firebase / Google Cloud** (hosting, database, storage,
  sign-in, servers): [region]
- **Google Gemini API** (identifying objects in photos)
- **Monlam AI** (receives Tibetan words, never photos or personal data,
  to produce spoken Tibetan)

## Your choices and rights

In the app: **Me → Parent Settings** (press and hold, then answer the
grown-ups question):

- **Delete all photos:** removes every photo from the device and the
  cloud.
- **Delete everything:** removes all progress, words, stickers, photos and
  the account.

You can also ask us to see, correct or delete your child's data at
[contact email]. We reply within [30] days.

## Keeping data safe

Each child's data is readable only by that child's account. Our security
rules are tested automatically. Data is encrypted in transit and at rest by
Google Cloud.

## How long we keep data

Until you delete it in the app or ask us to. Accounts with no activity for
[24] months may be deleted. [Decide, and implement if you keep this.]

## Changes

If we change this policy in a way that affects your child's data, we'll
show a notice in Parent Settings before the change takes effect.

## Contact

[Organisation name, postal address, contact email]
