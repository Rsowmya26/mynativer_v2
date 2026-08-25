import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../../mixins/page_analytics_mixin.dart'; // ✅ ADD THIS

// ─── Design Tokens (matches StockEntryScreen) ───────────────────────────────
const Color _kBg = Color(0xFFF5F6FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF2563EB); // blue-600
const Color _kSuccess = Color(0xFF16A34A); // green-600
const Color _kDanger = Color(0xFFEA580C); // orange-600
const Color _kWarning = Color(0xFFD97706); // amber-600

const double _kRadius = 14.0;
const double _kCardRadius = 16.0;

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

class _PriceListProduct {
  final String productId;
  final String productName;
  final String displayName;
  final String categoryId;
  final String categoryName;
  final String unit;
  final double productQty;
  final String type;
  final double currentStock;
  final String stockStatus;
  final double? bestPrice;
  final String? bestPriceLabel;
  final bool isSpuActive;
  final bool isOfferActive;
  final double? spuPrice;
  final double? offerPrice;

  _PriceListProduct({
    required this.productId,
    required this.productName,
    required this.displayName,
    required this.categoryId,
    required this.categoryName,
    required this.unit,
    required this.productQty,
    required this.type,
    required this.currentStock,
    required this.stockStatus,
    this.bestPrice,
    this.bestPriceLabel,
    required this.isSpuActive,
    required this.isOfferActive,
    this.spuPrice,
    this.offerPrice,
  });

  factory _PriceListProduct.fromJson(Map<String, dynamic> j) {
    double? dOrNull(dynamic v) =>
        v == null ? null : double.tryParse(v.toString());
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    bool b(dynamic v) => v == true || v == 1 || v == '1';

    return _PriceListProduct(
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      displayName:
          (j['display_name']?.toString().isNotEmpty ?? false)
              ? j['display_name'].toString()
              : (j['product_name']?.toString() ?? ''),
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? '',
      unit: j['unit']?.toString() ?? '',
      productQty: d(j['product_qty']),
      type: j['type']?.toString() ?? 'Regular',
      currentStock: d(j['current_stock']),
      stockStatus: j['stock_status']?.toString() ?? 'Out of Stock',
      bestPrice: dOrNull(j['best_price']),
      bestPriceLabel: j['best_price_label']?.toString(),
      isSpuActive: b(j['is_spu_active']),
      isOfferActive: b(j['is_offer_active']),
      spuPrice: dOrNull(
        j['spu_price'] is Map ? j['spu_price']['nativer_price'] : null,
      ),
      offerPrice: dOrNull(
        j['offer_price'] is Map ? j['offer_price']['offer_price'] : null,
      ),
    );
  }

  String get qtyLabel {
    final q =
        productQty == productQty.truncateToDouble()
            ? productQty.toStringAsFixed(0)
            : productQty.toString();
    return '$q $unit';
  }
}

class _Pagination {
  final int currentPage;
  final int totalPages;
  final int totalItems;
  _Pagination({
    required this.currentPage,
    required this.totalPages,
    required this.totalItems,
  });
  factory _Pagination.fromJson(Map<String, dynamic> j) => _Pagination(
    currentPage: int.tryParse(j['current_page']?.toString() ?? '1') ?? 1,
    totalPages: int.tryParse(j['total_pages']?.toString() ?? '1') ?? 1,
    totalItems: int.tryParse(j['total_items']?.toString() ?? '0') ?? 0,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class PriceListScreen extends StatefulWidget {
  const PriceListScreen({super.key});
  @override
  State<PriceListScreen> createState() => _PriceListScreenState();
}

class _PriceListScreenState extends State<PriceListScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'CRM';

  @override
  String getAnalyticsPageName() => 'PriceList';
  final _api = ApiService();
  final _searchCtrl = TextEditingController();

  List<_PriceListProduct> _products = [];
  bool _loading = false;
  bool _refreshing = false;
  String? _loadError;

  int _currentPage = 1;
  int _totalPages = 1;
  int _totalItems = 0;
  static const int _perPage = 50;

  String _status = 'active';

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: load price list
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _loadProducts({bool silent = false}) async {
    if (!mounted) return;
    setState(() {
      if (silent) {
        _refreshing = true;
      } else {
        _loading = true;
      }
      _loadError = null;
    });
    try {
      final data = await _api.callApi(
        requestTag: 'get_crm_product_price_list',
        vcon: {
          'search': _searchCtrl.text.trim(),
          'status': _status,
          'per_page': _perPage,
          'page': _currentPage,
        },
      );

      if (data['content'] == null) throw Exception('Invalid response');
      if (data['content']['error'] == true) {
        throw Exception(
          data['content']['message']?.toString() ?? 'Failed to load',
        );
      }

      final pagination = data['content']['pagination'];
      if (pagination != null) {
        final p = _Pagination.fromJson(pagination);
        _currentPage = p.currentPage;
        _totalPages = p.totalPages;
        _totalItems = p.totalItems;
      }

      final list =
          (data['content']['products'] as List? ?? [])
              .map((e) => _PriceListProduct.fromJson(e))
              .toList();

      if (mounted) {
        setState(() {
          _products = list;
          _loading = false;
          _refreshing = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadError = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
          _refreshing = false;
        });
      }
    }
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
        children: [_buildSearchBar(), Expanded(child: _buildBody())],
      ),
    );
  }

  // ── AppBar ───────────────────────────────────────────────────────────────
  AppBar _buildAppBar() => AppBar(
    backgroundColor: _kWhite,
    elevation: 0,
    scrolledUnderElevation: 1,
    shadowColor: _kBorder,
    surfaceTintColor: Colors.transparent,
    leading: IconButton(
      icon: const Icon(Icons.arrow_back_rounded, color: _kInk),
      onPressed: () => Navigator.pop(context),
    ),
    title: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(Icons.sell_rounded, size: 17, color: _kWhite),
        ),
        const SizedBox(width: 10),
        const Text(
          'Price List',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _kInk,
            letterSpacing: -0.3,
          ),
        ),
      ],
    ),
    actions: [
      if (_totalPages > 1) ...[
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32),
          icon: Icon(
            Icons.chevron_left_rounded,
            size: 30,
            color: _currentPage > 1 ? _kPrimary : _kSubtext,
          ),
          onPressed:
              _currentPage > 1 && !_loading
                  ? () {
                    setState(() => _currentPage--);
                    _loadProducts();
                  }
                  : null,
        ),
        Text(
          '$_currentPage/$_totalPages',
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
            size: 30,
            color: _currentPage < _totalPages ? _kPrimary : _kSubtext,
          ),
          onPressed:
              _currentPage < _totalPages && !_loading
                  ? () {
                    setState(() => _currentPage++);
                    _loadProducts();
                  }
                  : null,
        ),
        const SizedBox(width: 4),
      ],
      IconButton(
        icon: Icon(
          Icons.refresh_rounded,
          color: _loading ? _kSubtext : _kPrimary,
        ),
        onPressed:
            _loading
                ? null
                : () {
                  _currentPage = 1;
                  _loadProducts();
                },
        tooltip: 'Refresh',
      ),
    ],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _kBorder),
    ),
  );

  // ── Search bar ───────────────────────────────────────────────────────────
  Widget _buildSearchBar() => Container(
    color: _kWhite,
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    child: Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 42,
            child: TextField(
              controller: _searchCtrl,
              style: const TextStyle(fontSize: 14, color: _kInk),
              decoration: InputDecoration(
                hintText: 'Search products…',
                hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: _kSubtext,
                ),
                suffixIcon:
                    _searchCtrl.text.isNotEmpty
                        ? IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: _kSubtext,
                          ),
                          onPressed: () {
                            _searchCtrl.clear();
                            _currentPage = 1;
                            _loadProducts();
                            setState(() {});
                          },
                        )
                        : null,
                filled: true,
                fillColor: _kBg,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kRadius),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kRadius),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kRadius),
                  borderSide: const BorderSide(color: _kPrimary, width: 1.5),
                ),
              ),
              onSubmitted: (_) {
                _currentPage = 1;
                _loadProducts();
              },
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () {
            _currentPage = 1;
            _loadProducts();
          },
          child: Container(
            height: 42,
            width: 42,
            decoration: BoxDecoration(
              color: _kPrimary,
              borderRadius: BorderRadius.circular(_kRadius),
            ),
            child: const Icon(Icons.search_rounded, color: _kWhite, size: 19),
          ),
        ),
      ],
    ),
  );

  // ── Body ─────────────────────────────────────────────────────────────────
  Widget _buildBody() {
    if (_loading) {
      return const Center(child: _LoadingPulse());
    }
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _kDanger.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wifi_off_rounded,
                  color: _kDanger,
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _kSubtext, fontSize: 13),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () => _loadProducts(),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text(
                  'Retry',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kPrimary,
                  foregroundColor: _kWhite,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (_products.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _kBorder,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.search_off_rounded,
                color: _kSubtext,
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'No products found',
              style: TextStyle(
                color: _kSubtext,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }
    return Stack(
      children: [
        RefreshIndicator(
          color: _kPrimary,
          onRefresh: () => _loadProducts(silent: true),
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
            itemCount: _products.length + 1,
            itemBuilder: (_, i) {
              if (i == 0) return _buildSummaryBar();
              final p = _products[i - 1];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _StaggeredEntrance(
                  index: i - 1,
                  child: _PriceListCard(product: p),
                ),
              );
            },
          ),
        ),
        if (_refreshing)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: _kPrimary.withOpacity(0.1),
              valueColor: const AlwaysStoppedAnimation<Color>(_kPrimary),
            ),
          ),
      ],
    );
  }

  Widget _buildSummaryBar() => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.inventory_2_outlined, size: 15, color: _kSubtext),
          const SizedBox(width: 6),
          Text(
            '$_totalItems products',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
          ),
          const Spacer(),
          Text(
            'Page $_currentPage of $_totalPages',
            style: const TextStyle(fontSize: 12, color: _kSubtext),
          ),
        ],
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// PRESSABLE SCALE — tap-down shrink, release spring-back (mobile "hover")
// ─────────────────────────────────────────────────────────────────────────────
class _PressableScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _PressableScale({required this.child, this.onTap});

  @override
  State<_PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<_PressableScale> {
  bool _pressed = false;

  void _setPressed(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) => _setPressed(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: _pressed ? 0.92 : 1.0,
          duration: const Duration(milliseconds: 110),
          child: widget.child,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STAGGERED ENTRANCE — fade + slide-up, delayed per list index
// ─────────────────────────────────────────────────────────────────────────────
class _StaggeredEntrance extends StatefulWidget {
  final int index;
  final Widget child;
  const _StaggeredEntrance({required this.index, required this.child});

  @override
  State<_StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<_StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  // Cap the delay so long lists don't keep later cards invisible for ages.
  int get _delayMs => (widget.index.clamp(0, 12)) * 45;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));

    Future.delayed(Duration(milliseconds: _delayMs), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PRICE LIST CARD
// ─────────────────────────────────────────────────────────────────────────────
class _PriceListCard extends StatelessWidget {
  final _PriceListProduct product;
  const _PriceListCard({required this.product});

  ({Color color, IconData icon}) get _stockConfig {
    switch (product.stockStatus.toLowerCase()) {
      case 'in stock':
        return (color: _kSuccess, icon: Icons.check_circle_outline_rounded);
      case 'low stock':
        return (color: _kWarning, icon: Icons.trending_down_rounded);
      default:
        return (color: _kDanger, icon: Icons.remove_circle_outline_rounded);
    }
  }

  String _fmtPrice(double? v) => v == null ? '—' : '₹${v.toStringAsFixed(2)}';

  // ── Category → icon map, keyed to the exact category_name values
  // returned by get_product_category_list. Normalized (trim + lowercase)
  // so trailing-space entries like "Micro Greens  " still match.
  static const Map<String, IconData> _categoryIconMap = {
    'milk': Icons.icecream_rounded,
    'vegetables': Icons.grass_rounded,
    'pulses and spices': Icons.rice_bowl_rounded,
    'oils': Icons.opacity_rounded,
    'dry fruits and nuts': Icons.emoji_food_beverage_rounded,
    'fruits': Icons.eco_rounded,
    'rice and millets': Icons.grain_rounded,
    'non veg': Icons.set_meal_rounded,
    'micro greens': Icons.spa_rounded,
    'millets': Icons.grain_rounded,
    'traditional rice': Icons.rice_bowl_rounded,
    'homemade thokku': Icons.soup_kitchen_rounded,
    'homemade': Icons.soup_kitchen_rounded,
    'batter': Icons.blender_rounded,
    'greens': Icons.grass_rounded,
    'instant food': Icons.fastfood_rounded,
    'feed': Icons.pets_rounded,
    'flours': Icons.grain_rounded,
    'dairy': Icons.icecream_rounded,
    'spice': Icons.local_fire_department_rounded,
    'packaged essentials': Icons.inventory_2_rounded,
    'chocolate': Icons.cookie_rounded,
    'sample milk': Icons.icecream_rounded,
    'package': Icons.inventory_2_rounded,
  };

  IconData get _categoryIcon {
    final key = product.categoryName.trim().toLowerCase();
    return _categoryIconMap[key] ?? Icons.shopping_basket_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final stock = _stockConfig;

    final bool showOffer = product.isOfferActive && product.offerPrice != null;
    final bool showSpu =
        !showOffer && product.isSpuActive && product.spuPrice != null;

    return _PressableScale(
      onTap: () => HapticFeedback.selectionClick(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(_kCardRadius),
          border: Border.all(color: _kBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Row 1: name + stock badge on right ───────────────────────
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Text(
                      product.displayName,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: _kInk,
                        height: 1.2,
                      ),
                      maxLines: 1,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _Badge(
                  label: product.stockStatus,
                  bg: const Color(0xFFEA580C).withOpacity(0.1),
                  fg: const Color(0xFFEA580C),
                ),
              ],
            ),
            const SizedBox(height: 5),
            // ── Row 2: qty + category badges ─────────────────────────────
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                _Badge(label: product.qtyLabel, bg: _kBg, fg: _kSubtext),
                _Badge(label: product.categoryName, bg: _kBg, fg: _kSubtext),
              ],
            ),
            const SizedBox(height: 10),
            Container(height: 1, color: _kBorder),
            const SizedBox(height: 10),
            // ── Price section: centered green label : value ───────────────
            Center(
              child: RichText(
                text: TextSpan(
                  children:
                      (showOffer || showSpu)
                          ? [
                            TextSpan(
                              text: showOffer ? 'Offer : ' : 'Regular : ',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color:
                                    showOffer
                                        ? const Color(0xFF16A34A)
                                        : const Color(0xFF2563EB),
                              ),
                            ),
                            TextSpan(
                              text:
                                  showOffer
                                      ? _fmtPrice(product.offerPrice)
                                      : _fmtPrice(product.spuPrice),
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color:
                                    showOffer
                                        ? const Color(0xFF16A34A)
                                        : const Color(0xFF2563EB),
                                letterSpacing: -0.4,
                              ),
                            ),
                          ]
                          : [
                            TextSpan(
                              text: 'No price available',
                              style: TextStyle(fontSize: 13, color: _kSubtext),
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
}

// ─────────────────────────────────────────────────────────────────────────────
// BADGE — small pill used in the card's badge row
// ─────────────────────────────────────────────────────────────────────────────
class _Badge extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  const _Badge({required this.label, required this.bg, required this.fg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// LOADING
// ─────────────────────────────────────────────────────────────────────────────
class _LoadingPulse extends StatelessWidget {
  const _LoadingPulse();
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const CircularProgressIndicator(color: _kPrimary, strokeWidth: 2.5),
      const SizedBox(height: 14),
      Text(
        'Loading price list…',
        style: TextStyle(color: _kSubtext, fontSize: 13),
      ),
    ],
  );
}
