// lib/screens/PreOrders/preorder_customer_detail_screen.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../mixins/page_analytics_mixin.dart';
import 'preorders_list_screen.dart';
import 'preorder_item_detail_screen.dart';
import 'format_utils.dart';

// "YYYY-MM-DD" or "YYYY-MM-DD HH:mm:ss" → "DD MMM YYYY". Top-level so it's
// usable both by the screen's State and by standalone widgets in this file
// (e.g. _PreOrderItemCard) without duplicating the logic.
String _fmtDate(String raw) {
  if (raw.isEmpty) return raw;
  try {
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
    final datePart = raw.trim().split(' ').first;
    final parts = datePart.split('-');
    if (parts.length != 3) return raw;
    final month = int.tryParse(parts[1]);
    if (month == null || month < 1 || month > 12) return raw;
    return '${parts[2]} ${months[month - 1]} ${parts[0]}';
  } catch (_) {
    return raw;
  }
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

  // Date range / status filters the list was opened with (forwarded from
  // PreOrdersListScreen._detailFilters()). Optional: product view doesn't pass it.
  final Map<String, dynamic>? detailFilters;

  const PreOrderCustomerDetailScreen({
    super.key,
    this.group,
    this.productGroup,
    this.employee,
    this.detailFilters,
  }) : assert(
  group != null || productGroup != null,
  'Either group or productGroup must be provided',
  );

  @override
  State<PreOrderCustomerDetailScreen> createState() =>
      _PreOrderCustomerDetailScreenState();
}

class _PreOrderCustomerDetailScreenState
    extends State<PreOrderCustomerDetailScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Operations';

  @override
  String getAnalyticsPageName() => 'Preorders Details';

  final ApiService _apiService = ApiService();

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);

  late List<PreOrderItem> _items;
  // Product-view only: item.id -> the customer (contact info) who asked for
  // it, so each item card can show/call/WhatsApp that specific customer.
  final Map<int, PreOrderCustomerGroup> _itemOwner = {};
  final Set<int> _approving = {}; // item.id currently being approved
  final Set<int> _placingOrder = {}; // item.id currently being placed

  bool get _isProductView => widget.productGroup != null;

  // Customer view: items are loaded from get_preorder_details.php (the list
  // API only returns counts, so group.items is empty).
  bool _loading = false;
  String _loadError = '';
  String _firstOrderDate = ''; // summary.first_order_placed_date
  int? _summaryApproved; // summary.super_admin.approved_items (server count)

  // ── API: load one customer's items (redir.request = get_preorder_details) ──
  Future<void> _loadItems() async {
    final userId = widget.group?.userId ?? '';
    if (userId.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final vcon = <String, dynamic>{
        'user_id': userId,
        // Same date range / status the list was opened with
        ...?widget.detailFilters,
      };
      final res = await _apiService.callApi(
        requestTag: 'get_preorder_details',
        vcon: vcon,
        requireAuth: true,
      );
      if (!mounted) return;

      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(
          content['message']?.toString() ?? 'Failed to load preorder details',
        );
      }

      final items =
      ((content['items'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => PreOrderItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final summary =
          (content['summary'] as Map?)?.cast<String, dynamic>() ??
              const <String, dynamic>{};

      setState(() {
        _items = items;
        _firstOrderDate = summary['first_order_placed_date']?.toString() ?? '';
        _summaryApproved =
            ((summary['super_admin'] as Map?)?['approved_items'] as num?)
                ?.toInt();
        _loadError = '';
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = _extractErrorMessage(e);
        _loading = false;
      });
    }
  }

  Widget _buildLoadingState() => const Padding(
    padding: EdgeInsets.symmetric(vertical: 48),
    child: Center(
      child: CircularProgressIndicator(strokeWidth: 2.5, color: _accent),
    ),
  );

  Widget _buildLoadError() => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: _white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _border),
    ),
    child: Column(
      children: [
        const Icon(Icons.error_outline_rounded, color: _danger, size: 32),
        const SizedBox(height: 8),
        Text(
          _loadError,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13.5,
            color: _ink,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: () {
            setState(() {
              _loading = true;
              _loadError = '';
            });
            _loadItems();
          },
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Retry'),
        ),
      ],
    ),
  );

  @override
  void initState() {
    super.initState();
    _loadB2OAccess();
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
      _loading = true;
      _loadItems();
    }
  }

  // B2O approval access. Role per business type lives in config.php
  // (B2O_ACCESS: hyviun -> admin, velon -> superadmin) and is checked in
  // ApiService.hasB2OAccess() -- nothing is hardcoded here. The backend must
  // ALSO enforce this -- the UI check alone is not security.
  bool _canApproveB2O = false;

  Future<void> _loadB2OAccess() async {
    final ok = await _apiService.hasB2OAccess();
    if (!mounted) return;
    setState(() => _canApproveB2O = ok);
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
          'preorder_id': item.preorderId,
          'is_approved':
          1, // 1 = Approved, 2 = Rejected (approver is taken from the session)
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
      _showToast(
        _isProductView
            ? 'Approved for ${_itemOwner[item.id]?.userName ?? item.userName}'
            : 'Approved ${item.productName}',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _approving.remove(item.id));
      _showToast(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  // ── API (step 1): reject a preorder item (is_approved = 2) ───────────────
  Future<void> _rejectItem(PreOrderItem item, String reason) async {
    if (_approving.contains(item.id)) return;
    setState(() => _approving.add(item.id));
    HapticFeedback.mediumImpact();

    try {
      final res = await _apiService.callApi(
        requestTag: 'approve_preorder',
        vcon: {
          'preorder_id': item.preorderId,
          'is_approved': 2,
          'order_rejection_reason': reason,
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Failed to reject');
      }

      if (!mounted) return;
      setState(() {
        final i = _items.indexWhere((e) => e.id == item.id);
        if (i != -1) {
          _items[i] = _items[i].copyWith(
            isRejected: true,
            status: 'Rejected',
            statusLabel: 'Rejected',
            orderRejectionReason: reason,
            rejectedByName: _employeeName,
          );
        }
        _approving.remove(item.id);
      });
      _showToast('Rejected ${item.productName}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _approving.remove(item.id));
      _showToast(_extractErrorMessage(e), isError: true);
    }
  }

  // ── API (step 2): raise the approved preorder for Super Admin approval ───
  Future<void> _raiseApproval(
      PreOrderItem item,
      Map<String, dynamic> data,
      ) async {
    if (!_canApproveB2O) {
      _showToast('You do not have access to do this', isError: true);
      return;
    }
    if (_placingOrder.contains(item.id)) return;
    setState(() => _placingOrder.add(item.id));
    HapticFeedback.mediumImpact();

    try {
      final res = await _apiService.callApi(
        requestTag: 'approve_preorder',
        vcon: {
          'preorder_id': item.preorderId,
          'action': 'raise_super_admin_approval',
          'reason': data['reason'],
          'date': data['modify_date'],
          'slot_id': data['slot_id'],
          'slot_name': data['slot_name'],
          'final_price': data['final_price'],
          'final_referral_id': data['spu_id'],
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(
          content['message']?.toString() ?? 'Failed to send for approval',
        );
      }

      if (!mounted) return;
      setState(() {
        final i = _items.indexWhere((e) => e.id == item.id);
        if (i != -1) {
          _items[i] = _items[i].copyWith(
            isRaised: true,
            superAdminStatus: 'Pending',
            raiseReason: data['reason']?.toString() ?? '',
            raisedDate: data['modify_date']?.toString() ?? '',
            raisedSlotId: data['slot_id']?.toString() ?? '',
            raisedSlotName: data['slot_name']?.toString() ?? '',
            finalPrice: (data['final_price'] as num?)?.toDouble(),
            finalReferralId: data['spu_id']?.toString() ?? '',
            raisedByName: _employeeName,
          );
        }
        _placingOrder.remove(item.id);
      });
      _showToast('Sent to Super Admin for approval');
    } catch (e) {
      if (!mounted) return;
      setState(() => _placingOrder.remove(item.id));
      _showPlaceOrderError(
        _extractErrorMessage(e),
        title: 'Unable to Send for Approval',
      );
    }
  }

  // ── API (step 3): Super Admin approves (places the order) or rejects ─────
  Future<void> _superAdminDecide(
      PreOrderItem item, {
        required bool approve,
        String reason = '',
      }) async {
    if (_placingOrder.contains(item.id)) return;
    setState(() => _placingOrder.add(item.id));
    HapticFeedback.mediumImpact();

    try {
      final res = await _apiService.callApi(
        requestTag: 'place_preorder',
        vcon: {
          'preorder_id': item.preorderId,
          'super_admin_approval': approve ? 1 : 2,
          if (!approve) 'super_admin_rejection_reason': reason,
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(
          content['message']?.toString() ?? 'Failed to save decision',
        );
      }

      if (!mounted) return;
      setState(() {
        final i = _items.indexWhere((e) => e.id == item.id);
        if (i != -1) {
          _items[i] =
          approve
              ? _items[i].copyWith(
            isOrderCompleted: true,
            statusLabel: 'Completed',
            superAdminStatus: 'Approved',
            superAdminActionByName: _employeeName,
          )
              : _items[i].copyWith(
            superAdminStatus: 'Rejected',
            superAdminRejectionReason: reason,
            superAdminActionByName: _employeeName,
          );
        }
        _placingOrder.remove(item.id);
      });
      if (approve) {
        _showOrderSuccessSheet(
          item,
          isSubscription: false,
          guoruId: _extractGuoruId(content),
        );
      } else {
        _showToast('Rejected. Staff can raise it again.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _placingOrder.remove(item.id));
      _showPlaceOrderError(
        _extractErrorMessage(e),
        title: approve ? 'Unable to Place Order' : 'Unable to Reject',
      );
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
          final content =
          (decoded['content'] is Map) ? decoded['content'] as Map : decoded;
          final metadata =
          (content['metadata'] is Map) ? content['metadata'] as Map : null;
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
  void _showPlaceOrderError(
      String message, {
        String title = 'Unable to Place Order',
      }) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
        backgroundColor: _white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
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
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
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
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'OK',
              style: TextStyle(color: _accent, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  void _showToast(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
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

  Future<void> _confirmReject(PreOrderItem item) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => _ReasonSheet(
        title: 'Reject pre-order?',
        productName: item.productName,
        hint: 'Reason for rejection',
        confirmLabel: 'Reject',
      ),
    );
    if (reason != null && reason.isNotEmpty) _rejectItem(item, reason);
  }

  Future<void> _confirmAdminApprove(PreOrderItem item) async {
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => _ApproveSheet(
        item: item,
        title: 'Approve and confirm order',
        confirmLabel: 'Approve and Confirm',
      ),
    );
    if (confirmed == true) _superAdminDecide(item, approve: true);
  }

  // Tapping any pre-order item card opens the full item-detail page
  // (customer card, order card, live prices, last 10 sales / purchases).
  // The page pops 'approve' / 'reject' (super admin, pending items only) and
  // the existing confirm flows take over.
  Future<void> _openItemDetail(PreOrderItem item) async {
    HapticFeedback.selectionClick();
    final customer = _itemOwner[item.id] ?? widget.group;
    if (customer == null) return;
    final action = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder:
            (_) => PreOrderItemDetailScreen(
          item: item,
          customer: customer,
          api: _apiService,
          isSuperAdmin: _canApproveB2O,
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'approve') {
      _confirmAdminApprove(item);
    } else if (action == 'reject') {
      _confirmAdminReject(item);
    }
  }

  Future<void> _confirmAdminReject(PreOrderItem item) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => _ReasonSheet(
        title: 'Reject this request?',
        productName: item.productName,
        hint: 'Reason for rejection',
        confirmLabel: 'Reject',
      ),
    );
    if (reason != null && reason.isNotEmpty)
      _superAdminDecide(item, approve: false, reason: reason);
  }

  // ── API: place a preorder (stock/price validated) ───────────────────────
  // Mirrors sendConfirmationRequest / sendSubscriptionConfirmationRequest in
  // preorder_crm.php -- same 'place_preorder' request, same vcon shape.
  Future<void> _placePreorder(
      PreOrderItem item,
      Map<String, dynamic> orderData,
      ) async {
    if (_placingOrder.contains(item.id)) return;
    setState(() => _placingOrder.add(item.id));
    HapticFeedback.mediumImpact();

    // Subscriptions skip the Super Admin step and are placed directly.
    // (Regular orders go through _raiseApproval -> _superAdminDecide instead.)
    // The staff member is taken from the session on the server.
    final isSubscription = item.type == 'Subscription';
    final vcon = <String, dynamic>{
      'preorder_id': item.preorderId,
      'order_qty': orderData['order_qty'],
      'order_interval_id': orderData['order_interval_id'],
      'order_interval_name': orderData['order_interval_name'],
      'modify_noon': orderData['modify_noon'],
    };

    try {
      final res = await _apiService.callApi(
        requestTag: 'place_preorder',
        vcon: vcon,
        requireAuth: true,
      );

      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(
          content['message']?.toString() ?? 'Failed to place preorder',
        );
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
      _showOrderSuccessSheet(
        item,
        isSubscription: isSubscription,
        guoruId: _extractGuoruId(content),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _placingOrder.remove(item.id));
      _showPlaceOrderError(_extractErrorMessage(e));
    }
  }

  // ── Success confirmation sheet shown right after an order is placed ──────
  // Styled like the Place Order sheet -- a friendly "thank you" confirmation
  // instead of just a snackbar.
  // Reads the guoru_id of the placed order from the place_preorder response
  // (content.data.order_details.guoru_id, falling back to metadata.guoru_id).
  String _extractGuoruId(Map<String, dynamic> content) {
    final data = content['data'];
    final details = data is Map ? data['order_details'] : null;
    final meta = content['metadata'];
    final id =
        (details is Map ? details['guoru_id'] : null) ??
            (meta is Map ? meta['guoru_id'] : null);
    return id?.toString().trim() ?? '';
  }

  void _showOrderSuccessSheet(
      PreOrderItem item, {
        required bool isSubscription,
        String guoruId = '',
      }) {
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => _OrderSuccessSheet(
        item: item,
        isSubscription: isSubscription,
        guoruId: guoruId,
      ),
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
    if (orderData == null) return;
    if (item.type == 'Subscription') {
      _placePreorder(item, orderData);
    } else {
      _raiseApproval(item, orderData); // step 2: send to Super Admin
    }
  }

  // ── API: silently log that a call was made (fire-and-forget) ────────────
  // No confirmation, no error surfaced to the user -- just a timestamp.
  // Backend: log_preorder_call.php (see preorder_crm.php call conventions).
  void _logCall(String mobileNumber, {String? preorderId, String? userId}) {
    if (mobileNumber.isEmpty) return;
    _apiService
        .callApi(
      requestTag: 'log_preorder_call',
      vcon: {
        'user_id': userId ?? widget.group?.userId ?? '',
        'mobile_number': mobileNumber,
        'preorder_id': preorderId,
        'call_type': 'outgoing',
      },
      requireAuth: true,
    )
        .catchError((_) {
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
    if (await canLaunchUrl(uri))
      await launchUrl(uri, mode: LaunchMode.externalApplication);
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
    final webUri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );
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
              child: RefreshIndicator(
                onRefresh: () async {
                  if (!_isProductView) await _loadItems();
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildOrderHeader(),
                      const SizedBox(height: 16),
                      _buildInfoCard(),
                      const SizedBox(height: 16),
                      if (_loading)
                        _buildLoadingState()
                      else if (_loadError.isNotEmpty)
                        _buildLoadError()
                      else
                        _buildItemsSection(),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    final subtitle =
    _isProductView
        ? '${widget.productGroup!.customersCount} customer${widget.productGroup!.customersCount == 1 ? '' : 's'} requesting'
        : widget.group!.userName;

    return AppBar(
      backgroundColor: _white,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
        onPressed: () {
          HapticFeedback.lightImpact();
          Navigator.pop(context);
        },
        padding: EdgeInsets.zero,
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _isProductView
                ? widget.productGroup!.productName
                : 'PreOrder Detail',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              color: _inkLight,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
      // Contact/maps actions only make sense for a single customer -- in
      // product view each item card carries its own customer's actions instead.
      actions:
      _isProductView
          ? const []
          : [
        if (widget.group!.mobileNumber.isNotEmpty)
          IconButton(
            tooltip: 'Call',
            icon: const Icon(
              Icons.call_rounded,
              color: _accent,
              size: 22,
            ),
            onPressed:
                () => _launchTel(
              widget.group!.mobileNumber,
              userId: widget.group!.userId,
            ),
          ),
        if (widget.group!.mobileNumber.isNotEmpty)
          IconButton(
            tooltip: 'SMS',
            icon: const Icon(
              Icons.sms_rounded,
              color: _success,
              size: 22,
            ),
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
            onPressed:
                () => _launchWhatsApp(widget.group!.mobileNumber),
          ),
        if (widget.group!.latLong.isNotEmpty)
          IconButton(
            tooltip: 'Open in Maps',
            icon: const Icon(
              Icons.location_on_rounded,
              color: _danger,
              size: 22,
            ),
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
    final pending =
        _items
            .where((i) => !i.isApproved && !i.isRejected && !i.isOrderCompleted)
            .length;
    final rejected = _items.where((i) => i.isRejected).length;
    // Customer view: summary.super_admin.approved_items from get_preorder_details.
    // Falls back to a local count (product view / summary missing).
    final approved =
        (!_isProductView ? _summaryApproved : null) ??
            _items.where((i) => i.isApproved && !i.isOrderCompleted).length;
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
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  _isProductView
                      ? Icons.inventory_2_rounded
                      : Icons.person_rounded,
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
                      _isProductView
                          ? widget.productGroup!.productName
                          : widget.group!.userName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _white,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _isProductView
                            ? '${widget.productGroup!.customersCount} customers'
                            : _shortId(widget.group!.userId),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: _white,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'monospace',
                        ),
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
              _headerStat(
                Icons.inventory_2_rounded,
                '${_items.length}',
                'Items',
              ),
              _headerStatDivider(),
              _headerStat(Icons.hourglass_top_rounded, '$pending', 'Waiting'),
              _headerStatDivider(),
              _headerStat(Icons.thumb_up_rounded, '$approved', 'Approved'),
              _headerStatDivider(),
              _headerStat(
                Icons.local_shipping_rounded,
                '$completed',
                'Completed',
              ),
              if (rejected > 0) ...[
                _headerStatDivider(),
                _headerStat(Icons.cancel_rounded, '$rejected', 'Rejected'),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerStatDivider() =>
      Container(width: 1, height: 26, color: Colors.white.withOpacity(0.18));

  Widget _headerStat(IconData icon, String value, String label) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: Colors.white70),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _white,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: Colors.white70,
            ),
          ),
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
            const Text(
              'Product Info',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 12),
            _infoRow(Icons.inventory_2_rounded, 'Product', p.productName),
            _infoRow(Icons.category_rounded, 'Category', p.productCategoryName),
            _infoRow(Icons.people_rounded, 'Customers', '${p.customersCount}'),
            _infoRow(
              Icons.shopping_bag_outlined,
              'Total Requested Qty',
              fmtQty(p.totalQty),
            ),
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
          const Text(
            'Order Info',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 12),
          _infoRow(Icons.person_rounded, 'Customer', g.userName),
          _infoRow(
            Icons.phone_rounded,
            'Mobile',
            g.mobileNumber +
                (g.alterMobileNumber.isNotEmpty
                    ? ' / ${g.alterMobileNumber}'
                    : ''),
          ),
          _infoRow(Icons.location_on_rounded, 'Address', g.fullAddress),
          if (g.clusterName.isNotEmpty)
            _infoRow(Icons.people_rounded, 'Cluster', g.clusterName),
          _infoRow(
            Icons.access_time_rounded,
            'First Order',
            _fmtDate(
              _firstOrderDate.isNotEmpty
                  ? _firstOrderDate
                  : g.firstOrderPlacedDate,
            ),
          ),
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
              style: const TextStyle(
                fontSize: 13,
                color: _inkLight,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                color: _ink,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Order Items section header + list (mirrors _buildItemsSection) ───────
  Widget _buildItemsSection() {
    final pendingCount =
        _items.where((i) => !i.isApproved && !i.isRejected).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              _isProductView ? 'Customer Requests' : 'PreOrder Items',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: (pendingCount > 0 ? _warning : _success).withOpacity(
                  0.12,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                pendingCount > 0 ? '$pendingCount waiting' : 'All approved',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: pendingCount > 0 ? _warning : _success,
                ),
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
              onReject: () => _confirmReject(item),
              onOpenDetail: () => _openItemDetail(item),
              customerName: owner?.userName,
              customerMobile: owner?.mobileNumber,
              onCall:
              (owner != null && owner.mobileNumber.isNotEmpty)
                  ? () =>
                  _launchTel(owner.mobileNumber, userId: owner.userId)
                  : null,
              onSms:
              (owner != null && owner.mobileNumber.isNotEmpty)
                  ? () => _launchSms(owner.mobileNumber)
                  : null,
              onWhatsApp:
              (owner != null && owner.mobileNumber.isNotEmpty)
                  ? () => _launchWhatsApp(owner.mobileNumber)
                  : null,
              onMaps:
              (owner != null && owner.latLong.isNotEmpty)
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
  final VoidCallback onReject;
  final VoidCallback onOpenDetail; // tap the card -> item detail page

  // Product-view only: the customer who asked for this specific item, plus
  // quick-contact callbacks. All null in customer view (single-customer
  // contact already lives in the AppBar there).
  final String? customerName;
  final String? customerMobile;
  final VoidCallback? onCall;
  final VoidCallback? onSms;
  final VoidCallback? onWhatsApp;
  final VoidCallback? onMaps;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);

  bool get _showCustomerStrip =>
      customerName != null && customerName!.isNotEmpty;

  const _PreOrderItemCard({
    required this.item,
    required this.isApproving,
    required this.isPlacingOrder,
    required this.onApprove,
    required this.onPlaceOrder,
    required this.onReject,
    required this.onOpenDetail,
    this.customerName,
    this.customerMobile,
    this.onCall,
    this.onSms,
    this.onWhatsApp,
    this.onMaps,
  });

  @override
  Widget build(BuildContext context) {
    final isRegular = item.type != 'Subscription';
    final saPending =
        isRegular &&
            item.isApproved &&
            !item.isOrderCompleted &&
            item.superAdminStatus == 'Pending';
    final saRejected =
        isRegular &&
            item.isApproved &&
            !item.isOrderCompleted &&
            item.superAdminStatus == 'Rejected';

    final Color statusColor;
    final String statusText;
    if (item.isRejected) {
      statusColor = _danger;
      statusText = 'Rejected';
    } else if (item.isOrderCompleted) {
      statusColor = _accentDeep;
      statusText = 'Completed';
    } else if (saPending) {
      statusColor = _accent;
      statusText = 'Admin approval';
    } else if (saRejected) {
      statusColor = _danger;
      statusText = 'Admin rejected';
    } else if (item.isApproved) {
      statusColor = _success;
      statusText = 'Approved';
    } else {
      statusColor = _warning;
      statusText = 'Waiting';
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onOpenDetail,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _border),
          boxShadow: [
            BoxShadow(
              color: statusColor.withOpacity(0.06),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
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
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap:
                  (item.isApproved &&
                      (item.approvedByName?.isNotEmpty ?? false))
                      ? () => _showApprovedBy(context, item)
                      : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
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
                    _infoBit(
                      Icons.shopping_bag_outlined,
                      formatQtyWithUnit(item.requestedQty, item.unitName),
                    ),
                    _infoBit(
                      Icons.event_available_rounded,
                      'Delivery ${_fmtDate(item.maxDeliveryDate)}',
                    ),
                    if (item.noon.isNotEmpty)
                      _infoBit(Icons.schedule_rounded, item.noon),
                  ],
                ),
              ],
            ),
            if (item.isRejected) ...[
              const SizedBox(height: 10),
              _noteBox(
                color: _danger,
                icon: Icons.cancel_rounded,
                title: 'Rejected',
                lines: [
                  if (item.orderRejectionReason.isNotEmpty)
                    item.orderRejectionReason,
                  if (item.rejectedByName.isNotEmpty)
                    'By ${item.rejectedByName}',
                ],
              ),
            ] else if (!item.isApproved) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: isApproving ? null : onReject,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _danger.withOpacity(0.08),
                          border: Border.all(color: _danger.withOpacity(0.4)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.close_rounded, color: _danger, size: 17),
                            SizedBox(width: 6),
                            Text(
                              'Reject',
                              style: TextStyle(
                                color: _danger,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: GestureDetector(
                      onTap: isApproving ? null : onApprove,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [_accent, _accentDeep],
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child:
                          isApproving
                              ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation(
                                _white,
                              ),
                            ),
                          )
                              : const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check_circle_outline_rounded,
                                color: _white,
                                size: 17,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Approve',
                                style: TextStyle(
                                  color: _white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ] else if (!item.isOrderCompleted) ...[
              const SizedBox(height: 10),
              if (saPending)
                _buildSuperAdminPending()
              else ...[
                if (saRejected) ...[
                  _noteBox(
                    color: _danger,
                    icon: Icons.cancel_rounded,
                    title: 'Super Admin rejected',
                    lines: [
                      if (item.superAdminRejectionReason.isNotEmpty)
                        item.superAdminRejectionReason,
                      if (item.superAdminActionByName.isNotEmpty)
                        'By ${item.superAdminActionByName}',
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                // Approved but not yet placed -- gated by stock + price.
                // Regular orders: "Ready for Order" opens the raise sheet (step 2).
                _buildPlaceOrderButton(raiseAgain: saRejected),
              ],
            ] else if (isRegular && item.isRaised) ...[
              const SizedBox(height: 10),
              _noteBox(
                color: _success,
                icon: Icons.check_circle_rounded,
                title: 'Order placed',
                lines: [_raiseSummary()],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _raiseSummary() {
    final price = item.finalPrice ?? 0;
    final qty = item.requestedQty;
    final date = item.raisedDate.isNotEmpty ? _fmtDate(item.raisedDate) : '—';
    final slot =
    item.raisedSlotName.isNotEmpty ? ' · ${item.raisedSlotName}' : '';
    return '$date$slot · ${formatRupee(price)} × ${formatQtyWithUnit(qty, item.unitName)} = ${formatRupee(price * qty)}';
  }

  // Coloured info box used for rejected / pending / placed notes.
  Widget _noteBox({
    required Color color,
    required IconData icon,
    required String title,
    required List<String> lines,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          for (final l in lines) ...[
            const SizedBox(height: 4),
            Text(
              l,
              style: const TextStyle(
                fontSize: 12,
                color: _ink,
                fontWeight: FontWeight.w500,
                height: 1.3,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // Step 3 UI: raised, waiting for the Super Admin. Details only -- no
  // buttons on the card. Tapping opens the full approval sheet.
  Widget _buildSuperAdminPending() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onOpenDetail,
      child: Stack(
        children: [
          _noteBox(
            color: _warning,
            icon: Icons.hourglass_top_rounded,
            title: 'Waiting for Super Admin approval',
            lines: [
              _raiseSummary(),
              if (item.raiseReason.isNotEmpty) 'Reason: ${item.raiseReason}',
              if (item.raisedByName.isNotEmpty)
                'Raised by ${item.raisedByName}',
            ],
          ),
          Positioned(
            right: 8,
            top: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: _warning,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Go',
                style: TextStyle(
                  color: _white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlaceOrderButton({bool raiseAgain = false}) {
    final ok = item.validation.isFulfillable;
    final subtitle =
    item.validation.validationMessage.isNotEmpty
        ? item.validation.validationMessage
        : (ok
        ? 'Stock & price OK. Confirm with customer'
        : 'Missing stock and active price');

    return SizedBox(
      width: double.infinity,
      child: GestureDetector(
        onTap: (isPlacingOrder || !ok) ? null : onPlaceOrder,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            gradient:
            ok
                ? const LinearGradient(
              colors: [_success, Color(0xFF059669)],
            )
                : null,
            color: ok ? null : const Color(0xFFE4E8F0),
            borderRadius: BorderRadius.circular(12),
          ),
          child:
          isPlacingOrder
              ? const Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation(_white),
              ),
            ),
          )
              : ok
          // Ready state: title only (no "Order can be fulfilled" subtitle).
              ? Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.local_shipping_rounded,
                color: _white,
                size: 16,
              ),
              const SizedBox(width: 6),
              Text(
                raiseAgain
                    ? 'Raise again'
                    : 'Order Ready - Send for Approval',
                style: const TextStyle(
                  color: _white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          )
          // Unavailable state: single row, reason folded in next to the label.
              : Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.block_rounded,
                color: _inkLight,
                size: 15,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Unavailable — $subtitle',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _inkLight,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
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
        Text(
          text,
          style: const TextStyle(
            fontSize: 11.5,
            color: _inkLight,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  // ── Customer strip (product view only) — who asked for this item, with
  // quick call/SMS/WhatsApp/maps actions scoped to that one customer. ───────
  Widget _buildCustomerStrip() {
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _accent.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            customerName!.trim().isNotEmpty
                ? customerName!.trim()[0].toUpperCase()
                : '?',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: _accent,
            ),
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
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              if (customerMobile != null && customerMobile!.isNotEmpty)
                Text(
                  customerMobile!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: _inkLight,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
        ),
        if (onCall != null)
          _contactIconButton(Icons.call_rounded, _accent, onCall!),
        if (onSms != null)
          _contactIconButton(Icons.sms_rounded, _success, onSms!),
        if (onWhatsApp != null)
          _contactIconButton(
            Icons.chat_bubble_rounded,
            const Color(0xFF25D366),
            onWhatsApp!,
          ),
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
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            shape: BoxShape.circle,
          ),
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
      builder:
          (ctx) => Dialog(
        backgroundColor: _white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _success.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: _success,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Approved by',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: _inkLight,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.approvedByName ?? '',
                      style: const TextStyle(
                        fontSize: 14,
                        color: _ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);

  final String title;
  final String confirmLabel;

  const _ApproveSheet({
    required this.item,
    this.title = 'Accept order',
    this.confirmLabel = 'Accept Order',
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF2F4FA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header row
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'PRODUCT',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: _inkLight.withOpacity(0.8),
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        Text(
                          'QTY',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: _inkLight.withOpacity(0.8),
                            letterSpacing: 0.4,
                          ),
                        ),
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
                          child: Text(
                            item.productName,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatQtyWithUnit(item.requestedQty, item.unitName),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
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
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      side: const BorderSide(color: _border),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accentDeep,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      confirmLabel,
                      style: const TextStyle(
                        color: _white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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
// REASON SHEET -- asks for a required reason (used for Reject at step 1 and
// for the Super Admin's reject at step 3). Pops the trimmed reason, or null.
// ─────────────────────────────────────────────────────────────────────────────
class _ReasonSheet extends StatefulWidget {
  final String title;
  final String productName;
  final String hint;
  final String confirmLabel;

  const _ReasonSheet({
    required this.title,
    required this.productName,
    this.hint = 'Enter reason',
    this.confirmLabel = 'Confirm',
  });

  @override
  State<_ReasonSheet> createState() => _ReasonSheetState();
}

class _ReasonSheetState extends State<_ReasonSheet> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _danger = Color(0xFFEF4444);

  final TextEditingController _c = TextEditingController();

  @override
  void initState() {
    super.initState();
    _c.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _c.text.trim().isNotEmpty;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.productName,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: _inkLight,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _c,
                maxLines: 3,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: widget.hint,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF2F4FA),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        side: const BorderSide(color: _border),
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed:
                      canSubmit
                          ? () => Navigator.pop(context, _c.text.trim())
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _danger,
                        disabledBackgroundColor: _border,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        widget.confirmLabel,
                        style: const TextStyle(
                          color: _white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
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
  final String guoruId;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);

  const _OrderSuccessSheet({
    required this.item,
    required this.isSubscription,
    this.guoruId = '',
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _success.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_rounded, color: _success, size: 36),
            ),
            const SizedBox(height: 16),
            Text(
              isSubscription
                  ? 'Subscription Confirmed! 🎉'
                  : 'Order Confirmed! 🎉',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isSubscription
                  ? 'The subscription is confirmed and\nbeing processed.'
                  : 'The order is confirmed and\nbeing processed.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                color: _inkLight,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
            if (guoruId.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'Guoru ID',
                style: TextStyle(
                  fontSize: 12.5,
                  color: _inkLight,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F4FA),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText(
                  guoruId,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _success,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'Great, thanks!',
                  style: TextStyle(color: _white, fontWeight: FontWeight.w700),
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
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);

  // Fixed interval list — matches loadOrderIntervals() in preorder_crm.php.
  static const List<Map<String, String>> _intervals = [
    {'id': 'OIID_0000001', 'name': 'Daily'},
    {'id': 'OIID_0000002', 'name': 'Alternator'},
    {'id': 'OIID_0000003', 'name': 'Weekly'},
    {'id': 'OIID_0000004', 'name': 'Monthly'},
  ];

  late final TextEditingController _qtyController;
  final TextEditingController _reasonController = TextEditingController();
  bool get isSubscription => widget.item.type == 'Subscription';

  // Regular orders (step 2): which of the item's approved prices was chosen.
  int? _selectedPriceIndex;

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
    _qtyController = TextEditingController(
      text: fmtQty(qty),
    );
    _qtyController.addListener(() => setState(() {}));
    _reasonController.addListener(() => setState(() {}));

    if (isSubscription) {
      if (widget.item.noon == 'AM' || widget.item.noon == 'PM')
        _selectedNoon = widget.item.noon;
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
      // Only one price available -> choose it by default.
      if (widget.item.prices.length == 1) _selectedPriceIndex = 0;
    }
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  // Next upcoming date (YYYY-MM-DD) for a weekday name.
  // Mirrors getNextDateForDay() in preorder_crm.php.
  String _nextDateForDay(String dayName) {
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
    if (target == -1) return '';
    final today = DateTime.now();
    final todayIndex =
        today.weekday % 7; // DateTime: Mon=1..Sun=7 -> Sun=0..Sat=6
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
    final entries =
    days
        .map((d) => MapEntry(d, _nextDateForDay(d)))
        .where((e) => e.value.isNotEmpty)
        .toList();
    entries.sort(
          (a, b) => a.value.compareTo(b.value),
    ); // YYYY-MM-DD sorts chronologically
    return entries;
  }

  bool get _canSubmit {
    final qty = double.tryParse(_qtyController.text) ?? 0;
    if (qty <= 0) return false;
    if (isSubscription) {
      return _selectedIntervalId != null && _selectedNoon != null;
    }
    return _selectedDay != null &&
        _selectedDate != null &&
        _selectedSlotId != null &&
        _selectedPriceIndex != null &&
        _reasonController.text.trim().isNotEmpty;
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
      final price = widget.item.prices[_selectedPriceIndex!];
      Navigator.pop(context, {
        'order_qty': qty,
        'modify_date': _selectedDate,
        'slot_id': _selectedSlotId,
        'slot_name': _selectedSlotName,
        'spu_id': price.spuId,
        'final_price': price.nativerPrice,
        'reason': _reasonController.text.trim(),
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header: title + product on the left, quantity at the right end.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isSubscription
                                ? 'Place Order'
                                : 'Send for Approval',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.productName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: _inkLight,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          // "Booked range" -- min to max of the item's approved prices.
                          if (item.prices.length > 1 && !isSubscription) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Booked range ${formatRupee(_minPrice())} – ${formatRupee(_maxPrice())}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: _inkLight,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (!isSubscription)
                      Container(
                        // Fixed width so the badge keeps a consistent size and the
                        // label + number are centred on the same axis.
                        constraints: const BoxConstraints(minWidth: 52),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _accentDeep.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const Text(
                              'QTY',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 10,
                                height: 1.1,
                                fontWeight: FontWeight.w800,
                                color: _inkLight,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              formatQtyWithUnit(item.requestedQty, item.unitName),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 18,
                                height: 1.1,
                                fontWeight: FontWeight.w800,
                                color: _accentDeep,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),

                // Subscriptions still edit the quantity here.
                if (isSubscription) ...[
                  _label('Quantity'),
                  TextField(
                    controller: _qtyController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: _fieldDecoration(),
                  ),
                  const SizedBox(height: 14),
                ],

                if (isSubscription)
                  ..._buildSubscriptionFields()
                else
                  ..._buildRegularFields(),

                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          side: const BorderSide(color: _border),
                        ),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(
                            color: _ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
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
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: Text(
                          isSubscription
                              ? 'Confirm'
                              : 'Send',
                          style: const TextStyle(
                            color: _white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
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
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12.5,
        color: _inkLight,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  InputDecoration _fieldDecoration({String? hint}) => InputDecoration(
    hintText: hint,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    filled: true,
    fillColor: const Color(0xFFF2F4FA),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide.none,
    ),
  );

  List<Widget> _buildRegularFields() {
    // Sorted ascending by actual calendar date -- the nearest upcoming
    // delivery date always appears first, regardless of weekday order.
    final dayEntries = _sortedDayDateEntries();
    final slots = widget.item.quickStoreDetails.slots;

    return [
      // Delivery date and slot share one row.
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('Delivery Day'),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value:
                  dayEntries.any((e) => e.key == _selectedDay)
                      ? _selectedDay
                      : null,
                  items:
                  dayEntries
                      .map(
                        (e) => DropdownMenuItem(
                      value: e.key,
                      child: Text(
                        '${e.key.substring(0, 3)} ${e.value.split('-').reversed.take(2).join('-')}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                      .toList(),
                  onChanged:
                  dayEntries.isEmpty
                      ? null
                      : (v) {
                    setState(() {
                      _selectedDay = v;
                      _selectedDate =
                          dayEntries
                              .firstWhere((e) => e.key == v)
                              .value;
                    });
                  },
                  decoration: _fieldDecoration(
                    hint: dayEntries.isEmpty ? 'No days' : 'Select day',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('Delivery Slot'),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value:
                  slots.any((s) => s.slotId == _selectedSlotId)
                      ? _selectedSlotId
                      : null,
                  // Menu shows the full time range; the closed field shows just the name.
                  selectedItemBuilder:
                      (_) =>
                      slots
                          .map(
                            (s) => Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            s.slotName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                          .toList(),
                  items:
                  slots
                      .map(
                        (s) => DropdownMenuItem(
                      value: s.slotId,
                      child: Text(
                        '${s.slotName} (${s.startTime12hr} - ${s.endTime12hr})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                      .toList(),
                  onChanged:
                  slots.isEmpty
                      ? null
                      : (v) {
                    setState(() {
                      _selectedSlotId = v;
                      _selectedSlotName =
                          slots
                              .firstWhere((s) => s.slotId == v)
                              .slotName;
                    });
                  },
                  decoration: _fieldDecoration(
                    hint: slots.isEmpty ? 'No slots' : 'Select slot',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      _label('Choose price'),
      if (widget.item.prices.isEmpty)
        const Padding(
          padding: EdgeInsets.only(bottom: 4),
          child: Text(
            'No approved price available',
            style: TextStyle(fontSize: 12.5, color: _inkLight),
          ),
        ),
      // One price card per row. A single price is pre-selected (initState).
      for (var n = 0; n < widget.item.prices.length; n++) _priceCard(n),
      if (widget.item.prices.length > 1 && _selectedPriceIndex == null)
        const Text(
          'Pick one price to continue. The customer is billed at this price.',
          style: TextStyle(fontSize: 11.5, color: _inkLight),
        ),
      const SizedBox(height: 10),
      _label('Reason'),
      TextField(
        controller: _reasonController,
        maxLines: 2,
        textCapitalization: TextCapitalization.sentences,
        decoration: _fieldDecoration(
          hint:
          'Reason for quoting this price (e.g. matches today\'s market rate, bulk order, loyal customer)',
        ),
      ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF2F4FA),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const Text(
              'Order total',
              style: TextStyle(
                fontSize: 13,
                color: _inkLight,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            Text(
              _selectedPriceIndex == null
                  ? 'Select a price'
                  : formatRupee(
                widget.item.prices[_selectedPriceIndex!].nativerPrice *
                    widget.item.requestedQty,
              ),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
          ],
        ),
      ),
    ];
  }

  // ── Selectable price card — same look as Item Detail → Other Live Prices.
  // The number badge (1, 2 …) turns into a tick once the card is selected.
  static const Color _gray = Color(0xFF6B7280);

  String _priceNum(double v) => formatPrice(v);

  bool _isActiveNow(String from, String to) {
    final f = DateTime.tryParse(from);
    final t = DateTime.tryParse(to);
    if (f == null || t == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return !today.isBefore(DateTime(f.year, f.month, f.day)) &&
        !today.isAfter(DateTime(t.year, t.month, t.day));
  }

  String _validity(String from, String to) {
    String one(String d) => d.trim().isEmpty ? '-' : _fmtDate(d);
    return '${one(from)} → ${one(to)}';
  }

  Widget _priceNumberBadge(int n, {required bool selected}) =>
      AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? _accentDeep : _accent.withOpacity(0.12),
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? _accentDeep : _accent.withOpacity(0.35),
          ),
        ),
        child:
        selected
            ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
            : Text(
          '$n',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w900,
            color: _accent,
            height: 1.0,
          ),
        ),
      );

  Widget _infoChip(
      IconData icon,
      String text, {
        required Color bg,
        required Color fg,
      }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: fg),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _daysLeftBadge(String toDate, {required bool isCurrent}) {
    final end = DateTime.tryParse(toDate.trim());
    if (end == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final days =
        DateTime.utc(end.year, end.month, end.day).difference(today).inDays;

    late final String label;
    late final Color color;
    late final IconData icon;
    if (!isCurrent || days < 0) {
      label = 'Expired';
      color = _gray;
      icon = Icons.history_rounded;
    } else if (days == 0) {
      label = 'Ends today';
      color = _danger;
      icon = Icons.schedule_rounded;
    } else {
      label = days == 1 ? '1 day left' : '$days days left';
      color = days <= 15 ? _warning : _success;
      icon = Icons.schedule_rounded;
    }
    final fg = Color.alphaBlend(Colors.black.withOpacity(0.35), color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _priceCard(int n) {
    final p = widget.item.prices[n];
    final on = _selectedPriceIndex == n;
    final isCurrent = _isActiveNow(p.spuFromDate, p.spuToDate);
    final listing = <String>[
      if (p.isAppListing) 'App',
      if (p.isInternalListing) 'Internal',
    ];

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _selectedPriceIndex = n),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFCBD2DF), width: 1.3),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.10),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Row 1: number / tick + price + MRP
                    Row(
                      children: [
                        _priceNumberBadge(n + 1, selected: on),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                '₹${_priceNum(p.nativerPrice)}',
                                style: const TextStyle(
                                  fontSize: 30,
                                  fontWeight: FontWeight.w900,
                                  color: _success,
                                  height: 1.05,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              if (p.marketPrice > 0) ...[
                                const SizedBox(width: 8),
                                Text.rich(
                                  TextSpan(
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: _gray,
                                    ),
                                    children: [
                                      const TextSpan(
                                        text: 'MRP',
                                        style: TextStyle(
                                          decoration:
                                          TextDecoration.lineThrough,
                                          decorationColor: _gray,
                                        ),
                                      ),
                                      TextSpan(
                                        text: ' ₹${_priceNum(p.marketPrice)}',
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // Row 2: title + listing chip
                    Padding(
                      padding: const EdgeInsets.only(left: 32),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text(
                            'Nativer price',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: _inkLight,
                            ),
                          ),
                          listing.isEmpty
                              ? _infoChip(
                            Icons.inventory_2_outlined,
                            'List: None',
                            bg: const Color(0xFFF0F3F3),
                            fg: _inkLight,
                          )
                              : _infoChip(
                            Icons.inventory_2_outlined,
                            'List: ${listing.join(', ')}',
                            bg: const Color(0xFFFFF0D6),
                            fg: const Color(0xFFB45309),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Row 3: validity + days left
                    Padding(
                      padding: const EdgeInsets.only(left: 32),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _infoChip(
                            Icons.calendar_today_outlined,
                            _validity(p.spuFromDate, p.spuToDate),
                            bg: const Color(0xFFF0F3F3),
                            fg: _ink,
                          ),
                          _daysLeftBadge(p.spuToDate, isCurrent: isCurrent),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Corner ribbon
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 6, 14, 7),
                  decoration: const BoxDecoration(
                    color: _success,
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(14),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.sell_outlined, size: 13, color: Colors.white),
                      SizedBox(width: 5),
                      Text(
                        'Regular',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  double _minPrice() => widget.item.prices
      .map((p) => p.nativerPrice)
      .reduce((a, b) => a < b ? a : b);
  double _maxPrice() => widget.item.prices
      .map((p) => p.nativerPrice)
      .reduce((a, b) => a > b ? a : b);

  List<Widget> _buildSubscriptionFields() {
    return [
      _label('Order Interval'),
      DropdownButtonFormField<String>(
        value: _selectedIntervalId,
        items:
        _intervals
            .map(
              (iv) => DropdownMenuItem(
            value: iv['id'],
            child: Text(iv['name']!),
          ),
        )
            .toList(),
        onChanged: (v) {
          setState(() {
            _selectedIntervalId = v;
            _selectedIntervalName =
            _intervals.firstWhere((iv) => iv['id'] == v)['name'];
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

// ─────────────────────────────────────────────────────────────────────────────
// SUPER ADMIN APPROVAL SHEET
// Opened by tapping a "Waiting for Super Admin approval" card.
//   1) basic details of the request as it was raised
//   2) other live prices of the product
//   3) last 10 sales transactions   (get_sales_details    · qs_product_id)
//   4) last 10 purchase transactions (get_purchase_details · qs_product_id)
// Approve / Reject buttons render ONLY when isSuperAdmin is true. The sheet
// pops 'approve' or 'reject'; the caller runs the confirm + API flow.
// ─────────────────────────────────────────────────────────────────────────────
class _WhatsAppIconPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFF25D366);
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      size.width / 2,
      bg,
    );

    final fg =
    Paint()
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
    final tail =
    Path()
      ..moveTo(cx - r * 0.3, cy + r * 0.85)
      ..lineTo(cx - r * 0.9, cy + r * 1.4)
      ..lineTo(cx + r * 0.2, cy + r * 0.95);
    canvas.drawPath(
      tail,
      fg
        ..style = PaintingStyle.fill
        ..color = const Color(0xFF25D366),
    );
    canvas.drawPath(
      tail,
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.07
        ..strokeJoin = StrokeJoin.round,
    );

    // Phone handset icon inside bubble
    final phone =
    Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.08
      ..strokeCap = StrokeCap.round;
    final phonePath =
    Path()
      ..moveTo(cx - r * 0.45, cy - r * 0.6)
      ..quadraticBezierTo(
        cx - r * 0.6,
        cy - r * 0.1,
        cx - r * 0.1,
        cy + r * 0.15,
      )
      ..quadraticBezierTo(
        cx + r * 0.3,
        cy + r * 0.5,
        cx + r * 0.55,
        cy + r * 0.3,
      );
    canvas.drawPath(phonePath, phone);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}