import 'package:ghar360/core/data/models/property_model.dart';
import 'package:ghar360/core/data/models/unified_filter_model.dart';
import 'package:ghar360/core/data/models/unified_property_response.dart';
import 'package:ghar360/core/network/api_client.dart';
import 'package:ghar360/core/network/api_paths.dart';
import 'package:ghar360/core/network/cache_policy.dart';
import 'package:ghar360/core/network/response_parser.dart';
import 'package:ghar360/core/utils/app_exceptions.dart';
import 'package:ghar360/core/utils/debug_logger.dart';

/// Remote datasource for property data.
/// Handles API communication and response parsing.
class PropertiesRemoteDatasource {
  final ApiClient _apiClient;

  PropertiesRemoteDatasource(this._apiClient);

  /// Fetches properties from the API.
  Future<UnifiedPropertyResponse> fetchProperties({
    required double latitude,
    required double longitude,
    required double radiusKm,
    required UnifiedFilterModel filters,
    String? cursor,
    int limit = 20,
    bool excludeSwiped = false,
    bool useCache = true,
  }) async {
    DebugLogger.debug('Fetching properties with location and radius');

    final queryParams = {
      ...filters.toPageQueryParams(
        limit: limit,
        cursor: cursor,
        latitude: latitude,
        longitude: longitude,
        radiusKm: radiusKm,
      ),
      if (excludeSwiped) 'exclude_swiped': 'true',
    };

    DebugLogger.debug('Property query fields: ${queryParams.keys.join(',')}');

    final response = await _apiClient.get(
      ApiPaths.properties,
      queryParams: queryParams,
      useCache: useCache,
      requireAuth: _apiClient.signedIn,
    );

    return _parsePropertiesResponse(response);
  }

  /// Fetches a single property by ID.
  ///
  /// Optional auth: the endpoint is public (shared `/p/:id` deep links must
  /// work signed out) but still enriches liked-status for signed-in users.
  /// The ETag cache is off here: the detail has its own scoped cache, and the server marks a
  /// signed-in response `private, no-store` (see [markCachePolicy]).
  Future<PropertyModel> fetchPropertyById(String propertyId) async {
    final response = await _apiClient.get(
      ApiPaths.propertyById(propertyId),
      useCache: false,
      requireAuth: false,
    );
    final PropertyModel property;
    try {
      property = _parseProperty(ResponseParser.object(response.body));
    } catch (error, stack) {
      throw _malformed(error, stack);
    }
    return markCachePolicy(property, response.headers);
  }

  /// Searches properties by query.
  Future<UnifiedPropertyResponse> searchProperties({
    required String query,
    double? latitude,
    double? longitude,
    double? radiusKm,
    UnifiedFilterModel? filters,
    String? cursor,
    int limit = 20,
    bool excludeSwiped = false,
    bool useCache = true,
  }) async {
    final queryParams = {
      ...(filters ?? const UnifiedFilterModel()).toPageQueryParams(
        limit: limit,
        cursor: cursor,
        latitude: latitude,
        longitude: longitude,
        radiusKm: radiusKm,
      ),
      'q': query,
      if (excludeSwiped) 'exclude_swiped': 'true',
    };

    final response = await _apiClient.get(
      ApiPaths.properties,
      queryParams: queryParams,
      useCache: useCache,
      requireAuth: _apiClient.signedIn,
    );
    return _parsePropertiesResponse(response);
  }

  PropertyModel _parseProperty(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! int || id <= 0) {
      throw const FormatException('Property response has no valid identity.');
    }
    return PropertyModel.fromJson(json);
  }

  ServerException _malformed(Object error, StackTrace stack) {
    DebugLogger.error('Property response rejected', error.runtimeType, stack);
    return ServerException(
      'The service returned an invalid property response.',
      code: 'MALFORMED_RESPONSE',
    );
  }

  /// A `CursorPage[Property]`. A row that cannot be read fails the page: dropping it would make a
  /// partial page look complete and advance its cursor past a missing property.
  UnifiedPropertyResponse _parsePropertiesResponse(ApiResponse response) {
    try {
      final body = ResponseParser.object(response.body);
      final items = body['items'];
      if (items is! List) {
        throw const FormatException('Property response has no list of items.');
      }
      for (final item in items) {
        final id = (item as Map)['id'];
        if (id is! int || id <= 0) {
          throw const FormatException('Property response has no valid identity.');
        }
      }
      return markCachePolicy(UnifiedPropertyResponse.fromJson(body), response.headers);
    } catch (error, stack) {
      throw _malformed(error, stack);
    }
  }
}
