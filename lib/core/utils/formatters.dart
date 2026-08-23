/// Human-readable sizes, rates and clocks. Every number the UI shows in mono
/// type comes through here so the formatting stays consistent.
class Formatters {
  Formatters._();

  static const List<String> _units = ['B', 'KB', 'MB', 'GB', 'TB'];

  /// 48.6 MB — one decimal above a megabyte, none below.
  static String bytes(int value) {
    if (value <= 0) return '0 B';
    var size = value.toDouble();
    var unit = 0;
    while (size >= 1024 && unit < _units.length - 1) {
      size /= 1024;
      unit++;
    }
    final digits = unit >= 2 && size < 100 ? 1 : 0;
    return '${size.toStringAsFixed(digits)} ${_units[unit]}';
  }

  /// 3.2 MB/s
  static String rate(double bytesPerSecond) =>
      '${bytes(bytesPerSecond.round())}/s';

  /// 0:41, or 1:02:03 once it passes an hour.
  static String duration(Duration value) {
    final hours = value.inHours;
    final minutes = value.inMinutes.remainder(60);
    final seconds = value.inSeconds.remainder(60);
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:$ss';
    }
    return '$minutes:$ss';
  }

  /// 00:27 — the editor's fixed-width timecode.
  static String timecode(Duration value) {
    final minutes = value.inMinutes.toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  /// 2m 14s left
  static String eta(int remainingBytes, double bytesPerSecond) {
    if (bytesPerSecond <= 0) return '—';
    final seconds = (remainingBytes / bytesPerSecond).round();
    if (seconds < 60) return '${seconds}s left';
    final minutes = seconds ~/ 60;
    if (minutes < 60) return '${minutes}m ${seconds % 60}s left';
    return '${minutes ~/ 60}h ${minutes % 60}m left';
  }

  /// today / yesterday / 12 Aug
  static String age(DateTime when) {
    final now = DateTime.now();
    final date = DateTime(when.year, when.month, when.day);
    final today = DateTime(now.year, now.month, now.day);
    final days = today.difference(date).inDays;
    if (days == 0) return 'today';
    if (days == 1) return 'yesterday';
    if (days < 7) return '${days}d ago';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${when.day} ${months[when.month - 1]}';
  }
}
