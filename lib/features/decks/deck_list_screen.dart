import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_exception.dart';
import '../../core/config.dart';
import '../../core/mock/simulate_offline_button.dart';
import '../auth/auth_controller.dart';
import '../quiz/quiz_screen.dart';
import 'deck.dart';
import 'deck_list_controller.dart';

class DeckListScreen extends ConsumerWidget {
  const DeckListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(AppConfig.isMock ? 'Quizly · Demo' : 'Quizly'),
          actions: [
            const SimulateOfflineButton(),
            IconButton(
              tooltip: 'Sign out',
              icon: const Icon(Icons.logout),
              onPressed: () => ref.read(authControllerProvider.notifier).logout(),
            ),
          ],
          bottom: const TabBar(tabs: [Tab(text: 'My decks'), Tab(text: 'Explore')]),
        ),
        body: const TabBarView(children: [_DeckList(scope: 'mine'), _DeckList(scope: 'explore')]),
      ),
    );
  }
}

class _DeckList extends ConsumerWidget {
  const _DeckList({required this.scope});

  final String scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = deckListControllerProvider(scope);
    final async = ref.watch(provider);
    final controller = ref.read(provider.notifier);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Search decks',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onSubmitted: controller.search,
          ),
        ),
        Expanded(
          child: switch (async) {
            AsyncValue(:final value?) => _buildList(context, ref, value),
            AsyncValue(:final error?) => _ErrorView(message: errorMessage(error), onRetry: controller.refresh),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ],
    );
  }

  Widget _buildList(BuildContext context, WidgetRef ref, DeckListState state) {
    final controller = ref.read(deckListControllerProvider(scope).notifier);
    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (state.fromCache)
            const MaterialBanner(
              content: Text('Offline — showing your last saved list.'),
              leading: Icon(Icons.cloud_off),
              actions: [SizedBox.shrink()],
            ),
          if (state.decks.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                scope == 'mine' ? 'You have no decks yet. Create one on the Quizly website.' : 'No decks found.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final deck in state.decks) _DeckTile(deck: deck),
          if (state.nextPage != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: OutlinedButton(
                onPressed: state.loadingMore
                    ? null
                    : () => controller.loadMore().catchError((Object e) {
                          if (context.mounted) _showError(context, e);
                          return null;
                        }),
                child: Text(state.loadingMore ? 'Loading…' : 'Load more'),
              ),
            ),
        ],
      ),
    );
  }
}

class _DeckTile extends StatelessWidget {
  const _DeckTile({required this.deck});

  final Deck deck;

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      '${deck.flashcardsCount} cards',
      if (!deck.owned && deck.ownerName.isNotEmpty) 'by ${deck.ownerName}',
    ].join(' · ');
    return ListTile(
      title: Text(deck.name),
      subtitle: Text(subtitle),
      leading: Icon(deck.passwordProtected && !deck.owned ? Icons.lock_outline : Icons.style_outlined),
      trailing: const Icon(Icons.play_arrow),
      enabled: deck.canTakeQuiz,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => QuizScreen(deck: deck)),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

void _showError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorMessage(error))));
}
