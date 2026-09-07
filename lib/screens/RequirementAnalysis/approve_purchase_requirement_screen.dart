// lib/screens/Procurement/approve_purchase_requirement_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../PreOrders/preorders_list_screen.dart'
    show PreOrderCustomerGroup, PreOrderProductGroup;
import '../PreOrders/preorder_customer_detail_screen.dart';

/// Converts a raw exception into a short, human-friendly message.
String _friendlyError(Object e) {
  var msg = e.toString().replaceFirst('Exception: ', '').trim();
  return msg.isEmpty ? 'Something went wrong. Please try again.' : msg;
}

// ── Shared picker theming — white background, blue (0xFF3B6FFF) selection —
//    used by every showDatePicker()/showTimePicker() call in this file.
//    Top-level (not class methods) so every StatefulWidget/State class here
//    can reuse them without duplicating the theme.
const Color _pickerAccent = Color(0xFF3B6FFF);
const Color _pickerWhite = Color(0xFFFFFFFF);
const Color _pickerInk = Color(0xFF111318);
const Color _pickerInkLight = Color(0xFF6B7280);
const Color _pickerSurface = Color(0xFFF2F4FA);
const Color _pickerBorder = Color(0xFFE4E8F0);

Widget _datePickerThemeWrap(BuildContext dctx, Widget? child) {
  return Theme(
    data: Theme.of(dctx).copyWith(
      colorScheme: Theme.of(dctx).colorScheme.copyWith(
        primary: _pickerAccent,
        onPrimary: _pickerWhite,
        surface: _pickerWhite,
        onSurface: _pickerInk,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: _pickerWhite,
        headerBackgroundColor: _pickerWhite,
        headerForegroundColor: _pickerInk,
        todayForegroundColor: MaterialStateColor.resolveWith(
          (states) =>
              states.contains(MaterialState.selected)
                  ? _pickerWhite
                  : _pickerAccent,
        ),
        todayBackgroundColor: MaterialStateColor.resolveWith(
          (states) =>
              states.contains(MaterialState.selected)
                  ? _pickerAccent
                  : Colors.transparent,
        ),
        todayBorder: const BorderSide(color: _pickerAccent),
        dayForegroundColor: MaterialStateColor.resolveWith(
          (states) =>
              states.contains(MaterialState.selected)
                  ? _pickerWhite
                  : _pickerInk,
        ),
        dayBackgroundColor: MaterialStateColor.resolveWith(
          (states) =>
              states.contains(MaterialState.selected)
                  ? _pickerAccent
                  : Colors.transparent,
        ),
        dayOverlayColor: MaterialStateColor.resolveWith(
          (states) => _pickerAccent.withOpacity(0.08),
        ),
        yearForegroundColor: MaterialStateColor.resolveWith(
          (states) =>
              states.contains(MaterialState.selected)
                  ? _pickerWhite
                  : _pickerInk,
        ),
        yearBackgroundColor: MaterialStateColor.resolveWith(
          (states) =>
              states.contains(MaterialState.selected)
                  ? _pickerAccent
                  : Colors.transparent,
        ),
        confirmButtonStyle: TextButton.styleFrom(
          foregroundColor: _pickerAccent,
        ),
        cancelButtonStyle: TextButton.styleFrom(
          foregroundColor: _pickerInkLight,
        ),
      ),
    ),
    child: child!,
  );
}

Widget _timePickerThemeWrap(BuildContext tctx, Widget? child) {
  return Theme(
    data: Theme.of(tctx).copyWith(
      colorScheme: Theme.of(tctx).colorScheme.copyWith(
        primary: _pickerAccent,
        onPrimary: _pickerWhite,
        surface: _pickerWhite,
        onSurface: _pickerInk,
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: _pickerWhite,
        dialBackgroundColor: _pickerWhite,
        dialHandColor: _pickerAccent,
        dialTextColor: MaterialStateColor.resolveWith(
          (states) =>
              states.contains(MaterialState.selected)
                  ? _pickerWhite
                  : _pickerInk,
        ),
        hourMinuteColor: MaterialStateColor.resolveWith(
          (states) =>
              states.contains(MaterialState.selected)
                  ? _pickerAccent
                  : _pickerSurface,
        ),
        hourMinuteTextColor: MaterialStateColor.resolveWith(
          (states) =>
              states.contains(MaterialState.selected)
                  ? _pickerWhite
                  : _pickerInk,
        ),
        dayPeriodColor: MaterialStateColor.resolveWith(
          (states) =>
              states.contains(MaterialState.selected)
                  ? _pickerAccent.withOpacity(0.12)
                  : Colors.transparent,
        ),
        dayPeriodTextColor: MaterialStateColor.resolveWith(
          (states) =>
              states.contains(MaterialState.selected)
                  ? _pickerAccent
                  : _pickerInkLight,
        ),
        dayPeriodBorderSide: const BorderSide(color: _pickerBorder),
        entryModeIconColor: _pickerAccent,
        helpTextStyle: const TextStyle(
          color: _pickerInkLight,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    child: child!,
  );
}

/// One row from get_purchase_requirement's `data.purchase_requirements[]`.
class PurchaseRequirementItem {
  final Map<String, dynamic> raw;

  PurchaseRequirementItem(this.raw);

  String get purReqId => (raw['pur_req_id'] ?? '').toString();
  String get productCategoryId => (raw['product_category_id'] ?? '').toString();
  String get productCategoryName =>
      (raw['product_category_name'] ?? '').toString();
  String get qsProductId => (raw['qs_product_id'] ?? '').toString();
  String get qsProductName => (raw['qs_product_name'] ?? '').toString();
  double get requiredQty => double.tryParse('${raw['required_qty'] ?? 0}') ?? 0;
  double? get approvedQty =>
      raw['approved_qty'] == null
          ? null
          : double.tryParse('${raw['approved_qty']}');
  String get createdAt => (raw['created_at'] ?? '').toString();
  bool get isApproved => '${raw['is_approved']}' == '1';
  bool get purchaseCompleted => '${raw['purchase_completed']}' == '1';
  String get assignedPurchasePersonId =>
      (raw['assigned_purchase_person_id'] ?? '').toString();
  String get assignedPurchasedPersonName =>
      (raw['assigned_purchased_person_name'] ?? '').toString();
  String get purchaseDate => (raw['purchase_date'] ?? '').toString();
  // Purchase window for that date — HH:MM:SS from the server, or '' if unset.
  String get startTime => (raw['start_time'] ?? '').toString();
  String get endTime => (raw['end_time'] ?? '').toString();
  bool get hasPurchaseWindow => startTime.isNotEmpty || endTime.isNotEmpty;

  Map<String, dynamic> get preorderSummary =>
      (raw['preorder_summary'] as Map?)?.cast<String, dynamic>() ?? const {};
  List<Map<String, dynamic>> get preorders =>
      (raw['preorders'] as List? ?? const [])
          .map((e) => (e as Map).cast<String, dynamic>())
          .toList();
  int get preorderCount =>
      int.tryParse('${preorderSummary['total_preorders'] ?? 0}') ?? 0;

  String get notes => (raw['notes'] ?? '').toString();

  // Manual cluster already assigned to this requirement (e.g. by
  // create_purchase_requirement). Used to pre-select the cluster dropdown
  // when the Approve sheet opens.
  String get deliveryClusterId => (raw['delivery_cluster_id'] ?? '').toString();
  String get deliveryClusterName =>
      (raw['delivery_cluster_name'] ?? '').toString();

  // ── Raised → Approved → Completed tracking (from `tracking` in the API
  // response) — used by the product-icon tap to show the full history:
  // who raised it, who approved it (and at what rate/price/supplier), and
  // who ultimately completed the purchase (and at what rate/price/supplier).
  Map<String, dynamic> get tracking =>
      (raw['tracking'] as Map?)?.cast<String, dynamic>() ?? const {};

  List<Map<String, dynamic>> get trackingTimeline =>
      (tracking['timeline'] as List? ?? const [])
          .map((e) => (e as Map).cast<String, dynamic>())
          .toList();

  Map<String, dynamic>? get raisedStage =>
      (tracking['raised'] as Map?)?.cast<String, dynamic>();
  Map<String, dynamic>? get approvedStage =>
      (tracking['approved'] as Map?)?.cast<String, dynamic>();
  Map<String, dynamic>? get completedStage =>
      (tracking['completed'] as Map?)?.cast<String, dynamic>();

  Map<String, dynamic> get requirementSummary =>
      (raw['requirement_summary'] as Map?)?.cast<String, dynamic>() ?? const {};

  /// The log in `notes` is a pipe-delimited history
  String get latestNote {
    if (notes.isEmpty) return '';
    final segments = notes.split('|').map((s) => s.trim()).toList();
    for (final seg in segments.reversed) {
      if (seg.startsWith('Notes:')) {
        final n = seg.substring('Notes:'.length).trim();
        if (n.isNotEmpty) return n;
      }
    }
    return notes;
  }
}

/// Summary counts for the filter results
class RequirementsSummary {
  final int all;
  final int pending;
  final int approved;
  final int completed;

  RequirementsSummary({
    required this.all,
    required this.pending,
    required this.approved,
    required this.completed,
  });

  factory RequirementsSummary.empty() =>
      RequirementsSummary(all: 0, pending: 0, approved: 0, completed: 0);
}

class ApprovePurchaseRequirementScreen extends StatefulWidget {
  const ApprovePurchaseRequirementScreen({super.key});

  @override
  State<ApprovePurchaseRequirementScreen> createState() =>
      _ApprovePurchaseRequirementScreenState();
}

class _ApprovePurchaseRequirementScreenState
    extends State<ApprovePurchaseRequirementScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Procurement';

  @override
  String getAnalyticsPageName() => 'ApprovePurchaseRequirement';

  // ── Palette (blue theme) ──
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);
  static const List<Color> _gradient = [_accent, _accentDeep];

  final ApiService _api = ApiService();

  bool _loading = false;
  String? _loadError;
  List<PurchaseRequirementItem> _requirements = [];
  RequirementsSummary _summary = RequirementsSummary.empty();

  // Filters
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();
  String _statusFilter = 'all';
  final TextEditingController _productSearchCtrl = TextEditingController();

  // Structured category / product filters
  String _filterCategoryId = '';
  String _filterProductId = '';
  String _filterProductName = '';
  List<Map<String, dynamic>> _categoryList = [];
  List<Map<String, dynamic>> _productList = [];
  bool _filterDataLoading = false;
  final TextEditingController _productFilterCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadFilterData();
    _loadRequirements();
  }

  @override
  void dispose() {
    _productSearchCtrl.dispose();
    _productFilterCtrl.dispose();
    super.dispose();
  }

  /// Load category and product filter data
  Future<void> _loadFilterData() async {
    if (_filterDataLoading) return;
    if (mounted) setState(() => _filterDataLoading = true);

    try {
      final catRes = await _api.callApi(
        requestTag: 'get_product_category_list',
        vcon: {},
        requireAuth: true,
      );
      final catContent = catRes['content'] as Map<String, dynamic>? ?? {};
      final catRaw =
          catContent['product_category'] ??
          catContent['categories'] ??
          catContent['category_list'] ??
          catContent['data'] ??
          [];

      final prodRes = await _api.callApi(
        requestTag: 'get_product_category',
        vcon: {'per_page': 500},
        requireAuth: true,
      );
      final prodContent = prodRes['content'] as Map<String, dynamic>? ?? {};
      final prodRaw =
          prodContent['products'] ??
          prodContent['product_list'] ??
          prodContent['data'] ??
          [];

      if (mounted) {
        setState(() {
          _categoryList =
              (catRaw is List)
                  ? catRaw
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList()
                  : [];
          _productList =
              (prodRaw is List)
                  ? prodRaw
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList()
                  : [];
          _filterDataLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _filterDataLoading = false);
    }
  }

  String _categoryId(Map<String, dynamic> c) =>
      (c['product_category_id'] ?? c['category_id'] ?? c['id'])?.toString() ??
      '';
  String _categoryName(Map<String, dynamic> c) =>
      (c['product_category_name'] ?? c['category_name'] ?? c['name'])
          ?.toString() ??
      '';
  String _productId(Map<String, dynamic> p) =>
      (p['qs_product_id'] ?? p['product_id'] ?? p['id'])?.toString() ?? '';
  String _productName(Map<String, dynamic> p) =>
      (p['product_name'] ?? p['qs_product_name'] ?? p['name'])?.toString() ??
      '';

  List<Map<String, dynamic>> get _productsInSelectedCategory =>
      _filterCategoryId.isEmpty
          ? _productList
          : _productList.where((p) {
            final cid =
                (p['product_category_id'] ?? p['category_id'])?.toString() ??
                '';
            return cid == _filterCategoryId;
          }).toList();

  Future<void> _loadRequirements() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      final vcon = <String, dynamic>{
        'from_date': _dbDate(_fromDate),
        'to_date': _dbDate(_toDate),
      };

      // Status filter
      if (_statusFilter == 'approved') {
        vcon['is_approved'] = 1;
      } else if (_statusFilter == 'pending') {
        vcon['is_approved'] = 0;
      }
      if (_statusFilter == 'completed') {
        vcon['purchase_completed'] = 1;
      }

      if (_filterCategoryId.isNotEmpty) {
        vcon['category_id'] = _filterCategoryId;
      }
      if (_filterProductId.isNotEmpty) {
        vcon['product_id'] = _filterProductId;
      }

      final search = _productSearchCtrl.text.trim();
      if (search.isNotEmpty) {
        vcon['product_name'] = search;
      }

      final content = await _api.getPurchaseRequirements(vcon);
      if (content['error'] == true) {
        throw Exception(content['message'] ?? 'Failed to load requirements');
      }

      final list =
          (content['data']?['purchase_requirements'] as List? ?? [])
              .map(
                (e) =>
                    PurchaseRequirementItem((e as Map).cast<String, dynamic>()),
              )
              .toList();

      // Calculate summary
      int allCount = list.length;
      int approvedCount = list.where((r) => r.isApproved).length;
      int completedCount = list.where((r) => r.purchaseCompleted).length;
      int pendingCount =
          list.where((r) => !r.isApproved && !r.purchaseCompleted).length;

      if (!mounted) return;
      setState(() {
        _requirements = list;
        _summary = RequirementsSummary(
          all: allCount,
          pending: pendingCount,
          approved: approvedCount,
          completed: completedCount,
        );
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = _friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _dbDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _displayDate(DateTime d) {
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
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  String _displayDateTime(String raw) {
    if (raw.isEmpty) return 'N/A';
    final d = DateTime.tryParse(raw);
    if (d == null) return raw;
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
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${months[d.month - 1]} ${d.year} $hh:$mm';
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final initial = isFrom ? _fromDate : _toDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (dctx, child) => _datePickerThemeWrap(dctx, child),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _fromDate = picked;
      } else {
        _toDate = picked;
      }
    });
    _loadRequirements();
  }

  void _stepDate(bool isFrom, bool forward) {
    HapticFeedback.selectionClick();
    setState(() {
      if (isFrom) {
        _fromDate =
            forward
                ? _fromDate.add(const Duration(days: 1))
                : _fromDate.subtract(const Duration(days: 1));
        if (_toDate.isBefore(_fromDate)) _toDate = _fromDate;
      } else {
        _toDate =
            forward
                ? _toDate.add(const Duration(days: 1))
                : _toDate.subtract(const Duration(days: 1));
        if (_fromDate.isAfter(_toDate)) _fromDate = _toDate;
      }
    });
    _loadRequirements();
  }

  void _showFilterSheet() {
    HapticFeedback.lightImpact();
    if (_categoryList.isEmpty && _productList.isEmpty) {
      _loadFilterData();
    }

    String tmpStatus = _statusFilter;
    String tmpCategory = _filterCategoryId;
    String tmpProduct = _filterProductId;
    String activeTab = 'status';
    String searchQuery = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              if (!_filterDataLoading &&
                  _categoryList.isEmpty &&
                  _productList.isEmpty) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _loadFilterData();
                  if (ctx.mounted) setModal(() {});
                });
              }

              List<Map<String, dynamic>> productsInTmpCategory =
                  tmpCategory.isEmpty
                      ? _productList
                      : _productList.where((p) {
                        final cid =
                            (p['product_category_id'] ?? p['category_id'])
                                ?.toString() ??
                            '';
                        return cid == tmpCategory;
                      }).toList();

              // ── Single-select row (Status / Category / Product options) ──
              Widget selectTile(
                String label,
                String value,
                String current,
                ValueChanged<String> onSelect,
              ) {
                final active = current == value;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelect(value);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: active ? const Color(0xFFEFF6FF) : _white,
                      border: Border(
                        bottom: const BorderSide(color: Color(0xFFF3F4F6)),
                        left: BorderSide(
                          color: active ? _accent : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  active ? FontWeight.w600 : FontWeight.w400,
                              color: active ? _accent : _ink,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (active)
                          Container(
                            width: 18,
                            height: 18,
                            decoration: const BoxDecoration(
                              color: _accent,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              color: _white,
                              size: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              Widget searchBar(ValueChanged<String> onChanged) => Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: TextField(
                  onChanged: onChanged,
                  style: const TextStyle(fontSize: 13, color: _ink),
                  decoration: InputDecoration(
                    hintText: 'Search…',
                    hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: _inkLight,
                      size: 16,
                    ),
                    filled: true,
                    fillColor: _surface,
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _accent, width: 1.5),
                    ),
                  ),
                ),
              );

              Widget emptyFilterState(String msg) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    msg,
                    style: const TextStyle(fontSize: 13, color: _inkLight),
                  ),
                ),
              );

              int tabCount(String tab) {
                switch (tab) {
                  case 'status':
                    return tmpStatus != 'all' ? 1 : 0;
                  case 'category':
                    return tmpCategory.isNotEmpty ? 1 : 0;
                  case 'product':
                    return tmpProduct.isNotEmpty ? 1 : 0;
                  default:
                    return 0;
                }
              }

              // ── Left-hand vertical tab button ──
              Widget tabButton(String tab, String label) {
                final isActive = activeTab == tab;
                final count = tabCount(tab);
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setModal(() {
                      activeTab = tab;
                      searchQuery = '';
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: isActive ? _accent : Colors.transparent,
                      border: const Border(
                        bottom: BorderSide(color: Color(0xFFF3F4F6)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  isActive ? FontWeight.w700 : FontWeight.w500,
                              color: isActive ? _white : _ink,
                            ),
                          ),
                        ),
                        if (count > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isActive ? _white : _accent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: isActive ? _accent : _white,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              Widget buildRightPanel() {
                switch (activeTab) {
                  case 'status':
                    const labels = {
                      'all': 'All',
                      'pending': 'Pending',
                      'approved': 'Approved',
                      'completed': 'Completed',
                    };
                    return ListView(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children:
                          labels.entries.map((e) {
                            return selectTile(
                              e.value,
                              e.key,
                              tmpStatus,
                              (v) => setModal(() => tmpStatus = v),
                            );
                          }).toList(),
                    );

                  case 'category':
                    final filtered =
                        _categoryList
                            .where(
                              (c) =>
                                  searchQuery.isEmpty ||
                                  _categoryName(c).toLowerCase().contains(
                                    searchQuery.toLowerCase(),
                                  ),
                            )
                            .toList();
                    return Column(
                      children: [
                        searchBar((v) => setModal(() => searchQuery = v)),
                        Expanded(
                          child:
                              _filterDataLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(
                                      color: _accent,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : ListView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    children: [
                                      if (searchQuery.isEmpty)
                                        selectTile(
                                          'All Categories',
                                          '',
                                          tmpCategory,
                                          (v) =>
                                              setModal(() => tmpCategory = v),
                                        ),
                                      if (filtered.isEmpty &&
                                          searchQuery.isNotEmpty)
                                        emptyFilterState('No categories found')
                                      else
                                        ...filtered.map((c) {
                                          final id = _categoryId(c);
                                          return selectTile(
                                            _categoryName(c),
                                            id,
                                            tmpCategory,
                                            (v) =>
                                                setModal(() => tmpCategory = v),
                                          );
                                        }),
                                    ],
                                  ),
                        ),
                      ],
                    );

                  case 'product':
                    final base =
                        tmpCategory.isEmpty
                            ? _productList
                            : productsInTmpCategory;
                    final filtered =
                        base
                            .where(
                              (p) =>
                                  searchQuery.isEmpty ||
                                  _productName(p).toLowerCase().contains(
                                    searchQuery.toLowerCase(),
                                  ),
                            )
                            .toList();
                    return Column(
                      children: [
                        searchBar((v) => setModal(() => searchQuery = v)),
                        Expanded(
                          child:
                              _filterDataLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(
                                      color: _accent,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : ListView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    children: [
                                      if (searchQuery.isEmpty)
                                        selectTile(
                                          'All Products',
                                          '',
                                          tmpProduct,
                                          (v) => setModal(() => tmpProduct = v),
                                        ),
                                      if (filtered.isEmpty &&
                                          searchQuery.isNotEmpty)
                                        emptyFilterState('No products found')
                                      else
                                        ...filtered.map((p) {
                                          final id = _productId(p);
                                          return selectTile(
                                            _productName(p),
                                            id,
                                            tmpProduct,
                                            (v) =>
                                                setModal(() => tmpProduct = v),
                                          );
                                        }),
                                    ],
                                  ),
                        ),
                      ],
                    );

                  default:
                    return const SizedBox.shrink();
                }
              }

              final totalActive =
                  tabCount('status') +
                  tabCount('category') +
                  tabCount('product');

              return DraggableScrollableSheet(
                initialChildSize: 0.75,
                minChildSize: 0.5,
                maxChildSize: 0.92,
                expand: false,
                builder:
                    (_, __) => Container(
                      decoration: const BoxDecoration(
                        color: _white,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(20),
                        ),
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
                            child: Row(
                              children: [
                                const Text(
                                  'Filters',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                ),
                                const Spacer(),
                                GestureDetector(
                                  onTap: () => Navigator.pop(ctx),
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: _surface,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: _ink,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1, color: _border),
                          Expanded(
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 118,
                                  child: ListView(
                                    children: [
                                      tabButton('status', 'Status'),
                                      tabButton('category', 'Category'),
                                      tabButton('product', 'Product'),
                                    ],
                                  ),
                                ),
                                Container(width: 1, color: _border),
                                Expanded(child: buildRightPanel()),
                              ],
                            ),
                          ),

                          // ── Action buttons
                          Container(
                            padding: EdgeInsets.fromLTRB(
                              16,
                              12,
                              16,
                              MediaQuery.of(ctx).padding.bottom + 12,
                            ),
                            decoration: const BoxDecoration(
                              border: Border(top: BorderSide(color: _border)),
                            ),
                            child: Row(
                              children: [
                                TextButton(
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    setModal(() {
                                      tmpStatus = 'all';
                                      tmpCategory = '';
                                      tmpProduct = '';
                                    });
                                  },
                                  child: const Text(
                                    'Clear all',
                                    style: TextStyle(
                                      color: _inkLight,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                GestureDetector(
                                  onTap: () {
                                    HapticFeedback.lightImpact();
                                    setState(() {
                                      _statusFilter = tmpStatus;
                                      _filterCategoryId = tmpCategory;
                                      _filterProductId = tmpProduct;
                                      _productSearchCtrl.clear();
                                    });
                                    Navigator.pop(context);
                                    _loadRequirements();
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 24,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [_accent, _accentDeep],
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.check_rounded,
                                          color: _white,
                                          size: 14,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          totalActive > 0
                                              ? 'Apply ($totalActive)'
                                              : 'Apply Filters',
                                          style: const TextStyle(
                                            color: _white,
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
                        ],
                      ),
                    ),
              );
            },
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
          onPressed: () => Navigator.pop(context),
          padding: EdgeInsets.zero,
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: _gradient,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.playlist_add_check_rounded,
                size: 18,
                color: _white,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'Purchase Requirement',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _border),
        ),
      ),
      body: Column(
        children: [_filterBar(), _summaryCards(), Expanded(child: _body())],
      ),
    );
  }

  // ── Filter Bar: date range + search + advanced filter ──
  // (matches Requirement Analysis / PreOrders list screens)
  Widget _filterBar() {
    int activeFilterCount = 0;
    if (_productSearchCtrl.text.trim().isNotEmpty) activeFilterCount++;
    if (_statusFilter != 'all') activeFilterCount++;
    if (_filterCategoryId.isNotEmpty) activeFilterCount++;
    if (_filterProductId.isNotEmpty) activeFilterCount++;

    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _datePickerChip(
                  _fromDate,
                  () => _pickDate(isFrom: true),
                  isFrom: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _datePickerChip(
                  _toDate,
                  () => _pickDate(isFrom: false),
                  isFrom: false,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _productSearchCtrl,
                  style: const TextStyle(fontSize: 13, color: _ink),
                  decoration: InputDecoration(
                    hintText: 'Search product...',
                    hintStyle: const TextStyle(fontSize: 13, color: _inkLight),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: _inkLight,
                    ),
                    suffixIcon:
                        _productSearchCtrl.text.isNotEmpty
                            ? IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: _inkLight,
                              ),
                              onPressed: () {
                                _productSearchCtrl.clear();
                                setState(() {});
                                _loadRequirements();
                              },
                            )
                            : null,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _accent),
                    ),
                    filled: true,
                    fillColor: _white,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _loadRequirements(),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _showFilterSheet,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: activeFilterCount > 0 ? _accent : _white,
                    border: Border.all(
                      color: activeFilterCount > 0 ? _accent : _border,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        color: activeFilterCount > 0 ? _white : _inkLight,
                        size: 18,
                      ),
                      if (activeFilterCount > 0)
                        Positioned(
                          right: 4,
                          top: 4,
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: const BoxDecoration(
                              color: _white,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '$activeFilterCount',
                                style: const TextStyle(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w800,
                                  color: _accent,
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
        ],
      ),
    );
  }

  // Date picker chip — chevrons + calendar icon + date value, matches
  // the PreOrders/Requirement Analysis date pickers.
  Widget _datePickerChip(
    DateTime date,
    VoidCallback onTap, {
    required bool isFrom,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () => _stepDate(isFrom, false),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              child: const Icon(
                Icons.chevron_left_rounded,
                size: 18,
                color: _accent,
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: onTap,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    size: 12,
                    color: _accent,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      _displayDate(date),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: _ink,
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          GestureDetector(
            onTap: () => _stepDate(isFrom, true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              child: const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: _accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Summary Cards (fixed row, no horizontal scroll) ──
  // Matches the summary-strip pattern used in PreOrders list / Requirement
  // Analysis screens: 4 gradient cards sharing the row width via Expanded.
  Widget _summaryCards() {
    final cards = [
      ('All', 'all', Icons.inventory_2_rounded, _summary.all),
      ('Pending', 'pending', Icons.hourglass_top_rounded, _summary.pending),
      ('Approved', 'approved', Icons.thumb_up_rounded, _summary.approved),
      (
        'Completed',
        'completed',
        Icons.check_circle_rounded,
        _summary.completed,
      ),
    ];

    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: [
          for (int i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _summaryCard(
                cards[i].$1,
                cards[i].$2,
                cards[i].$3,
                cards[i].$4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _summaryCard(String label, String key, IconData icon, int count) {
    final isActive = _statusFilter == key;
    const colors = [_accent, _accentDeep];

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _statusFilter = _statusFilter == key ? 'all' : key);
        _loadRequirements();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isActive ? colors.reversed.toList() : colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(10),
          border: isActive ? Border.all(color: _white, width: 1.5) : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: _white),
            const SizedBox(height: 4),
            Text(
              '$count',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _white,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: _white,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // ── Body (Requirements List) ──
  Widget _body() {
    if (_loading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            CircularProgressIndicator(color: _accent),
            SizedBox(height: 16),
            Text(
              'Loading requirements...',
              style: TextStyle(fontSize: 13, color: _inkLight),
            ),
          ],
        ),
      );
    }

    if (_loadError != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded, size: 32, color: _danger),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                _loadError ?? 'An error occurred',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: _ink),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _loadRequirements,
              style: ElevatedButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: _white,
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (_requirements.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.inbox_rounded, size: 48, color: _inkLighter),
            SizedBox(height: 10),
            Text(
              'No purchase requirements found',
              style: TextStyle(color: _inkLight, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadRequirements,
      color: _accent,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        itemCount: _requirements.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder:
            (context, i) => _RequirementCard(
              item: _requirements[i],
              onApprove: () => _openApproveSheet(_requirements[i]),
              onViewOrders: () => _openProductPreorders(_requirements[i]),
              onViewDetails: () => _openTrackingDetails(_requirements[i]),
              displayDateTime: _displayDateTime,
            ),
      ),
    );
  }

  // ── Orders (preorders) ──
  Future<void> _openProductPreorders(PurchaseRequirementItem item) async {
    if (item.preorderCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No orders found for this requirement')),
      );
      return;
    }

    HapticFeedback.selectionClick();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final res = await _api.callApi(
        requestTag: 'get_preorder',
        vcon: {'product_id': item.qsProductId, 'page': 1, 'per_page': 200},
        requireAuth: true,
      );

      if (!mounted) return;
      Navigator.pop(context);

      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              content['message']?.toString() ?? 'Failed to load orders',
            ),
          ),
        );
        return;
      }

      final rawUsers = content['users'] as List? ?? [];
      final customers =
          rawUsers
              .whereType<Map>()
              .map(
                (e) => PreOrderCustomerGroup.fromJson(
                  Map<String, dynamic>.from(e),
                ),
              )
              .toList();

      final productGroup = PreOrderProductGroup.fromUserGroups(
        productId: item.qsProductId,
        productName: item.qsProductName,
        productCategoryName: item.productCategoryName,
        customers: customers,
      );

      if (productGroup.allItems.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No orders found for this requirement')),
        );
        return;
      }

      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder:
              (_) => PreOrderCustomerDetailScreen(productGroup: productGroup),
        ),
      ).then((_) => _loadRequirements());
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_friendlyError(e))));
    }
  }

  // ── Approve sheet ──
  void _openApproveSheet(PurchaseRequirementItem item) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (context) => _ApproveSheet(
            item: item,
            api: _api,
            onApproved: () {
              Navigator.pop(context);
              _loadRequirements();
            },
          ),
    );
  }

  // ── Raised → Approved → Completed tracking ──
  void _openTrackingDetails(PurchaseRequirementItem item) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (context) => _TrackingDetailSheet(
            item: item,
            displayDateTime: _displayDateTime,
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// REQUIREMENT CARD (Updated with Orders count and Pending status)
// ─────────────────────────────────────────────────────────────────────────
class _RequirementCard extends StatelessWidget {
  final PurchaseRequirementItem item;
  final VoidCallback onApprove;
  final VoidCallback onViewOrders;
  final VoidCallback onViewDetails;
  final String Function(String) displayDateTime;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _preorderGreen = Color(0xFF22C55E);
  static const Color _preorderGreenDeep = Color(0xFF16A34A);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _noteBg = Color(0xFFFFF7E0);
  static const Color _noteBorder = Color(0xFFFFE29A);
  static const Color _noteText = Color(0xFF92400E);

  const _RequirementCard({
    required this.item,
    required this.onApprove,
    required this.onViewOrders,
    required this.onViewDetails,
    required this.displayDateTime,
  });

  static IconData _categoryIcon(String categoryName) {
    final c = categoryName.toLowerCase();
    if (c.contains('milk')) return Icons.local_drink_rounded;
    if (c.contains('dairy')) return Icons.icecream_rounded;
    if (c.contains('veg') || c.contains('green')) return Icons.grass_rounded;
    if (c.contains('fruit')) return Icons.apple_rounded;
    if (c.contains('non veg') ||
        c.contains('meat') ||
        c.contains('chicken') ||
        c.contains('mutton')) {
      return Icons.kebab_dining_rounded;
    }
    if (c.contains('rice') || c.contains('millet'))
      return Icons.rice_bowl_rounded;
    if (c.contains('pulse') || c.contains('spice'))
      return Icons.scatter_plot_rounded;
    if (c.contains('oil')) return Icons.water_drop_rounded;
    if (c.contains('nut')) return Icons.eco_rounded;
    if (c.contains('flour')) return Icons.bakery_dining_rounded;
    if (c.contains('chocolate')) return Icons.cake_rounded;
    if (c.contains('instant')) return Icons.ramen_dining_rounded;
    if (c.contains('package') || c.contains('essential'))
      return Icons.card_giftcard_rounded;
    if (c.contains('homemade')) return Icons.dinner_dining_rounded;
    if (c.contains('batter')) return Icons.blender_rounded;
    if (c.contains('feed')) return Icons.pets_rounded;
    return Icons.inventory_2_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final isPending = !item.isApproved && !item.purchaseCompleted;
    // is_approved stays 1 forever once a requirement is approved — it does
    // NOT flip back off when the purchase completes — so purchaseCompleted
    // must be checked first, or completed items keep showing "APPROVED".
    final statusLabel =
        item.purchaseCompleted
            ? 'COMPLETED'
            : (item.isApproved
                ? 'APPROVED'
                : (isPending ? 'PENDING' : 'APPROVED'));
    final levelColor =
        item.purchaseCompleted
            ? _accent
            : (item.isApproved ? _success : (isPending ? _warning : _success));
    final badgeBg =
        item.purchaseCompleted
            ? _accentSoft
            : (item.isApproved
                ? const Color(0xFFECFDF5)
                : const Color(0xFFFEF3C7));

    return GestureDetector(
      onTap: isPending ? onApprove : null,
      child: Container(
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _border),
          boxShadow: [
            BoxShadow(
              color: _accent.withOpacity(0.06),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onViewDetails();
                    },
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: _accentSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            _categoryIcon(item.productCategoryName),
                            size: 18,
                            color: _accent,
                          ),
                        ),
                        // Small badge hinting the icon is tappable for the
                        // full raised → approved → completed timeline.
                        Positioned(
                          right: -3,
                          bottom: -3,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: _white,
                              shape: BoxShape.circle,
                              border: Border.all(color: _border),
                            ),
                            child: const Icon(
                              Icons.info_rounded,
                              size: 11,
                              color: _accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.qsProductName,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.productCategoryName,
                          style: const TextStyle(
                            fontSize: 11,
                            color: _inkLight,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: levelColor,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(height: 1, color: _border),
              const SizedBox(height: 8),

              // ── Data Row ──
              IntrinsicHeight(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _metricCell(
                      Icons.inventory_rounded,
                      'Required',
                      item.requiredQty,
                      '',
                    ),
                    const VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: _border,
                      indent: 2,
                      endIndent: 2,
                    ),
                    _metricCell(
                      Icons.check_circle_rounded,
                      'Approved',
                      item.approvedQty ?? 0,
                      '',
                    ),
                    const VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: _border,
                      indent: 2,
                      endIndent: 2,
                    ),
                    _metricCell(
                      Icons.shopping_bag_rounded,
                      'Orders',
                      item.preorderCount.toDouble(),
                      '',
                      valueLabel: '${item.preorderCount}',
                      color: item.preorderCount > 0 ? _white : _inkLight,
                      onTap: onViewOrders,
                      asCard: item.preorderCount > 0,
                    ),
                  ],
                ),
              ),

              // ── Purchase Person / Purchase Date — simple icon + text
              // chips, side by side. (Purchase window and notes now live in
              // the Approve / Info modals instead of taking up card space.)
              if (item.assignedPurchasedPersonName.isNotEmpty ||
                  item.purchaseDate.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (item.assignedPurchasedPersonName.isNotEmpty)
                      Expanded(
                        child: _infoChip(
                          Icons.person_rounded,
                          item.assignedPurchasedPersonName,
                        ),
                      ),
                    if (item.assignedPurchasedPersonName.isNotEmpty &&
                        item.purchaseDate.isNotEmpty)
                      const SizedBox(width: 8),
                    if (item.purchaseDate.isNotEmpty)
                      Expanded(
                        child: _infoChip(
                          Icons.calendar_today_rounded,
                          _formatCardDate(item.purchaseDate),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // Small pill showing an icon + single-line value — used for Purchase
  // Person and Purchase Date on the card. Kept deliberately simple (no
  // stacked label) so the row stays compact.
  Widget _infoChip(IconData icon, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: _accentSoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: _accent),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  // "29 Jul 2026" from a yyyy-MM-dd (or full timestamp) API string; falls
  // back to the raw value if it can't be parsed.
  static String _formatCardDate(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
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
    return '${parsed.day} ${months[parsed.month - 1]} ${parsed.year}';
  }

  Widget _metricCell(
    IconData icon,
    String label,
    double value,
    String unit, {
    String? valueLabel,
    Color? color,
    VoidCallback? onTap,
    bool asCard = false,
  }) {
    final iconColor = asCard ? _white : _accent;
    final labelColor = asCard ? _white.withOpacity(0.85) : _inkLight;
    final content = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: iconColor),
        const SizedBox(height: 1),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 9,
            height: 1.1,
            color: labelColor,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            valueLabel ?? '${value.toStringAsFixed(1)} $unit',
            maxLines: 1,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: color ?? _ink,
            ),
          ),
        ),
      ],
    );

    if (onTap == null) {
      return Expanded(child: content);
    }

    // Cards that denote "tap to view" (e.g. Orders) get a compact green
    // background — same green used for the PreOrders "With Preorders" card.
    final wrapped =
        asCard
            ? Container(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 3),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_preorderGreen, _preorderGreenDeep],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(7),
              ),
              child: content,
            )
            : content;

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: wrapped,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// TRACKING DETAIL SHEET — Raised → Approved → Completed, with who did each
// step, when, and (for Approved/Completed) the supplier + rate/price.
// Opened by tapping the product icon on a requirement card.
// ─────────────────────────────────────────────────────────────────────────
String _idTail(String id, {int len = 8}) {
  if (id.isEmpty) return '—';
  return id.length <= len ? id : id.substring(id.length - len);
}

// "HH:MM:SS" (24h, from the API) -> "9:00 AM" for display.
String _formatClockTime(String raw) {
  final parts = raw.split(':');
  if (parts.length < 2) return raw;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return raw;
  final period = h >= 12 ? 'PM' : 'AM';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${m.toString().padLeft(2, '0')} $period';
}

// "9:00 AM – 12:00 PM" from two "HH:MM:SS" strings; handles either side
// being empty (open-ended window).
String _formatWindowRange(String start, String end) {
  final s = start.isNotEmpty ? _formatClockTime(start) : null;
  final e = end.isNotEmpty ? _formatClockTime(end) : null;
  if (s != null && e != null) return '$s – $e';
  if (s != null) return 'From $s';
  if (e != null) return 'Until $e';
  return '—';
}

/// Indian digit-grouped currency string, e.g. 113700 -> "₹1,13,700.00".
String _formatTrackingCurrency(num? v) {
  if (v == null) return '—';
  final isNegative = v < 0;
  final absVal = v.abs();
  final parts = absVal.toStringAsFixed(2).split('.');
  final intPart = parts[0];
  final decPart = parts[1];
  String formattedInt;
  if (intPart.length <= 3) {
    formattedInt = intPart;
  } else {
    final last3 = intPart.substring(intPart.length - 3);
    final rest = intPart.substring(0, intPart.length - 3);
    final groups = <String>[];
    for (int i = rest.length; i > 0; i -= 2) {
      final start = (i - 2) < 0 ? 0 : i - 2;
      groups.add(rest.substring(start, i));
    }
    formattedInt = '${groups.reversed.join(',')},$last3';
  }
  return '${isNegative ? '-' : ''}₹$formattedInt.$decPart';
}

class _TrackingDetailSheet extends StatelessWidget {
  final PurchaseRequirementItem item;
  final String Function(String) displayDateTime;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);

  const _TrackingDetailSheet({
    required this.item,
    required this.displayDateTime,
  });

  // Stage number -> (icon, color). 1 Raised, 2 Approved, 3 Completed.
  static const _stageIcons = {
    1: Icons.playlist_add_rounded,
    2: Icons.check_circle_rounded,
    3: Icons.local_shipping_rounded,
  };

  Color _stageColor(int stageNumber, bool isLast, bool completed) {
    if (stageNumber == 3) return completed ? _accent : _warning;
    if (stageNumber == 2) return _success;
    return _inkLight;
  }

  // Turns a raw detail key into a friendly label, or null to skip it
  // (id fields are dropped since the paired *_name field already covers it).
  static const _skipKeys = {
    'supplier_id',
    'purchased_supplier_id',
    'assigned_purchase_person_id',
    'delivery_cluster_id',
  };
  static const _labels = {
    'required_qty': 'Required Qty',
    'purchase_date': 'Purchase Date',
    'approved_qty': 'Approved Qty',
    'rate': 'Rate',
    'price': 'Price',
    'supplier_name': 'Supplier',
    'purchased_qty': 'Purchased Qty',
    'purchased_rate': 'Purchased Rate',
    'purchased_price': 'Purchased Price',
    'purchased_supplier_name': 'Purchased From',
    'assigned_purchased_person_name': 'Delivery Person',
    'delivery_cluster_name': 'Delivery Cluster',
  };
  static const _currencyKeys = {
    'rate',
    'price',
    'purchased_rate',
    'purchased_price',
  };

  String _formatDetailValue(String key, dynamic value) {
    if (value == null) return '—';
    if (_currencyKeys.contains(key)) {
      return _formatTrackingCurrency(num.tryParse('$value'));
    }
    if (key == 'purchase_date') {
      return displayDateTime(value.toString()).split(' ').take(3).join(' ');
    }
    if (key.endsWith('_qty')) {
      final n = num.tryParse('$value');
      return n == null ? '$value' : n.toStringAsFixed(2);
    }
    return '$value';
  }

  @override
  Widget build(BuildContext context) {
    final timeline = item.trackingTimeline;
    final reqSummary = item.requirementSummary;

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder:
          (context, scrollController) => Container(
            decoration: const BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Header ──
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: _border)),
                  ),
                  child: Column(
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: _border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(
                            Icons.timeline_rounded,
                            color: _accent,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Purchase Tracking',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                  ),
                                ),
                                Text(
                                  item.qsProductName,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: _inkLight,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.pop(context),
                            child: const Icon(
                              Icons.close_rounded,
                              color: _inkLight,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // ── Body ──
                Expanded(
                  child: SingleChildScrollView(
                    controller: scrollController,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Qty summary strip — Required / Approved / Purchased
                        if (reqSummary.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _border),
                            ),
                            child: Row(
                              children: [
                                _summaryCell(
                                  'Required',
                                  reqSummary['total_required'],
                                ),
                                _vDivider(),
                                _summaryCell(
                                  'Approved',
                                  reqSummary['total_approved'],
                                ),
                                _vDivider(),
                                _summaryCell(
                                  'Purchased',
                                  reqSummary['total_purchased'],
                                  color:
                                      item.purchaseCompleted
                                          ? _accent
                                          : _inkLight,
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 18),

                        // Purchase Window — only shown if the requirement has one.
                        if (item.hasPurchaseWindow) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: _accentSoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.schedule_rounded,
                                  size: 14,
                                  color: _accent,
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  'Purchase Window',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  _formatWindowRange(
                                    item.startTime,
                                    item.endTime,
                                  ),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: _accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],

                        // Notes — full history, not just the latest entry.
                        if (item.notes.isNotEmpty) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF7E0),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFFFFE29A),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: const [
                                    Icon(
                                      Icons.sticky_note_2_rounded,
                                      size: 14,
                                      color: Color(0xFF92400E),
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      'Notes',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF92400E),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  item.notes,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF92400E),
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                        ],

                        if (timeline.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: Text(
                                'No tracking history available yet.',
                                style: TextStyle(
                                  color: _inkLight,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          )
                        else
                          for (int i = 0; i < timeline.length; i++)
                            _timelineStep(
                              timeline[i],
                              isLast: i == timeline.length - 1,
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

  Widget _vDivider() => Container(
    width: 1,
    height: 34,
    color: _border,
    margin: const EdgeInsets.symmetric(horizontal: 8),
  );

  Widget _summaryCell(String label, dynamic value, {Color? color}) {
    final n = num.tryParse('${value ?? 0}') ?? 0;
    return Expanded(
      child: Column(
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
          Text(
            n.toStringAsFixed(1),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: color ?? _ink,
            ),
          ),
        ],
      ),
    );
  }

  Widget _timelineStep(Map<String, dynamic> stage, {required bool isLast}) {
    final stageNumber = int.tryParse('${stage['stage_number'] ?? 0}') ?? 0;
    final stageName = (stage['stage'] ?? '').toString();
    final status = (stage['status'] ?? '').toString();
    final byName = (stage['by_name'] ?? '').toString();
    final byId = (stage['by_id'] ?? '').toString();
    final atFormatted = (stage['at_formatted'] ?? '').toString();
    final details =
        (stage['details'] as Map?)?.cast<String, dynamic>() ?? const {};
    final color = _stageColor(stageNumber, isLast, item.purchaseCompleted);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Dot + connecting line
          Column(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: 1.4),
                ),
                child: Icon(
                  _stageIcons[stageNumber] ?? Icons.circle,
                  size: 14,
                  color: color,
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: _border,
                    margin: const EdgeInsets.symmetric(vertical: 2),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        stageName.isEmpty ? 'Stage $stageNumber' : stageName,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                      if (status.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '· $status',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: _inkLight,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (byName.isNotEmpty)
                    Text(
                      'By: $byName${byId.isEmpty ? '' : ' (${_idTail(byId, len: 8)})'}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: _ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  if (atFormatted.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      atFormatted,
                      style: const TextStyle(fontSize: 11.5, color: _inkLight),
                    ),
                  ],
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _accentSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final entry in details.entries)
                            if (!_skipKeys.contains(entry.key) &&
                                _labels.containsKey(entry.key))
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      _labels[entry.key]!,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: _inkLight,
                                      ),
                                    ),
                                    Flexible(
                                      child: Text(
                                        _formatDetailValue(
                                          entry.key,
                                          entry.value,
                                        ),
                                        textAlign: TextAlign.right,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: _ink,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                        ],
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
  }
}

// ─────────────────────────────────────────────────────────────────────────
// APPROVE SHEET (Integrated with get_shops_by_product API)
// ─────────────────────────────────────────────────────────────────────────
class _ApproveSheet extends StatefulWidget {
  final PurchaseRequirementItem item;
  final ApiService api;
  final VoidCallback onApproved;

  const _ApproveSheet({
    required this.item,
    required this.api,
    required this.onApproved,
  });

  @override
  State<_ApproveSheet> createState() => _ApproveSheetState();
}

class _ApproveSheetState extends State<_ApproveSheet> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _success = Color(0xFF10B981);
  static const Color _preorderGreen = Color(0xFF22C55E);
  static const Color _warning = Color(0xFFF59E0B);

  late TextEditingController _approvedQtyCtrl;
  late TextEditingController _rateCtrl;
  String _selectedShopId = '';
  String _selectedShopName = '';
  List<Map<String, dynamic>> _shops = [];
  bool _loadingShops = false;
  bool _submitting = false;

  // Manual Cluster — dropdown sourced from the get_manual_cluster API,
  // filtered to the Purchase department (see: request
  // {"redir":{"request":"get_manual_cluster"},"vcon":{"department":"Purchase"}}).
  // `_selectedClusterId` holds the string manual_cluster_id (e.g. "MCL_00018")
  // since that is what the approve_purchase_requirement API expects back as
  // `delivery_cluster_id`.
  String? _selectedClusterId;
  String _selectedClusterName = '';
  List<Map<String, dynamic>> _clusters = [];
  bool _loadingClusters = false;

  // Purchase Date — pre-filled from the requirement's own `purchase_date`
  // (set when the requirement was raised); falls back to tomorrow (matching
  // the server-side default in approve_purchase_requirement.php) only if
  // the requirement has no purchase_date. Still user-editable.
  DateTime _purchaseDate = DateTime.now().add(const Duration(days: 1));

  // Parses the requirement's `purchase_date` ("yyyy-MM-dd") into a DateTime,
  // or null if missing/unparseable.
  DateTime? _parsePurchaseDate(String raw) {
    if (raw.isEmpty) return null;
    final parts = raw.split('-');
    if (parts.length != 3) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) return null;
    return DateTime(year, month, day);
  }

  @override
  void initState() {
    super.initState();
    _approvedQtyCtrl = TextEditingController(
      text: widget.item.requiredQty.toStringAsFixed(2),
    );
    _rateCtrl = TextEditingController();
    // Pre-select the manual cluster already assigned to this requirement
    // (if any) so the field doesn't show empty when it's actually set.
    if (widget.item.deliveryClusterId.isNotEmpty) {
      _selectedClusterId = widget.item.deliveryClusterId;
      _selectedClusterName = widget.item.deliveryClusterName;
    }
    // Use the requirement's own purchase date rather than always defaulting
    // to tomorrow.
    final existingDate = _parsePurchaseDate(widget.item.purchaseDate);
    if (existingDate != null) {
      _purchaseDate = existingDate;
    }
    _loadShops();
    _loadClusters();
  }

  @override
  void dispose() {
    _approvedQtyCtrl.dispose();
    _rateCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadShops() async {
    setState(() => _loadingShops = true);

    try {
      final res = await widget.api.callApi(
        requestTag: 'get_shops_by_product',
        vcon: {'product_id': widget.item.qsProductId},
        requireAuth: true,
      );

      if (!mounted) return;

      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message'] ?? 'Failed to load suppliers');
      }

      final shops = content['data']?['shops'] as List? ?? [];
      setState(() {
        _shops =
            shops
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
        _loadingShops = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loadingShops = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_friendlyError(e))));
      }
    }
  }

  // Fetches the Purchase-department manual clusters for the selected
  // purchase date via the get_manual_cluster API.
  // Request: {"redir":{"for":"web","request":"get_manual_cluster"},
  //           "vcon":{"department":"Purchase","from_date":<purchase_date>,
  //                   "to_date":<purchase_date>}}
  // Response: content.manual_clusters_list -> [{id, manual_cluster_id,
  //           manual_cluster_name, employee_id, employee_name, department,
  //           date, order_count, assigned_order_count, assigned_item_count,
  //           ...}, ...]
  Future<void> _loadClusters() async {
    setState(() => _loadingClusters = true);
    try {
      final res = await widget.api.callApi(
        requestTag: 'get_manual_cluster',
        vcon: {
          'department': 'Purchase',
          'from_date': _purchaseDateApi(),
          'to_date': _purchaseDateApi(),
        },
        requireAuth: true,
      );
      if (!mounted) return;

      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message'] ?? 'Failed to load manual clusters');
      }

      final clustersRaw = content['manual_clusters_list'] as List? ?? [];
      setState(() {
        _clusters =
            clustersRaw
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
        _loadingClusters = false;
        // If a cluster is already selected (e.g. pre-filled from the
        // requirement's existing delivery_cluster_id) but we don't have a
        // display name for it yet, backfill it from the fetched list.
        if (_selectedClusterId != null && _selectedClusterName.isEmpty) {
          final match = _clusters.firstWhere(
            (c) =>
                (c['manual_cluster_id'] ?? '').toString() == _selectedClusterId,
            orElse: () => const {},
          );
          if (match.isNotEmpty) {
            _selectedClusterName =
                (match['manual_cluster_name'] ?? '').toString().isEmpty
                    ? _selectedClusterId!
                    : match['manual_cluster_name'].toString();
          }
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loadingClusters = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_friendlyError(e))));
      }
    }
  }

  // Bottom sheet picker for Manual Cluster — search + radio list, mirroring
  // the Assigned Purchase Person picker's UI pattern.
  void _showClusterPicker() {
    String searchQuery = '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              final filtered =
                  _clusters.where((t) {
                    if (searchQuery.isEmpty) return true;
                    final q = searchQuery.toLowerCase();
                    final name =
                        (t['manual_cluster_name'] ?? '')
                            .toString()
                            .toLowerCase();
                    final emp =
                        (t['employee_name'] ?? '').toString().toLowerCase();
                    return name.contains(q) || emp.contains(q);
                  }).toList();

              return Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.7,
                ),
                decoration: const BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: _border)),
                      ),
                      child: Column(
                        children: [
                          Center(
                            child: Container(
                              width: 40,
                              height: 4,
                              decoration: BoxDecoration(
                                color: _border,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Manual Cluster',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: () => Navigator.pop(ctx),
                                child: const Icon(
                                  Icons.close_rounded,
                                  color: _inkLight,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            autofocus: false,
                            onChanged: (v) => setModal(() => searchQuery = v),
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              hintText:
                                  'Search manual cluster by name or person',
                              hintStyle: const TextStyle(
                                fontSize: 12.5,
                                color: _inkLighter,
                              ),
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                size: 18,
                                color: _inkLight,
                              ),
                              isDense: true,
                              filled: true,
                              fillColor: _surface,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      child:
                          _loadingClusters && _clusters.isEmpty
                              ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 24),
                                child: Center(
                                  child: CircularProgressIndicator(
                                    color: _accent,
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                              : filtered.isEmpty
                              ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 24),
                                child: Center(
                                  child: Text(
                                    'No manual clusters found',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: _inkLight,
                                    ),
                                  ),
                                ),
                              )
                              : ListView.builder(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                shrinkWrap: true,
                                itemCount: filtered.length,
                                itemBuilder: (ctx2, i) {
                                  final t = filtered[i];
                                  final clusterId =
                                      (t['manual_cluster_id'] ?? '').toString();
                                  if (clusterId.isEmpty)
                                    return const SizedBox.shrink();
                                  final name =
                                      (t['manual_cluster_name'] ?? '')
                                              .toString()
                                              .isEmpty
                                          ? clusterId
                                          : t['manual_cluster_name'].toString();
                                  final empName =
                                      (t['employee_name'] ?? '').toString();
                                  final orderCount =
                                      t['order_count']?.toString() ?? '0';
                                  final itemCount =
                                      t['assigned_item_count']?.toString() ??
                                      '0';
                                  final isSelected =
                                      _selectedClusterId == clusterId;
                                  return ListTile(
                                    dense: true,
                                    title: Text(
                                      name,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: _ink,
                                      ),
                                    ),
                                    subtitle: Text(
                                      empName.isEmpty
                                          ? '$orderCount orders · $itemCount items'
                                          : '$empName · $orderCount orders · $itemCount items',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: _inkLight,
                                      ),
                                    ),
                                    trailing:
                                        isSelected
                                            ? const Icon(
                                              Icons.check_circle_rounded,
                                              color: _accent,
                                              size: 20,
                                            )
                                            : null,
                                    onTap: () {
                                      setState(() {
                                        _selectedClusterId = clusterId;
                                        _selectedClusterName = name;
                                      });
                                      Navigator.pop(ctx);
                                    },
                                  );
                                },
                              ),
                    ),
                    SizedBox(height: MediaQuery.of(ctx).padding.bottom + 8),
                  ],
                ),
              );
            },
          ),
    );
  }

  // Earliest selectable purchase date — today, time stripped.
  DateTime get _purchaseDateFloor {
    final today = DateTime.now();
    return DateTime(today.year, today.month, today.day);
  }

  // Step the purchase date a day at a time, never below today.
  void _stepPurchaseDate(bool forward) {
    HapticFeedback.selectionClick();
    setState(() {
      final next =
          forward
              ? _purchaseDate.add(const Duration(days: 1))
              : _purchaseDate.subtract(const Duration(days: 1));
      _purchaseDate =
          next.isBefore(_purchaseDateFloor) ? _purchaseDateFloor : next;
    });
    _loadClusters();
  }

  // ── Purchase Date picker ──
  Future<void> _pickPurchaseDate() async {
    final firstSelectable = _purchaseDateFloor;
    final initial =
        _purchaseDate.isBefore(firstSelectable)
            ? firstSelectable
            : _purchaseDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstSelectable,
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (ctx, child) => _datePickerThemeWrap(ctx, child),
    );
    if (picked != null) {
      setState(() => _purchaseDate = picked);
      _loadClusters();
    }
  }

  // yyyy-MM-dd, what the API expects.
  String _purchaseDateApi() {
    return '${_purchaseDate.year.toString().padLeft(4, '0')}-'
        '${_purchaseDate.month.toString().padLeft(2, '0')}-'
        '${_purchaseDate.day.toString().padLeft(2, '0')}';
  }

  // "29 Jul 2026", for on-screen display.
  String _purchaseDateDisplay() {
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
    return '${_purchaseDate.day} ${months[_purchaseDate.month - 1]} ${_purchaseDate.year}';
  }

  // Small label/value row for the Confirm Approval summary card.
  Widget _confirmRow(String label, String value, {bool emphasize = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: _inkLight,
            fontWeight: FontWeight.w600,
          ),
        ),
        Flexible(
          child: Text(
            value.isEmpty ? '—' : value,
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: emphasize ? 15 : 12.5,
              fontWeight: emphasize ? FontWeight.w800 : FontWeight.w700,
              color: emphasize ? _success : _ink,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _submitApproval() async {
    final approvedQty = double.tryParse(_approvedQtyCtrl.text.trim());
    if (approvedQty == null || approvedQty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid approved quantity')),
      );
      return;
    }

    if (approvedQty > widget.item.requiredQty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Approved quantity cannot exceed required quantity'),
        ),
      );
      return;
    }

    if (_selectedShopId.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please select a supplier')));
      return;
    }

    final rate = double.tryParse(_rateCtrl.text.trim());
    if (rate == null || rate <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid rate')),
      );
      return;
    }

    if (_selectedClusterId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a manual cluster')),
      );
      return;
    }

    final price = approvedQty * rate;

    // Show confirmation — styled to match the Confirm Purchase Raise dialog
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: _white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.playlist_add_check_rounded,
                        color: _accent,
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Confirm Approval',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.item.qsProductName,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _confirmRow('Supplier', _selectedShopName),
                        const SizedBox(height: 6),
                        _confirmRow('Purchase Date', _purchaseDateDisplay()),
                        const SizedBox(height: 6),
                        _confirmRow('Manual Cluster', _selectedClusterName),
                        const SizedBox(height: 6),
                        _confirmRow('Quantity', approvedQty.toStringAsFixed(2)),
                        const SizedBox(height: 6),
                        _confirmRow('Rate', '₹${rate.toStringAsFixed(2)}'),
                        const SizedBox(height: 10),
                        Container(height: 1, color: _border),
                        const SizedBox(height: 10),
                        _confirmRow(
                          'Total Price',
                          '₹${price.toStringAsFixed(2)}',
                          emphasize: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => Navigator.pop(ctx, false),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: _surface,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              'Cancel',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _inkLight,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => Navigator.pop(ctx, true),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [_accent, Color(0xFF6C4EFF)],
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              'OK, Approve',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _white,
                              ),
                            ),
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

    if (confirm != true) return;

    setState(() => _submitting = true);

    try {
      // approved_by_id / approved_by_name must come from the logged-in
      // employee's session (acon), not be left for the server to guess —
      // this is what the API expects (see: "Field approved_by_id is
      // required").
      final authContext = await widget.api.getAuthContext();
      final approvedById = authContext['employee_id'] ?? '';
      final approvedByName = authContext['employee_name'] ?? '';

      if (approvedById.isEmpty) {
        throw Exception('Your session has expired. Please log in again.');
      }

      final vcon = <String, dynamic>{
        'pur_req_id': widget.item.purReqId,
        'approved_qty': approvedQty,
        'is_approved': 1,
        'supplier_id': _selectedShopId,
        'supplier_name': _selectedShopName,
        'rate': rate,
        'price': price,
        'approved_by_id': approvedById,
        'approved_by_name': approvedByName,
        'delivery_cluster_id': _selectedClusterId,
        'purchase_date': _purchaseDateApi(),
      };

      final res = await widget.api.callApi(
        requestTag: 'approve_purchase_requirement',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message'] ?? 'Failed to approve');
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _preorderGreen,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          content: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: _white, size: 18),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Requirement approved successfully',
                  style: TextStyle(color: _white, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      );
      widget.onApproved();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_friendlyError(e))));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.6,
      maxChildSize: 0.95,
      expand: false,
      builder:
          (context, scrollController) => Container(
            decoration: const BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Header ──────────────────────────────────────────
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: _border)),
                  ),
                  child: Column(
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: _border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(
                            Icons.playlist_add_check_rounded,
                            color: _accent,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Approve Requirement',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: _ink,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.pop(context),
                            child: const Icon(
                              Icons.close_rounded,
                              color: _inkLight,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // ── Form ────────────────────────────────────────────
                Expanded(
                  child: SingleChildScrollView(
                    controller: scrollController,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Product Info
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      widget.item.qsProductName,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: _ink,
                                      ),
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      const Text(
                                        'Required: ',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: _inkLight,
                                        ),
                                      ),
                                      Text(
                                        widget.item.requiredQty.toStringAsFixed(
                                          2,
                                        ),
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: _accent,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.item.productCategoryName,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: _inkLight,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Requested on ${_formatDate(widget.item.createdAt)}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: _inkLighter,
                                ),
                              ),
                              if (widget.item.latestNote.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF7E0),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: const Color(0xFFFFE29A),
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Icon(
                                        Icons.sticky_note_2_rounded,
                                        size: 13,
                                        color: Color(0xFF92400E),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          widget.item.latestNote,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: Color(0xFF92400E),
                                            fontStyle: FontStyle.italic,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Suppliers List
                        const Text(
                          'Select Supplier',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _inkLight,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _loadingShops
                            ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 24),
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CircularProgressIndicator(),
                                    SizedBox(height: 8),
                                    Text(
                                      'Loading suppliers...',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: _inkLight,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            : _shops.isEmpty
                            ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: const [
                                    Icon(
                                      Icons.storefront_rounded,
                                      size: 26,
                                      color: _inkLighter,
                                    ),
                                    SizedBox(height: 6),
                                    Text(
                                      'No suppliers found',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: _inkLight,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            : Builder(
                              builder: (context) {
                                // Approx. height of one supplier card (padding +
                                // name row + chips row + bottom margin). Below
                                // 3 suppliers the list just sizes to content;
                                // above that it caps at 3 rows tall and scrolls.
                                const double supplierCardHeight = 92.0;
                                const int maxVisibleSuppliers = 3;
                                final bool needsScroll =
                                    _shops.length > maxVisibleSuppliers;
                                final double listHeight =
                                    needsScroll
                                        ? supplierCardHeight *
                                            maxVisibleSuppliers
                                        : supplierCardHeight * _shops.length;

                                return SizedBox(
                                  height: listHeight,
                                  child: ListView.builder(
                                    shrinkWrap: true,
                                    physics:
                                        needsScroll
                                            ? const BouncingScrollPhysics()
                                            : const NeverScrollableScrollPhysics(),
                                    itemCount: _shops.length,
                                    itemBuilder: (ctx, i) {
                                      final shop = _shops[i];
                                      final shopId =
                                          (shop['user_id'] ?? shop['id'])
                                              ?.toString() ??
                                          '';
                                      final shopName =
                                          (shop['company_name'] ??
                                                  shop['user_name'] ??
                                                  '')
                                              .toString();
                                      final price =
                                          double.tryParse(
                                            '${shop['price'] ?? 0}',
                                          ) ??
                                          0;
                                      final moq =
                                          shop['moq']?.toString() ?? '-';
                                      final shelfLife =
                                          shop['shelf_life']?.toString() ?? '-';
                                      final isActive =
                                          shop['is_price_active'] == true ||
                                          shop['is_price_active'] == 1;
                                      final isApproved =
                                          shop['approval_status'] == 'Approved';
                                      final isSelectable =
                                          isActive && isApproved;

                                      return GestureDetector(
                                        onTap: () {
                                          if (!isSelectable) {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'This supplier is not active or not approved',
                                                ),
                                              ),
                                            );
                                            return;
                                          }
                                          setState(() {
                                            _selectedShopId = shopId;
                                            _selectedShopName = shopName;
                                            _rateCtrl.text = price
                                                .toStringAsFixed(2);
                                          });
                                        },
                                        child: Container(
                                          margin: const EdgeInsets.only(
                                            bottom: 8,
                                          ),
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color:
                                                _selectedShopId == shopId
                                                    ? _accentSoft
                                                    : _white,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            border: Border.all(
                                              color:
                                                  _selectedShopId == shopId
                                                      ? _accent
                                                      : _border,
                                              width:
                                                  _selectedShopId == shopId
                                                      ? 2
                                                      : 1,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Text(
                                                          shopName,
                                                          style:
                                                              const TextStyle(
                                                                fontSize: 13,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color: _ink,
                                                              ),
                                                          maxLines: 1,
                                                          overflow:
                                                              TextOverflow
                                                                  .ellipsis,
                                                        ),
                                                        const SizedBox(
                                                          width: 6,
                                                        ),
                                                        Container(
                                                          padding:
                                                              const EdgeInsets.symmetric(
                                                                horizontal: 6,
                                                                vertical: 2,
                                                              ),
                                                          decoration: BoxDecoration(
                                                            color:
                                                                isSelectable
                                                                    ? _success
                                                                    : _danger,
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  4,
                                                                ),
                                                          ),
                                                          child: Text(
                                                            isSelectable
                                                                ? 'Active'
                                                                : 'Inactive',
                                                            style:
                                                                const TextStyle(
                                                                  fontSize: 8,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  color:
                                                                      Colors
                                                                          .white,
                                                                ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Wrap(
                                                      spacing: 12,
                                                      runSpacing: 4,
                                                      children: [
                                                        _infoChip(
                                                          Icons.currency_rupee,
                                                          '₹${price.toStringAsFixed(2)}',
                                                        ),
                                                        _infoChip(
                                                          Icons
                                                              .production_quantity_limits,
                                                          'MOQ: $moq',
                                                        ),
                                                        if (shelfLife != '-')
                                                          _infoChip(
                                                            Icons.timer,
                                                            'Shelf: $shelfLife',
                                                          ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (_selectedShopId == shopId)
                                                Container(
                                                  width: 24,
                                                  height: 24,
                                                  decoration:
                                                      const BoxDecoration(
                                                        color: _accent,
                                                        shape: BoxShape.circle,
                                                      ),
                                                  child: const Icon(
                                                    Icons.check_rounded,
                                                    color: Colors.white,
                                                    size: 14,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                );
                              },
                            ),
                        const SizedBox(height: 20),

                        // Manual Cluster — dropdown sourced from the
                        // get_manual_cluster API, filtered to today's
                        // Purchase-department manual clusters.
                        const Text(
                          'Manual Cluster *',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _inkLight,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        GestureDetector(
                          onTap: _loadingClusters ? null : _showClusterPicker,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: _surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color:
                                    _selectedClusterId != null
                                        ? _accent
                                        : _border,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.local_shipping_outlined,
                                  size: 16,
                                  color:
                                      _selectedClusterId != null
                                          ? _accent
                                          : _inkLighter,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child:
                                      _loadingClusters
                                          ? const Text(
                                            'Loading manual clusters...',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: _inkLighter,
                                            ),
                                          )
                                          : Text(
                                            _selectedClusterName.isNotEmpty
                                                ? _selectedClusterName
                                                : 'Select manual cluster',
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight:
                                                  _selectedClusterId != null
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                              color:
                                                  _selectedClusterId != null
                                                      ? _ink
                                                      : _inkLighter,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                ),
                                if (_loadingClusters)
                                  const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: _accent,
                                    ),
                                  )
                                else
                                  const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 18,
                                    color: _inkLight,
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Purchase Date — defaults to tomorrow, user-editable.
                        const Text(
                          'Purchase Date *',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _inkLight,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          decoration: BoxDecoration(
                            color: _surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _border),
                          ),
                          child: Row(
                            children: [
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () => _stepPurchaseDate(false),
                                  borderRadius: const BorderRadius.horizontal(
                                    left: Radius.circular(10),
                                  ),
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 14,
                                    ),
                                    child: Icon(
                                      Icons.chevron_left_rounded,
                                      size: 22,
                                      color: _accent,
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: InkWell(
                                  onTap: _pickPurchaseDate,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Icon(
                                          Icons.calendar_today_rounded,
                                          size: 14,
                                          color: _accent,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          _purchaseDateDisplay(),
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            color: _ink,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () => _stepPurchaseDate(true),
                                  borderRadius: const BorderRadius.horizontal(
                                    right: Radius.circular(10),
                                  ),
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 14,
                                    ),
                                    child: Icon(
                                      Icons.chevron_right_rounded,
                                      size: 22,
                                      color: _accent,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Approved Quantity & Rate — side by side
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Approved Quantity *',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: _inkLight,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    controller: _approvedQtyCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      color: _ink,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: 'Enter quantity',
                                      filled: true,
                                      fillColor: _surface,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 10,
                                          ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: const BorderSide(
                                          color: _border,
                                        ),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: const BorderSide(
                                          color: _border,
                                        ),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: const BorderSide(
                                          color: _accent,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                    onChanged: (_) => _calculateTotal(),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Rate (₹) *',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: _inkLight,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    controller: _rateCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      color: _ink,
                                    ),
                                    enabled: false,
                                    decoration: InputDecoration(
                                      hintText: 'From supplier',
                                      filled: true,
                                      fillColor: _surface,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 10,
                                          ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: const BorderSide(
                                          color: _border,
                                        ),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: const BorderSide(
                                          color: _border,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Total Price
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _success.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _success.withOpacity(0.2),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Total Price',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                              AnimatedBuilder(
                                animation: Listenable.merge([
                                  _approvedQtyCtrl,
                                  _rateCtrl,
                                ]),
                                builder: (_, __) {
                                  final qty =
                                      double.tryParse(
                                        _approvedQtyCtrl.text.trim(),
                                      ) ??
                                      0;
                                  final rate =
                                      double.tryParse(_rateCtrl.text.trim()) ??
                                      0;
                                  return Text(
                                    '₹${(qty * rate).toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: _success,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 30),
                      ],
                    ),
                  ),
                ),

                // ── Footer ────────────────────────────────────────
                Container(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    12,
                    16,
                    MediaQuery.of(context).padding.bottom + 12,
                  ),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: _border)),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: GestureDetector(
                      onTap: _submitting ? null : _submitApproval,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          gradient:
                              _submitting
                                  ? null
                                  : const LinearGradient(
                                    colors: [_accent, Color(0xFF6C4EFF)],
                                  ),
                          color: _submitting ? _border : null,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child:
                            _submitting
                                ? const Center(
                                  child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: _white,
                                    ),
                                  ),
                                )
                                : const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.check_circle_rounded,
                                      color: _white,
                                      size: 18,
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Confirm Approval',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: _white,
                                      ),
                                    ),
                                  ],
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

  Widget _infoChip(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: _inkLight),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11, color: _inkLight)),
      ],
    );
  }

  void _calculateTotal() {
    // Just triggers rebuild for total price
    setState(() {});
  }

  String _formatDate(String raw) {
    if (raw.isEmpty) return 'N/A';
    final d = DateTime.tryParse(raw);
    if (d == null) return raw;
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
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${months[d.month - 1]} ${d.year}, $hh:$mm';
  }
}
