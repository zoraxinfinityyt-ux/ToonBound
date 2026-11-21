import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangaverse/state/paged.dart';

class _Numbers extends PagedNotifier<int> {
  int calls = 0;

  @override
  int get pageSize => 3;

  @override
  Future<List<int>> fetch(int page) async {
    calls++;
    if (page == 0) return [1, 2, 3];
    if (page == 1) return [4];
    return [];
  }
}

final _numbers = NotifierProvider.autoDispose<_Numbers, Paged<int>>(_Numbers.new);

void main() {
  test('PagedNotifier loads typed pages, stops at a short page, and refreshes', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final sub = c.listen(_numbers, (_, _) {});

    expect(c.read(_numbers).isInitialLoading, isTrue);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(c.read(_numbers).items, [1, 2, 3]);
    expect(c.read(_numbers).hasMore, isTrue);

    await c.read(_numbers.notifier).loadMore();
    expect(c.read(_numbers).items, [1, 2, 3, 4]);
    expect(c.read(_numbers).hasMore, isFalse);

    await c.read(_numbers.notifier).loadMore(); // no-op when exhausted
    expect(c.read(_numbers.notifier).calls, 2);

    c.read(_numbers.notifier).replaceWhere((i) => i == 4, (_) => 40);
    c.read(_numbers.notifier).removeWhere((i) => i == 1);
    expect(c.read(_numbers).items, [2, 3, 40]);

    await c.read(_numbers.notifier).refresh();
    expect(c.read(_numbers).items, [1, 2, 3]);
    sub.close();
  });
}
