import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/env.dart';
import '../utils/logger.dart';
import 'api_exception.dart';

/// Thin HTTP client for the Scorvia proxy.
///
/// The proxy mirrors the API-Sports URL layout under `/v1/{sport}/...` and
/// returns the provider's JSON envelope untouched:
/// `{ get, parameters, errors, results, paging, response }`.
class ApiClient {
  ApiClient({Dio? dio, String? baseUrl})
    : _baseUrl = baseUrl ?? Env.apiBaseUrl,
      _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 20),
              responseType: ResponseType.json,
              headers: {
                'Accept': 'application/json',
                if (Env.clientToken.isNotEmpty) 'X-Client-Token': Env.clientToken,
              },
            ),
          );

  final Dio _dio;
  final String _baseUrl;

  /// In-flight de-duplication: identical concurrent requests share one call.
  final Map<String, Future<List<dynamic>>> _inFlight = {};

  /// When the provider says we are rate limited, back off until this time.
  DateTime? _blockedUntil;

  bool get isConfigured => _baseUrl.isNotEmpty;

  Future<List<dynamic>> get(String sport, String path, [Map<String, Object?> query = const {}]) {
    if (!isConfigured) {
      return Future.error(const AppException(AppErrorKind.notConfigured));
    }
    final blocked = _blockedUntil;
    if (blocked != null && DateTime.now().isBefore(blocked)) {
      return Future.error(const AppException(AppErrorKind.rateLimited));
    }
    final params = <String, String>{
      for (final e in query.entries)
        if (e.value != null) e.key: '${e.value}',
    };
    final key = requestKey(sport, path, params);
    return _inFlight[key] ??= _send(sport, path, params).whenComplete(() => _inFlight.remove(key));
  }

  static String requestKey(String sport, String path, Map<String, Object?> params) {
    final keys = params.keys.where((k) => params[k] != null).toList()..sort();
    return '$sport$path?${keys.map((k) => '$k=${params[k]}').join('&')}';
  }

  Future<List<dynamic>> _send(String sport, String path, Map<String, String> params) async {
    final base = _baseUrl.endsWith('/') ? _baseUrl.substring(0, _baseUrl.length - 1) : _baseUrl;
    final url = '$base/v1/$sport$path';
    try {
      final res = await _dio.get<dynamic>(url, queryParameters: params);
      final body = res.data;
      if (body is! Map) throw const AppException(AppErrorKind.server, 'Malformed response');
      _throwOnProviderErrors(body['errors']);
      final response = body['response'];
      if (response is List) return response;
      if (response is Map) return [response];
      return const [];
    } on DioException catch (e) {
      throw _mapDio(e);
    }
  }

  void _throwOnProviderErrors(Object? errors) {
    // API-Sports returns `errors: []` when fine, or an object like
    // `{"requests": "You have reached the request limit for the day"}`.
    if (errors is Map && errors.isNotEmpty) {
      final text = errors.values.join(' ');
      final keys = errors.keys.map((k) => '$k'.toLowerCase()).join(' ');
      if (keys.contains('request') || keys.contains('rate') || text.toLowerCase().contains('limit')) {
        _blockedUntil = DateTime.now().add(const Duration(minutes: 1));
        throw AppException(AppErrorKind.rateLimited, text);
      }
      if (keys.contains('token') || keys.contains('key')) {
        throw AppException(AppErrorKind.unauthorized, text);
      }
      throw AppException(AppErrorKind.provider, text);
    }
    if (errors is List && errors.isNotEmpty) {
      throw AppException(AppErrorKind.provider, errors.join(' '));
    }
  }

  AppException _mapDio(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return const AppException(AppErrorKind.timeout);
      case DioExceptionType.connectionError:
        return const AppException(AppErrorKind.offline);
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode ?? 0;
        if (code == 429) {
          final retryAfter = int.tryParse(e.response?.headers.value('retry-after') ?? '');
          _blockedUntil = DateTime.now().add(Duration(seconds: retryAfter ?? 30));
          return const AppException(AppErrorKind.rateLimited);
        }
        if (code == 401 || code == 403) return const AppException(AppErrorKind.unauthorized);
        return AppException(AppErrorKind.server, 'HTTP $code');
      case DioExceptionType.unknown:
        if (e.error is SocketException) return const AppException(AppErrorKind.offline);
        log.w('Unknown network error', e);
        return AppException(AppErrorKind.unknown, kDebugMode ? '${e.error}' : null);
      default:
        return const AppException(AppErrorKind.unknown);
    }
  }
}
