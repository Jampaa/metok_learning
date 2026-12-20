import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../features/backpack/backpack_screen.dart';
import '../features/dev/dev_screen.dart';
import '../features/gallery/category_screen.dart';
import '../features/gallery/gallery_screen.dart';
import '../features/legal/beta_notice.dart';
import '../features/legal/legal_screen.dart';
import '../features/profile/parent_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/quests/quests_screen.dart';
import '../features/scanner/scanner_screen.dart';
import '../features/trace/trace_screen.dart';
import '../features/word/sentence_screen.dart';
import '../features/word/word_screen.dart';
import 'routes.dart';
import 'shell.dart';

GoRouter buildRouter({String? status}) => GoRouter(
  initialLocation: Routes.gallery,
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(navigationShell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.gallery,
              builder: (_, _) => const GalleryScreen(),
              routes: [
                GoRoute(
                  path: ':category',
                  builder: (_, state) => CategoryScreen(
                    category: state.pathParameters['category']!,
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.backpack,
              builder: (_, _) => const BackpackScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.quests,
              builder: (_, _) => const QuestsScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: Routes.me, builder: (_, _) => const ProfileScreen()),
          ],
        ),
      ],
    ),
    GoRoute(
      path: Routes.scan,
      builder: (_, state) =>
          ScannerScreen(lessonId: state.uri.queryParameters['lesson']),
    ),
    GoRoute(path: Routes.parents, builder: (_, _) => const ParentScreen()),
    GoRoute(
      path: Routes.word,
      builder: (_, state) => WordScreen(
        wordId: state.pathParameters['id']!,
        fromScan: state.uri.queryParameters['from'] == 'scan',
      ),
      routes: [
        GoRoute(
          path: 'trace',
          builder: (_, state) =>
              WordTraceScreen(wordId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: 'sentence',
          builder: (_, state) =>
              SentenceScreen(wordId: state.pathParameters['id']!),
        ),
      ],
    ),
    for (final doc in LegalDoc.values)
      GoRoute(
        path: '/${doc.file}',
        builder: (context, _) =>
            LegalScreen(doc: doc, onClose: () => _closeToMe(context)),
      ),
    GoRoute(
      path: Routes.beta,
      builder: (context, _) => BetaNoticeScreen(
        onOpen: (doc) => context.push('/${doc.file}'),
        onClose: () => _closeToMe(context),
      ),
    ),
    // It can wipe a child's data, so it isn't in the published app (D81).
    if (!kReleaseMode)
      GoRoute(
        path: Routes.dev,
        builder: (_, _) => DevScreen(status: status),
      ),
  ],
);

void _closeToMe(BuildContext context) =>
    context.canPop() ? context.pop() : context.go(Routes.me);
