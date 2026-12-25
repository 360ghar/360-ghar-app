// test/helpers/mocks.dart
//
// Mocktail [Mock] subclasses for the key dependency boundaries used across the
// app's controllers and repositories. Each mirror's a real production class's
// public surface so tests can stub return values with `when(...).thenAnswer`
// and verify interactions with `verify(...).called(...)`.
//
// Why mocktail (not mockito): no codegen required — the classes below are
// plain concrete-type mocks that compile on their own.
//
// NOTE: the underlying real classes are concrete (they do not implement shared
// interfaces), so callers must reference these mocks via the concrete type
// name (e.g. `MockProfileRepository`) rather than a shared abstraction.

import 'package:ghar360/core/data/models/property_image_model.dart';
import 'package:ghar360/core/data/models/property_model.dart';
import 'package:ghar360/core/data/models/unified_property_response.dart';
import 'package:ghar360/core/network/api_client.dart';
import 'package:ghar360/core/network/sse_client.dart';
import 'package:ghar360/features/assistant/data/assistant_repository.dart';
import 'package:ghar360/features/auth/data/auth_repository.dart';
import 'package:ghar360/features/notifications/data/datasources/notifications_remote_datasource.dart';
import 'package:ghar360/features/profile/data/profile_repository.dart';
import 'package:ghar360/features/properties/data/datasources/properties_remote_datasource.dart';
import 'package:mocktail/mocktail.dart';

// ---------------------------------------------------------------------------
// ApiClient
// ---------------------------------------------------------------------------

/// Mock for [ApiClient]. Covers: get, post, put, delete, upload,
/// baseUrl.
class MockApiClient extends Mock implements ApiClient {}

// ---------------------------------------------------------------------------
// AuthRepository (Supabase-backed auth surface)
// ---------------------------------------------------------------------------

/// Mock for [AuthRepository]. Covers: checkIdentifierStatus, recordLastMethod,
/// signInWithGoogle, signInWithApple, signUpWithPhonePassword,
/// signInWithPhonePassword, verifyPhoneOtp, sendPhoneOtp, signUpWithEmailOtp,
/// signInWithEmailPassword, sendEmailOtp, verifyEmailOtp, startAddPhone,
/// addAndVerifyPhone, updateUserPassword, signOut, waitForAccessToken,
/// currentUser, onAuthStateChange, isGoogleSignInConfigured,
/// isAppleSignInSupported, completeOAuthFromUri,
/// lastAuthMethodStore.
class MockAuthRepository extends Mock implements AuthRepository {}

// ---------------------------------------------------------------------------
// ProfileRepository
// ---------------------------------------------------------------------------

/// Mock for [ProfileRepository]. Covers: updateUserProfile, updateUserLocation,
/// updateUserPreferences, getCurrentUserProfile,
/// updateProfileField, updateProfileImage.
class MockProfileRepository extends Mock implements ProfileRepository {}

// ---------------------------------------------------------------------------
// Remote datasources
// ---------------------------------------------------------------------------

/// Mock for [PropertiesRemoteDatasource]. Covers: fetchProperties,
/// fetchPropertyById.
class MockPropertiesRemoteDatasource extends Mock implements PropertiesRemoteDatasource {}

/// Mock for the injected notification API.
class MockNotificationsRemoteDatasource extends Mock implements NotificationsRemoteDatasource {}

// ---------------------------------------------------------------------------
// Assistant
// ---------------------------------------------------------------------------

/// Mock for [AssistantRepository]. Covers: streamChat, getConversations,
/// getMessagesPage, getConversationMessages, getWidgetHtml, deleteConversation.
class MockAssistantRepository extends Mock implements AssistantRepository {}

/// Mock for [SseClient]. Covers: postStream.
class MockSseClient extends Mock implements SseClient {}

// ---------------------------------------------------------------------------
// Lightweight value factories used by tests to seed mock return values.
// Kept here so test authors do not have to re-derive model constructors.
// ---------------------------------------------------------------------------

/// Builds an empty [UnifiedPropertyResponse] (single page, no results).
UnifiedPropertyResponse testPropertyResponse({
  List<PropertyModel> items = const [],
  int limit = 20,
  String? nextCursor,
  bool hasMore = false,
}) {
  return UnifiedPropertyResponse(
    items: items,
    limit: limit,
    nextCursor: nextCursor,
    hasMore: hasMore,
  );
}

/// Builds a minimal [PropertyModel] for tests that need one.
PropertyModel testPropertyModel({int id = 100}) {
  return PropertyModel(
    id: id,
    title: 'Test Property $id',
    basePrice: 5000000,
    images: const <PropertyImageModel>[],
    isAvailable: true,
    viewCount: 0,
    likeCount: 0,
    interestCount: 0,
  );
}
