// lib/screens/operations/place_order_screen.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import 'cart_payment_link_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────

class Customer {
  final String userId;
  final String name;
  final String mobileNumber;
  const Customer({
    required this.userId,
    required this.name,
    this.mobileNumber = '',
  });
}

class ProductSlot {
  final String slotId;
  final String slotName;
  final String endTime;

  const ProductSlot({
    required this.slotId,
    required this.slotName,
    required this.endTime,
  });

  factory ProductSlot.fromJson(Map<String, dynamic> j) => ProductSlot(
    slotId: j['slot_id']?.toString() ?? '',
    slotName: j['slot_name'] ?? '',
    endTime: j['end_time'] ?? '',
  );
}

class Product {
  final String productId;
  final String displayName;
  final String productName;
  final String categoryId;
  final String categoryName;
  final String unitId;
  final String unit;
  final String qsProductId;
  final String qsProductName;
  final String qsQty;
  final String qsUnit;
  final String spuId;
  final String offerId;
  final String source;
  final String orderType;
  final String type;
  final String typeId;
  final String productType;
  final double nativePrice;
  final double marketPrice;
  final double minPrice;
  final double maxPrice;
  final String stockStatus;
  final String currentStock;
  final String availableDays;
  final String endDate;
  final List<ProductSlot> slots;

  const Product({
    required this.productId,
    required this.displayName,
    required this.productName,
    required this.categoryId,
    required this.categoryName,
    required this.unitId,
    required this.unit,
    required this.qsProductId,
    required this.qsProductName,
    required this.qsQty,
    required this.qsUnit,
    required this.spuId,
    required this.offerId,
    required this.source,
    required this.orderType,
    required this.type,
    required this.typeId,
    this.productType = '',
    required this.nativePrice,
    required this.marketPrice,
    required this.minPrice,
    required this.maxPrice,
    required this.stockStatus,
    required this.currentStock,
    required this.availableDays,
    required this.endDate,
    required this.slots,
  });

  bool get isPreorder => orderType == 'Preorder';
  bool get isOffer => source == 'offers';
  bool get isCombo =>
      productType.toLowerCase() == 'combo' || type.toLowerCase() == 'combo';

  factory Product.fromJson(Map<String, dynamic> j) {
    final rawSlots = j['slots'] as List? ?? [];
    final source = j['source']?.toString() ?? 'spu';
    // Offer-sourced products (source == 'offers') come back with
    // offer_price/mrp_price instead of nativer_price/market_price — without
    // this fallback those fields are missing and the price shows as ₹0.
    final isOfferSource = source == 'offers';
    return Product(
      productId: j['product_id']?.toString() ?? '',
      displayName:
          j['display_name']?.toString() ?? j['product_name']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      unit: j['unit']?.toString() ?? '',
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      qsQty: j['qs_qty']?.toString() ?? '1',
      qsUnit: j['qs_unit']?.toString() ?? j['unit']?.toString() ?? '',
      spuId: j['spu_id']?.toString() ?? '',
      offerId: j['offer_id']?.toString() ?? '',
      source: source,
      orderType: j['order_type']?.toString() ?? 'Regular Order',
      type: j['type']?.toString() ?? 'Live',
      typeId: j['type_id']?.toString() ?? '',
      productType: j['product_type']?.toString() ?? '',
      nativePrice:
          double.tryParse(
            (isOfferSource ? j['offer_price'] : j['nativer_price'])
                    ?.toString() ??
                '0',
          ) ??
          0,
      marketPrice:
          double.tryParse(
            (isOfferSource ? j['mrp_price'] : j['market_price'])?.toString() ??
                '0',
          ) ??
          0,
      // The API returns preorder prices as formatted strings ("1,900") — strip
      // the thousands separators, otherwise tryParse fails and the range is ₹0.
      minPrice: _parsePrice(j['min_price']),
      maxPrice: _parsePrice(j['max_price']),
      stockStatus: j['stock_status']?.toString() ?? '',
      currentStock: j['current_stock']?.toString() ?? '0',
      availableDays: j['available_days']?.toString() ?? '',
      endDate: j['end_date']?.toString() ?? '',
      slots:
          rawSlots
              .whereType<Map>()
              .map((s) => ProductSlot.fromJson(Map<String, dynamic>.from(s)))
              .toList(),
    );
  }

  static double _parsePrice(dynamic v) =>
      double.tryParse(v?.toString().replaceAll(',', '').trim() ?? '') ?? 0;

  String get cartKey => '${productId}_$source';
}

class CartItem {
  final Product product;
  int quantity;
  String selectedDay;
  String selectedDate;
  String selectedSlotId;
  String selectedSlotName;

  CartItem({
    required this.product,
    required this.quantity,
    required this.selectedDay,
    required this.selectedDate,
    required this.selectedSlotId,
    required this.selectedSlotName,
  });
}

/// One product waiting in the preorder cart (not sent to the server yet).
class PreorderItem {
  final Product product;
  int quantity;

  /// 0 = Immediately (tomorrow), 1 = Within this week, 2 = Anytime, 3 = Custom
  int timeline;
  DateTime? customDate;

  /// yyyy-MM-dd sent to the API as max_delivery_date.
  String maxDate;

  PreorderItem({
    required this.product,
    required this.quantity,
    required this.timeline,
    required this.maxDate,
    this.customDate,
  });

  double get minTotal => product.minPrice * quantity;
  double get maxTotal => product.maxPrice * quantity;
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class PlaceOrderScreen extends StatefulWidget {
  /// When set, the customer with this user id is pre-selected as soon as
  /// the customer list finishes loading (e.g. when reached from the User
  /// List screen for a specific customer).
  final String? initialUserId;

  /// When true, the customer selector is locked to [initialUserId] — the
  /// selector row can't be tapped to open the search/pick sheet, so the
  /// order can only be placed for that one customer.
  final bool lockCustomer;

  const PlaceOrderScreen({
    super.key,
    this.initialUserId,
    this.lockCustomer = false,
  });

  @override
  State<PlaceOrderScreen> createState() => _PlaceOrderScreenState();
}

class _PlaceOrderScreenState extends State<PlaceOrderScreen> {
  final ApiService _api = ApiService();

  // ── Design tokens (matching live order screens) ──────────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);

  // ── Customers ──────────────────────────────────────────────────────────────
  List<Customer> _customers = [];
  List<Customer> _filteredCustomers = [];
  Customer? _selectedCustomer;
  bool _loadingCustomers = false;
  bool _customerDropdownOpen = false;
  final TextEditingController _customerSearchCtrl = TextEditingController();
  final FocusNode _customerFocusNode = FocusNode();
  // Floating (overlay) customer dropdown — opens on top of the content
  // below the field instead of pushing the page down.
  final LayerLink _customerLink = LayerLink();
  final GlobalKey _customerFieldKey = GlobalKey();
  OverlayEntry? _customerOverlay;

  // ── Products ───────────────────────────────────────────────────────────────
  List<Product> _products = [];
  bool _loadingProducts = false;
  String _searchTerm = '';
  int _page = 1;
  int _perPage = 20;
  int _totalPages = 1;
  int _totalRecords = 0;

  // ── Cart ────────────────────────────────────────────────────────────────────
  final Map<String, CartItem> _cart = {};

  // ── Preorder cart (separate from the regular cart) ─────────────────────────
  final Map<String, PreorderItem> _preorderCart = {};

  // ── UI ──────────────────────────────────────────────────────────────────────
  bool _placingOrder = false;
  bool _showCart = false;
  bool _showPreorderCart = false;
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _loadCustomers();
    _loadProducts();
    _customerSearchCtrl.addListener(_filterCustomers);
    _customerFocusNode.addListener(_onCustomerFocusChange);
  }

  @override
  void dispose() {
    _customerOverlay?.remove();
    _customerOverlay = null;
    _searchCtrl.dispose();
    _customerSearchCtrl.dispose();
    _customerFocusNode.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _filterCustomers() {
    final query = _customerSearchCtrl.text.toLowerCase().trim();
    setState(() {
      if (query.isEmpty) {
        _filteredCustomers = List.from(_customers);
      } else {
        _filteredCustomers =
            _customers.where((c) {
              final nameMatch = c.name.toLowerCase().contains(query);
              final idMatch = c.userId.toLowerCase().contains(query);
              final mobileMatch = c.mobileNumber.contains(query);
              return nameMatch || idMatch || mobileMatch;
            }).toList();
      }
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  /// Hides the first 5 characters of a user id (e.g. ABCDE12345 -> 12345).
  String _maskId(String id) => id.length > 5 ? id.substring(5) : id;

  /// Display label: User Name (id)
  String _customerLabel(Customer c) => '${c.name} (${_maskId(c.userId)})';

  String _fmtPrice(double v) => '₹${v.toStringAsFixed(2)}';

  String _today() {
    final d = DateTime.now();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  bool get _isAfterCutoff => DateTime.now().hour >= 18;

  String? _nextDateForDay(String dayName, String endDate) {
    const days = [
      'Sunday',
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
    ];
    final target = days.indexOf(dayName);
    if (target == -1) return null;
    final now = DateTime.now();
    int diff = target - now.weekday % 7;
    if (diff < 0) diff += 7;
    final next = DateTime(
      now.year,
      now.month,
      now.day,
    ).add(Duration(days: diff));
    if (endDate.isNotEmpty) {
      final end = DateTime.tryParse(endDate);
      if (end != null && next.isAfter(end)) return null;
    }
    return '${next.year}-${next.month.toString().padLeft(2, '0')}-${next.day.toString().padLeft(2, '0')}';
  }

  List<({String day, String date})> _filteredDays(Product p) {
    final todayStr = _today();
    return p.availableDays
        .split(',')
        .map((d) => d.trim())
        .where((d) => d.isNotEmpty)
        .map((d) => (day: d, date: _nextDateForDay(d, p.endDate) ?? ''))
        .where((d) => d.date.isNotEmpty)
        .where((d) => !(_isAfterCutoff && d.date == todayStr))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  List<ProductSlot> _filteredSlots(Product p, String selectedDate) {
    if (selectedDate != _today()) return p.slots;
    final now = DateTime.now();
    return p.slots.where((s) {
      if (s.endTime.isEmpty) return true;
      final parts = s.endTime.split(':');
      if (parts.length < 2) return true;
      final end = DateTime(
        now.year,
        now.month,
        now.day,
        int.tryParse(parts[0]) ?? 23,
        int.tryParse(parts[1]) ?? 59,
      );
      return end.isAfter(now);
    }).toList();
  }

  Color _stockColor(String status) {
    switch (status) {
      case 'Good Stock':
        return _success;
      case 'Moving Fast':
        return _accent;
      case 'Hurry Up':
        return _warning;
      case 'Out of Stock':
        return _danger;
      default:
        return _inkLight;
    }
  }

  Color _stockBg(String status) {
    switch (status) {
      case 'Good Stock':
        return const Color(0xFFDCFCE7);
      case 'Moving Fast':
        return const Color(0xFFDBEAFE);
      case 'Hurry Up':
        return const Color(0xFFFEF3C7);
      case 'Out of Stock':
        return const Color(0xFFFEE2E2);
      default:
        return _surface;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API CALLS
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _loadCustomers() async {
    setState(() => _loadingCustomers = true);
    try {
      final res = await _api.callApi(
        requestTag: 'user_dropdown_list',
        vcon: {'per_page': 200, 'is_active': 1},
        requireAuth: true,
      );
      final users = (res['content']?['users'] as List? ?? []);
      final customers =
          users
              .whereType<Map>()
              .map(
                (u) => Customer(
                  userId: u['user_id']?.toString() ?? '',
                  name: u['first_name']?.toString() ?? '',
                  mobileNumber: u['mobile_number']?.toString() ?? '',
                ),
              )
              .toList();
      setState(() {
        _customers = customers;
        _filteredCustomers = List.from(customers);
        if (widget.initialUserId != null && widget.initialUserId!.isNotEmpty) {
          try {
            _selectedCustomer = customers.firstWhere(
              (c) => c.userId == widget.initialUserId,
            );
            _customerSearchCtrl.text = _customerLabel(_selectedCustomer!);
          } catch (_) {
            // Customer not found in the loaded list (e.g. inactive) —
            // leave unselected rather than crash.
          }
        }
      });
    } catch (e) {
      _showSnack('Failed to load customers: $e', isError: true);
    } finally {
      if (mounted) setState(() => _loadingCustomers = false);
    }
  }

  Future<void> _loadProducts({bool resetPage = true}) async {
    if (resetPage) _page = 1;
    setState(() => _loadingProducts = true);
    try {
      final res = await _api.callApi(
        requestTag: 'get_spu_offer_product_list',
        vcon: {
          'current_date': _today(),
          'source': '',
          'order_type': '',
          'search_term': _searchTerm,
          'page': _page,
          'per_page': _perPage,
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) throw Exception(content['message']);
      final list = (content['list'] as List? ?? []);
      final pagination = content['pagination'] as Map<String, dynamic>? ?? {};
      setState(() {
        _products =
            list
                .whereType<Map>()
                .map((e) => Product.fromJson(Map<String, dynamic>.from(e)))
                .toList();
        _totalPages = pagination['total_pages'] ?? 1;
        _totalRecords = pagination['total_records'] ?? _products.length;
      });
    } catch (e) {
      _showSnack('Failed to load products: $e', isError: true);
    } finally {
      if (mounted) setState(() => _loadingProducts = false);
    }
  }

  Future<void> _placeOrder() async {
    if (_selectedCustomer == null) {
      _showSnack('Please select a customer', isError: true);
      return;
    }
    if (_cart.isEmpty) {
      _showSnack('Cart is empty', isError: true);
      return;
    }
    setState(() => _placingOrder = true);

    try {
      final Map<String, List<CartItem>> groups = {};
      for (final item in _cart.values) {
        final key = '${item.selectedDate}_${item.selectedSlotId}';
        groups.putIfAbsent(key, () => []).add(item);
      }

      final List<String> orderIds = [];
      final List<List<({String name, String qty})>> orderDetails = [];
      for (final group in groups.values) {
        final orderItems =
            group.map((item) {
              final p = item.product;
              final base = <String, dynamic>{
                'product_id': p.productId,
                'product_name': p.productName,
                'category_id': p.categoryId,
                'category_name': p.categoryName,
                'unit_id': p.unitId,
                'unit': p.unit,
                'qs_product_id': p.qsProductId,
                'qs_product_name': p.qsProductName,
                'qs_qty': p.qsQty,
                'qs_unit': p.qsUnit,
                'order_qty': item.quantity.toString(),
                'slot_id': item.selectedSlotId,
                'slot_name': item.selectedSlotName,
              };
              if (p.source == 'spu') {
                base['spu_id'] = p.spuId;
                base['type'] = p.type;
                base['type_id'] = p.typeId;
              } else {
                base['offer_id'] = p.offerId;
              }
              return base;
            }).toList();

        final firstItem = group.first;
        final authCtx = await _api.getAuthContext();
        final profile = await _api.getEmployeeProfile();
        final staffId = authCtx['employee_id'] ?? '';
        final staffName = profile['name'] ?? '';
        // "hyviun" | "velon" — set at login / by the brand toggle
        final rawBt =
            (profile['current_business_type'] ?? '')
                .toString()
                .toLowerCase()
                .trim();
        final businessType =
            (rawBt == 'hyviun' || rawBt == 'velon') ? rawBt : 'hyviun';

        final res = await _api.callApi(
          requestTag: 'place_order',
          vcon: {
            'order_type': 'spu',
            'user_id': _selectedCustomer!.userId,
            'user_name': _selectedCustomer!.name,
            'business_type': businessType, // NEW
            'modify_date': firstItem.selectedDate,
            'modify_noon': 'PM',
            'slot_id': firstItem.selectedSlotId,
            'slot_name': firstItem.selectedSlotName,
            'is_approved': '0',
            'added_staff_id': staffId,
            'added_staff_name': staffName,
            'order': orderItems,
          },
          requireAuth: true,
        );
        final content = res['content'] as Map<String, dynamic>? ?? {};
        if (content['error'] == true) throw Exception(content['message']);
        final orderId = content['data']?['order_id']?.toString() ?? '';
        if (orderId.isNotEmpty) {
          orderIds.add(orderId);
          final processed =
              (content['data']?['processed_items'] as List? ?? []);
          final lines = <({String name, String qty})>[];
          // Combo products: show only the combo itself (e.g. "Tangy Spice
          // Mix Combo × 1"), never its component products.
          final comboItems = group.where((i) => i.product.isCombo).toList();
          final comboNames =
              comboItems.map((i) => i.product.productName).toSet();
          if (processed.isNotEmpty) {
            for (final it in processed.whereType<Map>()) {
              final name = it['product_name']?.toString() ?? '';
              final isComboLine = comboNames.contains(name);
              // Skip component lines that belong to a combo in this order.
              if (comboItems.isNotEmpty && !isComboLine) {
                final isRegularCartItem = group.any(
                  (i) => !i.product.isCombo && i.product.productName == name,
                );
                if (!isRegularCartItem) continue;
              }
              lines.add((
                name: name,
                qty: it['requested_qty']?.toString() ?? '',
              ));
            }
            // Backend didn't echo the combo itself → add it from the cart.
            for (final c in comboItems) {
              if (!lines.any((l) => l.name == c.product.productName)) {
                lines.add((
                  name: c.product.productName,
                  qty: c.quantity.toString(),
                ));
              }
            }
          } else {
            for (final item in group) {
              lines.add((
                name: item.product.productName,
                qty: item.quantity.toString(),
              ));
            }
          }
          orderDetails.add(lines);
        }
      }

      if (!mounted) return;
      _showOrderSuccess(orderIds, orderDetails);
      setState(() {
        _cart.clear();
        _showCart = false;
      });
      _loadProducts();
    } catch (e) {
      _showOrderError(_extractErrorMessage(e));
    } finally {
      if (mounted) setState(() => _placingOrder = false);
    }
  }

  Future<void> _openGenerateLink() async {
    // Generate Link is not allowed for preorders.
    if (_preorderCart.isNotEmpty) {
      _showSnack('Generate Link is not available for preorders', isError: true);
      return;
    }
    if (_selectedCustomer == null) {
      _showSnack('Please select a customer', isError: true);
      return;
    }
    if (_cart.isEmpty) {
      _showSnack('Cart is empty', isError: true);
      return;
    }
    final generated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder:
            (_) => CartPaymentLinkScreen(
              customer: _selectedCustomer!,
              items: _cart.values.toList(),
            ),
      ),
    );
    // link was generated → the order is placed when the customer pays,
    // so refresh the cart exactly like after Place Order
    if (generated == true && mounted) {
      setState(() {
        _cart.clear();
        _showCart = false;
      });
      _loadProducts();
    }
  }

  /// Sends every product in the preorder cart in ONE create_preorder call.
  Future<void> _confirmPreorders() async {
    if (_selectedCustomer == null) {
      _showSnack('Please select a customer', isError: true);
      return;
    }
    if (_preorderCart.isEmpty) {
      _showSnack('Preorder cart is empty', isError: true);
      return;
    }
    setState(() => _placingOrder = true);
    try {
      final authCtx = await _api.getAuthContext();
      final profile = await _api.getEmployeeProfile();
      final staffId = authCtx['employee_id'] ?? '';
      final staffName = profile['name'] ?? '';

      final products =
          _preorderCart.values.map((item) {
            final p = item.product;
            return <String, dynamic>{
              'product_id': p.productId,
              'product_name': p.productName,
              'product_category_id': p.categoryId,
              'product_category_name': p.categoryName,
              'unit_id': p.unitId,
              'unit_name': p.unit,
              'qs_product_id': p.qsProductId,
              'qs_product_name': p.qsProductName,
              'qs_qty': p.qsQty,
              'requested_qty': item.quantity,
              'max_delivery_date': item.maxDate,
              'type': p.type,
              'type_id': p.typeId,
            };
          }).toList();

      final res = await _api.callApi(
        requestTag: 'create_preorder',
        vcon: {
          'user_id': _selectedCustomer!.userId,
          'user_name': _selectedCustomer!.name,
          'added_staff_id': staffId,
          'added_staff_name': staffName,
          'products': products,
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) throw Exception(content['message']);

      final ids =
          (content['preorders'] as List? ?? [])
              .whereType<Map>()
              .map((e) => e['preorder_id']?.toString() ?? '')
              .where((id) => id.isNotEmpty)
              .toList();

      // Product name + requested qty for each booked preorder (same order
      // as the cart / the API response).
      final preorderList = (content['preorders'] as List? ?? []);
      final cartItems = _preorderCart.values.toList();
      final details = <List<({String name, String qty})>>[];
      for (int i = 0; i < ids.length; i++) {
        final resp =
            i < preorderList.length && preorderList[i] is Map
                ? preorderList[i] as Map
                : const {};
        final item = i < cartItems.length ? cartItems[i] : null;
        final name =
            (resp['product_name']?.toString().isNotEmpty ?? false)
                ? resp['product_name'].toString()
                : (item?.product.productName ?? '');
        final qtyVal =
            (resp['requested_qty']?.toString().isNotEmpty ?? false)
                ? resp['requested_qty'].toString()
                : (item?.quantity.toString() ?? '');
        details.add([(name: name, qty: qtyVal)]);
      }

      if (!mounted) return;
      _showPreorderSuccess(ids, details);
      setState(() {
        _preorderCart.clear();
        _showPreorderCart = false;
      });
      _loadProducts();
    } catch (e) {
      _showOrderError(_extractErrorMessage(e));
    } finally {
      if (mounted) setState(() => _placingOrder = false);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // CART LOGIC
  // ─────────────────────────────────────────────────────────────────────────

  /// Regular products and preorder products can't be mixed: once something is
  /// in the preorder cart, regular products are blocked (and vice versa).
  /// Returns true if the product is (now) in the regular cart.
  bool _addToCart(Product p) {
    if (_cart.containsKey(p.cartKey)) return true;
    if (_preorderCart.isNotEmpty) {
      _showSnack(
        'Preorder cart has items. Place or clear the preorder before adding regular products.',
        isError: true,
      );
      return false;
    }
    final days = _filteredDays(p);
    if (days.isEmpty || p.slots.isEmpty) {
      _showSnack(
        'No available delivery days/slots for this product',
        isError: true,
      );
      return false;
    }
    final firstDay = days.first;
    final slots = _filteredSlots(p, firstDay.date);
    if (slots.isEmpty) {
      _showSnack('No slots available for this product today', isError: true);
      return false;
    }
    setState(() {
      _cart[p.cartKey] = CartItem(
        product: p,
        quantity: 1,
        selectedDay: firstDay.day,
        selectedDate: firstDay.date,
        selectedSlotId: slots.first.slotId,
        selectedSlotName: slots.first.slotName,
      );
    });
    return true;
  }

  void _removeFromCart(String key) => setState(() => _cart.remove(key));

  void _updateQty(String key, int qty) {
    if (qty <= 0) {
      _removeFromCart(key);
      return;
    }
    setState(() => _cart[key]!.quantity = qty.clamp(1, 999));
  }

  void _updateDay(String key, String day, String date) {
    setState(() {
      final item = _cart[key]!;
      item.selectedDay = day;
      item.selectedDate = date;
      final slots = _filteredSlots(item.product, date);
      if (slots.isNotEmpty) {
        item.selectedSlotId = slots.first.slotId;
        item.selectedSlotName = slots.first.slotName;
      }
    });
  }

  void _updateSlot(String key, ProductSlot slot) {
    setState(() {
      _cart[key]!.selectedSlotId = slot.slotId;
      _cart[key]!.selectedSlotName = slot.slotName;
    });
  }

  double get _cartTotal => _cart.values.fold(
    0,
    (sum, i) => sum + i.product.nativePrice * i.quantity,
  );

  // ── Preorder cart logic ────────────────────────────────────────────────────
  double get _preorderMinTotal =>
      _preorderCart.values.fold(0.0, (sum, i) => sum + i.minTotal);

  double get _preorderMaxTotal =>
      _preorderCart.values.fold(0.0, (sum, i) => sum + i.maxTotal);

  String _fmtRange(double min, double max) =>
      '${_fmtPrice(min)} – ${_fmtPrice(max)}';

  void _upsertPreorder(
    Product p,
    int qty,
    String maxDate,
    int timeline,
    DateTime? customDate,
  ) {
    setState(() {
      _preorderCart[p.cartKey] = PreorderItem(
        product: p,
        quantity: qty,
        timeline: timeline,
        customDate: customDate,
        maxDate: maxDate,
      );
    });
  }

  void _removePreorder(String key) => setState(() => _preorderCart.remove(key));

  void _updatePreorderQty(String key, int qty) {
    if (qty <= 0) {
      _removePreorder(key);
      return;
    }
    setState(() => _preorderCart[key]!.quantity = qty.clamp(1, 999));
  }

  void _openPreorderCart() {
    if (_selectedCustomer == null) {
      _showSnack('Please select a customer first', isError: true);
      return;
    }
    _customerFocusNode.unfocus();
    _hideCustomerOverlay();
    setState(() => _showPreorderCart = true);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DIALOGS
  // ─────────────────────────────────────────────────────────────────────────

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: _white,
        elevation: 6,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color:
                isError
                    ? _danger.withOpacity(0.25)
                    : _success.withOpacity(0.25),
          ),
        ),
        content: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color:
                    isError
                        ? _danger.withOpacity(0.1)
                        : _success.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isError
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_rounded,
                size: 16,
                color: isError ? _danger : _success,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                msg,
                style: TextStyle(
                  color: isError ? _danger : _ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showOrderSuccess(
    List<String> ids,
    List<List<({String name, String qty})>> details,
  ) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _OrderSuccessDialog(orderIds: ids, details: details),
    );
  }

  void _showPreorderSuccess(
    List<String> preorderIds,
    List<List<({String name, String qty})>> details,
  ) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (_) => _OrderSuccessDialog(
            orderIds: preorderIds,
            details: details,
            hideIdPrefixChars: 4,
            buttonColor: const Color(0xFFF59E0B),
            title:
                preorderIds.length > 1
                    ? 'Preorders Booked! 🎉'
                    : 'Preorder Booked! 🎉',
            subtitle: 'Your preorder is confirmed and\nbeing processed.',
            idsLabel: preorderIds.length > 1 ? 'Preorder IDs' : 'Preorder ID',
            emptyIdsText: 'Preorder booked successfully.',
          ),
    );
  }

  /// Pulls the real backend message out of whatever callApi() throws.
  /// Handles three shapes, in order:
  ///   1. The thrown text already IS the message (normal `throw Exception(content['message'])` case).
  ///   2. The thrown text contains an embedded JSON body (e.g. "HTTP Error: 402: {...}")
  ///      — parse out content.message / metadata.error_message.
  ///   3. Nothing usable is found — fall back to the raw text so nothing is silently swallowed.
  String _extractErrorMessage(Object error) {
    final raw = error.toString().replaceFirst('Exception: ', '');

    // Try to find a JSON object embedded anywhere in the string.
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start != -1 && end != -1 && end > start) {
      final jsonSlice = raw.substring(start, end + 1);
      try {
        final decoded = jsonDecode(jsonSlice);
        if (decoded is Map) {
          final content =
              (decoded['content'] is Map) ? decoded['content'] as Map : decoded;
          final metadata =
              (content['metadata'] is Map) ? content['metadata'] as Map : null;
          final msg = content['message'] ?? metadata?['error_message'];
          if (msg is String && msg.trim().isNotEmpty) return msg;
        }
      } catch (_) {
        // Not valid JSON — fall through to raw text below.
      }
    }
    return raw;
  }

  void _showOrderError(String message) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder:
          (_) => AlertDialog(
            backgroundColor: _white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _danger.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.error_outline_rounded,
                    color: _danger,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Unable to Place Order',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ),
              ],
            ),
            content: Text(
              message,
              style: const TextStyle(
                fontSize: 14,
                color: _inkLight,
                height: 1.4,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text(
                  'OK',
                  style: TextStyle(color: _accent, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
    );
  }

  /// Opens the cart only when a customer has been selected.
  void _openCart() {
    if (_selectedCustomer == null) {
      _showSnack('Please select a customer first', isError: true);
      return;
    }
    _customerFocusNode.unfocus();
    _hideCustomerOverlay();
    setState(() => _showCart = true);
  }

  void _openPreorderDialog(Product p) {
    if (_selectedCustomer == null) {
      _showSnack('Please select a customer first', isError: true);
      return;
    }
    final existing = _preorderCart[p.cartKey];
    // Regular cart has items → preorder products can't be added (editing an
    // item already in the preorder cart is still allowed).
    if (existing == null && _cart.isNotEmpty) {
      _showSnack(
        'Cart has regular products. Place or clear the cart before adding preorder products.',
        isError: true,
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _PreorderSheet(
            product: p,
            initial: existing,
            onConfirm: (qty, maxDate, timeline, customDate) {
              Navigator.pop(context);
              _upsertPreorder(p, qty, maxDate, timeline, customDate);
            },
            onRemove:
                existing == null
                    ? null
                    : () {
                      Navigator.pop(context);
                      _removePreorder(p.cartKey);
                    },
          ),
    );
  }

  // ── Customer selection (inline autocomplete — bar itself is the input) ──
  void _onCustomerFocusChange() {
    if (_customerFocusNode.hasFocus) {
      setState(() {
        _customerDropdownOpen = true;
        // Show the full list on open; typing will narrow it via _filterCustomers.
        _filteredCustomers = List.from(_customers);
      });
      _showCustomerOverlay();
      // Select all existing text so typing immediately overwrites it.
      _customerSearchCtrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _customerSearchCtrl.text.length,
      );
    } else {
      // Small delay so a tap on a suggestion can register before we close.
      Future.delayed(const Duration(milliseconds: 180), () {
        if (mounted && !_customerFocusNode.hasFocus) {
          setState(() => _customerDropdownOpen = false);
          _hideCustomerOverlay();
        }
      });
    }
  }

  void _showCustomerOverlay() {
    if (_customerOverlay != null) return;
    _customerOverlay = OverlayEntry(
      builder: (ctx) {
        final box =
            _customerFieldKey.currentContext?.findRenderObject() as RenderBox?;
        if (box == null || !box.attached) return const SizedBox.shrink();
        final width = box.size.width;
        final fieldBottom = box.localToGlobal(Offset(0, box.size.height)).dy;
        final media = MediaQuery.of(ctx);
        // Keep the list inside the visible area (above the keyboard).
        final available =
            media.size.height - media.viewInsets.bottom - fieldBottom - 16;
        final maxH = available.clamp(120.0, 340.0).toDouble();
        return Positioned(
          left: 0,
          top: 0,
          width: width,
          child: CompositedTransformFollower(
            link: _customerLink,
            showWhenUnlinked: false,
            targetAnchor: Alignment.bottomLeft,
            followerAnchor: Alignment.topLeft,
            offset: const Offset(0, 6),
            child: TextFieldTapRegion(
              child: Material(
                color: Colors.transparent,
                child: _buildCustomerDropdownPanel(maxH),
              ),
            ),
          ),
        );
      },
    );
    Overlay.of(context).insert(_customerOverlay!);
  }

  void _hideCustomerOverlay() {
    _customerOverlay?.remove();
    _customerOverlay = null;
  }

  void _selectCustomer(Customer c) {
    setState(() {
      _selectedCustomer = c;
      _customerSearchCtrl.text = _customerLabel(c);
      _customerDropdownOpen = false;
    });
    _hideCustomerOverlay();
    _customerFocusNode.unfocus();
  }

  void _clearCustomer() {
    setState(() {
      _selectedCustomer = null;
      _customerSearchCtrl.clear();
      _filteredCustomers = List.from(_customers);
    });
  }

  Widget _buildCustomerDropdownPanel([double maxHeight = 340]) {
    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child:
          _loadingCustomers
              ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator(color: _accent)),
              )
              : _filteredCustomers.isEmpty
              ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.person_off_rounded,
                        size: 40,
                        color: Color(0xFFE4E8F0),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'No customers found',
                        style: TextStyle(color: Color(0xFF6B7280)),
                      ),
                    ],
                  ),
                ),
              )
              : ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.all(8),
                itemCount: _filteredCustomers.length,
                itemBuilder: (_, i) {
                  final c = _filteredCustomers[i];
                  final isSelected = _selectedCustomer?.userId == c.userId;
                  return GestureDetector(
                    onTap: () => _selectCustomer(c),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isSelected ? _accentSoft : _white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected ? _accent : _border,
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color:
                                  isSelected
                                      ? _accent.withOpacity(0.15)
                                      : _surface,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.person_rounded,
                              size: 18,
                              color: isSelected ? _accent : _inkLight,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _customerLabel(c),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: isSelected ? _accent : _ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (c.mobileNumber.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: _surface,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.call_rounded,
                                    size: 11,
                                    color: _inkLight,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    c.mobileNumber,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: _inkLight,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (isSelected) ...[
                            const SizedBox(width: 8),
                            Container(
                              width: 20,
                              height: 20,
                              decoration: const BoxDecoration(
                                color: _accent,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.check_rounded,
                                size: 12,
                                color: _white,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Keep the floating customer list in sync with the latest state.
    if (_customerOverlay != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _customerOverlay?.markNeedsBuild();
      });
    }
    return Scaffold(
      backgroundColor: _surface,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          // Customer dropdown / filters only on the product view.
          // The cart screen just shows the (read-only) selected customer.
          if (!_showCart && !_showPreorderCart) _buildTopBar(),
          Expanded(
            child:
                _showPreorderCart
                    ? _buildPreorderCartView()
                    : _showCart
                    ? _buildCartView()
                    : _buildProductView(),
          ),
        ],
      ),
      floatingActionButton: _buildCartFabs(),
    );
  }

  Widget? _buildCartFabs() {
    final onProducts = !_showCart && !_showPreorderCart;
    final showPre = onProducts && _preorderCart.isNotEmpty;
    final showReg = onProducts && _cart.isNotEmpty;
    if (!showPre && !showReg) return null;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (showPre)
            FloatingActionButton.extended(
              heroTag: 'preorder_cart_fab',
              backgroundColor: _warning,
              onPressed: _openPreorderCart,
              icon: const Icon(Icons.bookmark_rounded, color: _white),
              // e.g. "Preorder (2)  ₹300.00 – ₹450.00"
              label: Text(
                'Preorder (${_preorderCart.length})  ${_fmtRange(_preorderMinTotal, _preorderMaxTotal)}',
                style: const TextStyle(
                  color: _white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              elevation: 0,
            ),
          if (showPre && showReg) const SizedBox(height: 10),
          if (showReg)
            FloatingActionButton.extended(
              heroTag: 'order_cart_fab',
              backgroundColor: _accent,
              onPressed: _openCart,
              icon: const Icon(Icons.shopping_cart_rounded, color: _white),
              label: Text(
                'Cart (${_cart.length})  ${_fmtPrice(_cartTotal)}',
                style: const TextStyle(
                  color: _white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              elevation: 0,
            ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: _white,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
        onPressed: () {
          if (_showPreorderCart) {
            setState(() => _showPreorderCart = false);
          } else if (_showCart) {
            setState(() => _showCart = false);
          } else {
            Navigator.pop(context);
          }
        },
        padding: EdgeInsets.zero,
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_accent, Color(0xFF6C4EFF)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.add_shopping_cart_rounded,
              size: 18,
              color: _white,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            _showPreorderCart
                ? 'Preorder Cart'
                : _showCart
                ? 'Cart'
                : 'Place Order',
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: _ink,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
      actions: const [],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: _border),
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(color: _white),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Customer selector row — now an autocomplete field itself
          Row(
            children: [
              Expanded(
                child: CompositedTransformTarget(
                  link: _customerLink,
                  child: TextField(
                    key: _customerFieldKey,
                    controller: _customerSearchCtrl,
                    focusNode: _customerFocusNode,
                    onTapOutside: (_) => _customerFocusNode.unfocus(),
                    enabled: !widget.lockCustomer,
                    style: TextStyle(
                      fontSize: 14,
                      color: _ink,
                      fontWeight:
                          _selectedCustomer != null
                              ? FontWeight.w600
                              : FontWeight.w400,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Select or search customer...',
                      hintStyle: const TextStyle(
                        color: _inkLight,
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                      ),
                      prefixIcon: const Icon(
                        Icons.person_rounded,
                        size: 18,
                        color: _inkLight,
                      ),
                      suffixIcon:
                          widget.lockCustomer
                              ? const Icon(
                                Icons.lock_rounded,
                                size: 16,
                                color: _inkLight,
                              )
                              : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_customerSearchCtrl.text.isNotEmpty)
                                    IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: _inkLight,
                                      ),
                                      onPressed: _clearCustomer,
                                    ),
                                  GestureDetector(
                                    onTap: () {
                                      if (_customerFocusNode.hasFocus) {
                                        _customerFocusNode.unfocus();
                                      } else {
                                        _customerFocusNode.requestFocus();
                                      }
                                    },
                                    child: Icon(
                                      _customerDropdownOpen
                                          ? Icons.arrow_drop_up_rounded
                                          : Icons.arrow_drop_down_rounded,
                                      size: 20,
                                      color: _inkLight,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                ],
                              ),
                      filled: true,
                      fillColor: _surface,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: _border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: _border),
                      ),
                      disabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: _border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: _accent),
                      ),
                    ),
                    onChanged:
                        (_) => setState(
                          () {},
                        ), // refresh suffix (clear button) + list
                  ),
                ),
              ),
            ],
          ),

          // Customer suggestions now float as an overlay (see
          // _showCustomerOverlay) so they never push the content down.

          // Search — only shown on product view
          if (!_showCart) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _searchCtrl,
              style: const TextStyle(fontSize: 15, color: _ink),
              decoration: InputDecoration(
                hintText: 'Search product…',
                hintStyle: const TextStyle(color: _inkLight, fontSize: 14),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: _inkLight,
                  size: 20,
                ),
                suffixIcon:
                    _searchTerm.isNotEmpty
                        ? IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: _inkLight,
                          ),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _searchTerm = '');
                            _loadProducts();
                          },
                        )
                        : null,
                filled: true,
                fillColor: _surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _accent),
                ),
              ),
              onChanged: (v) {
                _searchDebounce?.cancel();
                _searchDebounce = Timer(const Duration(milliseconds: 400), () {
                  setState(() => _searchTerm = v.trim());
                  _loadProducts();
                });
              },
              onSubmitted: (_) => _loadProducts(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProductView() {
    if (_loadingProducts) {
      return const Center(child: CircularProgressIndicator(color: _accent));
    }
    if (_products.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inventory_2_rounded, size: 48, color: Color(0xFFE4E8F0)),
            SizedBox(height: 10),
            Text(
              'No products found',
              style: TextStyle(color: Color(0xFF6B7280)),
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Row(
            children: [
              Text(
                '$_totalRecords products',
                style: const TextStyle(
                  fontSize: 13,
                  color: _inkLight,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              // Inline Add-style pagination: Add < 1/2 >
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap:
                        _page <= 1
                            ? null
                            : () {
                              setState(() => _page--);
                              _loadProducts(resetPage: false);
                            },
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: _page <= 1 ? _surface : _accent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.chevron_left_rounded,
                        size: 18,
                        color: _page <= 1 ? _border : _white,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      '$_page / $_totalPages',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap:
                        _page >= _totalPages
                            ? null
                            : () {
                              setState(() => _page++);
                              _loadProducts(resetPage: false);
                            },
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: _page >= _totalPages ? _surface : _accent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: _page >= _totalPages ? _border : _white,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              MediaQuery.of(context).padding.bottom + 100,
            ),
            itemCount: _products.length,
            itemBuilder: (_, i) {
              final product = _products[i];
              final cartItem = _cart[product.cartKey];
              final days = _filteredDays(product);
              final slotDate =
                  cartItem?.selectedDate ??
                  (days.isNotEmpty ? days.first.date : _today());
              return _ProductTile(
                product: product,
                inCart: _cart.containsKey(product.cartKey),
                inPreorderCart: _preorderCart.containsKey(product.cartKey),
                cartItem: cartItem,
                onAdd: () => _addToCart(product),
                onRemove: () => _removeFromCart(product.cartKey),
                onQtyChange: (q) => _updateQty(product.cartKey, q),
                onBook: () => _openPreorderDialog(product),
                stockColor: _stockColor(product.stockStatus),
                stockBg: _stockBg(product.stockStatus),
                fmtPrice: _fmtPrice,
                filteredDays: days,
                // Only show slots whose cutoff time hasn't already passed today.
                filteredSlots: _filteredSlots(product, slotDate),
                onDayChange:
                    (day, date) => _updateDay(product.cartKey, day, date),
                onSlotChange: (slot) => _updateSlot(product.cartKey, slot),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCartView() {
    if (_cart.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.shopping_cart_outlined,
              size: 56,
              color: Color(0xFFE4E8F0),
            ),
            SizedBox(height: 12),
            Text(
              'Your cart is empty',
              style: TextStyle(color: Color(0xFF6B7280)),
            ),
            SizedBox(height: 6),
            Text(
              'Go back and add products',
              style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              if (_selectedCustomer != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _accentSoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _accent.withOpacity(0.15)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.person_rounded,
                        size: 16,
                        color: _accent,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _customerLabel(_selectedCustomer!),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: _accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ..._cart.entries.map(
                (e) => _CartItemTile(
                  item: e.value,
                  cartKey: e.key,
                  filteredDays: _filteredDays(e.value.product),
                  filteredSlots: _filteredSlots(
                    e.value.product,
                    e.value.selectedDate,
                  ),
                  onRemove: () => _removeFromCart(e.key),
                  onQtyChange: (q) => _updateQty(e.key, q),
                  onDayChange: (day, date) => _updateDay(e.key, day, date),
                  onSlotChange: (slot) => _updateSlot(e.key, slot),
                  fmtPrice: _fmtPrice,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.of(context).padding.bottom,
          ),
          decoration: const BoxDecoration(
            color: _white,
            border: Border(top: BorderSide(color: _border)),
          ),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Total',
                    style: TextStyle(fontSize: 13, color: _inkLight),
                  ),
                  Text(
                    _fmtPrice(_cartTotal),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: _accent,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed:
                      (_placingOrder || _selectedCustomer == null)
                          ? null
                          : _placeOrder,
                  icon:
                      _placingOrder
                          ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _white,
                            ),
                          )
                          : const Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                            color: _white,
                          ),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _placingOrder ? 'Placing…' : 'Place Order',
                      style: const TextStyle(
                        color: _white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _success,
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
              // Generate Link: shown for every business type (incl. velon) in the
              // regular cart. It is NOT shown in the Preorder cart.
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed:
                      (_placingOrder || _selectedCustomer == null)
                          ? null
                          : _openGenerateLink,
                  icon: const Icon(Icons.link_rounded, size: 18, color: _white),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Generate Link',
                      style: TextStyle(
                        color: _white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accent,
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPreorderCartView() {
    if (_preorderCart.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.bookmark_border_rounded, size: 56, color: _border),
            SizedBox(height: 12),
            Text(
              'Your preorder cart is empty',
              style: TextStyle(color: _inkLight),
            ),
            SizedBox(height: 6),
            Text(
              'Go back and add preorder products',
              style: TextStyle(fontSize: 13, color: _inkLight),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              if (_selectedCustomer != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _accentSoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _accent.withOpacity(0.15)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.person_rounded,
                        size: 16,
                        color: _accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _customerLabel(_selectedCustomer!),
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: _accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ..._preorderCart.entries.map(
                (e) => _PreorderCartItemTile(
                  item: e.value,
                  fmtRange: _fmtRange,
                  onEdit: () => _openPreorderDialog(e.value.product),
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.of(context).padding.bottom,
          ),
          decoration: const BoxDecoration(
            color: _white,
            border: Border(top: BorderSide(color: _border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Estimated Total',
                      style: TextStyle(fontSize: 13, color: _inkLight),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _fmtRange(_preorderMinTotal, _preorderMaxTotal),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: _warning,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed:
                    (_placingOrder || _selectedCustomer == null)
                        ? null
                        : _confirmPreorders,
                icon:
                    _placingOrder
                        ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _white,
                          ),
                        )
                        : const Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: _white,
                        ),
                label: Text(
                  _placingOrder ? 'Booking…' : 'Confirm Preorder',
                  style: const TextStyle(
                    color: _white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _warning,
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 16,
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
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ANIMATED SUCCESS DIALOG WITH CONFETTI
// ─────────────────────────────────────────────────────────────────────────────
class _OrderSuccessDialog extends StatefulWidget {
  final List<String> orderIds;
  final String title;
  final String subtitle;
  final String idsLabel;
  final String emptyIdsText;
  final List<List<({String name, String qty})>> details;
  final int hideIdPrefixChars;
  final Color? buttonColor;
  const _OrderSuccessDialog({
    required this.orderIds,
    this.details = const [],
    this.hideIdPrefixChars = 0,
    this.buttonColor,
    this.title = 'Order Placed! 🎉',
    this.subtitle = 'Your order is confirmed and\nbeing processed.',
    this.idsLabel = 'Order IDs',
    this.emptyIdsText = 'Orders placed successfully.',
  });

  @override
  State<_OrderSuccessDialog> createState() => _OrderSuccessDialogState();
}

class _OrderSuccessDialogState extends State<_OrderSuccessDialog>
    with TickerProviderStateMixin {
  late AnimationController _scaleCtrl;
  late AnimationController _confettiCtrl;
  late Animation<double> _scale;
  late Animation<double> _fade;

  static const Color _success = Color(0xFF10B981);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _accent = Color(0xFF3B6FFF);

  final List<_ConfettiParticle> _particles = [];
  final _random = _Rand();

  static const _confettiColors = [
    Color(0xFFFF4B8B), // pink
    Color(0xFF00C9C8), // teal
    Color(0xFFFFD93D), // yellow
    Color(0xFF6C4EFF), // purple
    Color(0xFF3B6FFF), // blue
    Color(0xFFFF6B35), // orange
    Color(0xFF10B981), // green
  ];

  @override
  void initState() {
    super.initState();

    // Scale + fade for the dialog card
    _scaleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _scale = CurvedAnimation(parent: _scaleCtrl, curve: Curves.elasticOut);
    _fade = CurvedAnimation(parent: _scaleCtrl, curve: Curves.easeIn);

    // Confetti burst controller — drives particle positions
    _confettiCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );

    // Seed particles
    for (int i = 0; i < 60; i++) {
      _particles.add(
        _ConfettiParticle(
          color: _confettiColors[i % _confettiColors.length],
          x: _random.nextDouble(), // start X (0-1 across width)
          baseY: 0.35 + _random.nextDouble() * 0.3, // burst origin cluster
          speedX: (_random.nextDouble() - 0.5) * 0.6,
          speedY: -(_random.nextDouble() * 0.6 + 0.3),
          size: 4 + _random.nextDouble() * 6,
          shape: i % 3, // 0=square, 1=circle, 2=line
          rotationSpeed: (_random.nextDouble() - 0.5) * 8,
        ),
      );
    }

    _scaleCtrl.forward();
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted) _confettiCtrl.forward();
    });

    _confettiCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _scaleCtrl.dispose();
    _confettiCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Stack(
      children: [
        // ── Confetti layer (full screen, ignores pointer) ──
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _ConfettiPainter(
                particles: _particles,
                progress: _confettiCtrl.value,
                screenSize: size,
              ),
            ),
          ),
        ),

        // ── Dialog ──
        Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            child: FadeTransition(
              opacity: _fade,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Animated check icon
                  ScaleTransition(
                    scale: _scale,
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: _success.withOpacity(0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_circle_rounded,
                        color: _success,
                        size: 46,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      color: _inkLight,
                      height: 1.5,
                    ),
                  ),
                  if (widget.orderIds.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      widget.idsLabel,
                      style: const TextStyle(
                        fontSize: 13,
                        color: _inkLight,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...widget.orderIds.asMap().entries.map((e) {
                      final raw = e.value;
                      final id =
                          widget.hideIdPrefixChars > 0 &&
                                  raw.length > widget.hideIdPrefixChars
                              ? raw.substring(widget.hideIdPrefixChars)
                              : raw;
                      final d =
                          e.key < widget.details.length
                              ? widget.details[e.key]
                              : null;
                      return Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF2F4FA),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              id,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                                fontFamily: 'monospace',
                              ),
                            ),
                            if (d != null)
                              for (final line in d)
                                if (line.name.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      '${line.name} × ${line.qty}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: _inkLight,
                                      ),
                                    ),
                                  ),
                          ],
                        ),
                      );
                    }),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        widget.emptyIdsText,
                        style: const TextStyle(fontSize: 14, color: _inkLight),
                      ),
                    ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: widget.buttonColor ?? _accent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        elevation: 0,
                      ),
                      child: const Text(
                        'Great, thanks!',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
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

// ── Confetti particle data ──────────────────────────────────────────────────
class _ConfettiParticle {
  final Color color;
  final double x; // horizontal start ratio (0–1)
  final double baseY; // vertical burst origin ratio
  final double speedX;
  final double speedY;
  final double size;
  final int shape; // 0=square, 1=circle, 2=strip
  final double rotationSpeed;
  const _ConfettiParticle({
    required this.color,
    required this.x,
    required this.baseY,
    required this.speedX,
    required this.speedY,
    required this.size,
    required this.shape,
    required this.rotationSpeed,
  });
}

// ── Confetti painter ────────────────────────────────────────────────────────
class _ConfettiPainter extends CustomPainter {
  final List<_ConfettiParticle> particles;
  final double progress; // 0 → 1
  final Size screenSize;

  const _ConfettiPainter({
    required this.particles,
    required this.progress,
    required this.screenSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress == 0) return;
    final paint = Paint()..style = PaintingStyle.fill;
    const gravity = 0.8;

    for (final p in particles) {
      // Ease-in-out progress with slight delay per particle
      final t = (progress * 1.1).clamp(0.0, 1.0);
      final alpha = (1.0 - (t - 0.6).clamp(0.0, 1.0) / 0.4);

      final dx = p.speedX * t * size.width;
      final dy = (p.speedY * t + 0.5 * gravity * t * t) * size.height;
      final cx = p.x * size.width + dx;
      final cy = p.baseY * size.height + dy;
      final rotation = p.rotationSpeed * t * 3.14;

      paint.color = p.color.withOpacity(alpha.clamp(0.0, 1.0));

      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(rotation);

      switch (p.shape) {
        case 0: // square
          canvas.drawRect(
            Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size),
            paint,
          );
          break;
        case 1: // circle
          canvas.drawCircle(Offset.zero, p.size / 2, paint);
          break;
        case 2: // strip
          canvas.drawRect(
            Rect.fromCenter(
              center: Offset.zero,
              width: p.size * 0.4,
              height: p.size * 1.8,
            ),
            paint,
          );
          break;
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.progress != progress;
}

// ── Simple pseudo-random helper (no dart:math import needed) ────────────────
class _Rand {
  int _seed = 42;
  double nextDouble() {
    _seed = (_seed * 1664525 + 1013904223) & 0xFFFFFFFF;
    return (_seed & 0x7FFFFFFF) / 0x7FFFFFFF;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT TILE  — compact card, bottom sheet for qty/date/slot
// ─────────────────────────────────────────────────────────────────────────────
class _ProductTile extends StatelessWidget {
  final Product product;
  final bool inCart;
  final bool inPreorderCart;
  final CartItem? cartItem;
  final bool Function() onAdd;
  final VoidCallback onRemove;
  final void Function(int) onQtyChange;
  final VoidCallback onBook;
  final Color stockColor;
  final Color stockBg;
  final String Function(double) fmtPrice;
  final List<({String day, String date})> filteredDays;
  final List<ProductSlot> filteredSlots;
  final void Function(String day, String date) onDayChange;
  final void Function(ProductSlot) onSlotChange;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkL = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);

  const _ProductTile({
    required this.product,
    required this.inCart,
    this.inPreorderCart = false,
    this.cartItem,
    required this.onAdd,
    required this.onRemove,
    required this.onQtyChange,
    required this.onBook,
    required this.stockColor,
    required this.stockBg,
    required this.fmtPrice,
    required this.filteredDays,
    required this.filteredSlots,
    required this.onDayChange,
    required this.onSlotChange,
  });

  void _openSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _AddToCartSheet(
            product: product,
            cartItem: cartItem,
            filteredDays: filteredDays,
            filteredSlots: filteredSlots,
            fmtPrice: fmtPrice,
            onQtyChange: onQtyChange,
            onDayChange: onDayChange,
            onSlotChange: onSlotChange,
            onRemove: onRemove,
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isPreorder = product.isPreorder;
    final isOffer = product.isOffer;
    final sourceBg =
        isOffer ? const Color(0xFFFCE7F3) : const Color(0xFFEDE9FE);
    final sourceColor =
        isOffer ? const Color(0xFF9D174D) : const Color(0xFF6D28D9);
    final price =
        isPreorder
            ? '${fmtPrice(product.minPrice)} – ${fmtPrice(product.maxPrice)}'
            : fmtPrice(product.nativePrice);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color:
              inPreorderCart
                  ? _warning.withOpacity(0.7)
                  : inCart
                  ? _accent.withOpacity(0.5)
                  : _border,
          width: (inCart || inPreorderCart) ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: sourceBg,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(
                isOffer ? Icons.local_offer_rounded : Icons.storefront_rounded,
                size: 20,
                color: sourceColor,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                product.displayName,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
                // No maxLines/ellipsis — show the full product name.
              ),
            ),
            const SizedBox(width: 10),
            Text(
              price,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: isPreorder ? _warning : _accent,
              ),
            ),
            const SizedBox(width: 8),
            // Action button
            if (isPreorder)
              GestureDetector(
                onTap: onBook,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: _warning,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    inPreorderCart
                        ? Icons.edit_rounded
                        : Icons.bookmark_add_rounded,
                    size: 16,
                    color: _white,
                  ),
                ),
              )
            else
              GestureDetector(
                onTap: () {
                  if (inCart) {
                    _openSheet(context);
                  } else if (onAdd()) {
                    _openSheet(context);
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: inCart ? _accent : _accent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    inCart ? Icons.edit_rounded : Icons.add_rounded,
                    size: 17,
                    color: _white,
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
// ADD TO CART BOTTOM SHEET
// ─────────────────────────────────────────────────────────────────────────────
class _AddToCartSheet extends StatefulWidget {
  final Product product;
  final CartItem? cartItem;
  final List<({String day, String date})> filteredDays;
  final List<ProductSlot> filteredSlots;
  final String Function(double) fmtPrice;
  final void Function(int) onQtyChange;
  final void Function(String day, String date) onDayChange;
  final void Function(ProductSlot) onSlotChange;
  final VoidCallback onRemove;

  const _AddToCartSheet({
    required this.product,
    required this.cartItem,
    required this.filteredDays,
    required this.filteredSlots,
    required this.fmtPrice,
    required this.onQtyChange,
    required this.onDayChange,
    required this.onSlotChange,
    required this.onRemove,
  });

  @override
  State<_AddToCartSheet> createState() => _AddToCartSheetState();
}

class _AddToCartSheetState extends State<_AddToCartSheet> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkL = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);

  late int _qty;
  late String _selectedDay;
  late String _selectedDate;
  late String _selectedSlotId;
  late String _selectedSlotName;

  String _fmtDate(String iso) {
    if (iso.isEmpty) return '';
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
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
    return '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]}';
  }

  @override
  void initState() {
    super.initState();
    final ci = widget.cartItem;
    _qty = ci?.quantity ?? 1;
    _selectedDay =
        ci?.selectedDay ??
        (widget.filteredDays.isNotEmpty ? widget.filteredDays.first.day : '');
    _selectedDate =
        ci?.selectedDate ??
        (widget.filteredDays.isNotEmpty ? widget.filteredDays.first.date : '');
    _selectedSlotId =
        ci?.selectedSlotId ??
        (widget.filteredSlots.isNotEmpty
            ? widget.filteredSlots.first.slotId
            : '');
    _selectedSlotName =
        ci?.selectedSlotName ??
        (widget.filteredSlots.isNotEmpty
            ? widget.filteredSlots.first.slotName
            : '');
  }

  void _pickDay(String day, String date) {
    setState(() {
      _selectedDay = day;
      _selectedDate = date;
    });
    widget.onDayChange(day, date);
  }

  void _pickSlot(ProductSlot s) {
    setState(() {
      _selectedSlotId = s.slotId;
      _selectedSlotName = s.slotName;
    });
    widget.onSlotChange(s);
  }

  void _setQty(int q) {
    if (q < 1) {
      // Quantity dropped below 1 — remove the item from the cart (and its
      // selection highlight on the product card) instead of blocking at 1.
      widget.onRemove();
      Navigator.of(context).pop();
      return;
    }
    setState(() => _qty = q.clamp(1, 999));
    widget.onQtyChange(_qty);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final subtotal = p.nativePrice * _qty;

    return Container(
      decoration: const BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle bar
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
          const SizedBox(height: 18),

          // Product header
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.displayName,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${p.categoryName} · ${p.unit}',
                      style: const TextStyle(fontSize: 13, color: _inkL),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    widget.fmtPrice(p.nativePrice),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _accent,
                    ),
                  ),
                  const Text(
                    'per unit',
                    style: TextStyle(fontSize: 12, color: _inkL),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 20),
          _divider(),
          const SizedBox(height: 18),

          // ── Quantity ──────────────────────────────────────────────────
          Row(
            children: [
              const Text(
                'Quantity',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const Spacer(),
              _qtyBtn(
                icon:
                    _qty <= 1
                        ? Icons.delete_outline_rounded
                        : Icons.remove_rounded,
                color: _danger,
                onTap: () => _setQty(_qty - 1),
              ),
              Container(
                width: 52,
                alignment: Alignment.center,
                child: Text(
                  '$_qty',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
              _qtyBtn(
                icon: Icons.add_rounded,
                color: _success,
                onTap: () => _setQty(_qty + 1),
              ),
            ],
          ),

          // ── Date (Day + Date) selector ────────────────────────────────
          if (widget.filteredDays.isNotEmpty) ...[
            const SizedBox(height: 20),
            _sectionLabel('Delivery Date'),
            const SizedBox(height: 10),
            SizedBox(
              height: 56,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: widget.filteredDays.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final d = widget.filteredDays[i];
                  final isSel = d.day == _selectedDay;
                  return GestureDetector(
                    onTap: () => _pickDay(d.day, d.date),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 72,
                      decoration: BoxDecoration(
                        color: isSel ? _accent : _surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isSel ? _accent : _border),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            d.day.length > 3 ? d.day.substring(0, 3) : d.day,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: isSel ? _white : _inkL,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _fmtDate(d.date),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isSel ? _white.withOpacity(0.9) : _ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],

          // ── Slot selector ─────────────────────────────────────────────
          if (widget.filteredSlots.isNotEmpty) ...[
            const SizedBox(height: 20),
            _sectionLabel('Delivery Slot'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children:
                  widget.filteredSlots.map((s) {
                    final isSel = s.slotId == _selectedSlotId;
                    return GestureDetector(
                      onTap: () => _pickSlot(s),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: isSel ? _accent : _surface,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: isSel ? _accent : _border),
                        ),
                        child: Text(
                          s.slotName,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: isSel ? _white : _inkL,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
            ),
          ],

          const SizedBox(height: 24),
          _divider(),
          const SizedBox(height: 16),

          // ── Footer: subtotal + confirm ────────────────────────────────
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Subtotal',
                    style: TextStyle(fontSize: 13, color: _inkL),
                  ),
                  Text(
                    widget.fmtPrice(subtotal),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: _accent,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'Add',
                  style: TextStyle(
                    color: _white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _qtyBtn({
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.25)),
        ),
        child: Icon(icon, size: 16, color: color),
      ),
    );
  }

  Widget _sectionLabel(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: _inkL,
      letterSpacing: 0.3,
    ),
  );

  Widget _divider() => Container(height: 1, color: _border);
}

// ─────────────────────────────────────────────────────────────────────────────
// CART ITEM TILE  — shows selected info; edit icon opens bottom sheet
// ─────────────────────────────────────────────────────────────────────────────
class _CartItemTile extends StatelessWidget {
  final CartItem item;
  final String cartKey;
  final List<({String day, String date})> filteredDays;
  final List<ProductSlot> filteredSlots;
  final VoidCallback onRemove;
  final void Function(int) onQtyChange;
  final void Function(String day, String date) onDayChange;
  final void Function(ProductSlot) onSlotChange;
  final String Function(double) fmtPrice;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkL = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _danger = Color(0xFFEF4444);

  const _CartItemTile({
    required this.item,
    required this.cartKey,
    required this.filteredDays,
    required this.filteredSlots,
    required this.onRemove,
    required this.onQtyChange,
    required this.onDayChange,
    required this.onSlotChange,
    required this.fmtPrice,
  });

  String _fmtDate(String iso) {
    if (iso.isEmpty) return '';
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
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
    return '${d.day.toString().padLeft(2, '0')} ${m[d.month - 1]}';
  }

  void _openSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _AddToCartSheet(
            product: item.product,
            cartItem: item,
            filteredDays: filteredDays,
            filteredSlots: filteredSlots,
            fmtPrice: fmtPrice,
            onQtyChange: onQtyChange,
            onDayChange: onDayChange,
            onSlotChange: onSlotChange,
            onRemove: onRemove,
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subtotal = item.product.nativePrice * item.quantity;
    final dateLabel = _fmtDate(item.selectedDate);
    final slotLabel = item.selectedSlotName;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _accent.withOpacity(0.25)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // ── Header row: name + edit ──────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.product.displayName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item.product.categoryName} · ${item.product.unit}',
                        style: const TextStyle(fontSize: 13, color: _inkL),
                      ),
                    ],
                  ),
                ),
                // Edit icon → opens bottom sheet
                GestureDetector(
                  onTap: () => _openSheet(context),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: _accent.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: _accent.withOpacity(0.2)),
                    ),
                    child: const Icon(
                      Icons.edit_rounded,
                      size: 15,
                      color: _accent,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Info strip: qty · date · slot ────────────────────────────
          Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                _infoChip(
                  Icons.shopping_bag_outlined,
                  'Qty',
                  '${item.quantity}',
                ),
                _vDivider(),
                _infoChip(
                  Icons.calendar_today_rounded,
                  item.selectedDay.length > 3
                      ? item.selectedDay.substring(0, 3)
                      : item.selectedDay,
                  dateLabel,
                ),
                if (slotLabel.isNotEmpty) ...[
                  _vDivider(),
                  _infoChip(Icons.access_time_rounded, 'Slot', slotLabel),
                ],
              ],
            ),
          ),

          // ── Subtotal row ─────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Row(
              children: [
                Text(
                  fmtPrice(item.product.nativePrice),
                  style: const TextStyle(fontSize: 13, color: _inkL),
                ),
                const Text(' × ', style: TextStyle(fontSize: 13, color: _inkL)),
                Text(
                  '${item.quantity}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: _inkL,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Text(
                  fmtPrice(subtotal),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _accent,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoChip(IconData icon, String label, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 11, color: _inkL),
              const SizedBox(width: 3),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  color: _inkL,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _vDivider() => Container(
    width: 1,
    height: 32,
    margin: const EdgeInsets.symmetric(horizontal: 8),
    color: _border,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// PREORDER BOTTOM SHEET
// ─────────────────────────────────────────────────────────────────────────────
class _PreorderSheet extends StatefulWidget {
  final Product product;

  /// Set when the product is already in the preorder cart (edit mode).
  final PreorderItem? initial;
  final void Function(
    int qty,
    String maxDate,
    int timeline,
    DateTime? customDate,
  )
  onConfirm;
  final VoidCallback? onRemove;

  const _PreorderSheet({
    required this.product,
    required this.onConfirm,
    this.initial,
    this.onRemove,
  });

  @override
  State<_PreorderSheet> createState() => _PreorderSheetState();
}

class _PreorderSheetState extends State<_PreorderSheet> {
  static const Color _ink = Color(0xFF111318);
  static const Color _inkL = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _surface = Color(0xFFF2F4FA);

  late int _qty;
  late int _timeline;
  DateTime? _customDate;

  bool get _isEdit => widget.initial != null;

  @override
  void initState() {
    super.initState();
    _qty = widget.initial?.quantity ?? 1;
    _timeline = widget.initial?.timeline ?? 0;
    _customDate = widget.initial?.customDate;
  }

  String _calcMaxDate() {
    final now = DateTime.now();
    switch (_timeline) {
      case 0:
        return _fmt(now.add(const Duration(days: 1)));
      case 1:
        return _fmt(now.add(const Duration(days: 7)));
      case 2:
        return _fmt(now.add(const Duration(days: 365)));
      case 3:
        return _customDate != null
            ? _fmt(_customDate!)
            : _fmt(now.add(const Duration(days: 1)));
      default:
        return _fmt(now.add(const Duration(days: 1)));
    }
  }

  String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _customDate ?? DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now().add(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder:
          (ctx, child) => Theme(
            data: ThemeData.light().copyWith(
              colorScheme: const ColorScheme.light(primary: _accent),
            ),
            child: child!,
          ),
    );
    if (picked != null) {
      setState(() {
        _customDate = picked;
        _timeline = 3;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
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
            const SizedBox(height: 16),
            Text(
              _isEdit ? 'Update Preorder' : 'Add to Preorder',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              p.displayName,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: _inkL,
              ),
            ),
            Text(
              '₹${p.minPrice.toStringAsFixed(2)} – ₹${p.maxPrice.toStringAsFixed(2)} per unit',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _warning,
              ),
            ),
            Text(
              '${_fmt(DateTime.now().add(const Duration(days: 1)))} onward',
              style: const TextStyle(fontSize: 13, color: _inkL),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Text(
                  'Quantity',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _ink,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
                  icon: const Icon(
                    Icons.remove_circle_outline_rounded,
                    color: _inkL,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Text(
                    '$_qty',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _qty < 999 ? () => setState(() => _qty++) : null,
                  icon: const Icon(
                    Icons.add_circle_outline_rounded,
                    color: _accent,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'Delivery Timeline',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
            ),
            const SizedBox(height: 8),
            ...[
              (0, 'Immediately (Tomorrow)'),
              (1, 'Within this week'),
              (2, 'Anytime'),
            ].map(
              (opt) => RadioListTile<int>(
                value: opt.$1,
                groupValue: _timeline,
                title: Text(opt.$2, style: const TextStyle(fontSize: 14)),
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeColor: _accent,
                onChanged:
                    (v) => setState(() {
                      _timeline = v!;
                      _customDate = null;
                    }),
              ),
            ),
            GestureDetector(
              onTap: _pickDate,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: _timeline == 3 ? _accent.withOpacity(0.08) : _surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _timeline == 3 ? _accent : _border),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.calendar_today_rounded,
                      size: 16,
                      color: _timeline == 3 ? _accent : _inkL,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _customDate != null
                          ? 'Custom: ${_fmt(_customDate!)}'
                          : 'Select custom date…',
                      style: TextStyle(
                        fontSize: 14,
                        color: _timeline == 3 ? _accent : _inkL,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed:
                    () => widget.onConfirm(
                      _qty,
                      _calcMaxDate(),
                      _timeline,
                      _customDate,
                    ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _warning,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  _isEdit ? 'Update Preorder' : 'Add to Preorder',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
            if (widget.onRemove != null) ...[
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: widget.onRemove,
                  child: const Text(
                    'Remove from Preorder',
                    style: TextStyle(
                      color: _danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PREORDER CART ITEM TILE
// ─────────────────────────────────────────────────────────────────────────────
class _PreorderCartItemTile extends StatelessWidget {
  final PreorderItem item;
  final String Function(double, double) fmtRange;
  final VoidCallback onEdit;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkL = Color(0xFF6B7280);
  static const Color _panel = Color(0xFFEDF0F8);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFE3E9FF);

  const _PreorderCartItemTile({
    required this.item,
    required this.fmtRange,
    required this.onEdit,
  });

  String get _deliveryLabel {
    switch (item.timeline) {
      case 0:
        return 'Tomorrow';
      case 1:
        return 'This week';
      case 2:
        return 'Anytime';
      default:
        return item.maxDate; // custom date
    }
  }

  Widget _info(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 14, color: _inkL)),
      const SizedBox(height: 4),
      Text(
        value,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: _ink,
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final p = item.product;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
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
                      p.displayName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    if (p.categoryName.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        p.categoryName,
                        style: const TextStyle(fontSize: 14, color: _inkL),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: onEdit,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: _accentSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.edit_rounded,
                    size: 20,
                    color: _accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: _info('Qty', '${item.quantity}')),
                Expanded(flex: 3, child: _info('Delivery', _deliveryLabel)),
                Expanded(flex: 3, child: _info('Type', 'Preorder')),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${fmtRange(p.minPrice, p.maxPrice)} × ${item.quantity}',
                    style: const TextStyle(fontSize: 15, color: _inkL),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                fmtRange(item.minTotal, item.maxTotal),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _accent,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
