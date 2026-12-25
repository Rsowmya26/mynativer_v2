// lib/screens/PackageOrders/package_orders_screen.dart
//
// Package Orders list — filter UI laid out like Live Orders
// (search + filter button, segmented status tabs, advanced filter sheet),
// cards styled like Plan_Package.html, logic ported from package_orders.php.
//
// The detail / schedule view lives in package_order_detail_screen.dart.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import 'package_cancel_screen.dart';
import 'package_order_detail_screen.dart';
import 'package_activation.dart' as pa;

// ═════════════════════════════════════════════════════════════════════════════
// MODELS
// ═════════════════════════════════════════════════════════════════════════════

class PkgTheme {
  PkgTheme._();
  static const Color primary = Color(0xFF3B6FFF);
  static const Color primaryDark = Color(0xFF6C4EFF);
  static const Color tint = Color(0xFFEAEEFF);
  static const Color tint2 = Color(0xFFF5F7FF);
  static const Color bg = Color(0xFFF2F4FA);
  static const Color card = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF111318);
  static const Color muted = Color(0xFF6B7280);
  static const Color line = Color(0xFFE4E8F0);
  static const Color accent = Color(0xFFF59E0B);
  static const Color danger = Color(0xFFEF4444);
  static const Color success = Color(0xFF10B981);
  static const Color info = Color(0xFF3B82F6);
  static const List<Color> gradient = [Color(0xFF3B6FFF), Color(0xFF6C4EFF)];
}

const String kMilkCategoryId = 'PCID_00001';
const List<String> kFullDayNames = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];

String _s(dynamic v) => v?.toString() ?? '';
double _d(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0.0;
int? _i(dynamic v) => v == null ? null : int.tryParse(v.toString());
bool _b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';

/// summary.progress block from the API: { delivered, total, label, value, percent }.
/// The app only reads it — the progress bar value and the "done/total" text are
/// calculated on the server.
Map _progressMap(Map<String, dynamic> j) {
  final s = j['summary'];
  if (s is Map && s['progress'] is Map) return s['progress'] as Map;
  return const {};
}

String pkgIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String pkgTodayStr() => pkgIso(DateTime.now());

DateTime? pkgParseDate(String? s) {
  if (s == null || s.length < 10) return null;
  return DateTime.tryParse(s.substring(0, 10));
}

String pkgFmtDate(String? s) {
  final d = pkgParseDate(s);
  return d == null ? '—' : DateFormat('dd MMM yyyy').format(d);
}

String pkgFmtDateNum(String? s) {
  final d = pkgParseDate(s);
  return d == null ? '—' : DateFormat('dd-MM-yyyy').format(d);
}

String pkgDayShort(String? s) {
  final d = pkgParseDate(s);
  return d == null ? '' : DateFormat('EEE').format(d);
}

String pkgDayLong(String? s) {
  final d = pkgParseDate(s);
  return d == null ? '' : DateFormat('EEEE').format(d);
}

String pkgInrNum(num v) =>
    NumberFormat.currency(
      locale: 'en_IN',
      symbol: '',
      decimalDigits: 2,
    ).format(v.abs()).trim();

String pkgInr(num v) => '${v < 0 ? '-' : ''}₹ ${pkgInrNum(v)}';

Widget pkgPrice(num v, TextStyle style) {
  final size = (style.fontSize ?? 14) * 0.78;
  return Text.rich(
    TextSpan(
      children: [
        if (v < 0) const TextSpan(text: '-'),
        TextSpan(
          text: '₹ ',
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w600,
            color: const Color(0xFFB0B7C3),
          ),
        ),
        TextSpan(text: pkgInrNum(v)),
      ],
    ),
    style: style,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );
}

String pkgShortId(String id) =>
    id.length > 8 ? id.substring(id.length - 8) : id;

String pkgQty(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

String pkgInitials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  final s = parts.map((w) => w[0]).join().toUpperCase();
  if (s.isEmpty) return '?';
  return s.length > 2 ? s.substring(0, 2) : s;
}

String pkgEmpId(Map<String, dynamic> e) =>
    (e['employee_id'] ?? e['id'] ?? e['emp_id'] ?? '').toString();
String pkgEmpName(Map<String, dynamic> e) =>
    (e['employee_name'] ?? e['name'] ?? e['first_name'] ?? pkgEmpId(e))
        .toString();

class PkgRules {
  PkgRules._();
  static const int cutoffAm = 5 * 60;
  static const int cutoffPm = 16 * 60;

  static int nowMinutes() {
    final n = DateTime.now();
    return n.hour * 60 + n.minute;
  }

  static int? slotNumber(String slotId) {
    final m = RegExp(r'(\d+)\s*$').firstMatch(slotId);
    return m == null ? null : int.tryParse(m.group(1)!);
  }

  static bool isSkipAllowedNow(String noon) {
    final n = noon.toUpperCase();
    if (n == 'AM') return nowMinutes() < cutoffAm;
    if (n == 'PM') return nowMinutes() < cutoffPm;
    return false;
  }

  static bool isSlotSelectableNow(int? slotNum) {
    if (slotNum == 1 || slotNum == 2) return nowMinutes() < cutoffAm;
    if (slotNum == 3 || slotNum == 4 || slotNum == 5)
      return nowMinutes() < cutoffPm;
    return true;
  }

  static String slotCutoffLabel(int? slotNum) =>
      (slotNum == 1 || slotNum == 2) ? '5:00 AM' : '4:00 PM';

  static String skipCutoffMessage(String noon) {
    final n = noon.toUpperCase();
    if (n == 'AM') return 'AM deliveries can only be skipped before 5:00 AM.';
    if (n == 'PM') return 'PM deliveries can only be skipped before 4:00 PM.';
    return 'Skip is not allowed for this delivery right now.';
  }

  static String moveCutoffMessage(String noon) {
    final n = noon.toUpperCase();
    if (n == 'AM')
      return "Today's AM deliveries can only be moved before 5:00 AM.";
    if (n == 'PM')
      return "Today's PM deliveries can only be moved before 4:00 PM.";
    return 'Move is not allowed for this delivery right now.';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MODELS (unchanged except PkgDetail gets cancelStatus)
// ─────────────────────────────────────────────────────────────────────────────
class PkgAvailableDays {
  final String rule;
  final List<String> weekdays;
  const PkgAvailableDays({required this.rule, required this.weekdays});

  factory PkgAvailableDays.fromJson(Map<String, dynamic> j) => PkgAvailableDays(
    rule: _s(j['delivery_rule']),
    weekdays:
        j['allowed_weekdays'] is List
            ? (j['allowed_weekdays'] as List).map((e) => e.toString()).toList()
            : const [],
  );
}

bool pkgIsAllowedOnDate(PkgItem item, String dateStr) {
  final a = item.available;
  if (a == null) return true;
  if (a.rule == 'DAILY') return true;
  if (a.rule == 'WEEKDAY') {
    if (a.weekdays.isEmpty) return true;
    final dt = pkgParseDate(dateStr);
    if (dt == null) return true;
    return a.weekdays.contains(kFullDayNames[dt.weekday % 7]);
  }
  return true;
}

class PkgItem {
  final String productName;
  final String qsProductName;
  final String categoryId;
  final String categoryName;
  final String changeLogId;
  final double requestedQty;
  final String unit;
  final double qsQty;
  final String qsUnit;
  final bool canceled;
  final PkgAvailableDays? available;

  final bool billed;
  final String billId;
  final String billDate;
  final String billNoon;
  final String billQty;
  final double billRate;
  final String billedBy;
  final String billedById;
  final bool delivered;
  final String deliveredAt;
  final String deliveredByName;
  final String deliveredById;

  int? packed;
  String packedStatus;
  String status;
  String slotId;
  String slotName;
  String modifyNoon;
  String modifyDate;

  PkgItem({
    required this.productName,
    required this.qsProductName,
    required this.categoryId,
    required this.categoryName,
    required this.changeLogId,
    required this.requestedQty,
    required this.unit,
    required this.qsQty,
    required this.qsUnit,
    required this.canceled,
    required this.available,
    required this.billed,
    required this.billId,
    required this.billDate,
    required this.billNoon,
    required this.billQty,
    required this.billRate,
    required this.billedBy,
    required this.billedById,
    required this.delivered,
    required this.deliveredAt,
    required this.deliveredByName,
    required this.deliveredById,
    required this.packed,
    required this.packedStatus,
    required this.status,
    required this.slotId,
    required this.slotName,
    required this.modifyNoon,
    required this.modifyDate,
  });

  factory PkgItem.fromJson(Map<String, dynamic> j) {
    final bd =
        (j['bill_data'] is List &&
                (j['bill_data'] as List).isNotEmpty &&
                (j['bill_data'] as List).first is Map)
            ? Map<String, dynamic>.from((j['bill_data'] as List).first as Map)
            : <String, dynamic>{};
    return PkgItem(
      productName: _s(j['product_name']),
      qsProductName: _s(j['qs_product_name']),
      categoryId: _s(j['category_id']),
      categoryName: _s(j['category_name']),
      changeLogId: _s(j['change_log_id']),
      requestedQty: _d(j['requested_qty']),
      unit: _s(j['unit']),
      qsQty: _d(j['qs_qty']),
      qsUnit: _s(j['qs_unit']),
      canceled: _b(j['canceled']),
      available:
          j['available_days'] is Map
              ? PkgAvailableDays.fromJson(
                Map<String, dynamic>.from(j['available_days'] as Map),
              )
              : null,
      billed: _b(j['billed']),
      billId: _s(j['bill_id']),
      billDate: _s(bd['bill_date']),
      billNoon: _s(bd['bill_noon']),
      billQty: _s(bd['qty']),
      billRate: _d(bd['rate']),
      billedBy:
          _s(j['billed_staff_name']).isNotEmpty
              ? _s(j['billed_staff_name'])
              : _s(j['approved_staff_name']),
      billedById:
          _s(j['billed_staff_id']).isNotEmpty
              ? _s(j['billed_staff_id'])
              : _s(j['approved_staff_id']),
      delivered: _b(j['delivered']),
      deliveredAt: _s(j['delivered_at']),
      deliveredByName: _s(j['delivered_by_name']),
      deliveredById: _s(j['delivered_by_id']),
      packed: _i(j['packed']),
      packedStatus: _s(j['packed_status']),
      status: _s(j['status']),
      slotId: _s(j['slot_id']),
      slotName: _s(j['slot_name']),
      modifyNoon: _s(j['modify_noon']),
      modifyDate: _s(j['modify_date']),
    );
  }

  String get displayName =>
      productName.isNotEmpty
          ? productName
          : (categoryName.isNotEmpty ? categoryName : qsProductName);

  String get cardName => productName.isNotEmpty ? productName : qsProductName;

  bool get isApproved => packed == 0;
  bool get isMilk => categoryId == kMilkCategoryId;
  bool get isSkipped => packedStatus.toLowerCase() == 'skip';
  bool get isStatusSkip => status.toLowerCase() == 'skip';

  bool get needsApproval =>
      categoryId.isNotEmpty &&
      categoryId != kMilkCategoryId &&
      changeLogId.isNotEmpty &&
      !isApproved;

  String get qtyLabel {
    if (qsQty > 0) return '${pkgQty(qsQty)} $qsUnit'.trim();
    if (requestedQty > 0) return '${pkgQty(requestedQty)} $unit'.trim();
    return '';
  }

  String get frequencyLabel {
    final r = available?.rule ?? '';
    if (r == 'DAILY') return 'DAILY';
    if (r == 'WEEKDAY') return 'WEEKLY';
    return '';
  }
}

class PkgDay {
  final String date;
  String packedStatus;
  final String noon;
  String slotName;
  final List<PkgItem> items;

  PkgDay({
    required this.date,
    required this.packedStatus,
    required this.noon,
    required this.slotName,
    required this.items,
  });

  factory PkgDay.fromJson(Map<String, dynamic> j) => PkgDay(
    date:
        _s(j['delivery_date']).length >= 10
            ? _s(j['delivery_date']).substring(0, 10)
            : _s(j['delivery_date']),
    packedStatus: _s(j['packed_status']),
    noon: _s(j['delivery_noon']),
    slotName: _s(j['slot_name']),
    items:
        (j['items'] is List ? j['items'] as List : const [])
            .whereType<Map>()
            .map((e) => PkgItem.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
  );

  bool get isCancelled =>
      packedStatus.toLowerCase() == 'cancelled' ||
      (items.isNotEmpty && items.every((i) => i.canceled));

  bool get isSkipped =>
      packedStatus.toLowerCase() == 'skip' ||
      (items.isNotEmpty && items.every((i) => i.isSkipped));
}

/// One product's delivery counts — straight from the detail API
/// (summary.product_summary); the app does no counting.
class PkgProductStat {
  final String name;
  final bool milk;
  final int total; // deliveries that still count (not cancelled / skipped)
  final int delivered;
  final int cancelled;
  final int skipped;
  final int remaining;
  final int actual; // total + cancelled — the "out of" in delivered/actual

  const PkgProductStat({
    required this.name,
    required this.milk,
    required this.total,
    required this.delivered,
    required this.cancelled,
    required this.skipped,
    required this.remaining,
    required this.actual,
  });

  factory PkgProductStat.fromJson(Map<String, dynamic> j) => PkgProductStat(
    name: _s(j['name']),
    milk: _b(j['is_milk']),
    total: _i(j['total']) ?? 0,
    delivered: _i(j['delivered']) ?? 0,
    cancelled: _i(j['cancelled']) ?? 0,
    skipped: _i(j['skipped']) ?? 0,
    remaining: _i(j['remaining']) ?? 0,
    actual: _i(j['actual']) ?? 0,
  );
}

/// Whole-package delivery counts — straight from the detail API
/// (summary.delivery_counts).
class PkgDeliveryCounts {
  final int delivered;
  final int pending;
  final int skipped;
  final int cancelled;
  final int upcoming; // pending deliveries after today

  const PkgDeliveryCounts({
    this.delivered = 0,
    this.pending = 0,
    this.skipped = 0,
    this.cancelled = 0,
    this.upcoming = 0,
  });

  factory PkgDeliveryCounts.fromJson(Map j) => PkgDeliveryCounts(
    delivered: _i(j['delivered']) ?? 0,
    pending: _i(j['pending']) ?? 0,
    skipped: _i(j['skipped']) ?? 0,
    cancelled: _i(j['cancelled']) ?? 0,
    upcoming: _i(j['upcoming']) ?? 0,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// PkgDetail — NEW field: cancelStatus (the cancellation stage label)
// ─────────────────────────────────────────────────────────────────────────────
class PkgDetail {
  final String status;
  final String packageName;
  final String referenceId;
  final String packageId;
  final String startDate;
  final String endDate;
  final double totalValue;
  final int? daysUntilEnd;
  final String endsInLabel;

  // Progress bar — straight from the API (summary.progress).
  final int progressDelivered;
  final int progressTotal;
  final double progressValue; // 0.0 – 1.0
  final String progressLabel; // e.g. "3/10"
  // Per-product and whole-package delivery counts (detail API only).
  final List<PkgProductStat> productStats;
  final PkgDeliveryCounts deliveryCounts;
  final String todayStatus;
  final int? productsCount;
  final String listStatus;

  // NEW: human-readable cancellation stage, e.g. "Cancel Pending",
  // "Cashback Pending", "Cashback Disbursed", "Cancel Rejected".
  // Empty unless the package is cancelled.
  final String cancelStatus;

  const PkgDetail({
    required this.status,
    required this.packageName,
    required this.referenceId,
    required this.packageId,
    required this.startDate,
    required this.endDate,
    required this.totalValue,
    required this.daysUntilEnd,
    required this.endsInLabel,
    this.progressDelivered = 0,
    this.progressTotal = 0,
    this.progressValue = 0.0,
    this.progressLabel = '',
    this.productStats = const [],
    this.deliveryCounts = const PkgDeliveryCounts(),
    this.todayStatus = '',
    this.productsCount,
    this.listStatus = '',
    this.cancelStatus = '',
  });

  factory PkgDetail.fromJson(Map<String, dynamic> j) => PkgDetail(
    status: _s(j['status']),
    packageName: _s(j['package_name']),
    referenceId: _s(j['reference_id']),
    packageId: _s(j['package_id']),
    startDate: _s(j['start_date']),
    endDate: _s(j['end_date']),
    totalValue: _d(j['total_package_value']),
    daysUntilEnd: _i(j['days_until_end']),
    endsInLabel: _s(j['ends_in_label']),
    progressDelivered: _i(_progressMap(j)['delivered']) ?? 0,
    progressTotal: _i(_progressMap(j)['total']) ?? 0,
    progressValue: _d(_progressMap(j)['value']),
    progressLabel: _s(_progressMap(j)['label']),
    productStats:
        (j['summary'] is Map && (j['summary'] as Map)['product_summary'] is List
                ? (j['summary'] as Map)['product_summary'] as List
                : const [])
            .whereType<Map>()
            .map((e) => PkgProductStat.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
    deliveryCounts:
        (j['summary'] is Map && (j['summary'] as Map)['delivery_counts'] is Map)
            ? PkgDeliveryCounts.fromJson(
              (j['summary'] as Map)['delivery_counts'] as Map,
            )
            : const PkgDeliveryCounts(),
    todayStatus:
        j['summary'] is Map
            ? _s((j['summary'] as Map)['today_delivery_status'])
            : '',
    productsCount: _i(j['products_count']),
    listStatus: _s(j['list_status']),
    cancelStatus: _s(j['cancel_status']), // NEW
  );

  String get cardStatus {
    if (listStatus.isNotEmpty) return listStatus;
    if (status.isEmpty || status == 'Start') return 'Active';
    return status;
  }
}

class PkgUser {
  final String userName;
  final String userId;
  final String mobile;
  final String altMobile;
  final String cluster;
  final String area;
  final String city;
  final String pincode;
  final String address;
  final String addressTwo;
  final String latLong;
  final double closingBalance;

  const PkgUser({
    required this.userName,
    required this.userId,
    required this.mobile,
    required this.altMobile,
    required this.cluster,
    required this.area,
    required this.city,
    required this.pincode,
    required this.address,
    required this.addressTwo,
    required this.latLong,
    required this.closingBalance,
  });

  factory PkgUser.fromJson(Map<String, dynamic> j) => PkgUser(
    userName: _s(j['user_name']),
    userId: _s(j['user_id']),
    mobile: _s(j['mobile_number']),
    altMobile: _s(j['alter_mobile_number']),
    cluster: _s(j['cluster_name']),
    area: _s(j['area']),
    city: _s(j['city']),
    pincode: _s(j['pincode']),
    address: _s(j['address']),
    addressTwo: _s(j['address_two']),
    latLong: _s(j['lat_long']),
    closingBalance: _d(j['closing_balance']),
  );
}

class PkgOrder {
  final PkgDetail detail;
  final PkgUser user;
  final List<PkgDay> schedule;

  const PkgOrder({
    required this.detail,
    required this.user,
    required this.schedule,
  });

  factory PkgOrder.fromJson(Map<String, dynamic> j) => PkgOrder(
    detail: PkgDetail.fromJson(
      j['package_detail'] is Map
          ? Map<String, dynamic>.from(j['package_detail'] as Map)
          : {},
    ),
    user: PkgUser.fromJson(
      j['user_details'] is Map
          ? Map<String, dynamic>.from(j['user_details'] as Map)
          : {},
    ),
    schedule:
        (j['delivery_schedule'] is List
                ? j['delivery_schedule'] as List
                : const [])
            .whereType<Map>()
            .map((e) => PkgDay.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
  );

  List<String> get productNames {
    final seen = <String>{};
    final out = <String>[];
    for (final d in schedule) {
      for (final i in d.items) {
        final n = i.displayName;
        if (n.isNotEmpty && seen.add(n)) out.add(n);
      }
    }
    return out;
  }

  int get itemsCount => detail.productsCount ?? productNames.length;

  int get durationDays {
    final s = pkgParseDate(detail.startDate);
    final e = pkgParseDate(detail.endDate);
    if (s != null && e != null) return e.difference(s).inDays + 1;
    return schedule.length;
  }

  static List<PkgItem> _activeItems(PkgDay d) =>
      d.items
          .where((i) => i.status.toLowerCase() == 'start' && !i.canceled)
          .toList();

  static bool _dayDone(List<PkgItem> items) =>
      items.every((i) => i.delivered || i.billed);

  // Progress bar values come from the API (summary.progress) — no calculation here.
  int get progressDelivered => detail.progressDelivered;
  int get progressTotal => detail.progressTotal;
  double get progressValue => detail.progressValue;
  String get progressLabel => detail.progressLabel;

  String get todayState {
    if (detail.todayStatus.isNotEmpty) return detail.todayStatus;
    final t = todayDay;
    if (t == null) return 'none';
    final a = _activeItems(t);
    if (a.isEmpty) return 'none';
    return _dayDone(a) ? 'delivered' : 'pending';
  }

  PkgDay? get todayDay {
    final t = pkgTodayStr();
    for (final d in schedule) {
      if (d.date == t) return d;
    }
    return null;
  }
}

class PkgSlot {
  final String id;
  final String name;
  final String noon;
  final String startFmt;
  final String endFmt;

  const PkgSlot({
    required this.id,
    required this.name,
    required this.noon,
    required this.startFmt,
    required this.endFmt,
  });

  factory PkgSlot.fromJson(Map<String, dynamic> j) {
    final start = _s(j['start_time_formatted']);
    return PkgSlot(
      id: _s(j['slot_id']),
      name: _s(j['slot_name']),
      noon: start.toUpperCase().contains('PM') ? 'PM' : 'AM',
      startFmt: start,
      endFmt: _s(j['end_time_formatted']),
    );
  }

  String get fullLabel =>
      startFmt.isEmpty ? name : '$name ($startFmt - $endFmt)';
}

class PkgUserOption {
  final String id;
  final String name;
  const PkgUserOption(this.id, this.name);
}

class PkgCounts {
  final int? total;
  final int? start;
  final int? completed;
  final int? cancelled;
  final String sinceDate;
  final int? windowDays;
  const PkgCounts({
    this.total,
    this.start,
    this.completed,
    this.cancelled,
    this.sinceDate = '',
    this.windowDays,
  });
}

class PkgPage {
  final List<PkgOrder> data;
  final int currentPage;
  final int totalPages;
  final int totalRecords;
  final PkgCounts counts;
  const PkgPage({
    required this.data,
    required this.currentPage,
    required this.totalPages,
    required this.totalRecords,
    required this.counts,
  });
}

class PkgApiResult {
  final bool ok;
  final String message;
  const PkgApiResult(this.ok, this.message);
}

class PkgCancelProduct {
  final String productId;
  final String productName;
  final String planType;
  final double nativerPrice;
  final int count;
  const PkgCancelProduct({
    required this.productId,
    required this.productName,
    required this.planType,
    required this.nativerPrice,
    required this.count,
  });
}

class PkgCancelRequest {
  final String cancellationId;
  final String referenceId;
  final String status;
  final String cancelReason;
  final String modeOfRefund;
  final String requestedByName;
  final String requestedAt;
  final String approvedByName;
  final String approvedAt;
  final String approvedReason;
  final String rejectedByName;
  final String rejectedAt;
  final String rejectionReason;
  final List<PkgCancelProduct> products;

  const PkgCancelRequest({
    required this.cancellationId,
    required this.referenceId,
    required this.status,
    required this.cancelReason,
    required this.modeOfRefund,
    required this.requestedByName,
    required this.requestedAt,
    required this.approvedByName,
    required this.approvedAt,
    required this.approvedReason,
    required this.rejectedByName,
    required this.rejectedAt,
    required this.rejectionReason,
    required this.products,
  });

  factory PkgCancelRequest.fromJson(Map<String, dynamic> j) {
    final grouped = <String, PkgCancelProduct>{};
    final raw = j['products'] is List ? j['products'] as List : const [];
    for (final p in raw.whereType<Map>()) {
      final m = Map<String, dynamic>.from(p);
      final plan = _s(m['plan_type_name']);
      final name = _s(m['product_name']);
      final pid = _s(m['product_id']);
      final key = pid.isNotEmpty ? pid : '$name|$plan';
      final prev = grouped[key];
      grouped[key] = PkgCancelProduct(
        productId: pid,
        productName: name,
        planType: plan,
        nativerPrice: _d(m['nativer_price']),
        count: (prev?.count ?? 0) + 1,
      );
    }
    return PkgCancelRequest(
      cancellationId: _s(j['cancellation_id']),
      referenceId: _s(j['reference_id']),
      status: _s(j['status']),
      cancelReason: _s(j['cancel_reason']),
      modeOfRefund: _s(j['mode_of_refund']),
      requestedByName: _s(j['requested_by_name']),
      requestedAt: _s(j['cancel_requested_at']),
      approvedByName: _s(j['approved_by_name']),
      approvedAt: _s(j['approved_at']),
      approvedReason: _s(j['approved_reason']),
      rejectedByName: _s(j['rejected_by_name']),
      rejectedAt: _s(j['rejected_at']),
      rejectionReason: _s(j['rejection_reason']),
      products: grouped.values.toList(),
    );
  }

  bool get isPending => status == 'Pending';
  bool get isApproved => status == 'Approved';

  List<PkgCancelProduct> get priceable =>
      products.where((p) => p.planType == 'Package_Product').toList();

  PkgCancelProduct? get packageItem {
    for (final p in products) {
      if (p.planType == 'Package') return p;
    }
    return null;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// API (unchanged)
// ─────────────────────────────────────────────────────────────────────────────
class PackageOrderApi {
  final ApiService _api = ApiService();

  Future<Map<String, dynamic>> _call(
    String tag,
    Map<String, dynamic> vcon,
  ) async {
    final res = await _api.callApi(
      requestTag: tag,
      vcon: vcon,
      requireAuth: true,
    );
    return (res['content'] as Map?)?.cast<String, dynamic>() ?? {};
  }

  Future<PkgApiResult> _simple(String tag, Map<String, dynamic> vcon) async {
    try {
      final c = await _call(tag, vcon);
      if (c['error'] == false) return PkgApiResult(true, _s(c['message']));
      final msg = _s(c['message']);
      return PkgApiResult(false, msg.isEmpty ? 'API error' : msg);
    } catch (e) {
      return PkgApiResult(false, e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<PkgPage> fetchPackages({
    String search = '',
    int page = 1,
    int perPage = 10,
    String userId = '',
    String status = 'Active',
    String milkCategory = '',
    String duration = '',
    String endsInDays = '',
  }) async {
    final c = await _call('get_live_package_users', {
      'search': search,
      'page': page,
      'per_page': perPage,
      'user_id': userId,
      'status': status,
      'milk_category': milkCategory,
      'package_duration': duration,
      'ends_in_days':
          endsInDays.isNotEmpty ? (int.tryParse(endsInDays) ?? '') : '',
    });
    if (c['error'] != false) {
      final msg = _s(c['message']);
      throw Exception(msg.isEmpty ? 'Failed to load live packages' : msg);
    }
    final raw = c['data'] is List ? c['data'] as List : const [];
    final list =
        raw
            .whereType<Map>()
            .map((e) => PkgOrder.fromJson(Map<String, dynamic>.from(e)))
            .toList();
    final pag =
        c['pagination'] is Map
            ? Map<String, dynamic>.from(c['pagination'] as Map)
            : <String, dynamic>{};
    final sum =
        c['summary'] is Map
            ? Map<String, dynamic>.from(c['summary'] as Map)
            : <String, dynamic>{};
    final cnt =
        c['counts'] is Map
            ? Map<String, dynamic>.from(c['counts'] as Map)
            : <String, dynamic>{};
    return PkgPage(
      data: list,
      currentPage: _i(pag['current_page']) ?? page,
      totalPages: _i(pag['total_pages']) ?? 1,
      totalRecords: _i(pag['total_records']) ?? list.length,
      counts: PkgCounts(
        total: _i(sum['total_packages']) ?? _i(cnt['total']),
        start: _i(sum['active_packages']) ?? _i(cnt['start']),
        completed: _i(sum['completed_packages']) ?? _i(cnt['completed']),
        cancelled: _i(sum['cancelled_packages']) ?? _i(cnt['cancelled']),
        sinceDate: _s(sum['since_date']),
        windowDays: _i(sum['window_days']),
      ),
    );
  }

  Future<PkgOrder> fetchPackageDetail(String referenceId) async {
    final c = await _call('package_order_detail', {
      'reference_id': referenceId,
    });
    if (c['error'] != false || c['package_order'] is! Map) {
      final msg = _s(c['message']);
      throw Exception(msg.isEmpty ? 'Failed to load package detail' : msg);
    }
    return PkgOrder.fromJson(
      Map<String, dynamic>.from(c['package_order'] as Map),
    );
  }

  Future<List<PkgSlot>> fetchSlots() async {
    final c = await _call('get_slots', {});
    if (c['error'] != false || c['data'] is! List) return [];
    return (c['data'] as List)
        .whereType<Map>()
        .map((e) => PkgSlot.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<PkgUserOption>> fetchUsers() async {
    final c = await _call('user_dropdown_list', {'per_page': 500});
    final raw = c['users'] ?? c['user_list'] ?? c['data'] ?? [];
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((u) => PkgUserOption(_s(u['user_id']), _s(u['first_name'])))
        .where((u) => u.id.isNotEmpty)
        .toList();
  }

  Future<PkgApiResult> editPackageOrder(Map<String, dynamic> vcon) =>
      _simple('edit_package_order', vcon);

  Future<PkgApiResult> approve(String changeLogId) =>
      _simple('order_approval', {
        'flag': 'approved',
        'updates': [
          {'change_log_id': changeLogId},
        ],
      });

  Future<PkgApiResult> cancelPackage({
    required String referenceId,
    required String reason,
    required String refundMode,
    required String empId,
    required String empName,
  }) => _simple('raise_package_cancellation', {
    'reference_id': referenceId,
    'cancel_reason': reason,
    'cancel_by_id': empId,
    'cancel_by_name': empName.isEmpty ? empId : empName,
    'cancel_by_role': 'staff',
    'mode_of_refund': refundMode,
  });

  Future<PkgCancelRequest?> fetchCancelRequest(String referenceId) async {
    final c = await _call('get_cancel_request', {
      'status': '',
      'reference_id': referenceId,
      'user_name': '',
      'page': 1,
      'per_page': 10,
    });
    if (c['error'] != false) {
      final msg = _s(c['message']);
      throw Exception(
        msg.isEmpty ? 'Failed to load cancellation request' : msg,
      );
    }
    final recs =
        (c['records'] is List ? c['records'] as List : const [])
            .whereType<Map>()
            .map((e) => PkgCancelRequest.fromJson(Map<String, dynamic>.from(e)))
            .where((r) => r.referenceId == referenceId)
            .toList();
    if (recs.isEmpty) return null;
    return recs.firstWhere((r) => r.isPending, orElse: () => recs.first);
  }

  Future<PkgApiResult> approveCancelRequest({
    required String cancellationId,
    required String empId,
    required String empName,
    required String reason,
    required List<Map<String, dynamic>> productPrices,
  }) => _simple('approve_cancel_request', {
    'cancellation_id': cancellationId,
    'approved_by_id': empId,
    'approved_by_name': empName.isEmpty ? empId : empName,
    'approved_reason': reason,
    'product_prices': productPrices,
  });

  Future<PkgApiResult> rejectCancelRequest({
    required String cancellationId,
    required String empId,
    required String empName,
    required String reason,
  }) => _simple('reject_cancel_request', {
    'cancellation_id': cancellationId,
    'rejected_by_id': empId,
    'rejected_by_name': empName.isEmpty ? empId : empName,
    'rejection_reason': reason,
  });
}

// ═════════════════════════════════════════════════════════════════════════════
// WIDGETS (unchanged)
// ═════════════════════════════════════════════════════════════════════════════

void pkgToast(
  BuildContext context,
  String message, {
  bool isError = false,
  bool isWarn = false,
}) {
  if (!context.mounted) return;
  final bg =
      isError
          ? PkgTheme.danger
          : isWarn
          ? PkgTheme.accent
          : PkgTheme.primary;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        backgroundColor: bg,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
    );
}

void pkgShowLoading(BuildContext context, String text) {
  showDialog(
    context: context,
    barrierDismissible: false,
    builder:
        (_) => PopScope(
          canPop: false,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              decoration: BoxDecoration(
                color: PkgTheme.card,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: PkgTheme.primary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Material(
                    color: Colors.transparent,
                    child: Text(
                      text,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: PkgTheme.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
  );
}

void pkgHideLoading(BuildContext context) {
  if (!context.mounted) return;
  Navigator.of(context).pop();
}

class PkgAvatar extends StatelessWidget {
  final String name;
  final double size;
  const PkgAvatar({super.key, required this.name, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: PkgTheme.gradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Text(
        pkgInitials(name),
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.34,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class PkgStatusPill extends StatelessWidget {
  final String status;
  const PkgStatusPill({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    switch (status) {
      case 'Completed':
        bg = const Color(0xFFD1FAE5);
        fg = const Color(0xFF059669);
        break;
      case 'Cancelled':
        bg = const Color(0xFFFEE2E2);
        fg = const Color(0xFFDC2626);
        break;
      default:
        bg = PkgTheme.tint;
        fg = PkgTheme.primary;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.isEmpty ? 'Start' : status,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }
}

class PkgSheet extends StatelessWidget {
  final Widget child;
  const PkgSheet({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: PkgTheme.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: PkgTheme.line,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Flexible(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

void showPkgUserInfoSheet(BuildContext context, PkgOrder order) {
  final u = order.user;
  final d = order.detail;
  final bal = u.closingBalance;
  final rows = <_InfoRow>[
    _InfoRow(Icons.badge_outlined, 'User ID', pkgShortId(u.userId)),
    _InfoRow(Icons.phone_rounded, 'Mobile', u.mobile),
    _InfoRow(Icons.phone_callback_rounded, 'Alt Mobile', u.altMobile),
    _InfoRow(Icons.place_outlined, 'Area', u.area),
    _InfoRow(Icons.location_city_rounded, 'City', u.city),
    _InfoRow(Icons.markunread_mailbox_outlined, 'Pincode', u.pincode),
    _InfoRow(Icons.groups_rounded, 'Cluster', u.cluster),
    _InfoRow(
      Icons.home_outlined,
      'Address',
      [u.address, u.addressTwo].where((e) => e.isNotEmpty).join(', '),
    ),
    if (u.latLong.isNotEmpty)
      _InfoRow(Icons.map_outlined, 'Location', u.latLong, mapLink: true),
    _InfoRow(
      Icons.account_balance_wallet_outlined,
      'Balance',
      '',
      price: bal,
      color: bal < 0 ? PkgTheme.danger : PkgTheme.primary,
    ),
    _InfoRow(
      Icons.event_available_rounded,
      'Pkg Start',
      pkgFmtDate(d.startDate),
    ),
    _InfoRow(Icons.event_rounded, 'Pkg End', pkgFmtDate(d.endDate)),
    _InfoRow(
      Icons.hourglass_bottom_rounded,
      'Ends In',
      d.endsInLabel.isNotEmpty
          ? d.endsInLabel
          : (d.daysUntilEnd != null ? '${d.daysUntilEnd} days' : ''),
    ),
  ];

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder:
        (ctx) => PkgSheet(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.8,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                  child: Row(
                    children: [
                      PkgAvatar(name: u.userName, size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          u.userName.isEmpty ? 'User Details' : u.userName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: PkgTheme.ink,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: PkgTheme.line),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                    itemCount: rows.length,
                    separatorBuilder:
                        (_, __) =>
                            const Divider(height: 1, color: PkgTheme.line),
                    itemBuilder: (_, i) => _infoRowTile(rows[i]),
                  ),
                ),
              ],
            ),
          ),
        ),
  );
}

class _InfoRow {
  final IconData icon;
  final String label;
  final String value;
  final Color? color;
  final bool mapLink;
  final num? price;
  _InfoRow(
    this.icon,
    this.label,
    this.value, {
    this.color,
    this.mapLink = false,
    this.price,
  });
}

Widget _infoRowTile(_InfoRow r) {
  final val = r.value.isEmpty ? '—' : r.value;
  final valueStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    color: r.mapLink ? PkgTheme.info : (r.color ?? PkgTheme.ink),
    decoration: r.mapLink ? TextDecoration.underline : null,
  );
  final valueText =
      r.price != null
          ? Align(
            alignment: Alignment.centerRight,
            child: pkgPrice(r.price!, valueStyle),
          )
          : Text(val, textAlign: TextAlign.right, style: valueStyle);
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 11),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(r.icon, size: 16, color: PkgTheme.primary),
        const SizedBox(width: 10),
        SizedBox(
          width: 82,
          child: Text(
            r.label,
            style: const TextStyle(fontSize: 12.5, color: PkgTheme.muted),
          ),
        ),
        Expanded(
          child:
              r.mapLink
                  ? GestureDetector(
                    onTap:
                        () => launchUrl(
                          Uri.parse(
                            'https://www.google.com/maps?q=${Uri.encodeComponent(r.value)}',
                          ),
                          mode: LaunchMode.externalApplication,
                        ),
                    child: valueText,
                  )
                  : valueText,
        ),
      ],
    ),
  );
}

enum PkgCancelFlowResult { none, changed, schedule, summary }

Future<PkgCancelFlowResult> _openPkgCancelPage(
  BuildContext context, {
  required PkgOrder order,
  required String empId,
  required String empName,
  bool hideApprovalActions = false,
}) async {
  final r = await Navigator.of(context).push<PkgCancelFlowResult>(
    MaterialPageRoute(
      builder:
          (_) => PackageCancelScreen(
            order: order,
            empId: empId,
            empName: empName,
            hideApprovalActions: hideApprovalActions,
          ),
    ),
  );
  return r ?? PkgCancelFlowResult.none;
}

Future<bool> showPkgCancelFlow(
  BuildContext context, {
  required PkgOrder order,
  required PackageOrderApi api,
  required String empId,
  required String empName,
}) async {
  if (order.detail.status == 'Cancelled') {
    pkgToast(context, 'This package is already cancelled.', isWarn: true);
    return false;
  }
  final r = await _openPkgCancelPage(
    context,
    order: order,
    empId: empId,
    empName: empName,
  );
  return r == PkgCancelFlowResult.changed;
}

Future<PkgCancelFlowResult> showPkgCancelApprovalFlow(
  BuildContext context, {
  required PkgOrder order,
  required PackageOrderApi api,
  required String empId,
  required String empName,
  bool hideApprovalActions = false,
}) => _openPkgCancelPage(
  context,
  order: order,
  empId: empId,
  empName: empName,
  hideApprovalActions: hideApprovalActions,
);

// ═════════════════════════════════════════════════════════════════════════════
// SCREEN (unchanged)
// ═════════════════════════════════════════════════════════════════════════════

class PackageOrdersScreen extends StatefulWidget {
  final Map<String, dynamic> employee;

  /// Optional: when opened for one specific customer (e.g. from the Add
  /// Collection screen) the list is locked to that customer, the top-right
  /// refresh icon becomes an "Add" button, and the cancelled-package screen
  /// hides its approve / reject card. Empty (default) = normal screen.
  final String presetUserId;
  final String presetUserName;

  const PackageOrdersScreen({
    super.key,
    this.employee = const {},
    this.presetUserId = '',
    this.presetUserName = '',
  });

  @override
  State<PackageOrdersScreen> createState() => _PackageOrdersScreenState();
}

class _PackageOrdersScreenState extends State<PackageOrdersScreen> {
  final PackageOrderApi _api = PackageOrderApi();
  final TextEditingController _searchCtrl = TextEditingController();

  static const int _perPage = 10;

  List<PkgOrder> _orders = [];
  PkgCounts _counts = const PkgCounts();
  bool _isLoading = true;
  bool _loadingMore = false;
  String _error = '';
  int _page = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  int _reqSeq = 0;

  String _status = 'Active';
  String _milk = '';
  String _search = '';
  String _userId = '';
  String _userName = '';
  String _duration = '';
  String _endsIn = '';

  final Set<String> _approving = {};
  List<PkgUserOption> _users = [];

  String get _empId => pkgEmpId(widget.employee);
  String get _empName => pkgEmpName(widget.employee);

  /// True when the screen is locked to one customer (opened from Add Collection).
  bool get _fromCustomer => widget.presetUserId.isNotEmpty;

  String get _windowLabel {
    final since = _counts.sinceDate;
    final days = _counts.windowDays ?? 180;
    return since.isEmpty
        ? 'Last $days days'
        : 'Last $days days · since ${pkgFmtDate(since)}';
  }

  int get _activeFilterCount =>
      (_milk.isNotEmpty ? 1 : 0) +
      (_userId.isNotEmpty && !_fromCustomer ? 1 : 0) +
      (_duration.isNotEmpty ? 1 : 0) +
      (_endsIn.isNotEmpty ? 1 : 0);

  @override
  void initState() {
    super.initState();
    if (_fromCustomer) {
      _userId = widget.presetUserId;
      _userName = widget.presetUserName;
    }
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({
    bool reset = true,
    bool silent = false,
    int? page,
  }) async {
    if (!mounted) return;
    final seq = ++_reqSeq;
    final target = reset ? 1 : (page ?? _page + 1);
    setState(() {
      _error = '';
      if (reset && !silent) _isLoading = true;
      if (!reset) _loadingMore = true;
    });

    try {
      final r = await _api.fetchPackages(
        search: _search,
        page: target,
        perPage: _perPage,
        userId: _userId,
        status: _status,
        milkCategory: _milk,
        duration: _duration,
        endsInDays: _endsIn,
      );
      if (!mounted || seq != _reqSeq) return;
      setState(() {
        _orders = reset ? r.data : [..._orders, ...r.data];
        _page = r.currentPage;
        _totalPages = r.totalPages;
        _totalRecords = r.totalRecords;
        _counts = r.counts;
        _isLoading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || seq != _reqSeq) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _loadingMore = false;
      });
    }
  }

  void _openSchedule(PkgOrder order, {bool openSummary = false}) {
    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => PackageOrderDetailScreen(
              order: order,
              employee: widget.employee,
              openSummary: openSummary,
            ),
      ),
    ).then((_) => _load(silent: true));
  }

  Future<void> _openCancelled(PkgOrder order) async {
    HapticFeedback.lightImpact();
    final r = await showPkgCancelApprovalFlow(
      context,
      order: order,
      api: _api,
      empId: _empId,
      empName: _empName,
      // From a customer's page: view only, no approve / reject card.
      hideApprovalActions: _fromCustomer,
    );
    if (!mounted) return;
    if (r == PkgCancelFlowResult.changed) {
      _load(silent: true);
    } else if (r == PkgCancelFlowResult.schedule) {
      _openSchedule(order);
    } else if (r == PkgCancelFlowResult.summary) {
      _openSchedule(order, openSummary: true);
    }
  }

  Future<void> _approve(PkgItem item, PkgDay day) async {
    if (_approving.contains(item.changeLogId)) return;
    setState(() => _approving.add(item.changeLogId));
    final res = await _api.approve(item.changeLogId);
    if (!mounted) return;
    setState(() {
      _approving.remove(item.changeLogId);
      if (res.ok) item.packed = 0;
    });
    if (res.ok) {
      final isToday = day.date == pkgTodayStr();
      if (isToday && !item.isMilk && item.categoryId.isNotEmpty) {
        pkgToast(context, '${item.cardName} is approved');
      }
    } else {
      pkgToast(
        context,
        res.message.isEmpty ? 'Approval failed' : res.message,
        isError: true,
      );
    }
  }

  Future<void> _cancel(PkgOrder order) async {
    final ok = await showPkgCancelFlow(
      context,
      order: order,
      api: _api,
      empId: _empId,
      empName: _empName,
    );
    if (ok && mounted) _load();
  }

  // "Add" button (customer mode): open the package list for this customer;
  // from there "Place Order" opens the package order screen with the
  // customer pre-filled and read-only.
  Future<void> _openAddPackage() async {
    HapticFeedback.lightImpact();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => pa.PackageActivationScreen(
              employee: widget.employee,
              presetUserId: widget.presetUserId,
              presetUserName: widget.presetUserName,
            ),
      ),
    );
    if (mounted) _load(silent: true);
  }

  void _setStatus(String s) {
    if (_status == s) return;
    HapticFeedback.selectionClick();
    setState(() => _status = s);
    _load();
  }

  Future<List<PkgUserOption>> _loadUsers() async {
    if (_users.isNotEmpty) return _users;
    try {
      _users = await _api.fetchUsers();
    } catch (_) {}
    return _users;
  }

  Future<void> _showAdvancedFilter() async {
    HapticFeedback.lightImpact();
    final result = await showModalBottomSheet<_AdvFilters>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _FilterSheet(
            initial: _AdvFilters(_userId, _userName, _duration, _endsIn, _milk),
            loadUsers: _loadUsers,
          ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _userId = _fromCustomer ? widget.presetUserId : result.userId;
      _userName = _fromCustomer ? widget.presetUserName : result.userName;
      _duration = result.duration;
      _endsIn = result.endsIn;
      _milk = result.milk;
    });
    _load();
  }

  void _clearAll() {
    HapticFeedback.lightImpact();
    _searchCtrl.clear();
    setState(() {
      _status = 'Active';
      _milk = '';
      _search = '';
      _userId = _fromCustomer ? widget.presetUserId : '';
      _userName = _fromCustomer ? widget.presetUserName : '';
      _duration = '';
      _endsIn = '';
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PkgTheme.bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildFilterBar(),
            _buildStatsStrip(),
            Expanded(
              child:
                  _isLoading
                      ? _buildShimmer()
                      : _error.isNotEmpty
                      ? _buildError()
                      : _orders.isEmpty
                      ? _buildEmpty()
                      : _buildList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: PkgTheme.card,
        border: Border(bottom: BorderSide(color: PkgTheme.line)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: PkgTheme.ink,
              size: 24,
            ),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: PkgTheme.gradient,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.view_in_ar_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Packages',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: PkgTheme.ink,
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  _windowLabel,
                  style: const TextStyle(fontSize: 11, color: PkgTheme.muted),
                ),
              ],
            ),
          ),
          if (_fromCustomer)
            GestureDetector(
              onTap: _openAddPackage,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: PkgTheme.gradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, color: Colors.white, size: 18),
                    SizedBox(width: 4),
                    Text(
                      'Add',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(
                Icons.refresh_rounded,
                color: PkgTheme.primary,
                size: 22,
              ),
              onPressed: () {
                HapticFeedback.lightImpact();
                _load();
              },
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      color: PkgTheme.card,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  style: const TextStyle(fontSize: 14, color: PkgTheme.ink),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search by name, mobile, package…',
                    hintStyle: const TextStyle(
                      color: PkgTheme.muted,
                      fontSize: 14,
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: PkgTheme.muted,
                      size: 18,
                    ),
                    suffixIcon:
                        _search.isNotEmpty
                            ? IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: PkgTheme.muted,
                              ),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _search = '');
                                _load();
                              },
                            )
                            : null,
                    filled: true,
                    fillColor: PkgTheme.bg,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: PkgTheme.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: PkgTheme.line),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: PkgTheme.primary,
                        width: 1.5,
                      ),
                    ),
                  ),
                  onChanged: (v) => setState(() => _search = v.trim()),
                  onSubmitted: (_) => _load(),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _showAdvancedFilter,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color:
                        _activeFilterCount > 0
                            ? PkgTheme.primary
                            : PkgTheme.tint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        color:
                            _activeFilterCount > 0
                                ? Colors.white
                                : PkgTheme.primary,
                        size: 20,
                      ),
                      if (_activeFilterCount > 0)
                        Positioned(
                          right: 6,
                          top: 6,
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '$_activeFilterCount',
                                style: const TextStyle(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w800,
                                  color: PkgTheme.primary,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_milk.isNotEmpty ||
              _userId.isNotEmpty ||
              _duration.isNotEmpty ||
              _endsIn.isNotEmpty)
            _buildActiveFilterChips(),
        ],
      ),
    );
  }

  Widget _buildStatsStrip() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          _summaryCard('Total', 'All', _counts.total, const [
            Color(0xFF3B82F6),
            Color(0xFF2563EB),
          ]),
          const SizedBox(width: 8),
          _summaryCard('Active', 'Active', _counts.start, const [
            Color(0xFF10B981),
            Color(0xFF059669),
          ]),
          const SizedBox(width: 8),
          _summaryCard('Completed', 'Completed', _counts.completed, const [
            Color(0xFFF59E0B),
            Color(0xFFD97706),
          ]),
          const SizedBox(width: 8),
          _summaryCard('Cancelled', 'Cancelled', _counts.cancelled, const [
            Color(0xFFEF4444),
            Color(0xFFDC2626),
          ]),
        ],
      ),
    );
  }

  Widget _summaryCard(
    String label,
    String val,
    int? count,
    List<Color> colors,
  ) {
    final active = _status == val;
    final tone = colors.last;
    return Expanded(
      child: GestureDetector(
        onTap: () => _setStatus(val),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(
            gradient:
                active
                    ? LinearGradient(
                      colors: colors,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                    : null,
            color: active ? null : colors.first.withOpacity(0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? colors.first : colors.first.withOpacity(0.35),
            ),
            boxShadow:
                active
                    ? [
                      BoxShadow(
                        color: colors.first.withOpacity(0.28),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                    : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                count == null ? '–' : '$count',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: active ? Colors.white : tone,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: active ? Colors.white : tone,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveFilterChips() {
    Widget tag(String text, VoidCallback onRemove, {bool locked = false}) =>
        Container(
          margin: const EdgeInsets.only(right: 8, top: 8),
          padding: const EdgeInsets.fromLTRB(10, 5, 4, 5),
          decoration: BoxDecoration(
            color: PkgTheme.tint,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: PkgTheme.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: PkgTheme.primary,
                ),
              ),
              const SizedBox(width: 2),
              if (locked)
                const SizedBox(width: 6)
              else
                GestureDetector(
                  onTap: onRemove,
                  child: const Padding(
                    padding: EdgeInsets.all(3),
                    child: Icon(
                      Icons.close_rounded,
                      size: 13,
                      color: PkgTheme.primary,
                    ),
                  ),
                ),
            ],
          ),
        );

    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        children: [
          if (_milk.isNotEmpty)
            tag(_milk == 'milk' ? 'Milk' : 'Non-Milk', () {
              setState(() => _milk = '');
              _load();
            }),
          if (_userId.isNotEmpty)
            tag(_userName.isEmpty ? pkgShortId(_userId) : _userName, () {
              setState(() {
                _userId = '';
                _userName = '';
              });
              _load();
            }, locked: _fromCustomer),
          if (_duration.isNotEmpty)
            tag('$_duration days', () {
              setState(() => _duration = '');
              _load();
            }),
          if (_endsIn.isNotEmpty)
            tag('Ends in ≤ $_endsIn d', () {
              setState(() => _endsIn = '');
              _load();
            }),
          GestureDetector(
            onTap: _clearAll,
            child: const Padding(
              padding: EdgeInsets.only(top: 14, left: 2),
              child: Text(
                'Clear all',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: PkgTheme.danger,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    final hasMore = _page < _totalPages;
    return RefreshIndicator(
      color: PkgTheme.primary,
      onRefresh: () => _load(silent: true),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
        itemCount: _orders.length + (hasMore ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(height: 14),
        itemBuilder: (ctx, i) {
          if (i == _orders.length) return _buildLoadMore();
          final o = _orders[i];
          return _PackageCard(
            order: o,
            onTap:
                () =>
                    o.detail.cardStatus == 'Cancelled'
                        ? _openCancelled(o)
                        : _openSchedule(o),
          );
        },
      ),
    );
  }

  Widget _buildLoadMore() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: GestureDetector(
        onTap: _loadingMore ? null : () => _load(reset: false),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: PkgTheme.tint,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: PkgTheme.primary.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_loadingMore)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: PkgTheme.primary,
                  ),
                )
              else
                const Icon(
                  Icons.expand_more_rounded,
                  color: PkgTheme.primary,
                  size: 18,
                ),
              const SizedBox(width: 6),
              Text(
                'Load more (${(_totalRecords - _orders.length).clamp(0, 1 << 30)} remaining)',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: PkgTheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildShimmer() {
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: PkgTheme.line.withOpacity(0.6),
        borderRadius: BorderRadius.circular(8),
      ),
    );
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
      itemCount: 4,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder:
          (_, __) => Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: PkgTheme.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: PkgTheme.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: PkgTheme.line.withOpacity(0.6),
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        bar(140, 12),
                        const SizedBox(height: 8),
                        bar(90, 10),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                bar(double.infinity, 54),
                const SizedBox(height: 10),
                bar(double.infinity, 36),
              ],
            ),
          ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: PkgTheme.danger.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 36,
                color: PkgTheme.danger,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Could not load packages',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: PkgTheme.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _error,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: PkgTheme.muted),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: _load,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: PkgTheme.gradient),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, color: Colors.white, size: 16),
                    SizedBox(width: 6),
                    Text(
                      'Retry',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: PkgTheme.tint,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.inbox_rounded,
              color: PkgTheme.primary,
              size: 36,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'No live package users found',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: PkgTheme.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Status: $_status',
            style: const TextStyle(fontSize: 13, color: PkgTheme.muted),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PACKAGE CARD — updated so the badge on cancelled packages shows the
// cancellation stage (Cancel Pending / Cashback Pending / Cashback Disbursed …)
// instead of just "Cancelled".
// ─────────────────────────────────────────────────────────────────────────────
class _PackageCard extends StatelessWidget {
  final PkgOrder order;
  final VoidCallback onTap;

  const _PackageCard({required this.order, required this.onTap});

  static String _shortId(String raw) => pkgShortId(raw);

  Future<void> _openMaps(String latLong) async {
    final parts = latLong.split(',');
    final lat = parts.isNotEmpty ? parts[0].trim() : '';
    final lng = parts.length > 1 ? parts[1].trim() : '';
    if (lat.isEmpty || lng.isEmpty) return;
    final nativeUri = Uri.parse('geo:$lat,$lng?q=$lat,$lng');
    final webUri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );
    try {
      await launchUrl(nativeUri, mode: LaunchMode.externalApplication);
    } catch (_) {
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
    }
  }

  /// Colour for the badge — varies by cancellation stage so Pending,
  /// Approved and Disbursed read differently at a glance.
  static Color _cancelBadgeColor(String label) {
    final v = label.toLowerCase();
    if (v.contains('disbursed')) return PkgTheme.success;
    if (v.contains('approved')) return PkgTheme.info;
    if (v.contains('pending')) return PkgTheme.accent;
    if (v.contains('reject')) return PkgTheme.danger;
    return PkgTheme.danger; // plain "Cancelled"
  }

  @override
  Widget build(BuildContext context) {
    final d = order.detail;
    final u = order.user;
    final st = d.cardStatus; // Active | Completed | Cancelled
    final isStart = st == 'Active';
    final isCancelled = st == 'Cancelled';
    final today = isStart ? order.todayState : 'none';

    // ── Status shown on the badge ────────────────────────────────────────────
    // Cancelled packages: show the real stage (from cancel_status). Anything
    // else: keep the normal Active / Completed label.
    final String badgeLabel =
        isCancelled && d.cancelStatus.isNotEmpty ? d.cancelStatus : st;

    // Card + bottom-band colours
    Color cardBg = PkgTheme.card;
    Color cardBorder = PkgTheme.line;
    Color bandColor = PkgTheme.primary;
    if (isCancelled) {
      cardBg = const Color(0xFFF3F4F6);
      cardBorder = const Color(0xFFD1D5DB);
      bandColor = const Color(0xFF6B7280);
    } else if (today == 'pending') {
      cardBorder = const Color(0xFFFCD34D);
      bandColor = const Color(0xFFF59E0B);
    } else if (today == 'delivered') {
      cardBorder = const Color(0xFFBBF7D0);
      bandColor = const Color(0xFF10B981);
    } else if (st == 'Completed') {
      bandColor = const Color(0xFF10B981);
    }

    // Badge / progress colour — for Cancelled cards use the cancellation stage
    // colour so "Cashback Disbursed" (green) reads differently from
    // "Cancel Pending" (amber).
    final statusColor =
        st == 'Completed'
            ? const Color(0xFFD97706)
            : isCancelled
            ? _cancelBadgeColor(badgeLabel)
            : PkgTheme.success;

    final ends = d.daysUntilEnd;
    final endsColor =
        ends == null
            ? PkgTheme.muted
            : ends <= 7
            ? PkgTheme.danger
            : ends <= 15
            ? PkgTheme.accent
            : PkgTheme.primary;
    final endsText =
        ends == null
            ? ''
            : d.endsInLabel.isNotEmpty
            ? d.endsInLabel
            : 'Ends in $ends d';

    final address = [
      u.address,
      u.area,
      u.city,
    ].where((e) => e.trim().isNotEmpty).join(', ');
    final itemCount = order.itemsCount;
    final progress = order.progressValue; // from API

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cardBorder),
          boxShadow: [
            BoxShadow(
              color: bandColor.withOpacity(0.07),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── TOP HALF: user details ──────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.person_rounded,
                          size: 14,
                          color: PkgTheme.muted,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            u.userName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: PkgTheme.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // ── Badge: shows the cancellation stage for cancelled
                        //    packages (Cancel Pending / Cashback Disbursed …)
                        _badge(badgeLabel, statusColor),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.badge_outlined,
                          size: 11,
                          color: PkgTheme.muted,
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            _shortId(u.userId),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: PkgTheme.muted,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on_rounded,
                          size: 13,
                          color:
                              u.latLong.isNotEmpty
                                  ? const Color(0xFF34A853)
                                  : PkgTheme.muted,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: GestureDetector(
                            onTap:
                                u.latLong.isNotEmpty
                                    ? () => _openMaps(u.latLong)
                                    : null,
                            child: Text(
                              address.isEmpty ? '—' : address,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: PkgTheme.muted,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (u.mobile.isNotEmpty)
                          GestureDetector(
                            onTap: () async {
                              final uri = Uri(scheme: 'tel', path: u.mobile);
                              if (await canLaunchUrl(uri)) launchUrl(uri);
                            },
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.call_rounded,
                                  size: 13,
                                  color: PkgTheme.primary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  u.mobile,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: PkgTheme.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              Container(height: 1, color: PkgTheme.line),

              // ── BOTTOM HALF: package details ───────────────────────
              Container(
                color: bandColor.withOpacity(0.07),
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            d.packageName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: PkgTheme.ink,
                              height: 1.25,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.inventory_2_rounded,
                          size: 13,
                          color: PkgTheme.muted,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '$itemCount',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: PkgTheme.muted,
                          ),
                        ),
                        const SizedBox(width: 10),
                        pkgPrice(
                          d.totalValue,
                          const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: PkgTheme.primaryDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${pkgFmtDateNum(d.startDate)} – ${pkgFmtDateNum(d.endDate)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: PkgTheme.muted,
                            ),
                          ),
                        ),
                        if (endsText.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.hourglass_bottom_rounded,
                            size: 12,
                            color: PkgTheme.muted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            endsText,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: endsColor,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 7,
                              backgroundColor: const Color(0xFFE5E7EB),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                statusColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          order.progressLabel,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: PkgTheme.muted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withOpacity(0.13),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// ADVANCED FILTER SHEET (unchanged)
// ─────────────────────────────────────────────────────────────────────────────
class _AdvFilters {
  final String userId;
  final String userName;
  final String duration;
  final String endsIn;
  final String milk;
  const _AdvFilters(
    this.userId,
    this.userName,
    this.duration,
    this.endsIn,
    this.milk,
  );
}

class _FilterSheet extends StatefulWidget {
  final _AdvFilters initial;
  final Future<List<PkgUserOption>> Function() loadUsers;
  const _FilterSheet({required this.initial, required this.loadUsers});

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  static const _presets = ['7', '15', '30'];

  final TextEditingController _userCtrl = TextEditingController();
  final TextEditingController _customCtrl = TextEditingController();
  final TextEditingController _endsCtrl = TextEditingController();

  List<PkgUserOption> _users = [];
  bool _usersLoading = true;
  String _userId = '';
  String _userName = '';
  String _durChoice = '';
  String _milk = '';

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _userId = i.userId;
    _userName = i.userName;
    _endsCtrl.text = i.endsIn;
    _milk = i.milk;
    if (i.duration.isEmpty) {
      _durChoice = '';
    } else if (_presets.contains(i.duration)) {
      _durChoice = i.duration;
    } else {
      _durChoice = 'custom';
      _customCtrl.text = i.duration;
    }
    widget.loadUsers().then((u) {
      if (!mounted) return;
      setState(() {
        _users = u;
        _usersLoading = false;
      });
    });
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _customCtrl.dispose();
    _endsCtrl.dispose();
    super.dispose();
  }

  List<PkgUserOption> get _suggestions {
    final q = _userCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return _users
        .where(
          (u) =>
              u.name.toLowerCase().contains(q) ||
              u.id.toLowerCase().contains(q),
        )
        .take(15)
        .toList();
  }

  void _apply() {
    String duration = _durChoice;
    if (_durChoice == 'custom') duration = _customCtrl.text.trim();
    Navigator.pop(
      context,
      _AdvFilters(_userId, _userName, duration, _endsCtrl.text.trim(), _milk),
    );
  }

  Widget _label(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8, top: 4),
    child: Row(
      children: [
        Icon(icon, size: 15, color: PkgTheme.primary),
        const SizedBox(width: 6),
        Text(
          text,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: PkgTheme.ink,
          ),
        ),
      ],
    ),
  );

  InputDecoration _dec(String hint, {Widget? prefix}) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: PkgTheme.muted, fontSize: 13.5),
    prefixIcon: prefix,
    filled: true,
    fillColor: PkgTheme.bg,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: PkgTheme.line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: PkgTheme.line),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: PkgTheme.primary, width: 1.5),
    ),
  );

  Widget _chip(String label, bool active, VoidCallback onTap) =>
      GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: active ? PkgTheme.primary : PkgTheme.bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: active ? PkgTheme.primary : PkgTheme.line,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : PkgTheme.muted,
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final sugg = _suggestions;
    return PkgSheet(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Filters',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: PkgTheme.ink,
                ),
              ),
              const SizedBox(height: 14),

              _label(Icons.category_outlined, 'Category'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _chip('All', _milk == '', () => setState(() => _milk = '')),
                  _chip(
                    'Milk',
                    _milk == 'milk',
                    () => setState(() => _milk = 'milk'),
                  ),
                  _chip(
                    'Non-Milk',
                    _milk == 'non_milk',
                    () => setState(() => _milk = 'non_milk'),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              _label(Icons.person_outline_rounded, 'User'),
              if (_userId.isNotEmpty)
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                  decoration: BoxDecoration(
                    color: PkgTheme.tint,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PkgTheme.primary),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_userName.isEmpty ? pkgShortId(_userId) : _userName} (${pkgShortId(_userId)})',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: PkgTheme.primary,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: PkgTheme.primary,
                        ),
                        onPressed:
                            () => setState(() {
                              _userId = '';
                              _userName = '';
                            }),
                      ),
                    ],
                  ),
                )
              else ...[
                TextField(
                  controller: _userCtrl,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 14, color: PkgTheme.ink),
                  decoration: _dec(
                    _usersLoading
                        ? 'Loading users…'
                        : 'Search by name or user ID…',
                    prefix: const Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: PkgTheme.muted,
                    ),
                  ),
                ),
                if (sugg.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    constraints: const BoxConstraints(maxHeight: 220),
                    decoration: BoxDecoration(
                      color: PkgTheme.card,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: PkgTheme.line),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: sugg.length,
                      separatorBuilder:
                          (_, __) =>
                              const Divider(height: 1, color: PkgTheme.line),
                      itemBuilder: (_, i) {
                        final u = sugg[i];
                        return InkWell(
                          onTap: () {
                            FocusScope.of(context).unfocus();
                            setState(() {
                              _userId = u.id;
                              _userName = u.name;
                              _userCtrl.clear();
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    u.name,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: PkgTheme.ink,
                                    ),
                                  ),
                                ),
                                Text(
                                  pkgShortId(u.id),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: PkgTheme.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
              const SizedBox(height: 16),

              _label(Icons.calendar_month_outlined, 'Duration (days)'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _chip(
                    'Any',
                    _durChoice == '',
                    () => setState(() => _durChoice = ''),
                  ),
                  for (final p in _presets)
                    _chip(
                      '$p days',
                      _durChoice == p,
                      () => setState(() => _durChoice = p),
                    ),
                  _chip(
                    'Custom…',
                    _durChoice == 'custom',
                    () => setState(() => _durChoice = 'custom'),
                  ),
                ],
              ),
              if (_durChoice == 'custom') ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _customCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(fontSize: 14, color: PkgTheme.ink),
                  decoration: _dec('Number of days'),
                ),
              ],
              const SizedBox(height: 16),

              _label(Icons.hourglass_bottom_rounded, 'Ends in (days)'),
              TextField(
                controller: _endsCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: const TextStyle(fontSize: 14, color: PkgTheme.ink),
                decoration: _dec('e.g. 7'),
              ),
              const SizedBox(height: 22),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          () => Navigator.pop(
                            context,
                            const _AdvFilters('', '', '', '', ''),
                          ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: PkgTheme.ink,
                        side: const BorderSide(color: PkgTheme.line),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Reset',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: _apply,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: PkgTheme.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Apply filters',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}