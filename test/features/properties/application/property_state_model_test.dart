import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghar360/core/controllers/offline_queue_service.dart';
import 'package:ghar360/core/data/models/page_state_model.dart';
import 'package:ghar360/core/data/models/unified_filter_model.dart';
import 'package:ghar360/core/data/models/unified_property_response.dart';
import 'package:ghar360/core/network/api_client.dart';
import 'package:ghar360/core/providers/network_providers.dart';
import 'package:ghar360/core/utils/app_exceptions.dart';
import 'package:ghar360/features/properties/application/property_filters.dart';
import 'package:ghar360/features/properties/application/property_location.dart';
import 'package:ghar360/features/properties/application/property_queries.dart';
import 'package:ghar360/features/properties/application/swipe_history.dart';
import 'package:ghar360/features/swipes/data/swipes_repository.dart';

import '../../../helpers/property_query_test_support.dart';
import '../../../helpers/seeded_cases.dart';

/// A server that stores swipes, and can lose its answer or refuse one.
class SwipeServer extends Fake implements ApiClient {
  final stored = <int, bool>{};
  Random? faults;

  /// Faults that come before the random ones: 0 none, 1 offline, 2 refused, 3 and 4 answer lost,
  /// 5 refused.
  final script = <int>[];
  @override
  Future<ApiResponse> post(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? queryParams,
    bool idempotent = false,
    bool requireAuth = true,
    bool notifyUnauthorized = true,
  }) async {
    final id = body!['property_id'] as int;
    final liked = body['is_liked'] as bool;
    final fault = script.isNotEmpty ? script.removeAt(0) : faults?.nextInt(7) ?? 0;
    await Future<void>.delayed(Duration(milliseconds: faults?.nextInt(4) ?? 0));
    if (fault == 1) throw NetworkException('offline');
    if (fault == 2 || fault == 5) {
      throw ApiException('Refused', statusCode: 422, code: 'VALIDATION_ERROR');
    }
    stored[id] = liked;
    if (fault == 3) throw NetworkException('answer lost');
    if (fault == 4) throw ServerException('after commit', statusCode: 503);
    return ApiResponse(
      statusCode: 201,
      body: {'id': 1, 'property_id': id, 'is_liked': liked},
      headers: const {},
    );
  }
}

void main() {
  test('a feed shows its own server list from the start, whatever finishes when', () async {
    final h = await PropertyQueryHarness.create();
    addTearDown(h.close);
    final accounts = ['a', 'b'];
    const places = [28.6, 20.0];
    const size = 3;
    // One list per account, place and purpose. Its last page can point back at an earlier one.
    int length(int list) => list * 7 % 11;
    List<int> rows(int list, int from) => [
      for (var i = from; i < min(from + size, length(list)); i++) list * 100 + i,
    ];
    int listFor(UnifiedFilterModel filters, double latitude) =>
        accounts.indexOf(h.container.read(storageScopeProvider).accountId!) * 4 +
        places.indexOf(latitude) * 2 +
        (filters.purpose == 'rent' ? 1 : 0) +
        1;
    UnifiedFilterModel filters() =>
        h.container.read(propertyFiltersProvider).forPage(PageType.explore);
    int current() => listFor(
      filters(),
      h.container.read(propertyLocationProvider(PageType.explore)).location!.latitude,
    );
    final foreignCursors = <String>[];
    final waiting = <void Function(bool)>[];
    var offline = false;
    h.properties.response = (cursor) {
      final request = h.properties.requests.last;
      final list = listFor(request.filters, request.latitude);
      final parts = cursor?.split(':').map(int.parse).toList();
      if (parts != null && parts[0] != list) foreignCursors.add(cursor!);
      final from = parts?[1] ?? 0;
      final next = from + size;
      final last = next >= length(list);
      final page = queryPage(
        rows(list, from),
        last ? (list.isEven && from > 0 ? '$list:$size' : null) : '$list:$next',
      );
      if (offline) return Future.value(page);
      final reply = Completer<UnifiedPropertyResponse>();
      waiting.add(
        (ok) => ok ? reply.complete(page) : reply.completeError(NetworkException('offline')),
      );
      return reply.future;
    };
    void check() {
      if (h.state().items.isEmpty) return;
      final ids = h.state().items.map((item) => item.id).toList();
      expect(
        ids,
        rows(current(), 0) +
              [for (var from = size; from < ids.length; from += size) ...rows(current(), from)]
          ..length = ids.length,
      );
    }

    h.container.listen(propertyQueryProvider(PropertyFeed.explore), (_, _) => check());
    Future<void> turn() => Future<void>.delayed(const Duration(milliseconds: 1));
    await forSeededCases((random) async {
      offline = false;
      for (var step = 0; step < 14; step++) {
        switch (random.nextInt(10)) {
          case 0:
            unawaited(h.query().load());
          case 1:
            unawaited(h.query().load(refresh: true));
          case 2:
            h.location().replace(
              LocationData(name: 'Place', latitude: places[random.nextInt(2)], longitude: 77),
            );
          case 3:
            final purpose = random.nextBool() ? 'buy' : 'rent';
            unawaited(
              h.container
                  .read(propertyFiltersProvider.notifier)
                  .update(PageType.explore, filters().copyWith(purpose: purpose)),
            );
            if (random.nextBool()) unawaited(h.query().load());
          case 4:
            h.scope.change(accounts[random.nextInt(2)]);
          case 5 || 6:
            unawaited(h.query().loadMore(retry: random.nextBool()));
          default:
            if (waiting.isNotEmpty) {
              waiting.removeAt(random.nextInt(waiting.length))(random.nextInt(4) > 0);
            }
        }
        check();
        await turn();
      }
      offline = true;
      for (final reply in waiting..shuffle(random)) {
        reply(true);
      }
      waiting.clear();
      await turn();
      await h.query().load(refresh: true);
      final before = h.properties.requests.length;
      while (h.state().hasMore) {
        await h.query().loadMore(retry: true);
      }
      expect(h.state().items.length, length(current()));
      expect(h.properties.requests.length - before, lessThanOrEqualTo(length(current())));
      expect(foreignCursors, isEmpty);
    }, count: 25);
  });

  group('swipes and a server that can fail', () {
    late PropertyQueryHarness h;
    late SwipeServer server;
    late OfflineQueueService queue;
    SwipeHistory history() => h.container.read(swipeHistoryProvider.notifier);
    SwipeHistoryState state() => h.container.read(swipeHistoryProvider);
    Future<void> restart() async {
      h.container.invalidate(swipeHistoryProvider);
      state();
      await waitForQuery(() => state().hydrated);
    }

    setUp(() async {
      h = await PropertyQueryHarness.create();
      server = SwipeServer();
      queue = h.container.read(offlineQueueServiceProvider);
      final repository = SwipesRepository(apiClient: server, offlineQueue: queue);
      h.swipes.mutation = (id, liked) => repository.recordSwipe(propertyId: id, isLiked: liked);
      h.swipes.retryResponse = repository.retryPendingSwipe;
      state();
      await waitForQuery(() => state().hydrated);
    });
    tearDown(() async => h.close());

    test('a refused like that a retry gets through shows as liked', () async {
      server.script.add(2);
      expect(await history().record(queryProperty(1), true), false);
      expect(state().entries[1], isNull, reason: 'the refused swipe rolls back');
      expect(await history().retryPending((await queue.list()).single), true);
      expect(server.stored[1], true);
      expect(state().entries[1]?.isLiked, true);
      await restart();
      expect(state().entries[1]?.isLiked, true);
      expect(state().excluded, contains(1));
    });

    test('swipes of several homes look the same after a restart', () async {
      var firstId = 0;
      await forSeededCases((random) async {
        firstId += 6;
        server.faults = random;
        await Future.wait([
          for (var step = 0; step < 6; step++)
            history().record(queryProperty(firstId + random.nextInt(6)), random.nextBool()),
        ]);
        ({Map<int, Object?> entries, Set<int> excluded}) shown() => (
          entries: {
            for (final MapEntry(:key, :value) in state().entries.entries)
              key: (value.isLiked, value.phase, value.restored),
          },
          excluded: state().excluded,
        );
        final before = shown();
        await restart();
        expect(shown().entries, before.entries);
        expect(shown().excluded, before.excluded);
      }, count: 25);
    });

    test('after every retry, the shown swipes are the ones the server stored', () async {
      Future<List<PendingAction>> unresolved() async => [
        for (final action in await queue.list())
          if (action.status != PendingActionStatus.confirmed && action.failureCode != 'SUPERSEDED')
            action,
      ];
      Future<void> check(int id, {required bool restarts}) async {
        final entry = state().entries[id];
        if (entry == null) {
          expect(server.stored[id], isNull);
        } else if (entry.phase == SwipePhase.confirmed) {
          expect(entry.isLiked, server.stored[id]);
          expect(state().excluded.contains(id), !entry.restored);
        } else {
          final confirmed = (await queue.list())
              .where((action) => action.status == PendingActionStatus.confirmed)
              .map((action) => action.operationId);
          expect(confirmed, isNot(contains(entry.operationId)), reason: 'it did reach the server');
        }
        if (!restarts) return;
        final shown = state();
        await restart();
        final after = state().entries[id];
        expect(
          (after?.isLiked, after?.phase, after?.restored),
          (entry?.isLiked, entry?.phase, entry?.restored),
        );
        expect(state().excluded, shown.excluded);
      }

      var id = 0;
      Future<void> swipes(Random random) async {
        id++;
        server.faults = random;
        for (var round = 0; round < 3; round++) {
          final work = <Future<bool>>[];
          final saved = await unresolved();
          for (var step = random.nextInt(4); step >= 0; step--) {
            work.add(switch (random.nextInt(5)) {
              0 => history().undo(id),
              1 || 2 when saved.isNotEmpty => history().retryPending(saved.last),
              _ => history().record(queryProperty(id), random.nextBool()),
            });
            // The next step can start while the server works on this one.
            await Future<void>.delayed(Duration(milliseconds: random.nextInt(3)));
          }
          await Future.wait(work);
          await check(id, restarts: random.nextBool());
        }
        server.faults = null;
        for (final action in await unresolved()) {
          expect(await history().retryPending(action), true);
        }
        expect(await unresolved(), isEmpty);
        expect(state().entries[id]?.phase, server.stored[id] == null ? null : SwipePhase.confirmed);
        await check(id, restarts: true);
      }

      // Seeds that fail when a known bug is put back: a retry confirms a refused swipe and the app
      // does not show it (first two), a rollback is not saved, a rollback goes too far back.
      for (final seed in [20261229, 20261230, 20261336, 20261236]) {
        await forSeededCases(swipes, count: 1, seed: seed);
      }
      await forSeededCases(swipes, count: 10);
    });
  });
}
