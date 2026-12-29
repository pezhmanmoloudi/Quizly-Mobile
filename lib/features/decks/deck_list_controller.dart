import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'deck.dart';
import 'decks_repository.dart';

final decksRepositoryProvider = Provider<DecksRepository>(
  (ref) => DecksRepository(ref.watch(apiClientProvider), ref.watch(sharedPreferencesProvider)),
);

class DeckListState {
  const DeckListState({
    this.decks = const [],
    this.nextPage,
    this.query = '',
    this.fromCache = false,
    this.loadingMore = false,
  });

  final List<Deck> decks;
  final int? nextPage;
  final String query;
  final bool fromCache;
  final bool loadingMore;

  DeckListState copyWith({List<Deck>? decks, int? Function()? nextPage, bool? loadingMore}) => DeckListState(
        decks: decks ?? this.decks,
        nextPage: nextPage != null ? nextPage() : this.nextPage,
        query: query,
        fromCache: fromCache,
        loadingMore: loadingMore ?? this.loadingMore,
      );
}

final deckListControllerProvider =
    AsyncNotifierProvider.autoDispose.family<DeckListController, DeckListState, String>(DeckListController.new);

class DeckListController extends AsyncNotifier<DeckListState> {
  DeckListController(this.scope);

  final String scope;
  String _query = '';

  DecksRepository get _repo => ref.read(decksRepositoryProvider);

  @override
  Future<DeckListState> build() async {
    final page = await _repo.fetch(scope: scope, query: _query);
    return DeckListState(decks: page.decks, nextPage: page.nextPage, query: _query, fromCache: page.fromCache);
  }

  Future<void> search(String query) async {
    _query = query.trim();
    ref.invalidateSelf();
    await future;
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }

  Future<String?> loadMore() async {
    final current = state.value;
    if (current == null || current.nextPage == null || current.loadingMore) return null;
    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final page = await _repo.fetch(scope: scope, query: current.query, page: current.nextPage!);
      if (!ref.mounted) return null;
      state = AsyncData(current.copyWith(decks: [...current.decks, ...page.decks], nextPage: () => page.nextPage));
      return null;
    } catch (e) {
      if (ref.mounted) state = AsyncData(current.copyWith(loadingMore: false));
      rethrow;
    }
  }
}
