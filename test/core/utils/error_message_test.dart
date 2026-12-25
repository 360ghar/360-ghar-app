import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/storage/app_database.dart';
import 'package:ghar360/core/translations/app_messages.dart';
import 'package:ghar360/core/utils/app_exceptions.dart';
import 'package:ghar360/core/utils/error_message.dart';
import 'package:ghar360/features/auth/data/auth_failure.dart';

void main() {
  test('every failure type and code shows a translated message, never backend text', () {
    // Exhaustive over the failure types and the codes that the two maps name, plus unknown ones.
    const codes = [
      null, '', 'made_up_code', 'TIMEOUT', 'CONNECTION_TIMEOUT', 'CANCELLED', 'FORBIDDEN', //
      'PERMISSION_DENIED', 'USER_ACCESS_DENIED', 'USER_INACTIVE', 'RATE_LIMITED', 'CONFLICT',
      'TOO_MANY_REQUESTS', 'LOCATION_DISABLED', 'LOCATION_DENIED', 'LOCATION_DENIED_FOREVER',
      'invalid_credentials', 'otp_expired', 'over_request_rate_limit', 'user_already_exists',
      'over_email_send_rate_limit', 'over_sms_send_rate_limit', 'email_exists', 'phone_exists',
      'LOCAL_STORAGE_FAILED', 'user_cancelled',
    ];
    const secret = 'backend text';
    for (final code in codes) {
      final failures = <Object?>[
        null,
        Exception(secret),
        StorageFailure(secret, code: code ?? 'X'),
        CacheException(secret, code: code),
        NetworkException(secret, code: code),
        ValidationException(secret, code: code),
        NotFoundException(secret, code: code),
        LocationException(secret, code: code),
        RateLimitException(secret, code: code),
        for (final status in [null, 401, 403]) ...[
          AuthenticationException(secret, code: code, statusCode: status),
        ],
        for (final status in [null, 404, 409, 500]) ...[
          ApiException(secret, code: code, statusCode: status),
          ServerException(secret, code: code, statusCode: status),
        ],
      ];
      for (final failure in failures) {
        final keys = [
          errorMessageKey(failure),
          authFailureMessageKey(failure is AppException ? failure : null),
          if (failure != null) authFailureMessageKey(authFailure(failure)),
        ];
        for (final key in keys) {
          for (final MapEntry(key: locale, value: messages) in appMessages.entries) {
            expect(messages[key], isNotNull, reason: '$key in $locale for $failure / $code');
          }
        }
        // A wait is offered only for a failure that a later attempt can fix.
        if (retryWaitOf(failure) != null) expect(isRetryableFailure(failure), isTrue);
      }
    }
  });
}
