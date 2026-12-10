DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

String formatPkr(num amount) {
  final negative = amount < 0;
  final digits = amount.abs().round().toString();
  final buffer = StringBuffer();
  for (var index = 0; index < digits.length; index++) {
    final remaining = digits.length - index;
    if (index > 0 && remaining % 3 == 0) {
      buffer.write(',');
    }
    buffer.write(digits[index]);
  }
  return negative ? '-Rs $buffer' : 'Rs $buffer';
}

String formatDayMonth(DateTime date) {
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
  return '${date.day} ${months[date.month - 1]}';
}

String formatDayMonthYear(DateTime date) =>
    '${formatDayMonth(date)} ${date.year}';

double? parseAmount(String raw) {
  final cleaned = raw.replaceAll(',', '').trim();
  if (cleaned.isEmpty) return null;
  return double.tryParse(cleaned);
}

T enumByName<T extends Enum>(List<T> values, Object? raw) {
  final name = (raw ?? '').toString().trim().toLowerCase();
  for (final value in values) {
    if (value.name.toLowerCase() == name) return value;
  }
  throw FormatException('Unknown value $raw');
}

List<T> decodeList<T>(
  Object? json,
  T Function(Map<String, dynamic> json) decode,
) {
  final items = json as List<dynamic>? ?? const <dynamic>[];
  return items.map((item) => decode(item as Map<String, dynamic>)).toList();
}
