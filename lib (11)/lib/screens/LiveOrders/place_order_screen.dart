// lib/screens/operations/place_order_screen.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────

class Customer {
  final String userId;
  final String name;
  final String mobileNumber;
  const Customer({required this.userId, required this.name, this.mobileNumber = ''});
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

  factory Product.fromJson(Map<String, dynamic> j) {
    final rawSlots = j['slots'] as List? ?? [];
    final source = j['source']?.toString() ?? 'spu';
    // Offer-sourced products (source == 'offers') come back with
    // offer_price/mrp_price instead of nativer_price/market_price — without
    // this fallback those fields are missing and the price shows as ₹0.
    final isOfferSource = source == 'offers';
    return Product(
      productId: j['product_id']?.toString() ?? '',
      displayName: j['display_name']?.toString() ?? j['product_name']?.toString() ?? '',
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
      nativePrice: double.tryParse(
        (isOfferSource ? j['offer_price'] : j['nativer_price'])?.toString() ?? '0',
      ) ??
          0,
      marketPrice: double.tryParse(
        (isOfferSource ? j['mrp_price'] : j['market_price'])?.toString() ?? '0',
      ) ??
          0,
      minPrice: double.tryParse(j['min_price']?.toString() ?? '0') ?? 0,
      maxPrice: double.tryParse(j['max_price']?.toString() ?? '0') ?? 0,
      stockStatus: j['stock_status']?.toString() ?? '',
      currentStock: j['current_stock']?.toString() ?? '0',
      availableDays: j['available_days']?.toString() ?? '',
      endDate: j['end_date']?.toString() ?? '',
      slots: rawSlots
          .whereType<Map>()
          .map((s) => ProductSlot.fromJson(Map<String, dynamic>.from(s)))
          .toList(),
    );
  }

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

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class PlaceOrderScreen extends StatefulWidget {
  const PlaceOrderScreen({super.key});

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
  final TextEditingController _customerSearchCtrl = TextEditingController();

  // ── Products ───────────────────────────────────────────────────────────────
  List<Product> _products = [];
  bool _loadingProducts = false;
  String _searchTerm = '';
  String _sourceFilter = '';
  String _orderTypeFilter = '';
  int _page = 1;
  int _perPage = 20;
  int _totalPages = 1;
  int _totalRecords = 0;

  // ── Cart ────────────────────────────────────────────────────────────────────
  final Map<String, CartItem> _cart = {};

  // ── UI ──────────────────────────────────────────────────────────────────────
  bool _placingOrder = false;
  bool _showCart = false;
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _loadCustomers();
    _loadProducts();
    _customerSearchCtrl.addListener(_filterCustomers);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _customerSearchCtrl.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _filterCustomers() {
    final query = _customerSearchCtrl.text.toLowerCase().trim();
    setState(() {
      if (query.isEmpty) {
        _filteredCustomers = List.from(_customers);
      } else {
        _filteredCustomers = _customers.where((c) {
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

  String _fmtPrice(double v) => '₹${v.toStringAsFixed(2)}';

  String _today() {
    final d = DateTime.now();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  bool get _isAfterCutoff => DateTime.now().hour >= 18;

  String? _nextDateForDay(String dayName, String endDate) {
    const days = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
    final target = days.indexOf(dayName);
    if (target == -1) return null;
    final now = DateTime.now();
    int diff = target - now.weekday % 7;
    if (diff < 0) diff += 7;
    final next = DateTime(now.year, now.month, now.day).add(Duration(days: diff));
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
      final end = DateTime(now.year, now.month, now.day,
          int.tryParse(parts[0]) ?? 23, int.tryParse(parts[1]) ?? 59);
      return end.isAfter(now);
    }).toList();
  }

  Color _stockColor(String status) {
    switch (status) {
      case 'Good Stock': return _success;
      case 'Moving Fast': return _accent;
      case 'Hurry Up': return _warning;
      case 'Out of Stock': return _danger;
      default: return _inkLight;
    }
  }

  Color _stockBg(String status) {
    switch (status) {
      case 'Good Stock': return const Color(0xFFDCFCE7);
      case 'Moving Fast': return const Color(0xFFDBEAFE);
      case 'Hurry Up': return const Color(0xFFFEF3C7);
      case 'Out of Stock': return const Color(0xFFFEE2E2);
      default: return _surface;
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
      final customers = users.whereType<Map>().map((u) => Customer(
        userId: u['user_id']?.toString() ?? '',
        name: u['first_name']?.toString() ?? '',
        mobileNumber: u['mobile_number']?.toString() ?? '',
      )).toList();
      setState(() {
        _customers = customers;
        _filteredCustomers = List.from(customers);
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
          'source': _sourceFilter,
          'order_type': _orderTypeFilter,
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
        _products = list.whereType<Map>()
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
      for (final group in groups.values) {
        final orderItems = group.map((item) {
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

        final res = await _api.callApi(
          requestTag: 'place_order',
          vcon: {
            'order_type': 'spu',
            'user_id': _selectedCustomer!.userId,
            'user_name': _selectedCustomer!.name,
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
        if (orderId.isNotEmpty) orderIds.add(orderId);
      }

      if (!mounted) return;
      _showOrderSuccess(orderIds);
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

  Future<void> _addPreorder(Product product, int qty, String maxDeliveryDate) async {
    if (_selectedCustomer == null) {
      _showSnack('Please select a customer', isError: true);
      return;
    }
    setState(() => _placingOrder = true);
    try {
      final authCtx = await _api.getAuthContext();
      final profile = await _api.getEmployeeProfile();
      final staffId = authCtx['employee_id'] ?? '';
      final staffName = profile['name'] ?? '';

      final res = await _api.callApi(
        requestTag: 'create_preorder',
        vcon: {
          'user_id': _selectedCustomer!.userId,
          'user_name': _selectedCustomer!.name,
          'product_category_id': product.categoryId,
          'product_category_name': product.categoryName,
          'product_id': product.productId,
          'product_name': product.productName,
          'unit_id': product.unitId,
          'unit_name': product.unit,
          'qs_product_id': product.qsProductId,
          'qs_product_name': product.qsProductName,
          'requested_qty': qty,
          'qs_qty': product.qsQty,
          'max_delivery_date': maxDeliveryDate,
          'added_staff_id': staffId,
          'added_staff_name': staffName,
          'type': product.type,
          'type_id': product.typeId,
          'spu_id': product.spuId,
          'quantity': qty,
          'staff_id': staffId,
          'staff_name': staffName,
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) throw Exception(content['message']);
      if (!mounted) return;
      _showPreorderSuccess('${content['preorder_id'] ?? ''}');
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

  void _addToCart(Product p) {
    if (_cart.containsKey(p.cartKey)) return;
    final days = _filteredDays(p);
    if (days.isEmpty || p.slots.isEmpty) {
      _showSnack('No available delivery days/slots for this product', isError: true);
      return;
    }
    final firstDay = days.first;
    final slots = _filteredSlots(p, firstDay.date);
    if (slots.isEmpty) {
      _showSnack('No slots available for this product today', isError: true);
      return;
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

  double get _cartTotal => _cart.values
      .fold(0, (sum, i) => sum + i.product.nativePrice * i.quantity);

  // ─────────────────────────────────────────────────────────────────────────
  // DIALOGS
  // ─────────────────────────────────────────────────────────────────────────

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: _white,
      elevation: 6,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: isError ? _danger.withOpacity(0.25) : _success.withOpacity(0.25)),
      ),
      content: Row(children: [
        Container(
          width: 28, height: 28,
          decoration: BoxDecoration(
            color: isError ? _danger.withOpacity(0.1) : _success.withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_rounded,
            size: 16,
            color: isError ? _danger : _success,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            msg,
            style: TextStyle(color: isError ? _danger : _ink, fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
      ]),
    ));
  }

  void _showOrderSuccess(List<String> ids) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _OrderSuccessDialog(orderIds: ids),
    );
  }

  void _showPreorderSuccess(String preorderId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _OrderSuccessDialog(
        orderIds: preorderId.isNotEmpty ? [preorderId] : const [],
        title: 'Preorder Booked! 🎉',
        subtitle: 'Your preorder is confirmed and\nbeing processed.',
        idsLabel: 'Preorder ID',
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
          final content = (decoded['content'] is Map) ? decoded['content'] as Map : decoded;
          final metadata = (content['metadata'] is Map) ? content['metadata'] as Map : null;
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
      builder: (_) => AlertDialog(
        backgroundColor: _white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(children: [
          Container(
            width: 36, height: 36,
            decoration: BoxDecoration(
              color: _danger.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.error_outline_rounded, color: _danger, size: 20),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text('Unable to Place Order',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _ink)),
          ),
        ]),
        content: Text(message,
            style: const TextStyle(fontSize: 14, color: _inkLight, height: 1.4)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK',
                style: TextStyle(color: _accent, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  void _openPreorderDialog(Product p) {
    if (_selectedCustomer == null) {
      _showSnack('Please select a customer first', isError: true);
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PreorderSheet(
        product: p,
        onConfirm: (qty, maxDate) {
          Navigator.pop(context);
          _addPreorder(p, qty, maxDate);
        },
      ),
    );
  }

  // ── Customer selection modal ────────────────────────────────────────────
  void _showCustomerSelector() {
    HapticFeedback.lightImpact();
    // Reset search when opening
    _customerSearchCtrl.clear();
    _filterCustomers();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModal) {
            return Container(
              height: MediaQuery.of(ctx).size.height * 0.75,
              decoration: const BoxDecoration(
                color: _white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  // Handle
                  Container(
                    margin: const EdgeInsets.only(top: 12),
                    width: 40, height: 4,
                    decoration: BoxDecoration(color: _border, borderRadius: BorderRadius.circular(2)),
                  ),
                  const SizedBox(height: 12),
                  // Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: _accentSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.people_rounded, color: _accent, size: 18),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text('Select Customer',
                              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _ink)),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: _inkLight),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  // Search bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: TextField(
                      controller: _customerSearchCtrl,
                      autofocus: true,
                      style: const TextStyle(fontSize: 14, color: _ink),
                      decoration: InputDecoration(
                        hintText: 'Search by name, ID or mobile...',
                        hintStyle: const TextStyle(color: _inkLight, fontSize: 14),
                        prefixIcon: const Icon(Icons.search_rounded, size: 18, color: _inkLight),
                        suffixIcon: _customerSearchCtrl.text.isNotEmpty
                            ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 16, color: _inkLight),
                          onPressed: () {
                            _customerSearchCtrl.clear();
                            setModal(() {});
                          },
                        )
                            : null,
                        filled: true,
                        fillColor: _surface,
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
                        contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      onChanged: (_) => setModal(() {}),
                    ),
                  ),
                  // Customer list
                  Expanded(
                    child: _loadingCustomers
                        ? const Center(child: CircularProgressIndicator(color: _accent))
                        : _filteredCustomers.isEmpty
                        ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.person_off_rounded, size: 48, color: Color(0xFFE4E8F0)),
                          SizedBox(height: 10),
                          Text('No customers found', style: TextStyle(color: Color(0xFF6B7280))),
                        ],
                      ),
                    )
                        : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: _filteredCustomers.length,
                      itemBuilder: (_, i) {
                        final c = _filteredCustomers[i];
                        final isSelected = _selectedCustomer?.userId == c.userId;
                        return GestureDetector(
                          onTap: () {
                            setState(() => _selectedCustomer = c);
                            Navigator.pop(ctx);
                            _customerSearchCtrl.clear();
                          },
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(14),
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
                                  width: 42, height: 42,
                                  decoration: BoxDecoration(
                                    color: isSelected ? _accent.withOpacity(0.15) : _surface,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(Icons.person_rounded,
                                      color: isSelected ? _accent : _inkLight),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        c.name,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: isSelected ? _accent : _ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'ID: ${c.userId}',
                                        style: const TextStyle(fontSize: 13, color: _inkLight),
                                      ),
                                    ],
                                  ),
                                ),
                                if (c.mobileNumber.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: _surface,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.call_rounded, size: 12, color: _inkLight),
                                        const SizedBox(width: 4),
                                        Text(
                                          c.mobileNumber,
                                          style: const TextStyle(fontSize: 13, color: _inkLight),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (isSelected)
                                  Container(
                                    width: 24, height: 24,
                                    decoration: const BoxDecoration(color: _accent, shape: BoxShape.circle),
                                    child: const Icon(Icons.check_rounded, size: 14, color: _white),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: _buildAppBar(),
      body: Column(children: [
        _buildTopBar(),
        Expanded(child: _showCart ? _buildCartView() : _buildProductView()),
      ]),
      floatingActionButton: _cart.isNotEmpty && !_showCart
          ? SafeArea(
        child: FloatingActionButton.extended(
          backgroundColor: _accent,
          onPressed: () => setState(() => _showCart = true),
          icon: const Icon(Icons.shopping_cart_rounded, color: _white),
          label: Text(
            'Cart (${_cart.length})  ${_fmtPrice(_cartTotal)}',
            style: const TextStyle(color: _white, fontWeight: FontWeight.w700),
          ),
          elevation: 0,
        ),
      )
          : null,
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
          if (_showCart) {
            setState(() => _showCart = false);
          } else {
            Navigator.pop(context);
          }
        },
        padding: EdgeInsets.zero,
      ),
      title: Row(children: [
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
          child: const Icon(Icons.add_shopping_cart_rounded, size: 18, color: _white),
        ),
        const SizedBox(width: 10),
        Text(
          _showCart ? 'Cart' : 'Place Order',
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: _ink, letterSpacing: -0.3),
        ),
      ]),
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
      decoration: const BoxDecoration(
        color: _white,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Customer selector row
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: _showCustomerSelector,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.person_rounded, size: 18, color: _inkLight),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _selectedCustomer != null
                              ? '${_selectedCustomer!.name} (${_selectedCustomer!.userId})'
                              : 'Select customer',
                          style: TextStyle(
                            fontSize: 14,
                            color: _selectedCustomer != null ? _ink : _inkLight,
                            fontWeight: _selectedCustomer != null ? FontWeight.w600 : FontWeight.w400,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down_rounded, size: 20, color: _inkLight),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),

        // Filter chips and search — only shown on product view
        if (!_showCart) ...[
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _filterChip('All', _sourceFilter == '' && _orderTypeFilter == '', () {
                  setState(() { _sourceFilter = ''; _orderTypeFilter = ''; });
                  _loadProducts();
                }, icon: Icons.apps_rounded),
                const SizedBox(width: 6),
                _filterChip('SPU', _sourceFilter == 'spu', () {
                  setState(() => _sourceFilter = 'spu');
                  _loadProducts();
                }, icon: Icons.storefront_rounded),
                const SizedBox(width: 6),
                _filterChip('Offers', _sourceFilter == 'offers', () {
                  setState(() => _sourceFilter = 'offers');
                  _loadProducts();
                }, icon: Icons.local_offer_rounded),
                const SizedBox(width: 12),
                Container(width: 1, height: 20, color: _border),
                const SizedBox(width: 12),
                _filterChip('Regular', _orderTypeFilter == 'Regular Order', () {
                  setState(() => _orderTypeFilter = 'Regular Order');
                  _loadProducts();
                }, icon: Icons.grid_view_rounded),
                const SizedBox(width: 6),
                _filterChip('Preorder', _orderTypeFilter == 'Preorder', () {
                  setState(() => _orderTypeFilter = 'Preorder');
                  _loadProducts();
                }, icon: Icons.bookmark_rounded),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchCtrl,
            style: const TextStyle(fontSize: 15, color: _ink),
            decoration: InputDecoration(
              hintText: 'Search product…',
              hintStyle: const TextStyle(color: _inkLight, fontSize: 14),
              prefixIcon: const Icon(Icons.search_rounded, color: _inkLight, size: 20),
              suffixIcon: _searchTerm.isNotEmpty
                  ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18, color: _inkLight),
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() => _searchTerm = '');
                    _loadProducts();
                  })
                  : null,
              filled: true,
              fillColor: _surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _border)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _border)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _accent)),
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
      ]),
    );
  }

  Widget _filterChip(String label, bool active, VoidCallback onTap, {IconData? icon}) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? _accent : _surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? _accent : _border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: active ? _white : _inkLight),
              const SizedBox(width: 5),
            ],
            Text(label, style: TextStyle(
              fontSize: 13, fontWeight: FontWeight.w700,
              color: active ? _white : _inkLight,
            )),
          ],
        ),
      ),
    );
  }

  Widget _buildProductView() {
    if (_loadingProducts) {
      return const Center(child: CircularProgressIndicator(color: _accent));
    }
    if (_products.isEmpty) {
      return const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.inventory_2_rounded, size: 48, color: Color(0xFFE4E8F0)),
        SizedBox(height: 10),
        Text('No products found', style: TextStyle(color: Color(0xFF6B7280))),
      ]));
    }
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
        child: Row(children: [
          Text('$_totalRecords products', style: const TextStyle(fontSize: 13, color: _inkLight, fontWeight: FontWeight.w600)),
          const Spacer(),
          // Inline Add-style pagination: Add < 1/2 >
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: _page <= 1 ? null : () {
                  setState(() => _page--);
                  _loadProducts(resetPage: false);
                },
                child: Container(
                  width: 28, height: 28,
                  decoration: BoxDecoration(
                    color: _page <= 1 ? _surface : _accent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.chevron_left_rounded, size: 18,
                      color: _page <= 1 ? _border : _white),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  '$_page / $_totalPages',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _ink),
                ),
              ),
              GestureDetector(
                onTap: _page >= _totalPages ? null : () {
                  setState(() => _page++);
                  _loadProducts(resetPage: false);
                },
                child: Container(
                  width: 28, height: 28,
                  decoration: BoxDecoration(
                    color: _page >= _totalPages ? _surface : _accent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.chevron_right_rounded, size: 18,
                      color: _page >= _totalPages ? _border : _white),
                ),
              ),
            ],
          ),
        ]),
      ),
      Expanded(
        child: ListView.builder(
          padding: EdgeInsets.fromLTRB(16, 8, 16, MediaQuery.of(context).padding.bottom + 100),
          itemCount: _products.length,
          itemBuilder: (_, i) => _ProductTile(
            product: _products[i],
            inCart: _cart.containsKey(_products[i].cartKey),
            cartItem: _cart[_products[i].cartKey],
            onAdd: () => _addToCart(_products[i]),
            onRemove: () => _removeFromCart(_products[i].cartKey),
            onQtyChange: (q) => _updateQty(_products[i].cartKey, q),
            onBook: () => _openPreorderDialog(_products[i]),
            stockColor: _stockColor(_products[i].stockStatus),
            stockBg: _stockBg(_products[i].stockStatus),
            fmtPrice: _fmtPrice,
            filteredDays: _filteredDays(_products[i]),
            filteredSlots: _products[i].slots,
            onDayChange: (day, date) => _updateDay(_products[i].cartKey, day, date),
            onSlotChange: (slot) => _updateSlot(_products[i].cartKey, slot),
          ),
        ),
      ),
    ]);
  }

  Widget _buildCartView() {
    if (_cart.isEmpty) {
      return const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.shopping_cart_outlined, size: 56, color: Color(0xFFE4E8F0)),
        SizedBox(height: 12),
        Text('Your cart is empty', style: TextStyle(color: Color(0xFF6B7280))),
        SizedBox(height: 6),
        Text('Go back and add products', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
      ]));
    }

    return Column(children: [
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
                child: Row(children: [
                  const Icon(Icons.person_rounded, size: 16, color: _accent),
                  const SizedBox(width: 8),
                  Text('${_selectedCustomer!.name} (${_selectedCustomer!.userId})',
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: _accent)),
                ]),
              ),
            ..._cart.entries.map((e) => _CartItemTile(
              item: e.value,
              cartKey: e.key,
              filteredDays: _filteredDays(e.value.product),
              filteredSlots: _filteredSlots(e.value.product, e.value.selectedDate),
              onRemove: () => _removeFromCart(e.key),
              onQtyChange: (q) => _updateQty(e.key, q),
              onDayChange: (day, date) => _updateDay(e.key, day, date),
              onSlotChange: (slot) => _updateSlot(e.key, slot),
              fmtPrice: _fmtPrice,
            )),
          ],
        ),
      ),
      Container(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).padding.bottom),
        decoration: const BoxDecoration(
          color: _white,
          border: Border(top: BorderSide(color: _border)),
        ),
        child: Row(children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Total', style: TextStyle(fontSize: 13, color: _inkLight)),
            Text(_fmtPrice(_cartTotal),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: _accent)),
          ]),
          const SizedBox(width: 16),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: (_placingOrder || _selectedCustomer == null) ? null : _placeOrder,
              icon: _placingOrder
                  ? const SizedBox(width: 16, height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: _white))
                  : const Icon(Icons.check_circle_rounded, size: 18, color: _white),
              label: Text(_placingOrder ? 'Placing…' : 'Place Order',
                  style: const TextStyle(color: _white, fontWeight: FontWeight.w700, fontSize: 16)),
              style: ElevatedButton.styleFrom(
                backgroundColor: _success,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
            ),
          ),
        ]),
      ),
    ]);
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
  const _OrderSuccessDialog({
    required this.orderIds,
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
    _scaleCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _scale = CurvedAnimation(parent: _scaleCtrl, curve: Curves.elasticOut);
    _fade  = CurvedAnimation(parent: _scaleCtrl, curve: Curves.easeIn);

    // Confetti burst controller — drives particle positions
    _confettiCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));

    // Seed particles
    for (int i = 0; i < 60; i++) {
      _particles.add(_ConfettiParticle(
        color: _confettiColors[i % _confettiColors.length],
        x: _random.nextDouble(),          // start X (0-1 across width)
        baseY: 0.35 + _random.nextDouble() * 0.3, // burst origin cluster
        speedX: (_random.nextDouble() - 0.5) * 0.6,
        speedY: -(_random.nextDouble() * 0.6 + 0.3),
        size: 4 + _random.nextDouble() * 6,
        shape: i % 3, // 0=square, 1=circle, 2=line
        rotationSpeed: (_random.nextDouble() - 0.5) * 8,
      ));
    }

    _scaleCtrl.forward();
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted) _confettiCtrl.forward();
    });

    _confettiCtrl.addListener(() { if (mounted) setState(() {}); });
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
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            child: FadeTransition(
              opacity: _fade,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                // Animated check icon
                ScaleTransition(
                  scale: _scale,
                  child: Container(
                    width: 72, height: 72,
                    decoration: BoxDecoration(
                      color: _success.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.check_circle_rounded, color: _success, size: 46),
                  ),
                ),
                const SizedBox(height: 18),
                Text(widget.title,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _ink)),
                const SizedBox(height: 6),
                Text(widget.subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 14, color: _inkLight, height: 1.5)),
                if (widget.orderIds.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(widget.idsLabel, style: const TextStyle(fontSize: 13, color: _inkLight, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  ...widget.orderIds.map((id) => Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F4FA),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(id,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700,
                            color: _ink, fontFamily: 'monospace')),
                  )),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(widget.emptyIdsText,
                        style: const TextStyle(fontSize: 14, color: _inkLight)),
                  ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      elevation: 0,
                    ),
                    child: const Text('Great, thanks!',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                  ),
                ),
              ]),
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
  final double x;        // horizontal start ratio (0–1)
  final double baseY;    // vertical burst origin ratio
  final double speedX;
  final double speedY;
  final double size;
  final int shape;       // 0=square, 1=circle, 2=strip
  final double rotationSpeed;
  const _ConfettiParticle({
    required this.color, required this.x, required this.baseY,
    required this.speedX, required this.speedY, required this.size,
    required this.shape, required this.rotationSpeed,
  });
}

// ── Confetti painter ────────────────────────────────────────────────────────
class _ConfettiPainter extends CustomPainter {
  final List<_ConfettiParticle> particles;
  final double progress;   // 0 → 1
  final Size screenSize;

  const _ConfettiPainter({required this.particles, required this.progress, required this.screenSize});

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
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size), paint);
          break;
        case 1: // circle
          canvas.drawCircle(Offset.zero, p.size / 2, paint);
          break;
        case 2: // strip
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.size * 0.4, height: p.size * 1.8), paint);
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
  final CartItem? cartItem;
  final VoidCallback onAdd;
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

  static const Color _white   = Color(0xFFFFFFFF);
  static const Color _ink     = Color(0xFF111318);
  static const Color _inkL    = Color(0xFF6B7280);
  static const Color _border  = Color(0xFFE4E8F0);
  static const Color _accent  = Color(0xFF3B6FFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger  = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);

  const _ProductTile({
    required this.product,
    required this.inCart,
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
      builder: (_) => _AddToCartSheet(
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
    final isOffer    = product.isOffer;
    final sourceBg   = isOffer ? const Color(0xFFFCE7F3) : const Color(0xFFEDE9FE);
    final sourceColor= isOffer ? const Color(0xFF9D174D) : const Color(0xFF6D28D9);
    final price      = isPreorder
        ? '${fmtPrice(product.minPrice)} – ${fmtPrice(product.maxPrice)}'
        : fmtPrice(product.nativePrice);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: inCart ? _accent.withOpacity(0.5) : _border,
          width: inCart ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 6, offset: const Offset(0, 2)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Row(
          children: [
            // Type avatar — icon style matching add items sheet
            Container(
              width: 40, height: 40,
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
            // Info — matches add items card layout exactly
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.displayName,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (product.categoryName.isNotEmpty) product.categoryName,
                      if (product.unit.isNotEmpty) product.unit,
                      'Stock: ${product.currentStock} ${product.qsUnit}',
                    ].join(' · '),
                    style: const TextStyle(fontSize: 13, color: _inkL),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            // Price + action button (right side, matches add items)
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  price,
                  style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700,
                    color: isPreorder ? _warning : _accent,
                  ),
                ),
                if (product.stockStatus.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: stockBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(product.stockStatus,
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: stockColor)),
                  ),
                ],
              ],
            ),
            const SizedBox(width: 8),
            // Action button
            if (isPreorder)
              GestureDetector(
                onTap: onBook,
                child: Container(
                  width: 34, height: 34,
                  decoration: BoxDecoration(color: _warning, borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.bookmark_add_rounded, size: 16, color: _white),
                ),
              )
            else
              GestureDetector(
                onTap: () {
                  if (inCart) {
                    _openSheet(context);
                  } else {
                    onAdd();
                    _openSheet(context);
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 34, height: 34,
                  decoration: BoxDecoration(
                    color: inCart ? _accent : _accent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    inCart ? Icons.edit_rounded : Icons.add_rounded,
                    size: 17, color: _white,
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
  static const Color _white   = Color(0xFFFFFFFF);
  static const Color _ink     = Color(0xFF111318);
  static const Color _inkL    = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border  = Color(0xFFE4E8F0);
  static const Color _accent  = Color(0xFF3B6FFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger  = Color(0xFFEF4444);

  late int _qty;
  late String _selectedDay;
  late String _selectedDate;
  late String _selectedSlotId;
  late String _selectedSlotName;

  String _fmtDate(String iso) {
    if (iso.isEmpty) return '';
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${d.day.toString().padLeft(2,'0')} ${months[d.month - 1]}';
  }

  @override
  void initState() {
    super.initState();
    final ci = widget.cartItem;
    _qty             = ci?.quantity ?? 1;
    _selectedDay     = ci?.selectedDay     ?? (widget.filteredDays.isNotEmpty ? widget.filteredDays.first.day  : '');
    _selectedDate    = ci?.selectedDate    ?? (widget.filteredDays.isNotEmpty ? widget.filteredDays.first.date : '');
    _selectedSlotId  = ci?.selectedSlotId  ?? (widget.filteredSlots.isNotEmpty ? widget.filteredSlots.first.slotId   : '');
    _selectedSlotName= ci?.selectedSlotName?? (widget.filteredSlots.isNotEmpty ? widget.filteredSlots.first.slotName : '');
  }

  void _pickDay(String day, String date) {
    setState(() {
      _selectedDay  = day;
      _selectedDate = date;
    });
    widget.onDayChange(day, date);
  }

  void _pickSlot(ProductSlot s) {
    setState(() {
      _selectedSlotId   = s.slotId;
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
    final p        = widget.product;
    final subtotal = p.nativePrice * _qty;

    return Container(
      decoration: const BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).padding.bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [

          // Handle bar
          Center(
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(color: _border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 18),

          // Product header
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.displayName,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _ink)),
                const SizedBox(height: 4),
                Text('${p.categoryName} · ${p.unit}',
                    style: const TextStyle(fontSize: 13, color: _inkL)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(
                widget.fmtPrice(p.nativePrice),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _accent),
              ),
              const Text('per unit', style: TextStyle(fontSize: 12, color: _inkL)),
            ]),
          ]),

          const SizedBox(height: 20),
          _divider(),
          const SizedBox(height: 18),

          // ── Quantity ──────────────────────────────────────────────────
          Row(children: [
            const Text('Quantity', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _ink)),
            const Spacer(),
            _qtyBtn(
              icon: _qty <= 1 ? Icons.delete_outline_rounded : Icons.remove_rounded,
              color: _danger,
              onTap: () => _setQty(_qty - 1),
            ),
            Container(
              width: 52,
              alignment: Alignment.center,
              child: Text('$_qty',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _ink)),
            ),
            _qtyBtn(icon: Icons.add_rounded, color: _success,
                onTap: () => _setQty(_qty + 1)),
          ]),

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
                              fontSize: 13, fontWeight: FontWeight.w700,
                              color: isSel ? _white : _inkL,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _fmtDate(d.date),
                            style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600,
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
              children: widget.filteredSlots.map((s) {
                final isSel = s.slotId == _selectedSlotId;
                return GestureDetector(
                  onTap: () => _pickSlot(s),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                    decoration: BoxDecoration(
                      color: isSel ? _accent : _surface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: isSel ? _accent : _border),
                    ),
                    child: Text(
                      s.slotName,
                      style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600,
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
          Row(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Subtotal', style: TextStyle(fontSize: 13, color: _inkL)),
              Text(
                widget.fmtPrice(subtotal),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: _accent),
              ),
            ]),
            const Spacer(),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: _accent,
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: const Text('Add',
                  style: TextStyle(color: _white, fontWeight: FontWeight.w700, fontSize: 15)),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _qtyBtn({required IconData icon, required Color color, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34, height: 34,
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
    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _inkL, letterSpacing: 0.3),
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

  static const Color _white   = Color(0xFFFFFFFF);
  static const Color _ink     = Color(0xFF111318);
  static const Color _inkL    = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border  = Color(0xFFE4E8F0);
  static const Color _accent  = Color(0xFF3B6FFF);
  static const Color _danger  = Color(0xFFEF4444);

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
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${d.day.toString().padLeft(2,'0')} ${m[d.month - 1]}';
  }

  void _openSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddToCartSheet(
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
    final subtotal   = item.product.nativePrice * item.quantity;
    final dateLabel  = _fmtDate(item.selectedDate);
    final slotLabel  = item.selectedSlotName;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _accent.withOpacity(0.25)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 6, offset: const Offset(0, 2))],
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
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _ink),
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
                    width: 32, height: 32,
                    decoration: BoxDecoration(
                      color: _accent.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: _accent.withOpacity(0.2)),
                    ),
                    child: const Icon(Icons.edit_rounded, size: 15, color: _accent),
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
                _infoChip(Icons.shopping_bag_outlined, 'Qty', '${item.quantity}'),
                _vDivider(),
                _infoChip(Icons.calendar_today_rounded, item.selectedDay.length > 3 ? item.selectedDay.substring(0,3) : item.selectedDay, dateLabel),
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
                  style: const TextStyle(fontSize: 13, color: _inkL, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                Text(
                  fmtPrice(subtotal),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _accent),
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
          Row(children: [
            Icon(icon, size: 11, color: _inkL),
            const SizedBox(width: 3),
            Text(label, style: const TextStyle(fontSize: 12, color: _inkL, fontWeight: FontWeight.w500)),
          ]),
          const SizedBox(height: 3),
          Text(value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _ink),
              maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _vDivider() => Container(
    width: 1, height: 32, margin: const EdgeInsets.symmetric(horizontal: 8),
    color: _border,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// PREORDER BOTTOM SHEET
// ─────────────────────────────────────────────────────────────────────────────
class _PreorderSheet extends StatefulWidget {
  final Product product;
  final void Function(int qty, String maxDate) onConfirm;

  const _PreorderSheet({required this.product, required this.onConfirm});

  @override
  State<_PreorderSheet> createState() => _PreorderSheetState();
}

class _PreorderSheetState extends State<_PreorderSheet> {
  static const Color _ink = Color(0xFF111318);
  static const Color _inkL = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _surface = Color(0xFFF2F4FA);

  int _qty = 1;
  int _timeline = 0;
  DateTime? _customDate;

  String _calcMaxDate() {
    final now = DateTime.now();
    switch (_timeline) {
      case 0: return _fmt(now.add(const Duration(days: 1)));
      case 1: return _fmt(now.add(const Duration(days: 7)));
      case 2: return _fmt(now.add(const Duration(days: 365)));
      case 3: return _customDate != null ? _fmt(_customDate!) : _fmt(now.add(const Duration(days: 1)));
      default: return _fmt(now.add(const Duration(days: 1)));
    }
  }

  String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now().add(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (ctx, child) => Theme(
        data: ThemeData.light().copyWith(colorScheme: const ColorScheme.light(primary: _accent)),
        child: child!,
      ),
    );
    if (picked != null) setState(() { _customDate = picked; _timeline = 3; });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(
            color: _border, borderRadius: BorderRadius.circular(2)))),
        const SizedBox(height: 16),
        const Text('Book Preorder', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _ink)),
        const SizedBox(height: 4),
        Text(p.displayName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _inkL)),
        Text('${_fmt(DateTime.now().add(const Duration(days: 1)))} onward',
            style: const TextStyle(fontSize: 13, color: _inkL)),
        const SizedBox(height: 16),
        Row(children: [
          const Text('Quantity', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
          const Spacer(),
          IconButton(
            onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
            icon: const Icon(Icons.remove_circle_outline_rounded, color: _inkL),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text('$_qty', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _ink)),
          ),
          IconButton(
            onPressed: _qty < 999 ? () => setState(() => _qty++) : null,
            icon: const Icon(Icons.add_circle_outline_rounded, color: _accent),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ]),
        const SizedBox(height: 14),
        const Text('Delivery Timeline', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
        const SizedBox(height: 8),
        ...[
          (0, 'Immediately (Tomorrow)'),
          (1, 'Within this week'),
          (2, 'Anytime'),
        ].map((opt) => RadioListTile<int>(
          value: opt.$1, groupValue: _timeline,
          title: Text(opt.$2, style: const TextStyle(fontSize: 14)),
          contentPadding: EdgeInsets.zero,
          dense: true,
          activeColor: _accent,
          onChanged: (v) => setState(() { _timeline = v!; _customDate = null; }),
        )),
        GestureDetector(
          onTap: _pickDate,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _timeline == 3 ? _accent.withOpacity(0.08) : _surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _timeline == 3 ? _accent : _border),
            ),
            child: Row(children: [
              Icon(Icons.calendar_today_rounded, size: 16, color: _timeline == 3 ? _accent : _inkL),
              const SizedBox(width: 8),
              Text(
                _customDate != null ? 'Custom: ${_fmt(_customDate!)}' : 'Select custom date…',
                style: TextStyle(fontSize: 14, color: _timeline == 3 ? _accent : _inkL, fontWeight: FontWeight.w500),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => widget.onConfirm(_qty, _calcMaxDate()),
            style: ElevatedButton.styleFrom(
              backgroundColor: _warning,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              elevation: 0,
            ),
            child: const Text('Confirm Preorder',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
          ),
        ),
      ]),
    );
  }
}