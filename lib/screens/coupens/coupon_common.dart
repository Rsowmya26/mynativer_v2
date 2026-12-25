// lib/screens/coupons/coupon_common.dart
import 'package:flutter/material.dart';
import '../../utils/response_decoder.dart';

class CP {
  static const white = Color(0xFFFFFFFF);
  static const accent = Color(0xFF3B6FFF);
  static const accentSoft = Color(0xFFEAEEFF);
  static const ink = Color(0xFF111318);
  static const inkLight = Color(0xFF6B7280);
  static const surface = Color(0xFFF2F4FA);
  static const border = Color(0xFFE4E8F0);
  static const success = Color(0xFF059669);
  static const danger = Color(0xFFDC2626);

  /// key -> (label, color)
  static const Map<String, (String, Color)> statuses = {
    'pending': ('Pending', Color(0xFFD97706)),
    'approved': ('Approved', success),
    'rejected': ('Rejected', danger),
    'used': ('Used', Color(0xFF7C3AED)),
    'expired': ('Expired', inkLight),
  };

  static const _months = [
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

  static int toInt(dynamic v) => num.tryParse('${v ?? ''}')?.toInt() ?? 0;
  static String str(dynamic v) => v?.toString() ?? '';
  static Map<String, dynamic> map(dynamic v) =>
      v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  static List<Map<String, dynamic>> list(dynamic v) =>
      v is List ? v.whereType<Map>().map(map).toList() : [];

  /// Accepts both {content: {...}} and a plain body; throws on error.
  static Map<String, dynamic> body(dynamic res) {
    if (res is! Map) throw Exception('Unexpected response');
    final root = map(decodeApiResponse(res)); // unpacks gzip responses
    final inner = root['content'] is Map ? map(root['content']) : root;
    if (root['error'] == true || inner['error'] == true) {
      throw Exception(inner['message'] ?? root['message'] ?? 'Request failed');
    }
    return inner;
  }

  static String date(dynamic v) {
    final d = DateTime.tryParse(str(v).replaceFirst(' ', 'T'));
    return d == null ? '-' : '${d.day} ${_months[d.month - 1]} ${d.year}';
  }

  static String reward(Map<String, dynamic> c) =>
      str(c['return_type']) == 'percentage'
          ? '${str(c['return_value'])}% off'
          : '₹${str(c['return_value'])} cashback';

  static String words(dynamic v) {
    final s = str(v).replaceAll('_', ' ');
    return s.isEmpty ? '-' : s[0].toUpperCase() + s.substring(1);
  }

  static BoxDecoration card({Color color = white}) => BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: border),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withOpacity(0.04),
        blurRadius: 14,
        offset: const Offset(0, 5),
      ),
    ],
  );

  static TextStyle text(
    double size, [
    FontWeight w = FontWeight.w500,
    Color c = ink,
  ]) => TextStyle(fontSize: size, fontWeight: w, color: c);

  static Widget pill(String label, Color color, {IconData? icon}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: color.withOpacity(0.11),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: text(11, FontWeight.w700, color),
          ),
        ),
      ],
    ),
  );

  /// Total + five statuses. Tappable filter circles when [onTap]
  /// is given; otherwise a row of titles with a row of counts.
  static Widget statusRow(
    Map<String, dynamic> summary, {
    String selected = '',
    ValueChanged<String>? onTap,
  }) {
    String count(String key) =>
        '${toInt(summary[key.isEmpty ? 'total' : key])}';

    // Filter circle: count inside the ring, label below.
    Widget filterCircle(String key, String label, Color color) {
      final on = selected == key;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onTap!(key),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 46,
                height: 46,
                alignment: Alignment.center,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? color : white,
                  border: Border.all(
                    color: key.isEmpty && !on ? border : color,
                    width: 2.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: color.withOpacity(on ? 0.35 : 0.12),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    count(key),
                    style: text(15, FontWeight.w800, on ? white : color),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: text(
                    11,
                    on ? FontWeight.w800 : FontWeight.w600,
                    on ? color : inkLight,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Read-only column used inside coupon cards: title above, count below.
    Widget countColumn(String key, String label) => Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: text(11, FontWeight.w600, inkLight)),
          ),
          const SizedBox(height: 4),
          Text(count(key), style: text(15, FontWeight.w800)),
        ],
      ),
    );

    final items = [
      ('', onTap == null ? 'Total' : 'All', onTap == null ? accent : inkLight),
      for (final e in statuses.entries) (e.key, e.value.$1, e.value.$2),
    ];

    if (onTap == null) {
      // Neutral colours, with a line above and between the columns.
      return Column(
        children: [
          const Divider(height: 1, thickness: 1, color: border),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final (n, i) in items.indexed) ...[
                if (n > 0) Container(width: 1, height: 28, color: border),
                countColumn(i.$1, i.$2),
              ],
            ],
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [for (final i in items) filterCircle(i.$1, i.$2, i.$3)],
      ),
    );
  }

  /// Campaign card shared by the list and detail screens.
  static Widget couponCard(Map<String, dynamic> c) {
    final active = str(c['is_active']) == 'true';
    final unit = str(c['unit']);
    return Ink(
      padding: const EdgeInsets.all(14),
      decoration: card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  str(c['campaign_name']),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text(16, FontWeight.w800),
                ),
              ),
              const SizedBox(width: 8),
              pill(active ? 'Active' : 'Inactive', active ? success : inkLight),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            str(c['qs_product_name']),
            style: text(12.5, FontWeight.w600, inkLight),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              pill(reward(c), success, icon: Icons.redeem_rounded),
              pill(
                '${c['min_qty']}–${c['max_qty']} $unit',
                accent,
                icon: Icons.scale_rounded,
              ),
              pill(
                '${c['validity_days']} days',
                accent,
                icon: Icons.event_rounded,
              ),
            ],
          ),
          const SizedBox(height: 12),
          statusRow(map(c['summary'])),
        ],
      ),
    );
  }

  static const spinner = Center(
    child: CircularProgressIndicator(strokeWidth: 2.5, color: accent),
  );

  static Widget message(
    IconData icon,
    String title,
    String hint, {
    VoidCallback? onRetry,
  }) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 42, color: accent),
          const SizedBox(height: 12),
          Text(title, style: text(16, FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            hint,
            textAlign: TextAlign.center,
            style: text(12.5, FontWeight.w500, inkLight),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}
