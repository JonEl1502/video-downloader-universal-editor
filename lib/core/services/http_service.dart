import 'package:dio/dio.dart';

import '../config/app_config.dart';

/// Singleton HTTP client. Every request the app makes — probing a link,
/// asking the resolver, pulling bytes — goes through this one Dio instance so
/// timeouts, the user agent and redirect handling are set in a single place.
class HttpService {
  static final HttpService _instance = HttpService._internal();
  factory HttpService() => _instance;
  HttpService._internal();

  late final Dio _dio;
  bool _initialized = false;

  Dio get client => _dio;

  void init() {
    if (_initialized) return;
    _dio = Dio(
      BaseOptions(
        connectTimeout: AppConfig.connectTimeout,
        receiveTimeout: AppConfig.receiveTimeout,
        followRedirects: true,
        maxRedirects: 8,
        headers: {'User-Agent': AppConfig.userAgent},
        // Media CDNs answer 206 for ranged reads and 403 for hotlinking; let
        // both reach the caller so they can be reported properly.
        validateStatus: (status) => status != null && status < 500,
      ),
    );
    _initialized = true;
  }

  /// Ask what is at [url] without pulling the body. Falls back to a ranged GET
  /// because a fair number of CDNs refuse HEAD outright.
  Future<Response<dynamic>> probe(
    String url, {
    Map<String, String> headers = const {},
  }) async {
    try {
      final response = await _dio.head<dynamic>(
        url,
        options: Options(headers: headers),
      );
      if (response.statusCode != 405 && response.statusCode != 403) {
        return response;
      }
    } on DioException {
      // Fall through to the ranged GET.
    }

    return _dio.get<dynamic>(
      url,
      options: Options(
        headers: {...headers, 'Range': 'bytes=0-0'},
        responseType: ResponseType.stream,
      ),
    );
  }

  /// Total size of the body, from Content-Length or a Content-Range tail.
  static int? contentLength(Headers headers) {
    final range = headers.value('content-range');
    if (range != null) {
      final total = range.split('/').last.trim();
      final parsed = int.tryParse(total);
      if (parsed != null && parsed > 0) return parsed;
    }
    final length = int.tryParse(headers.value('content-length') ?? '');
    return (length != null && length > 0) ? length : null;
  }

  static bool supportsRanges(Headers headers) =>
      (headers.value('accept-ranges') ?? '').toLowerCase().contains('bytes');
}
