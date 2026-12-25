// lib/screens/PreOrders/format_utils.dart
//
// Shared qty / price formatting. Same rules as live_order_detail_screen.dart
// (_formatPrice / _formatQtyWithUnit / _fmtQty) so every screen shows
// numbers the same way.

/// Price rule: always 2 decimals (rounded) + Indian digit grouping (no symbol).
/// 5 -> 5.00 | 1234.5 -> 1,234.50 | 100000 -> 1,00,000.00 | 12345678.9 -> 1,23,45,678.90
String formatPrice(double value) {
  if (value.isNaN || value.isInfinite) return '0.00';
  final negative = value < 0;
  final parts = value.abs().toStringAsFixed(2).split('.');
  final intPart = parts[0];
  final decPart = parts[1];

  String grouped;
  if (intPart.length <= 3) {
    grouped = intPart;
  } else {
    final last3 = intPart.substring(intPart.length - 3);
    var rest = intPart.substring(0, intPart.length - 3);
    final chunks = <String>[];
    while (rest.length > 2) {
      chunks.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) chunks.insert(0, rest);
    grouped = '${chunks.join(',')},$last3';
  }
  return '${negative ? '-' : ''}$grouped.$decPart';
}

/// Same as [formatPrice] with a leading rupee sign: 2700 -> "₹2,700.00",
/// -50 -> "-₹50.00".
String formatRupee(double value) {
  final s = formatPrice(value);
  return s.startsWith('-') ? '-₹${s.substring(1)}' : '₹$s';
}

/// Qty with no unit: whole numbers drop the decimal entirely (1.000 -> "1"),
/// fractional values keep only their significant digits (0.500 -> "0.5").
String fmtQty(double n) {
  if (n.isNaN || n.isInfinite) return '0';
  if (n == n.roundToDouble()) return n.toInt().toString();
  String s = n.toString();
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

/// Qty rule: unit "Count" -> whole number (no decimals);
/// any other unit -> rounded to 3 decimals; no unit -> [fmtQty].
/// Count: 15 -> "15 Count" | Kg: 1.5 -> "1.500 Kg" | Ltr: 0.2506 -> "0.251 Ltr"
String formatQtyWithUnit(double n, String unit) {
  final u = unit.trim();
  if (u.isEmpty) return fmtQty(n);
  if (n.isNaN || n.isInfinite) return '0 $u';
  if (u.toLowerCase() == 'count') return '${n.toStringAsFixed(0)} $u';
  return '${n.toStringAsFixed(3)} $u';
}
