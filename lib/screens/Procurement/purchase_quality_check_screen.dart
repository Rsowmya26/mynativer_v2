// lib/screens/Procurement/purchase_quality_check_screen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// PURCHASE QUALITY CHECK SCREEN
//
// API used:
//   • get_purchase_qc_list  → paginated, supplier-grouped purchase QC list
//
// Images (purchase item photo + bill photo) are fetched through
// purchase_image_proxy.php, exactly the same pattern PackingScreen.dart uses
// for packing_image_proxy.php: build a proxy URL from the raw image_*_name /
// bill_image_* path returned by the API, load it with Image.network, and
// fall back to a placeholder icon on error.
//
// Features:
//   • Date picker + AM/PM session toggle (auto-defaults to current session)
//   • Search (by supplier/product) + Approval-status + QC-status filter chips
//   • Supplier-grouped, expandable cards (mirrors the day-grouped ledger style)
//   • Each item shows milk-can / item-qty details, QC readings (degree, fat,
//     snf, water content, CLR) when present, and purchase + bill image
//     thumbnails that open full-screen on tap
//   • Paginated list (prev / next), pull-to-refresh
//   • Staff/QC/Approval details shown in Info sheet
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import '../../services/image_processor.dart';

/// Opens an image URL in a new browser tab (web) / external viewer
/// (mobile) so the user can save/download it. Requires the `url_launcher`
/// package — already used elsewhere in the app for external links; add it
/// to pubspec.yaml if this screen is the first to need it.
Future<void> _downloadImageUrl(String url) async {
  if (url.isEmpty) return;
  final uri = Uri.parse(url);
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

// ─── Design tokens (matches PurchaseEntryScreen / PackingScreen palette) ─────
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kBg = Color(0xFFF5F7FB);
const Color _kInk = Color(0xFF111318);
const Color _kInkLight = Color(0xFF6B7280);
const Color _kBorder = Color(0xFFE4E8F0);
const Color _kAccent = Color(0xFF3B6FFF);
const Color _kAccentSoft = Color(0xFFEAEEFF);
const Color _kSuccess = Color(0xFF10B981);
const Color _kWarning = Color(0xFFF59E0B);
const Color _kDanger = Color(0xFFEF4444);
const Color _kInfo = Color(0xFF3B82F6);

/// Returns just the last 8 characters of a supplier id (e.g.
/// "TFMU_00003204" → "00003204"). Falls back to the raw id if it's
/// shorter than 8 characters.
String _shortSupplierId(String id) {
  if (id.isEmpty) return '—';
  return id.length <= 8 ? id : id.substring(id.length - 8);
}

/// Truncates an id/number string to its last [tailLen] characters with a
/// LEADING ellipsis ("....0068") rather than a trailing one, so the
/// meaningful (rightmost / most unique) digits stay visible instead of
/// being the part that gets cut off.
String _idTail(String id, {int tailLen = 4}) {
  if (id.isEmpty || id == '—') return '—';
  if (id.length <= tailLen) return id;
  return '....${id.substring(id.length - tailLen)}';
}

/// Convert "YYYY-MM-DD" or "YYYY-MM-DD HH:mm:ss[ AM/PM]" → "DD-MM-YYYY".
/// Falls back to the raw string if it doesn't match the expected shape.
String _fmtDDMMYYYY(String raw) {
  if (raw.isEmpty) return '—';
  final datePart = raw.split(' ').first;
  final parts = datePart.split('-');
  if (parts.length == 3 && parts[0].length == 4) {
    return '${parts[2]}-${parts[1]}-${parts[0]}';
  }
  return raw;
}

/// Format datetime for display with time
String _formatDateTime(String raw) {
  if (raw.isEmpty) return '—';
  try {
    final parts = raw.split(' ');
    if (parts.length >= 2) {
      final dateParts = parts[0].split('-');
      if (dateParts.length == 3) {
        final timeParts = parts[1].split(':');
        if (timeParts.length >= 2) {
          return '${dateParts[2]}-${dateParts[1]}-${dateParts[0]} ${timeParts[0]}:${timeParts[1]}';
        }
        return '${dateParts[2]}-${dateParts[1]}-${dateParts[0]}';
      }
    }
    return _fmtDDMMYYYY(raw);
  } catch (_) {
    return raw;
  }
}

/// Formats a number with comma thousand-separators, Indian digit grouping
/// (e.g. 123456.5 -> "1,23,456.50"), always with 2 decimal places.
String _formatAmount(double value) {
  final isNegative = value < 0;
  final fixed = value.abs().toStringAsFixed(2);
  final dotIndex = fixed.indexOf('.');
  String intPart = fixed.substring(0, dotIndex);
  final decPart = fixed.substring(dotIndex + 1);

  if (intPart.length > 3) {
    final lastThree = intPart.substring(intPart.length - 3);
    var rest = intPart.substring(0, intPart.length - 3);
    rest = rest.replaceAllMapped(RegExp(r'\B(?=(\d{2})+(?!\d))'), (m) => ',');
    intPart = '$rest,$lastThree';
  }
  return '${isNegative ? '-' : ''}$intPart.$decPart';
}

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

/// Details of the previous (last) purchase of the same product — shown in the
/// Info sheet so the QC / approver can compare against today's rate/supplier.
class LastPurchaseInfo {
  final String date; // e.g. 2025-06-12
  final String time; // e.g. 06:45 PM or 18:45:00
  final String supplierName;
  final double rate;

  const LastPurchaseInfo({
    required this.date,
    required this.time,
    required this.supplierName,
    required this.rate,
  });

  /// Supports BOTH shapes from the API:
  ///   1) nested : "last_purchase": { "purchase_date", "purchase_time"/"created_at",
  ///                                  "supplier_name", "item_rate"/"rate" }
  ///   2) flat   : "last_purchase_date", "last_purchase_time",
  ///               "last_supplier_name", "last_purchase_rate"
  /// Returns null when the backend sent nothing (first purchase / no data).
  static LastPurchaseInfo? fromItemJson(Map<String, dynamic> j) {
    String _s(dynamic v) {
      final t = v?.toString().trim() ?? '';
      return (t.isEmpty ||
              t.toLowerCase() == 'none' ||
              t.toLowerCase() == 'null')
          ? ''
          : t;
    }

    double _n(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0;

    String date, time, supplier;
    double rate;

    final nested = j['last_purchase'];
    if (nested is Map) {
      final m = Map<String, dynamic>.from(nested);
      final created = _s(m['created_at']);
      date = _s(m['purchase_date']);
      time = _s(m['purchase_time']);
      if (time.isEmpty && created.contains(' ')) {
        time = created.split(' ').skip(1).join(' ');
      }
      if (date.isEmpty && created.isNotEmpty) date = created.split(' ').first;
      supplier = _s(m['supplier_name']);
      rate = _n(m['item_rate'] ?? m['rate']);
    } else {
      date = _s(j['last_purchase_date']);
      time = _s(j['last_purchase_time']);
      supplier = _s(j['last_supplier_name']);
      rate = _n(j['last_purchase_rate']);
    }

    if (date.isEmpty && supplier.isEmpty && rate == 0) return null;
    return LastPurchaseInfo(
      date: date,
      time: time,
      supplierName: supplier,
      rate: rate,
    );
  }

  /// "HH:mm[:ss]" / "hh:mm AM" → "HH:mm" / "hh:mm AM" (drops seconds).
  String get displayTime {
    if (time.isEmpty) return '—';
    final parts = time.split(' ');
    final hm = parts.first.split(':');
    final short = hm.length >= 2 ? '${hm[0]}:${hm[1]}' : parts.first;
    return parts.length > 1 ? '$short ${parts.sublist(1).join(' ')}' : short;
  }
}

class PurchaseQcItem {
  final String purchaseId;
  final String supplierId;
  final String supplierName;
  final String productCategoryId;
  final String productCategoryName;
  final String productId;
  final String productName;

  final String milkCanId;
  final String milkCanName;
  final double milkCanWeight;
  final double milkGrossWeight;
  final double milkQty;
  final String sampleBoxNumber;

  final double degree;
  final double fat;
  final double snf;
  final double waterContent;
  final double clr;

  final String unitId;
  final String unitName;
  final double itemQty;
  final double itemRate;
  final double itemPurchasePrice;

  final String purchaseDate;
  final String purchaseNoon;
  final String createdAt;
  final String updatedAt;
  final bool isApproved;

  final String imageOneName;
  final String imageTwoName;
  final String imageThreeName;
  final String? qcImageName;

  final String billImageOne;
  final String billImageTwo;
  final String billImageThree;

  // Staff/QC/Approval details
  final String staffId;
  final String staffName;
  final String qcUpdatedId;
  final String qcUpdatedName;
  final String qcUpdatedAt;
  final String approvalId;
  final String approvalName;
  final String approvalAt;

  // Previous purchase details (null when none)
  final LastPurchaseInfo? lastPurchase;

  const PurchaseQcItem({
    required this.purchaseId,
    required this.supplierId,
    required this.supplierName,
    required this.productCategoryId,
    required this.productCategoryName,
    required this.productId,
    required this.productName,
    required this.milkCanId,
    required this.milkCanName,
    required this.milkCanWeight,
    required this.milkGrossWeight,
    required this.milkQty,
    required this.sampleBoxNumber,
    required this.degree,
    required this.fat,
    required this.snf,
    required this.waterContent,
    required this.clr,
    required this.unitId,
    required this.unitName,
    required this.itemQty,
    required this.itemRate,
    required this.itemPurchasePrice,
    required this.purchaseDate,
    required this.purchaseNoon,
    required this.createdAt,
    required this.updatedAt,
    required this.isApproved,
    required this.imageOneName,
    required this.imageTwoName,
    required this.imageThreeName,
    required this.qcImageName,
    required this.billImageOne,
    required this.billImageTwo,
    required this.billImageThree,
    required this.staffId,
    required this.staffName,
    required this.qcUpdatedId,
    required this.qcUpdatedName,
    required this.qcUpdatedAt,
    required this.approvalId,
    required this.approvalName,
    required this.approvalAt,
    this.lastPurchase,
  });

  factory PurchaseQcItem.fromJson(Map<String, dynamic> j) {
    double _num(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0;
    // The API sends the literal string "None" (not JSON null, not "") for
    // qc_image_name when no QC photo has been uploaded yet. Left as-is,
    // every `qcImageName!.isNotEmpty` check downstream would treat "None"
    // as a real filename — marking the item as QC'd and trying to load an
    // image literally named "None". Normalize any such placeholder to a
    // true null right here so the rest of the model just works.
    String? _cleanNullable(dynamic v) {
      if (v == null) return null;
      var s = v.toString().trim();
      // The API also sometimes sends a literal quoted-empty string (e.g.
      // `""`) instead of null/empty when no file has been set. Strip any
      // surrounding quote characters before checking for emptiness so
      // that placeholder is caught too, instead of being treated as a
      // real (non-empty) filename.
      while (s.length >= 2 &&
          ((s.startsWith('"') && s.endsWith('"')) ||
              (s.startsWith("'") && s.endsWith("'")))) {
        s = s.substring(1, s.length - 1).trim();
      }
      if (s.isEmpty) return null;
      switch (s.toLowerCase()) {
        case 'none':
        case 'null':
        case 'n/a':
        case 'na':
          return null;
        default:
          return s;
      }
    }

    return PurchaseQcItem(
      purchaseId: j['purchase_id']?.toString() ?? '',
      supplierId: j['supplier_id']?.toString() ?? '',
      supplierName: j['supplier_name']?.toString() ?? '',
      productCategoryId: j['product_category_id']?.toString() ?? '',
      productCategoryName: j['product_category_name']?.toString() ?? '',
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      milkCanId: j['milk_can_id']?.toString() ?? '',
      milkCanName: j['milk_can_name']?.toString() ?? '',
      milkCanWeight: _num(j['milk_can_weight']),
      milkGrossWeight: _num(j['milk_gross_weight']),
      milkQty: _num(j['milk_qty']),
      sampleBoxNumber: j['sample_box_number']?.toString() ?? '',
      degree: _num(j['degree']),
      fat: _num(j['fat']),
      snf: _num(j['snf']),
      waterContent: _num(j['water_content']),
      clr: _num(j['clr']),
      unitId: j['unit_id']?.toString() ?? '',
      unitName: j['unit_name']?.toString() ?? '',
      itemQty: _num(j['item_qty']),
      itemRate: _num(j['item_rate']),
      itemPurchasePrice: _num(j['item_purchase_price']),
      purchaseDate: j['purchase_date']?.toString() ?? '',
      purchaseNoon: j['purchase_noon']?.toString() ?? '',
      createdAt: j['created_at']?.toString() ?? '',
      updatedAt: j['updated_at']?.toString() ?? '',
      isApproved: (j['is_approved']?.toString() ?? '0') == '1',
      imageOneName: _cleanNullable(j['image_one_name']) ?? '',
      imageTwoName: _cleanNullable(j['image_two_name']) ?? '',
      imageThreeName: _cleanNullable(j['image_three_name']) ?? '',
      qcImageName: _cleanNullable(j['qc_image_name']),
      billImageOne: _cleanNullable(j['bill_image_one']) ?? '',
      billImageTwo: _cleanNullable(j['bill_image_two']) ?? '',
      billImageThree: _cleanNullable(j['bill_image_three']) ?? '',
      staffId: j['staff_id']?.toString() ?? '',
      staffName: j['staff_name']?.toString() ?? '',
      qcUpdatedId: j['qc_updated_id']?.toString() ?? '',
      qcUpdatedName: j['qc_updated_name']?.toString() ?? '',
      qcUpdatedAt: j['qc_updated_at']?.toString() ?? '',
      approvalId: j['approval_id']?.toString() ?? '',
      approvalName: j['approval_name']?.toString() ?? '',
      approvalAt: j['approval_at']?.toString() ?? '',
      lastPurchase: LastPurchaseInfo.fromItemJson(j),
    );
  }

  bool get isMilk => productCategoryId == 'PCID_00001';

  bool get hasQc =>
      (qcImageName != null && qcImageName!.isNotEmpty) ||
      degree > 0 ||
      fat > 0 ||
      snf > 0 ||
      waterContent > 0 ||
      clr > 0;

  List<MapEntry<String, String>> get allImageEntries => [
    if (imageOneName.isNotEmpty) MapEntry('Purchase Image 1', imageOneName),
    if (imageTwoName.isNotEmpty) MapEntry('Purchase Image 2', imageTwoName),
    if (imageThreeName.isNotEmpty) MapEntry('Purchase Image 3', imageThreeName),
    if (qcImageName != null && qcImageName!.isNotEmpty)
      MapEntry('QC Image', qcImageName!),
    if (billImageOne.isNotEmpty) MapEntry('Bill Image 1', billImageOne),
    if (billImageTwo.isNotEmpty) MapEntry('Bill Image 2', billImageTwo),
    if (billImageThree.isNotEmpty) MapEntry('Bill Image 3', billImageThree),
  ];
}

class PurchaseQcSupplierGroup {
  final String supplierId;
  final String supplierName;
  final double totalPurchaseValue;
  final double totalQuantity;
  final int itemCount;
  final int approvedCount;
  final int pendingCount;
  final int hasQcCount;
  final int noQcCount;
  final List<PurchaseQcItem> items;

  const PurchaseQcSupplierGroup({
    required this.supplierId,
    required this.supplierName,
    required this.totalPurchaseValue,
    required this.totalQuantity,
    required this.itemCount,
    required this.approvedCount,
    required this.pendingCount,
    required this.hasQcCount,
    required this.noQcCount,
    required this.items,
  });

  factory PurchaseQcSupplierGroup.fromJson(Map<String, dynamic> j) {
    final rawItems = (j['items'] as List? ?? []);
    return PurchaseQcSupplierGroup(
      supplierId: j['supplier_id']?.toString() ?? '',
      supplierName: j['supplier_name']?.toString() ?? '',
      totalPurchaseValue:
          double.tryParse(j['total_purchase_value']?.toString() ?? '0') ?? 0,
      totalQuantity:
          double.tryParse(j['total_quantity']?.toString() ?? '0') ?? 0,
      itemCount: int.tryParse(j['item_count']?.toString() ?? '0') ?? 0,
      approvedCount: int.tryParse(j['approved_count']?.toString() ?? '0') ?? 0,
      pendingCount: int.tryParse(j['pending_count']?.toString() ?? '0') ?? 0,
      hasQcCount: int.tryParse(j['has_qc_count']?.toString() ?? '0') ?? 0,
      noQcCount: int.tryParse(j['no_qc_count']?.toString() ?? '0') ?? 0,
      items:
          rawItems
              .whereType<Map<String, dynamic>>()
              .map(PurchaseQcItem.fromJson)
              .toList(),
    );
  }

  PurchaseQcSupplierGroup copyWith({
    int? itemCount,
    List<PurchaseQcItem>? items,
    int? approvedCount,
    int? pendingCount,
    int? hasQcCount,
    int? noQcCount,
  }) => PurchaseQcSupplierGroup(
    supplierId: supplierId,
    supplierName: supplierName,
    totalPurchaseValue: totalPurchaseValue,
    totalQuantity: totalQuantity,
    itemCount: itemCount ?? this.itemCount,
    approvedCount: approvedCount ?? this.approvedCount,
    pendingCount: pendingCount ?? this.pendingCount,
    hasQcCount: hasQcCount ?? this.hasQcCount,
    noQcCount: noQcCount ?? this.noQcCount,
    items: items ?? this.items,
  );
}

class _QcSummary {
  final int total;
  final int pending; // QC not yet updated
  final int completed; // QC updated

  const _QcSummary({
    required this.total,
    required this.pending,
    required this.completed,
  });

  factory _QcSummary.fromJson(Map<String, dynamic> j) => _QcSummary(
    total: int.tryParse(j['total_items']?.toString() ?? '0') ?? 0,
    pending: int.tryParse(j['pending_count']?.toString() ?? '0') ?? 0,
    completed: int.tryParse(j['completed_count']?.toString() ?? '0') ?? 0,
  );

  static _QcSummary empty() =>
      const _QcSummary(total: 0, pending: 0, completed: 0);
}

/// Milk-tab summary (API: content.milk_summary).
class _MilkSummary {
  final int totalSuppliers;
  final double regularQty;
  final double buffaloQty;
  final double otherQty;
  final double overallQty;

  const _MilkSummary({
    required this.totalSuppliers,
    required this.regularQty,
    required this.buffaloQty,
    required this.otherQty,
    required this.overallQty,
  });

  factory _MilkSummary.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;
    return _MilkSummary(
      totalSuppliers: int.tryParse(j['total_suppliers']?.toString() ?? '') ?? 0,
      regularQty: d(j['regular_milk_qty']),
      buffaloQty: d(j['buffalo_milk_qty']),
      otherQty: d(j['other_milk_qty']),
      overallQty: d(j['overall_milk_qty']),
    );
  }

  static _MilkSummary empty() => const _MilkSummary(
    totalSuppliers: 0,
    regularQty: 0,
    buffaloQty: 0,
    otherQty: 0,
    overallQty: 0,
  );
}

class _Pagination {
  final int currentPage;
  final int perPage;
  final int totalRecords;
  final int totalPages;
  final bool hasNext;
  final bool hasPrevious;

  const _Pagination({
    required this.currentPage,
    required this.perPage,
    required this.totalRecords,
    required this.totalPages,
    required this.hasNext,
    required this.hasPrevious,
  });

  factory _Pagination.fromJson(Map<String, dynamic> j) => _Pagination(
    currentPage: int.tryParse(j['current_page']?.toString() ?? '1') ?? 1,
    perPage: int.tryParse(j['per_page']?.toString() ?? '25') ?? 2,
    totalRecords: int.tryParse(j['total_records']?.toString() ?? '0') ?? 0,
    totalPages: int.tryParse(j['total_pages']?.toString() ?? '1') ?? 1,
    hasNext: j['has_next'] == true || j['has_next'] == 'true',
    hasPrevious: j['has_previous'] == true || j['has_previous'] == 'true',
  );

  static _Pagination empty() => const _Pagination(
    currentPage: 1,
    perPage: 25,
    totalRecords: 0,
    totalPages: 1,
    hasNext: false,
    hasPrevious: false,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// STATUS TABS  (Total / Pending / Completed — based on QC, not approval)
// ─────────────────────────────────────────────────────────────────────────────

class _QcStatusTab {
  final String key; // 'pending' | 'completed' | 'all'
  final String apiQcStatus; // value sent as qc_status
  final String label;
  final Color color;
  final int Function(_QcSummary) count;

  const _QcStatusTab(
    this.key,
    this.apiQcStatus,
    this.label,
    this.color,
    this.count,
  );
}

final List<_QcStatusTab> _kQcStatusTabs = [
  _QcStatusTab('all', 'all', 'Total', _kAccent, (s) => s.total),
  _QcStatusTab('pending', 'no_qc', 'Pending', _kWarning, (s) => s.pending),
  _QcStatusTab(
    'completed',
    'has_qc',
    'Completed',
    _kSuccess,
    (s) => s.completed,
  ),
];

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class PurchaseQualityCheckScreen extends StatefulWidget {
  const PurchaseQualityCheckScreen({super.key});

  @override
  State<PurchaseQualityCheckScreen> createState() =>
      _PurchaseQualityCheckScreenState();
}

class _PurchaseQualityCheckScreenState extends State<PurchaseQualityCheckScreen>
    with SingleTickerProviderStateMixin, PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Procurement';

  @override
  String getAnalyticsPageName() => 'QualityControl';
  final _api = ApiService();
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  Timer? _debounce;

  // Filter state
  DateTime _selectedDate = DateTime.now();
  String _session = DateTime.now().hour < 12 ? 'AM' : 'PM';
  String _statusTab = 'pending'; // default: QC pending
  // Employee's current business type ('hyviun' | 'velon' | ''), from the
  // profile. The API already scopes the list to it server-side.
  String _businessType = '';

  // Hyviun keeps the Milk / Non Milk tabs. Velon (or unset) has no tabs and
  // lists everything the API returns.
  bool get _showCategoryTabs => _businessType == 'hyviun';

  String _categoryFilter = 'all';

  late final TabController _categoryTabController;
  static const List<String> _categoryTabValues = ['milk', 'non_milk'];

  // Data
  List<PurchaseQcSupplierGroup> _groups = [];
  _QcSummary _summary = _QcSummary.empty();
  _MilkSummary _milkSummary = _MilkSummary.empty();
  _Pagination _pagination = _Pagination.empty();
  bool _loading = false;
  bool _isRefresh = false;
  bool _loadingMore = false;
  String? _error;

  final Set<String> _collapsed = {};

  int _currentPage = 1;
  static const int _perPage = 25;

  String _employeeId = '';
  String _employeeName = '';

  @override
  void initState() {
    super.initState();
    _categoryTabController = TabController(length: 2, vsync: this);
    _scrollCtrl.addListener(_onScroll);
    _init();
  }

  // The business type must be known before the first fetch so the category
  // filter ('milk' for Hyviun, 'all' otherwise) is correct from the start.
  Future<void> _init() async {
    await _loadEmployeeProfile();
    if (!mounted) return;
    _fetchQcList();
  }

  Future<void> _loadEmployeeProfile() async {
    try {
      final profile = await _api.getEmployeeProfile();
      if (!mounted) return;
      setState(() {
        _employeeId = profile['employee_id'] ?? '';
        _employeeName = profile['name'] ?? '';
        _businessType =
            (profile['current_business_type'] ?? '')
                .toString()
                .trim()
                .toLowerCase();
        _categoryFilter = _businessType == 'hyviun' ? 'milk' : 'all';
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    _categoryTabController.dispose();
    super.dispose();
  }

  void _mergeGroups(List<PurchaseQcSupplierGroup> incoming) {
    final merged = List<PurchaseQcSupplierGroup>.from(_groups);
    for (final newGroup in incoming) {
      final idx = merged.indexWhere((g) => g.supplierId == newGroup.supplierId);
      if (idx == -1) {
        merged.add(newGroup);
        continue;
      }
      final existing = merged[idx];
      final existingIds = existing.items.map((it) => it.purchaseId).toSet();
      final combinedItems = [
        ...existing.items,
        ...newGroup.items.where((it) => !existingIds.contains(it.purchaseId)),
      ];
      merged[idx] = existing.copyWith(
        items: combinedItems,
        itemCount: existing.itemCount + newGroup.itemCount,
        approvedCount: newGroup.approvedCount,
        pendingCount: newGroup.pendingCount,
        hasQcCount: newGroup.hasQcCount,
        noQcCount: newGroup.noQcCount,
      );
    }
    for (final g in merged) {
      g.items.sort((a, b) {
        final aPending = a.hasQc ? 1 : 0;
        final bPending = b.hasQc ? 1 : 0;
        return aPending.compareTo(bPending);
      });
    }
    _groups = merged;
  }

  Future<void> _fetchQcList({
    bool silent = false,
    bool loadMore = false,
  }) async {
    if (!mounted) return;
    // A fresh load / refresh always starts again from page 1.
    if (!loadMore) _currentPage = 1;
    setState(() {
      if (loadMore) {
        _loadingMore = true;
      } else if (silent) {
        _isRefresh = true;
      } else {
        _loading = true;
      }
      _error = null;
    });

    try {
      final dateStr =
          '${_selectedDate.year.toString().padLeft(4, '0')}'
          '-${_selectedDate.month.toString().padLeft(2, '0')}'
          '-${_selectedDate.day.toString().padLeft(2, '0')}';

      final vcon = <String, dynamic>{
        'purchase_date': dateStr,
        'purchase_noon': _session,
        'search_term':
            _searchCtrl.text.trim().isEmpty ? null : _searchCtrl.text.trim(),
        'search_field': 'all',
        'qc_status':
            _kQcStatusTabs.firstWhere((t) => t.key == _statusTab).apiQcStatus,
        'category_filter': _categoryFilter,
        'page': _currentPage,
        'per_page': _perPage,
      };

      Map<String, dynamic> data;
      try {
        data = await _api.callApi(
          requestTag: 'get_purchase_qc_list',
          vcon: vcon,
          requireAuth: true,
        );
      } on Exception catch (e) {
        final msg = e.toString().toLowerCase();
        if (msg.contains('no record') ||
            msg.contains('not found') ||
            msg.contains('no data') ||
            msg.contains('empty')) {
          if (mounted) {
            setState(() {
              if (!loadMore) {
                _groups = [];
                _summary = _QcSummary.empty();
                _milkSummary = _MilkSummary.empty();
              }
              _pagination = _Pagination.empty();
              _loading = false;
              _isRefresh = false;
              _loadingMore = false;
            });
          }
          return;
        }
        rethrow;
      }

      final contentMap = data['content'] as Map<String, dynamic>? ?? {};
      final rawGroups = (contentMap['purchase_qc'] as List? ?? []);
      final groups =
          rawGroups
              .whereType<Map<String, dynamic>>()
              .map(PurchaseQcSupplierGroup.fromJson)
              .toList();

      for (final g in groups) {
        g.items.sort((a, b) {
          final aPending = a.hasQc ? 1 : 0;
          final bPending = b.hasQc ? 1 : 0;
          return aPending.compareTo(bPending);
        });
      }

      final summary =
          contentMap['summary'] != null
              ? _QcSummary.fromJson(
                contentMap['summary'] as Map<String, dynamic>,
              )
              : _QcSummary.empty();

      final milkSummary =
          contentMap['milk_summary'] is Map<String, dynamic>
              ? _MilkSummary.fromJson(
                contentMap['milk_summary'] as Map<String, dynamic>,
              )
              : _MilkSummary.empty();

      final pag =
          contentMap['pagination'] != null
              ? _Pagination.fromJson(
                contentMap['pagination'] as Map<String, dynamic>,
              )
              : _Pagination.empty();

      if (mounted) {
        setState(() {
          if (loadMore) {
            _mergeGroups(groups);
          } else {
            _groups = groups;
          }
          _summary = summary;
          _milkSummary = milkSummary;
          _pagination = pag;
          _loading = false;
          _isRefresh = false;
          _loadingMore = false;
        });
      }
    } catch (e) {
      if (loadMore) {
        // Keep the list already on screen; allow the next scroll to retry.
        _currentPage = _currentPage > 1 ? _currentPage - 1 : 1;
        if (mounted) {
          setState(() => _loadingMore = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not load more. Try again.')),
          );
        }
        return;
      }
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
          _isRefresh = false;
          _loadingMore = false;
        });
      }
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      _currentPage = 1;
      _fetchQcList();
    });
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    if (pos.extentAfter < 300) _loadMore();
  }

  void _loadMore() {
    if (!_pagination.hasNext || _loadingMore || _loading || _isRefresh) return;
    _currentPage++;
    _fetchQcList(loadMore: true);
  }

  void _selectStatusTab(String key) {
    if (key == _statusTab) return;
    HapticFeedback.selectionClick();
    setState(() {
      _statusTab = key;
      _currentPage = 1;
    });
    if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
    _fetchQcList();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2023),
      lastDate: DateTime.now(),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(
              ctx,
            ).copyWith(colorScheme: const ColorScheme.light(primary: _kAccent)),
            child: child!,
          ),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
        _currentPage = 1;
      });
      _fetchQcList();
    }
  }

  void _shiftDate(int days) {
    final next = _selectedDate.add(Duration(days: days));
    if (next.isAfter(DateTime.now())) return;
    setState(() {
      _selectedDate = next;
      _currentPage = 1;
    });
    _fetchQcList();
  }

  String _safeXFileName(XFile xfile) {
    try {
      final name = xfile.name;
      if (name.isEmpty || name.trim().toLowerCase() == 'undefined') {
        return '';
      }
      return name;
    } catch (_) {
      return '';
    }
  }

  // Sends one picked QC photo through the image proxy (ImageProcessor: resize,
  // JPEG, staff badge) and returns the resized bytes + file name. Called the
  // moment a photo is picked. It does NOT upload anything — the upload to the
  // QC image API happens in _submitQcUpdate when Save is tapped.
  // If processing fails, the raw bytes (with a generated name) are returned so
  // Save can still upload the photo. Returns null only if the file couldn't be
  // read at all.
  Future<_ProcessedPhoto?> _processQcImage(
    PurchaseQcItem item,
    XFile xfile,
    Future<String> locationFuture,
  ) async {
    try {
      final rawBytes = await xfile.readAsBytes();
      final safeName = _safeXFileName(xfile);

      try {
        final location = await locationFuture;
        final timestamp = ImageProcessor.formatTimestamp(DateTime.now());

        final result = await ImageProcessor.smartProcessBytes(
          bytes: rawBytes,
          originalName:
              safeName.isEmpty
                  ? '${DateTime.now().millisecondsSinceEpoch}.jpg'
                  : safeName,
          productId: '${item.purchaseId}_QC',
          staff: StaffDetails(
            employeeId: _employeeId,
            employeeName: _employeeName,
            timestamp: timestamp,
            location: location,
          ),
        );

        return _ProcessedPhoto(
          _asUint8List(result.bytes),
          result.suggestedFileName,
        );
      } catch (e) {
        final fallbackName =
            safeName.isEmpty
                ? '${item.purchaseId}_QC_${DateTime.now().millisecondsSinceEpoch}.jpg'
                : '${item.purchaseId}_QC_$safeName';
        return _ProcessedPhoto(rawBytes, fallbackName);
      }
    } catch (_) {
      return null;
    }
  }

  Future<void> _submitQcUpdate(
    PurchaseQcItem item, {
    required XFile? newImage,
    _ProcessedPhoto? processedImage,
    required double fat,
    required double snf,
    required double degree,
    required double waterContent,
    required double clr,
  }) async {
    String qcImageName = item.qcImageName ?? '';
    // Whether this save actually carries a (new) QC image to persist — the
    // copy resized at pick-time, or the raw XFile if that resize hadn't
    // finished / failed.
    final hasNewImage = processedImage != null || newImage != null;

    try {
      // The QC image is uploaded HERE, on Save. The resize already happened
      // at pick-time; only if it failed is the photo processed now.
      _ProcessedPhoto? toUpload = processedImage;
      if (toUpload == null && newImage != null) {
        toUpload = await _processQcImage(item, newImage, _fetchLocationSafe());
      }
      if (toUpload != null) {
        final String? uploaded = await _api.uploadPurchaseQcImage(
          toUpload.bytes,
          toUpload.fileName,
        );
        if (uploaded == null || uploaded.isEmpty) {
          throw Exception('QC image upload failed. Please try again.');
        }
        qcImageName = uploaded;
      } else if (newImage != null) {
        throw Exception('Could not read the QC image. Please pick it again.');
      }

      // The QC image name is always persisted through its own dedicated
      // endpoint, never bundled into update_purchase_qc.
      if (hasNewImage) {
        await _api.callApi(
          requestTag: 'update_purchase_qc_image_name',
          vcon: {'purchase_id': item.purchaseId, 'qc_image_name': qcImageName},
          requireAuth: true,
        );
      }

      if (item.isMilk) {
        // Milk: quality-parameters update only — qc_image_name is left
        // unset here (empty) so update_purchase_qc never touches that
        // column; the image name is handled above/only by
        // update_purchase_qc_image_name.
        await _api.updatePurchaseQc(
          purchaseId: item.purchaseId,
          qcImageName: '',
          isMilk: item.isMilk,
          fat: fat,
          snf: snf,
          degree: degree,
          waterContent: waterContent,
          clr: clr,
        );
      }
      // Non-milk: no quality parameters to save — the image-name call
      // above (if there was a new image) is the only update needed.

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Quality check saved successfully.'),
            backgroundColor: _kSuccess,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: _kDanger,
          ),
        );
      }
      rethrow;
    } finally {
      if (mounted) await _fetchQcList(silent: true);
    }
  }

  void _openUpdateQcSheet(PurchaseQcItem item) {
    if (item.isApproved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This purchase has been approved and cannot be modified.',
          ),
          backgroundColor: _kWarning,
        ),
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _QcUpdateSheet(
            item: item,
            onProcessImage:
                (xfile, location) => _processQcImage(item, xfile, location),
            onSubmit:
                (newImage, processedImage, fat, snf, degree, wc, clr) =>
                    _submitQcUpdate(
                      item,
                      newImage: newImage,
                      processedImage: processedImage,
                      fat: fat,
                      snf: snf,
                      degree: degree,
                      waterContent: wc,
                      clr: clr,
                    ),
          ),
    );
  }

  void _openInfo(PurchaseQcItem item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _QcInfoSheet(item: item, onViewImage: _viewImage),
    );
  }

  void _viewImage(PurchaseQcItem item, String imageName, String label) {
    if (imageName.isEmpty) return;
    final gallery = item.allImageEntries;
    int initialIndex = gallery.indexWhere(
      (e) => e.key == label && e.value == imageName,
    );
    if (initialIndex < 0) {
      initialIndex = gallery.indexWhere((e) => e.value == imageName);
    }
    if (initialIndex < 0) initialIndex = 0;
    showDialog(
      context: context,
      barrierColor: Colors.black,
      builder:
          (_) => _QcImageViewerDialog(
            images: gallery,
            initialIndex: initialIndex,
            item: item,
            onProcessImageQc:
                (xfile, location) => _processQcImage(item, xfile, location),
            onSubmitQc:
                (newImage, processedImage, fat, snf, degree, wc, clr) =>
                    _submitQcUpdate(
                      item,
                      newImage: newImage,
                      processedImage: processedImage,
                      fat: fat,
                      snf: snf,
                      degree: degree,
                      waterContent: wc,
                      clr: clr,
                    ),
          ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          _QcFilterBar(
            selectedDate: _selectedDate,
            session: _session,
            categoryTabController: _categoryTabController,
            showCategoryTabs: _showCategoryTabs,
            searchCtrl: _searchCtrl,
            onPickDate: _pickDate,
            onPrevDate: () => _shiftDate(-1),
            onNextDate: () => _shiftDate(1),
            onSessionChange: (v) {
              if (v == _session) return;
              setState(() {
                _session = v;
                _currentPage = 1;
              });
              _fetchQcList();
            },
            onCategoryTap: (index) {
              final v = _categoryTabValues[index];
              if (v == _categoryFilter) return;
              setState(() {
                _categoryFilter = v;
                _currentPage = 1;
              });
              _fetchQcList();
            },
            onSearchChanged: _onSearchChanged,
          ),
          _buildStatusTabs(),
          if (_showMilkSummary) _buildMilkSummaryCards(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: _kWhite,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: _kInk, size: 24),
        onPressed: () {
          HapticFeedback.lightImpact();
          Navigator.pop(context);
        },
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF3B6FFF), Color(0xFF6366F1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.fact_check_rounded,
              size: 18,
              color: _kWhite,
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'Quality Check',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: _kInk,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
      actions: [
        if (_isRefresh)
          const Padding(
            padding: EdgeInsets.only(right: 8),
            child: Center(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: _kAccent,
                ),
              ),
            ),
          ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: _kBorder),
      ),
    );
  }

  // Total / Pending / Completed quick filter (same look as Payment Approver)
  Widget _buildStatusTabs() {
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Row(
        children:
            _kQcStatusTabs.map((tab) {
              final isLast = tab == _kQcStatusTabs.last;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: isLast ? 0 : 8),
                  child: _StatusFilterChip(
                    label: tab.label,
                    selected: tab.key == _statusTab,
                    color: tab.color,
                    count: tab.count(_summary),
                    onTap: () => _selectStatusTab(tab.key),
                  ),
                ),
              );
            }).toList(),
      ),
    );
  }

  // Milk summary cards are only meaningful on the Hyviun "Milk" tab.
  bool get _showMilkSummary => _showCategoryTabs && _categoryFilter == 'milk';

  // Total Suppliers / Regular Milk / Buffalo Milk / Total Qty
  Widget _buildMilkSummaryCards() {
    final m = _milkSummary;
    String q(double v) => v.toStringAsFixed(2);
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _MilkSummaryCard(
                icon: Icons.storefront_rounded,
                label: 'Suppliers',
                value: m.totalSuppliers.toString(),
                color: _kAccent,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MilkSummaryCard(
                icon: Icons.water_drop_rounded,
                label: 'Regular Milk',
                value: q(m.regularQty),
                unit: 'Ltr',
                color: _kInfo,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MilkSummaryCard(
                icon: Icons.water_drop_outlined,
                label: 'Buffalo Milk',
                value: q(m.buffaloQty),
                unit: 'Ltr',
                color: _kWarning,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MilkSummaryCard(
                icon: Icons.local_drink_rounded,
                label: 'Total Qty',
                value: q(m.overallQty),
                unit: 'Ltr',
                color: _kSuccess,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kAccent));
    }
    if (_error != null) {
      return _QcErrorState(message: _error!, onRetry: () => _fetchQcList());
    }
    if (_groups.isEmpty) {
      return const _QcEmptyState();
    }
    final hasMore = _pagination.hasNext;
    return RefreshIndicator(
      color: _kAccent,
      onRefresh: () => _fetchQcList(silent: true),
      child: ListView.separated(
        controller: _scrollCtrl,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
        itemCount: _groups.length + (hasMore ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          if (i >= _groups.length) {
            return _LoadMoreIndicator(loading: _loadingMore);
          }
          final group = _groups[i];
          final collapsed = _collapsed.contains(group.supplierId);
          return _SupplierGroupCard(
            group: group,
            collapsed: collapsed,
            onToggle: () {
              setState(() {
                if (collapsed) {
                  _collapsed.remove(group.supplierId);
                } else {
                  _collapsed.add(group.supplierId);
                }
              });
            },
            onViewImage: _viewImage,
            onInfo: _openInfo,
            onUpdateQc: _openUpdateQcSheet,
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MILK SUMMARY CARD
// ─────────────────────────────────────────────────────────────────────────────

class _MilkSummaryCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? unit;
  final Color color;

  const _MilkSummaryCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.unit,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Line 1: icon + value + unit
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 3),
                Text(
                  value,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                if (unit != null) ...[
                  const SizedBox(width: 2),
                  Text(
                    unit!,
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: _kInkLight,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 2),
          // Line 2: title
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: _kInkLight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PAGINATION FOOTER (auto-loads next page while scrolling)
// ─────────────────────────────────────────────────────────────────────────────

class _LoadMoreIndicator extends StatelessWidget {
  final bool loading;
  const _LoadMoreIndicator({required this.loading});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child:
              loading
                  ? const CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _kAccent,
                  )
                  : null,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STATUS FILTER CHIP (Total / Pending / Completed)
// ─────────────────────────────────────────────────────────────────────────────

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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: selected ? color : _kInkLight.withOpacity(0.35),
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
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FILTER BAR
// ─────────────────────────────────────────────────────────────────────────────

class _QcCategoryTabBar extends StatelessWidget {
  final TabController controller;
  final ValueChanged<int> onTap;
  const _QcCategoryTabBar({required this.controller, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _kBorder)),
      ),
      child: TabBar(
        controller: controller,
        onTap: onTap,
        labelColor: _kAccent,
        unselectedLabelColor: _kInkLight,
        indicatorColor: _kAccent,
        indicatorWeight: 2.5,
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        tabs: const [
          Tab(text: 'Milk', height: 34),
          Tab(text: 'Non Milk', height: 34),
        ],
      ),
    );
  }
}

class _QcFilterBar extends StatelessWidget {
  final DateTime selectedDate;
  final String session;
  final TabController categoryTabController;
  final bool showCategoryTabs;
  final TextEditingController searchCtrl;
  final VoidCallback onPickDate;
  final VoidCallback onPrevDate;
  final VoidCallback onNextDate;
  final ValueChanged<String> onSessionChange;
  final ValueChanged<int> onCategoryTap;
  final ValueChanged<String> onSearchChanged;

  const _QcFilterBar({
    required this.selectedDate,
    required this.session,
    required this.categoryTabController,
    required this.showCategoryTabs,
    required this.searchCtrl,
    required this.onPickDate,
    required this.onPrevDate,
    required this.onNextDate,
    required this.onSessionChange,
    required this.onCategoryTap,
    required this.onSearchChanged,
  });

  String get _dateLabel {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(selectedDate.day)}-${two(selectedDate.month)}-${selectedDate.year}';
  }

  bool get _isToday {
    final now = DateTime.now();
    return selectedDate.year == now.year &&
        selectedDate.month == now.month &&
        selectedDate.day == now.day;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showCategoryTabs) ...[
            _QcCategoryTabBar(
              controller: categoryTabController,
              onTap: onCategoryTap,
            ),
            const SizedBox(height: 6),
          ],
          SizedBox(
            height: 38,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: _kBorder),
                      borderRadius: BorderRadius.circular(10),
                      color: _kBg,
                    ),
                    child: Row(
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onPrevDate,
                          child: const SizedBox(
                            width: 34,
                            child: Icon(
                              Icons.chevron_left_rounded,
                              size: 20,
                              color: _kAccent,
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onPickDate,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.calendar_today_rounded,
                                  size: 14,
                                  color: _kAccent,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _dateLabel,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _kInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _isToday ? null : onNextDate,
                          child: SizedBox(
                            width: 34,
                            child: Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: _isToday ? _kInkLight : _kAccent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    border: Border.all(color: _kBorder),
                    borderRadius: BorderRadius.circular(10),
                    color: _kBg,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children:
                        ['AM', 'PM']
                            .map(
                              (s) => GestureDetector(
                                onTap: () => onSessionChange(s),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  alignment: Alignment.center,
                                  width: 40,
                                  decoration: BoxDecoration(
                                    color:
                                        session == s
                                            ? _kAccent
                                            : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    s,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color:
                                          session == s ? _kWhite : _kInkLight,
                                    ),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: searchCtrl,
                  onChanged: onSearchChanged,
                  style: const TextStyle(fontSize: 13, color: _kInk),
                  decoration: InputDecoration(
                    hintText: 'Search by supplier or product…',
                    hintStyle: const TextStyle(fontSize: 13, color: _kInkLight),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: _kInkLight,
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
                                      color: _kInkLight,
                                    ),
                                  )
                                  : const SizedBox.shrink(),
                    ),
                    filled: true,
                    fillColor: _kBg,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 9),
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
                      borderSide: const BorderSide(color: _kAccent, width: 1.5),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SUPPLIER GROUP CARD
// ─────────────────────────────────────────────────────────────────────────────

class _SupplierGroupCard extends StatelessWidget {
  final PurchaseQcSupplierGroup group;
  final bool collapsed;
  final VoidCallback onToggle;
  final void Function(PurchaseQcItem item, String imageName, String label)
  onViewImage;
  final void Function(PurchaseQcItem item) onInfo;
  final void Function(PurchaseQcItem item) onUpdateQc;

  const _SupplierGroupCard({
    required this.group,
    required this.collapsed,
    required this.onToggle,
    required this.onViewImage,
    required this.onInfo,
    required this.onUpdateQc,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _kAccentSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.local_shipping_rounded,
                      size: 19,
                      color: _kAccent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                group.supplierName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _kInk,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _idTail(_shortSupplierId(group.supplierId)),
                              textAlign: TextAlign.right,
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: _kInkLight,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _MiniBadge(
                              label: '${group.itemCount} items',
                              color: _kInfo,
                            ),
                            if (group.pendingCount > 0)
                              _MiniBadge(
                                label: '${group.pendingCount} pending',
                                color: _kDanger,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    collapsed
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_up_rounded,
                    color: _kInkLight,
                  ),
                ],
              ),
            ),
          ),
          if (!collapsed) ...[
            const Divider(height: 1, color: _kBorder),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                children: [
                  for (int i = 0; i < group.items.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _QcItemCard(
                      item: group.items[i],
                      onViewImage: onViewImage,
                      onInfo: onInfo,
                      onUpdateQc: onUpdateQc,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  final String label;
  final Color color;
  const _MiniBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ITEM CARD
// ─────────────────────────────────────────────────────────────────────────────

class _QcItemCard extends StatelessWidget {
  final PurchaseQcItem item;
  final void Function(PurchaseQcItem item, String imageName, String label)
  onViewImage;
  final void Function(PurchaseQcItem item) onInfo;
  final void Function(PurchaseQcItem item) onUpdateQc;

  const _QcItemCard({
    required this.item,
    required this.onViewImage,
    required this.onInfo,
    required this.onUpdateQc,
  });

  @override
  Widget build(BuildContext context) {
    final isPending = !item.hasQc;

    return GestureDetector(
      onTap: item.isApproved ? null : () => onUpdateQc(item),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _kBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isPending ? _kDanger.withOpacity(0.35) : _kBorder,
            width: isPending ? 1.2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: RichText(
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: item.productName,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: _kInk,
                          ),
                        ),
                        TextSpan(
                          text: ' . ${item.productCategoryName}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: _kInkLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _StatusIcon(
                      tooltip: item.hasQc ? 'QC Done' : 'No QC',
                      baseIcon: Icons.science_rounded,
                      good: item.hasQc,
                    ),
                    const SizedBox(width: 8),
                    _StatusIcon(
                      tooltip: item.isApproved ? 'Approved' : 'Pending',
                      baseIcon: Icons.verified_user_rounded,
                      good: item.isApproved,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Quantity / rate details
            if (item.isMilk)
              Row(
                children: [
                  Expanded(
                    child: _InfoCell(label: 'Can', value: item.milkCanName),
                  ),
                  Expanded(
                    child: _InfoCell(
                      label: 'Gross Wt',
                      value: item.milkGrossWeight.toStringAsFixed(2),
                    ),
                  ),
                  Expanded(
                    child: _InfoCell(
                      label: 'Milk Qty',
                      value:
                          '${item.milkQty.toStringAsFixed(2)} ${item.unitName}',
                    ),
                  ),
                  Expanded(
                    child: _InfoCell(
                      label: 'Sample Box',
                      value:
                          item.sampleBoxNumber.isEmpty
                              ? '—'
                              : item.sampleBoxNumber,
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(
                    child: _InfoCell(
                      label: 'Qty',
                      value:
                          '${item.itemQty.toStringAsFixed(2)} ${item.unitName}',
                    ),
                  ),
                  Expanded(
                    child: _InfoCell(
                      label: 'Rate',
                      value: _formatAmount(item.itemRate),
                    ),
                  ),
                  Expanded(
                    child: _InfoCell(
                      label: 'Amount',
                      value: _formatAmount(item.itemPurchasePrice),
                    ),
                  ),
                ],
              ),

            // QC readings
            if (item.isMilk && item.hasQc) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _InfoCell(
                      label: 'Degree',
                      value: item.degree.toStringAsFixed(1),
                    ),
                  ),
                  Expanded(
                    child: _InfoCell(
                      label: 'Fat',
                      value: item.fat.toStringAsFixed(1),
                    ),
                  ),
                  Expanded(
                    child: _InfoCell(
                      label: 'SNF',
                      value: item.snf.toStringAsFixed(1),
                    ),
                  ),
                  Expanded(
                    child: _InfoCell(
                      label: 'Water %',
                      value: item.waterContent.toStringAsFixed(1),
                    ),
                  ),
                  Expanded(
                    child: _InfoCell(
                      label: 'CLR',
                      value: item.clr.toStringAsFixed(1),
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 10),

            // Images
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _ImageThumb(
                    label: 'Purchase Image',
                    imageName: item.imageOneName,
                    onTap:
                        () => onViewImage(
                          item,
                          item.imageOneName,
                          'Purchase Image',
                        ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child:
                      (item.qcImageName != null && item.qcImageName!.isNotEmpty)
                          ? Stack(
                            children: [
                              _ImageThumb(
                                label: 'QC Image',
                                imageName: item.qcImageName!,
                                onTap:
                                    () => onViewImage(
                                      item,
                                      item.qcImageName!,
                                      'QC Image',
                                    ),
                              ),
                              if (!item.isApproved)
                                Positioned(
                                  right: 6,
                                  top: 6,
                                  child: GestureDetector(
                                    onTap: () => onUpdateQc(item),
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: _kAccent,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: _kWhite,
                                          width: 1.2,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.edit_rounded,
                                        size: 11,
                                        color: _kWhite,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          )
                          : _QcAddInlineBox(
                            onTap:
                                item.isApproved ? null : () => onUpdateQc(item),
                          ),
                ),
              ],
            ),

            const SizedBox(height: 10),
            const Divider(height: 1, color: _kBorder),
            const SizedBox(height: 8),

            // Footer
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.access_time_rounded,
                      size: 12,
                      color: _kInkLight,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Created: ${_fmtDDMMYYYY(item.createdAt)}',
                      style: const TextStyle(fontSize: 10.5, color: _kInkLight),
                    ),
                  ],
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onInfo(item),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 13,
                        color: _kInkLight,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Info',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _kInkLight,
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
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// QC "add" inline box
// ─────────────────────────────────────────────────────────────────────────────

class _QcAddInlineBox extends StatelessWidget {
  final VoidCallback? onTap;
  const _QcAddInlineBox({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'QC Image',
            style: TextStyle(
              fontSize: 10,
              color: _kInkLight,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            height: 112,
            width: double.infinity,
            decoration: BoxDecoration(
              color: _kBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _kAccent.withOpacity(0.4),
                style: BorderStyle.solid,
                width: 1.5,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _kAccent.withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.add_photo_alternate_rounded,
                    size: 26,
                    color: _kAccent,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Add QC Data',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _kAccent,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w400,
                    color: _kInkLight,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  final String tooltip;
  final IconData baseIcon;
  final bool good;
  const _StatusIcon({
    required this.tooltip,
    required this.baseIcon,
    required this.good,
  });

  @override
  Widget build(BuildContext context) {
    final badgeColor = good ? _kSuccess : _kDanger;
    return Tooltip(
      message: tooltip,
      child: Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: badgeColor.withOpacity(0.10),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: badgeColor.withOpacity(0.3)),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Icon(baseIcon, size: 13, color: badgeColor),
            Positioned(
              right: -5,
              bottom: -5,
              child: Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  color: badgeColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: _kWhite, width: 1.2),
                ),
                child: Icon(
                  good ? Icons.check_rounded : Icons.close_rounded,
                  size: 8,
                  color: _kWhite,
                ),
              ),
            ),
          ],
        ),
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
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 10,
            color: _kInkLight,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          textAlign: TextAlign.center,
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

// ─────────────────────────────────────────────────────────────────────────────
// IMAGE THUMBNAIL + FULL-SCREEN VIEWER
// ─────────────────────────────────────────────────────────────────────────────

class _ImageThumb extends StatelessWidget {
  final String label;
  final String imageName;
  final VoidCallback onTap;
  final double height;

  const _ImageThumb({
    required this.label,
    required this.imageName,
    required this.onTap,
    this.height = 112,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: imageName.isEmpty ? null : onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              color: _kInkLight,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: _kBorder),
                borderRadius: BorderRadius.circular(10),
              ),
              child: _QcImage(
                imageName: imageName,
                width: double.infinity,
                height: height,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ImageColumn extends StatelessWidget {
  final PurchaseQcItem item;
  final String title;
  final List<MapEntry<String, String>> entries;
  final void Function(PurchaseQcItem item, String imageName, String label)
  onViewImage;

  const _ImageColumn({
    required this.item,
    required this.title,
    required this.entries,
    required this.onViewImage,
  });

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            height: 150,
            width: double.infinity,
            decoration: BoxDecoration(
              color: _kBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _kBorder),
            ),
            child: const Center(
              child: Icon(
                Icons.image_not_supported_outlined,
                size: 22,
                color: _kInkLight,
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: _kInk,
          ),
        ),
        const SizedBox(height: 8),
        for (int i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _ImageThumb(
            label: entries.length > 1 ? entries[i].key : '',
            imageName: entries[i].value,
            height: 150,
            onTap: () => onViewImage(item, entries[i].value, entries[i].key),
          ),
        ],
      ],
    );
  }
}

class _QcImage extends StatefulWidget {
  final String imageName;
  final double width;
  final double height;
  final BoxFit fit;

  const _QcImage({
    required this.imageName,
    required this.width,
    required this.height,
    required this.fit,
  });

  @override
  State<_QcImage> createState() => _QcImageState();
}

class _QcImageState extends State<_QcImage> {
  bool _failed = false;
  String? _url;

  @override
  void initState() {
    super.initState();
    if (widget.imageName.isNotEmpty) {
      final cacheBust = DateTime.now().millisecondsSinceEpoch ~/ 60000;
      _url =
          '${ApiService.purchaseImageProxyUrl(widget.imageName)}&v=$cacheBust';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_url == null || _failed) return _placeholder();

    return Image.network(
      _url!,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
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
            child: CircularProgressIndicator(strokeWidth: 1.5, color: _kAccent),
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
      size: 20,
      color: _kInkLight,
    ),
  );
}

/// A QC photo that has already been through the image proxy (resized, badge
/// stamped) and is waiting in memory for Save to send it to the QC image
/// upload API.
class _ProcessedPhoto {
  final Uint8List bytes;
  final String fileName;
  const _ProcessedPhoto(this.bytes, this.fileName);
}

Uint8List _asUint8List(List<int> b) =>
    b is Uint8List ? b : Uint8List.fromList(b);

// Last successful GPS fix — fallback when a fresh fix is slow or fails.
String _qcLastLocation = 'N/A';

// GPS fix with a time limit. Never throws: on timeout or failure it falls back
// to the last known location (or 'N/A') so a flaky GPS can't hold up or fail
// a photo.
Future<String> _fetchLocationSafe() async {
  try {
    final loc = await ImageProcessor.getCurrentLocation().timeout(
      const Duration(seconds: 6),
      onTimeout: () => _qcLastLocation,
    );
    _qcLastLocation = loc;
    return loc;
  } catch (_) {
    return _qcLastLocation;
  }
}

class _QcImageViewerDialog extends StatefulWidget {
  final List<MapEntry<String, String>> images;
  final int initialIndex;
  // When provided (and QC hasn't been done yet for this item), the viewer
  // surfaces an "Update Quality Check" action so the user can review the
  // purchase/bill photos and immediately log QC data in the same flow,
  // instead of closing this preview and hunting for the update option
  // elsewhere.
  final PurchaseQcItem? item;
  // Resizes a freshly-picked photo through the image proxy (no upload).
  final Future<_ProcessedPhoto?> Function(
    XFile picked,
    Future<String> location,
  )?
  onProcessImageQc;
  final Future<void> Function(
    XFile? newImage,
    _ProcessedPhoto? processedImage,
    double fat,
    double snf,
    double degree,
    double waterContent,
    double clr,
  )?
  onSubmitQc;

  const _QcImageViewerDialog({
    required this.images,
    required this.initialIndex,
    this.item,
    this.onProcessImageQc,
    this.onSubmitQc,
  });

  @override
  State<_QcImageViewerDialog> createState() => _QcImageViewerDialogState();
}

class _QcImageViewerDialogState extends State<_QcImageViewerDialog> {
  late final PageController _pageCtrl;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index =
        widget.images.isEmpty
            ? 0
            : widget.initialIndex.clamp(0, widget.images.length - 1);
    _pageCtrl = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _goTo(int i) {
    if (i < 0 || i >= widget.images.length) return;
    _pageCtrl.animateToPage(
      i,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  bool get _showQcAction {
    final item = widget.item;
    if (item == null ||
        widget.onSubmitQc == null ||
        widget.onProcessImageQc == null ||
        item.hasQc ||
        item.isApproved)
      return false;
    // Only surface the action on the last image of the gallery — the idea
    // is the user reviews all the photos first, and the update option
    // appears once they've reached the end, not on every single image.
    if (widget.images.isEmpty) return true;
    return _index == widget.images.length - 1;
  }

  Future<void> _openQcFormOverlay() async {
    final item = widget.item;
    if (item == null ||
        widget.onSubmitQc == null ||
        widget.onProcessImageQc == null)
      return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _QcUpdateSheet(
            item: item,
            onProcessImage: widget.onProcessImageQc!,
            onSubmit: widget.onSubmitQc!,
          ),
    );
    // QC was saved successfully — the underlying list has already been
    // refreshed, so close this preview too rather than leaving it open
    // showing the now-stale "pending QC" state.
    if (saved == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final images = widget.images;
    final hasImages = images.isNotEmpty;
    final current = hasImages ? images[_index] : const MapEntry('', '');

    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SizedBox(
        width: double.infinity,
        height: double.infinity,
        child: Stack(
          children: [
            if (!hasImages)
              const Center(
                child: Icon(
                  Icons.image_not_supported_outlined,
                  size: 40,
                  color: _kInkLight,
                ),
              )
            else
              PageView.builder(
                controller: _pageCtrl,
                itemCount: images.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder:
                    (_, i) => Padding(
                      padding: const EdgeInsets.all(8),
                      child: InteractiveViewer(
                        child: _QcImage(
                          imageName: images[i].value,
                          width: double.infinity,
                          height: double.infinity,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
              ),
            // Header row: pill on the left, download + close on the right.
            // Prev/next navigation now lives as centered left/right arrows
            // over the image itself (see below) instead of crowding this
            // row, so it reads as a standard gallery nav rather than
            // corner-tucked controls.
            Positioned(
              top: 15,
              left: 8,
              right: 8,
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        !hasImages
                            ? ''
                            : (images.length > 1
                                ? '${current.key}  •  ${_index + 1}/${images.length}'
                                : current.key),
                        style: const TextStyle(
                          color: _kWhite,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (hasImages)
                    GestureDetector(
                      onTap:
                          () => _downloadImageUrl(
                            ApiService.purchaseImageProxyUrl(current.value),
                          ),
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(
                          Icons.download_rounded,
                          color: _kWhite,
                          size: 18,
                        ),
                      ),
                    ),
                  const SizedBox(width: 5),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: _kWhite,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Prev ("back") arrow — vertically centered on the left edge.
            if (images.length > 1 && _index > 0)
              Positioned(
                left: 8,
                top: 0,
                bottom: 0,
                child: Center(
                  child: GestureDetector(
                    onTap: () => _goTo(_index - 1),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.chevron_left_rounded,
                        color: _kWhite,
                        size: 26,
                      ),
                    ),
                  ),
                ),
              ),
            // Next arrow — vertically centered on the right edge.
            if (images.length > 1 && _index < images.length - 1)
              Positioned(
                right: 8,
                top: 0,
                bottom: 0,
                child: Center(
                  child: GestureDetector(
                    onTap: () => _goTo(_index + 1),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.chevron_right_rounded,
                        color: _kWhite,
                        size: 26,
                      ),
                    ),
                  ),
                ),
              ),
            // QC not done yet for this item — surface the update action
            // right here so the user can review the photos and log QC
            // data in one continuous flow, without leaving this preview.
            if (_showQcAction)
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _openQcFormOverlay,
                      icon: const Icon(Icons.science_rounded, size: 18),
                      label: const Text(
                        'Update Quality Check',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kAccent,
                        foregroundColor: _kWhite,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        elevation: 3,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// INFO SHEET — with Staff/QC/Approval details
// ─────────────────────────────────────────────────────────────────────────────

class _QcInfoSheet extends StatelessWidget {
  final PurchaseQcItem item;
  final void Function(PurchaseQcItem item, String imageName, String label)
  onViewImage;

  const _QcInfoSheet({required this.item, required this.onViewImage});

  @override
  Widget build(BuildContext context) {
    final purchaseImages = <MapEntry<String, String>>[
      if (item.imageOneName.isNotEmpty)
        MapEntry('Purchase Image 1', item.imageOneName),
      if (item.imageTwoName.isNotEmpty)
        MapEntry('Purchase Image 2', item.imageTwoName),
      if (item.imageThreeName.isNotEmpty)
        MapEntry('Purchase Image 3', item.imageThreeName),
    ];
    final billImages = <MapEntry<String, String>>[
      if (item.billImageOne.isNotEmpty)
        MapEntry('Bill Image 1', item.billImageOne),
      if (item.billImageTwo.isNotEmpty)
        MapEntry('Bill Image 2', item.billImageTwo),
      if (item.billImageThree.isNotEmpty)
        MapEntry('Bill Image 3', item.billImageThree),
    ];
    final billOrQcImages =
        billImages.isNotEmpty
            ? billImages
            : <MapEntry<String, String>>[
              if (item.qcImageName != null && item.qcImageName!.isNotEmpty)
                MapEntry('QC Image', item.qcImageName!),
            ];

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: _kWhite,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _kBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.productName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: _kInk,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: _kInkLight),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: _kBorder),
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Supplier
                      _InfoRow(
                        label: 'Supplier',
                        value:
                            '${item.supplierName} • ${_shortSupplierId(item.supplierId)}',
                      ),
                      const SizedBox(height: 10),

                      // Purchase ID
                      _InfoRow(label: 'Purchase ID', value: item.purchaseId),
                      const SizedBox(height: 10),

                      // Main fields grid
                      _InfoGrid(
                        entries: [
                          MapEntry('Category', item.productCategoryName),
                          MapEntry(
                            'Date / Session',
                            '${item.purchaseDate} • ${item.purchaseNoon}',
                          ),
                          MapEntry(
                            'Approval',
                            item.isApproved ? 'Approved' : 'Pending',
                          ),
                          MapEntry(
                            'QC Status',
                            item.hasQc ? 'QC Done' : 'No QC',
                          ),
                          if (item.isMilk) ...[
                            MapEntry('Milk Can', item.milkCanName),
                            MapEntry(
                              'Gross Weight',
                              item.milkGrossWeight.toStringAsFixed(2),
                            ),
                            MapEntry(
                              'Milk Qty',
                              '${item.milkQty.toStringAsFixed(2)} ${item.unitName}',
                            ),
                            MapEntry(
                              'Sample Box',
                              item.sampleBoxNumber.isEmpty
                                  ? '—'
                                  : item.sampleBoxNumber,
                            ),
                            if (item.hasQc) ...[
                              MapEntry(
                                'Degree',
                                item.degree.toStringAsFixed(1),
                              ),
                              MapEntry('Fat', item.fat.toStringAsFixed(1)),
                              MapEntry('SNF', item.snf.toStringAsFixed(1)),
                              MapEntry(
                                'Water %',
                                item.waterContent.toStringAsFixed(1),
                              ),
                              MapEntry('CLR', item.clr.toStringAsFixed(1)),
                            ],
                          ] else ...[
                            MapEntry(
                              'Qty',
                              '${item.itemQty.toStringAsFixed(2)} ${item.unitName}',
                            ),
                            MapEntry('Rate', _formatAmount(item.itemRate)),
                            MapEntry(
                              'Amount',
                              _formatAmount(item.itemPurchasePrice),
                            ),
                          ],
                          MapEntry('Created', _formatDateTime(item.createdAt)),
                        ],
                      ),

                      const SizedBox(height: 16),
                      const Divider(height: 1, color: _kBorder),
                      const SizedBox(height: 16),

                      // ── Last Purchase Details ──
                      Row(
                        children: const [
                          Icon(
                            Icons.history_rounded,
                            size: 16,
                            color: _kAccent,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Last Purchase',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: _kInk,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (item.lastPurchase == null)
                        const Text(
                          'No previous purchase found',
                          style: TextStyle(fontSize: 12, color: _kInkLight),
                        )
                      else
                        _LastPurchaseCard(info: item.lastPurchase!),

                      const SizedBox(height: 16),
                      const Divider(height: 1, color: _kBorder),
                      const SizedBox(height: 16),

                      // ── Staff / QC / Approval Details ──
                      const Text(
                        'Audit Trail',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: _kInk,
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Added By (Staff who created the purchase)
                      _AuditTrailRow(
                        icon: Icons.person_add_rounded,
                        iconColor: _kInfo,
                        label: 'Added By',
                        name: item.staffName.isNotEmpty ? item.staffName : '—',
                        id:
                            item.staffId.isNotEmpty
                                ? _idTail(item.staffId)
                                : '',
                        timestamp:
                            item.createdAt.isNotEmpty
                                ? _formatDateTime(item.createdAt)
                                : '—',
                      ),

                      // QC Updated By
                      if (item.qcUpdatedName.isNotEmpty ||
                          item.qcUpdatedId.isNotEmpty)
                        _AuditTrailRow(
                          icon: Icons.science_rounded,
                          iconColor: _kInfo,
                          label: 'QC Checked By',
                          name:
                              item.qcUpdatedName.isNotEmpty
                                  ? item.qcUpdatedName
                                  : '—',
                          id:
                              item.qcUpdatedId.isNotEmpty
                                  ? _idTail(item.qcUpdatedId)
                                  : '',
                          timestamp:
                              item.qcUpdatedAt.isNotEmpty
                                  ? _formatDateTime(item.qcUpdatedAt)
                                  : '—',
                        ),

                      // Approved By
                      if (item.approvalName.isNotEmpty ||
                          item.approvalId.isNotEmpty)
                        _AuditTrailRow(
                          icon: Icons.verified_user_rounded,
                          iconColor: _kSuccess,
                          label: 'Approved By',
                          name:
                              item.approvalName.isNotEmpty
                                  ? item.approvalName
                                  : '—',
                          id:
                              item.approvalId.isNotEmpty
                                  ? _idTail(item.approvalId)
                                  : '',
                          timestamp:
                              item.approvalAt.isNotEmpty
                                  ? _formatDateTime(item.approvalAt)
                                  : '—',
                        ),

                      const SizedBox(height: 16),
                      const Divider(height: 1, color: _kBorder),
                      const SizedBox(height: 16),

                      // ── Images ──
                      if (purchaseImages.isNotEmpty ||
                          billOrQcImages.isNotEmpty) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _ImageColumn(
                                item: item,
                                title: 'Purchase Image',
                                entries: purchaseImages,
                                onViewImage: onViewImage,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _ImageColumn(
                                item: item,
                                title:
                                    billImages.isNotEmpty
                                        ? 'Bill Image'
                                        : 'QC Image',
                                entries: billOrQcImages,
                                onViewImage: onViewImage,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─── Last Purchase card (Info sheet) ─────────────────────────────────────────

class _LastPurchaseCard extends StatelessWidget {
  final LastPurchaseInfo info;
  const _LastPurchaseCard({required this.info});

  Widget _cell(String label, String value, {Color? color, bool big = false}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10.5, color: _kInkLight),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: big ? 15 : 13,
              fontWeight: FontWeight.w800,
              color: color ?? _kInk,
            ),
          ),
        ],
      ),
    );
  }

  Widget get _divider => Container(
    width: 1,
    height: 30,
    margin: const EdgeInsets.symmetric(horizontal: 12),
    color: _kBorder,
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kAccentSoft.withOpacity(0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kAccent.withOpacity(0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: _kWhite,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.storefront_rounded,
                  size: 16,
                  color: _kAccent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Supplier',
                      style: TextStyle(fontSize: 10.5, color: _kInkLight),
                    ),
                    Text(
                      info.supplierName.isNotEmpty ? info.supplierName : '—',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _kWhite,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                _cell('Date', _fmtDDMMYYYY(info.date)),
                _divider,
                _cell('Time', info.displayTime),
                _divider,
                _cell(
                  'Rate',
                  info.rate > 0 ? '₹${_formatAmount(info.rate)}' : '—',
                  color: _kAccent,
                  big: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Audit Trail Row for Info Sheet ──────────────────────────────────────────

class _AuditTrailRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String name;
  final String id;
  final String timestamp;

  const _AuditTrailRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.name,
    required this.id,
    required this.timestamp,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.10),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: _kInkLight,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _kInk,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (id.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      Text(
                        id,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: _kInkLight,
                        ),
                      ),
                    ],
                  ],
                ),
                if (timestamp != '—') ...[
                  const SizedBox(height: 2),
                  Text(
                    timestamp,
                    style: const TextStyle(fontSize: 10, color: _kInkLight),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: _kInkLight),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _kInk,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoGrid extends StatelessWidget {
  final List<MapEntry<String, String>> entries;
  const _InfoGrid({required this.entries});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (int i = 0; i < entries.length; i += 2) {
      final first = entries[i];
      final second = i + 1 < entries.length ? entries[i + 1] : null;
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _InfoField(label: first.key, value: first.value)),
              const SizedBox(width: 16),
              Expanded(
                child:
                    second != null
                        ? _InfoField(label: second.key, value: second.value)
                        : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }
}

class _InfoField extends StatelessWidget {
  final String label;
  final String value;
  const _InfoField({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: _kInkLight)),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _kInk,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// UPDATE QC SHEET
// ─────────────────────────────────────────────────────────────────────────────

class _QcUpdateSheet extends StatefulWidget {
  final PurchaseQcItem item;

  // Sends a freshly-picked photo through the image proxy for resizing right
  // away — called the moment an image is chosen. The upload itself happens on
  // Save, not here.
  final Future<_ProcessedPhoto?> Function(XFile picked, Future<String> location)
  onProcessImage;

  final Future<void> Function(
    XFile? newImage,
    _ProcessedPhoto? processedImage,
    double fat,
    double snf,
    double degree,
    double waterContent,
    double clr,
  )
  onSubmit;

  const _QcUpdateSheet({
    required this.item,
    required this.onProcessImage,
    required this.onSubmit,
  });

  @override
  State<_QcUpdateSheet> createState() => _QcUpdateSheetState();
}

class _QcUpdateSheetState extends State<_QcUpdateSheet> {
  final _picker = ImagePicker();
  final _fatCtrl = TextEditingController();
  final _snfCtrl = TextEditingController();
  final _degreeCtrl = TextEditingController();
  final _wcCtrl = TextEditingController();
  final _clrCtrl = TextEditingController();

  XFile? _newImage;
  // The picked photo after the image-proxy resize, held in memory until Save
  // uploads it — populated right after picking (see _pickImage).
  _ProcessedPhoto? _processedImage;
  bool _processingImage = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    if (item.isMilk) {
      _fatCtrl.text = item.fat > 0 ? item.fat.toString() : '';
      _snfCtrl.text = item.snf > 0 ? item.snf.toString() : '';
      _degreeCtrl.text = item.degree > 0 ? item.degree.toString() : '';
      _wcCtrl.text = item.waterContent > 0 ? item.waterContent.toString() : '';
      _clrCtrl.text = item.clr > 0 ? item.clr.toString() : '';
    }
  }

  @override
  void dispose() {
    _fatCtrl.dispose();
    _snfCtrl.dispose();
    _degreeCtrl.dispose();
    _wcCtrl.dispose();
    _clrCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: _kWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (ctx) => SafeArea(
            child: Wrap(
              children: [
                ListTile(
                  leading: const Icon(Icons.camera_alt, color: _kAccent),
                  title: const Text('Take Photo'),
                  onTap: () => Navigator.pop(ctx, ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library, color: _kAccent),
                  title: const Text('Choose from Gallery'),
                  onTap: () => Navigator.pop(ctx, ImageSource.gallery),
                ),
              ],
            ),
          ),
    );
    if (source == null) return;
    // Start the GPS fix now, while the camera / gallery is open, so it's ready
    // by the time the photo comes back.
    final locationFuture = _fetchLocationSafe();

    // The image processor downsizes to 1080px anyway.
    final picked = await _picker.pickImage(
      source: source,
      imageQuality: 80,
      maxWidth: 1080,
    );
    if (picked == null) return;

    setState(() {
      _newImage = picked;
      _processedImage = null;
      _processingImage = true; // spinner = "resizing"
    });

    // Send the photo to the image proxy for resizing right away. Nothing is
    // uploaded here — Save uploads the resized copy.
    final processed = await widget.onProcessImage(picked, locationFuture);

    // Ignore the result if the sheet closed, or the photo was removed /
    // replaced while this was running.
    if (!mounted || !identical(_newImage, picked)) return;
    setState(() {
      _processingImage = false;
      _processedImage = processed;
    });
  }

  void _previewNewImage() {
    if (_newImage == null) return;
    showDialog(
      context: context,
      builder:
          (_) => Dialog(
            backgroundColor: Colors.black,
            insetPadding: const EdgeInsets.all(12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: InteractiveViewer(
                    child: FutureBuilder<Uint8List>(
                      future: _newImage!.readAsBytes(),
                      builder: (_, snap) {
                        if (!snap.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(
                              strokeWidth: 1.5,
                              color: _kAccent,
                            ),
                          );
                        }
                        return Image.memory(snap.data!, fit: BoxFit.contain);
                      },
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
          ),
    );
  }

  bool get _hasExistingQcData {
    final item = widget.item;
    return item.fat > 0 ||
        item.snf > 0 ||
        item.degree > 0 ||
        item.waterContent > 0 ||
        item.clr > 0 ||
        (item.qcImageName != null && item.qcImageName!.isNotEmpty);
  }

  Future<void> _save() async {
    final item = widget.item;

    if (!_hasExistingQcData && _newImage == null) {
      setState(() => _error = 'Please upload a quality check image.');
      return;
    }

    double fat = 0, snf = 0, degree = 0, wc = 0, clr = 0;
    if (item.isMilk) {
      fat = double.tryParse(_fatCtrl.text) ?? -1;
      snf = double.tryParse(_snfCtrl.text) ?? -1;
      degree = double.tryParse(_degreeCtrl.text) ?? -1;
      wc = double.tryParse(_wcCtrl.text) ?? -1;
      clr = double.tryParse(_clrCtrl.text) ?? -1;

      if (fat <= 0 || fat >= 12) {
        setState(() => _error = 'FAT must be between 0 and 12');
        return;
      }
      if (snf <= 0 || snf >= 12) {
        setState(() => _error = 'SNF must be between 0 and 12');
        return;
      }
      if (degree <= 9 || degree >= 41) {
        setState(() => _error = 'Degree must be between 9 and 41');
        return;
      }
      if (wc <= -1 || wc >= 101) {
        setState(() => _error = 'Water Content must be between 0 and 100');
        return;
      }
      if (clr <= 19 || clr >= 36) {
        setState(() => _error = 'CLR must be between 19 and 36');
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSubmit(
        _newImage,
        _processedImage,
        fat,
        snf,
        degree,
        wc,
        clr,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: _kBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                item.hasQc ? 'Edit Quality Data' : 'Add Quality Data',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _kInk,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.productName,
                style: const TextStyle(fontSize: 12.5, color: _kInkLight),
              ),
              const SizedBox(height: 16),

              // QC image picker
              Stack(
                children: [
                  GestureDetector(
                    onTap: _newImage != null ? _previewNewImage : _pickImage,
                    child: Container(
                      height: 140,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: _kBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _kBorder),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child:
                          _newImage != null
                              ? FutureBuilder<Uint8List>(
                                future: _newImage!.readAsBytes(),
                                builder: (_, snap) {
                                  if (!snap.hasData) {
                                    return const Center(
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.5,
                                        color: _kAccent,
                                      ),
                                    );
                                  }
                                  return Image.memory(
                                    snap.data!,
                                    fit: BoxFit.cover,
                                  );
                                },
                              )
                              : (item.qcImageName != null &&
                                  item.qcImageName!.isNotEmpty)
                              ? _QcImage(
                                imageName: item.qcImageName!,
                                width: double.infinity,
                                height: 140,
                                fit: BoxFit.cover,
                              )
                              : const Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.add_a_photo_outlined,
                                      size: 26,
                                      color: _kInkLight,
                                    ),
                                    SizedBox(height: 6),
                                    Text(
                                      'Tap to add QC image',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: _kInkLight,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                    ),
                  ),
                  if (_newImage != null)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: GestureDetector(
                        onTap:
                            () => setState(() {
                              _newImage = null;
                              _processedImage = null;
                              _processingImage = false;
                            }),
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.55),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 15,
                            color: _kWhite,
                          ),
                        ),
                      ),
                    ),
                  if (_newImage != null)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.55),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'Tap to preview',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: _kWhite,
                          ),
                        ),
                      ),
                    ),
                  if (_processingImage)
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.black38,
                          borderRadius: BorderRadius.circular(12),
                        ),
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

              if (item.isMilk) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _QcNumField(
                        label: 'Degree (9–41)',
                        controller: _degreeCtrl,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QcNumField(
                        label: 'Fat (0–12)',
                        controller: _fatCtrl,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _QcNumField(
                        label: 'SNF (0–12)',
                        controller: _snfCtrl,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QcNumField(
                        label: 'Water % (0–100)',
                        controller: _wcCtrl,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _QcNumField(label: 'CLR (19–36)', controller: _clrCtrl),
              ],

              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: const TextStyle(fontSize: 12, color: _kDanger),
                ),
              ],

              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: (_saving || _processingImage) ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kAccent,
                    foregroundColor: _kWhite,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child:
                      _saving
                          ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _kWhite,
                            ),
                          )
                          : Text(
                            item.hasQc ? 'Save Changes' : 'Save Quality Data',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QcNumField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  const _QcNumField({required this.label, required this.controller});

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: const TextStyle(fontSize: 13, color: _kInk),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(fontSize: 11, color: _kInkLight),
        filled: true,
        fillColor: _kBg,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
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
          borderSide: const BorderSide(color: _kAccent, width: 1.5),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// EMPTY / ERROR STATES
// ─────────────────────────────────────────────────────────────────────────────

class _QcErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _QcErrorState({required this.message, required this.onRetry});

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
              style: const TextStyle(fontSize: 13, color: _kInkLight),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kAccent,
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

class _QcEmptyState extends StatelessWidget {
  const _QcEmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.fact_check_outlined, size: 56, color: _kInkLight),
          SizedBox(height: 12),
          Text(
            'No purchase entries found',
            style: TextStyle(
              fontSize: 14,
              color: _kInkLight,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Try adjusting the date, session, or filters.',
            style: TextStyle(fontSize: 12, color: _kInkLight),
          ),
        ],
      ),
    );
  }
}
