// lib/screens/LiveOrders/order_tracking_detail_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'order_tracking_screen.dart';

/// Price rule: always 2 decimals (rounded) + Indian digit grouping.
/// 5 -> 5.00 | 1234.5 -> 1,234.50 | 100000 -> 1,00,000.00 | 12345678.9 -> 1,23,45,678.90
String _formatPrice(num amount) {
  final value = amount.toDouble();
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

/// Qty display rule: unit "Count" -> whole number; any other unit -> 3 decimals.
/// No unit -> old behaviour (whole numbers without ".0", else trimmed decimals).
/// Count: 15 -> "15" | Kg: 1.5 -> "1.500" | Ltr: 0.2506 -> "0.251"
String _fmtQtyByUnit(dynamic raw, String unit) {
  final val = double.tryParse(raw.toString());
  if (val == null) return raw.toString();
  final u = unit.trim();
  if (u.toLowerCase() == 'count') return val.toStringAsFixed(0);
  if (u.isNotEmpty) return val.toStringAsFixed(3);
  if (val == val.roundToDouble()) return val.toInt().toString();
  var s = val.toString();
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

// ─────────────────────────────────────────────────────────────────────────────
// ORDER TRACKING DETAIL SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class OrderTrackingDetailScreen extends StatefulWidget {
  final TrackingOrderModel order;

  const OrderTrackingDetailScreen({super.key, required this.order});

  @override
  State<OrderTrackingDetailScreen> createState() =>
      _OrderTrackingDetailScreenState();
}

class _OrderTrackingDetailScreenState extends State<OrderTrackingDetailScreen> {
  // ── Design tokens (matching LiveOrderDetailScreen) ─────────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _disabledGrey = Color(0xFF9CA3AF);

  // Set of item IDs that have inline tracking expanded
  final Set<String> _expandedItemIds = {};

  @override
  void initState() {
    super.initState();
    // Expand all item trackings by default so user immediately sees tracking
    for (final item in widget.order.items) {
      _expandedItemIds.add(item.changeLogId);
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  String _maskStaffId(String id) {
    if (id.isEmpty) return id;
    if (id.length <= 4) return '*' * id.length;
    return '${'*' * 4}${id.substring(4)}';
  }

  String _maskId(String value, int hideCount) {
    if (value.isEmpty) return value;
    if (value.length <= hideCount) return '*' * value.length;
    return ('*' * hideCount) + value.substring(hideCount);
  }

  String _fmtDate(String raw) {
    if (raw.isEmpty) return raw;
    try {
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
      final datePart = raw.split(' ').first;
      final parts = datePart.split('-');
      if (parts.length != 3) return raw;
      final month = int.tryParse(parts[1]);
      if (month == null || month < 1 || month > 12) return raw;
      return '${parts[2]} ${months[month - 1]} ${parts[0]}';
    } catch (_) {
      return raw;
    }
  }

  String _fmtTime(String raw) {
    if (raw.isEmpty) return '';
    try {
      final parts = raw.trim().split(' ');
      if (parts.length >= 3) {
        final timeParts = parts[1].split(':');
        return '${timeParts[0]}:${timeParts[1]} ${parts[2]}';
      }
      return '';
    } catch (_) {
      return '';
    }
  }

  String _fmtTrackingTimestamp(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';

    DateTime? dt;

    // Handles "17/09/2026 04:00:45 PM" (DD/MM/YYYY or MM/DD/YYYY)
    final slashMatch = RegExp(
      r'^(\d{1,2})/(\d{1,2})/(\d{4})\s+(\d{1,2}):(\d{2}):(\d{2})\s*(AM|PM)$',
      caseSensitive: false,
    ).firstMatch(trimmed);

    if (slashMatch != null) {
      final p1 = int.parse(slashMatch.group(1)!);
      final p2 = int.parse(slashMatch.group(2)!);
      final year = int.parse(slashMatch.group(3)!);
      var hour = int.parse(slashMatch.group(4)!);
      final minute = int.parse(slashMatch.group(5)!);
      final second = int.parse(slashMatch.group(6)!);
      final ampm = slashMatch.group(7)!.toUpperCase();
      if (ampm == 'PM' && hour != 12) hour += 12;
      if (ampm == 'AM' && hour == 12) hour = 0;

      // In Indian dates "17/09/2026" p1 is day, p2 is month
      int day = p1;
      int month = p2;
      if (p1 > 12) {
        day = p1;
        month = p2;
      } else if (p2 > 12) {
        day = p2;
        month = p1;
      }
      try {
        dt = DateTime(year, month, day, hour, minute, second);
      } catch (_) {
        dt = null;
      }
    } else {
      dt =
          DateTime.tryParse(trimmed) ??
          DateTime.tryParse(trimmed.replaceFirst(' ', 'T'));
    }

    if (dt == null || dt.year <= 1) return raw;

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
    final dayStr = dt.day.toString().padLeft(2, '0');
    final monthStr = months[dt.month - 1];
    final yearStr = dt.year.toString();

    var hour12 = dt.hour % 12;
    if (hour12 == 0) hour12 = 12;
    final minuteStr = dt.minute.toString().padLeft(2, '0');
    final ampmLabel = dt.hour >= 12 ? 'pm' : 'am';

    return '$dayStr $monthStr $yearStr, $hour12:$minuteStr $ampmLabel';
  }

  String _fmtDuration(num? minutes) {
    if (minutes == null) return 'N/A';
    if (minutes < 1) return '< 1 min';
    if (minutes < 60) return '${minutes.toStringAsFixed(1)} mins';
    final hrs = (minutes / 60).floor();
    final mins = (minutes % 60).round();
    return '${hrs}h ${mins}m (${minutes.toStringAsFixed(0)} mins)';
  }

  String _fmtStageMins(num minutes) {
    return minutes > 1 ? '${minutes} mins' : '${minutes} min';
  }

  // Formats a qty-like value (e.g. "1.000", "0.500", "0.5"): drops the
  // decimal part entirely when it's zero, otherwise keeps only the
  // significant decimal digits (no trailing zeros).
  String _fmtQty(dynamic raw) {
    final val = double.tryParse(raw.toString());
    if (val == null) return raw.toString();
    if (val == val.roundToDouble()) {
      return val.toInt().toString();
    }
    String s = val.toString();
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '');
      s = s.replaceFirst(RegExp(r'\.$'), '');
    }
    return s;
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'perfect':
        return _success;
      case 'good':
        return const Color(0xFF0284C7);
      case 'delayed':
        return _danger;
      default:
        return _inkLight;
    }
  }

  Color _delayStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'delayed':
        return _danger;
      case 'good':
        return const Color(0xFF0284C7);
      case 'perfect':
        return _success;
      case 'pending':
        return _warning;
      default:
        return _inkLight;
    }
  }

  Color _paymentModeColor(String mode) {
    switch (mode.toLowerCase()) {
      case 'pod':
        return _warning;
      case 'online payment':
        return _accent;
      default:
        return _inkLight;
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    return Scaffold(
      backgroundColor: _surface,
      appBar: _buildAppBar(order),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildOrderHeader(order),
            const SizedBox(height: 14),
            _buildPerformanceCard(order),
            const SizedBox(height: 14),
            _buildInfoCard(order),
            const SizedBox(height: 16),
            _buildItemsSection(order),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(TrackingOrderModel order) {
    return AppBar(
      backgroundColor: _white,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
        onPressed: () => Navigator.pop(context),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Order Tracking Detail',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          Text(
            order.guoruId,
            style: const TextStyle(
              fontSize: 13,
              color: _inkLight,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
      actions: [
        if (order.mobileNumber.isNotEmpty) ...[
          IconButton(
            tooltip: 'Call',
            icon: const Icon(Icons.call_rounded, color: _accent, size: 22),
            onPressed: () async {
              final uri = Uri(scheme: 'tel', path: order.mobileNumber);
              if (await canLaunchUrl(uri)) launchUrl(uri);
            },
          ),
          IconButton(
            tooltip: 'SMS',
            icon: const Icon(Icons.sms_rounded, color: _success, size: 22),
            onPressed: () async {
              final uri = Uri(scheme: 'sms', path: order.mobileNumber);
              if (await canLaunchUrl(uri)) launchUrl(uri);
            },
          ),
          IconButton(
            tooltip: 'WhatsApp',
            icon: SizedBox(
              width: 22,
              height: 22,
              child: CustomPaint(painter: _WhatsAppIconPainter()),
            ),
            onPressed: () async {
              final cleaned = order.mobileNumber.replaceAll(
                RegExp(r'[^0-9]'),
                '',
              );
              final number = cleaned.startsWith('91') ? cleaned : '91$cleaned';
              final uri = Uri.parse('https://wa.me/$number');
              if (await canLaunchUrl(uri)) {
                launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
          ),
        ],
        if (order.latLong.isNotEmpty)
          IconButton(
            tooltip: 'Open in Maps',
            icon: const Icon(
              Icons.location_on_rounded,
              color: _danger,
              size: 22,
            ),
            onPressed: () async {
              final parts = order.latLong.split(',');
              final lat = parts.isNotEmpty ? parts[0].trim() : '';
              final lng = parts.length > 1 ? parts[1].trim() : '';
              final nativeUri = Uri.parse('geo:$lat,$lng?q=$lat,$lng');
              final webUri = Uri.parse(
                'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
              );
              try {
                await launchUrl(
                  nativeUri,
                  mode: LaunchMode.externalApplication,
                );
              } catch (_) {
                await launchUrl(webUri, mode: LaunchMode.externalApplication);
              }
            },
          ),
        const SizedBox(width: 4),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: _border),
      ),
    );
  }

  // ── Header Card ────────────────────────────────────────────────────────────
  Widget _buildOrderHeader(TrackingOrderModel order) {
    final isPaid = order.paymentStatus.toLowerCase() == 'paid';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_accent, _accentDeep],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: _accent.withOpacity(0.25),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Order ID',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                        letterSpacing: 0.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      order.guoruId,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _headerStat(
                Icons.inventory_2_rounded,
                '${order.itemsCount} Items',
              ),
              const SizedBox(width: 14),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.currency_rupee_rounded,
                    size: 15,
                    color: _white,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    _formatPrice(order.orderValue),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _white,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    isPaid ? Icons.check_rounded : Icons.close_rounded,
                    size: 14,
                    color:
                        isPaid
                            ? const Color(0xFF6EE7B7)
                            : const Color(0xFFFCA5A5),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              _headerStat(
                Icons.source_rounded,
                order.orderSource.isNotEmpty
                    ? order.orderSource
                    : 'Staff Order',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerStat(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: Colors.white70),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: _white,
          ),
        ),
      ],
    );
  }

  // ── Performance & Taken Minutes Card ───────────────────────────────────────
  Widget _buildPerformanceCard(TrackingOrderModel order) {
    final statusColor = _statusColor(order.overallStatus);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: order.hasDelay ? _danger.withOpacity(0.3) : _border,
          width: order.hasDelay ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.speed_rounded, color: statusColor, size: 18),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Tracking Performance',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: statusColor.withOpacity(0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      order.overallStatus,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Total Taken Minutes Row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.timer_outlined, size: 16, color: _inkLight),
                const SizedBox(width: 8),
                const Text(
                  'Total Taken Minutes:',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _inkLight,
                  ),
                ),
                const Spacer(),
                Text(
                  _fmtDuration(order.overallDurationMinutes),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ],
            ),
          ),

          // Stage Averages / Taken Minutes — vertical timeline
          if (order.stageAverages.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'Stage Averages & Taken Minutes',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 10),
            _buildStageAveragesTimeline(order),
          ],
        ],
      ),
    );
  }

  // Vertical dot timeline for per-stage averages, matching the order
  // tracking list screen's stage timeline style.
  Widget _buildStageAveragesTimeline(TrackingOrderModel order) {
    final entries = order.stageAverages.entries.toList();
    return Column(
      children: List.generate(entries.length, (index) {
        final entry = entries[index];
        final isLast = index == entries.length - 1;
        final isStageDelayed = order.delayedStages.contains(entry.key);
        final dotColor = isStageDelayed ? _danger : _success;
        final lineColor =
            isStageDelayed
                ? _danger.withOpacity(0.3)
                : _success.withOpacity(0.4);

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                child: Column(
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      margin: const EdgeInsets.only(top: 2),
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                        border: Border.all(color: dotColor, width: 2),
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 8,
                        color: _white,
                      ),
                    ),
                    if (!isLast)
                      Expanded(
                        child: Container(
                          width: 2,
                          margin: const EdgeInsets.symmetric(vertical: 2),
                          color: lineColor,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          entry.key,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isStageDelayed ? _danger : _ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: dotColor.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: dotColor.withOpacity(0.3)),
                        ),
                        child: Text(
                          _fmtStageMins(entry.value),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: dotColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  // ── Info Card (Customer & Order Info) ──────────────────────────────────────
  Widget _buildInfoCard(TrackingOrderModel order) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Order Info',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 12),
          _infoRow(
            Icons.person_rounded,
            'Customer',
            '${order.userName} (${_maskId(order.userId, 5)})',
          ),
          _infoRow(
            Icons.phone_rounded,
            'Mobile',
            order.mobileNumber +
                (order.alterMobileNumber.isNotEmpty
                    ? ' / ${order.alterMobileNumber}'
                    : ''),
          ),
          _infoRow(
            Icons.location_on_rounded,
            'Address',
            [
              order.address,
              order.area,
              order.city,
              order.pincode,
            ].where((s) => s.isNotEmpty).join(', '),
          ),
          _infoRow(
            Icons.people_rounded,
            'Cluster / Team',
            '${order.clusterName} / ${order.teamName}',
          ),
          _infoRow(
            Icons.calendar_today_rounded,
            'Delivery Date',
            '${_fmtDate(order.deliveryDate)} • ${order.deliverySlot} (${order.noon})',
          ),
          _infoRow(Icons.access_time_rounded, 'Placed On', order.orderPlacedOn),
          if (order.addedStaffName.isNotEmpty)
            _infoRow(
              Icons.badge_rounded,
              'Added By',
              '${order.addedStaffName} (${_maskId(order.addedStaffId, 4)})',
            ),
          // partial payments list their transaction ids in the popup instead
          _infoRowPayment(
            order.paymentStatus,
            order.paymentMode,
            _hasPartial(order) ? '' : order.transactionId,
          ),
          if (_hasPartial(order)) ...[
            const SizedBox(height: 10),
            _infoRowPartialPayment(order),
          ],
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: _inkLight),
          const SizedBox(width: 8),
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: _inkLight,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style: const TextStyle(
                fontSize: 13,
                color: _ink,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRowPayment(
    String paymentStatus,
    String paymentMode,
    String transactionId,
  ) {
    final isPaid = paymentStatus.toLowerCase() == 'paid';
    final color = _paymentModeColor(paymentMode);
    final icon = isPaid ? Icons.check_rounded : Icons.close_rounded;
    final label = isPaid ? 'Paid' : 'Unpaid';

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.payment_rounded, size: 15, color: _inkLight),
          const SizedBox(width: 8),
          const SizedBox(
            width: 96,
            child: Text(
              'Payment',
              style: TextStyle(
                fontSize: 13,
                color: _inkLight,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: (isPaid ? _success : _danger).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: (isPaid ? _success : _danger).withOpacity(0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 13, color: isPaid ? _success : _danger),
                      const SizedBox(width: 4),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          color: isPaid ? _success : _danger,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                if (paymentMode.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      paymentMode,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (transactionId.isNotEmpty)
                  Text(
                    '· $transactionId',
                    style: const TextStyle(
                      fontSize: 13,
                      color: _inkLight,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Partial payment ────────────────────────────────────────────────────────
  bool _hasPartial(TrackingOrderModel order) =>
      order.partialPayment != null && order.partialPayment!.payments.isNotEmpty;

  // Indian grouping, always 2 decimals (via _formatPrice).
  String _fmtMoney(double v) => _formatPrice(v);

  // Title + total paid (tap → transactions popup)
  Widget _infoRowPartialPayment(TrackingOrderModel order) {
    const green = Color(0xFF16A34A);
    final pp = order.partialPayment!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _showPartialPaymentsDialog(order),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Icon(Icons.pie_chart_rounded, size: 15, color: _inkLight),
            const SizedBox(width: 8),
            const SizedBox(
              width: 96,
              child: Padding(
                padding: EdgeInsets.only(right: 10),
                child: Text(
                  'Partial Payment',
                  style: TextStyle(
                    fontSize: 13,
                    color: _inkLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            Expanded(
              child: RichText(
                text: TextSpan(
                  children: [
                    const TextSpan(
                      text: '\u20B9',
                      style: TextStyle(
                        fontSize: 13,
                        color: green,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const TextSpan(text: '  '),
                    TextSpan(
                      text: _fmtMoney(pp.amountPaid),
                      style: const TextStyle(
                        fontSize: 18,
                        color: green,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 22, color: _inkLight),
          ],
        ),
      ),
    );
  }

  void _showPartialPaymentsDialog(TrackingOrderModel order) {
    const green = Color(0xFF16A34A);
    final pp = order.partialPayment!;

    Widget summary(String label, double v, {Color? color}) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13.5, color: _inkLight),
            ),
          ),
          Text(
            '\u20B9 ${_fmtMoney(v)}',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: color ?? _ink,
            ),
          ),
        ],
      ),
    );

    showDialog<void>(
      context: context,
      builder:
          (ctx) => Dialog(
            backgroundColor: _white,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 40,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380, maxHeight: 520),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Partial Payment',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => Navigator.pop(ctx),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 22,
                            color: _inkLight,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          summary('Order value', pp.orderValue),
                          summary('Paid so far', pp.amountPaid, color: green),
                          summary(
                            'Balance',
                            pp.balanceAmount,
                            color: pp.balanceAmount > 0 ? _danger : green,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Transactions (${pp.payments.length})',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: _inkLight,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: pp.payments.length,
                        separatorBuilder:
                            (_, __) =>
                                const Divider(height: 16, color: _border),
                        itemBuilder: (_, i) {
                          final p = pp.payments[i];
                          final when = _fmtTrackingTimestamp(p.paidAt);
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 26,
                                height: 26,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: green.withOpacity(0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  '#${p.installmentNo}',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: green,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '\u20B9 ${_fmtMoney(p.amount)}',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: _ink,
                                      ),
                                    ),
                                    if (when.isNotEmpty)
                                      Text(
                                        when,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: _inkLight,
                                        ),
                                      ),
                                    if (p.paymentId.isNotEmpty)
                                      SelectableText(
                                        p.paymentId,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: _inkLight,
                                        ),
                                      ),
                                    if (p.note.isNotEmpty ||
                                        p.staffName.isNotEmpty)
                                      Text(
                                        [
                                          if (p.note.isNotEmpty) p.note,
                                          if (p.staffName.isNotEmpty)
                                            p.staffName,
                                        ].join(' · '),
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: _inkLight,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
    );
  }

  // ── Items Section with Tracking ────────────────────────────────────────────
  Widget _buildItemsSection(TrackingOrderModel order) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Order Items with Tracking',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const Spacer(),
            Text(
              '${order.items.length} ${order.items.length == 1 ? 'item' : 'items'}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _inkLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (int i = 0; i < order.items.length; i++)
          _buildItemCard(order.items[i], i + 1),
      ],
    );
  }

  Widget _buildItemCard(TrackingItemModel item, int serialNo) {
    final isExpanded = _expandedItemIds.contains(item.changeLogId);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        setState(() {
          if (isExpanded) {
            _expandedItemIds.remove(item.changeLogId);
          } else {
            _expandedItemIds.add(item.changeLogId);
          }
        });
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color:
                item.canceled
                    ? _danger.withOpacity(0.3)
                    : (item.isDelayed ? _danger.withOpacity(0.3) : _border),
            width: (item.canceled || item.isDelayed) ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.02),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row 1: S.No avatar, Product name & Delay badge
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    margin: const EdgeInsets.only(top: 1),
                    decoration: BoxDecoration(
                      color:
                          item.canceled
                              ? _disabledGrey.withOpacity(0.15)
                              : _accent.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$serialNo',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: item.canceled ? _disabledGrey : _accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.productName,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: item.canceled ? _inkLight : _ink,
                            decoration:
                                item.canceled
                                    ? TextDecoration.lineThrough
                                    : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (item.isDelayed)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _danger.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Delayed',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: _danger,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),

              // Cancellation alert (if canceled)
              if (item.canceled) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _danger.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _danger.withOpacity(0.25)),
                  ),
                  child: Row(
                    children: const [
                      Icon(Icons.cancel_rounded, size: 14, color: _danger),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Item Canceled',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _danger,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 10),

              // Stats row (Qty, Rate, Price, Total)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _itemStat(
                        'Qty',
                        '${_fmtQtyByUnit(item.qsQty, item.qsUnit)} ${item.qsUnit}'.trim(),
                        _ink,
                      ),
                    ),
                    Container(width: 1, height: 28, color: _border),
                    Expanded(
                      child: _itemStat(
                        'Rate',
                        _formatPrice(item.rate),
                        _ink,
                        isCurrency: true,
                      ),
                    ),
                    Container(width: 1, height: 28, color: _border),
                    Expanded(
                      child: _itemStat(
                        'Price',
                        _formatPrice(item.price),
                        _accent,
                        isCurrency: true,
                      ),
                    ),
                  ],
                ),
              ),

              // Average stage delay banner for this item (if present)
              if (item.avgStageDelayMinutes != null &&
                  item.avgStageDelayMinutes! > 0) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(
                      Icons.timelapse_rounded,
                      size: 13,
                      color: _warning,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Avg Stage Delay: ${item.avgStageDelayMinutes!.toStringAsFixed(1)} mins',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: _inkLight,
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 10),
              Divider(height: 1, color: _border),
              const SizedBox(height: 8),

              // Tracking toggle indicator (whole card is tappable to expand/collapse)
              Row(
                children: [
                  const Icon(Icons.timeline_rounded, size: 15, color: _accent),
                  const SizedBox(width: 5),
                  Text(
                    isExpanded
                        ? 'Hide Tracking Steps'
                        : 'View Tracking Steps (${item.tracking.length})',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _accent,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: _accent,
                  ),
                ],
              ),

              if (isExpanded) ...[
                const SizedBox(height: 12),
                _buildTimelineList(item.tracking),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _itemStat(
    String label,
    String value,
    Color color, {
    bool isCurrency = false,
  }) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            color: _inkLight,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isCurrency) ...[
              const Icon(
                Icons.currency_rupee_rounded,
                size: 11,
                color: _inkLight,
              ),
              const SizedBox(width: 2),
            ],
            Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Timeline List ──────────────────────────────────────────────────────────
  Widget _buildTimelineList(List<TrackingStepModel> steps) {
    if (steps.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'No tracking steps recorded yet',
          style: TextStyle(fontSize: 12, color: _inkLight),
        ),
      );
    }

    return Column(
      children: List.generate(steps.length, (index) {
        final step = steps[index];
        final isLast = index == steps.length - 1;
        final formattedTime = _fmtTrackingTimestamp(step.timestamp);
        final isDelayed = step.delayStatus.toLowerCase() == 'delayed';
        final dotColor =
            step.completed ? (isDelayed ? _danger : _success) : _border;
        final lineColor =
            step.completed
                ? (isDelayed
                    ? _danger.withOpacity(0.3)
                    : _success.withOpacity(0.4))
                : _border;

        final delayColor = _delayStatusColor(step.delayStatus);

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Timeline vertical track
              SizedBox(
                width: 22,
                child: Column(
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      margin: const EdgeInsets.only(top: 2),
                      decoration: BoxDecoration(
                        color: step.completed ? dotColor : _surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: dotColor, width: 2),
                      ),
                      child:
                          step.completed
                              ? const Icon(
                                Icons.check_rounded,
                                size: 8,
                                color: _white,
                              )
                              : null,
                    ),
                    if (!isLast)
                      Expanded(
                        child: Container(
                          width: 2,
                          margin: const EdgeInsets.symmetric(vertical: 2),
                          color: lineColor,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Content
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              step.stage,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: step.completed ? _ink : _inkLight,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          // Delay status pill
                          if (step.delayStatus.isNotEmpty &&
                              step.delayStatus != 'Pending' &&
                              step.delayStatus != 'N/A')
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: delayColor.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: delayColor.withOpacity(0.3),
                                ),
                              ),
                              child: Text(
                                step.delayMinutes != null
                                    ? '${step.delayStatus} (${_fmtStageMins(step.delayMinutes!)})'
                                    : step.delayStatus,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: delayColor,
                                ),
                              ),
                            )
                          else if (step.delayStatus == 'Pending')
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: _surface,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'Pending',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: _inkLight,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (formattedTime.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          formattedTime,
                          style: const TextStyle(
                            fontSize: 11,
                            color: _inkLight,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                      if (step.staffName.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(
                              Icons.person_outline_rounded,
                              size: 12,
                              color: _inkLight,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              step.staffName +
                                  (step.staffId.isNotEmpty
                                      ? ' (${_maskStaffId(step.staffId)})'
                                      : ''),
                              style: const TextStyle(
                                fontSize: 11,
                                color: _inkLight,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (step.paymentMode.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            const Icon(
                              Icons.payment_rounded,
                              size: 12,
                              color: _inkLight,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              step.paymentMode,
                              style: const TextStyle(
                                fontSize: 11,
                                color: _inkLight,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (step.deliveryClusterName.isNotEmpty ||
                          step.deliveryClusterId.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            const Icon(
                              Icons.map_rounded,
                              size: 12,
                              color: _inkLight,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Cluster: ${step.deliveryClusterName.isNotEmpty ? step.deliveryClusterName : step.deliveryClusterId}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: _inkLight,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (step.cancelReason.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _danger.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Reason: ${step.cancelReason}${step.canceledByRole.isNotEmpty ? ' (by ${step.canceledByRole})' : ''}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: _danger,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

// ── WhatsApp icon painter ───────────────────────────────────────────────────
class _WhatsAppIconPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFF25D366);
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      size.width / 2,
      bg,
    );

    final fg =
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.09
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;

    final path = Path();
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width * 0.28;
    path.addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));
    canvas.drawPath(path, fg..style = PaintingStyle.stroke);

    final tail =
        Path()
          ..moveTo(cx - r * 0.3, cy + r * 0.85)
          ..lineTo(cx - r * 0.9, cy + r * 1.4)
          ..lineTo(cx + r * 0.2, cy + r * 0.95);
    canvas.drawPath(
      tail,
      fg
        ..style = PaintingStyle.fill
        ..color = const Color(0xFF25D366),
    );
    canvas.drawPath(
      tail,
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.07
        ..strokeJoin = StrokeJoin.round,
    );

    final phone =
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.08
          ..strokeCap = StrokeCap.round;
    final phonePath =
        Path()
          ..moveTo(cx - r * 0.45, cy - r * 0.6)
          ..quadraticBezierTo(
            cx - r * 0.6,
            cy - r * 0.1,
            cx - r * 0.1,
            cy + r * 0.15,
          )
          ..quadraticBezierTo(
            cx + r * 0.3,
            cy + r * 0.5,
            cx + r * 0.55,
            cy + r * 0.3,
          );
    canvas.drawPath(phonePath, phone);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
