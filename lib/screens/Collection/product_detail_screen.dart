import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

// ---------- Design tokens ----------
const Color _bg = Color(0xFFF1F5EF);
const Color _ink = Color(0xFF14261C);
const Color _mute = Color(0xFF667A6E);
const Color _line = Color(0xFFE3EAE2);
const Color _brand = Color(0xFF176B3F);
const Color _brandSoft = Color(0xFFE8F5E9);
const Color _sOk = Color(0xFF2E9E5B);
const Color _pageBg = Color(0xFFF5F7F4); // screen background behind the cards
const Color _offRed = Color(0xFFD81B60); // "x% OFF" text
const Color _preOrange = Color(0xFFF29D1A); // Pre Order badge / Book now

double _d(dynamic v) =>
    v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);
String _s(dynamic v) => (v ?? '').toString();

String _num(double v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v.toStringAsFixed(v < 1 ? 2 : 1);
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
  });

  bool get inStock => stockStatus.toLowerCase() != 'out of stock';
  bool get isPreorder => orderType.toLowerCase().contains('pre');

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
    );
  }
}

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

// =============================================================================
// Product detail SCREEN (opens when a card is tapped)
// Uses the same product object that came in the list response.
// =============================================================================
class ProductDetailScreen extends StatefulWidget {
  final Map<String, dynamic> json; // product json from the list response
  final VoidCallback onAdd;

  /// Called when "Book now" is tapped (out-of-stock / pre-order products).
  final VoidCallback? onBook;
  const ProductDetailScreen({
    super.key,
    required this.json,
    required this.onAdd,
    this.onBook,
  });

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  bool _fav = false; // local only
  late final _Product _product = _Product.fromJson(widget.json);

  // TODO: connect to your pre-order / booking API (or pass `onBook`)
  void _book() {
    if (widget.onBook != null) {
      widget.onBook!();
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${_product.name} \u2022 booking is not connected yet'),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Widget _nutrItem(_Nutr n) {
    return Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: _brand,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            n.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _mute, fontSize: 13.5),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '${_num(n.perServing)} ${n.unit}',
          style: const TextStyle(
            color: _ink,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  String _money(double v) => '\u20B9 ${v.toStringAsFixed(2)}';

  /// "₹ 190.00 - ₹ 200.00" for pre-orders with a price range, else the price.
  String _priceText(_Product p) =>
      p.hasPriceRange
          ? '${_money(p.priceRangeValues[0])} - ${_money(p.priceRangeValues[1])}'
          : _money(p.price);

  void _share() {
    final p = _product;
    Clipboard.setData(
      ClipboardData(text: '${p.name} (${p.pack}) - ${_priceText(p)}'),
    );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Product details copied')));
  }

  Widget _circleBtn(IconData icon, VoidCallback onTap, {Color? color}) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: _line),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, size: 20, color: color ?? _ink),
      ),
    );
  }

  Widget _card({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
      ),
      child: child,
    );
  }

  Widget _head(IconData icon, String text, {String? sub}) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: _brandSoft,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: _brand),
        ),
        const SizedBox(width: 10),
        Text(
          text,
          style: const TextStyle(
            color: _ink,
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (sub != null) ...[
          const SizedBox(width: 8),
          Text(sub, style: const TextStyle(color: _mute, fontSize: 12.5)),
        ],
      ],
    );
  }

  Widget _statCell(IconData icon, String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: _brandSoft,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, size: 13, color: _brand),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _mute, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              value,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _ink,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider() => Container(
    width: 1,
    height: 44,
    color: _line,
    margin: const EdgeInsets.symmetric(horizontal: 2),
  );

  @override
  Widget build(BuildContext context) {
    final p = _product;
    final save = p.hasPriceRange ? 0.0 : p.mrp - p.price;
    final top = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: _pageBg,
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ---------------- big image + top buttons ----------------
                  Container(
                    color: Colors.white,
                    height: 340 + top,
                    width: double.infinity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // image fills the whole area, right up to the top
                        Padding(
                          padding: EdgeInsets.only(top: top + 24),
                          child: _ProductImage(product: p, iconSize: 120),
                        ),
                        Positioned(
                          top: top + 8,
                          left: 14,
                          right: 14,
                          child: Row(
                            children: [
                              _circleBtn(
                                Icons.arrow_back_rounded,
                                () => Navigator.maybePop(context),
                              ),
                              const Spacer(),
                              _circleBtn(
                                Icons.search_rounded,
                                () => Navigator.maybePop(context),
                              ),
                              const SizedBox(width: 8),
                              _circleBtn(
                                _fav
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                () => setState(() => _fav = !_fav),
                                color: _fav ? _offRed : null,
                              ),
                              const SizedBox(width: 8),
                              _circleBtn(Icons.share_outlined, _share),
                            ],
                          ),
                        ),
                        Positioned(
                          right: 14,
                          bottom: 14,
                          child: _VegMark(nonVeg: _isNonVeg(p.category)),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ---------------- category / qty / offer ----------------
                        _card(
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 6,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _statCell(
                                Icons.category_rounded,
                                'Category',
                                p.category.isEmpty ? '-' : p.category,
                              ),
                              _divider(),
                              _statCell(
                                Icons.inventory_2_outlined,
                                'Qty',
                                p.pack.isEmpty ? '-' : p.pack,
                              ),
                              _divider(),
                              _statCell(
                                Icons.local_offer_outlined,
                                'Offer',
                                p.discountPct > 0 ? '${p.discountPct} %' : '-',
                              ),
                            ],
                          ),
                        ),

                        // ---------------- name + price ----------------
                        _card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.name,
                                style: const TextStyle(
                                  color: _ink,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                p.pack,
                                style: const TextStyle(
                                  color: _brand,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (p.isBookOnly ||
                                  p.stockStatus.isNotEmpty ||
                                  p.isPreorder) ...[
                                const SizedBox(height: 4),
                                Text(
                                  p.isBookOnly
                                      ? 'Pre Order'
                                      : [
                                        if (p.stockStatus.isNotEmpty)
                                          p.stockStatus,
                                        if (p.isPreorder) 'Preorder',
                                      ].join(' \u00B7 '),
                                  style: TextStyle(
                                    color: p.isBookOnly ? _preOrange : _sOk,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                              if (p.mrp > p.price) ...[
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    const Text(
                                      'MRP  ',
                                      style: TextStyle(
                                        color: _mute,
                                        fontSize: 14,
                                      ),
                                    ),
                                    Text(
                                      _money(p.mrp),
                                      style: const TextStyle(
                                        color: _ink,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        decoration: TextDecoration.lineThrough,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 12),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Hyviun Price',
                                          style: TextStyle(
                                            color: _brand,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            _priceText(p),
                                            style: const TextStyle(
                                              color: _ink,
                                              fontSize: 28,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -0.4,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        const Text(
                                          'Inclusive of all taxes',
                                          style: TextStyle(
                                            color: _mute,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (save > 0)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 26,
                                        vertical: 14,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _brandSoft,
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Text(
                                            'You Save',
                                            style: TextStyle(
                                              color: _brand,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '\u20B9 ${save.round()}',
                                            style: const TextStyle(
                                              color: _ink,
                                              fontSize: 22,
                                              fontWeight: FontWeight.w800,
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

                        // ---------------- description card ----------------
                        _card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _head(Icons.description_outlined, 'Description'),
                              const SizedBox(height: 12),
                              Text(
                                p.description.trim().isEmpty
                                    ? 'No description available.'
                                    : p.description.trim(),
                                style: const TextStyle(
                                  color: _ink,
                                  fontSize: 14.5,
                                  height: 1.45,
                                ),
                              ),
                              if (p.slots.isNotEmpty) ...[
                                const Divider(height: 28, color: _line),
                                _head(
                                  Icons.calendar_month_outlined,
                                  'Available Slots',
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final s in p.slots)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _brandSoft,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Text(
                                          s,
                                          style: const TextStyle(
                                            color: _brand,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                              const Divider(height: 28, color: _line),
                              _head(
                                Icons.assignment_return_outlined,
                                'Return and Replacement',
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'Replacement is allowed only within 24 hours of purchase if the item is damaged, poor quality, or incorrect.',
                                style: TextStyle(
                                  color: _ink,
                                  fontSize: 14.5,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // ---------------- nutritional benefits (below description) ----------------
                        if (p.nutrients.isNotEmpty)
                          _card(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _head(
                                  Icons.spa_outlined,
                                  'Nutritional benefits',
                                  sub:
                                      p.serving.isEmpty
                                          ? null
                                          : 'per ${p.serving}',
                                ),
                                const SizedBox(height: 14),
                                for (int i = 0; i < p.nutrients.length; i += 2)
                                  Padding(
                                    padding: EdgeInsets.only(
                                      top: i == 0 ? 0 : 12,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: _nutrItem(p.nutrients[i]),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child:
                                              i + 1 < p.nutrients.length
                                                  ? _nutrItem(
                                                    p.nutrients[i + 1],
                                                  )
                                                  : const SizedBox.shrink(),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ---------------- bottom ADD bar ----------------
          Container(
            padding: EdgeInsets.fromLTRB(
              16,
              10,
              16,
              10 + MediaQuery.of(context).padding.bottom,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: _line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (p.pack.isNotEmpty)
                        Text(
                          p.pack,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _priceText(p),
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const Text(
                        'Inclusive of all taxes',
                        style: TextStyle(color: _mute, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 170,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: p.isBookOnly ? _book : widget.onAdd,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: p.isBookOnly ? _preOrange : _brand,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: const Color(0xFFE5E7EB),
                      disabledForegroundColor: const Color(0xFF9AA3AE),
                      elevation: 0,
                      textStyle: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    child: Text(p.isBookOnly ? 'Book now' : 'Add to cart'),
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
