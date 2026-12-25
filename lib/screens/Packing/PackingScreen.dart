// lib/screens/Packing/PackingScreen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// PACKING SCREEN
//
// APIs used:
//   • get_packing_history        → paginated packing list (default page size)
//   • get_slots                  → list of delivery slots, powers the slot dropdown
//   • get_orders_crossed_stage   → orders that have crossed the "Packed" stage
//                                   (powers the "Orders" tab)
//   • PackingImageUpload.php     → multipart image upload (with ImageResizer logic)
//   • update_packing_image_name  → save uploaded image name to DB
//   • update_packing_qty         → save packed quantity to DB
//
// Tabs:
//   • Products → original packing workflow (filters, pack-now, image upload)
//   • Orders   → orders that crossed the "Packed" stage, shown with the same
//                order-card UI/colors used on the Live Orders screen
//
// Features:
//   • Date picker + Slot dropdown (loaded from get_slots, defaults to
//     "All Slots")
//   • Real-time search with 500ms debounce → triggers backend search + resets page
//   • Summary cards (Total / Unpacked / Packed) with live counts, styled like
//     the Payment Approval status chips — defaults to Unpacked on load
//   • Paginated card list (prev / next)
//   • "Pack Now" bottom sheet: qty input + image picker with compress/resize
//   • Image thumbnail viewer (full-screen dialog)
//   • Status badge (Packed ✓ / Pending ⏳)
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart'; // kIsWeb
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import '../../services/image_processor.dart';
import '../../shared/stage_orders_tab.dart';

// Re-export so screens that still do
// `import '.../PackingScreen.dart' show CrossedStageOrder, ...;`
// keep working after this code moved into the shared file.
export '../../shared/stage_orders_tab.dart'
    show
        CrossedStageOrder,
        CrossedStageOrdersSummary,
        StageOrdersTab,
        openOrderDetailReadOnly;

// ─── Design tokens (blue theme — matches the Payment Approval screen) ────────
const Color _kBg = Color(0xFFF5F7FB); // payment approver: _surface
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF111318);
const Color _kSubtext = Color(0xFF6B7280); // payment approver: _inkLight
const Color _kSubtextLight = Color(0xFFB0B8C8); // payment approver: _inkLighter
const Color _kBorder = Color(0xFFE4E8F0);
const Color _kPrimary = Color(0xFF3B6FFF); // payment approver: _accent (blue)
const Color _kPrimaryDeep = Color(0xFF6C4EFF); // payment approver: _accentDeep
const Color _kPrimarySoft = Color(0xFFEAEEFF); // payment approver: _accentSoft
const Color _kSuccess = Color(0xFF10B981); // emerald-500
const Color _kWarning = Color(0xFFF59E0B); // amber-500
const Color _kDanger = Color(0xFFEF4444); // red-500
const Color _kInfo = _kPrimary;

// Shared height for the date field and slot dropdown so they line up exactly.
const double _kFilterFieldHeight = 44;

// ─── Quantity formatting (same rule as the Payment Approval screen) ──────────
// Whole numbers drop the decimal entirely ("2"), fractional values keep only
// their significant digits ("1.5", not "1.500"). The value is rounded to 3 dp
// first — the packing qty input allows at most 3 decimals — so float noise from
// requested_qty × qs_qty (e.g. 0.30000000000000004) never leaks into the UI.
String _fmtQty(double qty) {
  final rounded = double.parse(qty.toStringAsFixed(3));
  if (rounded == rounded.roundToDouble()) return rounded.toInt().toString();
  String s = rounded.toString();
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

/// Qty display rule: unit "Count" -> whole number (no decimals);
/// any other unit -> rounded to 3 decimals; no unit -> trimmed _fmtQty.
/// Count: 15 -> "15 Count" | Kg: 1.5 -> "1.500 Kg" | Ltr: 0.2506 -> "0.251 Ltr"
String _qtyLabel(double qty, String unit) {
  final u = unit.trim();
  if (u.isEmpty) return _fmtQty(qty);
  if (u.toLowerCase() == 'count') return '${qty.toStringAsFixed(0)} $u';
  return '${qty.toStringAsFixed(3)} $u';
}

// Packing image upload endpoint
const String _kPackingImageUploadUrl =
    'https://ni.nativer.in/ac/gamma/crista/api/Packing/PackingImageUpload.php';

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

class Slot {
  final String id;
  final String slotId;
  final String slotName;
  final String startTime;
  final String endTime;
  final String startTimeFormatted;
  final String endTimeFormatted;

  const Slot({
    required this.id,
    required this.slotId,
    required this.slotName,
    required this.startTime,
    required this.endTime,
    required this.startTimeFormatted,
    required this.endTimeFormatted,
  });

  factory Slot.fromJson(Map<String, dynamic> j) {
    return Slot(
      id: j['id']?.toString() ?? '',
      slotId: j['slot_id']?.toString() ?? '',
      slotName: j['slot_name']?.toString() ?? '',
      startTime: j['start_time']?.toString() ?? '',
      endTime: j['end_time']?.toString() ?? '',
      startTimeFormatted: j['start_time_formatted']?.toString() ?? '',
      endTimeFormatted: j['end_time_formatted']?.toString() ?? '',
    );
  }

  /// Minutes-since-midnight for [startTime] (HH:MM:SS), used to figure out
  /// which slot the current time falls into.
  int get startMinutes => _hmsToMinutes(startTime);
  int get endMinutes => _hmsToMinutes(endTime);

  static int _hmsToMinutes(String hms) {
    final parts = hms.split(':');
    if (parts.length < 2) return 0;
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts[1]) ?? 0;
    return h * 60 + m;
  }
}

class PackingEntry {
  final String changeLogId;
  final String userId;
  final String userName;
  final String productCategoryId;
  final String productCategoryName;
  final String productId;
  final String productName;
  final String unitId;
  final String unitName;
  final String qsProductId;
  final String qsProductName;
  final double requestedQty;
  final double packedQty;
  // Order-level fields (injected from parent packing_order)
  final String modifyDate; // maps to delivery_date
  final String modifyNoon; // maps to noon (AM/PM)
  final String deliverySlot; // e.g. "Afternoon"
  final String mobileNumber;
  final String area;
  final String city;
  final String pincode;
  final String clusterName;
  final String teamName;
  final String orderSource;
  final String paymentStatus;
  final String packingStatus; // order-level packing_status
  // Item-level fields
  final String status;
  final String addedStaffId;
  final String addedStaffName;
  final String packedStaffId;
  final String packedStaffName;
  final String approvedStaffId;
  final String approvedStaffName;
  final String packedImageName;
  final String createdAt;
  final String updatedAt;
  final bool isApproved;
  final bool packed;
  final String type;
  final double qsQty;
  final String qsUnit;
  final double? maxWeightLimit;
  final double? comboProductQty;
  final String? comboUnit;
  final String guoruId;

  const PackingEntry({
    required this.changeLogId,
    required this.userId,
    required this.userName,
    required this.productCategoryId,
    required this.productCategoryName,
    required this.productId,
    required this.productName,
    required this.unitId,
    required this.unitName,
    required this.qsProductId,
    required this.qsProductName,
    required this.requestedQty,
    required this.packedQty,
    required this.modifyDate,
    required this.modifyNoon,
    required this.deliverySlot,
    required this.mobileNumber,
    required this.area,
    required this.city,
    required this.pincode,
    required this.clusterName,
    required this.teamName,
    required this.orderSource,
    required this.paymentStatus,
    required this.packingStatus,
    required this.status,
    required this.addedStaffId,
    required this.addedStaffName,
    required this.packedStaffId,
    required this.packedStaffName,
    required this.approvedStaffId,
    required this.approvedStaffName,
    required this.packedImageName,
    required this.createdAt,
    required this.updatedAt,
    required this.isApproved,
    required this.packed,
    required this.type,
    required this.qsQty,
    required this.qsUnit,
    this.maxWeightLimit,
    this.comboProductQty,
    this.comboUnit,
    this.guoruId = '',
  });

  /// Create from a packing_item map [j], with order-level context from [order].
  /// Also handles the old flat response shape (all fields in one map) for
  /// backward compatibility — in that case pass [order] as null.
  factory PackingEntry.fromJson(
    Map<String, dynamic> j, {
    Map<String, dynamic>? order,
  }) {
    // order context: prefer the explicit order map, fall back to flat j
    final o = order ?? j;
    final qsQty = double.tryParse(j['qs_qty']?.toString() ?? '1') ?? 1.0;
    return PackingEntry(
      changeLogId: j['change_log_id']?.toString() ?? '',
      userId: o['user_id']?.toString() ?? '',
      userName: o['user_name']?.toString() ?? '',
      productCategoryId: j['product_category_id']?.toString() ?? '',
      productCategoryName: j['product_category_name']?.toString() ?? '',
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      unitName: j['unit_name']?.toString() ?? '',
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      requestedQty: double.tryParse(j['requested_qty']?.toString() ?? '0') ?? 0,
      packedQty: double.tryParse(j['packed_qty']?.toString() ?? '0') ?? 0,
      // delivery_date from order → modifyDate; noon from order → modifyNoon
      modifyDate: (o['delivery_date'] ?? o['modify_date'] ?? '').toString(),
      modifyNoon: (o['noon'] ?? o['modify_noon'] ?? '').toString(),
      deliverySlot: (o['delivery_slot'] ?? '').toString(),
      mobileNumber: (o['mobile_number'] ?? '').toString(),
      area: (o['area'] ?? '').toString(),
      city: (o['city'] ?? '').toString(),
      pincode: (o['pincode'] ?? '').toString(),
      clusterName: (o['cluster_name'] ?? '').toString(),
      teamName: (o['team_name'] ?? '').toString(),
      orderSource: (o['order_source'] ?? '').toString(),
      paymentStatus: (o['payment_status'] ?? '').toString(),
      packingStatus: (o['packing_status'] ?? '').toString(),
      status: j['status']?.toString() ?? '',
      addedStaffId:
          (j['added_staff_id'] ?? o['added_staff_id'] ?? '').toString(),
      addedStaffName:
          (j['added_staff_name'] ?? o['added_staff_name'] ?? '').toString(),
      packedStaffId: j['packed_staff_id']?.toString() ?? '',
      packedStaffName: j['packed_staff_name']?.toString() ?? '',
      approvedStaffId: j['approved_staff_id']?.toString() ?? '',
      approvedStaffName: j['approved_staff_name']?.toString() ?? '',
      packedImageName: j['packed_image_name']?.toString() ?? '',
      createdAt: j['created_at']?.toString() ?? '',
      updatedAt: j['updated_at']?.toString() ?? '',
      isApproved: (j['is_approved']?.toString() ?? '0') == '1',
      packed: (j['packed']?.toString() ?? '0') == '1',
      type: j['type']?.toString() ?? 'Regular',
      qsQty: qsQty,
      qsUnit: j['qs_unit']?.toString() ?? j['unit_name']?.toString() ?? '',
      maxWeightLimit: double.tryParse(j['max_weight_limit']?.toString() ?? ''),
      comboProductQty: double.tryParse(
        j['combo_product_qty']?.toString() ?? '',
      ),
      comboUnit: j['combo_unit']?.toString(),
      guoruId: (o['guoru_id'] ?? j['guoru_id'] ?? '').toString(),
    );
  }

  /// Display quantity = stored qty × qs_qty
  double get displayRequestedQty => requestedQty * qsQty;
  double get displayPackedQty => packedQty * qsQty;

  bool get isCombo => type == 'Combo_Product';
}

/// Groups multiple PackingEntry items that belong to the same order (guoru_id)
class PackingOrderGroup {
  final String guoruId;
  final String userId;
  final String userName;
  final String modifyDate;
  final String modifyNoon;
  final String deliverySlot;
  final String mobileNumber;
  final String area;
  final String city;
  final String pincode;
  final String clusterName;
  final String teamName;
  final String orderSource;
  final String paymentStatus;
  final String packingStatus;
  final List<PackingEntry> items;

  const PackingOrderGroup({
    required this.guoruId,
    required this.userId,
    required this.userName,
    required this.modifyDate,
    required this.modifyNoon,
    required this.deliverySlot,
    required this.mobileNumber,
    required this.area,
    required this.city,
    required this.pincode,
    required this.clusterName,
    required this.teamName,
    required this.orderSource,
    required this.paymentStatus,
    required this.packingStatus,
    required this.items,
  });

  /// The genuine guoru_id for display. [guoruId] falls back to the change-log
  /// id when the API sent no guoru_id (it's only a grouping key then), so the
  /// card reads the raw value from the items instead.
  String get displayGuoruId => items.isNotEmpty ? items.first.guoruId : '';

  /// True if every item in the group is packed
  bool get allPacked => items.isNotEmpty && items.every((e) => e.packed);

  /// Number of items in this order
  int get itemsCount => items.length;

  /// Build groups from a flat list of PackingEntry, preserving first-seen order
  static List<PackingOrderGroup> groupEntries(List<PackingEntry> entries) {
    final Map<String, List<PackingEntry>> buckets = {};
    final List<String> order = [];
    for (final e in entries) {
      final key = e.guoruId.isNotEmpty ? e.guoruId : e.changeLogId;
      if (!buckets.containsKey(key)) {
        buckets[key] = [];
        order.add(key);
      }
      buckets[key]!.add(e);
    }
    return [
      for (final key in order)
        PackingOrderGroup(
          guoruId: key,
          userId: buckets[key]!.first.userId,
          userName: buckets[key]!.first.userName,
          modifyDate: buckets[key]!.first.modifyDate,
          modifyNoon: buckets[key]!.first.modifyNoon,
          deliverySlot: buckets[key]!.first.deliverySlot,
          mobileNumber: buckets[key]!.first.mobileNumber,
          area: buckets[key]!.first.area,
          city: buckets[key]!.first.city,
          pincode: buckets[key]!.first.pincode,
          clusterName: buckets[key]!.first.clusterName,
          teamName: buckets[key]!.first.teamName,
          orderSource: buckets[key]!.first.orderSource,
          paymentStatus: buckets[key]!.first.paymentStatus,
          packingStatus: buckets[key]!.first.packingStatus,
          items: buckets[key]!,
        ),
    ];
  }
}

class _Pagination {
  final int totalRecords;
  final int totalPages;
  final int currentPage;
  final int perPage;
  final bool hasNext;
  final bool hasPrev;

  const _Pagination({
    required this.totalRecords,
    required this.totalPages,
    required this.currentPage,
    required this.perPage,
    required this.hasNext,
    required this.hasPrev,
  });

  factory _Pagination.fromJson(Map<String, dynamic> j) => _Pagination(
    totalRecords: int.tryParse(j['total_records']?.toString() ?? '0') ?? 0,
    totalPages: int.tryParse(j['total_pages']?.toString() ?? '1') ?? 1,
    currentPage: int.tryParse(j['current_page']?.toString() ?? '1') ?? 1,
    perPage: int.tryParse(j['per_page']?.toString() ?? '5') ?? 5,
    hasNext: j['has_next'] == true || j['has_next'] == 'true',
    hasPrev: j['has_prev'] == true || j['has_prev'] == 'true',
  );

  static _Pagination empty() => const _Pagination(
    totalRecords: 0,
    totalPages: 1,
    currentPage: 1,
    perPage: 5,
    hasNext: false,
    hasPrev: false,
  );
}

/// Counts shown on the summary cards (Total / Unpacked / Packed).
class _PackingCounts {
  final int total;
  final int unpacked;
  final int packed;

  const _PackingCounts({this.total = 0, this.unpacked = 0, this.packed = 0});

  _PackingCounts copyWith({int? total, int? unpacked, int? packed}) =>
      _PackingCounts(
        total: total ?? this.total,
        unpacked: unpacked ?? this.unpacked,
        packed: packed ?? this.packed,
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class PackingScreen extends StatefulWidget {
  const PackingScreen({super.key});
  @override
  State<PackingScreen> createState() => _PackingScreenState();
}

class _PackingScreenState extends State<PackingScreen>
    with PageAnalyticsMixin, SingleTickerProviderStateMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Operations';

  @override
  String getAnalyticsPageName() => 'Packing';
  final _api = ApiService();
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  Timer? _debounce;

  // Filter state
  DateTime _selectedDate = DateTime.now();
  String _packedFilter =
      'unpacked'; // all | packed | unpacked — default: unpacked

  // Slot state (replaces the old AM/PM session toggle)
  List<Slot> _slots = [];
  String _selectedSlotId = ''; // '' = All Slots (the default on load)
  bool _slotsLoading = false;

  // Data
  List<PackingOrderGroup> _groups = [];
  _Pagination _pagination = _Pagination.empty();
  _PackingCounts _counts = const _PackingCounts();
  int _countsRequestId = 0; // guards against out-of-order count responses
  bool _loading = false;
  bool _isRefresh = false;
  String? _error;

  // Pagination
  int _currentPage = 1;
  static const int _perPage = 5;

  // Employee context
  String _employeeId = '';
  String _employeeName = '';

  // ── Tabs: Products | Orders ─────────────────────────────────────────────
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) return;
      setState(
        () {},
      ); // refresh AppBar (pagination arrows only on Products tab)
    });
    _loadEmployeeProfile();
    _loadSlots();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  // ── Employee profile ────────────────────────────────────────────────────────
  Future<void> _loadEmployeeProfile() async {
    try {
      final profile = await _api.getEmployeeProfile();
      _employeeId = profile['employee_id'] ?? '';
      _employeeName = profile['name'] ?? '';
    } catch (_) {}
  }

  // ── Slots (dropdown replacing the old AM/PM toggle) ────────────────────────
  Future<void> _loadSlots() async {
    if (!mounted) return;
    setState(() => _slotsLoading = true);
    try {
      final data = await _api.callApi(
        requestTag: 'get_slots',
        vcon: const {},
        requireAuth: true,
      );
      final contentMap = data['content'] as Map<String, dynamic>? ?? {};
      final rawList =
          (contentMap['data'] as List? ?? []).whereType<Map<String, dynamic>>();
      final slots = rawList.map((j) => Slot.fromJson(j)).toList();
      // Slot stays on "All Slots" ('') — the list loads every slot, unpacked.
      if (mounted) {
        setState(() {
          _slots = slots;
          _slotsLoading = false;
        });
      }
    } catch (_) {
      // If slots fail to load the dropdown just stays on "All Slots".
      if (mounted) setState(() => _slotsLoading = false);
    }
    _fetchEntries();
  }

  // ── Fetch packing history ───────────────────────────────────────────────────
  Future<void> _fetchEntries({bool silent = false}) async {
    if (!mounted) return;
    setState(() {
      if (silent) {
        _isRefresh = true;
      } else {
        _loading = true;
      }
      _error = null;
    });

    try {
      final vcon =
          _baseVcon(_packedFilter)
            ..['page'] = _currentPage
            ..['per_page'] = _perPage;

      // FIX: callApi throws Exception for error:true responses (including
      // "no records found"). Catch those and show _EmptyState, not _ErrorState.
      Map<String, dynamic> data;
      try {
        data = await _api.callApi(
          requestTag: 'get_packing_history',
          vcon: vcon,
          requireAuth: true,
        );
      } on Exception catch (e) {
        if (_isNoRecordsError(e)) {
          if (mounted) {
            setState(() {
              _groups = [];
              _pagination = _Pagination.empty();
              _loading = false;
              _isRefresh = false;
            });
            _refreshCounts(activeFilter: _packedFilter, activeTotal: 0);
          }
          return;
        }
        rethrow;
      }

      // Support both response shapes:
      //   NEW: { "content": { "packing_orders": [ { ...order, "packing_items": [...] } ], "pagination": {...} } }
      //   OLD: { "content": { "packing_history": [...], "pagination": {...} } }
      //        { "content": { "data": [...], "pagination": {...} } }
      final contentMap = data['content'] as Map<String, dynamic>? ?? {};

      final List<PackingEntry> list;

      if (contentMap.containsKey('packing_orders')) {
        // ── NEW grouped shape ─────────────────────────────────────────────────
        final orders =
            (contentMap['packing_orders'] as List? ?? [])
                .whereType<Map<String, dynamic>>();
        list = [
          for (final order in orders)
            for (final item
                in (order['packing_items'] as List? ?? [])
                    .whereType<Map<String, dynamic>>())
              PackingEntry.fromJson(item, order: order),
        ];
      } else {
        // ── OLD flat shape (backward compat) ──────────────────────────────────
        final rawList =
            (contentMap['packing_history'] ??
                    contentMap['data'] ??
                    contentMap['records'] ??
                    [])
                as List? ??
            [];
        list =
            rawList
                .whereType<Map<String, dynamic>>()
                .map((j) => PackingEntry.fromJson(j))
                .toList();
      }

      final pag =
          contentMap['pagination'] != null
              ? _Pagination.fromJson(
                contentMap['pagination'] as Map<String, dynamic>,
              )
              : _Pagination.empty();

      if (mounted) {
        setState(() {
          _groups = PackingOrderGroup.groupEntries(list);
          _pagination = pag;
          _loading = false;
          _isRefresh = false;
        });

        // Prefer server-provided counts if the API returns them (same shape as
        // Payment Approval's `status_counts`); otherwise derive them.
        final sc = contentMap['status_counts'];
        if (sc is Map) {
          int n(String k) => int.tryParse(sc[k]?.toString() ?? '') ?? 0;
          setState(() {
            _counts = _PackingCounts(
              total: n('total'),
              unpacked: n('unpacked'),
              packed: n('packed'),
            );
          });
        } else {
          _refreshCounts(
            activeFilter: _packedFilter,
            activeTotal: pag.totalRecords,
          );
        }
      }
    } catch (e) {
      if (mounted)
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
          _isRefresh = false;
        });
    }
  }

  // ── Shared request filters ──────────────────────────────────────────────────
  /// date + slot + search + status filter — used by the list request and by the
  /// summary-card count requests so they always agree with each other.
  Map<String, dynamic> _baseVcon(String statusFilter) {
    final dateStr =
        '${_selectedDate.year.toString().padLeft(4, '0')}'
        '-${_selectedDate.month.toString().padLeft(2, '0')}'
        '-${_selectedDate.day.toString().padLeft(2, '0')}';

    final vcon = <String, dynamic>{'packing_date': dateStr};
    if (_selectedSlotId.isNotEmpty) vcon['slot_id'] = _selectedSlotId;

    final search = _searchCtrl.text.trim();
    if (search.isNotEmpty) vcon['search'] = search;

    // Always send status_filter explicitly (including 'all') now that the
    // backend has real combined-mode support — previously omitting it for
    // 'all' relied on the server's default, which was 'unpacked', causing
    // the Total count/list to silently match Unpacked instead of both.
    vcon['status_filter'] = statusFilter;
    return vcon;
  }

  /// callApi throws for error:true responses, including "no records found".
  bool _isNoRecordsError(Object e) {
    final msg = e.toString().toLowerCase();
    return msg.contains('no record') ||
        msg.contains('not found') ||
        msg.contains('no data') ||
        msg.contains('empty') ||
        msg.contains('no packing');
  }

  // ── Summary-card counts ─────────────────────────────────────────────────────
  /// Total for one status filter under the current date / slot / search.
  /// Returns null on a real failure so the card keeps its previous number
  /// instead of flashing a misleading 0.
  Future<int?> _countFor(String filter) async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_packing_history',
        vcon:
            _baseVcon(filter)
              ..['page'] = 1
              ..['per_page'] = 1,
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      final pag = content['pagination'];
      if (pag is! Map) return 0;
      return int.tryParse(pag['total_records']?.toString() ?? '') ?? 0;
    } catch (e) {
      return _isNoRecordsError(e) ? 0 : null;
    }
  }

  /// The active filter's total is already known from the list response; the
  /// other two are fetched with 1-row queries in parallel.
  Future<void> _refreshCounts({
    required String activeFilter,
    required int activeTotal,
  }) async {
    final requestId = ++_countsRequestId;

    if (mounted) {
      setState(() {
        switch (activeFilter) {
          case 'unpacked':
            _counts = _counts.copyWith(unpacked: activeTotal);
            break;
          case 'packed':
            _counts = _counts.copyWith(packed: activeTotal);
            break;
          default:
            _counts = _counts.copyWith(total: activeTotal);
        }
      });
    }

    final others = ['all', 'unpacked', 'packed']..remove(activeFilter);
    final results = await Future.wait(others.map(_countFor));

    // A newer refresh (or a disposed screen) supersedes this one.
    if (!mounted || requestId != _countsRequestId) return;

    setState(() {
      var next = _counts;
      for (var i = 0; i < others.length; i++) {
        final v = results[i];
        if (v == null) continue;
        switch (others[i]) {
          case 'unpacked':
            next = next.copyWith(unpacked: v);
            break;
          case 'packed':
            next = next.copyWith(packed: v);
            break;
          default:
            next = next.copyWith(total: v);
        }
      }
      _counts = next;
    });
  }

  // ── Search debounce ─────────────────────────────────────────────────────────
  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      _currentPage = 1;
      _fetchEntries();
    });
  }

  // ── Pagination controls ─────────────────────────────────────────────────────
  void _prevPage() {
    if (_pagination.hasPrev) {
      _currentPage--;
      _fetchEntries();
      _scrollCtrl.jumpTo(0);
    }
  }

  void _nextPage() {
    if (_pagination.hasNext) {
      _currentPage++;
      _fetchEntries();
      _scrollCtrl.jumpTo(0);
    }
  }

  // ── Date navigation (prev / next) ──────────────────────────────────────────
  void _prevDate() {
    setState(() {
      _selectedDate = _selectedDate.subtract(const Duration(days: 1));
      _currentPage = 1;
    });
    _fetchEntries();
  }

  void _nextDate() {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    if (_selectedDate.isBefore(
      DateTime(tomorrow.year, tomorrow.month, tomorrow.day),
    )) {
      setState(() {
        _selectedDate = _selectedDate.add(const Duration(days: 1));
        _currentPage = 1;
      });
      _fetchEntries();
    }
  }

  // ── Date picker ─────────────────────────────────────────────────────────────
  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2023),
      lastDate: DateTime.now(),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(primary: _kPrimary),
            ),
            child: child!,
          ),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
        _currentPage = 1;
      });
      _fetchEntries();
    }
  }

  // ── View image full screen ──────────────────────────────────────────────────
  void _viewImage(PackingEntry entry) {
    showDialog(
      context: context,
      builder: (_) => _ImageViewerDialog(imageName: entry.packedImageName),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildAppBar(),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildProductsTab(),
                  const StageOrdersTab(stageName: 'Packed'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Tab 1: Products (original packing workflow) ────────────────────────────
  Widget _buildProductsTab() {
    return Column(
      children: [
        _FilterBar(
          selectedDate: _selectedDate,
          slots: _slots,
          selectedSlotId: _selectedSlotId,
          slotsLoading: _slotsLoading,
          packedFilter: _packedFilter,
          counts: _counts,
          searchCtrl: _searchCtrl,
          onPickDate: _pickDate,
          onPrevDate: _prevDate,
          onNextDate: _nextDate,
          onSlotChange: (v) {
            setState(() {
              _selectedSlotId = v;
              _currentPage = 1;
            });
            _fetchEntries();
          },
          onFilterChange: (v) {
            setState(() {
              _packedFilter = v;
              _currentPage = 1;
            });
            _fetchEntries();
          },
          onSearchChanged: _onSearchChanged,
        ),
        Expanded(child: _buildBody()),
      ],
    );
  }

  // ── Header: back arrow → gradient icon tile → title → actions, with the
  // tab bar underneath. Same layout as PreOrdersListScreen's shared AppBar.
  Widget _buildAppBar() {
    final hasPrev = _pagination.hasPrev;
    final hasNext = _pagination.hasNext;
    final totalPages = _pagination.totalPages;
    final onProductsTab = _tabController.index == 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: const BoxDecoration(
            color: _kWhite,
            border: Border(bottom: BorderSide(color: _kBorder)),
          ),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: _kInk,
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
                    colors: [_kPrimary, _kPrimaryDeep],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.inventory_2_rounded,
                  size: 18,
                  color: _kWhite,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Packing',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _kInk,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              if (onProductsTab && _isRefresh)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _kPrimary,
                    ),
                  ),
                ),
              if (onProductsTab && totalPages > 1) ...[
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32),
                  icon: Icon(
                    Icons.chevron_left_rounded,
                    size: 26,
                    color: hasPrev ? _kPrimary : _kSubtextLight,
                  ),
                  onPressed: hasPrev && !_loading ? _prevPage : null,
                ),
                Text(
                  '${_pagination.currentPage}/$totalPages',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                  ),
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32),
                  icon: Icon(
                    Icons.chevron_right_rounded,
                    size: 26,
                    color: hasNext ? _kPrimary : _kSubtextLight,
                  ),
                  onPressed: hasNext && !_loading ? _nextPage : null,
                ),
              ],
            ],
          ),
        ),
        Container(
          color: _kWhite,
          child: TabBar(
            controller: _tabController,
            labelColor: _kPrimary,
            unselectedLabelColor: _kSubtext,
            indicatorColor: _kPrimary,
            indicatorWeight: 2.5,
            labelStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
            unselectedLabelStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
            tabs: const [Tab(text: 'Products'), Tab(text: 'Orders')],
          ),
        ),
      ],
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }
    if (_error != null) {
      return _ErrorState(message: _error!, onRetry: _fetchEntries);
    }
    if (_groups.isEmpty) {
      return const _EmptyState();
    }
    return ListView.separated(
      controller: _scrollCtrl,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      itemCount: _groups.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder:
          (_, i) => _OrderCard(
            key: ValueKey('order_${_groups[i].guoruId}'),
            group: _groups[i],
            onViewImage: _viewImage,
            api: _api,
            employeeId: _employeeId,
            employeeName: _employeeName,
            onSaved: () => _fetchEntries(silent: true),
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FILTER BAR
// ─────────────────────────────────────────────────────────────────────────────

class _FilterBar extends StatelessWidget {
  final DateTime selectedDate;
  final List<Slot> slots;
  final String selectedSlotId;
  final bool slotsLoading;
  final String packedFilter;
  final _PackingCounts counts;
  final TextEditingController searchCtrl;
  final VoidCallback onPickDate;
  final VoidCallback onPrevDate;
  final VoidCallback onNextDate;
  final ValueChanged<String> onSlotChange;
  final ValueChanged<String> onFilterChange;
  final ValueChanged<String> onSearchChanged;

  const _FilterBar({
    required this.selectedDate,
    required this.slots,
    required this.selectedSlotId,
    required this.slotsLoading,
    required this.packedFilter,
    required this.counts,
    required this.searchCtrl,
    required this.onPickDate,
    required this.onPrevDate,
    required this.onNextDate,
    required this.onSlotChange,
    required this.onFilterChange,
    required this.onSearchChanged,
  });

  String get _selectedSlotLabel {
    if (selectedSlotId.isEmpty) return 'All Slots';
    final match = slots.where((s) => s.slotId == selectedSlotId);
    return match.isNotEmpty ? match.first.slotName : 'All Slots';
  }

  String get _dateLabel {
    final months = [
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
    final yy = (selectedDate.year % 100).toString().padLeft(2, '0');
    return '${selectedDate.day} ${months[selectedDate.month - 1]} $yy';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1: Date + Slot — split the row 50/50 and force both fields to
          // the same height (_kFilterFieldHeight) so they line up exactly.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 1,
                child: SizedBox(
                  height: _kFilterFieldHeight,
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: _kBorder),
                      borderRadius: BorderRadius.circular(10),
                      color: _kBg,
                    ),
                    child: Row(
                      children: [
                        // ← prev day
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onPrevDate();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.chevron_left_rounded,
                              size: 20,
                              color: _kPrimary,
                            ),
                          ),
                        ),
                        // Centre: calendar icon + date (tappable → date picker)
                        Expanded(
                          child: GestureDetector(
                            onTap: onPickDate,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.calendar_today_rounded,
                                  size: 15,
                                  color: _kPrimary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _dateLabel,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: _kInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // → next day
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onNextDate();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: _kPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Slot dropdown (replaces the old AM/PM toggle) — takes the
              // other half of the row and matches the date field's height.
              Expanded(
                flex: 1,
                child: SizedBox(
                  height: _kFilterFieldHeight,
                  child: PopupMenuButton<String>(
                    enabled: !slotsLoading,
                    onSelected: onSlotChange,
                    offset: const Offset(0, _kFilterFieldHeight),
                    color: _kWhite, // dropdown menu background: white
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: _kBorder),
                    ),
                    itemBuilder: (ctx) {
                      return [
                        PopupMenuItem<String>(
                          value: '',
                          child: Text(
                            'All Slots',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  selectedSlotId.isEmpty
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                              color: selectedSlotId.isEmpty ? _kPrimary : _kInk,
                            ),
                          ),
                        ),
                        for (final s in slots)
                          PopupMenuItem<String>(
                            value: s.slotId,
                            child: Text(
                              '${s.slotName} (${s.startTimeFormatted} – ${s.endTimeFormatted})',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight:
                                    selectedSlotId == s.slotId
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                color:
                                    selectedSlotId == s.slotId
                                        ? _kPrimary
                                        : _kInk,
                              ),
                            ),
                          ),
                      ];
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        border: Border.all(color: _kBorder),
                        borderRadius: BorderRadius.circular(10),
                        color: _kBg,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          slotsLoading
                              ? const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.5,
                                  color: _kPrimary,
                                ),
                              )
                              : const Icon(
                                Icons.schedule_rounded,
                                size: 15,
                                color: _kPrimary,
                              ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _selectedSlotLabel,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _kInk,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 2),
                          const Icon(
                            Icons.expand_more_rounded,
                            size: 16,
                            color: _kSubtext,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Row 2: Search
          TextField(
            controller: searchCtrl,
            onChanged: onSearchChanged,
            style: const TextStyle(fontSize: 13, color: _kInk),
            decoration: InputDecoration(
              hintText: 'Search by customer or product…',
              hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
              prefixIcon: const Icon(
                Icons.search_rounded,
                size: 18,
                color: _kSubtext,
              ),
              suffixIcon: ValueListenableBuilder<TextEditingValue>(
                valueListenable: searchCtrl,
                builder:
                    (_, val, __) =>
                        val.text.isNotEmpty
                            ? GestureDetector(
                              onTap: () {
                                searchCtrl.clear();
                                onSearchChanged('');
                              },
                              child: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: _kSubtext,
                              ),
                            )
                            : const SizedBox.shrink(),
              ),
              filled: true,
              fillColor: _kBg,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _kBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _kBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _kPrimary, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Row 3: Summary cards (Total / Unpacked / Packed) — equal-width chips
          // with live counts, same look as the Payment Approval status chips.
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _StatusFilterChip(
                    label: 'Total',
                    selected: packedFilter == 'all',
                    color: _kPrimary,
                    count: counts.total,
                    onTap: () => _selectStatus('all'),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _StatusFilterChip(
                    label: 'Unpacked',
                    selected: packedFilter == 'unpacked',
                    color: _kWarning,
                    count: counts.unpacked,
                    onTap: () => _selectStatus('unpacked'),
                  ),
                ),
              ),
              Expanded(
                child: _StatusFilterChip(
                  label: 'Packed',
                  selected: packedFilter == 'packed',
                  color: _kSuccess,
                  count: counts.packed,
                  onTap: () => _selectStatus('packed'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _selectStatus(String value) {
    if (value == packedFilter) return;
    HapticFeedback.selectionClick();
    onFilterChange(value);
  }
}

/// Summary card — mirrors Payment Approval's `_StatusFilterChip`.
class _StatusFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final int count;
  final VoidCallback onTap;

  const _StatusFilterChip({
    required this.label,
    required this.selected,
    required this.color,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.10) : _kBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? color : _kBorder,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? color : _kInk,
                ),
              ),
            ),
            const SizedBox(width: 6),
            _StatusCountBadge(count, color: color, dim: !selected),
          ],
        ),
      ),
    );
  }
}

class _StatusCountBadge extends StatelessWidget {
  final int count;
  final Color color;
  final bool dim;
  const _StatusCountBadge(
    this.count, {
    this.color = _kPrimary,
    this.dim = false,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: dim ? _kSubtextLight.withOpacity(0.5) : color,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      '$count',
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: _kWhite,
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// ORDER CARD — groups all packing_items belonging to one guoru_id
// Header shows guoru_id + customer + overall status.
// Body lists each item via _PackingItemTile (image | info | qty/save).
// Tapping the header opens order-level details (first item's details dialog).
// ─────────────────────────────────────────────────────────────────────────────

class _OrderCard extends StatelessWidget {
  final PackingOrderGroup group;
  final ValueChanged<PackingEntry> onViewImage;
  final ApiService api;
  final String employeeId;
  final String employeeName;
  final VoidCallback onSaved;

  const _OrderCard({
    super.key,
    required this.group,
    required this.onViewImage,
    required this.api,
    required this.employeeId,
    required this.employeeName,
    required this.onSaved,
  });

  @override
  Widget build(BuildContext context) {
    final isPacked = group.allPacked;

    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isPacked ? _kSuccess.withOpacity(0.3) : _kBorder,
          width: isPacked ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: (isPacked ? _kSuccess : _kWarning).withOpacity(0.07),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Order header ──────────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: _kBg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(17),
              ),
              border: Border(bottom: BorderSide(color: _kBorder)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.userName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: _kInk,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      // user id  •  guoru id  (same as Payment Approval)
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text:
                                  group.userId.length > 5
                                      ? group.userId.substring(5)
                                      : group.userId,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: _kSubtext,
                              ),
                            ),
                            if (group.displayGuoruId.isNotEmpty) ...[
                              const TextSpan(
                                text: '  •  ',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _kSubtextLight,
                                ),
                              ),
                              TextSpan(
                                text: group.displayGuoruId,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: _kSubtext,
                                ),
                              ),
                            ],
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _Badge(
                  label:
                      '${group.itemsCount} item${group.itemsCount == 1 ? '' : 's'}',
                  color: _kInfo,
                ),
              ],
            ),
          ),

          // ── Items list ───────────────────────────────────────────────────
          for (int i = 0; i < group.items.length; i++) ...[
            if (i > 0) Container(height: 1, color: _kBorder),
            _PackingItemTile(
              key: ValueKey('item_${group.items[i].changeLogId}'),
              entry: group.items[i],
              onViewImage: onViewImage,
              api: api,
              employeeId: employeeId,
              employeeName: employeeName,
              onSaved: onSaved,
            ),
          ],
        ],
      ),
    );
  }
}

/// A packing photo that has already been through the image proxy
/// (ImageProcessor: resized, badge stamped) and is waiting in memory for Save
/// to send it to PackingImageUpload.php.
class _ProcessedPhoto {
  final Uint8List bytes;
  final String fileName;
  const _ProcessedPhoto(this.bytes, this.fileName);
}

Uint8List _asUint8List(List<int> b) =>
    b is Uint8List ? b : Uint8List.fromList(b);

// Last successful GPS fix — fallback when a fresh fix is slow or fails.
String _packingLastLocation = 'N/A';

class _PackingItemTile extends StatefulWidget {
  final PackingEntry entry;
  final ValueChanged<PackingEntry> onViewImage;
  // callbacks needed by the unpacked inline section
  final ApiService api;
  final String employeeId;
  final String employeeName;
  final VoidCallback onSaved;

  const _PackingItemTile({
    super.key,
    required this.entry,
    required this.onViewImage,
    required this.api,
    required this.employeeId,
    required this.employeeName,
    required this.onSaved,
  });

  @override
  State<_PackingItemTile> createState() => _PackingItemTileState();
}

class _PackingItemTileState extends State<_PackingItemTile> {
  // Unpacked-only state
  late final TextEditingController _qtyCtrl;
  File? _imageFile;
  XFile? _pickedXFile; // keeps the original XFile for web preview
  String? _webImageUrl; // object URL for web Image.network preview
  String? _imageError;
  String? _qtyError;
  bool _saving = false;
  String? _statusMsg;
  bool _statusIsError = false;

  final _picker = ImagePicker();

  // Result of the image-proxy resize, kept in memory until Save uploads it.
  _ProcessedPhoto? _processed;
  bool _processing = false; // true while the resize is running
  Future<void>? _processingFuture;

  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    _qtyCtrl = TextEditingController(text: _fmtQty(e.displayRequestedQty));
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    super.dispose();
  }

  bool get _isPastDate {
    final today = DateTime.now();
    final todayStr =
        '${today.year.toString().padLeft(4, '0')}-'
        '${today.month.toString().padLeft(2, '0')}-'
        '${today.day.toString().padLeft(2, '0')}';
    return widget.entry.modifyDate.compareTo(todayStr) < 0;
  }

  // ── Image pick ──────────────────────────────────────────────────────────────
  // Pick at full quality — ImageProcessor.smartProcess() handles
  // resize (>1080px), JPEG conversion, badge stamping, and quality (70).
  // The resize starts right away in the background; the upload to
  // PackingImageUpload.php only happens when Save is tapped.
  Future<void> _pickImage(ImageSource source) async {
    // Start GPS now, while the camera / gallery is open, so the location is
    // ready by the time the photo comes back.
    final locationFuture = _fetchLocation();
    try {
      // Ask the native picker to downscale + re-encode the photo as a clean
      // JPEG at pick time. Raw camera files (Ultra HDR / motion-photo / MPF
      // extras, truncated trailers) can make the pure-Dart `image` decoder in
      // ImageProcessor throw "RangeError (length): Invalid value: Not in
      // inclusive range 0..N: N+1". Re-encoding natively sanitises the file;
      // ImageProcessor still stamps the badge and applies its own quality-70
      // pass afterwards. (maxWidth/maxHeight keep aspect ratio.)
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 90,
      );
      if (picked == null) return;
      setState(() {
        _pickedXFile = picked;
        _imageError = null;
        _processed = null;
        _processing = true; // spinner on the thumbnail = "resizing"
        if (kIsWeb) {
          // On web, XFile.path is an object URL — use Image.network
          _webImageUrl = picked.path;
          _imageFile = null; // File() not supported on web
        } else {
          _imageFile = File(picked.path);
          _webImageUrl = null;
        }
      });
      // Not awaited: runs in the background; Save waits for it if needed.
      _processingFuture = _processPickedImage(picked, locationFuture);
    } catch (e) {
      setState(() => _imageError = 'Failed to pick image');
    }
  }

  // GPS fix with a time limit. Never throws: on timeout or failure it falls
  // back to the last known location (or 'N/A').
  Future<String> _fetchLocation() async {
    try {
      final loc = await ImageProcessor.getCurrentLocation().timeout(
        const Duration(seconds: 6),
        onTimeout: () => _packingLastLocation,
      );
      _packingLastLocation = loc;
      return loc;
    } catch (_) {
      return _packingLastLocation;
    }
  }

  // Resizes the freshly-picked photo and keeps the result in memory. Ignored
  // if the user picked a different photo while this was running. If it fails,
  // Save simply processes the photo then.
  Future<void> _processPickedImage(
    XFile picked,
    Future<String> locationFuture,
  ) async {
    _ProcessedPhoto? processed;
    try {
      final location = await locationFuture;
      processed = await _processImage(
        picked,
        location: location,
        timestamp: ImageProcessor.formatTimestamp(DateTime.now()),
      );
    } catch (e) {
      debugPrint(
        '[Packing] Resize failed at pick-time, will retry on Save: $e',
      );
    }
    final result = processed;
    if (!mounted || !identical(_pickedXFile, picked)) return;
    setState(() {
      _processed = result;
      _processing = false;
    });
  }

  void _showImageSource() {
    showModalBottomSheet(
      context: context,
      backgroundColor: _kWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (_) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Select Image Source',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _kInk,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _SourceBtn(
                          icon: Icons.camera_alt_rounded,
                          label: 'Camera',
                          onTap: () {
                            Navigator.pop(context);
                            _pickImage(ImageSource.camera);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _SourceBtn(
                          icon: Icons.photo_library_rounded,
                          label: 'Gallery',
                          onTap: () {
                            Navigator.pop(context);
                            _pickImage(ImageSource.gallery);
                          },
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

  bool _validateQty() {
    final raw = _qtyCtrl.text.trim();
    final val = double.tryParse(raw);
    if (val == null || val <= 0) {
      setState(() => _qtyError = 'Enter a valid quantity');
      return false;
    }
    if (raw.contains('.') && raw.split('.').last.length > 3) {
      setState(() => _qtyError = 'Max 3 decimal places');
      return false;
    }
    setState(() => _qtyError = null);
    return true;
  }

  // ── Image processing via ImageProcessor (mirrors StockEntryScreen) ──────────
  // Runs at PICK time and does NOT upload anything:
  // • Calls smartProcess: resize if >1080px, white bg, staff badge, JPEG q70
  // • Accepts XFile so it works on both mobile (File) and web (bytes)
  // Returns the processed bytes + suggested file name, which are held in
  // memory until Save sends them to PackingImageUpload.php.
  Future<_ProcessedPhoto> _processImage(
    XFile xfile, {
    required String location,
    required String timestamp,
  }) async {
    final entry = widget.entry;

    debugPrint(
      '[Packing] Processing image for changeLogId=${entry.changeLogId}',
    );
    debugPrint('[Packing] kIsWeb=$kIsWeb  path=${xfile.path}');
    debugPrint('[Packing] GPS: $location');

    // ✅ smartProcess(File) on mobile (fast, like StockEntryScreen)
    // ✅ smartProcessBytes only on web
    if (kIsWeb) {
      final rawBytes = await xfile.readAsBytes();
      debugPrint('[Packing] Raw bytes: ${rawBytes.length ~/ 1024} KB');

      final result = await ImageProcessor.smartProcessBytes(
        bytes: rawBytes,
        originalName: xfile.name,
        productId: entry.changeLogId,
        staff: StaffDetails(
          employeeId: widget.employeeId,
          employeeName: widget.employeeName,
          timestamp: timestamp,
          location: location,
        ),
      );

      debugPrint(
        '[ImageProcessor/Packing] actions=${result.actions} '
        '${result.originalSize ~/ 1024}KB → ${result.outputSize ~/ 1024}KB',
      );
      return _ProcessedPhoto(
        _asUint8List(result.bytes),
        result.suggestedFileName,
      );
    } else {
      final file = File(xfile.path);

      final result = await ImageProcessor.smartProcess(
        file: file,
        productId: entry.changeLogId,
        staff: StaffDetails(
          employeeId: widget.employeeId,
          employeeName: widget.employeeName,
          timestamp: timestamp,
          location: location,
        ),
      );

      debugPrint(
        '[ImageProcessor/Packing] actions=${result.actions} '
        '${result.originalSize ~/ 1024}KB → ${result.outputSize ~/ 1024}KB',
      );
      debugPrint(
        '[ImageProcessor/Packing] suggestedFileName=${result.suggestedFileName}',
      );
      return _ProcessedPhoto(
        _asUint8List(result.bytes),
        result.suggestedFileName,
      );
    }
  }

  // Runs on Save: uploads the already-resized copy to PackingImageUpload.php.
  // If the pick-time resize is still running it waits for it; only if that
  // resize failed does it process the photo now.
  Future<String> _uploadImage(XFile xfile) async {
    final pending = _processingFuture;
    if (pending != null) await pending;

    var processed = identical(_pickedXFile, xfile) ? _processed : null;
    if (processed == null) {
      final location = await _fetchLocation();
      processed = await _processImage(
        xfile,
        location: location,
        timestamp: ImageProcessor.formatTimestamp(DateTime.now()),
      );
    }

    return await widget.api.uploadPackingImage(
      processed.bytes,
      processed.fileName,
    );
  }

  Future<void> _save() async {
    if (!_validateQty()) return;
    if (_pickedXFile == null) {
      setState(() => _imageError = 'Please select a packing image');
      return;
    }
    setState(() {
      _saving = true;
      _statusMsg = 'Processing image…';
      _statusIsError = false;
    });
    try {
      final entry = widget.entry;

      // If the resize started at pick-time is still running, wait for it
      // (status stays on "Processing image…"), then upload.
      final pending = _processingFuture;
      if (pending != null) await pending;

      setState(() => _statusMsg = 'Uploading image…');
      final uploaded = await _uploadImage(_pickedXFile!);

      setState(() => _statusMsg = 'Saving…');
      await widget.api.callApi(
        requestTag: 'update_packing_image_name',
        vcon: {
          'change_log_id': entry.changeLogId,
          'packed_image_name': uploaded,
        },
        requireAuth: true,
      );

      final displayQty = double.parse(_qtyCtrl.text.trim());
      final storedQty = displayQty / entry.qsQty;

      // 'hyviun' | 'velon' — picks the brand of the "Order Packed" email.
      // A failure here must never block packing, so fall back to '' (server -> hyviun).
      var businessType = '';
      try {
        final profile = await widget.api.getEmployeeProfile();
        businessType = (profile['current_business_type'] ?? '').toString();
      } catch (_) {}

      await widget.api.callApi(
        requestTag: 'update_packing_qty',
        vcon: {
          'change_log_id': entry.changeLogId,
          'packed_qty': storedQty.toStringAsFixed(6),
          'packed_staff_id': widget.employeeId,
          'packed_staff_name': widget.employeeName,
          'business_type': businessType,
        },
        requireAuth: true,
      );

      HapticFeedback.mediumImpact();
      if (mounted) {
        setState(() {
          _saving = false;
          _statusMsg = 'Saved';
          _statusIsError = false;
        });
      }
      widget.onSaved();
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMsg = e.toString().replaceFirst('Exception: ', '');
          _statusIsError = true;
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final isPacked = entry.packed;
    final hasImage = entry.packedImageName.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── LEFT: image panel (fixed height, no IntrinsicHeight) ──────
          GestureDetector(
            onTap: () {
              if (isPacked && hasImage) {
                widget.onViewImage(entry);
              } else if (!isPacked && !_isPastDate) {
                _showImageSource();
              }
            },
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(17),
              ),
              child: Stack(
                children: [
                  SizedBox(
                    width: 110,
                    height: 160,
                    child:
                        isPacked && hasImage
                            ? _PackingImage(
                              imageName: entry.packedImageName,
                              width: 110,
                              height: 160,
                              fit: BoxFit.cover,
                            )
                            : !isPacked &&
                                (_imageFile != null || _webImageUrl != null)
                            ? (kIsWeb
                                ? Image.network(
                                  _webImageUrl!,
                                  width: 110,
                                  height: 160,
                                  fit: BoxFit.cover,
                                )
                                : Image.file(
                                  _imageFile!,
                                  width: 110,
                                  height: 160,
                                  fit: BoxFit.cover,
                                ))
                            : Container(
                              color: _kBg,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    isPacked
                                        ? Icons.image_not_supported_outlined
                                        : Icons.add_a_photo_outlined,
                                    size: 28,
                                    color:
                                        _imageError != null
                                            ? _kDanger
                                            : _kSubtext,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    isPacked ? 'No Image' : 'Tap to add',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color:
                                          _imageError != null
                                              ? _kDanger
                                              : _kSubtext,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                  ),
                  // Resizing spinner — shown while the photo goes through
                  // the image proxy right after it is picked.
                  if (_processing && !isPacked)
                    Positioned.fill(
                      child: Container(
                        color: Colors.black38,
                        child: const Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _kWhite,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // divider line
          Container(width: 1, color: _kBorder),

          // ── RIGHT: info + actions ──────────────────────────────────
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Product name
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          entry.productName,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _kInk,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        isPacked
                            ? Icons.check_circle_rounded
                            : Icons.schedule_rounded,
                        size: 18,
                        color: isPacked ? _kSuccess : _kWarning,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  // Req qty
                  Row(
                    children: [
                      const Text(
                        'Reqstd qty: ',
                        style: TextStyle(
                          fontSize: 13,
                          color: _kSubtext,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        _qtyLabel(entry.displayRequestedQty, entry.qsUnit),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _kInk,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 6),

                  // ── PACKED: read-only packed qty ───────────────────
                  if (isPacked) ...[
                    Row(
                      children: [
                        const Text(
                          'Packed qty: ',
                          style: TextStyle(
                            fontSize: 13,
                            color: _kSubtext,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          _qtyLabel(entry.displayPackedQty, entry.qsUnit),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _kSuccess,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (entry.packedStaffName.isNotEmpty)
                      Row(
                        children: [
                          const Icon(
                            Icons.person_outline_rounded,
                            size: 13,
                            color: _kPrimary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            entry.packedStaffName,
                            style: const TextStyle(
                              fontSize: 12,
                              color: _kInk,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    if (entry.updatedAt.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.access_time_rounded,
                            size: 13,
                            color: _kSubtext,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            entry.updatedAt,
                            style: const TextStyle(
                              fontSize: 12,
                              color: _kSubtext,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ]
                  // ── PAST DATE ──────────────────────────────────────
                  else if (_isPastDate)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _kSubtext.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.event_busy_rounded,
                            size: 12,
                            color: _kSubtext,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Past Date',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _kSubtext,
                            ),
                          ),
                        ],
                      ),
                    )
                  // ── UNPACKED: qty input + save ─────────────────────
                  else ...[
                    TextField(
                      controller: _qtyCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'^\d*\.?\d*'),
                        ),
                      ],
                      onChanged: (_) => setState(() => _qtyError = null),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _kInk,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Packed qty',
                        hintStyle: const TextStyle(
                          fontSize: 11,
                          color: _kSubtext,
                        ),
                        filled: true,
                        fillColor: _kPrimarySoft,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: _kBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(
                            color: _qtyError != null ? _kDanger : _kPrimary,
                            width: 1.5,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: _kPrimary,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                    if (_qtyError != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        _qtyError!,
                        style: const TextStyle(fontSize: 9, color: _kDanger),
                      ),
                    ],
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      height: 36,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _kPrimary,
                          foregroundColor: _kWhite,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          elevation: 0,
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: _saving ? null : _save,
                        child:
                            _saving
                                ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    color: _kWhite,
                                    strokeWidth: 2,
                                  ),
                                )
                                : const Text(
                                  'Save',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                      ),
                    ),
                    if (_statusMsg != null) ...[
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Icon(
                            _statusIsError
                                ? Icons.error_outline_rounded
                                : Icons.check_circle_outline_rounded,
                            size: 11,
                            color: _statusIsError ? _kDanger : _kSuccess,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              _statusMsg!,
                              style: TextStyle(
                                fontSize: 10,
                                color: _statusIsError ? _kDanger : _kSuccess,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _SourceBtn({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: _kBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _kBorder),
        ),
        child: Column(
          children: [
            Icon(icon, size: 28, color: _kPrimary),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _kInk,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// IMAGE VIEWER DIALOG
// ─────────────────────────────────────────────────────────────────────────────

class _ImageViewerDialog extends StatelessWidget {
  final String imageName;
  const _ImageViewerDialog({required this.imageName});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: InteractiveViewer(
              child: _PackingImage(
                imageName: imageName,
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.contain,
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.close_rounded,
                  color: _kWhite,
                  size: 20,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PACKING IMAGE WIDGET (primary URL → fallback on error)
//
// URL CACHE — resolves each imageName to a single stable URL string for the
// lifetime of the app session.  Because Flutter's ImageCache is keyed on the
// URL string, thumbnail + full-screen preview always hit the *same* cache
// entry, so no second network download is made when the user taps to preview.
// ─────────────────────────────────────────────────────────────────────────────

class _PackingImage extends StatefulWidget {
  final String imageName;
  final double width;
  final double height;
  final BoxFit fit;

  const _PackingImage({
    required this.imageName,
    required this.width,
    required this.height,
    required this.fit,
  });

  // ── Static URL cache ────────────────────────────────────────────────────────
  // Once an imageName has been resolved to a URL it is stored here.
  // Every subsequent _PackingImage (thumbnail OR full-screen dialog) that uses
  // the same imageName returns the identical String, so Flutter's ImageCache
  // never fetches the image twice within the same app session.
  static final Map<String, String> _urlCache = {};

  static String _resolveUrl(String imageName) {
    return _urlCache.putIfAbsent(imageName, () {
      // The cache-bust bucket is fixed per 60-minute window so that:
      //   • within a session all widgets share the same URL (cache hit), and
      //   • stale images are automatically refreshed on the next hourly window.
      final cacheBust = DateTime.now().millisecondsSinceEpoch ~/ 60000;
      return '${ApiService.packingImageProxyUrl(imageName)}?v=$cacheBust';
    });
  }

  @override
  State<_PackingImage> createState() => _PackingImageState();
}

class _PackingImageState extends State<_PackingImage> {
  bool _failed = false;
  late final String _url;

  @override
  void initState() {
    super.initState();
    // Always use the cached URL — guaranteed to be the same string for this
    // imageName regardless of when or where this widget is created.
    _url = _PackingImage._resolveUrl(widget.imageName);
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return _placeholder();

    return Image.network(
      _url,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      // gaplessPlayback avoids a blank flash when the widget rebuilds while
      // the same image is already loaded in Flutter's ImageCache.
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _failed = true);
        });
        return _placeholder();
      },
      loadingBuilder: (_, child, event) {
        if (event == null) return child;
        return Container(
          width: widget.width,
          height: widget.height,
          color: _kBg,
          child: const Center(
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: _kPrimary,
            ),
          ),
        );
      },
    );
  }

  Widget _placeholder() => Container(
    width: widget.width,
    height: widget.height,
    color: _kBg,
    child: const Icon(
      Icons.image_not_supported_outlined,
      size: 24,
      color: _kSubtext,
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SMALL SHARED WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  final bool packed;
  const _StatusBadge({required this.packed});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color:
            packed ? _kSuccess.withOpacity(0.10) : _kWarning.withOpacity(0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color:
              packed ? _kSuccess.withOpacity(0.3) : _kWarning.withOpacity(0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            packed ? Icons.check_circle_rounded : Icons.schedule_rounded,
            size: 12,
            color: packed ? _kSuccess : _kWarning,
          ),
          const SizedBox(width: 4),
          Text(
            packed ? 'Packed' : 'Pending',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: packed ? _kSuccess : _kWarning,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCell extends StatelessWidget {
  final String label;
  final String value;
  const _InfoCell({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            color: _kSubtext,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 12,
            color: _kInk,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  const _Badge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded, size: 48, color: _kDanger),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _kSubtext),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kPrimary,
                foregroundColor: _kWhite,
                elevation: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_rounded, size: 56, color: _kSubtext),
          SizedBox(height: 12),
          Text(
            'No packing entries found',
            style: TextStyle(
              fontSize: 14,
              color: _kSubtext,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Try adjusting the date, slot, or search.',
            style: TextStyle(fontSize: 12, color: _kSubtext),
          ),
        ],
      ),
    );
  }
}
