# Learning path (archived from Yonten)

The Duolingo-style treasure map: a winding trail of letter lessons
(ཀ ཁ ག ང…), milestone chests with stickers, and chapter thangka banners.
Yonten dropped it on 2026-10-10 (DECISIONS.md D73) to focus on scanning
objects; the owner plans to build it as a separate app. It's kept here
as it was, outside the build: nothing in Yonten imports it.

| Path | What |
|---|---|
| `lib/features/map/` | Map screen, trail layout and painter, sky band, thangka banner, chest, START bubble |
| `lib/widgets/level_node.dart` | Lesson node (done, current, locked) |
| `test/map_test.dart` | Its widget tests |

Still inside Yonten, unused by any screen, because the shared data layer
depends on them (move them out with care):
- `yonten/assets/data/curriculum.json`, `functions/seed_curriculum.py`
- `yonten/lib/data/models/curriculum.dart`, `models/progress.dart`
  (`MapProgress`), `repositories/curriculum_repository.dart`
- `GameRules.advance` / `completeLesson`, chest stickers
  (`lib/data/stickers.dart`, `users/{uid}/stickers`), and
  `UserDataRepository.completeLesson`
- the scanner's `lessonId` (a scan from the active map node completed it)

To reuse it, copy these files into a Flutter app with the same theme
(`yonten/lib/theme/`) and widgets (`ToyButton`, `YontenSprite`,
`LoopBuilder`, `ConfettiBurst`, `StickerToast`), plus the data pieces above.
