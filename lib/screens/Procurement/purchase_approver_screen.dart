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
//   • Search bar + a "tune" advanced-filter button opening a bottom sheet
//     with Supplier filter and Status filter chips
//   • Category tabs: Milk / Non Milk / Velon
//   • Gradient square summary stat cards
//   • Supplier-grouped, expandable cards with badge chips
//   • Each item shows QC + Approval status icons, quantity/rate/QC-reading
//     info cells, Purchase + QC image thumbnails
//   • Full-screen image viewer with pinch-to-zoom and a download button
//   • Draggable Info bottom sheet with Staff/QC/Approval audit trail
//   • Infinite-scroll list: a "Load More" control at the bottom
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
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
    );
  }

  bool get isMilk => productCategoryName == 'Milk' || productCategoryId == 'PCID_00001';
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
  final int blockedCount;
  final List<PurchaseApprovalItem> items;

  const PurchaseApprovalSupplierGroup({
    required this.supplierId,
    required this.supplierName,
    required this.totalPurchaseValue,
    required this.totalQuantity,
    required this.itemCount,
    required this.approvedCount,
    required this.pendingCount,
    required this.blockedCount,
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
      blockedCount: int.tryParse(j['blocked_count']?.toString() ?? '0') ?? 0,
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(PurchaseApprovalItem.fromJson)
          .toList(),
    );
  }

  PurchaseApprovalSupplierGroup copyWith({
    List<PurchaseApprovalItem>? items,
    int? approvedCount,
    int? pendingCount,
  }) =>
      PurchaseApprovalSupplierGroup(
        supplierId: supplierId,
        supplierName: supplierName,
        totalPurchaseValue: totalPurchaseValue,
        totalQuantity: totalQuantity,
        itemCount: itemCount,
        approvedCount: approvedCount ?? this.approvedCount,
        pendingCount: pendingCount ?? this.pendingCount,
        blockedCount: blockedCount,
        items: items ?? this.items,
      );
}

class _ApproverSummary {
  final int totalItems;
  final int totalSuppliers;
  final int approvedCount;
  final int pendingCount;
  final int blockedCount;
  final double totalPurchaseAmount;
  final double totalQuantity;

  const _ApproverSummary({
    required this.totalItems,
    required this.totalSuppliers,
    required this.approvedCount,
    required this.pendingCount,
    required this.blockedCount,
    required this.totalPurchaseAmount,
    required this.totalQuantity,
  });

  factory _ApproverSummary.fromJson(Map<String, dynamic> j) =>
      _ApproverSummary(
        totalItems: int.tryParse(j['total_items']?.toString() ?? '0') ?? 0,
        totalSuppliers:
        int.tryParse(j['total_suppliers']?.toString() ?? '0') ?? 0,
        approvedCount:
        int.tryParse(j['approved_count']?.toString() ?? '0') ?? 0,
        pendingCount: int.tryParse(j['pending_count']?.toString() ?? '0') ?? 0,
        blockedCount: int.tryParse(j['blocked_count']?.toString() ?? '0') ?? 0,
        totalPurchaseAmount:
        double.tryParse(j['total_purchase_amount']?.toString() ?? '0') ?? 0,
        totalQuantity:
        double.tryParse(j['total_quantity']?.toString() ?? '0') ?? 0,
      );

  static _ApproverSummary empty() => const _ApproverSummary(
    totalItems: 0,
    totalSuppliers: 0,
    approvedCount: 0,
    pendingCount: 0,
    blockedCount: 0,
    totalPurchaseAmount: 0,
    totalQuantity: 0,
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
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class PurchaseApproverScreen extends StatefulWidget {
  const PurchaseApproverScreen({super.key});

  @override
  State<PurchaseApproverScreen> createState() =>
      _PurchaseApproverScreenState();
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
  String _status = 'all'; // all | approved | pending | blocked
  String _categoryFilter = 'milk';
  Map<String, dynamic>? _selectedSupplier;

  late final TabController _categoryTabController;
  static const List<String> _categoryTabValues = ['milk', 'non_milk', 'velon'];

  List<Map<String, dynamic>> _suppliers = [];

  List<PurchaseApprovalSupplierGroup> _groups = [];
  _ApproverSummary _summary = _ApproverSummary.empty();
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
    _categoryTabController = TabController(length: 3, vsync: this);
    _loadEmployeeProfile();
    _loadSuppliers();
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
      });
    } catch (_) {}
  }

  Future<void> _loadSuppliers() async {
    try {
      final list = await _api.getPurchaseSuppliersList();
      if (mounted) setState(() => _suppliers = list);
    } catch (_) {}
  }

  void _applySort(List<PurchaseApprovalSupplierGroup> groups) {
    for (final g in groups) {
      g.items.sort((a, b) => a.sortRank.compareTo(b.sortRank));
    }
    groups.sort((a, b) {
      final aRank = a.items.isEmpty
          ? 2
          : a.items.map((it) => it.sortRank).reduce((x, y) => x < y ? x : y);
      final bRank = b.items.isEmpty
          ? 2
          : b.items.map((it) => it.sortRank).reduce((x, y) => x < y ? x : y);
      return aRank.compareTo(bRank);
    });
  }

  void _mergeGroups(List<PurchaseApprovalSupplierGroup> incoming) {
    final merged = List<PurchaseApprovalSupplierGroup>.from(_groups);
    for (final newGroup in incoming) {
      final idx =
      merged.indexWhere((g) => g.supplierId == newGroup.supplierId);
      if (idx == -1) {
        merged.add(newGroup);
        continue;
      }
      final existing = merged[idx];
      final existingIds = existing.items.map((it) => it.purchaseId).toSet();
      final combinedItems = [
        ...existing.items,
        ...newGroup.items
            .where((it) => !existingIds.contains(it.purchaseId)),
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
      final dateStr = '${_selectedDate.year.toString().padLeft(4, '0')}'
          '-${_selectedDate.month.toString().padLeft(2, '0')}'
          '-${_selectedDate.day.toString().padLeft(2, '0')}';

      final vcon = <String, dynamic>{
        'purchase_date': dateStr,
        'purchase_noon': _session,
        'supplier_id': _selectedSupplier?['user_id']?.toString(),
        'search_term':
        _searchCtrl.text.trim().isEmpty ? null : _searchCtrl.text.trim(),
        'search_field': 'all',
        'status': _status,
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

      final groups = rawGroups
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
        _summary = content['summary'] is Map
            ? _ApproverSummary.fromJson(content['summary'])
            : _ApproverSummary.empty();
        _pagination = content['pagination'] is Map
            ? _Pagination.fromJson(content['pagination'])
            : _Pagination.empty();
        _loading = false;
        _isRefresh = false;
        _loadingMore = false;
      });
    } catch (e) {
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
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx)
            .copyWith(colorScheme: const ColorScheme.light(primary: _kAccent)),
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

  void _onSupplierChange(Map<String, dynamic>? supplier) {
    setState(() {
      _selectedSupplier = supplier;
      _currentPage = 1;
    });
    _fetchList();
  }

  // ── Approve a purchase ────────────────────────────────────────────────
  Future<void> _approve(PurchaseApprovalItem item) async {
    if (item.qcMissing) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text(
            'A Quality Control image must be uploaded before this purchase can be approved.'),
        backgroundColor: _kWarning,
      ));
      return;
    }
    if (_employeeId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('You must be logged in to approve purchases.'),
        backgroundColor: _kDanger,
      ));
      return;
    }

    setState(() => _approving.add(item.purchaseId));

    try {
      String apiEndpoint;
      if (item.isMilk) {
        apiEndpoint = item.isBuffaloMilk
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
      setState(() {
        _groups = _groups.map((g) {
          if (g.supplierId != item.supplierId) return g;
          final newItems = g.items
              .map((it) => it.purchaseId == item.purchaseId
              ? it.copyWith(isApproved: true)
              : it)
              .toList();
          return g.copyWith(
            items: newItems,
            approvedCount: g.approvedCount + 1,
            pendingCount:
            g.pendingCount > 0 ? g.pendingCount - 1 : g.pendingCount,
          );
        }).toList();
        _applySort(_groups);
      });

      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Purchase approved successfully!'),
        backgroundColor: _kSuccess,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Failed to approve purchase: '
            '${e.toString().replaceFirst('Exception: ', '')}'),
        backgroundColor: _kDanger,
      ));
    } finally {
      if (mounted) setState(() => _approving.remove(item.purchaseId));
    }
  }

  void _viewImage(PurchaseApprovalItem item, String imageName, String label) {
    if (imageName.trim().isEmpty) return;
    final gallery = item.allImageEntries;
    int initialIndex =
    gallery.indexWhere((e) => e.key == label && e.value == imageName);
    if (initialIndex < 0) {
      initialIndex = gallery.indexWhere((e) => e.value == imageName);
    }
    if (initialIndex < 0) initialIndex = 0;
    showDialog(
      context: context,
      barrierColor: Colors.black,
      builder: (_) => _ApproverImageViewerDialog(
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
      builder: (_) => _ApproverInfoSheet(
        item: item,
        onViewImage: _viewImage,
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
          _ApproverFilterBar(
            selectedDate: _selectedDate,
            session: _session,
            status: _status,
            categoryTabController: _categoryTabController,
            searchCtrl: _searchCtrl,
            suppliers: _suppliers,
            selectedSupplier: _selectedSupplier,
            onPickDate: _pickDate,
            onPrevDate: () => _shiftDate(-1),
            onNextDate: () => _shiftDate(1),
            onSessionChange: (v) {
              setState(() {
                _session = v;
                _currentPage = 1;
              });
              _fetchList();
            },
            onStatusChange: (v) {
              setState(() {
                _status = v;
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
            onSupplierChange: _onSupplierChange,
          ),
          if (!_loading && _error == null && _groups.isNotEmpty)
            _ApproverSummaryBar(summary: _summary),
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
                child: CircularProgressIndicator(strokeWidth: 2, color: _kAccent),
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
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
        itemCount: _groups.length + (hasMore ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          if (i >= _groups.length) {
            return _LoadMoreButton(
              loading: _loadingMore,
              onTap: _loadMore,
            );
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
                        strokeWidth: 2, color: _kAccent),
                  )
                else
                  const Icon(Icons.expand_more_rounded,
                      size: 17, color: _kAccent),
                const SizedBox(width: 8),
                Text(
                  loading ? 'Loading…' : 'Load More',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700, color: _kAccent),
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
// SUMMARY BAR
// ─────────────────────────────────────────────────────────────────────────────

class _ApproverSummaryBar extends StatelessWidget {
  final _ApproverSummary summary;
  const _ApproverSummaryBar({required this.summary});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Row(
        children: [
          _SquareStatCard(
            icon: Icons.groups_rounded,
            value: summary.totalSuppliers,
            label: 'Suppliers',
          ),
          const SizedBox(width: 8),
          _SquareStatCard(
            icon: Icons.inventory_2_rounded,
            value: summary.totalItems,
            label: 'Items',
          ),
          const SizedBox(width: 8),
          _SquareStatCard(
            icon: Icons.schedule_rounded,
            value: summary.pendingCount,
            label: 'Pending',
          ),
          const SizedBox(width: 8),
          _SquareStatCard(
            icon: Icons.check_circle_rounded,
            value: summary.approvedCount,
            label: 'Approved',
          ),
        ],
      ),
    );
  }
}

class _SquareStatCard extends StatelessWidget {
  final IconData icon;
  final int value;
  final String label;
  const _SquareStatCard(
      {required this.icon, required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [_kAccent, Color(0xFF6366F1)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 14, color: _kWhite),
                const SizedBox(width: 5),
                Text(
                  '$value',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800, color: _kWhite),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  color: _kWhite),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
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
  const _ApproverCategoryTabBar({required this.controller, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _kBorder))),
      child: TabBar(
        controller: controller,
        onTap: onTap,
        labelColor: _kAccent,
        unselectedLabelColor: _kInkLight,
        indicatorColor: _kAccent,
        indicatorWeight: 2.5,
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        tabs: const [
          Tab(text: 'Milk'),
          Tab(text: 'Non Milk'),
          Tab(text: 'Velon'),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FILTER BAR
// ─────────────────────────────────────────────────────────────────────────────

class _ApproverFilterBar extends StatelessWidget {
  final DateTime selectedDate;
  final String session;
  final String status;
  final TabController categoryTabController;
  final TextEditingController searchCtrl;
  final List<Map<String, dynamic>> suppliers;
  final Map<String, dynamic>? selectedSupplier;
  final VoidCallback onPickDate;
  final VoidCallback onPrevDate;
  final VoidCallback onNextDate;
  final ValueChanged<String> onSessionChange;
  final ValueChanged<String> onStatusChange;
  final ValueChanged<int> onCategoryTap;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<Map<String, dynamic>?> onSupplierChange;

  const _ApproverFilterBar({
    required this.selectedDate,
    required this.session,
    required this.status,
    required this.categoryTabController,
    required this.searchCtrl,
    required this.suppliers,
    required this.selectedSupplier,
    required this.onPickDate,
    required this.onPrevDate,
    required this.onNextDate,
    required this.onSessionChange,
    required this.onStatusChange,
    required this.onCategoryTap,
    required this.onSearchChanged,
    required this.onSupplierChange,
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

  int get _activeFilterCount =>
      (status != 'all' ? 1 : 0) + (selectedSupplier != null ? 1 : 0);

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ApproverCategoryTabBar(controller: categoryTabController, onTap: onCategoryTap),
          const SizedBox(height: 8),
          SizedBox(
            height: 44,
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
                            child: Icon(Icons.chevron_left_rounded,
                                size: 20, color: _kAccent),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onPickDate,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.calendar_today_rounded,
                                    size: 14, color: _kAccent),
                                const SizedBox(width: 6),
                                Text(
                                  _dateLabel,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: _kInk),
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
                            child: Icon(Icons.chevron_right_rounded,
                                size: 20,
                                color: _isToday ? _kInkLight : _kAccent),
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
                    children: ['AM', 'PM']
                        .map(
                          (s) => GestureDetector(
                        onTap: () => onSessionChange(s),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          alignment: Alignment.center,
                          width: 40,
                          decoration: BoxDecoration(
                            color:
                            session == s ? _kAccent : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            s,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: session == s ? _kWhite : _kInkLight,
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
          const SizedBox(height: 8),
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
                    prefixIcon: const Icon(Icons.search_rounded,
                        size: 18, color: _kInkLight),
                    suffixIcon: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: searchCtrl,
                      builder: (_, val, __) => val.text.isNotEmpty
                          ? GestureDetector(
                        onTap: () {
                          searchCtrl.clear();
                          onSearchChanged('');
                        },
                        child: const Icon(Icons.close_rounded,
                            size: 16, color: _kInkLight),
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
                      borderSide: const BorderSide(color: _kAccent, width: 1.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => _showAdvancedFilter(context),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: _activeFilterCount > 0 ? _kAccent : _kAccentSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(Icons.tune_rounded,
                          size: 20,
                          color: _activeFilterCount > 0 ? _kWhite : _kAccent),
                      if (_activeFilterCount > 0)
                        Positioned(
                          right: 6,
                          top: 6,
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: const BoxDecoration(
                                color: _kWhite, shape: BoxShape.circle),
                            child: Center(
                              child: Text(
                                '$_activeFilterCount',
                                style: const TextStyle(
                                    fontSize: 8,
                                    fontWeight: FontWeight.w800,
                                    color: _kAccent),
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
        ],
      ),
    );
  }

  void _showAdvancedFilter(BuildContext context) {
    Map<String, dynamic>? tmpSupplier = selectedSupplier;
    String tmpStatus = status;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final totalActive =
              (tmpStatus != 'all' ? 1 : 0) + (tmpSupplier != null ? 1 : 0);
          return Container(
            decoration: const BoxDecoration(
              color: _kWhite,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            padding:
            EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Row(
                    children: [
                      const Text('Filters',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: _kInk)),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => Navigator.pop(ctx),
                        child: const Icon(Icons.close_rounded,
                            color: _kInkLight, size: 20),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: _kBorder),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Supplier
                      const Text('Supplier',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _kInkLight)),
                      const SizedBox(height: 8),
                      _SupplierFilterField(
                        suppliers: suppliers,
                        selected: tmpSupplier,
                        onChanged: (v) => setModal(() => tmpSupplier = v),
                      ),
                      const SizedBox(height: 18),
                      // Status
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 78,
                            child: Text('Status',
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _kInkLight)),
                          ),
                          Expanded(
                            child: Wrap(
                              alignment: WrapAlignment.end,
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                _FilterChip(
                                    label: 'All',
                                    value: 'all',
                                    selected: tmpStatus == 'all',
                                    onTap: (v) => setModal(() => tmpStatus = v)),
                                _FilterChip(
                                    label: 'Pending',
                                    value: 'pending',
                                    selected: tmpStatus == 'pending',
                                    onTap: (v) => setModal(() => tmpStatus = v),
                                    color: _kWarning),
                                _FilterChip(
                                    label: 'Approved',
                                    value: 'approved',
                                    selected: tmpStatus == 'approved',
                                    onTap: (v) => setModal(() => tmpStatus = v),
                                    color: _kSuccess),
                                _FilterChip(
                                    label: 'QC Required',
                                    value: 'blocked',
                                    selected: tmpStatus == 'blocked',
                                    onTap: (v) => setModal(() => tmpStatus = v),
                                    color: _kDanger),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: EdgeInsets.fromLTRB(
                      16, 12, 16, MediaQuery.of(ctx).padding.bottom + 12),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: _kBorder)),
                  ),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: () {
                          setModal(() {
                            tmpSupplier = null;
                            tmpStatus = 'all';
                          });
                        },
                        child: const Text('Reset',
                            style: TextStyle(
                                color: _kInkLight,
                                fontWeight: FontWeight.w600)),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () {
                          onSupplierChange(tmpSupplier);
                          onStatusChange(tmpStatus);
                          Navigator.pop(ctx);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 22, vertical: 11),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                                colors: [_kAccent, Color(0xFF6366F1)]),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.check_rounded,
                                  color: _kWhite, size: 14),
                              const SizedBox(width: 6),
                              Text(
                                totalActive > 0
                                    ? 'Apply ($totalActive)'
                                    : 'Apply Filters',
                                style: const TextStyle(
                                    color: _kWhite,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ─── Supplier Filter Field ──────────────────────────────────────────────────

class _SupplierFilterField extends StatelessWidget {
  final List<Map<String, dynamic>> suppliers;
  final Map<String, dynamic>? selected;
  final ValueChanged<Map<String, dynamic>?> onChanged;

  const _SupplierFilterField({
    required this.suppliers,
    required this.selected,
    required this.onChanged,
  });

  String _label(Map<String, dynamic> s) =>
      '${s['first_name'] ?? ''} ${s['last_name'] ?? ''}'.trim();

  @override
  Widget build(BuildContext context) {
    return Autocomplete<Map<String, dynamic>>(
      displayStringForOption: _label,
      optionsBuilder: (v) {
        if (v.text.isEmpty) return suppliers;
        final q = v.text.toLowerCase();
        return suppliers.where((s) => _label(s).toLowerCase().contains(q));
      },
      onSelected: onChanged,
      fieldViewBuilder: (context, controller, focusNode, onSubmit) {
        if (selected != null && controller.text.isEmpty) {
          controller.text = _label(selected!);
        }
        if (selected == null && controller.text.isNotEmpty) {
          controller.clear();
        }
        final bool isActive = selected != null;
        return Container(
          decoration: BoxDecoration(
            color: isActive ? _kAccentSoft : _kBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isActive ? _kAccent : _kBorder,
              width: isActive ? 1.4 : 1,
            ),
          ),
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            style: const TextStyle(
                fontSize: 13, color: _kInk, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              hintText: 'Filter by supplier…',
              hintStyle: const TextStyle(
                  fontSize: 13,
                  color: _kInkLight,
                  fontWeight: FontWeight.w400),
              prefixIcon: Container(
                margin: const EdgeInsets.all(8),
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isActive ? _kAccent : _kWhite,
                  borderRadius: BorderRadius.circular(8),
                  border: isActive ? null : Border.all(color: _kBorder),
                ),
                child: Icon(Icons.local_shipping_rounded,
                    size: 14, color: isActive ? _kWhite : _kAccent),
              ),
              suffixIcon: selected != null
                  ? GestureDetector(
                onTap: () {
                  controller.clear();
                  onChanged(null);
                },
                child: Container(
                  margin: const EdgeInsets.all(10),
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                      color: _kAccent, shape: BoxShape.circle),
                  child: const Icon(Icons.close_rounded,
                      size: 13, color: _kWhite),
                ),
              )
                  : const Icon(Icons.keyboard_arrow_down_rounded,
                  size: 20, color: _kInkLight),
              filled: false,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        );
      },
      optionsViewBuilder: (context, onSelect, options) {
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220, minWidth: 260),
              child: Container(
                decoration: BoxDecoration(
                  color: _kWhite,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kBorder),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListView.separated(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  itemCount: options.length,
                  separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: _kBorder),
                  itemBuilder: (_, i) {
                    final s = options.elementAt(i);
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.local_shipping_outlined,
                          size: 16, color: _kAccent),
                      title: Text(_label(s),
                          style: const TextStyle(
                              fontSize: 13,
                              color: _kInk,
                              fontWeight: FontWeight.w600)),
                      onTap: () => onSelect(s),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final String value;
  final bool selected;
  final ValueChanged<String> onTap;
  final Color color;

  const _FilterChip({
    required this.label,
    required this.value,
    required this.selected,
    required this.onTap,
    this.color = _kAccent,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onTap(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.12) : _kBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? color : _kBorder),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected ? color : _kInkLight,
          ),
        ),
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
                    child: const Icon(Icons.local_shipping_rounded,
                        size: 19, color: _kAccent),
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
                                    color: _kInk),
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
                                  color: _kInkLight),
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
                                color: _kInfo),
                            if (group.pendingCount > 0)
                              _MiniBadge(
                                  label: '${group.pendingCount} pending',
                                  color: _kWarning),
                            if (group.blockedCount > 0)
                              _MiniBadge(
                                  label: '${group.blockedCount} QC Required',
                                  color: _kDanger),
                            if (group.approvedCount > 0)
                              _MiniBadge(
                                  label: '${group.approvedCount} approved',
                                  color: _kSuccess),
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
                      approving:
                      approvingIds.contains(group.items[i].purchaseId),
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
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color),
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
              color: isPending
                  ? (item.qcMissing
                  ? _kDanger.withOpacity(0.35)
                  : _kWarning.withOpacity(0.4))
                  : _kBorder,
              width: isPending ? 1.2 : 1),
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
                              color: _kInk),
                        ),
                        TextSpan(
                          text: ' . ${item.productCategoryName}',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: _kInkLight),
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
                        good: item.hasQc),
                    const SizedBox(width: 8),
                    _StatusIcon(
                        tooltip: item.isApproved ? 'Approved' : 'Pending',
                        baseIcon: Icons.verified_user_rounded,
                        good: item.isApproved),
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
                      child:
                      _InfoCell(label: 'Can', value: item.milkCanName.isEmpty ? '—' : item.milkCanName)),
                  Expanded(
                      child: _InfoCell(
                          label: 'Gross Wt',
                          value: item.milkGrossWeight.toStringAsFixed(2))),
                  Expanded(
                      child: _InfoCell(
                          label: 'Milk Qty',
                          value:
                          '${item.milkQty.toStringAsFixed(2)} ${item.unitName}')),
                  Expanded(
                      child: _InfoCell(
                          label: 'Sample Box',
                          value: item.sampleBoxNumber.isEmpty
                              ? '—'
                              : item.sampleBoxNumber)),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                      child: _InfoCell(
                          label: 'Degree', value: item.degree.toStringAsFixed(1))),
                  Expanded(
                      child:
                      _InfoCell(label: 'Fat', value: item.fat.toStringAsFixed(1))),
                  Expanded(
                      child:
                      _InfoCell(label: 'SNF', value: item.snf.toStringAsFixed(1))),
                  Expanded(
                      child: _InfoCell(
                          label: 'Water %',
                          value: item.waterContent.toStringAsFixed(1))),
                  Expanded(
                      child:
                      _InfoCell(label: 'CLR', value: item.clr.toStringAsFixed(1))),
                ],
              ),
            ] else
              Row(
                children: [
                  Expanded(
                      child: _InfoCell(
                          label: 'Qty',
                          value:
                          '${item.itemQty.toStringAsFixed(2)} ${item.unitName}')),
                  Expanded(
                      child: _InfoCell(
                          label: 'Rate', value: _formatAmount(item.itemRate))),
                  Expanded(
                      child: _InfoCell(
                          label: 'Amount',
                          value: _formatAmount(item.itemPurchasePrice))),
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
                    onTap: () =>
                        onViewImage(item, item.imageOneName, 'Purchase Image'),
                    overlayEntries:
                    item.isMilk ? _milkOverlayEntries(item) : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: item.hasQc
                      ? _ImageThumb(
                    label: 'QC Image',
                    imageName: item.qcImageName,
                    onTap: () =>
                        onViewImage(item, item.qcImageName, 'QC Image'),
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
                    const Icon(Icons.access_time_rounded,
                        size: 12, color: _kInkLight),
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
                      Icon(Icons.info_outline_rounded,
                          size: 13, color: _kInkLight),
                      SizedBox(width: 4),
                      Text(
                        'Info',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _kInkLight),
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
        Text(label,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 10, color: _kInkLight, fontWeight: FontWeight.w500)),
        const SizedBox(height: 2),
        Text(
          value,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 12, color: _kInk, fontWeight: FontWeight.w600),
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
              fontSize: 10, color: _kInkLight, fontWeight: FontWeight.w500),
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
                Text('QC Required',
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: _kDanger)),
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
Widget _milkReadingChip(String label, String value,
    {double labelSize = 8.5, double valueSize = 10}) {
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
        children:
        entries.map((e) => _milkReadingChip(e.key, e.value)).toList(),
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
            children: _milkOverlayEntries(item)
                .map((e) => _milkReadingChip(e.key, e.value,
                labelSize: 13, valueSize: 16))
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
                fontSize: 10, color: _kInkLight, fontWeight: FontWeight.w500),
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
    child: const Icon(Icons.image_not_supported_outlined,
        size: 20, color: _kInkLight),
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
    _index = widget.images.isEmpty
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
    _pageCtrl.animateToPage(i,
        duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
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
                  child: Icon(Icons.image_not_supported_outlined,
                      size: 40, color: _kInkLight))
            else
              PageView.builder(
                controller: _pageCtrl,
                itemCount: images.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (_, i) => Padding(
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
                      padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
                            fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (hasImages)
                    GestureDetector(
                      onTap: () => _downloadImageUrl(
                          ApiService.purchaseImageProxyUrl(current.value)),
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(Icons.download_rounded,
                            color: _kWhite, size: 18),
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
                      child: const Icon(Icons.close_rounded,
                          color: _kWhite, size: 18),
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
                          color: Colors.black54, shape: BoxShape.circle),
                      child: const Icon(Icons.chevron_left_rounded,
                          color: _kWhite, size: 26),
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
                          color: Colors.black54, shape: BoxShape.circle),
                      child: const Icon(Icons.chevron_right_rounded,
                          color: _kWhite, size: 26),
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
                  if (_onLastImage && canApprove)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: item.qcMissing
                          ? Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: _kDanger.withOpacity(0.85),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.warning_rounded,
                                size: 16, color: _kWhite),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'A QC image is required before this can be approved.',
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _kWhite),
                              ),
                            ),
                          ],
                        ),
                      )
                          : SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _approving ? null : _handleApprove,
                          icon: _approving
                              ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: _kWhite),
                          )
                              : const Icon(Icons.check_rounded,
                              size: 18, color: _kWhite),
                          label: Text(
                            _approving ? 'Approving…' : 'Approve',
                            style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: _kWhite),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _kAccent,
                            elevation: 3,
                            padding:
                            const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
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

  const _ApproverInfoSheet({
    required this.item,
    required this.onViewImage,
  });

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
    final billOrQcImages = billImages.isNotEmpty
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
                            color: _kInk),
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
                          '${item.supplierName} • ${_shortSupplierId(item.supplierId)}'),
                      const SizedBox(height: 10),

                      _InfoRow(
                        label: 'Purchase ID',
                        value: item.purchaseId,
                      ),
                      const SizedBox(height: 10),

                      _InfoGrid(entries: [
                        MapEntry('Category', item.productCategoryName),
                        MapEntry('Date / Session',
                            '${item.purchaseDate} • ${item.purchaseNoon}'),
                        MapEntry(
                            'Approval', item.isApproved ? 'Approved' : 'Pending'),
                        MapEntry(
                            'QC Status', item.hasQc ? 'QC Done' : 'QC Required'),
                        if (item.isMilk) ...[
                          MapEntry('Milk Can',
                              item.milkCanName.isEmpty ? '—' : item.milkCanName),
                          MapEntry('Gross Weight',
                              item.milkGrossWeight.toStringAsFixed(2)),
                          MapEntry('Milk Qty',
                              '${item.milkQty.toStringAsFixed(2)} ${item.unitName}'),
                          MapEntry('Degree', item.degree.toStringAsFixed(1)),
                          MapEntry('Fat', item.fat.toStringAsFixed(1)),
                          MapEntry('SNF', item.snf.toStringAsFixed(1)),
                          MapEntry('Water %', item.waterContent.toStringAsFixed(1)),
                          MapEntry('CLR', item.clr.toStringAsFixed(1)),
                        ] else ...[
                          MapEntry('Qty',
                              '${item.itemQty.toStringAsFixed(2)} ${item.unitName}'),
                          MapEntry('Rate', _formatAmount(item.itemRate)),
                          MapEntry(
                              'Amount', _formatAmount(item.itemPurchasePrice)),
                        ],
                        MapEntry('Created', _formatDateTime(item.createdAt)),
                      ]),

                      const SizedBox(height: 16),
                      const Divider(height: 1, color: _kBorder),
                      const SizedBox(height: 16),

                      // ── Audit Trail: Staff / QC / Approval ──
                      const Text(
                        'Tracking',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _kInk),
                      ),
                      const SizedBox(height: 10),

                      // Added By
                      _AuditTrailRow(
                        icon: Icons.person_add_rounded,
                        iconColor: _kInfo,
                        label: 'Purchased By',
                        name: item.staffName.isNotEmpty ? item.staffName : '—',
                        id: item.staffId.isNotEmpty ? _idTail(item.staffId) : '',
                        timestamp: item.createdAt.isNotEmpty ? _formatDateTime(item.createdAt) : '—',
                      ),

                      // QC Updated By
                      if (item.qcUpdatedName.isNotEmpty || item.qcUpdatedId.isNotEmpty)
                        _AuditTrailRow(
                          icon: Icons.science_rounded,
                          iconColor: _kInfo,
                          label: 'QC Checked By',
                          name: item.qcUpdatedName.isNotEmpty ? item.qcUpdatedName : '—',
                          id: item.qcUpdatedId.isNotEmpty ? _idTail(item.qcUpdatedId) : '',
                          timestamp: item.qcUpdatedAt.isNotEmpty ? _formatDateTime(item.qcUpdatedAt) : '—',
                        ),

                      // Approved By
                      if (item.approvalName.isNotEmpty || item.approvalId.isNotEmpty)
                        _AuditTrailRow(
                          icon: Icons.verified_user_rounded,
                          iconColor: _kSuccess,
                          label: 'Approved By',
                          name: item.approvalName.isNotEmpty ? item.approvalName : '—',
                          id: item.approvalId.isNotEmpty ? _idTail(item.approvalId) : '',
                          timestamp: item.approvalAt.isNotEmpty ? _formatDateTime(item.approvalAt) : '—',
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
                                onViewImage: (imageName, label) =>
                                    onViewImage(item, imageName, label),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _ImageColumn(
                                title: billImages.isNotEmpty
                                    ? 'Bill Image'
                                    : 'QC Image',
                                entries: billOrQcImages,
                                onViewImage: (imageName, label) =>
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
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: _kInkLight),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _kInk),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (id.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      Text(
                        id,
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: _kInkLight),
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
            child: Text(label,
                style: const TextStyle(fontSize: 12, color: _kInkLight)),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w600, color: _kInk),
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
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _InfoField(label: first.key, value: first.value)),
            const SizedBox(width: 16),
            Expanded(
              child: second != null
                  ? _InfoField(label: second.key, value: second.value)
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: rows,
    );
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
              fontSize: 13, fontWeight: FontWeight.w700, color: _kInk),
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
          Text(title,
              style: const TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: _kInk)),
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
              child: Icon(Icons.image_not_supported_outlined,
                  size: 22, color: _kInkLight),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: _kInk)),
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
                  backgroundColor: _kAccent, foregroundColor: _kWhite, elevation: 0),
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
                fontSize: 14, color: _kInkLight, fontWeight: FontWeight.w600),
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