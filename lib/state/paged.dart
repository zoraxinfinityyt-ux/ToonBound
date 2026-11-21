import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/errors.dart';

class Paged<T> {
  const Paged({
    this.items = const [],
    this.loading = false,
    this.hasMore = true,
    this.error,
    this.loadedOnce = false,
  });

  final List<T> items;
  final bool loading;
  final bool hasMore;
  final AppException? error;
  final bool loadedOnce;

  bool get isInitialLoading => !loadedOnce && loading;
  bool get isEmpty => loadedOnce && items.isEmpty && error == null;

  Paged<T> copyWith({List<T>? items, bool? loading, bool? hasMore, AppException? error, bool clearError = false, bool? loadedOnce}) =>
      Paged(
        items: items ?? this.items,
        loading: loading ?? this.loading,
        hasMore: hasMore ?? this.hasMore,
        error: clearError ? null : (error ?? this.error),
        loadedOnce: loadedOnce ?? this.loadedOnce,
      );
}

/// Infinite-scroll list with load-more, refresh and in-place item updates.
abstract class PagedNotifier<T> extends Notifier<Paged<T>> {
  int get pageSize => 20;
  int _page = 0;
  int _generation = 0;

  Future<List<T>> fetch(int page);

  /// Override when the source reports pagination explicitly.
  bool hasMoreAfter(List<T> page) => page.length >= pageSize;

  @override
  Paged<T> build() {
    _page = 0;
    _generation++;
    Future.microtask(loadMore);
    // Explicit type argument: a bare `const Paged(...)` infers Paged<Never>.
    return Paged<T>(loading: true);
  }

  Future<void> loadMore() async {
    if (!ref.mounted) return;
    final s = state;
    if (s.loading && s.loadedOnce) return;
    if (!s.hasMore && s.loadedOnce) return;
    final gen = _generation;
    state = s.copyWith(loading: true, clearError: true);
    try {
      final next = await fetch(_page);
      if (!ref.mounted || gen != _generation) return;
      _page++;
      state = state.copyWith(
        items: [...state.items, ...next],
        loading: false,
        hasMore: hasMoreAfter(next),
        loadedOnce: true,
      );
    } catch (e, st) {
      if (e is! AppException) debugPrint('PagedNotifier error: $e\n$st');
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(loading: false, error: AppException.from(e), loadedOnce: true);
    }
  }

  Future<void> refresh() async {
    _page = 0;
    _generation++;
    state = Paged<T>(loading: true, items: state.items, loadedOnce: state.loadedOnce);
    final gen = _generation;
    try {
      final first = await fetch(0);
      if (!ref.mounted || gen != _generation) return;
      _page = 1;
      state = Paged(items: first, hasMore: hasMoreAfter(first), loadedOnce: true);
    } catch (e) {
      if (!ref.mounted || gen != _generation) return;
      state = state.copyWith(loading: false, error: AppException.from(e), loadedOnce: true);
    }
  }

  void replaceWhere(bool Function(T) test, T Function(T) update) {
    state = state.copyWith(items: [for (final i in state.items) test(i) ? update(i) : i]);
  }

  void removeWhere(bool Function(T) test) {
    state = state.copyWith(items: state.items.where((i) => !test(i)).toList());
  }

  void prepend(T item) => state = state.copyWith(items: [item, ...state.items], loadedOnce: true);
}
