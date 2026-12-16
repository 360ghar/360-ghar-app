// Unit tests for [signedInUserIdProvider], the backend id of the signed-in user.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/controllers/auth_controller.dart';
import 'package:ghar360/core/data/models/auth_status.dart';

import '../../helpers/profile_test_harness.dart' show ProfileTestSession, profile;

void main() {
  late ProfileTestSession session;
  late ProviderContainer container;

  ProviderContainer start(AuthState state) {
    session = ProfileTestSession()..initial = state;
    container = ProviderContainer(overrides: [authProvider.overrideWith(() => session)]);
    addTearDown(container.dispose);
    return container;
  }

  test('an authenticated session gives the backend id of its profile', () {
    start(AuthState(status: AuthStatus.authenticated, user: profile().copyWith(id: 7)));

    expect(container.read(signedInUserIdProvider), 7);
  });

  test('an unauthenticated session gives null even when a profile is kept', () {
    // The profile keeps id 7, so only the status check can give null here.
    start(AuthState(status: AuthStatus.unauthenticated, user: profile().copyWith(id: 7)));

    expect(container.read(signedInUserIdProvider), isNull);
  });

  test('a session that is not fully authenticated gives null', () {
    for (final status in [
      AuthStatus.initial,
      AuthStatus.requiresPasswordSetup,
      AuthStatus.requiresProfileCompletion,
      AuthStatus.error,
    ]) {
      start(AuthState(status: status, user: profile().copyWith(id: 7)));

      expect(container.read(signedInUserIdProvider), isNull, reason: '$status');
    }
  });

  test('an authenticated session with no loaded profile gives null', () {
    start(const AuthState(status: AuthStatus.authenticated));

    expect(container.read(signedInUserIdProvider), isNull);
  });

  test('a sign-out and a new sign-in update the id', () async {
    start(AuthState(status: AuthStatus.authenticated, user: profile().copyWith(id: 7)));
    final ids = <int?>[];
    final subscription = container.listen<int?>(
      signedInUserIdProvider,
      (_, next) => ids.add(next),
      fireImmediately: true,
    );
    addTearDown(subscription.close);

    // Riverpod notifies listeners of a dependent provider asynchronously.
    session.set(const AuthState(status: AuthStatus.unauthenticated));
    await container.pump();
    session.set(AuthState(status: AuthStatus.authenticated, user: profile().copyWith(id: 8)));
    await container.pump();

    expect(ids, [7, null, 8]);
  });

  test('a change that keeps the same id does not notify listeners', () async {
    final user = profile().copyWith(id: 7);
    start(AuthState(status: AuthStatus.authenticated, user: user));
    var notifications = 0;
    final subscription = container.listen<int?>(signedInUserIdProvider, (_, _) => notifications++);
    addTearDown(subscription.close);

    // A profile edit or a mutation state change keeps the same user id.
    session.set(
      AuthState(
        status: AuthStatus.authenticated,
        user: user.copyWith(fullName: 'New Name'),
        mutation: const AsyncLoading(),
      ),
    );
    await container.pump();

    expect(container.read(signedInUserIdProvider), 7);
    expect(notifications, 0);
  });
}
