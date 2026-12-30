import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar360/core/bootstrap/provider_policy.dart';
import 'package:ghar360/core/providers/app_database_provider.dart';
import 'package:ghar360/core/providers/network_providers.dart';
import 'package:ghar360/core/storage/app_database.dart';
import 'package:ghar360/core/utils/app_exceptions.dart';
import 'package:ghar360/features/assistant/data/assistant_repository.dart';
import 'package:ghar360/features/assistant/data/models/assistant_frame.dart';
import 'package:ghar360/features/assistant/data/models/chat_message_model.dart';
import 'package:ghar360/features/assistant/data/models/conversation_model.dart';
import 'package:ghar360/features/assistant/presentation/controllers/assistant_controller.dart';
import 'package:ghar360/features/assistant/presentation/controllers/assistant_history_controller.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../../helpers/assistant_test_harness.dart';
import '../../../../helpers/seeded_cases.dart';

ChatMessageModel _message(int id) => ChatMessageModel(
  id: '$id',
  role: id.isEven ? ChatRole.assistant : ChatRole.user,
  content: 'm$id',
  timestamp: DateTime.utc(2024, 1, 1, 0, 0, id),
);

ChatMessageModel _row(int id, ChatRole role, String content) =>
    ChatMessageModel(id: '$id', role: role, content: content, timestamp: DateTime.utc(2024));

ConversationModel _conversation(int id) => ConversationModel(
  id: id,
  title: 'Chat $id',
  createdAt: DateTime.utc(2024, 1, id),
  updatedAt: DateTime.utc(2024, 1, id),
  messageCount: 2,
);

void main() {
  group('messages paging', () {
    late AssistantTestHarness harness;
    setUp(() => harness = AssistantTestHarness());
    tearDown(() => harness.dispose());

    test('opens on the newest page and prepends older pages in order', () async {
      when(() => harness.repository.getMessagesPage(3)).thenAnswer(
        (_) async =>
            MessagesPage(items: [_message(3), _message(4)], hasMore: true, nextCursor: 'c1'),
      );
      when(
        () => harness.repository.getMessagesPage(3, cursor: 'c1'),
      ).thenAnswer((_) async => MessagesPage(items: [_message(1), _message(2)], hasMore: false));
      final controller = harness.conversation(3);
      await controller.loadMessages();
      expect(controller.snapshot.messages.map((m) => m.id), ['3', '4']);
      expect(controller.snapshot.hasOlder, isTrue);

      await controller.loadOlderMessages();

      expect(controller.snapshot.messages.map((m) => m.id), ['1', '2', '3', '4']);
      expect(controller.snapshot.hasOlder, isFalse);
      expect(controller.snapshot.olderStatus, OlderMessagesStatus.idle);
      // At the start of the conversation there is nothing more to ask for.
      await controller.loadOlderMessages();
      verify(() => harness.repository.getMessagesPage(3, cursor: 'c1')).called(1);
    });

    test('stops a multi-page cursor cycle and resets it on refresh', () async {
      when(
        () => harness.repository.getMessagesPage(3),
      ).thenAnswer((_) async => MessagesPage(items: [_message(3)], hasMore: true, nextCursor: 'a'));
      when(
        () => harness.repository.getMessagesPage(3, cursor: 'a'),
      ).thenAnswer((_) async => MessagesPage(items: [_message(2)], hasMore: true, nextCursor: 'b'));
      when(
        () => harness.repository.getMessagesPage(3, cursor: 'b'),
      ).thenAnswer((_) async => MessagesPage(items: [_message(1)], hasMore: true, nextCursor: 'a'));
      final controller = harness.conversation(3);
      await controller.loadMessages();
      await controller.loadOlderMessages();
      await controller.loadOlderMessages();
      expect(controller.snapshot.hasOlder, isFalse);
      expect(controller.snapshot.messages.map((m) => m.id), ['1', '2', '3']);

      await controller.loadMessages();
      await controller.loadOlderMessages();
      expect(controller.snapshot.olderCursor, 'b');
    });

    test('an older-page failure keeps the rows and the cursor for retry', () async {
      when(() => harness.repository.getMessagesPage(3)).thenAnswer(
        (_) async => MessagesPage(items: [_message(3)], hasMore: true, nextCursor: 'c1'),
      );
      when(
        () => harness.repository.getMessagesPage(3, cursor: 'c1'),
      ).thenThrow(NetworkException('offline'));
      final controller = harness.conversation(3);
      await controller.loadMessages();

      await controller.loadOlderMessages();

      expect(controller.snapshot.messages.map((m) => m.id), ['3']);
      expect(controller.snapshot.olderStatus, OlderMessagesStatus.failed);
      expect(controller.snapshot.olderCursor, 'c1');
      expect(controller.snapshot.loadStatus, ConversationLoadStatus.ready);

      when(
        () => harness.repository.getMessagesPage(3, cursor: 'c1'),
      ).thenAnswer((_) async => MessagesPage(items: [_message(1)], hasMore: false));
      await controller.loadOlderMessages();
      expect(controller.snapshot.messages.map((m) => m.id), ['1', '3']);
      expect(controller.snapshot.olderStatus, OlderMessagesStatus.idle);
    });

    test('an invalid cursor retries from the newest page', () async {
      var newest = 0;
      when(() => harness.repository.getMessagesPage(3)).thenAnswer((_) async {
        newest++;
        return MessagesPage(items: [_message(3)], hasMore: true, nextCursor: 'c$newest');
      });
      when(
        () => harness.repository.getMessagesPage(3, cursor: 'c1'),
      ).thenThrow(ApiException('Invalid cursor', statusCode: 400, code: 'INVALID_CURSOR'));
      final controller = harness.conversation(3);
      await controller.loadMessages();
      await controller.loadOlderMessages();
      expect(controller.snapshot.olderStatus, OlderMessagesStatus.failed);

      await controller.loadOlderMessages();

      expect(newest, 2);
      expect(controller.snapshot.olderCursor, 'c2');
      expect(controller.snapshot.olderStatus, OlderMessagesStatus.idle);
    });

    test('stored messages stay in order, each once, around an interrupted reply', () async {
      await forSeededCases((random) async {
        final harness = AssistantTestHarness();
        final size = 1 + random.nextInt(3);
        final total = 1 + random.nextInt(9);
        // An opaque cursor: `<first id already shown>`. The server can forget one at any time.
        // An older page can repeat the first row shown.
        MessagesPage page(int before) {
          final from = max(1, before - size);
          final end = min(before + random.nextInt(2), total + 1);
          return MessagesPage(
            items: [for (var id = from; id < end; id++) _message(id)],
            hasMore: from > 1,
            nextCursor: from > 1 ? '$from' : null,
          );
        }

        when(() => harness.repository.getMessagesPage(3, cursor: any(named: 'cursor'))).thenAnswer((
          call,
        ) async {
          final cursor = call.namedArguments[#cursor] as String?;
          if (cursor != null && random.nextInt(4) == 0) {
            throw ApiException('Invalid cursor', statusCode: 400, code: 'INVALID_CURSOR');
          }
          return page(cursor == null ? total + 1 : int.parse(cursor));
        });
        when(
          () => harness.repository.streamChat(message: 'local', conversationId: 3),
        ).thenAnswer((_) => Stream.error(NetworkException('offline')));
        final controller = harness.conversation(3);
        await controller.loadMessages();
        for (var step = 0; step < 12; step++) {
          switch (random.nextInt(6)) {
            case 0:
              await controller.loadMessages();
            case 1:
              controller.sendMessage('local');
              await pumpEventQueue();
            default:
              await controller.loadOlderMessages();
          }
          final shown = controller.snapshot.messages;
          final stored = [for (final m in shown) ?int.tryParse(m.id)];
          expect(stored, [for (var id = stored.first; id <= total; id++) id]);
          expect(shown.take(stored.length).map((m) => m.id), stored.map((id) => '$id'));
        }
        harness.dispose();
      }, count: 60);
    });

    test('reopening shows the stored reply instead of the part that arrived', () async {
      final stored = [_message(1), _message(2)];
      when(
        () => harness.repository.getMessagesPage(3),
      ).thenAnswer((_) async => MessagesPage(items: [...stored], hasMore: false));
      when(
        () => harness.repository.streamChat(message: 'Find a flat', conversationId: 3),
      ).thenAnswer((_) => Stream.value(const TextChunkFrame('Here are')));
      final controller = harness.conversation(3);
      await controller.loadMessages();
      controller.sendMessage('Find a flat');
      await pumpEventQueue();
      expect(controller.snapshot.streamStatus, AssistantStreamStatus.interrupted);

      stored
        ..add(_row(3, ChatRole.user, 'Find a flat'))
        ..add(_row(4, ChatRole.assistant, 'Here are three flats.'));
      harness.container.invalidate(assistantControllerProvider(3));
      final reopened = harness.conversation(3);
      await reopened.initialize();

      expect(reopened.snapshot.messages.map((m) => m.content), [
        'm1',
        'm2',
        'Find a flat',
        'Here are three flats.',
      ]);
    });

    test('each reply shows once: the stored one, or the part that arrived until then', () async {
      await forSeededCases((random) async {
        final harness = AssistantTestHarness();
        final server = <ChatMessageModel>[];
        void store(ChatRole role, String content) =>
            server.add(_row(server.length + 1, role, content));

        // The backend saves the question before the first frame, and the reply after the last
        // one or when it sees that the reader left. A failed reply is never saved.
        ({String text, bool widget})? late;
        void saveReply() {
          final reply = late;
          late = null;
          if (reply == null) return;
          if (reply.widget) store(ChatRole.widget, '');
          store(ChatRole.assistant, reply.text);
        }

        when(
          () => harness.repository.getMessagesPage(3),
        ).thenAnswer((_) async => MessagesPage(items: [...server], hasMore: false));
        // What the phone alone holds: the part that arrived and the id of its question.
        final parts = <String, String>{};
        ({String part, String question})? last;
        var frames = const Stream<AssistantFrame>.empty();
        when(
          () => harness.repository.streamChat(message: any(named: 'message'), conversationId: 3),
        ).thenAnswer((_) => frames);

        var controller = harness.conversation(3);
        await controller.initialize();
        for (var step = 0; step < 12; step++) {
          switch (random.nextInt(4)) {
            case 0:
              saveReply();
            case 1:
              harness.container.invalidate(assistantControllerProvider(3));
              controller = harness.conversation(3);
              await controller.initialize();
              // Only the last question is kept across a restart.
              parts.clear();
              if (last != null) parts[last.part] = last.question;
            default:
              saveReply();
              final prompt = ['Yes', 'More'][random.nextInt(2)];
              final part = 'r$step.';
              final ending = random.nextInt(4);
              last = null;
              if (ending == 0) {
                frames = Stream.error(NetworkException('offline'));
              } else {
                store(ChatRole.user, prompt);
                final widget = random.nextBool();
                frames = Stream.fromIterable([
                  TextChunkFrame(part),
                  if (widget) const WidgetFrame(widgetName: 'property-list', structuredContent: {}),
                  if (ending == 1) DoneFrame('$part done'),
                  if (ending == 2)
                    const ErrorFrame(code: AssistantErrorCode.agentError, message: 'private'),
                ]);
                if (ending == 2) {
                  if (widget) late = (text: '', widget: true);
                } else {
                  late = (text: '$part done', widget: widget);
                }
                if (ending == 1) {
                  saveReply();
                  parts.clear();
                } else {
                  last = (part: part, question: server.last.id);
                  parts[part] = last.question;
                }
              }
              controller.sendMessage(prompt);
              await pumpEventQueue();
              // Several questions can wait for one refresh.
              if (random.nextBool()) continue;
          }
          await controller.loadMessages();

          final shown = controller.snapshot.messages;
          expect([
            for (final m in shown)
              if (int.tryParse(m.id) != null) m.id,
          ], server.map((m) => m.id));
          for (final m in server.where((m) => m.content.startsWith('r'))) {
            final part = m.content.split(' ').first;
            parts.remove(part);
            expect(shown.where((s) => s.content.startsWith(part)).map((s) => s.id), [m.id]);
          }
          for (final MapEntry(key: part, value: question) in parts.entries) {
            final at = shown.indexWhere((m) => m.content == part);
            expect(at, isNot(-1), reason: 'the part that arrived is lost');
            expect(shown.where((m) => m.content == part), hasLength(1));
            expect(shown.take(at).lastWhere((m) => m.role == ChatRole.user).id, question);
          }
        }
        harness.dispose();
      }, count: 100);
    });

    test('a refresh blocks older requests until the new cursor is known', () async {
      final controller = harness.conversation(3);
      when(() => harness.repository.getMessagesPage(3)).thenAnswer(
        (_) async => MessagesPage(items: [_message(3)], hasMore: true, nextCursor: 'old'),
      );
      await controller.loadMessages();
      final page = Completer<MessagesPage>();
      when(() => harness.repository.getMessagesPage(3)).thenAnswer((_) => page.future);
      final pending = controller.loadMessages();
      await controller.loadOlderMessages();
      verifyNever(() => harness.repository.getMessagesPage(3, cursor: 'old'));
      page.complete(MessagesPage(items: [_message(4)], hasMore: true, nextCursor: 'new'));
      await pending;
      expect(controller.snapshot.olderCursor, 'new');
    });

    test('a missing conversation discards pending older messages and its cursor', () async {
      final older = Completer<MessagesPage>();
      final stream = StreamController<AssistantFrame>();
      addTearDown(stream.close);
      when(() => harness.repository.getMessagesPage(3)).thenAnswer(
        (_) async => MessagesPage(items: [_message(3)], hasMore: true, nextCursor: 'c1'),
      );
      when(
        () => harness.repository.getMessagesPage(3, cursor: 'c1'),
      ).thenAnswer((_) => older.future);
      when(
        () => harness.repository.streamChat(message: 'new', conversationId: 3),
      ).thenAnswer((_) => stream.stream);
      final controller = harness.conversation(3);
      await controller.loadMessages();
      final pending = controller.loadOlderMessages();
      controller.sendMessage('new');
      stream.addError(ApiException('Missing', code: 'NOT_FOUND', statusCode: 404));
      await Future<void>.value();
      older.complete(MessagesPage(items: [_message(1)], hasMore: true, nextCursor: 'c2'));
      await pending;
      expect(controller.snapshot.conversationId, isNull);
      expect(controller.snapshot.olderCursor, isNull);
      expect(controller.snapshot.olderStatus, OlderMessagesStatus.idle);
      expect(controller.snapshot.messages.map((message) => message.content), isNot(contains('m1')));
    });

    test('a late older page is dropped after the history is replaced', () async {
      final older = Completer<MessagesPage>();
      when(() => harness.repository.getMessagesPage(3)).thenAnswer(
        (_) async => MessagesPage(items: [_message(3)], hasMore: true, nextCursor: 'c1'),
      );
      when(
        () => harness.repository.getMessagesPage(3, cursor: 'c1'),
      ).thenAnswer((_) => older.future);
      final controller = harness.conversation(3);
      await controller.loadMessages();
      final pending = controller.loadOlderMessages();

      await controller.loadMessages();
      older.complete(MessagesPage(items: [_message(1)], hasMore: false));
      await pending;

      expect(controller.snapshot.messages.map((m) => m.id), ['3']);
      expect(controller.snapshot.olderStatus, OlderMessagesStatus.idle);
    });

    test('a send while an older page loads keeps both', () async {
      final older = Completer<MessagesPage>();
      final stream = StreamController<AssistantFrame>();
      addTearDown(stream.close);
      when(() => harness.repository.getMessagesPage(3)).thenAnswer(
        (_) async => MessagesPage(items: [_message(3)], hasMore: true, nextCursor: 'c1'),
      );
      when(
        () => harness.repository.getMessagesPage(3, cursor: 'c1'),
      ).thenAnswer((_) => older.future);
      when(
        () => harness.repository.streamChat(message: 'new', conversationId: 3),
      ).thenAnswer((_) => stream.stream);
      final controller = harness.conversation(3);
      await controller.loadMessages();
      final pending = controller.loadOlderMessages();

      controller.sendMessage('new');
      older.complete(MessagesPage(items: [_message(1)], hasMore: false));
      await pending;

      expect(controller.snapshot.messages.first.id, '1');
      expect(controller.snapshot.messages.map((m) => m.content), contains('new'));
      expect(controller.snapshot.isStreaming, isTrue);
    });
  });

  group('failed replies', () {
    late AssistantTestHarness harness;
    setUp(() => harness = AssistantTestHarness());
    tearDown(() => harness.dispose());

    test('retry after a failed reply sends the kept prompt again', () async {
      final first = StreamController<AssistantFrame>();
      final second = StreamController<AssistantFrame>();
      addTearDown(second.close);
      var calls = 0;
      when(
        () => harness.repository.streamChat(message: 'Book a visit', conversationId: null),
      ).thenAnswer((_) => ++calls == 1 ? first.stream : second.stream);
      final controller = harness.conversation();
      controller.sendMessage('Book a visit');
      first
        ..add(const TextChunkFrame('Partial'))
        ..add(const ErrorFrame(code: AssistantErrorCode.agentError, message: 'private'));
      await Future<void>.delayed(Duration.zero);
      expect(controller.snapshot.streamStatus, AssistantStreamStatus.failed);
      expect(controller.snapshot.messages.map((m) => m.content), contains('Partial'));

      controller.retryLastPrompt();

      expect(calls, 2);
      expect(controller.snapshot.isStreaming, isTrue);
      expect(controller.snapshot.draft, isEmpty);
      await first.close();
    });

    test('after a tool ran, retry never resends; the prompt waits in the composer', () async {
      final first = StreamController<AssistantFrame>();
      var calls = 0;
      when(
        () => harness.repository.streamChat(message: 'Book a visit', conversationId: null),
      ).thenAnswer((_) {
        calls++;
        return first.stream;
      });
      final controller = harness.conversation();
      controller.sendMessage('Book a visit');
      first
        ..add(const ToolCallStartFrame(callId: 'call_1', tool: 'bookings_create'))
        ..add(const ErrorFrame(code: AssistantErrorCode.agentError, message: 'private'));
      await Future<void>.delayed(Duration.zero);
      expect(controller.snapshot.streamStatus, AssistantStreamStatus.failed);
      expect(controller.snapshot.turnUsedTool, isTrue);
      expect(controller.snapshot.draft, 'Book a visit');

      controller.retryLastPrompt();

      expect(calls, 1, reason: 'the booking tool may already have acted');
      expect(controller.snapshot.isStreaming, isFalse);
      await first.close();
    });
  });

  group('history first-page cache', () {
    late AppDatabase database;
    late MockAssistantRepository repository;

    setUp(() async {
      sqfliteFfiInit();
      database = await AppDatabase.open(
        factory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
        legacyReader: () async => {},
      );
      repository = MockAssistantRepository();
    });
    tearDown(() => database.close());

    ProviderContainer visit() {
      final container = ProviderContainer(
        retry: noProviderRetry,
        overrides: [
          assistantRepositoryProvider.overrideWithValue(repository),
          appDatabaseProvider.overrideWithValue(database),
          storageScopeProvider.overrideWith(() => _Scope(database)),
        ],
      );
      container.listen(assistantHistoryProvider, (_, _) {});
      return container;
    }

    // The controller restores SQLite before it asks for the first page.
    // Hold that request so we can inspect the restored rows before replacement.
    ({Future<void> started, Completer<ConversationsPage> response}) pauseRefresh() {
      final started = Completer<void>();
      final response = Completer<ConversationsPage>();
      when(() => repository.getConversations()).thenAnswer((_) {
        started.complete();
        return response.future;
      });
      return (started: started.future, response: response);
    }

    test('a repeat visit shows the cached first page while it revalidates', () async {
      when(() => repository.getConversations()).thenAnswer(
        (_) async => ConversationsPage(
          items: [_conversation(1), _conversation(2)],
          hasMore: true,
          nextCursor: 'next',
        ),
      );
      final first = visit();
      await first.read(assistantHistoryProvider.notifier).loadConversations();
      first.dispose();

      final refresh = pauseRefresh();
      final second = visit();
      addTearDown(second.dispose);
      final load = second.read(assistantHistoryProvider.notifier).loadConversations();
      await refresh.started;

      var state = second.read(assistantHistoryProvider);
      expect(state.conversations.map((c) => c.title), ['Chat 1', 'Chat 2']);
      // Refreshing, not loading: the sheet shows rows, never the skeleton.
      expect(state.status, HistoryLoadStatus.refreshing);
      expect(state.nextCursor, 'next');

      refresh.response.complete(ConversationsPage(items: [_conversation(3)], hasMore: false));
      await load;
      state = second.read(assistantHistoryProvider);
      expect(state.conversations.map((c) => c.id), [3]);
      expect(state.status, HistoryLoadStatus.ready);
    });

    test('a failed revalidation keeps the cached rows with an inline retry', () async {
      when(
        () => repository.getConversations(),
      ).thenAnswer((_) async => ConversationsPage(items: [_conversation(1)], hasMore: false));
      final first = visit();
      await first.read(assistantHistoryProvider.notifier).loadConversations();
      first.dispose();

      when(() => repository.getConversations()).thenThrow(NetworkException('offline'));
      final second = visit();
      addTearDown(second.dispose);
      await second.read(assistantHistoryProvider.notifier).loadConversations();

      final state = second.read(assistantHistoryProvider);
      expect(state.conversations.map((c) => c.id), [1]);
      expect(state.status, HistoryLoadStatus.refreshFailed);
      expect(state.error, isA<NetworkException>());
    });

    test('a delete removes the row from the cache too', () async {
      when(() => repository.getConversations()).thenAnswer(
        (_) async => ConversationsPage(items: [_conversation(1), _conversation(2)], hasMore: false),
      );
      when(() => repository.deleteConversation(1)).thenAnswer((_) async => true);
      final first = visit();
      await first.read(assistantHistoryProvider.notifier).loadConversations();
      expect(await first.read(assistantHistoryProvider.notifier).deleteConversation(1), isTrue);
      first.dispose();

      final refresh = pauseRefresh();
      final second = visit();
      addTearDown(second.dispose);
      final load = second.read(assistantHistoryProvider.notifier).loadConversations();
      await refresh.started;

      expect(second.read(assistantHistoryProvider).conversations.map((c) => c.id), [2]);
      refresh.response.complete(ConversationsPage(items: [_conversation(2)], hasMore: false));
      await load;
    });
  });
}

class _Scope extends StorageScopeNotifier {
  _Scope(this.database);
  final AppDatabase database;
  @override
  StorageScope build() => database.activateScope(environment: 'test', accountId: 'account-a');
}
