/// App route names.
class AppRoutes {
  AppRoutes._();

  /// The chassis — Get / Queue / Library.
  static const String shell = '/';

  /// Full-screen editor for one library item.
  static const String editor = '/editor';

  /// Records a clip and returns it as a LibraryItem.
  static const String camera = '/camera';

  /// The finished piece, played end to end before it is rendered.
  static const String review = '/review';
}
