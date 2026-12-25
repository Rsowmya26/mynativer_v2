import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import 'product_detail_screen.dart';

// ---------- Design tokens (same as healthy_shopping_screen.dart) ----------
const Color _bg = Color(0xFFF1F5EF);
const Color _ink = Color(0xFF14261C);
const Color _mute = Color(0xFF667A6E);
const Color _line = Color(0xFFE3EAE2);
const Color _brand = Color(0xFF176B3F);
const Color _brandSoft = Color(0xFFE8F5E9);
const Color _sOk = Color(0xFF2E9E5B);
const Color _sMid = Color(0xFFE9A21F);
const Color _sBad = Color(0xFFE8833A);
const Color _red = Color(0xFFD64545);
const Color _pageBg = Color(0xFFF5F7F4); // screen background behind the cards
const Color _offRed = Color(0xFFD81B60); // "x% OFF" text
const Color _preOrange = Color(0xFFF29D1A); // Pre Order badge / BOOK NOW

// =============================================================================
// API CONTRACT  (edit ONLY this block when you send the final req / res)
// =============================================================================
class _ProductsApi {
  static const String requestTag = 'get_healthy_shopping_products';
  static const int perPage = 10;

  /// Builds the `vcon` of the request.
  static Map<String, dynamic> buildVcon({
    required String userId,
    required int page,
    required Set<String> factors,
  }) {
    return {
      'user_id': userId,
      'page': page,
      'per_page': perPage,
      if (factors.isNotEmpty)
        'factors': factors.map((f) => {'factor': f}).toList(),
    };
  }

  /// Nutrient filter options: API key -> label shown on the chip.
  static const Map<String, String> factorOptions = {
    'fat': 'Fat',
    'iron': 'Iron',
    'zinc': 'Zinc',
    'fiber': 'Fiber',
    'calcium': 'Calcium',
    'protein': 'Protein',
    'calories': 'Calories',
    'magnesium': 'Magnesium',
    'potassium': 'Potassium',
    'vitamin_a': 'Vitamin A',
    'vitamin_c': 'Vitamin C',
    'vitamin_d': 'Vitamin D',
    'vitamin_e': 'Vitamin E',
    'vitamin_b12': 'Vitamin B12',
    'carbohydrate': 'Carbs',
  };

  /// Reads `content.list` and `content.pagination` from the response.
  static _ProductsPage parse(Map<String, dynamic> res) {
    final content = res['content'] as Map<String, dynamic>? ?? {};
    if (content['error'] == true) {
      throw Exception(content['message'] ?? 'Could not load products');
    }
    final items =
        ((content['list'] as List?) ?? const [])
            .whereType<Map>()
            .map((m) => _Product.fromJson(Map<String, dynamic>.from(m)))
            .toList();
    final p = content['pagination'] as Map<String, dynamic>? ?? {};
    return _ProductsPage(
      items: items,
      hasNext: p['has_next'] == true,
      total: (p['total_records'] as num?)?.toInt() ?? items.length,
    );
  }
}

// =============================================================================
// Models
// =============================================================================
double _d(dynamic v) =>
    v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);
String _s(dynamic v) => (v ?? '').toString();

String _num(double v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v.toStringAsFixed(v < 1 ? 2 : 1);
}

class _ProductsPage {
  final List<_Product> items;
  final bool hasNext;
  final int total;
  const _ProductsPage({
    required this.items,
    required this.hasNext,
    required this.total,
  });
}

class _Nutr {
  final String label;
  final String unit;
  final double perServing;
  final double coversPct;
  const _Nutr(this.label, this.unit, this.perServing, this.coversPct);

  factory _Nutr.fromJson(Map<String, dynamic> j) => _Nutr(
    _s(j['label']),
    _s(j['unit']),
    _d(j['per_serving']),
    _d(j['covers_pending_pct']),
  );
}

class _Size {
  final String productId;
  final String name;
  final String pack;
  final double price;
  final double mrp;
  const _Size(this.productId, this.name, this.pack, this.price, this.mrp);

  factory _Size.fromJson(Map<String, dynamic> j) => _Size(
    _s(j['product_id']),
    _s(j['name']),
    _s(j['pack']),
    _d(j['price']),
    _d(j['mrp']),
  );
}

class _Product {
  final String spuId;
  final String productId;
  final String name;
  final String description;
  final String categoryId;
  final String category;
  final String pack;
  final double price;
  final double mrp;
  final String priceRange;
  final int discountPct;
  final String orderType;
  final String stockStatus;
  final double matchPct;
  final List<String> slots;
  final String serving;
  final List<String> goodFor;
  final List<_Nutr> nutrients;
  final List<_Size> otherSizes;
  final Map<String, dynamic> raw; // full json, handed to the detail screen

  const _Product({
    required this.spuId,
    required this.productId,
    required this.name,
    required this.description,
    required this.categoryId,
    required this.category,
    required this.pack,
    required this.price,
    required this.mrp,
    required this.priceRange,
    required this.discountPct,
    required this.orderType,
    required this.stockStatus,
    required this.matchPct,
    required this.slots,
    required this.serving,
    required this.goodFor,
    required this.nutrients,
    required this.otherSizes,
    required this.raw,
  });

  bool get inStock => stockStatus.toLowerCase() != 'out of stock';

  /// Pre-order products (or out-of-stock ones) are booked, not added to cart.
  bool get isBookOnly => !inStock || isPreorder;

  /// `price_range` from the API, e.g. "190 - 200". Only used for pre-orders.
  /// Returns [low, high] or an empty list when there is no usable range.
  List<double> get priceRangeValues {
    if (!isPreorder || priceRange.trim().isEmpty) return const [];
    final parts =
        priceRange
            .split(RegExp(r'\s*[-\u2013\u2014]\s*'))
            .map((e) => double.tryParse(e.replaceAll(RegExp(r'[^0-9.]'), '')))
            .toList();
    if (parts.length != 2 || parts.any((e) => e == null)) return const [];
    return [parts[0]!, parts[1]!];
  }

  bool get hasPriceRange => priceRangeValues.length == 2;
  bool get isPreorder => orderType.toLowerCase().contains('pre');

  factory _Product.fromJson(Map<String, dynamic> j) {
    List<T> list<T>(dynamic v, T Function(Map<String, dynamic>) f) =>
        ((v as List?) ?? const [])
            .whereType<Map>()
            .map((m) => f(Map<String, dynamic>.from(m)))
            .toList();

    return _Product(
      spuId: _s(j['spu_id']),
      productId: _s(j['product_id']),
      name: _s(j['name']),
      description: _s(j['description']),
      categoryId: _s(j['category_id']),
      category: _s(j['category']),
      pack: _s(j['pack']),
      price: _d(j['price']),
      mrp: _d(j['mrp']),
      priceRange: _s(j['price_range']),
      discountPct: _d(j['discount_pct']).round(),
      orderType: _s(j['order_type']),
      stockStatus: _s(j['stock_status']),
      matchPct: _d(j['match_pct']),
      slots: ((j['slots'] as List?) ?? const []).map((e) => '$e').toList(),
      serving: _s(j['serving']),
      goodFor: ((j['good_for'] as List?) ?? const []).map((e) => '$e').toList(),
      nutrients: list(j['key_nutrients'], _Nutr.fromJson),
      otherSizes: list(j['other_sizes'], _Size.fromJson),
      raw: j,
    );
  }
}

class _Filters {
  final Set<String> factors; // server side (nutritional factors only)

  const _Filters({this.factors = const {}});

  int get activeCount => factors.isEmpty ? 0 : 1;
}

// =============================================================================
// Screen
// =============================================================================
class HealthyProductsScreen extends StatefulWidget {
  final String userId;

  /// Optionally pre-select nutrient filters (API keys, e.g. 'fiber', 'iron').
  final Set<String> initialFactors;

  const HealthyProductsScreen({
    super.key,
    required this.userId,
    this.initialFactors = const {},
  });

  @override
  State<HealthyProductsScreen> createState() => _HealthyProductsScreenState();
}

class _HealthyProductsScreenState extends State<HealthyProductsScreen> {
  final ApiService _api = ApiService();
  final ScrollController _scroll = ScrollController();
  final TextEditingController _searchCtl = TextEditingController();

  final List<_Product> _items = [];
  int _page = 1;
  bool _hasNext = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _reqSeq = 0;

  late _Filters _filters;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _filters = _Filters(factors: {...widget.initialFactors});
    _scroll.addListener(_onScroll);
    _load(reset: true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _searchCtl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 320) {
      _loadMore();
    }
  }

  String _errMsg(Object e) {
    final msg = e.toString().replaceFirst('Exception: ', '').trim();
    final technical = RegExp(
      r'https?://|SocketException|FormatException|TimeoutException|HandshakeException|XMLHttpRequest|ClientException|Failed host lookup|Connection (refused|reset|closed)|errno|status code',
      caseSensitive: false,
    ).hasMatch(msg);
    if (msg.isEmpty || technical) {
      return 'Something went wrong. Please check your connection and try again.';
    }
    return msg;
  }

  Future<_ProductsPage> _fetch(int page) async {
    final res = await _api.callApi(
      requestTag: _ProductsApi.requestTag,
      vcon: _ProductsApi.buildVcon(
        userId: widget.userId,
        page: page,
        factors: _filters.factors,
      ),
      requireAuth: true,
    );
    return _ProductsApi.parse(res);
  }

  Future<void> _load({bool reset = false}) async {
    final seq = ++_reqSeq;
    if (reset) {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _error = null;
        _page = 1;
        _items.clear();
        _hasNext = false;
      });
    }
    try {
      final data = await _fetch(1);
      if (!mounted || seq != _reqSeq) return;
      setState(() {
        _items
          ..clear()
          ..addAll(data.items);
        _hasNext = data.hasNext;
        _page = 1;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _reqSeq) return;
      setState(() {
        _loading = false;
        _error = _errMsg(e);
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasNext) return;
    final seq = _reqSeq;
    setState(() => _loadingMore = true);
    try {
      final data = await _fetch(_page + 1);
      if (!mounted || seq != _reqSeq) return;
      setState(() {
        _items.addAll(data.items);
        _hasNext = data.hasNext;
        _page += 1;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || seq != _reqSeq) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_errMsg(e))));
    }
  }

  // TODO: connect to your cart API / provider
  void _onAdd(_Product p) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${p.name} \u2022 cart is not connected yet'),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  // TODO: connect to your pre-order / booking API
  void _onBook(_Product p) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${p.name} \u2022 booking is not connected yet'),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  // ---- client side search on the loaded items ----
  List<_Product> get _visible {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _items;
    return _items
        .where(
          (p) =>
              p.name.toLowerCase().contains(q) ||
              p.category.toLowerCase().contains(q),
        )
        .toList();
  }

  Future<void> _openFilters() async {
    final res = await showModalBottomSheet<_Filters>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _FilterSheet(initial: _filters),
    );
    if (res == null) return;
    final factorsChanged =
        !(res.factors.length == _filters.factors.length &&
            res.factors.containsAll(_filters.factors));
    setState(() => _filters = res);
    if (factorsChanged) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
      _load(reset: true);
    }
  }

  void _clearAll() {
    final factorsChanged = _filters.factors.isNotEmpty;
    setState(() {
      _filters = const _Filters();
      _query = '';
      _searchCtl.clear();
    });
    if (factorsChanged) _load(reset: true);
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _pageBg,
      appBar: AppBar(
        backgroundColor: _pageBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 4,
        leadingWidth: 60,
        leading: Padding(
          padding: const EdgeInsets.only(left: 14),
          child: Center(
            child: InkWell(
              customBorder: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              onTap: () => Navigator.maybePop(context),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFD3DDD2),
                    width: 1.2,
                  ),
                ),
                child: const Icon(
                  Icons.chevron_left_rounded,
                  color: _ink,
                  size: 26,
                ),
              ),
            ),
          ),
        ),
        title: const Text(
          'Explore products',
          style: TextStyle(
            color: _ink,
            fontSize: 19,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
      ),
      body: Column(
        children: [
          _buildSearchBar(),
          _buildActiveChips(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    final n = _filters.activeCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 48,
              child: TextField(
                controller: _searchCtl,
                onChanged: (v) => setState(() => _query = v),
                textInputAction: TextInputAction.search,
                style: const TextStyle(color: _ink, fontSize: 15),
                decoration: InputDecoration(
                  hintText: 'Search products',
                  hintStyle: const TextStyle(
                    color: Color(0xFF9AA3AE),
                    fontSize: 14.5,
                  ),
                  prefixIcon: const Icon(Icons.search_rounded, color: _mute),
                  suffixIcon:
                      _query.isEmpty
                          ? null
                          : IconButton(
                            icon: const Icon(
                              Icons.cancel,
                              size: 18,
                              color: Color(0xFFB4BBC5),
                            ),
                            onPressed:
                                () => setState(() {
                                  _query = '';
                                  _searchCtl.clear();
                                }),
                          ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: EdgeInsets.zero,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: _line),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: _brand, width: 1.5),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          InkWell(
            onTap: _openFilters,
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: n > 0 ? _brand : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: n > 0 ? _brand : _line),
                  ),
                  child: Icon(
                    Icons.tune_rounded,
                    color: n > 0 ? Colors.white : _ink,
                    size: 22,
                  ),
                ),
                if (n > 0)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFC6F36B),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: Text(
                        '$n',
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveChips() {
    final chips = <Widget>[];
    Widget chip(String label, VoidCallback onRemove) => Container(
      padding: const EdgeInsets.only(left: 12, right: 6, top: 5, bottom: 5),
      decoration: BoxDecoration(
        color: _brandSoft,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: _brand,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 2),
          InkWell(
            onTap: onRemove,
            customBorder: const CircleBorder(),
            child: const Padding(
              padding: EdgeInsets.all(3),
              child: Icon(Icons.close_rounded, size: 15, color: _brand),
            ),
          ),
        ],
      ),
    );

    for (final f in _filters.factors) {
      chips.add(
        chip(_ProductsApi.factorOptions[f] ?? f, () {
          setState(() {
            _filters = _Filters(factors: {..._filters.factors}..remove(f));
          });
          _load(reset: true);
        }),
      );
    }
    if (chips.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        itemCount: chips.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) => chips[i],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _brand));
    }
    if (_error != null) return _buildError();

    final list = _visible;
    if (list.isEmpty) return _buildEmpty();

    return RefreshIndicator(
      color: _brand,
      onRefresh: () => _load(reset: false),
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 6)),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                mainAxisExtent: 264,
              ),
              delegate: SliverChildBuilderDelegate(
                (_, i) => _ProductCard(
                  key: ValueKey('${list[i].productId}_${list[i].spuId}'),
                  product: list[i],
                  onAdd: () => _onAdd(list[i]),
                  onBook: () => _onBook(list[i]),
                ),
                childCount: list.length,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 32),
            sliver: SliverToBoxAdapter(child: _buildFooter()),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: _brand),
          ),
        ),
      );
    }
    if (_hasNext) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Center(
          child: TextButton(
            onPressed: _loadMore,
            child: const Text(
              'Load more',
              style: TextStyle(color: _brand, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      );
    }
    return const SizedBox(height: 8);
  }

  Widget _buildEmpty() {
    final hasFilters = _filters.activeCount > 0 || _query.isNotEmpty;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.search_off_rounded, size: 44, color: _mute),
            const SizedBox(height: 12),
            const Text(
              'No products found',
              style: TextStyle(
                color: _ink,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              hasFilters
                  ? 'Try changing or clearing your filters.'
                  : 'Nothing to show right now.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _mute, fontSize: 13.5),
            ),
            if (_hasNext && hasFilters) ...[
              const SizedBox(height: 10),
              TextButton(
                onPressed: _loadMore,
                child: const Text(
                  'Load more products',
                  style: TextStyle(color: _brand, fontWeight: FontWeight.w700),
                ),
              ),
            ],
            if (hasFilters) ...[
              const SizedBox(height: 6),
              TextButton(
                onPressed: _clearAll,
                child: const Text(
                  'Clear all filters',
                  style: TextStyle(color: _brand, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 44, color: _mute),
            const SizedBox(height: 12),
            Text(
              _error ?? 'Something went wrong',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _ink, fontSize: 14.5),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => _load(reset: true),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Try again'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _brand,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Product card (grid) - image on top, tag ribbon, heart, ADD button
// =============================================================================
class _CatLook {
  final IconData icon;
  final Color bg;
  final Color fg;
  const _CatLook(this.icon, this.bg, this.fg);
}

// Placeholder look when a product has no image
_CatLook _lookFor(String category) {
  final n = category.toLowerCase();
  if (n.contains('non')) {
    return const _CatLook(Icons.set_meal, Color(0xFFFFEBEE), Color(0xFFC62828));
  }
  if (n.contains('nut') || n.contains('dry')) {
    return const _CatLook(Icons.grain, Color(0xFFFBE9E7), Color(0xFFD84315));
  }
  if (n.contains('oil')) {
    return const _CatLook(Icons.opacity, Color(0xFFFFFDE7), Color(0xFFF9A825));
  }
  if (n.contains('milk') || n.contains('dairy')) {
    return const _CatLook(
      Icons.local_drink,
      Color(0xFFE3F2FD),
      Color(0xFF1565C0),
    );
  }
  if (n.contains('veg')) {
    return const _CatLook(Icons.eco, Color(0xFFE8F5E9), Color(0xFF2E7D32));
  }
  if (n.contains('fruit')) {
    return const _CatLook(Icons.apple, Color(0xFFFFF3E0), Color(0xFFEF6C00));
  }
  if (n.contains('grain') || n.contains('cereal') || n.contains('rice')) {
    return const _CatLook(
      Icons.bakery_dining,
      Color(0xFFFFF8E1),
      Color(0xFFB7791F),
    );
  }
  if (n.contains('pulse') || n.contains('dal')) {
    return const _CatLook(
      Icons.rice_bowl,
      Color(0xFFF1F8E9),
      Color(0xFF558B2F),
    );
  }
  return const _CatLook(
    Icons.shopping_basket_rounded,
    Color(0xFFEFF3EE),
    Color(0xFF3F5A4A),
  );
}

bool _isNonVeg(String category) {
  final c = category.toLowerCase();
  return c.contains('non veg') ||
      c.contains('non-veg') ||
      c.contains('meat') ||
      c.contains('fish') ||
      c.contains('chicken') ||
      c.contains('mutton') ||
      c.contains('egg');
}

class _Tag {
  final String label;
  final Color a;
  final Color b;
  const _Tag(this.label, this.a, this.b);
}

_Tag? _tagFor(_Product p) {
  if (p.isBookOnly) return null;
  final s = p.stockStatus.toLowerCase();
  if (s.contains('new')) {
    return const _Tag('New', Color(0xFF2E9E5B), Color(0xFF176B3F));
  }
  if (s.contains('hurry')) {
    return const _Tag('Hurry Up', Color(0xFFFFA726), Color(0xFFEF6C00));
  }
  if (p.discountPct >= 15) {
    return const _Tag('Best Deal', Color(0xFFFF5A4D), Color(0xFFE8421A));
  }
  return null;
}

Color _matchColor(double pct) {
  if (pct >= 50) return _sOk;
  if (pct >= 20) return _sMid;
  return _sBad;
}

class _VegMark extends StatelessWidget {
  final bool nonVeg;
  const _VegMark({required this.nonVeg});

  @override
  Widget build(BuildContext context) {
    final c = nonVeg ? const Color(0xFFC62828) : const Color(0xFF2E9E5B);
    return Container(
      width: 18,
      height: 18,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: c, width: 1.4),
      ),
      child: Container(
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      ),
    );
  }
}

// Loads the image from the product id (same as ProductIcon in AllProductsScreen):
// tries .png first, then .jpg, then shows the category placeholder.
class _ProductImage extends StatefulWidget {
  final _Product product;
  final double iconSize;
  const _ProductImage({required this.product, this.iconSize = 54});

  @override
  State<_ProductImage> createState() => _ProductImageState();
}

class _ProductImageState extends State<_ProductImage> {
  int _stage = 0; // 0 = png, 1 = jpg, 2 = placeholder

  String get _url => ApiService.productIconProxyUrl(
    widget.product.productId,
    extension: _stage == 0 ? 'png' : 'jpg',
  );

  void _next() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _stage++);
    });
  }

  Widget _placeholder() {
    final look = _lookFor(widget.product.category);
    return Container(
      color: look.bg,
      alignment: Alignment.center,
      child: Icon(
        look.icon,
        size: widget.iconSize,
        color: look.fg.withValues(alpha: 0.55),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.product.productId.isEmpty || _stage >= 2) return _placeholder();
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(8),
      child: Image.network(
        _url,
        key: ValueKey(_url),
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) {
          _next();
          return _placeholder();
        },
        loadingBuilder: (_, child, ev) {
          if (ev == null) return child;
          return Center(
            child: SizedBox(
              width: widget.iconSize * 0.5,
              height: widget.iconSize * 0.5,
              child: const CircularProgressIndicator(
                strokeWidth: 1.8,
                color: _brand,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ProductCard extends StatefulWidget {
  final _Product product;
  final VoidCallback onAdd;
  final VoidCallback onBook;
  const _ProductCard({
    super.key,
    required this.product,
    required this.onAdd,
    required this.onBook,
  });

  @override
  State<_ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<_ProductCard> {
  static const double _imgH = 132;
  bool _fav = false; // local only

  void _openDetails() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => ProductDetailScreen(
              json: widget.product.raw,
              onAdd: widget.onAdd,
              onBook: widget.onBook,
            ),
      ),
    );
  }

  /// Curved corner tab (flush top-left of the image) used by every badge:
  /// Pre Order, New, Hurry Up, Best Deal, ...
  Widget _badge(String label, Color a, [Color? b]) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 14, 7),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [a, b ?? a]),
        borderRadius: const BorderRadius.only(bottomRight: Radius.circular(14)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final tag = _tagFor(p);
    final bookOnly = p.isBookOnly;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Material(
        color: Colors.transparent,
        child: Stack(
          children: [
            InkWell(
              onTap: _openDetails,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ---- image area ----
                  SizedBox(
                    height: _imgH,
                    width: double.infinity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _ProductImage(product: p),
                        if (bookOnly)
                          Positioned(
                            top: 0,
                            left: 0,
                            child: _badge('Pre Order', _preOrange),
                          )
                        else if (tag != null)
                          Positioned(
                            top: 0,
                            left: 0,
                            child: _badge(tag.label, tag.a, tag.b),
                          ),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: InkWell(
                            onTap: () => setState(() => _fav = !_fav),
                            customBorder: const CircleBorder(),
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Icon(
                                _fav
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                size: 22,
                                color: _fav ? _offRed : const Color(0xFF4A4F55),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 8,
                          bottom: 8,
                          child: _VegMark(nonVeg: _isNonVeg(p.category)),
                        ),
                      ],
                    ),
                  ),
                  // ---- info ----
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 24, 10, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  p.pack,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _mute,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                              if (p.discountPct > 0) ...[
                                Container(
                                  width: 1,
                                  height: 11,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  color: const Color(0xFFCBD3CC),
                                ),
                                Text(
                                  '${p.discountPct}% OFF',
                                  style: const TextStyle(
                                    color: _offRed,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            p.category.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF2E7D32),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.3,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  p.hasPriceRange
                                      ? '\u20B9${p.priceRangeValues[0].toStringAsFixed(2)} - \u20B9${p.priceRangeValues[1].toStringAsFixed(2)}'
                                      : '\u20B9${p.price.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    color: _ink,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                if (!p.hasPriceRange && p.mrp > p.price) ...[
                                  const SizedBox(width: 6),
                                  Text(
                                    '\u20B9${p.mrp.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      color: _mute,
                                      fontSize: 12.5,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // ---- ADD / BOOK NOW button overlapping the image edge ----
            Positioned(
              top: _imgH - 17,
              right: 8,
              child: SizedBox(
                width: bookOnly ? 104 : 76,
                height: 34,
                child: OutlinedButton(
                  onPressed: bookOnly ? widget.onBook : widget.onAdd,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor:
                        bookOnly ? _preOrange : const Color(0xFF2E9E5B),
                    padding: EdgeInsets.zero,
                    side: BorderSide(
                      color: bookOnly ? _preOrange : const Color(0xFF2E9E5B),
                      width: 1.4,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    textStyle: TextStyle(
                      fontSize: bookOnly ? 12.5 : 14.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: bookOnly ? 0.3 : 0,
                    ),
                  ),
                  child: Text(bookOnly ? 'BOOK NOW' : 'ADD'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Filter bottom sheet
// =============================================================================
class _FilterSheet extends StatefulWidget {
  final _Filters initial;
  const _FilterSheet({required this.initial});

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late Set<String> _factors;

  @override
  void initState() {
    super.initState();
    _factors = {...widget.initial.factors};
  }

  void _toggle(String key) => setState(() {
    if (!_factors.add(key)) _factors.remove(key);
  });

  void _apply() => Navigator.pop(context, _Filters(factors: _factors));

  // ---- left rail (single section) ----
  Widget _railItem() {
    final n = _factors.length;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      color: _brand,
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Nutritional Factors',
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (n > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '$n',
                style: const TextStyle(
                  color: _brand,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---- right panel row ----
  Widget _optionRow(String key) {
    final isAll = key == '__all__';
    final selected = isAll ? _factors.isEmpty : _factors.contains(key);
    return InkWell(
      onTap: () => isAll ? setState(() => _factors = {}) : _toggle(key),
      child: Container(
        padding: const EdgeInsets.fromLTRB(17, 16, 16, 16),
        decoration: BoxDecoration(
          color: selected ? _brandSoft : Colors.white,
          border: Border(
            left: BorderSide(
              color: selected ? _brand : Colors.transparent,
              width: 3,
            ),
            bottom: const BorderSide(color: _line),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                isAll ? 'All' : (_ProductsApi.factorOptions[key] ?? key),
                style: TextStyle(
                  color: selected ? _brand : _ink,
                  fontSize: 15,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? _brand : Colors.transparent,
                border: Border.all(
                  color: selected ? _brand : _line,
                  width: 1.5,
                ),
              ),
              child:
                  selected
                      ? const Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: Colors.white,
                      )
                      : null,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = _factors.length;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.78,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _line,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            // ---- header ----
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [_brand, _sOk]),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.tune_rounded, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Filter Products',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (total > 0)
                    TextButton(
                      onPressed: () => setState(() => _factors = {}),
                      child: const Text(
                        'Clear',
                        style: TextStyle(
                          color: _mute,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1, color: _line),
            // ---- two-pane body ----
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 140,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF7F9F7),
                      border: Border(right: BorderSide(color: _line)),
                    ),
                    child: ListView(
                      padding: EdgeInsets.zero,
                      children: [_railItem()],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.zero,
                      children: [
                        _optionRow('__all__'),
                        for (final k in _ProductsApi.factorOptions.keys)
                          _optionRow(k),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // ---- footer ----
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: _line)),
              ),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 16,
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        color: _mute,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: _apply,
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [_brand, _sOk]),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            total > 0
                                ? 'Apply Filters ($total)'
                                : 'Apply Filters',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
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
  }
}
