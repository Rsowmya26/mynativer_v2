import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';

// ─── Design Tokens (kept identical to UserListScreen.dart) ─────────────────
const Color _kBg = Color(0xFFF5F6FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kCard = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF2563EB);
const Color _kSuccess = Color(0xFF10B981);
const Color _kDanger = Color(0xFFEF4444);
const Color _kWarning = Color(0xFFF59E0B);
const Color _kGrayLight = Color(0xFFE5E7EB);
const double _kRadius = 12.0;

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

class _ProductCategory {
  final String id;
  final String name;
  _ProductCategory({required this.id, required this.name});
  factory _ProductCategory.fromJson(Map<String, dynamic> j) => _ProductCategory(
    id: j['category_id']?.toString() ?? '',
    name: j['category_name']?.toString() ?? '',
  );
}

class _SubProduct {
  final String id;
  final String name;
  final String unitId;
  final String qsProductId;
  final String qsProductName;
  final String categoryId;

  _SubProduct({
    required this.id,
    required this.name,
    required this.unitId,
    required this.qsProductId,
    required this.qsProductName,
    required this.categoryId,
  });

  factory _SubProduct.fromJson(Map<String, dynamic> j) => _SubProduct(
    id: j['product_id']?.toString() ?? '',
    name: j['product_name']?.toString() ?? '',
    unitId: j['unit_id']?.toString() ?? '',
    qsProductId: j['qs_product_id']?.toString() ?? '',
    qsProductName: j['qs_product_name']?.toString() ?? '',
    categoryId: j['category_id']?.toString() ?? '',
  );
}

class _Unit {
  final String id;
  final String name;
  _Unit({required this.id, required this.name});
  factory _Unit.fromJson(Map<String, dynamic> j) => _Unit(
    id: j['unit_id']?.toString() ?? '',
    name: j['unit_name']?.toString() ?? '',
  );
}

class Subscription {
  final String subscriptionId;
  final String productId;
  final String productName;
  final String categoryId;
  final String categoryName;
  final double qty;
  final String unitId;
  final String unitName;
  final String status;
  final String noon;
  final String orderIntervalId;
  final String orderIntervalName;
  final double packetQuarter;
  final double packetHalf;
  final double packetFull;
  final String qsProductId;
  final String qsProductName;
  final String dateOfMonth;
  final String dayOfWeek;
  final String currentStatusLabel;

  Subscription({
    required this.subscriptionId,
    required this.productId,
    required this.productName,
    required this.categoryId,
    required this.categoryName,
    required this.qty,
    required this.unitId,
    required this.unitName,
    required this.status,
    required this.noon,
    required this.orderIntervalId,
    required this.orderIntervalName,
    this.packetQuarter = 0,
    this.packetHalf = 0,
    this.packetFull = 0,
    this.qsProductId = '',
    this.qsProductName = '',
    this.dateOfMonth = '',
    this.dayOfWeek = '',
    this.currentStatusLabel = '',
  });

  factory Subscription.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    return Subscription(
      subscriptionId: j['subscription_id']?.toString() ?? '',
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      categoryId: j['product_category_id']?.toString() ?? '',
      categoryName: j['product_category_name']?.toString() ?? '',
      qty: d(j['qty']),
      unitId: j['unit_id']?.toString() ?? '',
      unitName: j['unit_name']?.toString() ?? '',
      status: j['status']?.toString() ?? '',
      noon: j['noon']?.toString() ?? '',
      orderIntervalId: j['order_interval_id']?.toString() ?? '',
      orderIntervalName: j['order_interval_name']?.toString() ?? '',
      packetQuarter: d(j['packet_quarter']),
      packetHalf: d(j['packet_half']),
      packetFull: d(j['packet_full']),
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      dateOfMonth: j['date_of_month']?.toString() ?? '',
      dayOfWeek: j['day_of_week']?.toString() ?? '',
      currentStatusLabel: j['current_status_label']?.toString() ?? '',
    );
  }

  Color get statusColor {
    if (status == 'Start') return _kSuccess;
    if (status == 'Stop') return _kDanger;
    if (status == 'Pause') return _kWarning;
    return _kSubtext;
  }

  // Convert to SubscriptionData (used in change log dialog)
  Map<String, dynamic> toSubscriptionData() {
    return {
      'subscription_id': subscriptionId,
      'user_id': '',
      'product_name': productName,
      'product_category_name': categoryName,
      'product_category_id': categoryId,
      'qty': qty.toString(),
      'unit_name': unitName,
      'noon': noon,
      'status': status,
      'subscription_status': status,
      'packet_quarter': packetQuarter.toString(),
      'packet_half': packetHalf.toString(),
      'packet_full': packetFull.toString(),
      'order_interval_name': orderIntervalName,
      'product_id': productId,
      'qs_product_id': qsProductId,
      'current_status': status,
      'current_status_label': currentStatusLabel,
    };
  }
}

const List<Map<String, String>> kOrderIntervals = [
  {'id': 'OIID_0000001', 'name': 'Daily'},
  {'id': 'OIID_0000003', 'name': 'Weekly'},
  {'id': 'OIID_0000004', 'name': 'Monthly'},
];

const List<String> kNoonOptions = ['AM', 'PM'];

// ─────────────────────────────────────────────────────────────────────────────
// USER SUBSCRIPTION SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class UserSubscriptionScreen extends StatefulWidget {
  final String userId;
  final String userName;
  final String mobileNumber;

  const UserSubscriptionScreen({
    super.key,
    required this.userId,
    required this.userName,
    required this.mobileNumber,
  });

  @override
  State<UserSubscriptionScreen> createState() => _UserSubscriptionScreenState();
}

class _UserSubscriptionScreenState extends State<UserSubscriptionScreen> {
  final _api = ApiService();

  bool _loading = true;
  String? _loadError;

  List<_ProductCategory> _categories = [];
  List<_Unit> _units = [];
  List<Subscription> _subscriptions = [];
  // Cache: avoids re-fetching the same category's products on every open
  final Map<String, List<_SubProduct>> _productCache = {};

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      await Future.wait([
        _fetchCategories(),
        _fetchUnits(),
        _fetchUserSubscriptions(),
      ]);
    } catch (e) {
      setState(() => _loadError = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: GET PRODUCT CATEGORY LIST
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _fetchCategories() async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_product_category_list',
        vcon: {},
      );
      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['product_category'] as List? ?? [];
        if (mounted) {
          setState(() {
            _categories =
                list.map((e) => _ProductCategory.fromJson(e)).toList();
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching product categories: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: GET PRODUCT LIST (by category, filtered client-side as in User.php)
  // ─────────────────────────────────────────────────────────────────────────

  Future<List<_SubProduct>> _fetchProductsByCategory(String categoryId) async {
    // Return from cache if already loaded for this category
    if (_productCache.containsKey(categoryId))
      return _productCache[categoryId]!;
    try {
      final data = await _api.callApi(requestTag: 'get_product_list', vcon: {});
      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['products'] as List? ?? [];
        final all = list.map((e) => _SubProduct.fromJson(e)).toList();
        final filtered = all.where((p) => p.categoryId == categoryId).toList();
        _productCache[categoryId] = filtered; // store in cache
        return filtered;
      }
    } catch (e) {
      debugPrint('Error fetching products: $e');
    }
    return [];
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: GET UNITS LIST
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _fetchUnits() async {
    try {
      final data = await _api.callApi(requestTag: 'get_units_list', vcon: {});
      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['units'] as List? ?? [];
        if (mounted) {
          setState(() {
            _units = list.map((e) => _Unit.fromJson(e)).toList();
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching units: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: GET USER SUBSCRIPTION LIST
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _fetchUserSubscriptions() async {
    final data = await _api.callApi(
      requestTag: 'user_list_subs_status',
      vcon: {'user_id': widget.userId, 'user_name': widget.userName},
    );
    if (data['content'] != null && data['content']['error'] != true) {
      final list = data['content']['subscription'] as List? ?? [];
      if (mounted) {
        setState(() {
          _subscriptions = list.map((e) => Subscription.fromJson(e)).toList();
        });
      }
    } else {
      throw Exception(
        data['content']?['message'] ?? 'Failed to load subscriptions',
      );
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: ADD / UPDATE SUBSCRIPTION
  // ─────────────────────────────────────────────────────────────────────────

  Future<bool> _saveSubscription(
    Map<String, dynamic> values, {
    String? subscriptionId,
  }) async {
    final vcon = Map<String, dynamic>.from(values);
    vcon['user_id'] = widget.userId;
    if (subscriptionId != null && subscriptionId.isNotEmpty) {
      vcon['subscription_id'] = subscriptionId;
    }

    final isEdit = subscriptionId != null && subscriptionId.isNotEmpty;
    final data = await _api.callApi(
      requestTag: isEdit ? 'update_subscription' : 'add_subscription',
      vcon: vcon,
    );

    if (data['content'] != null && data['content']['error'] != true) {
      await _fetchUserSubscriptions();
      return true;
    }
    throw Exception(
      data['content']?['message'] ?? 'Failed to save subscription',
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: ADD CHANGE LOG
  // ─────────────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _addChangeLog(Map<String, dynamic> vcon) async {
    try {
      final data = await _api.callApi(requestTag: 'add_change_log', vcon: vcon);
      return data;
    } catch (e) {
      return {
        'content': {'error': true, 'message': e.toString()},
      };
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // MODAL HANDLERS
  // ─────────────────────────────────────────────────────────────────────────

  void _openAddOrEditSubscription({Subscription? existing}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _SubscriptionFormSheet(
            existing: existing,
            categories: _categories,
            units: _units,
            fetchProductsByCategory: _fetchProductsByCategory,
            onSubmit:
                (values) => _saveSubscription(
                  values,
                  subscriptionId: existing?.subscriptionId,
                ),
          ),
    );
  }

  void _openChangeLogDialog(Subscription subscription) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (_) => _UpdateChangeLogDialog(
            subscription: subscription,
            userName: widget.userName,
            onAddChangeLog: _addChangeLog,
            onSuccess: _fetchUserSubscriptions,
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: _kWhite,
        elevation: 0,
        scrolledUnderElevation: 1,
        shadowColor: _kBorder,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _kInk),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.userName.isEmpty ? 'Manage subscription' : widget.userName,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _kInk,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: TextButton.icon(
              onPressed: () => _openAddOrEditSubscription(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add'),
              style: TextButton.styleFrom(
                foregroundColor: _kPrimary,
                textStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _kBorder),
        ),
      ),
      body: Column(
        children: [_buildUserInfoBar(), Expanded(child: _buildBody())],
      ),
    );
  }

  // ── Avatar helpers (same pattern as _CustomerPickerSheet in change_log_screen) ──
  String _initials(String name) {
    final parts = name.trim().split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  Color _avatarColor(String userId) {
    const colors = [
      Color(0xFF3B6FFF),
      Color(0xFF10B981),
      Color(0xFFF59E0B),
      Color(0xFFEF4444),
      Color(0xFF8B5CF6),
      Color(0xFF06B6D4),
      Color(0xFFEC4899),
    ];
    final idx = userId.hashCode.abs() % colors.length;
    return colors[idx];
  }

  Widget _buildUserInfoBar() {
    final color = _avatarColor(widget.userId);
    final shortId =
        widget.userId.contains('_')
            ? widget.userId.substring(widget.userId.lastIndexOf('_') + 1)
            : widget.userId;

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: [
          // Circular avatar with initials
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                _initials(widget.userName),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.userName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      shortId,
                      style: const TextStyle(fontSize: 11, color: _kSubtext),
                    ),
                    if (widget.mobileNumber.isNotEmpty) ...[
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 5),
                        width: 3,
                        height: 3,
                        decoration: BoxDecoration(
                          color: _kSubtext.withOpacity(0.5),
                          shape: BoxShape.circle,
                        ),
                      ),
                      Text(
                        widget.mobileNumber,
                        style: const TextStyle(fontSize: 11, color: _kSubtext),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: _kPrimary.withOpacity(0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _kPrimary.withOpacity(0.2)),
            ),
            child: Text(
              '${_subscriptions.length} sub${_subscriptions.length == 1 ? '' : 's'}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _kPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _kSubtext, fontSize: 13),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: _loadAll,
                style: ElevatedButton.styleFrom(backgroundColor: _kPrimary),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (_subscriptions.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.shopping_cart_outlined, size: 40, color: _kSubtext),
            SizedBox(height: 10),
            Text(
              'No subscriptions yet',
              style: TextStyle(color: _kSubtext, fontSize: 13.5),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 90),
      itemCount: _subscriptions.length,
      itemBuilder:
          (_, i) => _SubscriptionCard(
            subscription: _subscriptions[i],
            onTap:
                () => _openAddOrEditSubscription(existing: _subscriptions[i]),
            onChangeLog: () => _openChangeLogDialog(_subscriptions[i]),
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SUBSCRIPTION CARD
// ─────────────────────────────────────────────────────────────────────────────

class _SubscriptionCard extends StatelessWidget {
  final Subscription subscription;
  final VoidCallback onTap;
  final VoidCallback onChangeLog;

  const _SubscriptionCard({
    required this.subscription,
    required this.onTap,
    required this.onChangeLog,
  });

  bool get _isMilk => subscription.categoryId == 'PCID_00001';
  bool get _isCow => subscription.qsProductId == 'QPID_00001';
  bool get _isBuffalo => subscription.qsProductId == 'QPID_00002';

  Color get _iconBg {
    if (!_isMilk) return const Color(0xFFEAEEFF);
    if (_isCow) return const Color(0xFFE8F5E9);
    if (_isBuffalo) return const Color(0xFFFFF3E0);
    return const Color(0xFFEAEEFF);
  }

  Color get _packetStripBg {
    if (_isCow) return const Color(0xFFE8F5E9);
    if (_isBuffalo) return const Color(0xFFFFF3E0);
    return const Color(0xFFEAEEFF);
  }

  Color get _packetColor {
    if (_isCow) return Colors.green;
    if (_isBuffalo) return Colors.orange;
    return _kPrimary;
  }

  Widget _iconWidget() {
    if (_isCow) return const Text('🐄', style: TextStyle(fontSize: 20));
    if (_isBuffalo) return const Text('🐃', style: TextStyle(fontSize: 20));
    return const Icon(Icons.shopping_bag_outlined, size: 18, color: _kPrimary);
  }

  @override
  Widget build(BuildContext context) {
    final s = subscription;
    final pq = s.packetQuarter.toInt();
    final ph = s.packetHalf.toInt();
    final pf = s.packetFull.toInt();

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _kBorder),
          boxShadow: [
            BoxShadow(
              color: _kInk.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header row: icon + product name + ChangeLog button + status ────
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _iconBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Center(child: _iconWidget()),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.productName,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _kInk,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          s.categoryName,
                          style: const TextStyle(
                            fontSize: 11,
                            color: _kSubtext,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // ── ChangeLog Button ─────────────────────────────────────
                  GestureDetector(
                    onTap: onChangeLog,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _kWarning.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _kWarning.withOpacity(0.25)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(
                            Icons.history_rounded,
                            size: 14,
                            color: _kWarning,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'ChangeLog',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: _kWarning,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // ── Status badge ─────────────────────────────────────────
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: s.statusColor.withOpacity(0.09),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: s.statusColor.withOpacity(0.25),
                      ),
                    ),
                    child: Text(
                      s.status,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: s.statusColor,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),
              const Divider(color: _kBorder, height: 1),
              const SizedBox(height: 12),

              // ── Details row: qty · session · interval ────────────────────
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Quantity',
                          style: TextStyle(fontSize: 10, color: _kSubtext),
                        ),
                        Text(
                          '${s.qty} ${s.unitName}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _kInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Text(
                          'Session',
                          style: TextStyle(fontSize: 10, color: _kSubtext),
                        ),
                        Text(
                          s.noon,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _kInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text(
                          'Interval',
                          style: TextStyle(fontSize: 10, color: _kSubtext),
                        ),
                        Text(
                          s.orderIntervalName,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _kInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // ── Weekly / Monthly schedule strip ──────────────────────
              if (s.orderIntervalId == 'OIID_0000003' &&
                  s.dayOfWeek.isNotEmpty) ...[
                const SizedBox(height: 10),
                _scheduleStrip(
                  icon: Icons.calendar_today_rounded,
                  label: 'Every',
                  value: s.dayOfWeek,
                ),
              ] else if (s.orderIntervalId == 'OIID_0000004' &&
                  s.dateOfMonth.isNotEmpty) ...[
                const SizedBox(height: 10),
                _scheduleStrip(
                  icon: Icons.event_rounded,
                  label: 'On day',
                  value: '${s.dateOfMonth} of every month',
                ),
              ],

              // ── Packet breakdown strip (milk only) ───────────────────────
              if (_isMilk) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: _packetStripBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _packetBadge('¼ Ltr', pq),
                      Container(
                        width: 1,
                        height: 30,
                        color: _packetColor.withOpacity(0.2),
                      ),
                      _packetBadge('½ Ltr', ph),
                      Container(
                        width: 1,
                        height: 30,
                        color: _packetColor.withOpacity(0.2),
                      ),
                      _packetBadge('1 Ltr', pf),
                    ],
                  ),
                ),
              ],

              // ── Current status label (localized) ─────────────────────
              if (s.currentStatusLabel.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  s.currentStatusLabel,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _kSubtext,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _scheduleStrip({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: _kPrimary.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kPrimary.withOpacity(0.15)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 13, color: _kPrimary),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: _kSubtext,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _kPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _packetBadge(String label, int count) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          count.toString(),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: _packetColor,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: _packetColor.withOpacity(0.7),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SUBSCRIPTION FORM SHEET (mirrors the "Subscription Form Section" in User.php)
// ─────────────────────────────────────────────────────────────────────────────

typedef SubscriptionFormSubmit =
    Future<bool> Function(Map<String, dynamic> values);
typedef FetchProductsByCategory =
    Future<List<_SubProduct>> Function(String categoryId);

class _SubscriptionFormSheet extends StatefulWidget {
  final Subscription? existing;
  final List<_ProductCategory> categories;
  final List<_Unit> units;
  final FetchProductsByCategory fetchProductsByCategory;
  final SubscriptionFormSubmit onSubmit;

  const _SubscriptionFormSheet({
    this.existing,
    required this.categories,
    required this.units,
    required this.fetchProductsByCategory,
    required this.onSubmit,
  });

  @override
  State<_SubscriptionFormSheet> createState() => _SubscriptionFormSheetState();
}

class _SubscriptionFormSheetState extends State<_SubscriptionFormSheet> {
  // Milk packet steppers (quarter, half, full)
  double _packetQ = 0;
  double _packetH = 0;
  double _packetF = 0;
  // Non-milk direct qty input
  double _nonMilkQty = 0;

  String? _categoryId;
  String? _categoryName;
  String? _productId;
  String? _productName;
  String? _unitId;
  String? _unitName;
  String? _qsProductId;
  String? _qsProductName;
  String _status = 'Start';
  String _noon = 'AM';
  String _orderIntervalId = kOrderIntervals.first['id']!;
  String _orderIntervalName = kOrderIntervals.first['name']!;
  String _dayOfWeek = ''; // required when interval = Weekly
  String _dateOfMonth = ''; // required when interval = Monthly (1-31)

  List<_SubProduct> _products = [];
  bool _loadingProducts = false;
  bool _isSubmitting = false;
  String? _formError;

  bool get _isMilkCategory => (_categoryName ?? '').toLowerCase() == 'milk';
  bool get _isEdit => widget.existing != null;

  // Computed qty from packet steppers (readonly)
  double get _computedQty => (_packetQ * 0.25) + (_packetH * 0.5) + _packetF;

  String _fmtVal(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  void _stepPacket(String field, int delta) {
    setState(() {
      if (field == 'q') {
        _packetQ = (_packetQ + delta).clamp(0, double.infinity);
      } else if (field == 'h') {
        _packetH = (_packetH + delta).clamp(0, double.infinity);
      } else {
        _packetF = (_packetF + delta).clamp(0, double.infinity);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    final s = widget.existing;
    if (s != null) {
      _categoryId = s.categoryId;
      _categoryName = s.categoryName;
      _productId = s.productId;
      _productName = s.productName;
      _unitId = s.unitId;
      _unitName = s.unitName;
      _qsProductId = s.qsProductId;
      _qsProductName = s.qsProductName;
      _status = s.status.isNotEmpty ? s.status : 'Start';
      _noon = ['AM', 'PM'].contains(s.noon) ? s.noon : 'AM';
      _dayOfWeek = s.dayOfWeek;
      _dateOfMonth = s.dateOfMonth;
      _orderIntervalId =
          s.orderIntervalId.isNotEmpty
              ? s.orderIntervalId
              : kOrderIntervals.first['id']!;
      _orderIntervalName =
          s.orderIntervalName.isNotEmpty
              ? s.orderIntervalName
              : kOrderIntervals.first['name']!;
      _packetQ = s.packetQuarter;
      _packetH = s.packetHalf;
      _packetF = s.packetFull;
      _nonMilkQty = s.qty; // pre-fill non-milk qty from existing subscription
      if (_categoryId != null) _loadProducts(_categoryId!);
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _loadProducts(String categoryId) async {
    setState(() {
      _loadingProducts = true;
      _products = [];
    });
    final products = await widget.fetchProductsByCategory(categoryId);
    if (mounted) {
      setState(() {
        _products = products;
        _loadingProducts = false;
      });
    }
  }

  void _onCategoryChanged(_ProductCategory c) {
    setState(() {
      _categoryId = c.id;
      _categoryName = c.name;
      _productId = null;
      _productName = null;
      _qsProductId = null;
      _qsProductName = null;
    });
    _loadProducts(c.id);
    if (_isMilkCategory) {
      final ltr = widget.units.firstWhere(
        (u) =>
            u.name.toLowerCase().contains('ltr') ||
            u.name.toLowerCase().contains('liter') ||
            u.name.toLowerCase().contains('litre'),
        orElse: () => _Unit(id: '', name: ''),
      );
      if (ltr.id.isNotEmpty) {
        setState(() {
          _unitId = ltr.id;
          _unitName = ltr.name;
        });
      }
    }
  }

  void _onProductChanged(_SubProduct p) {
    setState(() {
      _productId = p.id;
      _productName = p.name;
      _qsProductId = p.qsProductId;
      _qsProductName = p.qsProductName;
      if (!_isMilkCategory) {
        final unit = widget.units.firstWhere(
          (u) => u.id == p.unitId,
          orElse: () => _Unit(id: '', name: ''),
        );
        if (unit.id.isNotEmpty) {
          _unitId = unit.id;
          _unitName = unit.name;
        }
      }
    });
  }

  bool _validatePackets() {
    if (!_isMilkCategory) {
      if (_nonMilkQty <= 0) {
        setState(() => _formError = 'Please enter a valid quantity');
        return false;
      }
      return true;
    }
    if (_packetQ == 0 && _packetH == 0 && _packetF == 0) {
      setState(() => _formError = 'Please set at least one packet quantity');
      return false;
    }
    return true;
  }

  Future<void> _submit() async {
    if (_categoryId == null || _categoryId!.isEmpty) {
      setState(() => _formError = 'Please select a category');
      return;
    }
    if (_productId == null || _productId!.isEmpty) {
      setState(() => _formError = 'Please select a product');
      return;
    }
    if (_unitId == null || _unitId!.isEmpty) {
      setState(() => _formError = 'Please select a unit');
      return;
    }
    if (!_validatePackets()) return;
    if (_orderIntervalId == 'OIID_0000003' && _dayOfWeek.isEmpty) {
      setState(
        () => _formError = 'Please select a day of week for weekly interval',
      );
      return;
    }
    if (_orderIntervalId == 'OIID_0000004' && _dateOfMonth.isEmpty) {
      setState(
        () => _formError = 'Please enter a date of month for monthly interval',
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
      _formError = null;
    });

    final values = <String, dynamic>{
      'product_id': _productId,
      'product_name': _productName,
      'product_category_id': _categoryId,
      'product_category_name': _categoryName,
      'qty': _fmtVal(_isMilkCategory ? _computedQty : _nonMilkQty),
      'unit_id': _unitId,
      'unit_name': _unitName,
      'status': _status,
      'noon': _noon,
      'order_interval_id': _orderIntervalId,
      'order_interval_name': _orderIntervalName,
      // Packet fields: only meaningful for Milk; send 0 for all other categories (matches PHP)
      'packet_quarter': _isMilkCategory ? _fmtVal(_packetQ) : '0',
      'packet_half': _isMilkCategory ? _fmtVal(_packetH) : '0',
      'packet_full': _isMilkCategory ? _fmtVal(_packetF) : '0',
      'qs_product_id': _qsProductId ?? '',
      'qs_product_name': _qsProductName ?? '',
      'date_of_month': _dateOfMonth,
      'day_of_week': _dayOfWeek,
    };

    try {
      final ok = await widget.onSubmit(values);
      if (ok && mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isEdit
                  ? 'Subscription updated successfully!'
                  : 'Subscription added successfully!',
            ),
            backgroundColor: _kSuccess,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } catch (e) {
      setState(() => _formError = e.toString());
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder:
          (_, scrollController) => Container(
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
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                  child: Text(
                    _isEdit ? 'Edit subscription' : 'Add subscription',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: _kInk,
                    ),
                  ),
                ),
                const Divider(height: 1, color: _kBorder),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    children: [
                      if (_formError != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _kDanger.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _formError!,
                            style: const TextStyle(
                              color: _kDanger,
                              fontSize: 12.5,
                            ),
                          ),
                        ),

                      _label('Product category'),
                      _categoryDropdown(),
                      const SizedBox(height: 12),

                      _label('Product'),
                      _productDropdown(),
                      const SizedBox(height: 12),

                      if (_isMilkCategory) ...[
                        // ── Row 1 (milk): Qty badge + Unit side by side ────
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _label('Total Qty (computed)'),
                                    Expanded(
                                      child: Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 12,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _kBg,
                                          borderRadius: BorderRadius.circular(
                                            _kRadius,
                                          ),
                                          border: Border.all(color: _kBorder),
                                        ),
                                        child: Text(
                                          '${_fmtVal(_computedQty)} Ltr',
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: _kInk,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [_label('Unit'), _unitDropdown()],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // ── Packet stepper rows ─────────────────────────────
                        _label('Packet quantities'),
                        _SubStepperRow(
                          label: '¼ Ltr  (0.25)',
                          value: _packetQ,
                          fmtVal: _fmtVal,
                          onDecrement:
                              _packetQ > 0 ? () => _stepPacket('q', -1) : null,
                          onIncrement: () => _stepPacket('q', 1),
                        ),
                        const SizedBox(height: 10),
                        _SubStepperRow(
                          label: '½ Ltr  (0.5)',
                          value: _packetH,
                          fmtVal: _fmtVal,
                          onDecrement:
                              _packetH > 0 ? () => _stepPacket('h', -1) : null,
                          onIncrement: () => _stepPacket('h', 1),
                        ),
                        const SizedBox(height: 10),
                        _SubStepperRow(
                          label: '1 Ltr',
                          value: _packetF,
                          fmtVal: _fmtVal,
                          onDecrement:
                              _packetF > 0 ? () => _stepPacket('f', -1) : null,
                          onIncrement: () => _stepPacket('f', 1),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // ── Row 1: Qty + Unit (non-milk) ───────────────────────
                      if (!_isMilkCategory) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _label('Quantity'),
                                  _numField(
                                    _nonMilkQty,
                                    (v) => setState(() => _nonMilkQty = v),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [_label('Unit'), _unitDropdown()],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],

                      // ── Row 2: Interval ─────────────────────────────────
                      // Daily → full width row
                      // Weekly → interval + day of week half/half
                      // Monthly → interval + date of month half/half
                      if (_orderIntervalId == 'OIID_0000001') ...[
                        _label('Order interval'),
                        _intervalDropdown(),
                        const SizedBox(height: 12),
                      ] else if (_orderIntervalId == 'OIID_0000003') ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _label('Order interval'),
                                  _intervalDropdown(),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _label('Day of Week *'),
                                  _dayOfWeekDropdown(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ] else if (_orderIntervalId == 'OIID_0000004') ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _label('Order interval'),
                                  _intervalDropdown(),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _label('Date of Month * (1–31)'),
                                  _dateOfMonthField(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],

                      // ── Row 3: Delivery time + Status side by side ──────
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _label('Delivery time'),
                                _segmentedOptions(
                                  kNoonOptions,
                                  _noon,
                                  (v) => setState(() => _noon = v),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _label('Status'),
                                _segmentedOptions(
                                  const ['Start', 'Pause', 'Stop'],
                                  _status,
                                  (v) => setState(() => _status = v),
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
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  decoration: const BoxDecoration(
                    color: _kWhite,
                    border: Border(top: BorderSide(color: _kBorder)),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _isSubmitting ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kPrimary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      child:
                          _isSubmitting
                              ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                              : Text(
                                _isEdit
                                    ? 'Update subscription'
                                    : 'Add subscription',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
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

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: _kSubtext,
      ),
    ),
  );

  Widget _numField(double value, ValueChanged<double> onChanged) {
    final ctrl = TextEditingController(text: value == 0 ? '' : _fmtVal(value));
    return SizedBox(
      height: 48,
      child: TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: _kInk,
        ),
        onChanged: (v) {
          final parsed = double.tryParse(v);
          if (parsed != null) onChanged(parsed);
        },
        decoration: InputDecoration(
          hintText: 'Quantity',
          hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
          filled: true,
          fillColor: _kBg,
          isDense: false,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 0,
          ),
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
      ),
    );
  }

  Widget _categoryDropdown() {
    return Autocomplete<_ProductCategory>(
      initialValue: TextEditingValue(text: _categoryName ?? ''),
      optionsBuilder: (TextEditingValue tv) {
        if (tv.text.isEmpty) return widget.categories;
        return widget.categories.where(
          (c) => c.name.toLowerCase().contains(tv.text.toLowerCase()),
        );
      },
      displayStringForOption: (c) => c.name,
      onSelected: (c) => _onCategoryChanged(c),
      optionsViewBuilder:
          (context, onSelected, options) => Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 4,
              borderRadius: BorderRadius.circular(10),
              color: _kWhite,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  shrinkWrap: true,
                  itemCount: options.length,
                  itemBuilder: (_, i) {
                    final opt = options.elementAt(i);
                    return InkWell(
                      onTap: () => onSelected(opt),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        child: Text(
                          opt.name,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: _kInk,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
      fieldViewBuilder:
          (context, controller, focusNode, onFieldSubmitted) => SizedBox(
            height: 48,
            child: TextFormField(
              controller: controller,
              focusNode: focusNode,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                hintText: 'Search category…',
                hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
                suffixIcon: const Icon(
                  Icons.search_rounded,
                  size: 16,
                  color: _kSubtext,
                ),
                filled: true,
                fillColor: _kBg,
                isDense: false,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 0,
                ),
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
            ),
          ),
    );
  }

  Widget _productDropdown() {
    if (_loadingProducts) {
      return Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: _kBg,
          borderRadius: BorderRadius.circular(_kRadius),
          border: Border.all(color: _kBorder),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _kPrimary,
              ),
            ),
            SizedBox(width: 10),
            Text(
              'Loading products…',
              style: TextStyle(fontSize: 13, color: _kSubtext),
            ),
          ],
        ),
      );
    }
    return Autocomplete<_SubProduct>(
      key: ValueKey('${_categoryId}_${_productId}'),
      initialValue: TextEditingValue(text: _productName ?? ''),
      optionsBuilder: (TextEditingValue tv) {
        if (tv.text.trim().isEmpty) return _products;
        return _products.where(
          (p) => p.name.toLowerCase().contains(tv.text.trim().toLowerCase()),
        );
      },
      displayStringForOption: (p) => p.name,
      onSelected: (p) => _onProductChanged(p),
      optionsViewBuilder:
          (context, onSelected, options) => Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 4,
              borderRadius: BorderRadius.circular(10),
              color: _kWhite,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  shrinkWrap: true,
                  itemCount: options.length,
                  itemBuilder: (_, i) {
                    final opt = options.elementAt(i);
                    return InkWell(
                      onTap: () => onSelected(opt),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        child: Text(
                          opt.name,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: _kInk,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
      fieldViewBuilder:
          (context, controller, focusNode, onFieldSubmitted) => SizedBox(
            height: 48,
            child: TextFormField(
              controller: controller,
              focusNode: focusNode,
              enabled: _categoryId != null,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                hintText:
                    _categoryId == null
                        ? 'Select category first'
                        : 'Search product…',
                hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
                suffixIcon:
                    _categoryId == null
                        ? const Icon(
                          Icons.lock_outline_rounded,
                          size: 15,
                          color: _kSubtext,
                        )
                        : const Icon(
                          Icons.search_rounded,
                          size: 16,
                          color: _kSubtext,
                        ),
                filled: true,
                fillColor: _kBg,
                isDense: false,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 0,
                ),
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
                disabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kRadius),
                  borderSide: const BorderSide(color: _kBorder),
                ),
              ),
            ),
          ),
    );
  }

  Widget _unitDropdown() => SizedBox(
    height: 48,
    child: DropdownButtonFormField<String>(
      value: widget.units.any((u) => u.id == _unitId) ? _unitId : null,
      icon: const Icon(
        Icons.keyboard_arrow_down_rounded,
        color: _kSubtext,
        size: 20,
      ),
      style: const TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: _kInk,
      ),
      dropdownColor: _kWhite,
      borderRadius: BorderRadius.circular(_kRadius),
      isExpanded: true,
      items:
          widget.units
              .map(
                (u) => DropdownMenuItem(
                  value: u.id,
                  child: Text(
                    u.name,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: _kInk,
                    ),
                  ),
                ),
              )
              .toList(),
      onChanged: (id) {
        final u = widget.units.firstWhere(
          (u) => u.id == id,
          orElse: () => _Unit(id: '', name: ''),
        );
        setState(() {
          _unitId = u.id;
          _unitName = u.name;
        });
      },
      hint: const Text(
        'Select unit',
        style: TextStyle(fontSize: 13, color: _kSubtext),
      ),
      decoration: _dropdownDecoration(),
    ),
  );

  Widget _intervalDropdown() => SizedBox(
    height: 48,
    child: DropdownButtonFormField<String>(
      value: _orderIntervalId,
      icon: const Icon(
        Icons.keyboard_arrow_down_rounded,
        color: _kSubtext,
        size: 20,
      ),
      style: const TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: _kInk,
      ),
      dropdownColor: _kWhite,
      borderRadius: BorderRadius.circular(_kRadius),
      isExpanded: true,
      items:
          kOrderIntervals
              .map(
                (o) => DropdownMenuItem(
                  value: o['id'],
                  child: Text(
                    o['name']!,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: _kInk,
                    ),
                  ),
                ),
              )
              .toList(),
      onChanged: (id) {
        final o = kOrderIntervals.firstWhere((o) => o['id'] == id);
        setState(() {
          _orderIntervalId = o['id']!;
          _orderIntervalName = o['name']!;
          // Reset conditional fields when interval changes (mirrors handleOrderIntervalChange in PHP)
          _dayOfWeek = '';
          _dateOfMonth = '';
        });
      },
      decoration: _dropdownDecoration(),
    ),
  );

  // ── Shared decoration for all custom dropdowns (matches category field style) ──
  InputDecoration _dropdownDecoration({String? hint}) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
    filled: true,
    fillColor: _kBg,
    isDense: false,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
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
  );

  // ── Day of week dropdown (shown when interval = Weekly) ─────────────────
  Widget _dayOfWeekDropdown() {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return SizedBox(
      height: 48,
      child: DropdownButtonFormField<String>(
        value: _dayOfWeek.isNotEmpty ? _dayOfWeek : null,
        icon: const Icon(
          Icons.keyboard_arrow_down_rounded,
          color: _kSubtext,
          size: 20,
        ),
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: _kInk,
        ),
        dropdownColor: _kWhite,
        borderRadius: BorderRadius.circular(_kRadius),
        isExpanded: true,
        hint: const Text(
          'Select day',
          style: TextStyle(fontSize: 13, color: _kSubtext),
        ),
        items:
            days
                .map(
                  (d) => DropdownMenuItem(
                    value: d,
                    child: Text(
                      d,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: _kInk,
                      ),
                    ),
                  ),
                )
                .toList(),
        onChanged: (v) => setState(() => _dayOfWeek = v ?? ''),
        decoration: _dropdownDecoration(),
      ),
    );
  }

  // ── Date of month field (shown when interval = Monthly) ───────────────────
  Widget _dateOfMonthField() {
    final ctrl = TextEditingController(text: _dateOfMonth);
    return SizedBox(
      height: 48,
      child: TextField(
        controller: ctrl,
        keyboardType: TextInputType.number,
        style: const TextStyle(fontSize: 14, color: _kInk),
        onChanged: (v) {
          final n = int.tryParse(v);
          if (n != null && n >= 1 && n <= 31) {
            setState(() => _dateOfMonth = v);
          } else if (v.isEmpty) {
            setState(() => _dateOfMonth = '');
          }
        },
        decoration: InputDecoration(
          hintText: '1 – 31',
          hintStyle: const TextStyle(fontSize: 12.5, color: _kSubtext),
          filled: true,
          fillColor: _kBg,
          isDense: false,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 0,
          ),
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
      ),
    );
  }

  Widget _segmentedOptions(
    List<String> options,
    String selected,
    ValueChanged<String> onChanged,
  ) => Row(
    children:
        options
            .map(
              (o) => Expanded(
                child: GestureDetector(
                  onTap: () => onChanged(o),
                  child: Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: selected == o ? _kPrimary.withOpacity(0.1) : _kBg,
                      borderRadius: BorderRadius.circular(_kRadius),
                      border: Border.all(
                        color: selected == o ? _kPrimary : _kBorder,
                      ),
                    ),
                    child: Text(
                      o,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: selected == o ? _kPrimary : _kInk,
                      ),
                    ),
                  ),
                ),
              ),
            )
            .toList(),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// STEPPER ROW  (mirrors ChangeLogApprovalScreen's _StepperRow)
// ─────────────────────────────────────────────────────────────────────────────

class _SubStepperRow extends StatelessWidget {
  final String label;
  final double value;
  final String Function(double) fmtVal;
  final VoidCallback? onDecrement;
  final VoidCallback onIncrement;

  const _SubStepperRow({
    required this.label,
    required this.value,
    required this.fmtVal,
    required this.onDecrement,
    required this.onIncrement,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // Label
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _kInk,
            ),
          ),
        ),
        // − button
        _SubStepBtn(
          icon: Icons.remove_rounded,
          onTap: onDecrement,
          active: onDecrement != null,
        ),
        // Value display
        Container(
          width: 56,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: _kBg,
            border: Border.all(color: _kBorder),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            fmtVal(value),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
          ),
        ),
        // + button
        _SubStepBtn(icon: Icons.add_rounded, onTap: onIncrement, active: true),
      ],
    );
  }
}

class _SubStepBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final bool active;

  const _SubStepBtn({
    required this.icon,
    required this.onTap,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 6),
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: active ? _kPrimary : _kBorder,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 18, color: active ? _kWhite : _kSubtext),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// UPDATE CHANGE LOG DIALOG (reused from change_log_screen.dart)
// ─────────────────────────────────────────────────────────────────────────────

typedef AddChangeLogFunction =
    Future<Map<String, dynamic>> Function(Map<String, dynamic> vcon);

class _UpdateChangeLogDialog extends StatefulWidget {
  final Subscription subscription;
  final String userName;
  final AddChangeLogFunction onAddChangeLog;
  final VoidCallback onSuccess;

  const _UpdateChangeLogDialog({
    required this.subscription,
    required this.userName,
    required this.onAddChangeLog,
    required this.onSuccess,
  });

  @override
  State<_UpdateChangeLogDialog> createState() => _UpdateChangeLogDialogState();
}

class _UpdateChangeLogDialogState extends State<_UpdateChangeLogDialog> {
  final List<String> _actions = [
    'Select Action',
    'Start Milk',
    'Skip 1 Day',
    'Skip Many Days',
    'Stop Until Date',
    'Stop for Some Days',
    'Change Quantity',
  ];

  String _selectedAction = 'Select Action';
  String _selectedReason = '';
  String _selectedNotes = '';
  String _selectedFromDate = '';
  String _selectedToDate = '';
  String _selectedQty = '';
  String _selectedQuarter = '';
  String _selectedHalf = '';
  String _selectedFull = '';

  bool _showReasonNotes = false;
  bool _showDateLayout = false;
  bool _showQuantityLayout = false;
  bool _isSubmitting = false;
  String? _submitError;

  final TextEditingController _reasonController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _qtyController = TextEditingController();
  final TextEditingController _quarterController = TextEditingController();
  final TextEditingController _halfController = TextEditingController();
  final TextEditingController _fullController = TextEditingController();

  // ── Stepper helpers for Change Quantity ──────────────────────────────────
  double get _dlgPacketQ => double.tryParse(_quarterController.text) ?? 0;
  double get _dlgPacketH => double.tryParse(_halfController.text) ?? 0;
  double get _dlgPacketF => double.tryParse(_fullController.text) ?? 0;

  String _dlgFmt(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  void _dlgStep(String field, int delta) {
    setState(() {
      if (field == 'q') {
        _quarterController.text = _dlgFmt(
          (_dlgPacketQ + delta).clamp(0.0, double.infinity),
        );
      } else if (field == 'h') {
        _halfController.text = _dlgFmt(
          (_dlgPacketH + delta).clamp(0.0, double.infinity),
        );
      } else {
        _fullController.text = _dlgFmt(
          (_dlgPacketF + delta).clamp(0.0, double.infinity),
        );
      }
      final computed =
          (_dlgPacketQ * 0.25) + (_dlgPacketH * 0.5) + (_dlgPacketF * 1.0);
      _qtyController.text = _dlgFmt(computed);
    });
  }

  @override
  void initState() {
    super.initState();
    // Pre-fill with existing values
    _qtyController.text = widget.subscription.qty.toString();
    _quarterController.text = widget.subscription.packetQuarter.toString();
    _halfController.text = widget.subscription.packetHalf.toString();
    _fullController.text = widget.subscription.packetFull.toString();

    _setDefaultDates();
  }

  @override
  void dispose() {
    _reasonController.dispose();
    _notesController.dispose();
    _qtyController.dispose();
    _quarterController.dispose();
    _halfController.dispose();
    _fullController.dispose();
    super.dispose();
  }

  void _setDefaultDates() {
    final now = DateTime.now();
    final apiFormat = DateFormat('yyyy-MM-dd');

    setState(() {
      _selectedFromDate = apiFormat.format(now);
      _selectedToDate = apiFormat.format(now);
    });
  }

  void _showDatePicker(bool isFrom) {
    final now = DateTime.now();
    final initialDate =
        isFrom
            ? (_selectedFromDate.isNotEmpty
                ? DateTime.tryParse(_selectedFromDate) ?? now
                : now)
            : (_selectedToDate.isNotEmpty
                ? DateTime.tryParse(_selectedToDate) ?? now
                : now);

    showDatePicker(
      context: context,
      initialDate: initialDate!,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    ).then((picked) {
      if (picked != null) {
        final apiFormat = DateFormat('yyyy-MM-dd');

        setState(() {
          if (isFrom) {
            _selectedFromDate = apiFormat.format(picked);
            // Auto-update ToDate if invalid
            if (_selectedToDate.isEmpty ||
                DateTime.parse(
                  _selectedFromDate,
                ).isAfter(DateTime.parse(_selectedToDate))) {
              _selectedToDate = _selectedFromDate;
            }
          } else {
            if (_selectedFromDate.isNotEmpty &&
                picked.isBefore(DateTime.parse(_selectedFromDate))) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('To date must be after From date'),
                ),
              );
              return;
            }
            _selectedToDate = apiFormat.format(picked);
          }
        });
      }
    });
  }

  void _onActionSelected(String action) {
    setState(() {
      _selectedAction = action;
      _showReasonNotes = false;
      _showDateLayout = false;
      _showQuantityLayout = false;
    });

    // Mirrors Android's when() block exactly
    switch (action) {
      case 'Start Milk':
        // resume only — no extra fields
        break;

      case 'Stop Milk':
      case 'Skip 1 Day':
      case 'Stop for Some Days':
        setState(() => _showReasonNotes = true);
        break;

      // These need reason + date range (like Android)
      case 'Skip Many Days':
      case 'Stop Until Date':
        setState(() {
          _showReasonNotes = true;
          _showDateLayout = true;
        });
        _setDefaultDates();
        break;

      case 'Change Quantity':
        setState(() {
          _showDateLayout = true;
          _showQuantityLayout = true;
          // Pre-fill current subscription values (same as Android)
          _qtyController.text = widget.subscription.qty.toString();
          _quarterController.text =
              widget.subscription.packetQuarter.toString();
          _halfController.text = widget.subscription.packetHalf.toString();
          _fullController.text = widget.subscription.packetFull.toString();
        });
        _setDefaultDates();
        break;
    }
  }

  bool _validateFields() {
    if (_selectedAction == 'Select Action') {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please choose any action')));
      return false;
    }

    final stopActions = [
      'Stop Milk',
      'Skip 1 Day',
      'Skip Many Days',
      'Stop Until Date',
      'Stop for Some Days',
    ];
    if (stopActions.contains(_selectedAction) &&
        _reasonController.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please enter the reason')));
      return false;
    }

    if (_showDateLayout) {
      if (_selectedFromDate.isEmpty || _selectedToDate.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select valid dates')),
        );
        return false;
      }
    }

    if (_selectedAction == 'Change Quantity') {
      if (_dlgPacketQ == 0 && _dlgPacketH == 0 && _dlgPacketF == 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please set at least one packet qty!')),
        );
        return false;
      }
    }

    return true;
  }

  Future<void> _submitChangeLog() async {
    if (!_validateFields()) return;

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    try {
      final vcon = <String, dynamic>{
        'subscription_id': widget.subscription.subscriptionId,
      };
      switch (_selectedAction) {
        case 'Start Milk':
          vcon['status'] = 'Start';
          break;
        case 'Stop Milk':
          vcon['status'] = 'Stop';
          vcon['reason'] = _reasonController.text.trim();
          vcon['notes'] = _notesController.text.trim();
          break;
        case 'Skip 1 Day':
          vcon['status'] = 'Skip';
          vcon['reason'] = _reasonController.text.trim();
          vcon['notes'] = _notesController.text.trim();
          break;
        case 'Skip Many Days':
          vcon['status'] = 'Pause';
          vcon['reason'] = _reasonController.text.trim();
          vcon['notes'] = _notesController.text.trim();
          vcon['from_date'] = _selectedFromDate;
          vcon['to_date'] = _selectedToDate;
          break;
        case 'Stop Until Date':
          vcon['status'] = 'Temp_Stop';
          vcon['reason'] = _reasonController.text.trim();
          vcon['notes'] = _notesController.text.trim();
          vcon['from_date'] = _selectedFromDate;
          vcon['to_date'] = _selectedToDate;
          break;
        case 'Stop for Some Days':
          vcon['status'] = 'Temp_Stop';
          vcon['reason'] = _reasonController.text.trim();
          vcon['notes'] = _notesController.text.trim();
          break;
        case 'Change Quantity':
          vcon['status'] = 'QTY_UPDATE';
          vcon['qty'] =
              (_dlgPacketQ * 0.25) + (_dlgPacketH * 0.5) + (_dlgPacketF * 1.0);
          vcon['packet_quarter'] = _dlgPacketQ.toInt();
          vcon['packet_half'] = _dlgPacketH.toInt();
          vcon['packet_full'] = _dlgPacketF.toInt();
          vcon['from_date'] = _selectedFromDate;
          vcon['to_date'] = _selectedToDate;
          break;
      }

      final response = await widget.onAddChangeLog(vcon);

      if (mounted) {
        setState(() => _isSubmitting = false);

        if (response['content'] != null &&
            response['content']['error'] != true) {
          Navigator.pop(context);
          widget.onSuccess();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                response['content']?['message'] ??
                    'Change log added successfully',
              ),
              backgroundColor: _kSuccess,
              behavior: SnackBarBehavior.floating,
            ),
          );
        } else {
          setState(() {
            _submitError =
                response['content']?['message'] ?? 'Failed to add change log';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError = 'Error: $e';
        });
      }
    }
  }

  // ── Action metadata (icon + color) for the picker ─────────────────────────
  static const Map<String, IconData> _actionIcons = {
    'Start Milk': Icons.play_circle_rounded,
    'Stop Milk': Icons.stop_circle_rounded,
    'Skip 1 Day': Icons.skip_next_rounded,
    'Skip Many Days': Icons.fast_forward_rounded,
    'Stop Until Date': Icons.event_busy_rounded,
    'Stop for Some Days': Icons.pause_circle_rounded,
    'Change Quantity': Icons.tune_rounded,
  };

  Color _actionColor(String action) {
    switch (action) {
      case 'Start Milk':
        return _kSuccess;
      case 'Stop Milk':
      case 'Stop Until Date':
      case 'Stop for Some Days':
        return _kDanger;
      case 'Skip 1 Day':
      case 'Skip Many Days':
        return _kWarning;
      case 'Change Quantity':
        return _kPrimary;
      default:
        return _kSubtext;
    }
  }

  // ── Internal page state (0 = pick action, 1 = action details) ────────────
  int _page = 0;

  void _selectActionAndAdvance(String action) {
    _onActionSelected(action);
    setState(() {
      _page = 1;
      _submitError = null;
    });
  }

  void _goBackToActionList() {
    setState(() {
      _page = 0;
      _submitError = null;
    });
  }

  // ── Page 0: Choose Action list ────────────────────────────────────────────
  Widget _buildActionListPage() {
    return Column(
      key: const ValueKey('action_list_page'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Container(
          padding: const EdgeInsets.fromLTRB(18, 18, 12, 16),
          decoration: BoxDecoration(
            color: _kPrimary.withOpacity(0.05),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: _kPrimary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.edit_note_rounded,
                  size: 22,
                  color: _kPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.subscription.productName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: _kWhite,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _kBorder),
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: _kSubtext,
                  ),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: _kBorder),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
          child: Text(
            'CHOOSE ACTION',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _kSubtext,
              letterSpacing: 0.6,
            ),
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.55,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children:
                  _actions.where((a) => a != 'Select Action').map((action) {
                    final color = _actionColor(action);
                    final isSelected = _selectedAction == action;
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _selectActionAndAdvance(action),
                          child: Container(
                            decoration: BoxDecoration(
                              color:
                                  isSelected
                                      ? _kPrimary.withOpacity(0.06)
                                      : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color:
                                    isSelected
                                        ? _kPrimary.withOpacity(0.3)
                                        : Colors.transparent,
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: color.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    _actionIcons[action] ??
                                        Icons.circle_outlined,
                                    size: 18,
                                    color: color,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    action,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight:
                                          isSelected
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                      color: _kInk,
                                    ),
                                  ),
                                ),
                                Icon(
                                  isSelected
                                      ? Icons.check_circle_rounded
                                      : Icons.chevron_right_rounded,
                                  size: 18,
                                  color: isSelected ? _kPrimary : _kSubtext,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
            ),
          ),
        ),
      ],
    );
  }

  // ── Page 1: Selected action's details / form ──────────────────────────────
  Widget _buildDetailsPage() {
    final hasAction = _selectedAction != 'Select Action';
    final actionColor = hasAction ? _actionColor(_selectedAction) : _kSubtext;
    final isSimpleAction =
        _selectedAction == 'Start Milk' &&
        !_showReasonNotes &&
        !_showDateLayout &&
        !_showQuantityLayout;

    return Column(
      key: const ValueKey('details_page'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header with back arrow + selected action chip
        Container(
          padding: const EdgeInsets.fromLTRB(10, 14, 12, 14),
          decoration: BoxDecoration(
            color: actionColor.withOpacity(0.05),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Row(
            children: [
              GestureDetector(
                onTap: _isSubmitting ? null : _goBackToActionList,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _kWhite,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _kBorder),
                  ),
                  child: const Icon(
                    Icons.arrow_back_rounded,
                    size: 17,
                    color: _kInk,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: actionColor.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _actionIcons[_selectedAction] ?? Icons.circle_outlined,
                  size: 19,
                  color: actionColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _selectedAction,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      widget.subscription.productName,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: _kSubtext,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: _isSubmitting ? null : () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: _kWhite,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _kBorder),
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: _kSubtext,
                  ),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: _kBorder),

        // ── Body ──────────────────────────────────────────────────────────
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Simple confirmation summary for actions with no extra fields
                if (isSimpleAction) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: actionColor.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: actionColor.withOpacity(0.22)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 16,
                              color: actionColor,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Summary',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: actionColor,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _summaryRow('Action', _selectedAction),
                        const SizedBox(height: 6),
                        _summaryRow('Product', widget.subscription.productName),
                        const SizedBox(height: 6),
                        _summaryRow(
                          'Quantity',
                          '${widget.subscription.qty} ${widget.subscription.unitName}',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                // Reason & Notes
                if (_showReasonNotes) ...[
                  TextFormField(
                    controller: _reasonController,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 13.5),
                    decoration: InputDecoration(
                      labelText: 'Reason *',
                      filled: true,
                      fillColor: _kBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: _kPrimary,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _notesController,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 13.5),
                    decoration: InputDecoration(
                      labelText: 'Notes (Optional)',
                      filled: true,
                      fillColor: _kBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: _kPrimary,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Date Layout
                if (_showDateLayout) ...[
                  const Text(
                    'DATE RANGE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _kSubtext,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _showDatePicker(true),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: _kBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _kBorder),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.calendar_today_rounded,
                                  size: 15,
                                  color: _kPrimary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _selectedFromDate.isEmpty
                                        ? 'From Date'
                                        : DateFormat('dd MMM yyyy').format(
                                          DateTime.parse(_selectedFromDate),
                                        ),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color:
                                          _selectedFromDate.isEmpty
                                              ? _kSubtext
                                              : _kInk,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        size: 16,
                        color: _kSubtext,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _showDatePicker(false),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: _kBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _kBorder),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.event_rounded,
                                  size: 15,
                                  color: _kPrimary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _selectedToDate.isEmpty
                                        ? 'To Date'
                                        : DateFormat('dd MMM yyyy').format(
                                          DateTime.parse(_selectedToDate),
                                        ),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color:
                                          _selectedToDate.isEmpty
                                              ? _kSubtext
                                              : _kInk,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],

                // Quantity Layout
                if (_showQuantityLayout) ...[
                  const Text(
                    'PACKETS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _kSubtext,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: _kPrimary.withOpacity(0.07),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _kPrimary.withOpacity(0.22)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Computed Qty',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _kPrimary,
                          ),
                        ),
                        Text(
                          _dlgFmt(
                            (_dlgPacketQ * 0.25) +
                                (_dlgPacketH * 0.5) +
                                (_dlgPacketF * 1.0),
                          ),
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: _kPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _kBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        _StepperRow(
                          label: '¼ Ltr  (0.25)',
                          value: _dlgPacketQ,
                          fmtVal: _dlgFmt,
                          onDecrement:
                              _dlgPacketQ > 0 ? () => _dlgStep('q', -1) : null,
                          onIncrement: () => _dlgStep('q', 1),
                        ),
                        const SizedBox(height: 12),
                        _StepperRow(
                          label: '½ Ltr  (0.5)',
                          value: _dlgPacketH,
                          fmtVal: _dlgFmt,
                          onDecrement:
                              _dlgPacketH > 0 ? () => _dlgStep('h', -1) : null,
                          onIncrement: () => _dlgStep('h', 1),
                        ),
                        const SizedBox(height: 12),
                        _StepperRow(
                          label: '1 Ltr',
                          value: _dlgPacketF,
                          fmtVal: _dlgFmt,
                          onDecrement:
                              _dlgPacketF > 0 ? () => _dlgStep('f', -1) : null,
                          onIncrement: () => _dlgStep('f', 1),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),

        // ── Error banner (shown inside modal, above footer) ──────────────
        if (_submitError != null)
          Container(
            margin: const EdgeInsets.fromLTRB(18, 0, 18, 0),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: _kDanger.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _kDanger.withOpacity(0.35)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 16,
                  color: _kDanger,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _submitError!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: _kDanger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => setState(() => _submitError = null),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: _kDanger,
                  ),
                ),
              ],
            ),
          ),

        // ── Footer actions ───────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: _kBorder)),
          ),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed:
                      _isSubmitting ? null : () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _kSubtext,
                    side: const BorderSide(color: _kBorder),
                    padding: const EdgeInsets.symmetric(vertical: 13),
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
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _submitChangeLog,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kPrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child:
                      _isSubmitting
                          ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                          : const Text(
                            'Submit',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: _kSubtext,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              color: _kInk,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      backgroundColor: _kWhite,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 420,
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              // Slide direction depends on which page is entering:
              // page 1 (details) slides in from the right; page 0 (list)
              // slides back in from the left.
              final isDetails = (child.key == const ValueKey('details_page'));
              final beginOffset =
                  isDetails ? const Offset(0.18, 0) : const Offset(-0.18, 0);
              return SlideTransition(
                position: Tween<Offset>(
                  begin: beginOffset,
                  end: Offset.zero,
                ).animate(animation),
                child: FadeTransition(opacity: animation, child: child),
              );
            },
            layoutBuilder: (currentChild, previousChildren) {
              return Stack(
                alignment: Alignment.topCenter,
                children: [
                  ...previousChildren,
                  if (currentChild != null) currentChild,
                ],
              );
            },
            child: _page == 0 ? _buildActionListPage() : _buildDetailsPage(),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHARED STEPPER WIDGETS (reused from change_log_screen.dart)
// ─────────────────────────────────────────────────────────────────────────────

class _StepperRow extends StatelessWidget {
  final String label;
  final double value;
  final String Function(double) fmtVal;
  final VoidCallback? onDecrement;
  final VoidCallback onIncrement;

  const _StepperRow({
    required this.label,
    required this.value,
    required this.fmtVal,
    required this.onDecrement,
    required this.onIncrement,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _kInk,
            ),
          ),
        ),
        _StepBtn(
          icon: Icons.remove_rounded,
          onTap: onDecrement,
          active: onDecrement != null,
        ),
        Container(
          width: 56,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: _kBg,
            border: Border.all(color: _kBorder),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            fmtVal(value),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
          ),
        ),
        _StepBtn(icon: Icons.add_rounded, onTap: onIncrement, active: true),
      ],
    );
  }
}

class _StepBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final bool active;

  const _StepBtn({
    required this.icon,
    required this.onTap,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 6),
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: active ? _kPrimary : _kBorder,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 18, color: active ? _kWhite : _kSubtext),
      ),
    );
  }
}
