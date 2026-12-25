// lib/screens/product_approval/product_approval_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../Products/AllProductScreen.dart' show ProductIcon;

// ─────────────────────────────────────────────────────────────────────────────
// API TAGS
//   get_pending_approval_list  → vcon: { search, page, per_page }
//   update_product_approval    → vcon: { product_id, action: approve|reject,
//                                        rejection_reason (reject only) }
// ─────────────────────────────────────────────────────────────────────────────

// ─────────────────────────────────────────────────────────────────────────────
// FORMAT HELPERS
// ─────────────────────────────────────────────────────────────────────────────
double _num(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;

/// null / "" / non-numeric → null (so a missing value is not shown as ₹0).
double? _numOrNull(dynamic v) {
  if (v == null) return null;
  return double.tryParse(v.toString());
}

String _moneyOrDash(double? v) => v == null ? '—' : _money(v);

/// ₹1,29,900 / ₹1,312.50 — Indian digit grouping, decimals only when needed.
String _money(num v, {bool signed = false}) {
  final neg = v < 0;
  final abs = v.abs().toDouble();
  final isWhole = abs == abs.roundToDouble();
  final fixed = isWhole ? abs.toStringAsFixed(0) : abs.toStringAsFixed(2);
  final parts = fixed.split('.');
  var intPart = parts[0];
  if (intPart.length > 3) {
    final last3 = intPart.substring(intPart.length - 3);
    var rest = intPart.substring(0, intPart.length - 3);
    rest = rest.replaceAllMapped(
      RegExp(r'(\d)(?=(\d\d)+$)'),
      (m) => '${m[1]},',
    );
    intPart = '$rest,$last3';
  }
  final body = parts.length > 1 ? '$intPart.${parts[1]}' : intPart;
  final sign = neg ? '-' : (signed && v > 0 ? '+' : '');
  return '$sign₹$body';
}

/// 0.25 → "0.25", 0.1 → "0.1", 1.0 → "1" (up to 3 decimals, no rounding to 1).
String _qtyText(num v) {
  var s = v.toStringAsFixed(3);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

String _prettyField(String f) {
  if (f.isEmpty) return f;
  final words = f.replaceAll('_', ' ').split(' ');
  return words
      .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

String _prettyDateTime(String raw) {
  final d = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
  if (d == null) return raw;
  const m = [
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
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final ap = d.hour >= 12 ? 'PM' : 'AM';
  final mm = d.minute.toString().padLeft(2, '0');
  return '${d.day} ${m[d.month - 1]} ${d.year}, $h12:$mm $ap';
}

String _prettyDate(String raw) {
  final d = DateTime.tryParse(raw);
  if (d == null) return raw;
  const m = [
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
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────
class _FieldChange {
  final String field;
  final String previous;
  final String current;
  const _FieldChange(this.field, this.previous, this.current);

  static List<_FieldChange> parseList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(
          (m) => _FieldChange(
            m['field']?.toString() ?? '',
            m['previous']?.toString() ?? '',
            m['current']?.toString() ?? '',
          ),
        )
        .toList();
  }
}

class _SpuPrice {
  final String spuId;
  final double marketPrice;
  final double nativerPrice;
  final String fromDate;
  final String toDate;
  final double? vsMarket;
  final double? vsNativer;
  final bool belowPurchaseCost;

  const _SpuPrice({
    required this.spuId,
    required this.marketPrice,
    required this.nativerPrice,
    required this.fromDate,
    required this.toDate,
    required this.vsMarket,
    required this.vsNativer,
    required this.belowPurchaseCost,
  });

  /// Discount amount = Market Price (MRP) − Nativer Price (our selling price).
  /// Computed on frontend for regular (SPU) products.
  double get discountPrice {
    final d = marketPrice - nativerPrice;
    return d > 0 ? d : 0;
  }

  /// Discount % = ((MRP − Our Price) / MRP) × 100.
  /// Computed on frontend for regular (SPU) products.
  double get discountPercent {
    if (marketPrice <= 0) return 0;
    final p = ((marketPrice - nativerPrice) / marketPrice) * 100;
    return p > 0 ? p : 0;
  }

  factory _SpuPrice.fromJson(Map<String, dynamic> j) {
    final vs = j['vs_recommended'];
    double? pick(String k) => vs is Map && vs[k] != null ? _num(vs[k]) : null;
    return _SpuPrice(
      spuId: j['spu_id']?.toString() ?? '',
      marketPrice: _num(j['market_price']),
      nativerPrice: _num(j['nativer_price']),
      fromDate: j['spu_from_date']?.toString() ?? '',
      toDate: j['spu_to_date']?.toString() ?? '',
      vsMarket: pick('market_price'),
      vsNativer: pick('nativer_price'),
      belowPurchaseCost: j['below_purchase_cost'] == true,
    );
  }

  static List<_SpuPrice> parseList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => _SpuPrice.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }
}

class _OfferPrice {
  final String offerId;
  final double mrpPrice;
  final double offerPrice;
  final double discountPrice;
  final double discountPercent;
  final String startDate;
  final String endDate;
  final double? vsRecommended;
  final bool belowPurchaseCost;

  const _OfferPrice({
    required this.offerId,
    required this.mrpPrice,
    required this.offerPrice,
    required this.discountPrice,
    required this.discountPercent,
    required this.startDate,
    required this.endDate,
    required this.vsRecommended,
    required this.belowPurchaseCost,
  });

  factory _OfferPrice.fromJson(Map<String, dynamic> j) {
    final vs = j['vs_recommended'];
    return _OfferPrice(
      offerId: j['offer_id']?.toString() ?? '',
      mrpPrice: _num(j['mrp_price']),
      offerPrice: _num(j['offer_price']),
      discountPrice: _num(j['discount_price']),
      discountPercent: _num(j['discount_percentage']),
      startDate: j['start_date']?.toString() ?? '',
      endDate: j['end_date']?.toString() ?? '',
      vsRecommended: vs is Map ? _numOrNull(vs['offer_price']) : null,
      belowPurchaseCost: j['below_purchase_cost'] == true,
    );
  }

  static List<_OfferPrice> parseList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => _OfferPrice.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }
}

class _ChildCost {
  final String productId;
  final String name;
  final double qty;
  final double unitPrice;
  final double purchasePrice;
  const _ChildCost(
    this.productId,
    this.name,
    this.qty,
    this.unitPrice,
    this.purchasePrice,
  );
}

class _PendingProduct {
  final String productId;
  final String productName;
  final String displayName;
  final String type; // Regular | Combo | ...
  final String categoryName;
  final String unit;
  final String submittedByName;
  final String submittedAt;
  final bool currentlyActive;

  final bool combosChanged;
  final bool priceChanged;
  final List<_FieldChange> productFields;
  final List<_FieldChange> comboSettings;
  final List<_SpuPrice> previousSpu;
  final List<_SpuPrice> proposedSpu;
  final List<_OfferPrice> proposedOffers;

  final double? purchasePrice;
  final double? recommendedPrice;
  final double marginPercent;
  final String costSource;
  final bool costComplete;
  final String costReason;
  final List<_ChildCost> children;

  const _PendingProduct({
    required this.productId,
    required this.productName,
    required this.displayName,
    required this.type,
    required this.categoryName,
    required this.unit,
    required this.submittedByName,
    required this.submittedAt,
    required this.currentlyActive,
    required this.combosChanged,
    required this.priceChanged,
    required this.productFields,
    required this.comboSettings,
    required this.previousSpu,
    required this.proposedSpu,
    required this.proposedOffers,
    required this.purchasePrice,
    required this.recommendedPrice,
    required this.marginPercent,
    required this.costSource,
    required this.costComplete,
    required this.costReason,
    required this.children,
  });

  bool get isCombo => type.toLowerCase() == 'combo';
  bool get belowCost =>
      proposedSpu.any((s) => s.belowPurchaseCost) ||
      proposedOffers.any((o) => o.belowPurchaseCost);
  String get title => displayName.trim().isNotEmpty ? displayName : productName;
  int get totalChanges =>
      productFields.length +
      comboSettings.length +
      (priceChanged ? proposedSpu.length + proposedOffers.length : 0);

  factory _PendingProduct.fromJson(Map<String, dynamic> j) {
    final changes = j['changes'] is Map ? j['changes'] as Map : const {};
    final price = changes['price'] is Map ? changes['price'] as Map : const {};
    final prev = price['previous'] is Map ? price['previous'] as Map : const {};
    final prop = price['proposed'] is Map ? price['proposed'] as Map : const {};
    final summary =
        j['change_summary'] is Map ? j['change_summary'] as Map : const {};
    final cost =
        j['purchase_cost'] is Map ? j['purchase_cost'] as Map : const {};
    final submitted =
        j['submitted_by'] is Map ? j['submitted_by'] as Map : const {};
    final active = j['active'] is Map ? j['active'] as Map : const {};

    final rawChildren = cost['children'];
    final children =
        rawChildren is List
            ? rawChildren
                .whereType<Map>()
                .map(
                  (c) => _ChildCost(
                    c['product_id']?.toString() ?? '',
                    c['product_name']?.toString() ?? '',
                    _num(c['qs_qty']),
                    _num(c['unit_price']),
                    _num(c['purchase_price']),
                  ),
                )
                .toList()
            : <_ChildCost>[];

    return _PendingProduct(
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      displayName: j['display_name']?.toString() ?? '',
      type: j['type']?.toString() ?? 'Regular',
      categoryName: j['category_name']?.toString() ?? '',
      unit: j['unit']?.toString() ?? '',
      submittedByName: submitted['name']?.toString() ?? '—',
      submittedAt: j['submitted_at']?.toString() ?? '',
      currentlyActive: active['current']?.toString() == 'true',
      combosChanged: summary['combo_settings_changed'] == true,
      priceChanged: summary['price_changed'] == true,
      productFields: _FieldChange.parseList(changes['product_fields']),
      comboSettings: _FieldChange.parseList(changes['combo_settings']),
      previousSpu: _SpuPrice.parseList(prev['spu']),
      proposedSpu: _SpuPrice.parseList(prop['spu']),
      proposedOffers: _OfferPrice.parseList(prop['offer']),
      purchasePrice: _numOrNull(j['purchase_price']),
      recommendedPrice: _numOrNull(j['recommended_sales_price']),
      marginPercent: _num(cost['margin_percent']),
      costSource: cost['source']?.toString() ?? '',
      costComplete: cost['is_complete'] != false,
      costReason: cost['reason']?.toString() ?? '',
      children: children,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class ProductApprovalScreen extends StatefulWidget {
  final Map<String, dynamic> employee;
  const ProductApprovalScreen({super.key, required this.employee});

  @override
  State<ProductApprovalScreen> createState() => _ProductApprovalScreenState();
}

class _ProductApprovalScreenState extends State<ProductApprovalScreen> {
  final ApiService _apiService = ApiService();

  // Theme — identical palette to ProjectionScreen
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);

  static const int _perPage = 10;

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scroll = ScrollController();
  Timer? _debounce;

  List<_PendingProduct> _items = [];
  Map<String, int> _typeCounts = {};
  int _totalRecords = 0;

  String _search = '';
  String _typeFilter = 'all';

  int _page = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  String _error = '';
  int _token = 0;

  final Set<String> _processing = {};

  List<_PendingProduct> get _visible =>
      _typeFilter == 'all'
          ? _items
          : _items.where((p) => p.type == _typeFilter).toList();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _searchController.dispose();
    super.dispose();
  }

  // ==================== API: LIST ====================
  Future<void> _load({bool loadMore = false, bool showShimmer = true}) async {
    if (!mounted) return;
    if (loadMore && (_loading || _loadingMore || !_hasMore)) return;

    final int token = loadMore ? _token : ++_token;
    final int pageToLoad = loadMore ? _page + 1 : 1;

    setState(() {
      if (loadMore) {
        _loadingMore = true;
        _loadMoreFailed = false;
      } else {
        if (showShimmer) _loading = true;
        _loadingMore = false;
        _loadMoreFailed = false;
        _error = '';
      }
    });

    try {
      final response = await _apiService.callApi(
        requestTag: 'get_pending_approval_list',
        vcon: {'search': _search, 'page': pageToLoad, 'per_page': _perPage},
        requireAuth: true,
      );
      if (!mounted || token != _token) return;

      final content =
          response['content'] is Map
              ? Map<String, dynamic>.from(response['content'] as Map)
              : <String, dynamic>{};

      if (content['error'] == true) {
        setState(() {
          if (loadMore) {
            _loadingMore = false;
            _loadMoreFailed = true;
          } else {
            _error = content['message']?.toString() ?? 'Failed to load list';
            _loading = false;
          }
        });
        return;
      }

      final raw = content['pending_products'];
      final pageItems =
          raw is List
              ? raw
                  .whereType<Map>()
                  .map(
                    (m) =>
                        _PendingProduct.fromJson(Map<String, dynamic>.from(m)),
                  )
                  .toList()
              : <_PendingProduct>[];

      final pg =
          content['pagination'] is Map
              ? content['pagination'] as Map
              : const {};
      final rawTypes = content['pending_by_type'];

      setState(() {
        if (loadMore) {
          final seen = _items.map((e) => e.productId).toSet();
          _items = [
            ..._items,
            ...pageItems.where((p) => seen.add(p.productId)),
          ];
          _loadingMore = false;
        } else {
          _items = pageItems;
          _loading = false;
        }
        if (rawTypes is Map) {
          _typeCounts = rawTypes.map(
            (k, v) => MapEntry(k.toString(), int.tryParse('$v') ?? 0),
          );
        }
        _totalRecords =
            int.tryParse(pg['total_records']?.toString() ?? '') ??
            _items.length;
        _page = pageToLoad;
        _hasMore = pg['has_next'] == true;
        if (_typeFilter != 'all' && !_typeCounts.containsKey(_typeFilter)) {
          _typeFilter = 'all';
        }
      });

      WidgetsBinding.instance.addPostFrameCallback((_) => _loadMoreIfShort());
    } catch (e) {
      if (!mounted || token != _token) return;
      setState(() {
        if (loadMore) {
          _loadingMore = false;
          _loadMoreFailed = true;
        } else {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
        }
      });
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    if (p.pixels < p.maxScrollExtent - 300) return;
    if (_hasMore && !_loading && !_loadingMore && !_loadMoreFailed) {
      _load(loadMore: true);
    }
  }

  void _loadMoreIfShort() {
    if (!mounted || !_scroll.hasClients) return;
    if (!_hasMore || _loading || _loadingMore || _loadMoreFailed) return;
    if (_scroll.position.maxScrollExtent <= 0) _load(loadMore: true);
  }

  // ==================== API: APPROVE / REJECT ====================
  Future<void> _submit(
    _PendingProduct p,
    String action, {
    String? reason,
  }) async {
    if (_processing.contains(p.productId)) return;
    setState(() => _processing.add(p.productId));

    try {
      final vcon = <String, dynamic>{
        'product_id': p.productId,
        'action': action,
      };
      if (action == 'reject') vcon['rejection_reason'] = reason ?? '';

      final response = await _apiService.callApi(
        requestTag: 'update_product_approval',
        vcon: vcon,
        requireAuth: true,
      );
      if (!mounted) return;

      final content =
          response['content'] is Map
              ? Map<String, dynamic>.from(response['content'] as Map)
              : <String, dynamic>{};

      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ?? 'Action failed',
          _danger,
          seconds: 3,
        );
      } else {
        HapticFeedback.mediumImpact();
        setState(() {
          _items.removeWhere((e) => e.productId == p.productId);
          final left = (_typeCounts[p.type] ?? 1) - 1;
          if (left <= 0) {
            _typeCounts.remove(p.type);
            if (_typeFilter == p.type) _typeFilter = 'all';
          } else {
            _typeCounts[p.type] = left;
          }
          if (_totalRecords > 0) _totalRecords--;
        });
        _showSnack(
          content['message']?.toString() ??
              (action == 'approve' ? 'Product approved' : 'Product rejected'),
          action == 'approve' ? _success : _danger,
        );
        // List became too short / page emptied → pull more from the server.
        if (_items.length < _perPage && _hasMore) {
          _load(loadMore: true);
        } else if (_items.isEmpty && _totalRecords > 0) {
          _load(showShimmer: false);
        }
      }
    } catch (e) {
      if (mounted) {
        _showSnack(
          e.toString().replaceFirst('Exception: ', ''),
          _danger,
          seconds: 3,
        );
      }
    } finally {
      if (mounted) setState(() => _processing.remove(p.productId));
    }
  }

  /// Card tap → detail sheet (edited details + Reject / Approve at the bottom).
  Future<void> _openDetails(_PendingProduct p) async {
    HapticFeedback.selectionClick();
    final decision = await showModalBottomSheet<_ApprovalDecision>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ProductDetailSheet(product: p),
    );
    if (decision == null || !mounted) return;
    _submit(p, decision.action, reason: decision.reason);
  }

  void _showSnack(String msg, Color color, {int seconds = 2}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: const TextStyle(fontWeight: FontWeight.w600, color: _white),
          ),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          duration: Duration(seconds: seconds),
        ),
      );
  }

  // ==================== BUILD ====================
  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildSearchBar(),
            if (!_loading && _error.isEmpty && _typeCounts.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: _buildTypeTiles(),
              ),
            Expanded(
              child:
                  _loading
                      ? _buildShimmer()
                      : _error.isNotEmpty
                      ? _buildError()
                      : visible.isEmpty
                      ? _buildEmpty()
                      : _buildList(visible),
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
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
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
                colors: [_accent, _accentDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.fact_check_rounded,
              color: _white,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Product Approval',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            const Icon(Icons.search_rounded, size: 19, color: _inkLight),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _searchController,
                decoration: const InputDecoration(
                  hintText: 'Search by product name or ID...',
                  border: InputBorder.none,
                  isDense: true,
                ),
                style: const TextStyle(fontSize: 13, color: _ink),
                onChanged: (v) {
                  setState(() => _search = v);
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 400), () {
                    if (mounted) _load(showShimmer: false);
                  });
                },
              ),
            ),
            if (_search.isNotEmpty)
              GestureDetector(
                onTap: () {
                  _debounce?.cancel();
                  setState(() {
                    _searchController.clear();
                    _search = '';
                  });
                  _load(showShimmer: false);
                },
                child: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: _inkLight,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Type tiles — same rectangular counter style as the Projection status row.
  Color _typeColor(String t) {
    switch (t.toLowerCase()) {
      case 'combo':
        return _accentDeep;
      case 'regular':
        return const Color(0xFF14B8A6);
      default:
        return const Color(0xFFF59E0B);
    }
  }

  IconData _typeIcon(String t) {
    switch (t.toLowerCase()) {
      case 'combo':
        return Icons.inventory_2_rounded;
      case 'regular':
        return Icons.shopping_bag_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  Widget _buildTypeTiles() {
    final tiles = <Widget>[
      _typeTile('all', 'All', _totalRecords, _accent, Icons.grid_view_rounded),
      for (final e in _typeCounts.entries)
        _typeTile(e.key, e.key, e.value, _typeColor(e.key), _typeIcon(e.key)),
    ];
    return Row(
      children: [
        for (int i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: tiles[i]),
        ],
      ],
    );
  }

  Widget _typeTile(
    String key,
    String label,
    int count,
    Color color,
    IconData icon,
  ) {
    final active = _typeFilter == key;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _typeFilter = key);
        if (_scroll.hasClients) _scroll.jumpTo(0);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: active ? color : color.withOpacity(0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? color : color.withOpacity(0.35)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: active ? _white : color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: active ? _white : color,
                ),
              ),
            ),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: active ? _white : color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList(List<_PendingProduct> items) {
    final showFooter = _hasMore || _loadingMore || _loadMoreFailed;
    return RefreshIndicator(
      color: _accent,
      onRefresh: () => _load(showShimmer: false),
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: items.length + (showFooter ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          if (i >= items.length) return _buildFooter();
          final p = items[i];
          return _ApprovalCard(
            key: ValueKey(p.productId),
            product: p,
            processing: _processing.contains(p.productId),
            onTap: () => _openDetails(p),
          );
        },
      ),
    );
  }

  Widget _buildFooter() {
    if (_loadMoreFailed) {
      return Center(
        child: TextButton.icon(
          onPressed: () => _load(loadMore: true),
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Could not load more. Tap to retry'),
        ),
      );
    }
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      ),
    );
  }

  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: 4,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, __) => const _ShimmerCard(),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded, size: 48, color: _danger),
            const SizedBox(height: 16),
            Text(
              _error,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _inkLight),
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: _load,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: _accent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text('Retry', style: TextStyle(color: _white)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    final searching = _search.isNotEmpty;
    return RefreshIndicator(
      color: _accent,
      onRefresh: () => _load(showShimmer: false),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(height: MediaQuery.of(context).size.height * 0.15),
          Icon(
            searching ? Icons.search_off_rounded : Icons.verified_rounded,
            size: 56,
            color: searching ? _inkLight : _success,
          ),
          const SizedBox(height: 14),
          Text(
            searching ? 'No matching products' : 'All caught up!',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            searching
                ? 'Try a different name or product ID'
                : 'There are no products waiting for approval',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: _inkLight),
          ),
        ],
      ),
    );
  }
}

/// Text that renders every "₹" as a smaller, grey symbol followed by a space,
/// e.g. "₹1,299" → small grey ₹ + " 1,299" (number keeps the given style).
class _RupeeText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  const _RupeeText(
    this.text, {
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  static const Color _symbolGrey = Color(0xFF9AA1AC);

  @override
  Widget build(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;
    if (!text.contains('₹')) {
      return Text(
        text,
        style: base,
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign,
      );
    }
    final symbolSize = (base.fontSize ?? 14) * 0.72;
    final parts = text.split('₹');
    final spans = <InlineSpan>[TextSpan(text: parts.first)];
    for (int i = 1; i < parts.length; i++) {
      spans.add(
        TextSpan(
          text: '₹',
          style: TextStyle(
            fontSize: symbolSize,
            color: _symbolGrey,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      spans.add(TextSpan(text: ' ${parts[i]}'));
    }
    return Text.rich(
      TextSpan(style: base, children: spans),
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}

/// Static placeholder (same look as ProductIcon's fallback) — never hits the
/// network. Used for combo child products.
class _DefaultProductIcon extends StatelessWidget {
  final double size;
  const _DefaultProductIcon({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F2F7),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        'default.png',
        fit: BoxFit.contain,
        errorBuilder:
            (_, __, ___) => Icon(
              Icons.inventory_2_rounded,
              size: size * 0.6,
              color: const Color(0xFF9AA1AC),
            ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHARED SMALL WIDGETS
// ─────────────────────────────────────────────────────────────────────────────
Widget _pillWidget(String text, Color color, {IconData? icon}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
        ],
        Text(
          text,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    ),
  );
}

/// What the detail sheet hands back to the screen.
class _ApprovalDecision {
  final String action; // 'approve' | 'reject'
  final String? reason;
  const _ApprovalDecision(this.action, [this.reason]);
}

/// Small popup that previews a product's icon at a larger size.
void _showIconPreview(BuildContext context, _PendingProduct p) {
  HapticFeedback.selectionClick();
  showDialog(
    context: context,
    barrierColor: Colors.black.withOpacity(0.55),
    builder: (_) => _IconPreviewDialog(product: p),
  );
}

class _IconPreviewDialog extends StatelessWidget {
  final _PendingProduct product;
  const _IconPreviewDialog({required this.product});

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);

  @override
  Widget build(BuildContext context) {
    final side = (MediaQuery.of(context).size.width - 120).clamp(180.0, 280.0);
    return Dialog(
      backgroundColor: _white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    product.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: _inkLight,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: side,
              height: side,
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _border),
              ),
              clipBehavior: Clip.antiAlias,
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: ProductIcon(
                  productId: product.productId,
                  width: side,
                  height: side,
                  fit: BoxFit.contain,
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
// LIST CARD — compact summary only. Tap → opens the detail sheet where the
// edited details and the Reject / Approve buttons live.
// ─────────────────────────────────────────────────────────────────────────────
class _ApprovalCard extends StatelessWidget {
  final _PendingProduct product;
  final bool processing;
  final VoidCallback onTap;

  const _ApprovalCard({
    super.key,
    required this.product,
    required this.processing,
    required this.onTap,
  });

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFF9AA1AC);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);

  _PendingProduct get p => product;
  Color get _typeColor => p.isCombo ? _accentDeep : const Color(0xFF14B8A6);

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: processing ? 0.55 : 1,
      child: Container(
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color:
                p.belowCost
                    ? _danger.withOpacity(0.35)
                    : _border.withOpacity(0.6),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: processing ? null : onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _header(context),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: Divider(height: 1, color: _border),
                ),
                _footer(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _showIconPreview(context, p),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ProductIcon(
                productId: p.productId,
                width: 40,
                height: 40,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                if (p.categoryName.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    p.categoryName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: _inkLight,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.person_outline_rounded,
                      size: 12,
                      color: _inkLighter,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '${p.submittedByName} · ${_prettyDateTime(p.submittedAt)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: _inkLighter,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _pillWidget(p.type, _typeColor),
        ],
      ),
    );
  }

  Widget _footer() {
    final chips = <Widget>[
      if (p.priceChanged)
        _pillWidget('Price change', _accent, icon: Icons.sell_rounded),
      if (p.combosChanged)
        _pillWidget('Combo settings', _accentDeep, icon: Icons.tune_rounded),
      if (p.productFields.isNotEmpty)
        _pillWidget(
          '${p.productFields.length} field${p.productFields.length > 1 ? 's' : ''} edited',
          _warning,
          icon: Icons.edit_note_rounded,
        ),
      if (p.belowCost)
        _pillWidget('Below cost', _danger, icon: Icons.warning_amber_rounded),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      child: Row(
        children: [
          Expanded(
            child:
                chips.isEmpty
                    ? const Text(
                      'Tap to review',
                      style: TextStyle(fontSize: 12, color: _inkLight),
                    )
                    : Wrap(spacing: 6, runSpacing: 6, children: chips),
          ),
          const SizedBox(width: 8),
          if (processing)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            )
          else
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Review',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _accent,
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 20, color: _accent),
              ],
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DETAIL SHEET — opens when a card is tapped. Shows everything that was
// edited, with Reject / Approve pinned at the bottom.
// ─────────────────────────────────────────────────────────────────────────────
class _ProductDetailSheet extends StatelessWidget {
  final _PendingProduct product;
  const _ProductDetailSheet({required this.product});

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFF9AA1AC);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);

  _PendingProduct get p => product;
  Color get _typeColor => p.isCombo ? _accentDeep : const Color(0xFF14B8A6);

  // ── Actions ──
  Future<void> _approve(BuildContext context) async {
    HapticFeedback.lightImpact();
    // Extra safety net only when selling below purchase cost.
    if (p.belowCost) {
      final ok = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _ApproveSheet(product: p),
      );
      if (ok != true) return;
    }
    if (context.mounted) {
      Navigator.pop(context, const _ApprovalDecision('approve'));
    }
  }

  Future<void> _reject(BuildContext context) async {
    HapticFeedback.lightImpact();
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RejectSheet(product: p),
    );
    if (reason != null && reason.trim().isNotEmpty && context.mounted) {
      Navigator.pop(context, _ApprovalDecision('reject', reason.trim()));
    }
  }

  // ── Build ──
  @override
  Widget build(BuildContext context) {
    final edits = <MapEntry<bool, _FieldChange>>[
      ...p.comboSettings.map((c) => MapEntry(true, c)),
      ...p.productFields.map((c) => MapEntry(false, c)),
    ];

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                decoration: BoxDecoration(
                  color: _border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              _header(context),
              const Divider(height: 1, color: _border),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                  children: [
                    _changeChips(),
                    _sectionTitle('Purchase & recommended'),
                    _costSection(),
                    if (p.proposedOffers.isNotEmpty ||
                        p.proposedSpu.isNotEmpty) ...[
                      _sectionTitle('Our price'),
                      for (final o in p.proposedOffers) _offerBlock(o),
                      for (final s in p.proposedSpu) _priceBlock(s),
                    ],
                    if (p.belowCost) ...[
                      const SizedBox(height: 4),
                      _costWarning(),
                    ],
                    if (p.isCombo && p.children.isNotEmpty) ...[
                      _comboTitle(),
                      _comboChildren(),
                    ],
                    if (edits.isNotEmpty) ...[
                      _sectionTitle('Edited details (${edits.length})'),
                      _editsTable(edits),
                    ],
                  ],
                ),
              ),
              _actionBar(context),
            ],
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _showIconPreview(context, p),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ProductIcon(
                productId: p.productId,
                width: 42,
                height: 42,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    _pillWidget(p.type, _typeColor),
                    if (p.categoryName.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          p.categoryName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: _inkLight,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.person_outline_rounded,
                      size: 12,
                      color: _inkLighter,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Submitted by ${p.submittedByName} · ${_prettyDateTime(p.submittedAt)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: _inkLighter,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded, color: _inkLight),
            splashRadius: 20,
          ),
        ],
      ),
    );
  }

  Widget _changeChips() {
    final chips = <Widget>[
      if (p.priceChanged)
        _pillWidget('Price change', _accent, icon: Icons.sell_rounded),
      if (p.combosChanged)
        _pillWidget('Combo settings', _accentDeep, icon: Icons.tune_rounded),
      if (p.productFields.isNotEmpty)
        _pillWidget(
          '${p.productFields.length} field${p.productFields.length > 1 ? 's' : ''} edited',
          _warning,
          icon: Icons.edit_note_rounded,
        ),
      if (!p.currentlyActive)
        _pillWidget(
          'Inactive until approved',
          _inkLight,
          icon: Icons.pause_circle_rounded,
        ),
    ];
    if (chips.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 6, runSpacing: 6, children: chips);
  }

  Widget _sectionTitle(String t) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(
        t.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: _inkLight,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _costWarning() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _danger.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _danger.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, size: 18, color: _danger),
          const SizedBox(width: 8),
          Expanded(
            child: _RupeeText(
              'Proposed price is below the purchase cost${p.purchasePrice != null ? ' of ${_money(p.purchasePrice!)}' : ''}. Approving will sell at a loss.',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _danger,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Our price card ──
  //   left  : "Hyviun Price" → offer price (offer) / nativer price (regular)
  //   right : row 1 → MRP, row 2 → Discount (offer only)
  Widget _offerBlock(_OfferPrice o) => _ourPriceCard(
    isOffer: true,
    from: o.startDate,
    to: o.endDate,
    ourPrice: o.offerPrice,
    delta: o.vsRecommended,
    mrp: o.mrpPrice,
    discountAmount: o.discountPrice,
    discountPercent: o.discountPercent,
  );

  Widget _priceBlock(_SpuPrice s) => _ourPriceCard(
    isOffer: false,
    from: s.fromDate,
    to: s.toDate,
    ourPrice: s.nativerPrice,
    delta: s.vsNativer,
    mrp: s.marketPrice,
    discountAmount: s.discountPrice,
    discountPercent: s.discountPercent,
  );

  Widget _ourPriceCard({
    required bool isOffer,
    required String from,
    required String to,
    required double ourPrice,
    required double? delta,
    required double mrp,
    double discountAmount = 0,
    double discountPercent = 0,
  }) {
    const labelStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w800,
      color: _ink,
    );
    final showDiscount = isOffer || discountAmount > 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // date range + plain type text
          Row(
            children: [
              const Icon(Icons.event_rounded, size: 13, color: _inkLight),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  '${_prettyDate(from)}  →  ${_prettyDate(to)}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _inkLight,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _accent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isOffer ? 'Offer' : 'Regular',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // left: big Hyviun price | right: MRP row + Discount row
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── left: Hyviun Price (big) + recommended difference ──
                Expanded(
                  flex: 5,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Hyviun Price', style: labelStyle),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: _RupeeText(
                          _money(ourPrice),
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            color: _success,
                            letterSpacing: -0.6,
                          ),
                        ),
                      ),
                      if (delta != null) ...[
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: _deltaText(delta),
                        ),
                      ],
                    ],
                  ),
                ),
                Container(
                  width: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  color: _border,
                ),
                // ── right: stacked → MRP / value, then Discount / value (slim) ──
                Expanded(
                  flex: 5,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'MRP',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: _inkLight,
                        ),
                      ),
                      const SizedBox(height: 1),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: _RupeeText(
                          _money(mrp),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: _ink,
                            decoration:
                                showDiscount
                                    ? TextDecoration.lineThrough
                                    : null,
                            decorationColor: _inkLight,
                          ),
                        ),
                      ),
                      // Discount tile + value — offers always, regulars only
                      // when a discount actually exists (frontend calc).
                      if (showDiscount) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'Discount',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: _inkLight,
                          ),
                        ),
                        const SizedBox(height: 1),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: _RupeeText(
                            '${_money(discountAmount)} off · ${_qtyText(discountPercent)}%',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: _success,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Plain text (no box): ↓ ₹ 47 vs recommended
  Widget _deltaText(double delta) {
    final isNeg = delta < 0;
    final c = isNeg ? _danger : _success;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isNeg ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
          size: 12,
          color: c,
        ),
        const SizedBox(width: 2),
        _RupeeText(
          _money(delta.abs()),
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: c,
          ),
        ),
        const SizedBox(width: 5),
        const Text(
          'vs recommended',
          style: TextStyle(fontSize: 10, color: _inkLighter),
        ),
      ],
    );
  }

  // ── Purchase cost + recommended price ──
  Widget _costSection() {
    final note =
        !p.costComplete
            ? (p.costReason.isNotEmpty
                ? p.costReason
                : 'Purchase cost is incomplete')
            : '';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _costItem(
                  'Purchase cost',
                  _moneyOrDash(p.purchasePrice),
                ),
              ),
              Expanded(
                child: _costItem(
                  'Recommended (${p.marginPercent.toStringAsFixed(0)}% margin)',
                  _moneyOrDash(p.recommendedPrice),
                ),
              ),
            ],
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: _warning,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    note,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: _warning,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── "10 combo products · Total purchase cost ₹420.89" ──
  Widget _comboTitle() {
    final total =
        p.purchasePrice ??
        p.children.fold<double>(0, (a, c) => a + c.purchasePrice);
    final n = p.children.length;
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$n COMBO PRODUCT${n == 1 ? '' : 'S'}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: _inkLight,
                letterSpacing: 0.6,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _accentSoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: _RupeeText(
              'Purchase cost ${_money(total)}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: _accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Combo child products ──
  Widget _comboChildren() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _accentSoft.withOpacity(0.5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final c in p.children)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  // combo children: static default icon (no network call)
                  const _DefaultProductIcon(size: 30),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                  ),
                  _RupeeText(
                    '${_qtyText(c.qty)} × ${_money(c.unitPrice)}',
                    style: const TextStyle(fontSize: 11.5, color: _inkLight),
                  ),
                  const SizedBox(width: 10),
                  _RupeeText(
                    _money(c.purchasePrice),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ],
              ),
            ),
          if (!p.costComplete)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Some purchase prices are missing',
                style: TextStyle(fontSize: 11, color: _danger),
              ),
            ),
        ],
      ),
    );
  }

  Widget _costItem(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: _inkLight,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        _RupeeText(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
      ],
    );
  }

  // ── Before / after table: Field | Before | After ──
  Widget _editsTable(List<MapEntry<bool, _FieldChange>> edits) {
    String fmt(String v, bool isMoney) {
      if (v.trim().isEmpty) return '—';
      final n = double.tryParse(v);
      return isMoney && n != null ? _money(n) : v;
    }

    Widget cell(
      String text, {
      Color color = _ink,
      FontWeight weight = FontWeight.w500,
      double size = 12,
    }) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: _RupeeText(
          text,
          style: TextStyle(
            fontSize: size,
            fontWeight: weight,
            color: color,
            height: 1.35,
          ),
        ),
      );
    }

    TableRow headerRow() => TableRow(
      decoration: const BoxDecoration(color: _surface),
      children: [
        cell('Field', color: _inkLight, weight: FontWeight.w800, size: 11.5),
        cell('Before', color: _danger, weight: FontWeight.w800, size: 11.5),
        cell('After', color: _success, weight: FontWeight.w800, size: 11.5),
      ],
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Table(
        border: TableBorder.all(
          color: _border,
          borderRadius: BorderRadius.circular(12),
        ),
        columnWidths: const {
          0: FlexColumnWidth(2.2),
          1: FlexColumnWidth(3),
          2: FlexColumnWidth(3),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.top,
        children: [
          headerRow(),
          for (final e in edits)
            TableRow(
              children: [
                cell(_prettyField(e.value.field), weight: FontWeight.w700),
                cell(fmt(e.value.previous, e.key), color: _danger),
                cell(
                  fmt(e.value.current, e.key),
                  color: _success,
                  weight: FontWeight.w600,
                ),
              ],
            ),
        ],
      ),
    );
  }

  // ── Bottom action bar ──
  Widget _actionBar(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: _white,
        border: Border(top: BorderSide(color: _border)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: () => _reject(context),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Reject'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _danger,
                    side: BorderSide(color: _danger.withOpacity(0.5)),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: () => _approve(context),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Approve'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _success,
                    foregroundColor: _white,
                    elevation: 0,
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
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
// BOTTOM SHEETS
// ─────────────────────────────────────────────────────────────────────────────
Widget _sheetShell({required BuildContext context, required Widget child}) {
  return Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
    child: Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFE4E8F0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    ),
  );
}

class _ApproveSheet extends StatelessWidget {
  final _PendingProduct product;
  const _ApproveSheet({required this.product});

  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _border = Color(0xFFE4E8F0);

  @override
  Widget build(BuildContext context) {
    final p = product;
    return _sheetShell(
      context: context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _success.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.check_circle_rounded, color: _success),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Approve this product?',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            p.title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            p.isCombo
                ? 'The combo and its ${p.children.length} child products will go live together.'
                : 'The proposed changes will go live for this product.',
            style: const TextStyle(fontSize: 13, color: _inkLight, height: 1.4),
          ),
          if (p.belowCost) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _danger.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _danger.withOpacity(0.25)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 18, color: _danger),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'This price is below the purchase cost. Are you sure?',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _danger,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _inkLight,
                      side: const BorderSide(color: _border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _success,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      p.belowCost ? 'Approve anyway' : 'Yes, approve',
                      style: const TextStyle(fontWeight: FontWeight.w700),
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

class _RejectSheet extends StatefulWidget {
  final _PendingProduct product;
  const _RejectSheet({required this.product});

  @override
  State<_RejectSheet> createState() => _RejectSheetState();
}

class _RejectSheetState extends State<_RejectSheet> {
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _danger = Color(0xFFEF4444);

  final TextEditingController _ctrl = TextEditingController();

  static const List<String> _quick = [
    'Price is below the recommended price',
    'Price is below purchase cost',
    'Incorrect product details',
    'Wrong date range',
  ];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = _ctrl.text.trim().isNotEmpty;
    return _sheetShell(
      context: context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _danger.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.cancel_rounded, color: _danger),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Reject product',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    Text(
                      widget.product.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: _inkLight),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Reason (required)',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final q in _quick)
                GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _ctrl.text = q;
                      _ctrl.selection = TextSelection.collapsed(
                        offset: q.length,
                      );
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color:
                          _ctrl.text == q
                              ? _danger.withOpacity(0.12)
                              : _surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _ctrl.text == q ? _danger : _border,
                      ),
                    ),
                    child: Text(
                      q,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: _ctrl.text == q ? _danger : _inkLight,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            maxLines: 3,
            maxLength: 250,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 13.5, color: _ink),
            decoration: InputDecoration(
              hintText: 'Tell the submitter why this was rejected…',
              hintStyle: const TextStyle(fontSize: 13, color: _inkLight),
              filled: true,
              fillColor: _surface,
              contentPadding: const EdgeInsets.all(12),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _danger, width: 1.4),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _inkLight,
                      side: const BorderSide(color: _border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton(
                    onPressed:
                        valid ? () => Navigator.pop(context, _ctrl.text) : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _danger,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: _danger.withOpacity(0.3),
                      disabledForegroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Reject product',
                      style: TextStyle(fontWeight: FontWeight.w700),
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
// SHIMMER (same pulse as ProjectionScreen, taller to fit an approval card)
// ─────────────────────────────────────────────────────────────────────────────
class _ShimmerCard extends StatefulWidget {
  const _ShimmerCard();

  @override
  State<_ShimmerCard> createState() => _ShimmerCardState();
}

class _ShimmerCardState extends State<_ShimmerCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
    _anim = Tween<double>(
      begin: 0.35,
      end: 0.85,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _bar(Color c, double h, {double? w}) => Container(
    height: h,
    width: w ?? double.infinity,
    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(6)),
  );

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) {
        final c =
            Color.lerp(
              const Color(0xFFE4E8F0),
              const Color(0xFFF6F7FA),
              _anim.value,
            )!;
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE4E8F0)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _bar(c, 12),
                        const SizedBox(height: 8),
                        _bar(c, 10, w: 120),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _bar(c, 64),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: _bar(c, 40)),
                  const SizedBox(width: 10),
                  Expanded(flex: 2, child: _bar(c, 40)),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
