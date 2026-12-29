/// Shared lossless grouped count formatter used across the entire ANTIC UI.
///
/// Preserves EVERY digit without trimming while keeping large numbers scannable:
/// - `654` -> `654`
/// - `3,000` -> `3k`
/// - `3,300` -> `3.3k`
/// - `3,365` -> `3.3k65`
/// - `2,203,365` -> `2.2M3.3k65`
/// - `2,234,654` -> `2.2M34.6k54`
String formatCompactCount(num value) {
  final negative = value < 0;
  final n = value.abs().round();
  final prefix = negative ? '-' : '';
  return '$prefix${_formatPositive(n)}';
}

String _formatPositive(int n) {
  if (n < 1000) return '$n';

  if (n >= 1000000000) {
    final whole = n ~/ 1000000000;
    final sub = (n % 1000000000) ~/ 100000000;
    final rem = n % 100000000;
    final head = sub > 0 ? '$whole.${sub}B' : '${whole}B';
    if (rem == 0) return head;
    return '$head${_formatPositive(rem)}';
  }

  if (n >= 1000000) {
    final whole = n ~/ 1000000;
    final sub = (n % 1000000) ~/ 100000;
    final rem = n % 100000;
    final head = sub > 0 ? '$whole.${sub}M' : '${whole}M';
    if (rem == 0) return head;
    return '$head${_formatPositive(rem)}';
  }

  // 1,000 .. 999,999
  final whole = n ~/ 1000;
  final sub = (n % 1000) ~/ 100;
  final rem = n % 100;
  final head = sub > 0 ? '$whole.${sub}k' : '${whole}k';
  if (rem == 0) return head;
  final remStr = rem < 10 ? '0$rem' : '$rem';
  return '$head$remStr';
}
