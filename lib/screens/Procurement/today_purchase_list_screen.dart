// lib/screens/purchase/today_purchase_list_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../mixins/page_analytics_mixin.dart';
import 'PurchaseEntryScreen.dart';

/// Opens an image URL in a new browser tab (web) / external viewer.
/// Mirrors the same helper on the Purchase Approver screen.
Future<void> _downloadImageUrl(String url) async {
  if (url.isEmpty) return;
  final uri = Uri.parse(url);
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

String _friendlyError(Object e) {
  var msg = e.toString().replaceFirst('Exception: ', '').trim();
  final looksTechnical = RegExp(
    r'https?://|www\.|SocketException|FormatException|TimeoutException|HandshakeException|ClientException|Failed host lookup|Connection (refused|reset|closed)|errno|status code',
    caseSensitive: false,
  ).hasMatch(msg);
  if (msg.isEmpty || looksTechnical) {
    return 'Something went wrong. Please check your connection and try again.';
  }
  return msg;
}

/// Returns just the last 8 characters of a supplier id (e.g.
/// "TFMU_00004002" → "00004002"). Falls back to the raw id if it's
/// shorter than 8 characters. Mirrors the helper used on the
/// Purchase Quality Check screen so both screens read identically.
String _shortSupplierId(String id) {
  if (id.isEmpty) return '—';
  return id.length <= 8 ? id : id.substring(id.length - 8);
}

// ─────────────────────────────────────────────────────────────────────────
// MODELS — mirrors today_purchase_list.php's content.data / content.summary
// ─────────────────────────────────────────────────────────────────────────
class _PurchaseProduct {
  final String qsProductId;
  final String qsProductName;
  final String productCategoryId;
  final String productCategoryName;
  final num approvedQty;
  final String unitId;
  final String unitName;
  final num rate;
  final num price;
  final String purchaseDate;
  final String purReqId;
  final bool completed;

  _PurchaseProduct({
    required this.qsProductId,
    required this.qsProductName,
    required this.productCategoryId,
    required this.productCategoryName,
    required this.approvedQty,
    required this.unitId,
    required this.unitName,
    required this.rate,
    required this.price,
    required this.purchaseDate,
    required this.purReqId,
    required this.completed,
  });

  factory _PurchaseProduct.fromJson(Map<String, dynamic> j) {
    return _PurchaseProduct(
      qsProductId: (j['qs_product_id'] ?? '').toString(),
      qsProductName: (j['qs_product_name'] ?? '').toString(),
      productCategoryId: (j['product_category_id'] ?? '').toString(),
      productCategoryName: (j['product_category_name'] ?? '').toString(),
      approvedQty: num.tryParse('${j['approved_qty'] ?? 0}') ?? 0,
      unitId: (j['unit_id'] ?? '').toString(),
      unitName: (j['unit_name'] ?? '').toString(),
      rate: num.tryParse('${j['rate'] ?? 0}') ?? 0,
      price: num.tryParse('${j['price'] ?? 0}') ?? 0,
      purchaseDate: (j['purchase_date'] ?? '').toString(),
      purReqId: (j['pur_req_id'] ?? '').toString(),
      completed: (j['purchase_completed'] ?? 0).toString() == '1',
    );
  }
}

class _PurchaseSupplier {
  final String supplierId;
  final String supplierName;
  final int totalProducts;
  final int pendingProducts;
  final num totalPurchaseValue;
  final List<_PurchaseProduct> products;

  _PurchaseSupplier({
    required this.supplierId,
    required this.supplierName,
    required this.totalProducts,
    required this.pendingProducts,
    required this.totalPurchaseValue,
    required this.products,
  });

  int get completedProducts =>
      (totalProducts - pendingProducts).clamp(0, totalProducts);

  factory _PurchaseSupplier.fromJson(Map<String, dynamic> j) {
    return _PurchaseSupplier(
      supplierId: (j['supplier_id'] ?? '').toString(),
      supplierName: (j['supplier_name'] ?? '').toString(),
      totalProducts: int.tryParse('${j['total_products'] ?? 0}') ?? 0,
      pendingProducts: int.tryParse('${j['pending_products'] ?? 0}') ?? 0,
      totalPurchaseValue:
      num.tryParse('${j['total_purchase_value'] ?? 0}') ?? 0,
      products: ((j['products'] as List?) ?? [])
          .map((p) => _PurchaseProduct.fromJson(Map<String, dynamic>.from(p)))
          .toList(),
    );
  }
}

class _PurchaseSummary {
  final int totalSuppliers;
  final int totalProducts;
  final num totalApprovedQty;
  final num totalPrice;
  final int totalCompletedItems;
  final int totalPendingItems;

  _PurchaseSummary({
    required this.totalSuppliers,
    required this.totalProducts,
    required this.totalApprovedQty,
    required this.totalPrice,
    required this.totalCompletedItems,
    required this.totalPendingItems,
  });

  factory _PurchaseSummary.fromJson(Map<String, dynamic>? j) {
    j ??= {};
    return _PurchaseSummary(
      totalSuppliers: int.tryParse('${j['total_suppliers'] ?? 0}') ?? 0,
      totalProducts: int.tryParse('${j['total_products'] ?? 0}') ?? 0,
      totalApprovedQty: num.tryParse('${j['total_approved_qty'] ?? 0}') ?? 0,
      totalPrice: num.tryParse('${j['total_price'] ?? 0}') ?? 0,
      totalCompletedItems:
      int.tryParse('${j['total_completed_items'] ?? 0}') ?? 0,
      totalPendingItems:
      int.tryParse('${j['total_pending_items'] ?? 0}') ?? 0,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// MODELS — "Purchase Completed" tab, sourced from get_purchase_qc_list.
// Only purchase-related fields are kept (qty / rate / amount / staff /
// purchase & bill images). QC fields (fat, snf, degree, water, clr, qc
// image) are intentionally NOT read here — this tab is not a QC view.
// ─────────────────────────────────────────────────────────────────────────
class _CompletedItem {
  static const String _milkCategoryId = 'PCID_00001';

  final String purchaseId;
  final String productName;
  final String categoryId;
  final String categoryName;
  final String unitName;
  final num qty;
  final num rate;
  final num amount;
  final num milkQty;
  final String staffId;
  final String staffName;
  final List<String> purchaseImages; // image_one/two/three_name
  final List<String> billImages; // bill_image_one/two/three

  _CompletedItem({
    required this.purchaseId,
    required this.productName,
    required this.categoryId,
    required this.categoryName,
    required this.unitName,
    required this.qty,
    required this.rate,
    required this.amount,
    required this.milkQty,
    required this.staffId,
    required this.staffName,
    required this.purchaseImages,
    required this.billImages,
  });

  bool get isMilk => categoryId == _milkCategoryId;

  // Combined, labeled gallery — Purchase Image 1/2/3 then Bill Image 1/2/3 —
  // mirrors PurchaseApprovalItem.allImageEntries on the Purchase Approver
  // screen so both screens open the same kind of swipeable viewer.
  List<MapEntry<String, String>> get allImageEntries => [
    for (int i = 0; i < purchaseImages.length; i++)
      MapEntry('Purchase Image ${i + 1}', purchaseImages[i]),
    for (int i = 0; i < billImages.length; i++)
      MapEntry('Bill Image ${i + 1}', billImages[i]),
  ];

  factory _CompletedItem.fromJson(Map<String, dynamic> j) {
    List<String> _imgs(List<String> keys) => keys
        .map((k) => (j[k] ?? '').toString())
        .where((v) => v.isNotEmpty)
        .toList();

    return _CompletedItem(
      purchaseId: (j['purchase_id'] ?? '').toString(),
      productName: (j['product_name'] ?? '').toString(),
      categoryId: (j['product_category_id'] ?? '').toString(),
      categoryName: (j['product_category_name'] ?? '').toString(),
      unitName: (j['unit_name'] ?? '').toString(),
      qty: num.tryParse('${j['item_qty'] ?? 0}') ?? 0,
      rate: num.tryParse('${j['item_rate'] ?? 0}') ?? 0,
      amount: num.tryParse('${j['item_purchase_price'] ?? 0}') ?? 0,
      milkQty: num.tryParse('${j['milk_qty'] ?? 0}') ?? 0,
      staffId: (j['staff_id'] ?? '').toString(),
      staffName: (j['staff_name'] ?? '').toString(),
      purchaseImages:
      _imgs(['image_one_name', 'image_two_name', 'image_three_name']),
      billImages:
      _imgs(['bill_image_one', 'bill_image_two', 'bill_image_three']),
    );
  }
}

class _CompletedSupplier {
  final String supplierId;
  final String supplierName;
  final List<_CompletedItem> items;

  _CompletedSupplier({
    required this.supplierId,
    required this.supplierName,
    required this.items,
  });

  String get staffName => items.isNotEmpty ? items.first.staffName : '';
  String get staffId => items.isNotEmpty ? items.first.staffId : '';
}

class TodayPurchaseListScreen extends StatefulWidget {
  const TodayPurchaseListScreen({super.key});

  @override
  State<TodayPurchaseListScreen> createState() =>
      _TodayPurchaseListScreenState();
}

class _TodayPurchaseListScreenState extends State<TodayPurchaseListScreen>
    with SingleTickerProviderStateMixin, PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Procurement';

  @override
  String getAnalyticsPageName() => 'TodayPurchaseList';

  // ── Palette (matches the rest of the app) ─────────────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF7F8FB);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);

  final ApiService _api = ApiService();
  late final TabController _tabController;

  DateTime _selectedDate = DateTime.now();

  // Tab 1 — Today's Purchase List
  bool _loading = true;
  String? _error;
  List<_PurchaseSupplier> _suppliers = [];
  _PurchaseSummary _summary = _PurchaseSummary.fromJson(null);

  // Tab 2 — Purchase Completed
  String _completedSession = 'AM';
  bool _completedLoading = false;
  bool _completedLoadedOnce = false;
  String? _completedError;
  List<_CompletedSupplier> _completedSuppliers = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) return;
      setState(() {}); // refresh FAB visibility
      if (_tabController.index == 1 && !_completedLoadedOnce) {
        _loadCompletedData();
      }
    });
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _dbDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ── Tab 1 data ──────────────────────────────────────────────────────
  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final content = await _api.getTodayPurchaseList(
        purchaseDate: _dbDate(_selectedDate),
      );
      final data = (content['data'] as List?) ?? [];
      setState(() {
        _suppliers = data
            .map((s) => _PurchaseSupplier.fromJson(Map<String, dynamic>.from(s)))
            .toList();
        _summary = _PurchaseSummary.fromJson(
          content['summary'] as Map<String, dynamic>?,
        );
      });
    } catch (e) {
      setState(() => _error = _friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ── Tab 2 data — integrates with get_purchase_qc_list ────────────────
  // Fetches purchases for the selected date + session (AM/PM), grouped
  // by supplier.
  Future<void> _loadCompletedData() async {
    setState(() {
      _completedLoading = true;
      _completedError = null;
    });
    try {
      final dateStr = _dbDate(_selectedDate);
      final Map<String, _CompletedSupplier> merged = {};

      final data = await _api.callApi(
        requestTag: 'get_purchase_qc_list',
        vcon: {
          'purchase_date': dateStr,
          'purchase_noon': _completedSession,
          'page': 1,
          'per_page': 200,
        },
        requireAuth: true,
      );
      final contentMap = data['content'] as Map<String, dynamic>? ?? {};
      final rawGroups = (contentMap['purchase_qc'] as List? ?? []);

      for (final g in rawGroups.whereType<Map<String, dynamic>>()) {
        final supplierId = (g['supplier_id'] ?? '').toString();
        final supplierName = (g['supplier_name'] ?? '').toString();
        final rawItems = (g['items'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(_CompletedItem.fromJson)
            .toList();

        merged.update(
          supplierId,
              (existing) => _CompletedSupplier(
            supplierId: existing.supplierId,
            supplierName: existing.supplierName,
            items: [...existing.items, ...rawItems],
          ),
          ifAbsent: () => _CompletedSupplier(
            supplierId: supplierId,
            supplierName: supplierName,
            items: rawItems,
          ),
        );
      }

      setState(() {
        _completedSuppliers = merged.values.toList()
          ..sort((a, b) => a.supplierName.compareTo(b.supplierName));
        _completedLoadedOnce = true;
      });
    } catch (e) {
      final msg = e.toString().toLowerCase();
      final isEmpty = msg.contains('no record') ||
          msg.contains('not found') ||
          msg.contains('no data') ||
          msg.contains('empty');
      if (isEmpty) {
        setState(() {
          _completedSuppliers = [];
          _completedLoadedOnce = true;
        });
      } else {
        setState(() => _completedError = _friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _completedLoading = false);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 90)),
      // Future dates are selectable so the list can be browsed ahead of
      // time — the individual (not-yet-due) items themselves stay
      // non-tappable via _isFutureDate below.
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() => _selectedDate = picked);
      _reloadForDateChange();
    }
  }

  // A product's own purchase_date can sit ahead of today even while the
  // list itself is showing today (or an earlier date) — e.g. a requirement
  // raised in advance for a later delivery. Those cards show full details
  // like any other, but aren't due yet, so tapping them to start a Purchase
  // Entry is blocked until their date actually arrives.
  DateTime? _parseDbDate(String dateStr) {
    final parts = dateStr.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  bool _isFutureDate(String dateStr) {
    final parsed = _parseDbDate(dateStr);
    if (parsed == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return parsed.isAfter(today);
  }

  String _formatDbDate(String dateStr) {
    final parsed = _parseDbDate(dateStr);
    if (parsed == null) return dateStr;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(parsed.day)}-${two(parsed.month)}-${parsed.year}';
  }

  void _shiftDate(int days) {
    final next = _selectedDate.add(Duration(days: days));
    setState(() => _selectedDate = next);
    _reloadForDateChange();
  }

  void _reloadForDateChange() {
    _loadData();
    if (_completedLoadedOnce) _loadCompletedData();
  }

  void _changeCompletedSession(String session) {
    if (_completedSession == session) return;
    setState(() => _completedSession = session);
    _loadCompletedData();
  }

  Future<void> _openAddPurchase({PurchaseEntryPrefill? prefill}) async {
    final refreshed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PurchaseEntryScreen(prefill: prefill),
      ),
    );
    if (refreshed == true) {
      _loadData();
      if (_completedLoadedOnce) _loadCompletedData();
    }
  }

  String _formatCurrency(num v) => '₹${_formatIndianNumber(v)}';

  // Formats a number using the Indian digit-grouping convention
  // (e.g. 113700 -> "1,13,700.00", 1516 -> "1,516.00"). Used for both
  // the Rate and Amount fields so large purchase values stay readable.
  String _formatIndianNumber(num v) {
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
      final reversedGroups = <String>[];
      for (int i = rest.length; i > 0; i -= 2) {
        final start = (i - 2) < 0 ? 0 : i - 2;
        reversedGroups.add(rest.substring(start, i));
      }
      formattedInt = '${reversedGroups.reversed.join(',')},$last3';
    }
    return '${isNegative ? '-' : ''}$formattedInt.$decPart';
  }

  String get _dateLabel {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(_selectedDate.day)}-${two(_selectedDate.month)}-${_selectedDate.year}';
  }

  // ─────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _white,
      appBar: AppBar(
        backgroundColor: _white,
        foregroundColor: _ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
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
                  colors: [_accent, _accentDeep],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.shopping_cart_rounded,
                size: 18,
                color: _white,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                "Today's Purchase List",
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                  letterSpacing: -0.3,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        bottom: TabBar(
          controller: _tabController,
          labelColor: _accent,
          unselectedLabelColor: _inkLight,
          indicatorColor: _accent,
          indicatorWeight: 2.5,
          labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          unselectedLabelStyle:
          const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          tabs: const [
            Tab(text: "Today's Purchase List"),
            Tab(text: 'Purchase Completed'),
          ],
        ),
      ),
      body: Column(
        children: [
          _dateBar(),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                RefreshIndicator(
                  onRefresh: _loadData,
                  color: _accent,
                  child: _buildTodayBody(),
                ),
                RefreshIndicator(
                  onRefresh: _loadCompletedData,
                  color: _accent,
                  child: _buildCompletedBody(),
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openAddPurchase(),
        backgroundColor: _accent,
        foregroundColor: _white,
        child: const Icon(Icons.add),
      ),
    );
  }

  // ── Shared date filter — mirrors the Purchase Quality Check screen.
  // The AM/PM session toggle sits in the same row, to the right of the
  // date box, and only appears on the "Purchase Completed" tab.
  Widget _dateBar() {
    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: SizedBox(
        height: 44,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: _border),
                  borderRadius: BorderRadius.circular(10),
                  color: _surface,
                ),
                child: Row(
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _shiftDate(-1),
                      child: const SizedBox(
                        width: 40,
                        child: Icon(Icons.chevron_left_rounded,
                            size: 22, color: _accent),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _pickDate,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.calendar_today_rounded,
                                size: 15, color: _accent),
                            const SizedBox(width: 8),
                            Text(
                              _dateLabel,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _shiftDate(1),
                      child: const SizedBox(
                        width: 40,
                        child: Icon(
                          Icons.chevron_right_rounded,
                          size: 22,
                          color: _accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_tabController.index == 1) ...[
              const SizedBox(width: 8),
              _sessionToggle(),
            ],
          ],
        ),
      ),
    );
  }

  // AM/PM session toggle — only relevant on the "Purchase Completed" tab
  // since get_purchase_qc_list is stored per session.
  Widget _sessionToggle() {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(10),
        color: _surface,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: ['AM', 'PM'].map((s) {
          final selected = _completedSession == s;
          return GestureDetector(
            onTap: () => _changeCompletedSession(s),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              alignment: Alignment.center,
              width: 40,
              decoration: BoxDecoration(
                color: selected ? _accent : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                s,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? _white : _inkLight,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  // TAB 1 — Today's Purchase List
  // ─────────────────────────────────────────────────────────────────────
  Widget _buildTodayBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _accent));
    }
    if (_error != null) {
      return ListView(
        children: [
          const SizedBox(height: 100),
          Icon(Icons.error_outline, color: _danger, size: 40),
          const SizedBox(height: 12),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _inkLight),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: ElevatedButton(
              onPressed: _loadData,
              style: ElevatedButton.styleFrom(backgroundColor: _accent),
              child: const Text('Retry'),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
      children: [
        if (_summary.totalProducts > 0) ...[
          _summaryRow(),
          const SizedBox(height: 14),
        ],
        if (_suppliers.isEmpty)
          _emptyState("No approved purchase requirements found for $_dateLabel.")
        else
          ..._suppliers.map(_supplierCard),
      ],
    );
  }

  // 4 square summary stat cards: Suppliers / Items / Pending / Completed
  Widget _summaryRow() {
    return Row(
      children: [
        _statCard(Icons.groups_rounded, '${_summary.totalSuppliers}', 'Suppliers'),
        const SizedBox(width: 8),
        _statCard(Icons.inventory_2_rounded, '${_summary.totalProducts}', 'Items'),
        const SizedBox(width: 8),
        _statCard(Icons.hourglass_bottom_rounded,
            '${_summary.totalPendingItems}', 'Pending'),
        const SizedBox(width: 8),
        _statCard(Icons.check_circle_rounded,
            '${_summary.totalCompletedItems}', 'Completed'),
      ],
    );
  }

  Widget _statCard(IconData icon, String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [_accent, _accentDeep],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 15, color: _white),
                const SizedBox(width: 5),
                Text(value,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800, color: _white)),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: const TextStyle(
                  fontSize: 10, fontWeight: FontWeight.w600, color: _white),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(String message) {
    return Padding(
      padding: const EdgeInsets.only(top: 60),
      child: Column(
        children: [
          const Icon(Icons.inbox_outlined, size: 48, color: _inkLight),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _inkLight),
          ),
        ],
      ),
    );
  }

  Widget _supplierCard(_PurchaseSupplier supplier) {
    final completed = supplier.completedProducts;
    final total = supplier.totalProducts;
    final allDone = supplier.pendingProducts == 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: _accentSoft,
              border: Border(left: BorderSide(color: _accent, width: 4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  supplier.supplierName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15.5,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 14,
                        runSpacing: 4,
                        children: [
                          _chipInfo(Icons.badge_outlined,
                              _shortSupplierId(supplier.supplierId)),
                          _chipInfo(
                            Icons.inventory_2_outlined,
                            '$total Products',
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: allDone
                            ? _success.withOpacity(0.12)
                            : _warning.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check_circle,
                              size: 13,
                              color: allDone ? _success : _warning),
                          const SizedBox(width: 5),
                          Text(
                            '$completed/$total',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: allDone ? _success : _warning,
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
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: supplier.products
                  .map((p) => _productTile(supplier, p))
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chipInfo(IconData icon, String text, {Color? color}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color ?? _inkLight),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(fontSize: 12, color: color ?? _inkLight),
        ),
      ],
    );
  }

  Widget _productTile(_PurchaseSupplier supplier, _PurchaseProduct product) {
    final isUpcoming =
        !product.completed && _isFutureDate(product.purchaseDate);
    final disabled = product.completed || isUpcoming;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: disabled
          ? null
          : () => _openAddPurchase(
        prefill: PurchaseEntryPrefill(
          purchaseDate: product.purchaseDate,
          purchaseSession: 'AM',
          categoryId: product.productCategoryId,
          categoryName: product.productCategoryName,
          productId: product.qsProductId,
          productName: product.qsProductName,
          supplierId: supplier.supplierId,
          supplierName: supplier.supplierName,
          unitId: product.unitId,
          unitName: product.unitName,
          quantity: '${product.approvedQty}',
          price: '${product.price}',
          rate: '${product.rate}',
          purReqId: product.purReqId,
        ),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _border),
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
                      Text(
                        product.qsProductName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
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
                              color: _white,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: _border),
                            ),
                            child: Text(
                              product.productCategoryName,
                              style: const TextStyle(
                                fontSize: 11,
                                color: _inkLight,
                              ),
                            ),
                          ),
                          if (isUpcoming)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: _white,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: _border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.schedule_rounded,
                                    size: 11,
                                    color: _inkLight,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    _formatDbDate(product.purchaseDate),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: _inkLight,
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
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: product.completed
                        ? _success.withOpacity(0.12)
                        : isUpcoming
                            ? _inkLight.withOpacity(0.12)
                            : _warning.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    product.completed
                        ? 'Completed'
                        : isUpcoming
                            ? 'Upcoming'
                            : 'Pending',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: product.completed
                          ? _success
                          : isUpcoming
                              ? _inkLight
                              : _warning,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _qtyRateAmountRow(
              qty: '${product.approvedQty} ${product.unitName}',
              rate: _formatCurrency(product.rate),
              amount: _formatCurrency(product.price),
            ),
          ],
        ),
      ),
    );
  }

  // Qty / Rate / Amount in a single row of three columns, matching the
  // Purchase Quality Check screen's Qty/Rate/Amount layout exactly.
  Widget _qtyRateAmountRow({
    required String qty,
    required String rate,
    required String amount,
  }) {
    return Row(
      children: [
        Expanded(child: _statCell('Qty', qty)),
        Expanded(child: _statCell('Rate', rate)),
        Expanded(child: _statCell('Amount', amount, valueColor: _accent)),
      ],
    );
  }

  Widget _statCell(String label, String value, {Color? valueColor}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 10, color: _inkLight, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: valueColor ?? _ink,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  // TAB 2 — Purchase Completed (get_purchase_qc_list, purchase fields only)
  // ─────────────────────────────────────────────────────────────────────
  Widget _buildCompletedBody() {
    if (_completedLoading && !_completedLoadedOnce) {
      return const Center(child: CircularProgressIndicator(color: _accent));
    }
    if (_completedError != null) {
      return ListView(
        children: [
          const SizedBox(height: 100),
          const Icon(Icons.error_outline, color: _danger, size: 40),
          const SizedBox(height: 12),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                _completedError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _inkLight),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: ElevatedButton(
              onPressed: _loadCompletedData,
              style: ElevatedButton.styleFrom(backgroundColor: _accent),
              child: const Text('Retry'),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
      children: [
        if (_completedSuppliers.isEmpty)
          _emptyState("No completed purchase entries found for $_dateLabel.")
        else
          ..._completedSuppliers.map(_completedSupplierCard),
      ],
    );
  }

  Widget _completedSupplierCard(_CompletedSupplier supplier) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: _accentSoft,
              border: Border(left: BorderSide(color: _accent, width: 4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  supplier.supplierName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15.5,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 14,
                        runSpacing: 4,
                        children: [
                          _chipInfo(Icons.badge_outlined,
                              _shortSupplierId(supplier.supplierId)),
                          _chipInfo(Icons.inventory_2_outlined,
                              '${supplier.items.length} Products'),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 170),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: _white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: _border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const Icon(Icons.person_outline,
                                size: 12, color: _inkLight),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                supplier.staffName.isEmpty
                                    ? '—'
                                    : '${supplier.staffName} (${supplier.staffId})',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _inkLight,
                                  height: 1.0,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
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
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children:
              supplier.items.map((i) => _completedItemTile(i)).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _completedItemTile(_CompletedItem item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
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
                    Text(
                      item.productName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: _white,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: _border),
                      ),
                      child: Text(
                        item.categoryName,
                        style: const TextStyle(fontSize: 11, color: _inkLight),
                      ),
                    ),
                  ],
                ),
              ),
              if (item.isMilk) ...[
                const SizedBox(width: 10),
                Text(
                  '${item.milkQty} ${item.unitName}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: _ink,
                  ),
                ),
              ],
            ],
          ),
          if (!item.isMilk) ...[
            const SizedBox(height: 10),
            _qtyRateAmountRow(
              qty: '${item.qty} ${item.unitName}',
              rate: _formatCurrency(item.rate),
              amount: _formatCurrency(item.amount),
            ),
          ],
          if (item.purchaseImages.isNotEmpty || item.billImages.isNotEmpty) ...[
            const SizedBox(height: 12),
            _photoHalves(item),
          ],
        ],
      ),
    );
  }

  // Purchase photo (left half) + bill photo (right half), each filling
  // its half of the row with no leftover empty space — matches the
  // Purchase Image / QC Image layout on the Quality Check screen.
  // Tapping either thumbnail opens the same full-screen swipeable viewer
  // used on the Purchase Approver screen, starting on the image tapped.
  Widget _photoHalves(_CompletedItem item) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _photoColumn(
            'Purchase Photos',
            item.purchaseImages,
            onTap: item.purchaseImages.isEmpty
                ? null
                : () => _viewImage(item, item.purchaseImages.first,
                'Purchase Image 1'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _photoColumn(
            'Bill Photos',
            item.billImages,
            onTap: item.billImages.isEmpty
                ? null
                : () =>
                _viewImage(item, item.billImages.first, 'Bill Image 1'),
          ),
        ),
      ],
    );
  }

  // Opens the same combined, swipeable, pinch-to-zoom image viewer used on
  // the Purchase Approver screen — a single gallery of every Purchase +
  // Bill photo for this item, starting on whichever photo was tapped.
  void _viewImage(_CompletedItem item, String imageName, String label) {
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
      builder: (_) => _CompletedImageViewerDialog(
        images: gallery,
        initialIndex: initialIndex,
      ),
    );
  }

  Widget _photoColumn(String label, List<String> images, {VoidCallback? onTap}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
              fontSize: 10, color: _inkLight, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 4),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: images.isEmpty ? null : onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: _border),
                borderRadius: BorderRadius.circular(10),
              ),
              child: images.isEmpty
                  ? Container(
                height: 150,
                width: double.infinity,
                color: _surface,
                child: const Center(
                  child: Icon(Icons.image_not_supported_outlined,
                      size: 22, color: _inkLight),
                ),
              )
                  : Stack(
                children: [
                  _PurchasePhoto(
                    imageName: images.first,
                    width: double.infinity,
                    height: 150,
                    fit: BoxFit.cover,
                  ),
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.45),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(Icons.zoom_in_rounded,
                          size: 14, color: _white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Full-screen image viewer — exact same pattern as the Purchase Approver
// screen's _ApproverImageViewerDialog: a black Dialog, PageView with
// pinch-to-zoom (InteractiveViewer), a pill header showing "label • i/n",
// prev/next chevrons, a download button, and a close button. No approve
// action here since this tab is read-only (purchases are already
// completed), so that part of the approver dialog is simply omitted.
// ─────────────────────────────────────────────────────────────────────────
class _CompletedImageViewerDialog extends StatefulWidget {
  final List<MapEntry<String, String>> images;
  final int initialIndex;

  const _CompletedImageViewerDialog({
    required this.images,
    required this.initialIndex,
  });

  @override
  State<_CompletedImageViewerDialog> createState() =>
      _CompletedImageViewerDialogState();
}

class _CompletedImageViewerDialogState
    extends State<_CompletedImageViewerDialog> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _inkLight = Color(0xFF6B7280);

  late final PageController _pageCtrl;
  late int _index;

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
                  child: Icon(Icons.image_not_supported_outlined,
                      size: 40, color: _inkLight))
            else
              PageView.builder(
                controller: _pageCtrl,
                itemCount: images.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.all(8),
                  child: InteractiveViewer(
                    child: _PurchasePhoto(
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
                            color: _white,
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
                            color: _white, size: 18),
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
                          color: _white, size: 18),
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
                          color: _white, size: 26),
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
                          color: _white, size: 26),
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

// ─────────────────────────────────────────────────────────────────────────
// Small self-contained image widget (purchase / bill photo thumbnails).
// Same proxy pattern as the Purchase Quality Check screen's image tiles.
// ─────────────────────────────────────────────────────────────────────────
class _PurchasePhoto extends StatefulWidget {
  final String imageName;
  final double width;
  final double height;
  final BoxFit fit;

  const _PurchasePhoto({
    required this.imageName,
    this.width = 64,
    this.height = 64,
    this.fit = BoxFit.cover,
  });

  @override
  State<_PurchasePhoto> createState() => _PurchasePhotoState();
}

class _PurchasePhotoState extends State<_PurchasePhoto> {
  bool _failed = false;
  String? _url;

  @override
  void initState() {
    super.initState();
    if (widget.imageName.isNotEmpty) {
      final cacheBust = DateTime.now().millisecondsSinceEpoch ~/ 60000;
      _url = '${ApiService.purchaseImageProxyUrl(widget.imageName)}&v=$cacheBust';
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
          color: const Color(0xFFF7F8FB),
          child: const Center(
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            ),
          ),
        );
      },
    );
  }

  Widget _placeholder() => Container(
    width: widget.width,
    height: widget.height,
    color: const Color(0xFFF7F8FB),
    child: const Icon(Icons.image_not_supported_outlined,
        size: 18, color: Color(0xFF6B7280)),
  );
}