// lib/screens/PreOrders/preorder_customer_detail_screen.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../mixins/page_analytics_mixin.dart';
import 'preorders_list_screen.dart';

// "YYYY-MM-DD" or "YYYY-MM-DD HH:mm:ss" → "DD MMM YYYY". Top-level so it's
// usable both by the screen's State and by standalone widgets in this file
// (e.g. _PreOrderItemCard) without duplicating the logic.
String _fmtDate(String raw) {
  if (raw.isEmpty) return raw;
  try {
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    final datePart = raw.trim().split(' ').first;
    final parts = datePart.split('-');
    if (parts.length != 3) return raw;
    final month = int.tryParse(parts[1]);
    if (month == null || month < 1 || month > 12) return raw;
    return '${parts[2]} ${months[month - 1]} ${parts[0]}';
  } catch (_) { return raw; }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class PreOrderCustomerDetailScreen extends StatefulWidget {
  // Customer-wise view: one customer, all of their preorder items across
  // products. Original mode -- pass `group`.
  final PreOrderCustomerGroup? group;

  // Product-wise view: one product, every customer currently asking for it.
  // Pass `productGroup` instead of `group` (e.g. tapping the "Preorders"
  // chip on a product card in Requirement Analysis).
  final PreOrderProductGroup? productGroup;

  final Map<String, dynamic>? employee;

  const PreOrderCustomerDetailScreen({
    super.key,
    this.group,
    this.productGroup,
    this.employee,
  }) : assert(group != null || productGroup != null,
  'Either group or productGroup must be provided');

  @override
  State<PreOrderCustomerDetailScreen> createState() => _PreOrderCustomerDetailScreenState();
}

class _PreOrderCustomerDetailScreenState extends State<PreOrderCustomerDetailScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Operations';

  @override
  String getAnalyticsPageName() => 'Preorders Details';

  final ApiService _apiService = ApiService();

  static const Color _white    = Color(0xFFFFFFFF);
  static const Color _ink      = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface  = Color(0xFFF2F4FA);
  static const Color _border   = Color(0xFFE4E8F0);
  static const Color _accent   = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _success  = Color(0xFF10B981);
  static const Color _danger   = Color(0xFFEF4444);
  static const Color _warning  = Color(0xFFF59E0B);

  late List<PreOrderItem> _items;
  // Product-view only: item.id -> the customer (contact info) who asked for
  // it, so each item card can show/call/WhatsApp that specific customer.
  final Map<int, PreOrderCustomerGroup> _itemOwner = {};
  final Set<int> _approving = {}; // item.id currently being approved
  final Set<int> _placingOrder = {}; // item.id currently being placed

  bool get _isProductView => widget.productGroup != null;

  @override
  void initState() {
    super.initState();
    if (_isProductView) {
      final customers = widget.productGroup!.customers;
      final flattened = <PreOrderItem>[];
      for (final c in customers) {
        for (final item in c.items) {
          flattened.add(item);
          _itemOwner[item.id] = c;
        }
      }
      _items = flattened;
    } else {
      _items = List.of(widget.group!.items);
    }
  }

  String get _employeeId => widget.employee?['employee_id']?.toString() ?? '';
  String get _employeeName =>
      widget.employee?['name']?.toString() ??
          widget.employee?['employee_name']?.toString() ??
          'User';

  // ── API: approve a single preorder item ─────────────────────────────────
  Future<void> _approveItem(PreOrderItem item) async {
    if (_approving.contains(item.id)) return;
    setState(() => _approving.add(item.id));
    HapticFeedback.mediumImpact();

    try {
      final res = await _apiService.callApi(
        requestTag: 'approve_preorder',
        vcon: {
          'preorder_id'     : item.preorderId,
          'approved_by_id'  : _employeeId,
          'approved_by_name': _employeeName,
        },
        requireAuth: true,
      );

      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Failed to approve');
      }

      if (!mounted) return;
      setState(() {
        final i = _items.indexWhere((e) => e.id == item.id);
        if (i != -1) {
          _items[i] = _items[i].copyWith(
            isApproved: true,
            status: 'Approved',
            statusLabel: 'Approved',
            approvedByName: _employeeName,
          );
        }
        _approving.remove(item.id);
      });
      _showToast(_isProductView
          ? 'Approved for ${_itemOwner[item.id]?.userName ?? item.userName}'
          : 'Approved ${item.productName}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _approving.remove(item.id));
      _showToast(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  // Pulls the real backend message out of whatever callApi() throws.
  // Mirrors _extractErrorMessage in place_order_screen.dart.
  String _extractErrorMessage(Object error) {
    final raw = error.toString().replaceFirst('Exception: ', '');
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
        // Not valid JSON -- fall through to raw text below.
      }
    }
    return raw;
  }

  // Same visual pattern as Place Order's "Unable to Place Order" dialog.
  void _showPlaceOrderError(String message) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              width: 36, height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: _danger.withOpacity(0.1), shape: BoxShape.circle),
              child: const Icon(Icons.error_outline_rounded, color: _danger, size: 20),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('Unable to Place Order', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _ink)),
            ),
          ],
        ),
        content: Text(message, style: const TextStyle(fontSize: 14, color: _inkLight, height: 1.4)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK', style: TextStyle(color: _accent, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  void _showToast(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        backgroundColor: isError ? _danger : _success,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
    );
  }

  Future<void> _confirmApprove(PreOrderItem item) async {
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ApproveSheet(item: item),
    );
    if (confirmed == true) _approveItem(item);
  }

  // ── API: place a preorder (stock/price validated) ───────────────────────
  // Mirrors sendConfirmationRequest / sendSubscriptionConfirmationRequest in
  // preorder_crm.php -- same 'place_preorder' request, same vcon shape.
  Future<void> _placePreorder(PreOrderItem item, Map<String, dynamic> orderData) async {
    if (_placingOrder.contains(item.id)) return;
    setState(() => _placingOrder.add(item.id));
    HapticFeedback.mediumImpact();

    final isSubscription = item.type == 'Subscription';
    final vcon = <String, dynamic>{
      'preorder_id': item.preorderId,
      'order_qty': orderData['order_qty'],
      'added_staff_id': _employeeId,
      'added_staff_name': _employeeName,
      if (isSubscription) ...{
        'order_interval_id': orderData['order_interval_id'],
        'order_interval_name': orderData['order_interval_name'],
        'modify_noon': orderData['modify_noon'],
      } else ...{
        'spu_id': item.priceDetails.spuId,
        'modify_date': orderData['modify_date'],
        'slot_id': orderData['slot_id'],
        'slot_name': orderData['slot_name'],
      },
    };

    try {
      final res = await _apiService.callApi(
        requestTag: 'place_preorder',
        vcon: vcon,
        requireAuth: true,
      );

      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Failed to place preorder');
      }

      if (!mounted) return;
      setState(() {
        final i = _items.indexWhere((e) => e.id == item.id);
        if (i != -1) {
          _items[i] = _items[i].copyWith(
            isOrderCompleted: true,
            statusLabel: 'Completed',
          );
        }
        _placingOrder.remove(item.id);
      });
      _showOrderSuccessSheet(item, isSubscription: isSubscription);
    } catch (e) {
      if (!mounted) return;
      setState(() => _placingOrder.remove(item.id));
      _showPlaceOrderError(_extractErrorMessage(e));
    }
  }

  // ── Success confirmation sheet shown right after an order is placed ──────
  // Styled like the Place Order sheet -- a friendly "thank you" confirmation
  // instead of just a snackbar.
  void _showOrderSuccessSheet(PreOrderItem item, {required bool isSubscription}) {
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _OrderSuccessSheet(item: item, isSubscription: isSubscription),
    );
  }

  Future<void> _confirmPlaceOrder(PreOrderItem item) async {
    if (!item.validation.isFulfillable) {
      _showToast(
        item.validation.validationMessage.isNotEmpty
            ? item.validation.validationMessage
            : 'Not fulfillable right now',
        isError: true,
      );
      return;
    }
    final orderData = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _PlaceOrderSheet(item: item),
    );
    if (orderData != null) _placePreorder(item, orderData);
  }

  // ── API: silently log that a call was made (fire-and-forget) ────────────
  // No confirmation, no error surfaced to the user -- just a timestamp.
  // Backend: log_preorder_call.php (see preorder_crm.php call conventions).
  void _logCall(String mobileNumber, {String? preorderId, String? userId}) {
    if (mobileNumber.isEmpty) return;
    _apiService.callApi(
      requestTag: 'log_preorder_call',
      vcon: {
        'user_id': userId ?? widget.group?.userId ?? '',
        'mobile_number': mobileNumber,
        'preorder_id': preorderId,
        'call_type': 'outgoing',
      },
      requireAuth: true,
    ).catchError((_) {
      // Silent by design -- a failed call log should never interrupt the UI.
      return <String, dynamic>{};
    });
  }

  Future<void> _launchTel(String number, {String? userId}) async {
    if (number.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: number);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
      _logCall(number, userId: userId);
    }
  }

  Future<void> _launchSms(String number) async {
    if (number.isEmpty) return;
    final uri = Uri(scheme: 'sms', path: number);
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _launchWhatsApp(String number) async {
    if (number.isEmpty) return;
    final cleaned = number.replaceAll(RegExp(r'[^0-9]'), '');
    final full = cleaned.startsWith('91') ? cleaned : '91$cleaned';
    final uri = Uri.parse('https://wa.me/$full');
    if (await canLaunchUrl(uri)) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _launchMaps([String? latLong]) async {
    final ll = latLong ?? widget.group?.latLong ?? '';
    if (ll.isEmpty) {
      _showToast('No location available', isError: true);
      return;
    }
    final parts = ll.split(',');
    final lat = parts.isNotEmpty ? parts[0].trim() : '';
    final lng = parts.length > 1 ? parts[1].trim() : '';
    final nativeUri = Uri.parse('geo:$lat,$lng?q=$lat,$lng');
    final webUri    = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    try {
      await launchUrl(nativeUri, mode: LaunchMode.externalApplication);
    } catch (_) {
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
    }
  }

  // (date formatting is handled by the top-level _fmtDate helper above)

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: _buildAppBar(),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildOrderHeader(),
                    const SizedBox(height: 16),
                    _buildInfoCard(),
                    const SizedBox(height: 16),
                    _buildItemsSection(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    final subtitle = _isProductView
        ? '${widget.productGroup!.customersCount} customer${widget.productGroup!.customersCount == 1 ? '' : 's'} requesting'
        : widget.group!.userName;

    return AppBar(
      backgroundColor: _white,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
        onPressed: () { HapticFeedback.lightImpact(); Navigator.pop(context); },
        padding: EdgeInsets.zero,
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _isProductView ? widget.productGroup!.productName : 'PreOrder Detail',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _ink),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, color: _inkLight, fontWeight: FontWeight.w500),
          ),
        ],
      ),
      // Contact/maps actions only make sense for a single customer -- in
      // product view each item card carries its own customer's actions instead.
      actions: _isProductView ? const [] : [
        if (widget.group!.mobileNumber.isNotEmpty)
          IconButton(
            tooltip: 'Call',
            icon: const Icon(Icons.call_rounded, color: _accent, size: 22),
            onPressed: () => _launchTel(widget.group!.mobileNumber, userId: widget.group!.userId),
          ),
        if (widget.group!.mobileNumber.isNotEmpty)
          IconButton(
            tooltip: 'SMS',
            icon: const Icon(Icons.sms_rounded, color: _success, size: 22),
            onPressed: () => _launchSms(widget.group!.mobileNumber),
          ),
        if (widget.group!.mobileNumber.isNotEmpty)
          IconButton(
            tooltip: 'WhatsApp',
            icon: SizedBox(
              width: 24,
              height: 24,
              child: CustomPaint(painter: _WhatsAppIconPainter()),
            ),
            onPressed: () => _launchWhatsApp(widget.group!.mobileNumber),
          ),
        if (widget.group!.latLong.isNotEmpty)
          IconButton(
            tooltip: 'Open in Maps',
            icon: const Icon(Icons.location_on_rounded, color: _danger, size: 22),
            onPressed: () => _launchMaps(),
          ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: _border),
      ),
    );
  }

  /// Last 8 characters of the user_id (e.g. "TFMU_00003228" → "00003228")
  static String _shortId(String id) =>
      id.length > 8 ? id.substring(id.length - 8) : id;

  // ── Gradient header card: customer + items/waiting/approved/completed stats ─
  // (mirrors LiveOrderDetailScreen._buildOrderHeader)
  Widget _buildOrderHeader() {
    final pending   = _items.where((i) => !i.isApproved && !i.isOrderCompleted).length;
    final approved  = _items.where((i) => i.isApproved && !i.isOrderCompleted).length;
    final completed = _items.where((i) => i.isOrderCompleted).length;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_accent, _accentDeep],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32, height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  _isProductView ? Icons.inventory_2_rounded : Icons.person_rounded,
                  color: _white,
                  size: 17,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isProductView ? widget.productGroup!.productName : widget.group!.userName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _white),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _isProductView
                            ? '${widget.productGroup!.customersCount} customers'
                            : _shortId(widget.group!.userId),
                        style: const TextStyle(fontSize: 11.5, color: _white, fontWeight: FontWeight.w700, fontFamily: 'monospace'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(height: 1, color: Colors.white.withOpacity(0.18)),
          const SizedBox(height: 10),
          Row(
            children: [
              _headerStat(Icons.inventory_2_rounded, '${_items.length}', 'Items'),
              _headerStatDivider(),
              _headerStat(Icons.hourglass_top_rounded, '$pending', 'Waiting'),
              _headerStatDivider(),
              _headerStat(Icons.thumb_up_rounded, '$approved', 'Approved'),
              _headerStatDivider(),
              _headerStat(Icons.local_shipping_rounded, '$completed', 'Completed'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerStatDivider() => Container(
    width: 1,
    height: 26,
    color: Colors.white.withOpacity(0.18),
  );

  Widget _headerStat(IconData icon, String value, String label) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: Colors.white70),
          const SizedBox(height: 3),
          Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _white)),
          Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Colors.white70)),
        ],
      ),
    );
  }

  // ── Info card: "Order Info" (customer view) or "Product Info" (product view) ─
  // (mirrors LiveOrderDetailScreen._buildInfoCard)
  Widget _buildInfoCard() {
    if (_isProductView) {
      final p = widget.productGroup!;
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Product Info', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _ink)),
            const SizedBox(height: 12),
            _infoRow(Icons.inventory_2_rounded, 'Product', p.productName),
            _infoRow(Icons.category_rounded, 'Category', p.productCategoryName),
            _infoRow(Icons.people_rounded, 'Customers', '${p.customersCount}'),
            _infoRow(Icons.shopping_bag_outlined, 'Total Requested Qty',
                p.totalQty.toStringAsFixed(p.totalQty % 1 == 0 ? 0 : 2)),
          ],
        ),
      );
    }

    final g = widget.group!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Order Info', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _ink)),
          const SizedBox(height: 12),
          _infoRow(Icons.person_rounded, 'Customer', g.userName),
          _infoRow(Icons.phone_rounded, 'Mobile', g.mobileNumber + (g.alterMobileNumber.isNotEmpty ? ' / ${g.alterMobileNumber}' : '')),
          _infoRow(Icons.location_on_rounded, 'Address', g.fullAddress),
          if (g.clusterName.isNotEmpty)
            _infoRow(Icons.people_rounded, 'Cluster', g.clusterName),
          _infoRow(Icons.access_time_rounded, 'First Order', _fmtDate(g.firstOrderPlacedDate)),
        ],
      ),
    );
  }

  // Label column is a fixed width so every row's value starts at the same
  // x-position (previously: Spacer + Flexible each grabbed 50% of the
  // leftover space, so the split point — and the value's alignment —
  // shifted with every label's natural width, giving a ragged column).
  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: _inkLight),
          const SizedBox(width: 8),
          SizedBox(
            width: 108,
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: _inkLight, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5, color: _ink, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  // ── Order Items section header + list (mirrors _buildItemsSection) ───────
  Widget _buildItemsSection() {
    final pendingCount = _items.where((i) => !i.isApproved).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              _isProductView ? 'Customer Requests' : 'PreOrder Items',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _ink),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: (pendingCount > 0 ? _warning : _success).withOpacity(0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                pendingCount > 0 ? '$pendingCount waiting' : 'All approved',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: pendingCount > 0 ? _warning : _success),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...List.generate(_items.length, (i) {
          final item = _items[i];
          final owner = _itemOwner[item.id]; // null in customer view
          return Padding(
            padding: EdgeInsets.only(bottom: i == _items.length - 1 ? 0 : 10),
            child: _PreOrderItemCard(
              item: item,
              isApproving: _approving.contains(item.id),
              isPlacingOrder: _placingOrder.contains(item.id),
              onApprove: () => _confirmApprove(item),
              onPlaceOrder: () => _confirmPlaceOrder(item),
              customerName: owner?.userName,
              customerMobile: owner?.mobileNumber,
              onCall: (owner != null && owner.mobileNumber.isNotEmpty)
                  ? () => _launchTel(owner.mobileNumber, userId: owner.userId)
                  : null,
              onSms: (owner != null && owner.mobileNumber.isNotEmpty)
                  ? () => _launchSms(owner.mobileNumber)
                  : null,
              onWhatsApp: (owner != null && owner.mobileNumber.isNotEmpty)
                  ? () => _launchWhatsApp(owner.mobileNumber)
                  : null,
              onMaps: (owner != null && owner.latLong.isNotEmpty)
                  ? () => _launchMaps(owner.latLong)
                  : null,
            ),
          );
        }),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ITEM CARD
// ─────────────────────────────────────────────────────────────────────────────
class _PreOrderItemCard extends StatelessWidget {
  final PreOrderItem item;
  final bool isApproving;
  final bool isPlacingOrder;
  final VoidCallback onApprove;
  final VoidCallback onPlaceOrder;

  // Product-view only: the customer who asked for this specific item, plus
  // quick-contact callbacks. All null in customer view (single-customer
  // contact already lives in the AppBar there).
  final String? customerName;
  final String? customerMobile;
  final VoidCallback? onCall;
  final VoidCallback? onSms;
  final VoidCallback? onWhatsApp;
  final VoidCallback? onMaps;

  static const Color _white    = Color(0xFFFFFFFF);
  static const Color _ink      = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border   = Color(0xFFE4E8F0);
  static const Color _accent   = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _success  = Color(0xFF10B981);
  static const Color _warning  = Color(0xFFF59E0B);
  static const Color _danger   = Color(0xFFEF4444);

  bool get _showCustomerStrip => customerName != null && customerName!.isNotEmpty;

  const _PreOrderItemCard({
    required this.item,
    required this.isApproving,
    required this.isPlacingOrder,
    required this.onApprove,
    required this.onPlaceOrder,
    this.customerName,
    this.customerMobile,
    this.onCall,
    this.onSms,
    this.onWhatsApp,
    this.onMaps,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = item.isOrderCompleted
        ? _accentDeep
        : (item.isApproved ? _success : _warning);
    final statusText = item.isOrderCompleted
        ? 'Completed'
        : (item.isApproved ? 'Approved' : 'Waiting');

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(color: statusColor.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_showCustomerStrip) ...[
            _buildCustomerStrip(),
            const SizedBox(height: 10),
            Container(height: 1, color: _border),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: Text(
                  item.productName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: _ink),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: (item.isApproved && (item.approvedByName?.isNotEmpty ?? false))
                    ? () => _showApprovedBy(context, item)
                    : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: statusColor.withOpacity(0.12), borderRadius: BorderRadius.circular(8)),
                  child: Text(
                    statusText,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: statusColor),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  item.productCategoryName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: _inkLight),
                ),
              ),
              const SizedBox(width: 8),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 10,
                runSpacing: 4,
                children: [
                  _infoBit(Icons.shopping_bag_outlined, item.requestedQty.toStringAsFixed(item.requestedQty % 1 == 0 ? 0 : 2)),
                  _infoBit(Icons.event_available_rounded, 'Delivery ${_fmtDate(item.maxDeliveryDate)}'),
                  if (item.noon.isNotEmpty) _infoBit(Icons.schedule_rounded, item.noon),
                ],
              ),
            ],
          ),
          if (!item.isApproved) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: GestureDetector(
                onTap: isApproving ? null : onApprove,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [_accent, _accentDeep]),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: isApproving
                        ? const SizedBox(
                      width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation(_white)),
                    )
                        : const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle_outline_rounded, color: _white, size: 17),
                        SizedBox(width: 6),
                        Text('Approve', style: TextStyle(color: _white, fontSize: 13.5, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ] else if (!item.isOrderCompleted) ...[
            // Approved but not yet placed -- gated by stock + active price,
            // same rule as the Confirm button in preorder_crm.php. The
            // reason/status now lives inside the button itself instead of
            // a separate chip above it.
            const SizedBox(height: 10),
            _buildPlaceOrderButton(),
          ],
        ],
      ),
    );
  }

  Widget _buildPlaceOrderButton() {
    final ok = item.validation.isFulfillable;
    final subtitle = item.validation.validationMessage.isNotEmpty
        ? item.validation.validationMessage
        : (ok ? 'Stock & price OK — confirm with customer' : 'Missing stock and active price');

    return SizedBox(
      width: double.infinity,
      child: GestureDetector(
        onTap: (isPlacingOrder || !ok) ? null : onPlaceOrder,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            gradient: ok ? const LinearGradient(colors: [_success, Color(0xFF059669)]) : null,
            color: ok ? null : const Color(0xFFE4E8F0),
            borderRadius: BorderRadius.circular(12),
          ),
          child: isPlacingOrder
              ? const Center(
            child: SizedBox(
              width: 18, height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation(_white)),
            ),
          )
              : ok
          // Ready state keeps title + subtitle -- there's a real message worth
          // separating out ("Stock & price OK — confirm with customer").
              ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.local_shipping_rounded, color: _white, size: 16),
                  SizedBox(width: 6),
                  Text('Ready to Place', style: TextStyle(color: _white, fontSize: 13.5, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.white.withOpacity(0.9), fontSize: 10.5, fontWeight: FontWeight.w600),
              ),
            ],
          )
          // Unavailable state: single row, reason folded in next to the label.
              : Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.block_rounded, color: _inkLight, size: 15),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Unavailable — $subtitle',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _inkLight, fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoBit(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: _inkLight),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 11.5, color: _inkLight, fontWeight: FontWeight.w600)),
      ],
    );
  }

  // ── Customer strip (product view only) — who asked for this item, with
  // quick call/SMS/WhatsApp/maps actions scoped to that one customer. ───────
  Widget _buildCustomerStrip() {
    return Row(
      children: [
        Container(
          width: 26, height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: _accent.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
          child: Text(
            customerName!.trim().isNotEmpty ? customerName!.trim()[0].toUpperCase() : '?',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _accent),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                customerName!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _ink),
              ),
              if (customerMobile != null && customerMobile!.isNotEmpty)
                Text(
                  customerMobile!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: _inkLight, fontWeight: FontWeight.w500),
                ),
            ],
          ),
        ),
        if (onCall != null)
          _contactIconButton(Icons.call_rounded, _accent, onCall!),
        if (onSms != null)
          _contactIconButton(Icons.sms_rounded, _success, onSms!),
        if (onWhatsApp != null)
          _contactIconButton(Icons.chat_bubble_rounded, const Color(0xFF25D366), onWhatsApp!),
        if (onMaps != null)
          _contactIconButton(Icons.location_on_rounded, _danger, onMaps!),
      ],
    );
  }

  Widget _contactIconButton(IconData icon, Color color, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 28, height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color.withOpacity(0.1), shape: BoxShape.circle),
          child: Icon(icon, size: 14, color: color),
        ),
      ),
    );
  }

  // Shown on tapping the Approved/Completed badge instead of a permanent
  // "Approved by X" line taking up space on every card.
  void _showApprovedBy(BuildContext context, PreOrderItem item) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: _white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 34, height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: _success.withOpacity(0.12), shape: BoxShape.circle),
                child: const Icon(Icons.check_circle_rounded, color: _success, size: 18),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Approved by', style: TextStyle(fontSize: 11.5, color: _inkLight, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(item.approvedByName ?? '', style: const TextStyle(fontSize: 14, color: _ink, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

}

// ─────────────────────────────────────────────────────────────────────────────
// APPROVE CONFIRMATION SHEET
// ─────────────────────────────────────────────────────────────────────────────
class _ApproveSheet extends StatelessWidget {
  final PreOrderItem item;

  static const Color _white    = Color(0xFFFFFFFF);
  static const Color _ink      = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border   = Color(0xFFE4E8F0);
  static const Color _accent   = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);

  const _ApproveSheet({required this.item});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(20)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Approve pre-order?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _ink)),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(color: const Color(0xFFF2F4FA), borderRadius: BorderRadius.circular(12), border: Border.all(color: _border)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header row
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('PRODUCT', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: _inkLight.withOpacity(0.8), letterSpacing: 0.4)),
                        ),
                        Text('QTY', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: _inkLight.withOpacity(0.8), letterSpacing: 0.4)),
                      ],
                    ),
                  ),
                  Container(height: 1, color: _border),
                  // Data row
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(item.productName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _ink)),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          item.requestedQty.toStringAsFixed(item.requestedQty % 1 == 0 ? 0 : 2),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _ink),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      side: const BorderSide(color: _border),
                    ),
                    child: const Text('Cancel', style: TextStyle(color: _ink, fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accentDeep,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    child: const Text('Approve', style: TextStyle(color: _white, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ORDER SUCCESS SHEET -- friendly "thank you" confirmation shown right after
// an order is placed, styled to match the Place Order sheet above.
// ─────────────────────────────────────────────────────────────────────────────
class _OrderSuccessSheet extends StatelessWidget {
  final PreOrderItem item;
  final bool isSubscription;

  static const Color _white    = Color(0xFFFFFFFF);
  static const Color _ink      = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border   = Color(0xFFE4E8F0);
  static const Color _success  = Color(0xFF10B981);

  const _OrderSuccessSheet({required this.item, required this.isSubscription});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
        decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(20)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 64, height: 64,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: _success.withOpacity(0.12), shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, color: _success, size: 36),
            ),
            const SizedBox(height: 16),
            Text(
              isSubscription ? 'Subscription Confirmed! 🎉' : 'Order Placed! 🎉',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _ink),
            ),
            const SizedBox(height: 6),
            Text(
              isSubscription
                  ? 'The subscription is confirmed and\nbeing processed.'
                  : 'The order is confirmed and\nbeing processed.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, color: _inkLight, fontWeight: FontWeight.w500, height: 1.4),
            ),
            const SizedBox(height: 16),
            const Text('Preorder ID', style: TextStyle(fontSize: 12.5, color: _inkLight, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: const Color(0xFFF2F4FA), borderRadius: BorderRadius.circular(10)),
              child: Text(
                item.preorderId,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _ink, fontFamily: 'monospace'),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _success,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                child: const Text('Great, thanks!', style: TextStyle(color: _white, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PLACE ORDER SHEET (stock/price validated confirm)
// Mirrors preorder_crm.php's confirmOrderModal: regular orders pick a
// delivery day + slot sourced from quick_store_details; subscriptions pick
// an order interval + noon (AM/PM). Only shown when validation.isFulfillable.
// ─────────────────────────────────────────────────────────────────────────────
class _PlaceOrderSheet extends StatefulWidget {
  final PreOrderItem item;

  const _PlaceOrderSheet({required this.item});

  @override
  State<_PlaceOrderSheet> createState() => _PlaceOrderSheetState();
}

class _PlaceOrderSheetState extends State<_PlaceOrderSheet> {
  static const Color _white      = Color(0xFFFFFFFF);
  static const Color _ink        = Color(0xFF111318);
  static const Color _inkLight   = Color(0xFF6B7280);
  static const Color _border     = Color(0xFFE4E8F0);
  static const Color _accentDeep = Color(0xFF6C4EFF);

  // Fixed interval list — matches loadOrderIntervals() in preorder_crm.php.
  static const List<Map<String, String>> _intervals = [
    {'id': 'OIID_0000001', 'name': 'Daily'},
    {'id': 'OIID_0000002', 'name': 'Alternator'},
    {'id': 'OIID_0000003', 'name': 'Weekly'},
    {'id': 'OIID_0000004', 'name': 'Monthly'},
  ];

  late final TextEditingController _qtyController;
  bool get isSubscription => widget.item.type == 'Subscription';

  // Regular order state
  String? _selectedDay;
  String? _selectedDate;
  String? _selectedSlotId;
  String? _selectedSlotName;

  // Subscription state
  String? _selectedIntervalId;
  String? _selectedIntervalName;
  String? _selectedNoon;

  @override
  void initState() {
    super.initState();
    final qty = widget.item.requestedQty;
    _qtyController = TextEditingController(text: qty.toStringAsFixed(qty % 1 == 0 ? 0 : 2));
    _qtyController.addListener(() => setState(() {}));

    if (isSubscription) {
      if (widget.item.noon == 'AM' || widget.item.noon == 'PM') _selectedNoon = widget.item.noon;
    } else {
      final entries = _sortedDayDateEntries();
      if (entries.isNotEmpty) {
        _selectedDay = entries.first.key;
        _selectedDate = entries.first.value;
      }
      final slots = widget.item.quickStoreDetails.slots;
      if (slots.isNotEmpty) {
        _selectedSlotId = slots.first.slotId;
        _selectedSlotName = slots.first.slotName;
      }
    }
  }

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  // Next upcoming date (YYYY-MM-DD) for a weekday name.
  // Mirrors getNextDateForDay() in preorder_crm.php.
  String _nextDateForDay(String dayName) {
    const days = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
    final target = days.indexOf(dayName);
    if (target == -1) return '';
    final today = DateTime.now();
    final todayIndex = today.weekday % 7; // DateTime: Mon=1..Sun=7 -> Sun=0..Sat=6
    var diff = target - todayIndex;
    if (diff < 0) diff += 7;
    final next = today.add(Duration(days: diff));
    return '${next.year.toString().padLeft(4, '0')}-${next.month.toString().padLeft(2, '0')}-${next.day.toString().padLeft(2, '0')}';
  }

  // Available delivery days paired with their next upcoming date, sorted
  // ascending by that date -- e.g. "Fri 17-07" always comes before
  // "Mon 20-07", regardless of the weekday name order they were stored in.
  List<MapEntry<String, String>> _sortedDayDateEntries() {
    final days = widget.item.quickStoreDetails.availableDaysList;
    final entries = days
        .map((d) => MapEntry(d, _nextDateForDay(d)))
        .where((e) => e.value.isNotEmpty)
        .toList();
    entries.sort((a, b) => a.value.compareTo(b.value)); // YYYY-MM-DD sorts chronologically
    return entries;
  }

  bool get _canSubmit {
    final qty = double.tryParse(_qtyController.text) ?? 0;
    if (qty <= 0) return false;
    if (isSubscription) {
      return _selectedIntervalId != null && _selectedNoon != null;
    }
    return _selectedDay != null && _selectedDate != null && _selectedSlotId != null;
  }

  void _submit() {
    final qty = double.tryParse(_qtyController.text) ?? 0;
    if (isSubscription) {
      Navigator.pop(context, {
        'order_qty': qty,
        'order_interval_id': _selectedIntervalId,
        'order_interval_name': _selectedIntervalName,
        'modify_noon': _selectedNoon,
      });
    } else {
      Navigator.pop(context, {
        'order_qty': qty,
        'modify_date': _selectedDate,
        'slot_id': _selectedSlotId,
        'slot_name': _selectedSlotName,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(20)),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Place Order', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _ink)),
                const SizedBox(height: 4),
                Text(item.productName, style: const TextStyle(fontSize: 13.5, color: _inkLight, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text('Preorder ID: ${item.preorderId}', style: const TextStyle(fontSize: 11.5, color: _inkLight)),
                const SizedBox(height: 16),

                _label('Quantity'),
                TextField(
                  controller: _qtyController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: _fieldDecoration(),
                ),
                const SizedBox(height: 14),

                if (isSubscription) ..._buildSubscriptionFields() else ..._buildRegularFields(),

                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          side: const BorderSide(color: _border),
                        ),
                        child: const Text('Cancel', style: TextStyle(color: _ink, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _canSubmit ? _submit : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _accentDeep,
                          disabledBackgroundColor: _border,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                        child: const Text('Confirm', style: TextStyle(color: _white, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: const TextStyle(fontSize: 12.5, color: _inkLight, fontWeight: FontWeight.w700)),
  );

  InputDecoration _fieldDecoration({String? hint}) => InputDecoration(
    hintText: hint,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    filled: true,
    fillColor: const Color(0xFFF2F4FA),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
  );

  List<Widget> _buildRegularFields() {
    // Sorted ascending by actual calendar date -- the nearest upcoming
    // delivery date always appears first, regardless of weekday order.
    final dayEntries = _sortedDayDateEntries();
    final slots = widget.item.quickStoreDetails.slots;

    return [
      _label('Delivery Day'),
      DropdownButtonFormField<String>(
        value: dayEntries.any((e) => e.key == _selectedDay) ? _selectedDay : null,
        items: dayEntries.map((e) => DropdownMenuItem(
          value: e.key,
          child: Text('${e.key} (${e.value.split('-').reversed.join('-')})'),
        )).toList(),
        onChanged: dayEntries.isEmpty ? null : (v) {
          setState(() {
            _selectedDay = v;
            _selectedDate = dayEntries.firstWhere((e) => e.key == v).value;
          });
        },
        decoration: _fieldDecoration(hint: dayEntries.isEmpty ? 'No available days' : 'Select day'),
      ),
      const SizedBox(height: 14),
      _label('Delivery Slot'),
      DropdownButtonFormField<String>(
        value: slots.any((s) => s.slotId == _selectedSlotId) ? _selectedSlotId : null,
        items: slots.map((s) => DropdownMenuItem(
          value: s.slotId,
          child: Text('${s.slotName} (${s.startTime12hr} - ${s.endTime12hr})'),
        )).toList(),
        onChanged: slots.isEmpty ? null : (v) {
          setState(() {
            _selectedSlotId = v;
            _selectedSlotName = slots.firstWhere((s) => s.slotId == v).slotName;
          });
        },
        decoration: _fieldDecoration(hint: slots.isEmpty ? 'No available slots' : 'Select slot'),
      ),
    ];
  }

  List<Widget> _buildSubscriptionFields() {
    return [
      _label('Order Interval'),
      DropdownButtonFormField<String>(
        value: _selectedIntervalId,
        items: _intervals.map((iv) => DropdownMenuItem(
          value: iv['id'],
          child: Text(iv['name']!),
        )).toList(),
        onChanged: (v) {
          setState(() {
            _selectedIntervalId = v;
            _selectedIntervalName = _intervals.firstWhere((iv) => iv['id'] == v)['name'];
          });
        },
        decoration: _fieldDecoration(hint: 'Select interval'),
      ),
      const SizedBox(height: 14),
      _label('Noon'),
      DropdownButtonFormField<String>(
        value: _selectedNoon,
        items: const [
          DropdownMenuItem(value: 'AM', child: Text('AM')),
          DropdownMenuItem(value: 'PM', child: Text('PM')),
        ],
        onChanged: (v) => setState(() => _selectedNoon = v),
        decoration: _fieldDecoration(hint: 'Select'),
      ),
    ];
  }
}
class _WhatsAppIconPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFF25D366);
    canvas.drawCircle(Offset(size.width / 2, size.height / 2), size.width / 2, bg);

    final fg = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.09
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Simplified phone-in-bubble outline
    final path = Path();
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width * 0.28;
    path.addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));
    canvas.drawPath(path, fg..style = PaintingStyle.stroke);

    // Tail
    final tail = Path()
      ..moveTo(cx - r * 0.3, cy + r * 0.85)
      ..lineTo(cx - r * 0.9, cy + r * 1.4)
      ..lineTo(cx + r * 0.2, cy + r * 0.95);
    canvas.drawPath(tail, fg..style = PaintingStyle.fill..color = const Color(0xFF25D366));
    canvas.drawPath(tail, Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.07
      ..strokeJoin = StrokeJoin.round);

    // Phone handset icon inside bubble
    final phone = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.08
      ..strokeCap = StrokeCap.round;
    final phonePath = Path()
      ..moveTo(cx - r * 0.45, cy - r * 0.6)
      ..quadraticBezierTo(cx - r * 0.6, cy - r * 0.1, cx - r * 0.1, cy + r * 0.15)
      ..quadraticBezierTo(cx + r * 0.3, cy + r * 0.5, cx + r * 0.55, cy + r * 0.3);
    canvas.drawPath(phonePath, phone);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}