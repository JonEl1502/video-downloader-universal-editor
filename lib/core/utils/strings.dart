import 'package:characters/characters.dart';

/// Text handling that survives real-world titles.
class Strings {
  Strings._();

  /// Shorten to [max] visible characters.
  ///
  /// Never use `substring` on text that came from the world: an emoji is two
  /// UTF-16 code units and a flag or skin-tone emoji is several, so cutting by
  /// index can leave half a character behind — which Flutter refuses to paint,
  /// taking the whole list down with it. Grapheme clusters are the unit a
  /// reader actually sees, so that is what gets counted here.
  static String truncate(String value, int max, {String ellipsis = ''}) {
    final characters = value.characters;
    if (characters.length <= max) return value;
    return characters.take(max).toString() + ellipsis;
  }

  /// Strip anything that cannot be rendered — lone surrogates that arrived
  /// already broken from a filename or a scraped title.
  static String sanitize(String value) {
    final buffer = StringBuffer();
    final units = value.codeUnits;
    for (var i = 0; i < units.length; i++) {
      final unit = units[i];
      final isHighSurrogate = unit >= 0xD800 && unit <= 0xDBFF;
      final isLowSurrogate = unit >= 0xDC00 && unit <= 0xDFFF;

      if (isHighSurrogate) {
        final next = i + 1 < units.length ? units[i + 1] : 0;
        if (next >= 0xDC00 && next <= 0xDFFF) {
          buffer.writeCharCode(unit);
          buffer.writeCharCode(next);
          i++;
        }
        // An unpaired high surrogate is dropped.
        continue;
      }
      if (isLowSurrogate) continue; // unpaired low surrogate
      buffer.writeCharCode(unit);
    }
    return buffer.toString();
  }

  /// Sanitize, then shorten — what any title from a file or a page goes
  /// through before it reaches a widget.
  static String safeTitle(String value, {int max = 120}) =>
      truncate(sanitize(value).trim(), max);
}
