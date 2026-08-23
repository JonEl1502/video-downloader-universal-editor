/// Build-time configuration.
///
/// The resolver endpoint is the one piece of this app that cannot live on the
/// device: turning a page URL (a Reel, a Short, a post) into a media URL means
/// running an extractor that tracks each platform's private endpoints. Point
/// this at a service that does that and the whole intake flow works end to end;
/// leave it empty and Siphon still saves any direct media link.
class AppConfig {
  AppConfig._();

  /// `--dart-define=RESOLVER_ENDPOINT=https://example.com/resolve`
  static const String resolverEndpoint = String.fromEnvironment(
    'RESOLVER_ENDPOINT',
  );

  /// Optional bearer token for that endpoint.
  static const String resolverToken = String.fromEnvironment('RESOLVER_TOKEN');

  static bool get hasResolver => resolverEndpoint.isNotEmpty;

  /// Desktop UA — some CDNs serve differently (or not at all) to unknown agents.
  static const String userAgent =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0 Safari/537.36';

  static const Duration connectTimeout = Duration(seconds: 20);
  static const Duration receiveTimeout = Duration(minutes: 30);

  /// Downloads run one at a time so the progress bar means something.
  static const int maxConcurrentDownloads = 1;
}
