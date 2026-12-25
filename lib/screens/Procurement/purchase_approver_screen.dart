// lib/screens/Procurement/purchase_approver_screen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// PURCHASE APPROVER SCREEN
//
// Mirrors PurchaseApprover.php: supplier-grouped, expandable list of
// purchase entries pending approval, with an Approve action per item and
// full image review.
//
// UI/UX mirrors PurchaseQualityCheckScreen.dart:
//   • Date picker + AM/PM session toggle (auto-defaults to current session)
//   • Search bar (no advanced filter / supplier filter)
//   • Category tabs: Milk / Non Milk / Velon   (default: Milk)
//   • Status tabs: Total / Pending / Approved   (default: Pending)
//     – counts are based on the is_approved flag only
//     – Pending lists only records whose QC has been updated
//   • Supplier-grouped, expandable cards with badge chips
//   • Each item shows QC + Approval status icons, quantity/rate/QC-reading
//     info cells, Purchase + QC image thumbnails
//   • Full-screen image viewer with pinch-to-zoom and a download button
//   • Draggable Info bottom sheet with Staff/QC/Approval audit trail
//   • Infinite-scroll list: a "Load More" control at the bottom
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../mixins/page_analytics_mixin.dart';

/// Opens an image URL in a new browser tab (web) / external viewer
Future<void> _downloadImageUrl(String url) async {
  if (url.isEmpty) return;
  final uri = Uri.parse(url);
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

// ─── Design tokens ──────────────────────────────────────────────────────────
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

String _shortSupplierId(String id) {
  if (id.isEmpty) return '—';
  return id.length <= 8 ? id : id.substring(id.length - 8);
}

String _idTail(String id, {int tailLen = 4}) {
  if (id.isEmpty || id == '—') return '—';
  if (id.length <= tailLen) return id;
  return '....${id.substring(id.length - tailLen)}';
}

String _fmtDDMMYYYY(String raw) {
  if (raw.isEmpty) return '—';
  final datePart = raw.split(' ').first;
  final parts = datePart.split('-');
  if (parts.length == 3 && parts[0].length == 4) {
    return '${parts[2]}-${parts[1]}-${parts[0]}';
  }
  return raw;
}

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

/// Details of the previous (last) purchase of the same product.
/// API shape: "last_purchase": { supplier_id, supplier_name, rate,
///                               created_at ("01/12/2026 01:24:41 PM"), bill_date ("2026-12-01") }
class ApprovalLastPurchase {
  final String date; // prefers bill_date (YYYY-MM-DD)
  final String time; // e.g. 01:24:41 PM
  final String supplierName;
  final double rate;

  const ApprovalLastPurchase({
    required this.date,
    required this.time,
    required this.supplierName,
    required this.rate,
  });

  static ApprovalLastPurchase? fromItemJson(Map<String, dynamic> j) {
    String _s(dynamic v) {
      final t = v?.toString().trim() ?? '';
      final l = t.toLowerCase();
      return (t.isEmpty || l == 'none' || l == 'null') ? '' : t;
    }

    double _n(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0;

    final raw = j['last_purchase'];
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);

    final created = _s(m['created_at']); // "dd/MM/yyyy hh:mm:ss AM"
    final createdParts = created.split(' ');
    var date = _s(m['bill_date']);
    if (date.isEmpty) date = _s(m['purchase_date']);
    if (date.isEmpty && created.isNotEmpty) date = createdParts.first;

    var time = _s(m['purchase_time']);
    if (time.isEmpty && createdParts.length > 1) {
      time = createdParts.sublist(1).join(' ');
    }

    final supplier = _s(m['supplier_name']);
    final rate = _n(m['rate'] ?? m['item_rate']);

    if (date.isEmpty && supplier.isEmpty && rate == 0) return null;
    return ApprovalLastPurchase(
      date: date,
      time: time,
      supplierName: supplier,
      rate: rate,
    );
  }

  /// "13:24:41" / "01:24:41 PM" → "13:24" / "01:24 PM" (drops seconds).
  String get displayTime {
    if (time.isEmpty) return '—';
    final parts = time.split(' ');
    final hm = parts.first.split(':');
    final short = hm.length >= 2 ? '${hm[0]}:${hm[1]}' : parts.first;
    return parts.length > 1 ? '$short ${parts.sublist(1).join(' ')}' : short;
  }
}

class PurchaseApprovalItem {
  final String purchaseId;
  final String supplierId;
  final String supplierName;
  final String productCategoryId;
  final String productCategoryName;
  final String productId;
  final String productName;
  final String unitId;
  final String unitName;

  final String milkCanId;
  final String milkCanName;
  final double milkCanWeight;
  final double milkGrossWeight;

  final double milkQty;
  final double fat;
  final double snf;
  final double degree;
  final double waterContent;
  final double clr;
  final double itemQty;
  final double itemRate;
  final double itemPurchasePrice;
  final double milkPurchasePrice;

  final String sampleBoxNumber;
  final String purchaseDate;
  final String purchaseNoon;
  final String createdAt;
  final String updatedAt;
  final bool isApproved;

  final String imageOneName;
  final String imageTwoName;
  final String imageThreeName;
  final String qcImageName;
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
  final ApprovalLastPurchase? lastPurchase;

  const PurchaseApprovalItem({
    required this.purchaseId,
    required this.supplierId,
    required this.supplierName,
    required this.productCategoryId,
    required this.productCategoryName,
    required this.productId,
    required this.productName,
    required this.unitId,
    required this.unitName,
    required this.milkCanId,
    required this.milkCanName,
    required this.milkCanWeight,
    required this.milkGrossWeight,
    required this.milkQty,
    required this.fat,
    required this.snf,
    required this.degree,
    required this.waterContent,
    required this.clr,
    required this.itemQty,
    required this.itemRate,
    required this.itemPurchasePrice,
    required this.milkPurchasePrice,
    required this.sampleBoxNumber,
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

  factory PurchaseApprovalItem.fromJson(Map<String, dynamic> j) {
    double num_(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0;
    return PurchaseApprovalItem(
      purchaseId: j['purchase_id']?.toString() ?? '',
      supplierId: j['supplier_id']?.toString() ?? '',
      supplierName: j['supplier_name']?.toString() ?? '',
      productCategoryId: j['product_category_id']?.toString() ?? '',
      productCategoryName: j['product_category_name']?.toString() ?? '',
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      unitName: j['unit_name']?.toString() ?? '',
      milkCanId: j['milk_can_id']?.toString() ?? '',
      milkCanName: j['milk_can_name']?.toString() ?? '',
      milkCanWeight: num_(j['milk_can_weight']),
      milkGrossWeight: num_(j['milk_gross_weight']),
      milkQty: num_(j['milk_qty']),
      fat: num_(j['fat']),
      snf: num_(j['snf']),
      degree: num_(j['degree']),
      waterContent: num_(j['water_content']),
      clr: num_(j['clr']),
      itemQty: num_(j['item_qty']),
      itemRate: num_(j['item_rate']),
      itemPurchasePrice: num_(j['item_purchase_price']),
      milkPurchasePrice: num_(j['milk_purchase_price']),
      sampleBoxNumber: j['sample_box_number']?.toString() ?? '',
      purchaseDate: j['purchase_date']?.toString() ?? '',
      purchaseNoon: j['purchase_noon']?.toString() ?? '',
      createdAt: j['created_at']?.toString() ?? '',
      updatedAt: j['updated_at']?.toString() ?? '',
      isApproved: (j['is_approved']?.toString() ?? '0') == '1',
      imageOneName: j['image_one_name']?.toString() ?? '',
      imageTwoName: j['image_two_name']?.toString() ?? '',
      imageThreeName: j['image_three_name']?.toString() ?? '',
      qcImageName: j['qc_image_name']?.toString() ?? '',
      billImageOne: j['bill_image_one']?.toString() ?? '',
      billImageTwo: j['bill_image_two']?.toString() ?? '',
      billImageThree: j['bill_image_three']?.toString() ?? '',
      staffId: j['staff_id']?.toString() ?? '',
      staffName: j['staff_name']?.toString() ?? '',
      qcUpdatedId: j['qc_updated_id']?.toString() ?? '',
      qcUpdatedName: j['qc_updated_name']?.toString() ?? '',
      qcUpdatedAt: j['qc_updated_at']?.toString() ?? '',
      approvalId: j['approval_id']?.toString() ?? '',
      approvalName: j['approval_name']?.toString() ?? '',
      approvalAt: j['approval_at']?.toString() ?? '',
      lastPurchase: ApprovalLastPurchase.fromItemJson(j),
    );
  }

  bool get isMilk =>
      productCategoryName == 'Milk' || productCategoryId == 'PCID_00001';
  bool get isBuffaloMilk => productName == 'Buffalo Milk';
  bool get qcMissing => qcImageName.trim().isEmpty;
  bool get hasQc => !qcMissing;

  List<MapEntry<String, String>> get allImageEntries => [
    if (imageOneName.isNotEmpty) MapEntry('Purchase Image 1', imageOneName),
    if (imageTwoName.isNotEmpty) MapEntry('Purchase Image 2', imageTwoName),
    if (imageThreeName.isNotEmpty) MapEntry('Purchase Image 3', imageThreeName),
    if (qcImageName.isNotEmpty) MapEntry('QC Image', qcImageName),
    if (billImageOne.isNotEmpty) MapEntry('Bill Image 1', billImageOne),
    if (billImageTwo.isNotEmpty) MapEntry('Bill Image 2', billImageTwo),
    if (billImageThree.isNotEmpty) MapEntry('Bill Image 3', billImageThree),
  ];

  int get sortRank {
    if (isApproved) return 2;
    if (qcMissing) return 1;
    return 0;
  }

  PurchaseApprovalItem copyWith({bool? isApproved}) => PurchaseApprovalItem(
    purchaseId: purchaseId,
    supplierId: supplierId,
    supplierName: supplierName,
    productCategoryId: productCategoryId,
    productCategoryName: productCategoryName,
    productId: productId,
    productName: productName,
    unitId: unitId,
    unitName: unitName,
    milkCanId: milkCanId,
    milkCanName: milkCanName,
    milkCanWeight: milkCanWeight,
    milkGrossWeight: milkGrossWeight,
    milkQty: milkQty,
    fat: fat,
    snf: snf,
    degree: degree,
    waterContent: waterContent,
    clr: clr,
    itemQty: itemQty,
    itemRate: itemRate,
    itemPurchasePrice: itemPurchasePrice,
    milkPurchasePrice: milkPurchasePrice,
    sampleBoxNumber: sampleBoxNumber,
    purchaseDate: purchaseDate,
    purchaseNoon: purchaseNoon,
    createdAt: createdAt,
    updatedAt: updatedAt,
    isApproved: isApproved ?? this.isApproved,
    imageOneName: imageOneName,
    imageTwoName: imageTwoName,
    imageThreeName: imageThreeName,
    qcImageName: qcImageName,
    billImageOne: billImageOne,
    billImageTwo: billImageTwo,
    billImageThree: billImageThree,
    staffId: staffId,
    staffName: staffName,
    qcUpdatedId: qcUpdatedId,
    qcUpdatedName: qcUpdatedName,
    qcUpdatedAt: qcUpdatedAt,
    approvalId: approvalId,
    approvalName: approvalName,
    approvalAt: approvalAt,
    lastPurchase: lastPurchase,
  );
}

class PurchaseApprovalSupplierGroup {
  final String supplierId;
  final String supplierName;
  final double totalPurchaseValue;
  final double totalQuantity;
  final int itemCount;
  final int approvedCount;
  final int pendingCount;
  final List<PurchaseApprovalItem> items;

  const PurchaseApprovalSupplierGroup({
    required this.supplierId,
    required this.supplierName,
    required this.totalPurchaseValue,
    required this.totalQuantity,
    required this.itemCount,
    required this.approvedCount,
    required this.pendingCount,
    required this.items,
  });

  factory PurchaseApprovalSupplierGroup.fromJson(Map<String, dynamic> j) {
    final rawItems = (j['items'] as List? ?? []);
    return PurchaseApprovalSupplierGroup(
      supplierId: j['supplier_id']?.toString() ?? '',
      supplierName: j['supplier_name']?.toString() ?? '',
      totalPurchaseValue:
          double.tryParse(j['total_purchase_value']?.toString() ?? '0') ?? 0,
      totalQuantity:
          double.tryParse(j['total_quantity']?.toString() ?? '0') ?? 0,
      itemCount: int.tryParse(j['item_count']?.toString() ?? '0') ?? 0,
      approvedCount: int.tryParse(j['approved_count']?.toString() ?? '0') ?? 0,
      pendingCount: int.tryParse(j['pending_count']?.toString() ?? '0') ?? 0,
      items:
          rawItems
              .whereType<Map<String, dynamic>>()
              .map(PurchaseApprovalItem.fromJson)
              .toList(),
    );
  }

  PurchaseApprovalSupplierGroup copyWith({
    List<PurchaseApprovalItem>? items,
    int? approvedCount,
    int? pendingCount,
  }) => PurchaseApprovalSupplierGroup(
    supplierId: supplierId,
    supplierName: supplierName,
    totalPurchaseValue: totalPurchaseValue,
    totalQuantity: totalQuantity,
    itemCount: itemCount,
    approvedCount: approvedCount ?? this.approvedCount,
    pendingCount: pendingCount ?? this.pendingCount,
    items: items ?? this.items,
  );
}

class _ApproverSummary {
  final int total; // every purchase for the selected date / session / category
  final int pending; // not approved AND QC updated
  final int approved; // is_approved = 1

  const _ApproverSummary({
    required this.total,
    required this.pending,
    required this.approved,
  });

  factory _ApproverSummary.fromJson(Map<String, dynamic> j) => _ApproverSummary(
    total: int.tryParse(j['total_items']?.toString() ?? '0') ?? 0,
    pending: int.tryParse(j['pending_count']?.toString() ?? '0') ?? 0,
    approved: int.tryParse(j['approved_count']?.toString() ?? '0') ?? 0,
  );

  static _ApproverSummary empty() =>
      const _ApproverSummary(total: 0, pending: 0, approved: 0);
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
    perPage: int.tryParse(j['per_page']?.toString() ?? '20') ?? 20,
    totalRecords: int.tryParse(j['total_records']?.toString() ?? '0') ?? 0,
    totalPages: int.tryParse(j['total_pages']?.toString() ?? '1') ?? 1,
    hasNext: j['has_next'] == true || j['has_next'] == 'true',
    hasPrevious: j['has_previous'] == true || j['has_previous'] == 'true',
  );

  static _Pagination empty() => const _Pagination(
    currentPage: 1,
    perPage: 20,
    totalRecords: 0,
    totalPages: 1,
    hasNext: false,
    hasPrevious: false,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// STATUS TABS  (Total / Pending / Approved — based on the approved flag)
// ─────────────────────────────────────────────────────────────────────────────

class _ApproverStatusTab {
  final String key; // 'all' | 'pending' | 'approved'
  final String apiStatus; // value sent as `status`
  final String label;
  final Color color;
  final int Function(_ApproverSummary) count;

  const _ApproverStatusTab(
    this.key,
    this.apiStatus,
    this.label,
    this.color,
    this.count,
  );
}

final List<_ApproverStatusTab> _kApproverStatusTabs = [
  _ApproverStatusTab('all', 'all', 'Total', _kAccent, (s) => s.total),
  _ApproverStatusTab(
    'pending',
    'pending',
    'Pending',
    _kWarning,
    (s) => s.pending,
  ),
  _ApproverStatusTab(
    'approved',
    'approved',
    'Approved',
    _kSuccess,
    (s) => s.approved,
  ),
];

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class PurchaseApproverScreen extends StatefulWidget {
  const PurchaseApproverScreen({super.key});

  @override
  State<PurchaseApproverScreen> createState() => _PurchaseApproverScreenState();
}

class _PurchaseApproverScreenState extends State<PurchaseApproverScreen>
    with SingleTickerProviderStateMixin, PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Procurement';

  @override
  String getAnalyticsPageName() => 'PurchaseApprover';

  final _api = ApiService();
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  Timer? _debounce;

  DateTime _selectedDate = DateTime.now();
  String _session = DateTime.now().hour < 12 ? 'AM' : 'PM';
  String _statusTab = 'pending'; // default: Pending (QC updated, not approved)
  // Employee's current business type ('hyviun' | 'velon' | ''), from the
  // profile. The API already scopes the list to it server-side.
  String _businessType = '';

  // Hyviun keeps the Milk / Non Milk tabs. Velon (or unset) has no tabs and
  // lists everything the API returns.
  bool get _showCategoryTabs => _businessType == 'hyviun';

  String _categoryFilter = 'all';

  late final TabController _categoryTabController;
  static const List<String> _categoryTabValues = ['milk', 'non_milk'];

  List<PurchaseApprovalSupplierGroup> _groups = [];
  _ApproverSummary _summary = _ApproverSummary.empty();
  _MilkSummary _milkSummary = _MilkSummary.empty();
  _Pagination _pagination = _Pagination.empty();
  bool _loading = false;
  bool _isRefresh = false;
  bool _loadingMore = false;
  String? _error;

  final Set<String> _collapsed = {};
  final Set<String> _approving = {};

  String _employeeId = '';
  String _employeeName = '';

  int _currentPage = 1;
  static const int _perPage = 20;

  @override
  void initState() {
    super.initState();
    _categoryTabController = TabController(length: 2, vsync: this);
    _init();
  }

  // The business type must be known before the first fetch so the category
  // filter ('milk' for Hyviun, 'all' otherwise) is correct from the start.
  Future<void> _init() async {
    await _loadEmployeeProfile();
    if (!mounted) return;
    _fetchList();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    _categoryTabController.dispose();
    super.dispose();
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

  void _applySort(List<PurchaseApprovalSupplierGroup> groups) {
    for (final g in groups) {
      g.items.sort((a, b) => a.sortRank.compareTo(b.sortRank));
    }
    groups.sort((a, b) {
      final aRank =
          a.items.isEmpty
              ? 2
              : a.items
                  .map((it) => it.sortRank)
                  .reduce((x, y) => x < y ? x : y);
      final bRank =
          b.items.isEmpty
              ? 2
              : b.items
                  .map((it) => it.sortRank)
                  .reduce((x, y) => x < y ? x : y);
      return aRank.compareTo(bRank);
    });
  }

  void _mergeGroups(List<PurchaseApprovalSupplierGroup> incoming) {
    final merged = List<PurchaseApprovalSupplierGroup>.from(_groups);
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
        approvedCount: newGroup.approvedCount,
        pendingCount: newGroup.pendingCount,
      );
    }
    _applySort(merged);
    _groups = merged;
  }

  Future<void> _fetchList({bool silent = false, bool loadMore = false}) async {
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
        'status':
            _kApproverStatusTabs
                .firstWhere((t) => t.key == _statusTab)
                .apiStatus,
        'category_filter': _categoryFilter,
        'page': _currentPage,
        'per_page': _perPage,
      };

      Map<String, dynamic> data;
      try {
        data = await _api.callApi(
          requestTag: 'get_purchase_approver_list',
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
                _summary = _ApproverSummary.empty();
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

      final content = (data['content'] as Map?) ?? {};
      final rawGroups = (content['purchase_approval'] as List? ?? []);

      final groups =
          rawGroups
              .whereType<Map<String, dynamic>>()
              .map(PurchaseApprovalSupplierGroup.fromJson)
              .toList();

      if (!mounted) return;
      setState(() {
        if (loadMore) {
          _mergeGroups(groups);
        } else {
          _applySort(groups);
          _groups = groups;
        }
        _summary =
            content['summary'] is Map
                ? _ApproverSummary.fromJson(content['summary'])
                : _ApproverSummary.empty();
        _milkSummary =
            content['milk_summary'] is Map
                ? _MilkSummary.fromJson(
                  Map<String, dynamic>.from(content['milk_summary'] as Map),
                )
                : _MilkSummary.empty();
        _pagination =
            content['pagination'] is Map
                ? _Pagination.fromJson(content['pagination'])
                : _Pagination.empty();
        _loading = false;
        _isRefresh = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (loadMore) {
        // Keep the list already on screen; let the user tap Load More again.
        _currentPage = _currentPage > 1 ? _currentPage - 1 : 1;
        if (mounted) {
          setState(() => _loadingMore = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not load more. Try again.')),
          );
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
        _isRefresh = false;
        _loadingMore = false;
      });
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      _currentPage = 1;
      _fetchList();
    });
  }

  void _loadMore() {
    if (!_pagination.hasNext || _loadingMore || _loading) return;
    _currentPage++;
    _fetchList(loadMore: true);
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
      _fetchList();
    }
  }

  void _shiftDate(int days) {
    final next = _selectedDate.add(Duration(days: days));
    if (next.isAfter(DateTime.now())) return;
    setState(() {
      _selectedDate = next;
      _currentPage = 1;
    });
    _fetchList();
  }

  void _selectStatusTab(String key) {
    if (key == _statusTab) return;
    HapticFeedback.selectionClick();
    setState(() {
      _statusTab = key;
      _currentPage = 1;
    });
    if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
    _fetchList();
  }

  // ── Approve a purchase ────────────────────────────────────────────────
  Future<void> _approve(PurchaseApprovalItem item) async {
    if (item.qcMissing) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'A Quality Control image must be uploaded before this purchase can be approved.',
          ),
          backgroundColor: _kWarning,
        ),
      );
      return;
    }
    if (_employeeId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You must be logged in to approve purchases.'),
          backgroundColor: _kDanger,
        ),
      );
      return;
    }

    setState(() => _approving.add(item.purchaseId));

    try {
      String apiEndpoint;
      if (item.isMilk) {
        apiEndpoint =
            item.isBuffaloMilk
                ? 'update_buffalo_purchase_approver'
                : 'update_regular_purchase_approver';
      } else {
        apiEndpoint = 'update_purchase_approver';
      }

      final vcon = <String, dynamic>{
        'purchase_id': item.purchaseId,
        'supplier_id': item.supplierId,
        'supplier_name': item.supplierName,
        'product_category_id': item.productCategoryId,
        'product_category_name': item.productCategoryName,
        'product_id': item.productId,
        'product_name': item.productName,
        'unit_id': item.unitId,
        'unit_name': item.unitName,
        'order_date': item.purchaseDate,
        'order_noon': item.purchaseNoon,
        'staff_id': _employeeId,
        'staff_name': _employeeName,
      };

      if (item.isMilk) {
        vcon['qty'] = item.milkQty;
        vcon['fat'] = item.fat;
        vcon['snf'] = item.snf;
        vcon['rate'] = item.milkPurchasePrice;
        vcon['price'] = item.milkQty * item.milkPurchasePrice;
      } else {
        vcon['qty'] = item.itemQty;
        vcon['rate'] = item.itemRate;
        vcon['price'] = item.itemPurchasePrice;
        vcon['fat'] = 0;
        vcon['snf'] = 0;
      }

      await _api.callApi(
        requestTag: apiEndpoint,
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Purchase approved successfully!'),
          backgroundColor: _kSuccess,
        ),
      );

      // Reload the list from the server so counts/status reflect the
      // latest state, instead of relying on a local optimistic patch.
      await _fetchList(silent: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Failed to approve purchase: '
            '${e.toString().replaceFirst('Exception: ', '')}',
          ),
          backgroundColor: _kDanger,
        ),
      );
    } finally {
      if (mounted) setState(() => _approving.remove(item.purchaseId));
    }
  }

  void _viewImage(PurchaseApprovalItem item, String imageName, String label) {
    if (imageName.trim().isEmpty) return;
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
          (_) => _ApproverImageViewerDialog(
            images: gallery,
            initialIndex: initialIndex,
            item: item,
            onApprove: () => _approve(item),
          ),
    );
  }

  void _openInfo(PurchaseApprovalItem item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ApproverInfoSheet(item: item, onViewImage: _viewImage),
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
          _ApproverFilterBar(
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
              _fetchList();
            },
            onCategoryTap: (index) {
              final v = _categoryTabValues[index];
              if (v == _categoryFilter) return;
              setState(() {
                _categoryFilter = v;
                _currentPage = 1;
              });
              _fetchList();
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
        icon: const Icon(Icons.arrow_back_rounded, color: _kInk),
        onPressed: () => Navigator.pop(context),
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
            child: const Icon(Icons.verified_rounded, size: 18, color: _kWhite),
          ),
          const SizedBox(width: 10),
          const Text(
            'Purchase Approval',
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

  // Total / Pending / Approved quick filter (same look as Quality Check)
  Widget _buildStatusTabs() {
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Row(
        children:
            _kApproverStatusTabs.map((tab) {
              final isLast = tab == _kApproverStatusTabs.last;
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

  // Suppliers / Regular Milk / Buffalo Milk / Total Qty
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
      return _ApproverErrorState(message: _error!, onRetry: () => _fetchList());
    }
    if (_groups.isEmpty) {
      return const _ApproverEmptyState();
    }
    final hasMore = _pagination.hasNext;
    return RefreshIndicator(
      color: _kAccent,
      onRefresh: () => _fetchList(silent: true),
      child: ListView.separated(
        controller: _scrollCtrl,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
        itemCount: _groups.length + (hasMore ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          if (i >= _groups.length) {
            return _LoadMoreButton(loading: _loadingMore, onTap: _loadMore);
          }
          final group = _groups[i];
          final collapsed = _collapsed.contains(group.supplierId);
          return _SupplierApprovalGroupCard(
            group: group,
            collapsed: collapsed,
            approvingIds: _approving,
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
            onApprove: _approve,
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
// LOAD MORE
// ─────────────────────────────────────────────────────────────────────────────

class _LoadMoreButton extends StatelessWidget {
  final bool loading;
  final VoidCallback onTap;
  const _LoadMoreButton({required this.loading, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Center(
        child: GestureDetector(
          onTap: loading ? null : onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
            decoration: BoxDecoration(
              color: _kWhite,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: _kBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading)
                  const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _kAccent,
                    ),
                  )
                else
                  const Icon(
                    Icons.expand_more_rounded,
                    size: 17,
                    color: _kAccent,
                  ),
                const SizedBox(width: 8),
                Text(
                  loading ? 'Loading…' : 'Load More',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _kAccent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CATEGORY TAB BAR
// ─────────────────────────────────────────────────────────────────────────────

class _ApproverCategoryTabBar extends StatelessWidget {
  final TabController controller;
  final ValueChanged<int> onTap;
  const _ApproverCategoryTabBar({
    required this.controller,
    required this.onTap,
  });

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

// ─────────────────────────────────────────────────────────────────────────────
// STATUS FILTER CHIP (Total / Pending / Approved)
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
// FILTER BAR  (date + AM/PM + search — no advanced/supplier filter)
// ─────────────────────────────────────────────────────────────────────────────

class _ApproverFilterBar extends StatelessWidget {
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

  const _ApproverFilterBar({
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
            _ApproverCategoryTabBar(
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

class _SupplierApprovalGroupCard extends StatelessWidget {
  final PurchaseApprovalSupplierGroup group;
  final bool collapsed;
  final Set<String> approvingIds;
  final VoidCallback onToggle;
  final void Function(PurchaseApprovalItem item, String imageName, String label)
  onViewImage;
  final void Function(PurchaseApprovalItem item) onInfo;
  final void Function(PurchaseApprovalItem item) onApprove;

  const _SupplierApprovalGroupCard({
    required this.group,
    required this.collapsed,
    required this.approvingIds,
    required this.onToggle,
    required this.onViewImage,
    required this.onInfo,
    required this.onApprove,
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
                                color: _kWarning,
                              ),
                            if (group.approvedCount > 0)
                              _MiniBadge(
                                label: '${group.approvedCount} approved',
                                color: _kSuccess,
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
                    _ApprovalItemCard(
                      item: group.items[i],
                      approving: approvingIds.contains(
                        group.items[i].purchaseId,
                      ),
                      onViewImage: onViewImage,
                      onInfo: () => onInfo(group.items[i]),
                      onApprove: () => onApprove(group.items[i]),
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

class _ApprovalItemCard extends StatelessWidget {
  final PurchaseApprovalItem item;
  final bool approving;
  final void Function(PurchaseApprovalItem item, String imageName, String label)
  onViewImage;
  final VoidCallback onInfo;
  final VoidCallback onApprove;

  const _ApprovalItemCard({
    required this.item,
    required this.approving,
    required this.onViewImage,
    required this.onInfo,
    required this.onApprove,
  });

  @override
  Widget build(BuildContext context) {
    final isPending = !item.isApproved;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onInfo,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _kBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color:
                isPending
                    ? (item.qcMissing
                        ? _kDanger.withOpacity(0.35)
                        : _kWarning.withOpacity(0.4))
                    : _kBorder,
            width: isPending ? 1.2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                      tooltip: item.hasQc ? 'QC Done' : 'QC Required',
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

            // Quantity / rate / QC-reading details
            if (item.isMilk) ...[
              Row(
                children: [
                  Expanded(
                    child: _InfoCell(
                      label: 'Can',
                      value: item.milkCanName.isEmpty ? '—' : item.milkCanName,
                    ),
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
              ),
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
            ] else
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

            const SizedBox(height: 10),

            // Images
            Row(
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
                    overlayEntries:
                        item.isMilk ? _milkOverlayEntries(item) : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child:
                      item.hasQc
                          ? _ImageThumb(
                            label: 'QC Image',
                            imageName: item.qcImageName,
                            onTap:
                                () => onViewImage(
                                  item,
                                  item.qcImageName,
                                  'QC Image',
                                ),
                            overlayEntries:
                                item.isMilk ? _milkOverlayEntries(item) : null,
                          )
                          : const _MissingQcBox(),
                ),
              ],
            ),

            const SizedBox(height: 10),
            const Divider(height: 1, color: _kBorder),
            const SizedBox(height: 8),

            // Footer - Only Created date and Info button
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
                  onTap: onInfo,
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

class _MissingQcBox extends StatelessWidget {
  const _MissingQcBox();

  @override
  Widget build(BuildContext context) {
    return Column(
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
            color: _kDanger.withOpacity(0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _kDanger.withOpacity(0.3)),
          ),
          child: const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.warning_rounded, size: 22, color: _kDanger),
                SizedBox(height: 4),
                Text(
                  'QC Required',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: _kDanger,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// IMAGE THUMBNAIL + FULL-SCREEN VIEWER
// ─────────────────────────────────────────────────────────────────────────────

/// Small "LABEL value" text used to render QC readings on top of an image.
Widget _milkReadingChip(
  String label,
  String value, {
  double labelSize = 8.5,
  double valueSize = 10,
}) {
  return RichText(
    text: TextSpan(
      children: [
        TextSpan(
          text: '$label ',
          style: TextStyle(
            fontSize: labelSize,
            color: Colors.white70,
            fontWeight: FontWeight.w600,
            height: 1.1,
          ),
        ),
        TextSpan(
          text: value,
          style: TextStyle(
            fontSize: valueSize,
            color: _kWhite,
            fontWeight: FontWeight.w800,
            height: 1.1,
          ),
        ),
      ],
    ),
  );
}

/// Builds the Fat / SNF / WC / CLR / Box (or Degree) overlay entries for a
/// milk purchase item, in the order shown on the reference QC overlay.
List<MapEntry<String, String>> _milkOverlayEntries(PurchaseApprovalItem item) {
  return [
    MapEntry('Fat', item.fat.toStringAsFixed(1)),
    MapEntry('SNF', item.snf.toStringAsFixed(1)),
    MapEntry('WC', '${item.waterContent.toStringAsFixed(1)}%'),
    MapEntry('CLR', item.clr.toStringAsFixed(1)),
    if (item.sampleBoxNumber.isNotEmpty)
      MapEntry('Box', item.sampleBoxNumber)
    else
      MapEntry('Deg', item.degree.toStringAsFixed(1)),
  ];
}

/// Semi-transparent strip, pinned to the bottom of an image, that shows the
/// milk QC readings directly on the image itself.
class _MilkReadingsOverlay extends StatelessWidget {
  final List<MapEntry<String, String>> entries;
  const _MilkReadingsOverlay({required this.entries});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 5),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black.withOpacity(0.75)],
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 6,
        runSpacing: 2,
        children: entries.map((e) => _milkReadingChip(e.key, e.value)).toList(),
      ),
    );
  }
}

/// Full-width, solid-black footer bar used in the full-screen image viewer —
/// mirrors the on-device QC overlay look (Fat / SNF / WC / CLR / Box), evenly
/// spaced across the bottom edge of the image.
class _MilkReadingsFooterBar extends StatelessWidget {
  final PurchaseApprovalItem item;
  const _MilkReadingsFooterBar({required this.item});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Colors.black,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children:
                _milkOverlayEntries(item)
                    .map(
                      (e) => _milkReadingChip(
                        e.key,
                        e.value,
                        labelSize: 13,
                        valueSize: 16,
                      ),
                    )
                    .toList(),
          ),
        ),
      ),
    );
  }
}

class _ImageThumb extends StatelessWidget {
  final String label;
  final String imageName;
  final VoidCallback onTap;
  final double height;
  final List<MapEntry<String, String>>? overlayEntries;

  const _ImageThumb({
    required this.label,
    required this.imageName,
    required this.onTap,
    this.height = 112,
    this.overlayEntries,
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
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  _ApproverImage(
                    imageName: imageName,
                    width: double.infinity,
                    height: height,
                    fit: BoxFit.cover,
                  ),
                  if (imageName.isNotEmpty &&
                      overlayEntries != null &&
                      overlayEntries!.isNotEmpty)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: _MilkReadingsOverlay(entries: overlayEntries!),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ApproverImage extends StatefulWidget {
  final String imageName;
  final double width;
  final double height;
  final BoxFit fit;

  const _ApproverImage({
    required this.imageName,
    required this.width,
    required this.height,
    required this.fit,
  });

  @override
  State<_ApproverImage> createState() => _ApproverImageState();
}

class _ApproverImageState extends State<_ApproverImage> {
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

class _ApproverImageViewerDialog extends StatefulWidget {
  final List<MapEntry<String, String>> images;
  final int initialIndex;
  final PurchaseApprovalItem item;
  final Future<void> Function() onApprove;

  const _ApproverImageViewerDialog({
    required this.images,
    required this.initialIndex,
    required this.item,
    required this.onApprove,
  });

  @override
  State<_ApproverImageViewerDialog> createState() =>
      _ApproverImageViewerDialogState();
}

class _ApproverImageViewerDialogState
    extends State<_ApproverImageViewerDialog> {
  late final PageController _pageCtrl;
  late int _index;
  bool _approving = false;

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

  bool get _onLastImage =>
      widget.images.isEmpty || _index == widget.images.length - 1;

  Future<void> _handleApprove() async {
    setState(() => _approving = true);
    try {
      await widget.onApprove();
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _approving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final images = widget.images;
    final hasImages = images.isNotEmpty;
    final current = hasImages ? images[_index] : const MapEntry('', '');

    final canApprove = !item.isApproved;

    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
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
                          child: _ApproverImage(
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
              // over the image itself (see below).
              Positioned(
                top: 13,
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
              // Bottom-anchored: Approve control (if applicable) stacked above
              // the full-width milk QC readings footer bar.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Not on the last image yet: show a Next button in the same
                    // spot the Approve button uses, so the user steps through
                    // every image and lands on Approve at the end.
                    if (!_onLastImage)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        child: SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () => _goTo(_index + 1),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _kAccent,
                              elevation: 3,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'Next',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: _kWhite,
                                  ),
                                ),
                                SizedBox(width: 6),
                                Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 18,
                                  color: _kWhite,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (_onLastImage && canApprove)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        child:
                            item.qcMissing
                                ? Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _kDanger.withOpacity(0.85),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.warning_rounded,
                                        size: 16,
                                        color: _kWhite,
                                      ),
                                      const SizedBox(width: 8),
                                      const Expanded(
                                        child: Text(
                                          'A QC image is required before this can be approved.',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: _kWhite,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                                : SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    onPressed:
                                        _approving ? null : _handleApprove,
                                    icon:
                                        _approving
                                            ? const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: _kWhite,
                                              ),
                                            )
                                            : const Icon(
                                              Icons.check_rounded,
                                              size: 18,
                                              color: _kWhite,
                                            ),
                                    label: Text(
                                      _approving ? 'Approving…' : 'Approve',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: _kWhite,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _kAccent,
                                      elevation: 3,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 13,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                ),
                      ),
                    if (item.isMilk) _MilkReadingsFooterBar(item: item),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// INFO SHEET — with Staff/QC/Approval audit trail
// ─────────────────────────────────────────────────────────────────────────────

class _ApproverInfoSheet extends StatelessWidget {
  final PurchaseApprovalItem item;
  final void Function(PurchaseApprovalItem item, String imageName, String label)
  onViewImage;

  const _ApproverInfoSheet({required this.item, required this.onViewImage});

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
              if (item.qcImageName.isNotEmpty)
                MapEntry('QC Image', item.qcImageName),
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
                      _InfoRow(
                        label: 'Supplier',
                        value:
                            '${item.supplierName} • ${_shortSupplierId(item.supplierId)}',
                      ),
                      const SizedBox(height: 10),

                      _InfoRow(label: 'Purchase ID', value: item.purchaseId),
                      const SizedBox(height: 10),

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
                            item.hasQc ? 'QC Done' : 'QC Required',
                          ),
                          if (item.isMilk) ...[
                            MapEntry(
                              'Milk Can',
                              item.milkCanName.isEmpty ? '—' : item.milkCanName,
                            ),
                            MapEntry(
                              'Gross Weight',
                              item.milkGrossWeight.toStringAsFixed(2),
                            ),
                            MapEntry(
                              'Milk Qty',
                              '${item.milkQty.toStringAsFixed(2)} ${item.unitName}',
                            ),
                            MapEntry('Degree', item.degree.toStringAsFixed(1)),
                            MapEntry('Fat', item.fat.toStringAsFixed(1)),
                            MapEntry('SNF', item.snf.toStringAsFixed(1)),
                            MapEntry(
                              'Water %',
                              item.waterContent.toStringAsFixed(1),
                            ),
                            MapEntry('CLR', item.clr.toStringAsFixed(1)),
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

                      // ── Audit Trail: Staff / QC / Approval ──
                      const Text(
                        'Tracking',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: _kInk,
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Added By
                      _AuditTrailRow(
                        icon: Icons.person_add_rounded,
                        iconColor: _kInfo,
                        label: 'Purchased By',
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

                      // Images
                      if (purchaseImages.isNotEmpty ||
                          billOrQcImages.isNotEmpty) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _ImageColumn(
                                title: 'Purchase Image',
                                entries: purchaseImages,
                                onViewImage:
                                    (imageName, label) =>
                                        onViewImage(item, imageName, label),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _ImageColumn(
                                title:
                                    billImages.isNotEmpty
                                        ? 'Bill Image'
                                        : 'QC Image',
                                entries: billOrQcImages,
                                onViewImage:
                                    (imageName, label) =>
                                        onViewImage(item, imageName, label),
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
  final ApprovalLastPurchase info;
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

// ─── Audit Trail Row ──────────────────────────────────────────────────────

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

// ─── Info Row / Grid ──────────────────────────────────────────────────────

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

// ─── Image Column ─────────────────────────────────────────────────────────

class _ImageColumn extends StatelessWidget {
  final String title;
  final List<MapEntry<String, String>> entries;
  final void Function(String imageName, String label) onViewImage;

  const _ImageColumn({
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
            onTap: () => onViewImage(entries[i].value, entries[i].key),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// EMPTY / ERROR STATES
// ─────────────────────────────────────────────────────────────────────────────

class _ApproverErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ApproverErrorState({required this.message, required this.onRetry});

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

class _ApproverEmptyState extends StatelessWidget {
  const _ApproverEmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_rounded, size: 56, color: _kInkLight),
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
            'Try another date, session, category or status tab.',
            style: TextStyle(fontSize: 12, color: _kInkLight),
          ),
        ],
      ),
    );
  }
}
