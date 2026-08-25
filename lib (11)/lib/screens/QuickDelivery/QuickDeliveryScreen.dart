// lib/screens/QuickDelivery/QuickDeliveryScreen.dart

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_service.dart';

// ─── DATA MODELS ─────────────────────────────────────────────────────────────

class QuickDeliveryItem {
  final String id;
  final String productId;
  final String productName;
  final String categoryId;
  final String categoryName;
  final String unitId;
  final String unitName;
  final num qty;
  final num price;
  final num totalAmount;
  final String type;
  final String typeId;
  final String clusterId;
  final String clusterName;
  final String paymentReceived;
  final String paymentApproved;
  final String delivered;
  final String date;
  final String noon;
  final String status;
  final String projectionStatus;
  final String packageName;

  QuickDeliveryItem({
    required this.id,
    required this.productId,
    required this.productName,
    required this.categoryId,
    required this.categoryName,
    required this.unitId,
    required this.unitName,
    required this.qty,
    required this.price,
    required this.totalAmount,
    this.type = '',
    this.typeId = '',
    required this.clusterId,
    required this.clusterName,
    required this.paymentReceived,
    required this.paymentApproved,
    required this.delivered,
    required this.date,
    required this.noon,
    required this.status,
    required this.projectionStatus,
    this.packageName = '',
  });

  factory QuickDeliveryItem.fromJson(Map<String, dynamic> json) {
    return QuickDeliveryItem(
      id: json['id']?.toString() ?? '',
      productId: json['product_id']?.toString() ?? '',
      productName: json['product_name'] ?? '',
      categoryId: json['product_category_id']?.toString() ?? '',
      categoryName: json['product_category_name'] ?? '',
      unitId: json['unit_id']?.toString() ?? '',
      unitName: json['unit_name'] ?? '',
      qty: _parseNum(json['qty']),
      price: _parseNum(json['price']),
      totalAmount: _parseNum(json['total_amount']),
      type: json['type']?.toString() ?? '',
      typeId: json['type_id']?.toString() ?? '',
      clusterId: json['cluster_id']?.toString() ?? '',
      clusterName: json['cluster_name'] ?? '',
      paymentReceived: json['payment_received']?.toString() ?? '',
      paymentApproved: json['payment_approved']?.toString() ?? '',
      delivered: json['delivered']?.toString() ?? '',
      date: json['date']?.toString() ?? '',
      noon: json['noon']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      projectionStatus: json['projection_status']?.toString() ?? '',
      packageName: json['package_name']?.toString() ?? '',
    );
  }

  static num _parseNum(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value;
    if (value is String) return num.tryParse(value) ?? 0;
    return 0;
  }
}

class QuickDeliveryOrder {
  final String userId;
  final String userName;
  final String guoruId;
  final String mobileNumber;
  final String alterMobileNumber;
  final String latLong;
  final String imageOne;
  final String imageTwo;
  final String imageThree;
  final List<QuickDeliveryItem> records;

  QuickDeliveryOrder({
    required this.userId,
    required this.userName,
    required this.guoruId,
    this.mobileNumber = '',
    this.alterMobileNumber = '',
    this.latLong = '',
    this.imageOne = '',
    this.imageTwo = '',
    this.imageThree = '',
    required this.records,
  });

  factory QuickDeliveryOrder.fromJson(Map<String, dynamic> json) {
    final records =
        (json['records'] as List? ?? [])
            .map((e) => QuickDeliveryItem.fromJson(e))
            .toList();

    return QuickDeliveryOrder(
      userId: json['user_id']?.toString() ?? '',
      userName: json['name']?.toString() ?? json['username']?.toString() ?? '',
      guoruId: json['guoru_id']?.toString() ?? '',
      mobileNumber: json['mobile_number']?.toString() ?? '',
      alterMobileNumber: json['alter_mobile_number']?.toString() ?? '',
      latLong: json['lat_long']?.toString() ?? '',
      imageOne: json['image_one']?.toString() ?? '',
      imageTwo: json['image_two']?.toString() ?? '',
      imageThree: json['image_three']?.toString() ?? '',
      records: records,
    );
  }

  num get totalAmount {
    return records
        .where((r) => r.type != 'Combo_Product' && r.type != 'Package_Product')
        .fold(0, (sum, r) => sum + r.totalAmount);
  }

  bool get isPaymentReceived {
    return records.any(
      (r) =>
          r.paymentReceived == 'true' ||
          r.paymentReceived == '1' ||
          r.paymentReceived == 'True',
    );
  }

  bool get isDelivered {
    return records.any(
      (r) =>
          r.delivered == 'true' || r.delivered == '1' || r.delivered == 'True',
    );
  }

  bool get canBeCancelled {
    return !isPaymentReceived && !isDelivered;
  }
}

// ─── MAIN SCREEN ────────────────────────────────────────────────────────────

class QuickDeliveryScreen extends StatefulWidget {
  const QuickDeliveryScreen({super.key});

  @override
  State<QuickDeliveryScreen> createState() => _QuickDeliveryScreenState();
}

class _QuickDeliveryScreenState extends State<QuickDeliveryScreen> {
  final ApiService _api = ApiService();

  // Date & Noon
  String _selectedDate = _getTodayDate();
  String _selectedNoon = _getCurrentNoon();

  // Data
  List<QuickDeliveryOrder> _orders = [];
  bool _loading = false;
  bool _refreshing = false;
  String? _error;

  // Edit mode
  String? _editingOrderUserId;
  Set<String> _selectedItemIds = {};

  // Cancel dialog
  String _cancelReason = '';

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  @override
  void dispose() {
    super.dispose();
  }

  static String _getTodayDate() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  static String _getCurrentNoon() {
    final hour = DateTime.now().hour;
    return hour < 12 ? 'AM' : 'PM';
  }

  // ─── API Calls ────────────────────────────────────────────────────────────

  Future<void> _loadOrders({bool silent = false}) async {
    if (!mounted) return;

    setState(() {
      if (silent) {
        _refreshing = true;
      } else {
        _loading = true;
      }
      _error = null;
    });

    try {
      final response = await _api.callApi(
        requestTag: 'get_non_milk_delivery_list',
        vcon: {
          'projection_date': _selectedDate,
          'projection_noon': _selectedNoon,
        },
        requireAuth: true,
      );

      final content = response['content'];
      if (content != null && content['error'] == true) {
        throw Exception(content['message'] ?? 'Failed to load deliveries');
      }

      final deliveryList = content?['delivery_list'] as List? ?? [];
      final orders =
          deliveryList.map((e) => QuickDeliveryOrder.fromJson(e)).toList();

      if (mounted) {
        setState(() {
          _orders = orders;
          _loading = false;
          _refreshing = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  // ─── Cancel Order API ────────────────────────────────────────────────────

  Future<void> _cancelOrder(QuickDeliveryOrder order, String reason) async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _cancelReason = '';
    });

    try {
      // Get employee details from ApiService
      final authContext = await _api.getAuthContext();
      final employeeId = authContext['employee_id'] ?? '';
      final employeeName = authContext['employee_name'] ?? '';

      // ── FIX: Convert id and product_id to strings ──
      final ordersArray =
          order.records
              .map(
                (record) => {
                  'id': record.id.toString(), // ← Convert to string
                  'product_id':
                      record.productId.toString(), // ← Convert to string
                  'canceled_by_role': 'delivery boy',
                  'canceled_by_id': employeeId,
                  'canceled_by_name': employeeName,
                  'cancel_reason': reason,
                },
              )
              .toList();

      // Debug log
      print('📤 Cancel Request:');
      print('  user_id: ${order.userId}');
      print('  user_name: ${order.userName}');
      print('  guoru_id: ${order.guoruId}');
      print('  orders: ${ordersArray.length} items');
      for (var item in ordersArray) {
        print('    id: ${item['id']}, product_id: ${item['product_id']}');
      }

      await _api.callApi(
        requestTag: 'delivery_boy_cancel_orders',
        vcon: {
          'user_id': order.userId,
          'user_name': order.userName,
          'guoru_id': order.guoruId,
          'orders': ordersArray,
        },
        requireAuth: true,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Order revoked successfully'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
        _loadOrders(silent: true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to revoke: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ─── Cancel Selected Items ───────────────────────────────────────────────

  Future<void> _cancelSelectedItems(
    QuickDeliveryOrder order,
    String reason,
  ) async {
    if (!mounted) return;

    final selectedRecords =
        order.records.where((r) => _selectedItemIds.contains(r.id)).toList();
    if (selectedRecords.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No items selected')));
      return;
    }

    setState(() {
      _loading = true;
      _cancelReason = '';
    });

    try {
      // Get employee details from ApiService
      final authContext = await _api.getAuthContext();
      final employeeId = authContext['employee_id'] ?? '';
      final employeeName = authContext['employee_name'] ?? '';

      // ── FIX: Convert id and product_id to strings ──
      final ordersArray =
          selectedRecords
              .map(
                (record) => {
                  'id': record.id.toString(), // ← Convert to string
                  'product_id':
                      record.productId.toString(), // ← Convert to string
                  'canceled_by_role': 'delivery boy',
                  'canceled_by_id': employeeId,
                  'canceled_by_name': employeeName,
                  'cancel_reason': reason,
                },
              )
              .toList();

      // Debug log
      print('📤 Cancel Selected Request:');
      print('  user_id: ${order.userId}');
      print('  user_name: ${order.userName}');
      print('  guoru_id: ${order.guoruId}');
      print('  orders: ${ordersArray.length} items');
      for (var item in ordersArray) {
        print('    id: ${item['id']}, product_id: ${item['product_id']}');
      }

      await _api.callApi(
        requestTag: 'delivery_boy_cancel_orders',
        vcon: {
          'user_id': order.userId,
          'user_name': order.userName,
          'guoru_id': order.guoruId,
          'orders': ordersArray,
        },
        requireAuth: true,
      );

      if (mounted) {
        setState(() {
          _editingOrderUserId = null;
          _selectedItemIds.clear();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Selected items revoked successfully'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
        _loadOrders(silent: true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to revoke: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ─── UI Helpers ──────────────────────────────────────────────────────────

  String _formatDate(String date) {
    try {
      final parts = date.split('-');
      if (parts.length == 3) {
        return '${parts[2]}/${parts[1]}/${parts[0]}';
      }
      return date;
    } catch (_) {
      return date;
    }
  }

  String _formatQty(num qty) {
    try {
      return qty == qty.toInt()
          ? qty.toInt().toString()
          : qty.toStringAsFixed(2);
    } catch (_) {
      return qty.toString();
    }
  }

  String _formatAmount(num amount) {
    try {
      return amount.toStringAsFixed(2);
    } catch (_) {
      return amount.toString();
    }
  }

  void _showCancelDialog(QuickDeliveryOrder order) {
    _cancelReason = '';
    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.red, size: 28),
                SizedBox(width: 8),
                Text('Revoke Order'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Are you sure you want to revoke this order?',
                  style: TextStyle(color: Colors.grey[600]),
                ),
                const SizedBox(height: 4),
                Text(
                  'This action cannot be undone.',
                  style: TextStyle(color: Colors.grey[500], fontSize: 12),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Reason for revocation:',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const SizedBox(height: 8),
                TextField(
                  onChanged: (v) => _cancelReason = v,
                  decoration: InputDecoration(
                    hintText: 'Enter reason...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                  maxLines: 2,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  if (_cancelReason.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Please enter a reason')),
                    );
                    return;
                  }
                  Navigator.pop(context);
                  _cancelOrder(order, _cancelReason.trim());
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Confirm Revoke'),
              ),
            ],
          ),
    );
  }

  void _showCancelSelectedDialog(QuickDeliveryOrder order) {
    final selectedCount = _selectedItemIds.length;
    if (selectedCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select items to revoke')),
      );
      return;
    }

    _cancelReason = '';
    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.red, size: 28),
                SizedBox(width: 8),
                Text('Revoke Selected Items'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Are you sure you want to revoke $selectedCount selected item(s)?',
                  style: TextStyle(color: Colors.grey[600]),
                ),
                const SizedBox(height: 4),
                Text(
                  'This action cannot be undone.',
                  style: TextStyle(color: Colors.grey[500], fontSize: 12),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Reason for revocation:',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const SizedBox(height: 8),
                TextField(
                  onChanged: (v) => _cancelReason = v,
                  decoration: InputDecoration(
                    hintText: 'Enter reason...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                  maxLines: 2,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  if (_cancelReason.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Please enter a reason')),
                    );
                    return;
                  }
                  Navigator.pop(context);
                  _cancelSelectedItems(order, _cancelReason.trim());
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Confirm Revoke'),
              ),
            ],
          ),
    );
  }

  void _toggleEditMode(QuickDeliveryOrder order) {
    setState(() {
      if (_editingOrderUserId == order.userId) {
        _editingOrderUserId = null;
        _selectedItemIds.clear();
      } else {
        _editingOrderUserId = order.userId;
        _selectedItemIds.clear();
      }
    });
  }

  void _toggleItemSelection(String itemId) {
    setState(() {
      if (_selectedItemIds.contains(itemId)) {
        _selectedItemIds.remove(itemId);
      } else {
        _selectedItemIds.add(itemId);
      }
    });
  }

  // ─── BUILD ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      appBar: _buildAppBar(),
      body: Column(
        children: [_buildFilterBar(), Expanded(child: _buildBody())],
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF111318)),
        onPressed: () => Navigator.pop(context),
      ),
      title: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFF97316), Color(0xFFEA580C)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(
              Icons.delivery_dining_rounded,
              size: 17,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'Quick Delivery',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Color(0xFF111318),
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          icon: Icon(
            Icons.refresh_rounded,
            color: _loading ? const Color(0xFF7A849A) : const Color(0xFFF97316),
          ),
          onPressed: _loading ? null : () => _loadOrders(silent: true),
          tooltip: 'Refresh',
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: const Color(0xFFE4E8F0)),
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Row(
        children: [
          // Date Picker
          Expanded(
            flex: 2,
            child: GestureDetector(
              onTap: () => _showDatePicker(),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F6FA),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE4E8F0)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.calendar_today_rounded,
                      size: 16,
                      color: Color(0xFF7A849A),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _formatDate(_selectedDate),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // AM/PM Toggle
          Container(
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFF5F6FA),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE4E8F0)),
            ),
            child: Row(
              children: [_buildNoonToggle('AM'), _buildNoonToggle('PM')],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoonToggle(String noon) {
    final isSelected = _selectedNoon == noon;
    return GestureDetector(
      onTap: () {
        if (_selectedNoon != noon) {
          setState(() {
            _selectedNoon = noon;
          });
          _loadOrders();
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFF97316) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          noon,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: isSelected ? Colors.white : const Color(0xFF7A849A),
          ),
        ),
      ),
    );
  }

  Future<void> _showDatePicker() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(now.year + 1, now.month, now.day),
    );

    if (picked != null) {
      final dateStr =
          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      setState(() {
        _selectedDate = dateStr;
      });
      _loadOrders();
    }
  }

  Widget _buildBody() {
    if (_loading && _orders.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(
              color: Color(0xFFF97316),
              strokeWidth: 2.5,
            ),
            SizedBox(height: 14),
            Text(
              'Loading deliveries…',
              style: TextStyle(color: Color(0xFF7A849A), fontSize: 13),
            ),
          ],
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off_rounded, color: Colors.red, size: 32),
            const SizedBox(height: 16),
            Text(
              _error!,
              style: const TextStyle(color: Color(0xFF7A849A), fontSize: 13),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _loadOrders,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF97316),
                foregroundColor: Colors.white,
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
      );
    }

    if (_orders.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_rounded, color: Color(0xFFE4E8F0), size: 48),
            SizedBox(height: 12),
            Text(
              'No deliveries found',
              style: TextStyle(
                color: Color(0xFF7A849A),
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
        ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
          itemCount: _orders.length,
          itemBuilder: (context, index) {
            final order = _orders[index];
            final isEditing = _editingOrderUserId == order.userId;
            return _buildOrderCard(order, isEditing);
          },
        ),
        if (_refreshing)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: Color(0xFFF97316),
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
      ],
    );
  }

  Widget _buildOrderCard(QuickDeliveryOrder order, bool isEditing) {
    final isCancellable = order.canBeCancelled;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isEditing ? const Color(0xFFF97316) : const Color(0xFFE4E8F0),
          width: isEditing ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ──────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Row(
              children: [
                // Order ID and User info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF97316).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: const Color(0xFFF97316).withOpacity(0.3),
                              ),
                            ),
                            child: Text(
                              'ID: ${order.guoruId}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFF97316),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (order.isPaymentReceived)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.green.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: Colors.green.withOpacity(0.3),
                                ),
                              ),
                              child: const Text(
                                'Paid',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.green,
                                ),
                              ),
                            ),
                          if (order.isDelivered)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.blue.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: Colors.blue.withOpacity(0.3),
                                ),
                              ),
                              child: const Text(
                                'Delivered',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.blue,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.person_rounded,
                            size: 14,
                            color: Color(0xFF7A849A),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            order.userName,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF111318),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '(${order.userId})',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF7A849A),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Actions
                if (!isEditing && isCancellable) ...[
                  IconButton(
                    icon: const Icon(
                      Icons.edit_rounded,
                      color: Color(0xFF2563EB),
                      size: 20,
                    ),
                    onPressed: () => _toggleEditMode(order),
                    tooltip: 'Modify items',
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.red,
                      size: 20,
                    ),
                    onPressed: () => _showCancelDialog(order),
                    tooltip: 'Revoke order',
                  ),
                ],
                if (isEditing) ...[
                  TextButton(
                    onPressed: () => _toggleEditMode(order),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(40, 30),
                    ),
                    child: const Text(
                      'Exit',
                      style: TextStyle(color: Color(0xFF7A849A), fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 4),
                  ElevatedButton(
                    onPressed:
                        _selectedItemIds.isEmpty
                            ? null
                            : () => _showCancelSelectedDialog(order),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      minimumSize: const Size(40, 30),
                    ),
                    child: Text(
                      'Revoke ${_selectedItemIds.isNotEmpty ? _selectedItemIds.length : ''}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          const Divider(height: 1, color: Color(0xFFE4E8F0)),

          // ── Items ───────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(
              children:
                  order.records.map((record) {
                    final isSelected = _selectedItemIds.contains(record.id);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          if (isEditing) ...[
                            Checkbox(
                              value: isSelected,
                              onChanged: (v) => _toggleItemSelection(record.id),
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                              activeColor: const Color(0xFFF97316),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    isSelected
                                        ? const Color(
                                          0xFFF97316,
                                        ).withOpacity(0.05)
                                        : const Color(0xFFF5F6FA),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color:
                                      isSelected
                                          ? const Color(
                                            0xFFF97316,
                                          ).withOpacity(0.3)
                                          : Colors.transparent,
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      record.productName,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight:
                                            isSelected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                        color:
                                            isSelected
                                                ? const Color(0xFFF97316)
                                                : const Color(0xFF111318),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 1,
                                    child: Text(
                                      _formatQty(record.qty),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF7A849A),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 1,
                                    child: Text(
                                      '₹${_formatAmount(record.totalAmount)}',
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color:
                                            isSelected
                                                ? const Color(0xFFF97316)
                                                : const Color(0xFF111318),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
            ),
          ),

          // ── Footer: Total ──────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F6FA),
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(16),
                bottomRight: Radius.circular(16),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const Text(
                  'Total: ',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF7A849A),
                  ),
                ),
                Text(
                  '₹${_formatAmount(order.totalAmount)}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF111318),
                  ),
                ),
                if (isEditing && _selectedItemIds.isNotEmpty) ...[
                  const SizedBox(width: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF97316).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${_selectedItemIds.length} selected',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFF97316),
                      ),
                    ),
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
