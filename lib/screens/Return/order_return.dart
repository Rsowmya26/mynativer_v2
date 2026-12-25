// lib/screens/Return/order_return.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// ORDER RETURN SCREEN
//
// API used:
//   • return_list  → paginated return-request list, grouped by order (guoru_id)
//
// UX:
//   • Status tabs double as live counters (All / Requested / Approved /
//     Picked Up / Completed) — pulled straight from the backend `summary`
//   • Single-date filter with prev/next day arrows + quick "Today" jump
//   • Debounced search
//   • Page-based pagination — mirrors StockEntryScreen exactly: an
//     inline "x/y" indicator + chevrons in the app bar, plus a full
//     first/prev/next/last bar pinned above the safe area. No infinite
//     scroll, no "load more" — matches the reference pagination model.
//   • Each order card expands into a bottom sheet with one card per
//     returned item, and every item carries its own 4-stage tracking
//     timeline (Requested → Approved → Picked Up → Completed), exactly
//     as returned by the API, including cancellation handling.
//   • Return photos (up to 3 per item) open in a pinch-zoom viewer.
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS
// ─────────────────────────────────────────────────────────────────────────────
const Color _white = Color(0xFFFFFFFF);
const Color _surface = Color(0xFFF5F7FB);
const Color _ink = Color(0xFF111318);
const Color _inkLight = Color(0xFF6B7280);
const Color _inkLighter = Color(0xFFB0B8C8);
const Color _border = Color(0xFFE4E8F0);

const Color _accent = Color(0xFF3B6FFF);
const Color _accentDeep = Color(0xFF6C4EFF);
const Color _accentSoft = Color(0xFFEAEEFF);

const Color _success = Color(0xFF10B981); // completed
const Color _warning = Color(0xFFF59E0B); // requested
const Color _danger = Color(0xFFEF4444); // canceled / rejected
const Color _indigo = Color(0xFF6366F1); // approved
const Color _cyan = Color(0xFF06B6D4); // picked up
const Color _purple = Color(0xFF8B5CF6);

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────
class ReturnTrackingStage {
  final int stage;
  final String stageName;
  final String status; // completed | pending | rejected
  final String? reason;
  final String? employeeId;
  final String? employeeName;
  final String? date;
  final String? time;

  const ReturnTrackingStage({
    required this.stage,
    required this.stageName,
    required this.status,
    this.reason,
    this.employeeId,
    this.employeeName,
    this.date,
    this.time,
  });

  bool get isDone => status.toLowerCase() == 'completed';
  bool get isRejected =>
      status.toLowerCase() == 'rejected' || status.toLowerCase() == 'canceled';

  factory ReturnTrackingStage.fromJson(Map<String, dynamic> j) =>
      ReturnTrackingStage(
        stage: int.tryParse(j['stage']?.toString() ?? '0') ?? 0,
        stageName: j['stage_name']?.toString() ?? '',
        status: j['status']?.toString() ?? 'pending',
        reason:
            (j['reason']?.toString().isNotEmpty ?? false)
                ? j['reason'].toString()
                : null,
        employeeId:
            (j['employee_id']?.toString().isNotEmpty ?? false)
                ? j['employee_id'].toString()
                : null,
        employeeName:
            (j['employee_name']?.toString().isNotEmpty ?? false)
                ? j['employee_name'].toString()
                : null,
        date: j['date']?.toString(),
        time: j['time']?.toString(),
      );
}

/// Qty display rule: unit "Count" -> whole number; any other unit -> 3 decimals.
/// No unit -> old behaviour (whole numbers without ".0", else as-is).
/// Count: 15 -> "15" | Kg: 1.5 -> "1.500" | Ltr: 0.2506 -> "0.251"
String _fmtQtyByUnit(double qty, String unit) {
  final u = unit.trim();
  if (u.toLowerCase() == 'count') return qty.toStringAsFixed(0);
  if (u.isNotEmpty) return qty.toStringAsFixed(3);
  return qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toString();
}

class ReturnItem {
  final String billId;
  final String guoruId;
  final String productCategoryId;
  final String productCategoryName;
  final String productId;
  final String productName;
  final String unitId;
  final String unitName;
  final double qty;
  final double rate;
  final double price;
  final double itemReturnValue;
  final String currentStage;
  final String billDate;
  final String billNoon;
  final String allusId;

  final int returnRequest;
  final String returnRequestReason;
  final String returnRequestAt;

  final int returnApproved;
  final String returnApprovedName;
  final String returnApprovedAt;

  final int returnCanceled;
  final String returnCanceledReason;
  final String returnCanceledName;
  final String returnCanceledAt;

  final int returnTaken;
  final String returnTakenName;
  final String returnTakenAt;

  final int returnComplete;
  final String returnCompleteName;
  final String returnCompleteAt;

  final String? returnImageOne;
  final String? returnImageTwo;
  final String? returnImageThree;

  final List<ReturnTrackingStage> tracking;

  const ReturnItem({
    required this.billId,
    required this.guoruId,
    required this.productCategoryId,
    required this.productCategoryName,
    required this.productId,
    required this.productName,
    required this.unitId,
    required this.unitName,
    required this.qty,
    required this.rate,
    required this.price,
    this.itemReturnValue = 0,
    required this.currentStage,
    this.billDate = '',
    this.billNoon = '',
    this.allusId = '',
    this.returnRequest = 0,
    this.returnRequestReason = '',
    this.returnRequestAt = '',
    this.returnApproved = 0,
    this.returnApprovedName = '',
    this.returnApprovedAt = '',
    this.returnCanceled = 0,
    this.returnCanceledReason = '',
    this.returnCanceledName = '',
    this.returnCanceledAt = '',
    this.returnTaken = 0,
    this.returnTakenName = '',
    this.returnTakenAt = '',
    this.returnComplete = 0,
    this.returnCompleteName = '',
    this.returnCompleteAt = '',
    this.returnImageOne,
    this.returnImageTwo,
    this.returnImageThree,
    this.tracking = const [],
  });

  List<String> get imagePaths => [
    if (returnImageOne != null && returnImageOne!.isNotEmpty) returnImageOne!,
    if (returnImageTwo != null && returnImageTwo!.isNotEmpty) returnImageTwo!,
    if (returnImageThree != null && returnImageThree!.isNotEmpty)
      returnImageThree!,
  ];

  bool get isCanceled => returnCanceled == 1;

  static double _num(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0.0;
  static int _numInt(dynamic v) => int.tryParse(v?.toString() ?? '') ?? 0;
  static String _str(dynamic v) => v?.toString() ?? '';

  factory ReturnItem.fromJson(Map<String, dynamic> j) => ReturnItem(
    billId: _str(j['bill_id']),
    guoruId: _str(j['guoru_id']),
    productCategoryId: _str(j['product_category_id']),
    productCategoryName: _str(j['product_category_name']),
    productId: _str(j['product_id']),
    productName: _str(j['product_name']),
    unitId: _str(j['unit_id']),
    unitName: _str(j['unit_name']),
    qty: _num(j['qty']),
    rate: _num(j['rate']),
    price: _num(j['price']),
    itemReturnValue: _num(j['item_return_value']),
    currentStage: _str(j['current_stage']),
    billDate: _str(j['bill_date']),
    billNoon: _str(j['bill_noon']),
    allusId: _str(j['allus_id']),
    returnRequest: _numInt(j['return_request']),
    returnRequestReason: _str(j['return_request_reason']),
    returnRequestAt: _str(j['return_request_at']),
    returnApproved: _numInt(j['return_approved']),
    returnApprovedName: _str(j['return_approved_name']),
    returnApprovedAt: _str(j['return_approved_at']),
    returnCanceled: _numInt(j['return_canceled']),
    returnCanceledReason: _str(j['return_canceled_reason']),
    returnCanceledName: _str(j['return_canceled_name']),
    returnCanceledAt: _str(j['return_canceled_at']),
    returnTaken: _numInt(j['return_taken']),
    returnTakenName: _str(j['return_taken_name']),
    returnTakenAt: _str(j['return_taken_at']),
    returnComplete: _numInt(j['return_complete']),
    returnCompleteName: _str(j['return_complete_name']),
    returnCompleteAt: _str(j['return_complete_at']),
    returnImageOne: j['return_image_one']?.toString(),
    returnImageTwo: j['return_image_two']?.toString(),
    returnImageThree: j['return_image_three']?.toString(),
    tracking:
        (j['tracking'] as List? ?? [])
            .whereType<Map>()
            .map(
              (e) => ReturnTrackingStage.fromJson(Map<String, dynamic>.from(e)),
            )
            .toList(),
  );
}

class ReturnOrder {
  final String guoruId;
  final String displayGroup;
  final String date;
  final String userId;
  final String userName;
  final String mobileNumber;
  final String address;
  final String clusterName;
  final String latLong;
  final String currentStage;
  final String addedStaffId;
  final double orderReturnValue;
  final String deliveryClusterName;
  final bool isClustered;
  final List<ReturnItem> items;

  const ReturnOrder({
    required this.guoruId,
    required this.displayGroup,
    required this.date,
    required this.userId,
    required this.userName,
    this.mobileNumber = '',
    this.address = '',
    this.clusterName = '',
    required this.latLong,
    required this.currentStage,
    this.addedStaffId = '',
    this.orderReturnValue = 0,
    this.deliveryClusterName = '',
    this.isClustered = false,
    required this.items,
  });

  double get totalValue => items.fold(0.0, (sum, i) => sum + i.price);
  int get itemCount => items.length;

  factory ReturnOrder.fromJson(Map<String, dynamic> j) => ReturnOrder(
    guoruId: j['guoru_id']?.toString() ?? '',
    displayGroup: j['display_group']?.toString() ?? '',
    date: j['date']?.toString() ?? '',
    userId: j['user_id']?.toString() ?? '',
    userName: j['user_name']?.toString() ?? '',
    mobileNumber: j['mobile_number']?.toString() ?? '',
    address: j['address']?.toString() ?? '',
    clusterName: j['cluster_name']?.toString() ?? '',
    latLong: j['lat_long']?.toString() ?? '',
    currentStage: j['current_stage']?.toString() ?? '',
    addedStaffId: j['added_staff_id']?.toString() ?? '',
    orderReturnValue:
        double.tryParse(j['order_return_value']?.toString() ?? '') ?? 0,
    deliveryClusterName: j['delivery_cluster_name']?.toString() ?? '',
    isClustered: j['is_clustered'] == true,
    items:
        (j['items'] as List? ?? [])
            .whereType<Map>()
            .map((e) => ReturnItem.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
  );
}

class ReturnSummary {
  final int requested;
  final int approved;
  final int pickedUp;
  final int completed;
  final int canceled;
  final int total;

  const ReturnSummary({
    this.requested = 0,
    this.approved = 0,
    this.pickedUp = 0,
    this.completed = 0,
    this.canceled = 0,
    this.total = 0,
  });

  factory ReturnSummary.fromJson(Map<String, dynamic> j) => ReturnSummary(
    requested: int.tryParse(j['requested']?.toString() ?? '') ?? 0,
    approved: int.tryParse(j['approved']?.toString() ?? '') ?? 0,
    pickedUp: int.tryParse(j['picked_up']?.toString() ?? '') ?? 0,
    completed: int.tryParse(j['completed']?.toString() ?? '') ?? 0,
    canceled: int.tryParse(j['canceled']?.toString() ?? '') ?? 0,
    total: int.tryParse(j['total']?.toString() ?? '') ?? 0,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// STATUS TAB CONFIG
// ─────────────────────────────────────────────────────────────────────────────
class _StatusTab {
  final String actionType;
  final String label;
  final IconData icon;
  final Color color;
  final int Function(ReturnSummary) count;
  const _StatusTab(
    this.actionType,
    this.label,
    this.icon,
    this.color,
    this.count,
  );
}

final List<_StatusTab> _kStatusTabs = [
  _StatusTab('all', 'All', Icons.grid_view_rounded, _accent, (s) => s.total),
  _StatusTab(
    'return_request_list',
    'Requested',
    Icons.assignment_return_rounded,
    _warning,
    (s) => s.requested,
  ),
  _StatusTab(
    'return_need_to_pick_up',
    'Approved',
    Icons.task_alt_rounded,
    _indigo,
    (s) => s.approved,
  ),
  _StatusTab(
    'return_picked_up_list',
    'Picked Up',
    Icons.local_shipping_rounded,
    _cyan,
    (s) => s.pickedUp,
  ),
  _StatusTab(
    'return_completed_list',
    'Completed',
    Icons.check_circle_rounded,
    _success,
    (s) => s.completed,
  ),
  _StatusTab(
    'return_canceled_list',
    'Canceled',
    Icons.cancel_rounded,
    _danger,
    (s) => s.canceled,
  ),
];

// Stage → visual mapping, shared across the app bar, cards and detail sheet.
Color stageColor(String stage) {
  switch (stage.toLowerCase()) {
    case 'requested':
      return _warning;
    case 'approved':
      return _indigo;
    case 'picked_up':
      return _cyan;
    case 'completed':
      return _success;
    case 'canceled':
    case 'rejected':
      return _danger;
    default:
      return _inkLight;
  }
}

IconData stageIcon(String stage) {
  switch (stage.toLowerCase()) {
    case 'requested':
      return Icons.assignment_return_rounded;
    case 'approved':
      return Icons.task_alt_rounded;
    case 'picked_up':
      return Icons.local_shipping_rounded;
    case 'completed':
      return Icons.check_circle_rounded;
    case 'canceled':
    case 'rejected':
      return Icons.cancel_rounded;
    default:
      return Icons.help_outline_rounded;
  }
}

String stageLabel(String stage) {
  switch (stage.toLowerCase()) {
    case 'requested':
      return 'Requested';
    case 'approved':
      return 'Approved';
    case 'picked_up':
      return 'Picked Up';
    case 'completed':
      return 'Completed';
    case 'canceled':
      return 'Canceled';
    case 'rejected':
      return 'Rejected';
    default:
      return stage.isEmpty ? 'Unknown' : stage;
  }
}

// Result of the reject dialog: the typed reason plus whichever items were
// left checked when the user tapped "Reject".
class _RejectResult {
  final String reason;
  final List<ReturnItem> items;
  const _RejectResult({required this.reason, required this.items});
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class OrderReturnScreen extends StatefulWidget {
  const OrderReturnScreen({super.key});

  @override
  State<OrderReturnScreen> createState() => _OrderReturnScreenState();
}

class _OrderReturnScreenState extends State<OrderReturnScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Operations';

  @override
  String getAnalyticsPageName() => 'OrderReturn';
  final ApiService _apiService = ApiService();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  // ── State ──────────────────────────────────────────────────────────────────
  List<ReturnOrder> _orders = [];
  ReturnSummary _summary = const ReturnSummary();

  bool _isLoading = false;
  String _errorMessage = '';

  DateTime? _selectedDate;
  String _search = '';
  String _actionType = 'return_request_list';

  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  static const int _perPage = 25;

  // Which order card currently has an approve/reject/complete call in flight —
  // used to show a spinner on that card's buttons and block double taps.
  String? _processingGuoruId;
  // Which specific action is in flight for that order ('approve' | 'reject'
  // | 'complete') — so only the tapped button shows a spinner instead of
  // every visible button on the card.
  String? _processingAction;

  // ── Logged-in employee context ───────────────────────────────────────────
  // NOTE: ApiService.callApi(requireAuth: true) already injects the `acon`
  // block (employee_id / session_id / employee_name / employee_designation)
  // automatically. The return_approve / hiviun_return_cancel /
  // return_complete_approve endpoints ALSO want the acting employee's
  // id/name duplicated inside `vcon` (return_approved_by, return_canceled_by,
  // return_complete_by …), so we mirror ApiService.getAuthContext() here via
  // _loadCurrentEmployee() (called in initState) with _ensureCurrentEmployee()
  // as a just-in-time fallback before each action.
  String _currentEmployeeId = '';
  String _currentEmployeeName = '';

  // ── Helpers ────────────────────────────────────────────────────────────────
  String _fmtApi(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _fmtDisplay(DateTime d) {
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
    return '${d.day.toString().padLeft(2, '0')} ${m[d.month - 1]} ${d.year}';
  }

  String _formatIndianCurrency(double amount) {
    final formatted = amount.toStringAsFixed(2);
    final parts = formatted.split('.');
    final integerPart = parts[0];
    final decimalPart = parts.length > 1 ? '.${parts[1]}' : '';
    final length = integerPart.length;
    if (length <= 3) return '₹$integerPart$decimalPart';
    final lastThree = integerPart.substring(length - 3);
    final remaining = integerPart.substring(0, length - 3);
    final remainingWithCommas = remaining.replaceAllMapped(
      RegExp(r'(\d{1,2})(?=(\d{2})+(?!\d))'),
      (match) => '${match[1]},',
    );
    return '₹$remainingWithCommas,$lastThree$decimalPart';
  }

  @override
  void initState() {
    super.initState();
    _loadCurrentEmployee();
    _loadReturns();
  }

  // Pulls the signed-in employee's id/name out of the same session storage
  // ApiService.callApi(requireAuth: true) already reads for the `acon`
  // block, so approve/reject/complete send a real actor instead of ''.
  Future<void> _loadCurrentEmployee() async {
    final auth = await _apiService.getAuthContext();
    if (!mounted) return;
    setState(() {
      _currentEmployeeId = auth['employee_id'] ?? '';
      _currentEmployeeName = auth['employee_name'] ?? '';
    });
  }

  // Safety net: if an approve/reject/complete action fires before
  // _loadCurrentEmployee() has resolved (e.g. very fast tap on a cold
  // start), re-fetch the auth context on the spot so we never send blank
  // approved_by / canceled_by values.
  Future<void> _ensureCurrentEmployee() async {
    if (_currentEmployeeId.isNotEmpty && _currentEmployeeName.isNotEmpty) {
      return;
    }
    final auth = await _apiService.getAuthContext();
    if (!mounted) return;
    setState(() {
      _currentEmployeeId = auth['employee_id'] ?? '';
      _currentEmployeeName = auth['employee_name'] ?? '';
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadReturns() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final vcon = <String, dynamic>{
        'action_type': _actionType,
        if (_selectedDate != null) 'date': _fmtApi(_selectedDate!),
        'search': _search,
        'page': _currentPage,
        'per_page': _perPage,
      };

      final res = await _apiService.callApi(
        requestTag: 'return_list',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      // Log the response for debugging
      print('🟢 Response keys: ${res.keys}');

      // Check for error at root level
      if (res['error'] == true) {
        setState(() {
          _errorMessage =
              res['message']?.toString() ?? 'Failed to load returns';
          _isLoading = false;
          _orders = [];
        });
        return;
      }

      // Parse directly from root response
      final rawOrders = res['return_requests'] as List? ?? [];
      print('🟢 Raw orders count: ${rawOrders.length}');

      final orders = <ReturnOrder>[];
      for (var item in rawOrders) {
        try {
          if (item is Map) {
            orders.add(ReturnOrder.fromJson(Map<String, dynamic>.from(item)));
          }
        } catch (e) {
          print('🔴 Error parsing order item: $e');
          print('🔴 Item: $item');
        }
      }

      final summaryData = res['summary'] as Map<String, dynamic>? ?? {};
      final pagination = res['pagination'] as Map<String, dynamic>? ?? {};

      print('🟢 Orders parsed: ${orders.length}');
      print('🟢 Summary: $summaryData');

      setState(() {
        _orders = orders;
        _summary = ReturnSummary.fromJson(summaryData);
        _currentPage =
            int.tryParse(pagination['page']?.toString() ?? '') ?? _currentPage;
        _totalPages =
            int.tryParse(pagination['total_pages']?.toString() ?? '') ?? 1;
        _totalRecords =
            int.tryParse(pagination['total_records']?.toString() ?? '') ??
            orders.length;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      print('🔴 Error in _loadReturns: $e');
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _orders = [];
      });
    }
  }

  // ── Action feedback helpers ──────────────────────────────────────────────
  void _showSnack(String message, {bool success = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: success ? _success : _danger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(12),
      ),
    );
  }

  // ── Shared items-summary (used inside every confirmation dialog) ──────
  // Mirrors the exact same row style used on the order card itself: a qty
  // badge, product name, rate, and price — followed by a bold grand-total
  // line for the whole order.
  String _fmtQtyDialog(double qty, String unit) => _fmtQtyByUnit(qty, unit);

  Widget _dialogItemRow(
    ReturnItem it, {
    bool isSelected = true,
    ValueChanged<bool?>? onChanged,
  }) {
    final Color nameColor = isSelected ? _ink : _inkLighter;
    final Color mutedColor = isSelected ? _inkLight : _inkLighter;
    final Color priceColor = isSelected ? _ink : _inkLighter;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Transform.scale(
            scale: 0.85,
            child: Checkbox(
              value: isSelected,
              activeColor: _accent,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              onChanged: onChanged,
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Full-width name line — wraps up to 2 lines instead of
                  // being squeezed sideways by the checkbox + price columns.
                  Text(
                    it.productName.isNotEmpty ? it.productName : '—',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: nameColor,
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected ? _accentSoft : _surface,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${_fmtQtyDialog(it.qty, it.unitName)}x',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: isSelected ? _accent : _inkLighter,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '@ ${_formatIndianCurrency(it.rate)}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: mutedColor,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        _formatIndianCurrency(it.price),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: priceColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dialogItemsSummary(
    List<ReturnItem> items, {
    required Set<String> selectedIds,
    required void Function(String billId, bool checked) onToggle,
  }) {
    final selectedItems =
        items.where((it) => selectedIds.contains(it.billId)).toList();
    final grandTotal = selectedItems.fold<double>(
      0.0,
      (sum, it) =>
          sum + (it.itemReturnValue > 0 ? it.itemReturnValue : it.price),
    );
    final allSelected = items.isNotEmpty && selectedIds.length == items.length;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (items.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 2),
              child: Row(
                children: [
                  Transform.scale(
                    scale: 0.85,
                    child: Checkbox(
                      value: allSelected,
                      activeColor: _accent,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      onChanged: (v) {
                        for (final it in items) {
                          onToggle(it.billId, v ?? false);
                        }
                      },
                    ),
                  ),
                  Text(
                    allSelected ? 'Deselect All' : 'Select All',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _inkLight,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${selectedIds.length}/${items.length} selected',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _inkLighter,
                    ),
                  ),
                ],
              ),
            ),
          if (items.length > 1) const Divider(height: 10, color: _border),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: SingleChildScrollView(
              child: Column(
                children: [
                  for (int i = 0; i < items.length; i++) ...[
                    _dialogItemRow(
                      items[i],
                      isSelected: selectedIds.contains(items[i].billId),
                      onChanged: (v) => onToggle(items[i].billId, v ?? false),
                    ),
                    if (i != items.length - 1)
                      const Divider(height: 1, color: _border),
                  ],
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1, color: _border),
          ),
          Row(
            children: [
              const Text(
                'Total Price',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const Spacer(),
              Text(
                _formatIndianCurrency(grandTotal),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: _accent,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Returns the list of items the user left checked, or null if the dialog
  // was dismissed/canceled. An empty (all-unchecked) selection also resolves
  // to null-like behaviour at the call site since the confirm button is
  // disabled whenever nothing is selected.
  Future<List<ReturnItem>?> _confirmDialog({
    required String title,
    required String questionLine,
    required List<ReturnItem> items,
    required String confirmLabel,
    required Color confirmColor,
  }) async {
    final selected = <String>{for (final it in items) it.billId};

    final result = await showDialog<List<ReturnItem>>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, setDialogState) {
              final selectedItems =
                  items.where((it) => selected.contains(it.billId)).toList();
              return AlertDialog(
                backgroundColor: _white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                title: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                content: SizedBox(
                  width: double.maxFinite,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        questionLine,
                        style: const TextStyle(
                          color: _inkLight,
                          fontSize: 13.5,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _dialogItemsSummary(
                        items,
                        selectedIds: selected,
                        onToggle: (billId, checked) {
                          setDialogState(() {
                            if (checked) {
                              selected.add(billId);
                            } else {
                              selected.remove(billId);
                            }
                          });
                        },
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: _inkLight),
                    ),
                  ),
                  ElevatedButton(
                    onPressed:
                        selectedItems.isEmpty
                            ? null
                            : () => Navigator.pop(ctx, selectedItems),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: confirmColor,
                      foregroundColor: _white,
                      disabledBackgroundColor: _inkLighter,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      items.length > 1 && selectedItems.length != items.length
                          ? '$confirmLabel (${selectedItems.length})'
                          : confirmLabel,
                    ),
                  ),
                ],
              );
            },
          ),
    );
    return result;
  }

  Future<_RejectResult?> _rejectReasonDialog(List<ReturnItem> items) async {
    final controller = TextEditingController();
    final selected = <String>{for (final it in items) it.billId};

    final result = await showDialog<_RejectResult>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, setDialogState) {
              final selectedItems =
                  items.where((it) => selected.contains(it.billId)).toList();
              return AlertDialog(
                backgroundColor: _white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                title: const Text(
                  'Reject Return',
                  style: TextStyle(fontWeight: FontWeight.w800, color: _ink),
                ),
                content: SizedBox(
                  width: double.maxFinite,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Are you sure you want to reject this return?',
                        style: TextStyle(
                          color: _inkLight,
                          fontSize: 13.5,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _dialogItemsSummary(
                        items,
                        selectedIds: selected,
                        onToggle: (billId, checked) {
                          setDialogState(() {
                            if (checked) {
                              selected.add(billId);
                            } else {
                              selected.remove(billId);
                            }
                          });
                        },
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: controller,
                        autofocus: true,
                        maxLines: 2,
                        decoration: InputDecoration(
                          hintText: 'Reason for rejection',
                          filled: true,
                          fillColor: _surface,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: _inkLight),
                    ),
                  ),
                  ElevatedButton(
                    onPressed:
                        selectedItems.isEmpty
                            ? null
                            : () {
                              final reason = controller.text.trim();
                              Navigator.pop(
                                ctx,
                                _RejectResult(
                                  reason: reason.isEmpty ? 'return' : reason,
                                  items: selectedItems,
                                ),
                              );
                            },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _danger,
                      foregroundColor: _white,
                      disabledBackgroundColor: _inkLighter,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      items.length > 1 && selectedItems.length != items.length
                          ? 'Reject (${selectedItems.length})'
                          : 'Reject',
                    ),
                  ),
                ],
              );
            },
          ),
    );
    return result;
  }

  // ── Approve ───────────────────────────────────────────────────────────────
  Future<void> _approveOrder(ReturnOrder order) async {
    final selectedItems = await _confirmDialog(
      title: 'Approve Return',
      questionLine:
          'Are you sure you want to approve the return for Order #${order.guoruId}?',
      items: order.items,
      confirmLabel: 'Approve',
      confirmColor: _success,
    );
    if (selectedItems == null || selectedItems.isEmpty || !mounted) return;

    await _ensureCurrentEmployee();
    if (!mounted) return;

    setState(() {
      _processingGuoruId = order.guoruId;
      _processingAction = 'approve';
    });
    try {
      final vcon = <String, dynamic>{
        'user_id': order.userId,
        'user_name': order.userName,
        'guoru_id': order.guoruId,
        'return_approved_by': _currentEmployeeId,
        'return_approved_name': _currentEmployeeName,
        'orders': selectedItems.map((it) => {'bill_id': it.billId}).toList(),
      };

      final res = await _apiService.callApi(
        requestTag: 'return_approve',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;
      if (res['error'] == true) {
        _showSnack(
          res['message']?.toString() ?? 'Failed to approve return',
          success: false,
        );
        return;
      }
      _showSnack(res['message']?.toString() ?? 'Return approved successfully');
      await _loadReturns();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    } finally {
      if (mounted) {
        setState(() {
          _processingGuoruId = null;
          _processingAction = null;
        });
      }
    }
  }

  // ── Reject ────────────────────────────────────────────────────────────────
  Future<void> _rejectOrder(ReturnOrder order) async {
    final result = await _rejectReasonDialog(order.items);
    if (result == null || !mounted) return;

    await _ensureCurrentEmployee();
    if (!mounted) return;

    setState(() {
      _processingGuoruId = order.guoruId;
      _processingAction = 'reject';
    });
    try {
      final vcon = <String, dynamic>{
        'user_id': order.userId,
        'user_name': order.userName,
        'guoru_id': order.guoruId,
        'return_canceled_by': _currentEmployeeId,
        'return_canceled_name': _currentEmployeeName,
        'return_canceled_reason': result.reason,
        'orders': result.items.map((it) => {'bill_id': it.billId}).toList(),
      };

      final res = await _apiService.callApi(
        requestTag: 'hiviun_return_cancel',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;
      if (res['error'] == true) {
        _showSnack(
          res['message']?.toString() ?? 'Failed to reject return',
          success: false,
        );
        return;
      }
      _showSnack(res['message']?.toString() ?? 'Return rejected successfully');
      await _loadReturns();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    } finally {
      if (mounted) {
        setState(() {
          _processingGuoruId = null;
          _processingAction = null;
        });
      }
    }
  }

  // ── Complete ──────────────────────────────────────────────────────────────
  Future<void> _completeOrder(ReturnOrder order) async {
    final selectedItems = await _confirmDialog(
      title: 'Complete Return',
      questionLine:
          'Are you sure you want to mark Order #${order.guoruId} as completed? This generates the sales return.',
      items: order.items,
      confirmLabel: 'Complete',
      confirmColor: _indigo,
    );
    if (selectedItems == null || selectedItems.isEmpty || !mounted) return;

    await _ensureCurrentEmployee();
    if (!mounted) return;

    setState(() {
      _processingGuoruId = order.guoruId;
      _processingAction = 'complete';
    });
    try {
      final vcon = <String, dynamic>{
        'user_id': order.userId,
        'user_name': order.userName,
        'guoru_id': order.guoruId,
        'return_complete_by': _currentEmployeeId,
        'return_complete_name': _currentEmployeeName,
        'orders':
            selectedItems
                .map(
                  (it) => {
                    'bill_id': it.billId,
                    'product_category_id': it.productCategoryId,
                    'product_category_name': it.productCategoryName,
                    'product_id': it.productId,
                    'product_name': it.productName,
                    'unit_id': it.unitId,
                    'unit_name': it.unitName,
                    // No separate "quick-sale" product mapping is returned by
                    // return_list, so we fall back to the same product id/name.
                    'qs_product_id': it.productId,
                    'qs_product_name': it.productName,
                    'qty': _fmtQtyForApi(it.qty),
                    'rate': it.rate.toStringAsFixed(2),
                    'price': it.price.toStringAsFixed(2),
                    'bill_date': it.billDate,
                    'bill_noon': it.billNoon,
                    'staff_id': order.addedStaffId,
                    'staff_name': '',
                    'allus_id': it.allusId,
                  },
                )
                .toList(),
      };

      final res = await _apiService.callApi(
        requestTag: 'return_complete_approve',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;
      if (res['error'] == true) {
        _showSnack(
          res['message']?.toString() ?? 'Failed to complete return',
          success: false,
        );
        return;
      }
      _showSnack(res['message']?.toString() ?? 'Return completed successfully');
      await _loadReturns();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    } finally {
      if (mounted) {
        setState(() {
          _processingGuoruId = null;
          _processingAction = null;
        });
      }
    }
  }

  String _fmtQtyForApi(double qty) =>
      qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toString();

  void _goToPage(int page) {
    if (page < 1 || page > _totalPages || page == _currentPage || _isLoading)
      return;
    HapticFeedback.selectionClick();
    setState(() => _currentPage = page);
    _loadReturns();
  }

  void _selectTab(_StatusTab tab) {
    // "All" is disabled as a filter — it's shown top row purely as a
    // read-only total count, not a selectable status.
    if (tab.actionType == 'all') return;
    if (tab.actionType == _actionType) return;
    HapticFeedback.selectionClick();
    setState(() {
      _actionType = tab.actionType;
      _currentPage = 1;
    });
    _loadReturns();
  }

  void _onSearchChanged(String v) {
    _search = v;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      setState(() => _currentPage = 1);
      _loadReturns();
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            Container(height: 6, color: _white),
            _buildFilterBar(),
            _buildStatusTabs(),
            Expanded(
              child:
                  _isLoading
                      ? _buildShimmer()
                      : _errorMessage.isNotEmpty
                      ? _buildError()
                      : _orders.isEmpty
                      ? _buildEmpty()
                      : _buildList(),
            ),
          ],
        ),
      ),
    );
  }

  // ── AppBar ──────────────────────────────────────────────────────────────────
  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: _white,
        border: const Border(bottom: BorderSide(color: _border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          // Back button — plain arrow, no background card.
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
              Icons.assignment_return_rounded,
              size: 18,
              color: _white,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Order Returns',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (_totalPages > 1) ...[
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32),
              icon: Icon(
                Icons.chevron_left_rounded,
                size: 26,
                color: _currentPage > 1 ? _accent : _inkLighter,
              ),
              onPressed:
                  _currentPage > 1 && !_isLoading
                      ? () => _goToPage(_currentPage - 1)
                      : null,
            ),
            Text(
              '$_currentPage/$_totalPages',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32),
              icon: Icon(
                Icons.chevron_right_rounded,
                size: 26,
                color: _currentPage < _totalPages ? _accent : _inkLighter,
              ),
              onPressed:
                  _currentPage < _totalPages && !_isLoading
                      ? () => _goToPage(_currentPage + 1)
                      : null,
            ),
          ],
        ],
      ),
    );
  }

  // ── Summary Cards (circular counters, value inside the ring) ────────────
  Widget _buildStatusTabs() {
    return Container(
      decoration: BoxDecoration(
        color: _white,
        border: const Border(bottom: BorderSide(color: _border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children:
            _kStatusTabs.map((tab) {
              final isActive = tab.actionType == _actionType;
              final isDisabled = tab.actionType == 'all';
              final count = tab.count(_summary);
              // "All" is shown as a read-only total — muted palette, no
              // highlight, and taps are ignored (see _selectTab).
              final Color tabColor = isDisabled ? _inkLighter : tab.color;
              return GestureDetector(
                onTap: isDisabled ? null : () => _selectTab(tab),
                child: Opacity(
                  opacity: isDisabled ? 0.55 : 1,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isActive ? tabColor : _white,
                          border: Border.all(
                            color: tabColor,
                            width: isActive ? 0 : 2.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: tabColor.withOpacity(
                                isActive ? 0.32 : 0.16,
                              ),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: isActive ? _white : tabColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      SizedBox(
                        width: 48,
                        child: Text(
                          tab.label,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            color: isActive ? tabColor : _inkLight,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
      ),
    );
  }

  // Whether any filter (date and/or status) is currently active — drives the
  // filter button's highlighted state. 'return_request_list' is now the
  // default landing filter (All is disabled), so that's the baseline instead
  // of 'all'.
  bool get _hasActiveFilters =>
      _selectedDate != null || _actionType != 'return_request_list';

  // ── Filter Bar (search + trailing filter button that opens the bottom sheet) ──
  Widget _buildFilterBar() {
    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                style: const TextStyle(fontSize: 13.5, color: _ink),
                decoration: InputDecoration(
                  hintText: 'Search order, customer…',
                  hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: _accent,
                    size: 18,
                  ),
                  suffixIcon:
                      _search.isNotEmpty
                          ? IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: _inkLight,
                            ),
                            onPressed: () {
                              _searchController.clear();
                              _onSearchChanged('');
                            },
                          )
                          : null,
                  filled: true,
                  fillColor: _surface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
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
                    borderSide: const BorderSide(color: _accent, width: 1.5),
                  ),
                ),
                onChanged: _onSearchChanged,
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _openFilterSheet,
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _hasActiveFilters ? _accent : _surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _hasActiveFilters ? _accent : _border,
                  ),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 20,
                      color: _hasActiveFilters ? _white : _inkLight,
                    ),
                    if (_hasActiveFilters)
                      Positioned(
                        top: -3,
                        right: -3,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: _danger,
                            shape: BoxShape.circle,
                          ),
                        ),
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

  // ── Filters Bottom Sheet (date + status) ─────────────────────────────────
  Future<void> _openFilterSheet() async {
    HapticFeedback.lightImpact();
    DateTime? tempDate = _selectedDate;
    String tempActionType = _actionType;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Container(
              decoration: const BoxDecoration(
                color: _white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              ),
              padding: EdgeInsets.fromLTRB(
                18,
                12,
                18,
                MediaQuery.of(ctx).viewInsets.bottom + 18,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: _border,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Apply Filters',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setSheetState(() {
                            tempDate = null;
                            // 'all' is disabled as a selectable filter — reset
                            // falls back to the same default as page load.
                            tempActionType = 'return_request_list';
                          });
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          child: Text(
                            'Reset',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _accent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Date',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: _inkLight,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: tempDate ?? DateTime.now(),
                        firstDate: DateTime(2024),
                        lastDate: DateTime.now(),
                        builder:
                            (dCtx, child) => Theme(
                              data: Theme.of(dCtx).copyWith(
                                colorScheme: const ColorScheme.light(
                                  primary: _accent,
                                  onPrimary: _white,
                                  surface: _white,
                                  onSurface: _ink,
                                ),
                              ),
                              child: child!,
                            ),
                      );
                      if (picked != null) {
                        setSheetState(() => tempDate = picked);
                      }
                    },
                    child: Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: tempDate != null ? _accentSoft : _surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: tempDate != null ? _accent : _border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.calendar_month_rounded,
                            size: 18,
                            color: tempDate != null ? _accent : _inkLighter,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              tempDate != null
                                  ? _fmtDisplay(tempDate!)
                                  : 'Any date',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: tempDate != null ? _accent : _inkLight,
                              ),
                            ),
                          ),
                          if (tempDate != null)
                            GestureDetector(
                              onTap: () => setSheetState(() => tempDate = null),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: _inkLight,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'Status',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: _inkLight,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children:
                        _kStatusTabs.where((t) => t.actionType != 'all').map((
                          tab,
                        ) {
                          final isSelected = tab.actionType == tempActionType;
                          return GestureDetector(
                            onTap: () {
                              // 'all' is disabled — tapping the already-
                              // selected chip is a no-op instead of
                              // deselecting back to 'all'; exactly one
                              // status stays chosen at all times.
                              if (isSelected) return;
                              HapticFeedback.selectionClick();
                              setSheetState(() {
                                tempActionType = tab.actionType;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected ? tab.color : _surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isSelected ? tab.color : _border,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    tab.icon,
                                    size: 15,
                                    color: isSelected ? _white : tab.color,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    tab.label,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: isSelected ? _white : _inkLight,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: _white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        setState(() {
                          _selectedDate = tempDate;
                          _actionType = tempActionType;
                          _currentPage = 1;
                        });
                        _loadReturns();
                      },
                      child: const Text(
                        'Apply Filters',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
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

  // ── List ───────────────────────────────────────────────────────────────────
  Widget _buildList() {
    return RefreshIndicator(
      color: _accent,
      onRefresh: _loadReturns,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        itemCount: _orders.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (ctx, i) {
          final order = _orders[i];
          final serial = (_currentPage - 1) * _perPage + i + 1;
          return _ReturnOrderCard(
            order: order,
            serialNo: serial,
            formatCurrency: _formatIndianCurrency,
            onTap: null,
            onReject: () => _rejectOrder(order),
            onApprove: () => _approveOrder(order),
            onComplete: () => _completeOrder(order),
            isProcessing: _processingGuoruId == order.guoruId,
            processingAction:
                _processingGuoruId == order.guoruId ? _processingAction : null,
            onImageTap: _openImageViewer,
          );
        },
      ),
    );
  }

  // ── Shimmer ────────────────────────────────────────────────────────────────
  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, __) => const _ShimmerCard(),
    );
  }

  // ── Error ──────────────────────────────────────────────────────────────────
  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [_danger.withOpacity(0.1), _warning.withOpacity(0.1)],
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 36,
                color: _danger,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Could not load returns',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: _loadReturns,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_accent, _accentDeep],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: _accent.withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, color: _white, size: 16),
                    SizedBox(width: 6),
                    Text(
                      'Retry',
                      style: TextStyle(
                        color: _white,
                        fontSize: 13,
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
    );
  }

  // ── Empty ──────────────────────────────────────────────────────────────────
  Widget _buildEmpty() {
    final tab = _kStatusTabs.firstWhere(
      (t) => t.actionType == _actionType,
      orElse: () => _kStatusTabs.first,
    );
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [_accentSoft, _purple.withOpacity(0.1)],
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.inbox_rounded, color: _accent, size: 36),
            ),
            const SizedBox(height: 16),
            Text(
              'No ${tab.label.toLowerCase()} returns',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _selectedDate != null ? _fmtDisplay(_selectedDate!) : 'All dates',
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
            if (_search.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Filtered by: "$_search"',
                style: const TextStyle(fontSize: 12, color: _accent),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Detail Bottom Sheet ───────────────────────────────────────────────────
  void _showOrderDetail(ReturnOrder order) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => DraggableScrollableSheet(
            initialChildSize: 0.85,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            expand: false,
            builder:
                (ctx, scrollController) => Container(
                  decoration: const BoxDecoration(
                    color: _white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  child: Column(
                    children: [
                      const SizedBox(height: 10),
                      Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: _border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [_accent, _accentDeep],
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Center(
                                child: Text(
                                  order.userName.isNotEmpty
                                      ? order.userName[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: _white,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    order.userName.isNotEmpty
                                        ? order.userName
                                        : '—',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: _ink,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    order.guoruId,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: _inkLight,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            _StatusPill(stage: order.currentStage),
                            IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                color: _inkLight,
                                size: 20,
                              ),
                              onPressed: () => Navigator.pop(ctx),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1, color: _border),
                      Expanded(
                        child: _OrderDetailItemsList(
                          items: order.items,
                          scrollController: scrollController,
                          formatCurrency: _formatIndianCurrency,
                          onImageTap: _openImageViewer,
                        ),
                      ),
                    ],
                  ),
                ),
          ),
    );
  }

  void _openImageViewer(List<String> urls, int initialIndex) {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black.withOpacity(0.92),
        pageBuilder:
            (_, __, ___) =>
                _ImageViewerScreen(urls: urls, initialIndex: initialIndex),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DATE / TIME FORMATTING — "23 Feb 2026" · 12-hour clock with AM/PM
// ─────────────────────────────────────────────────────────────────────────────
const List<String> _monthShort = [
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

String _prettyDate(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '';
  final cleaned = raw.trim().split(' ').first;
  DateTime? dt;
  final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(cleaned);
  final dmy = RegExp(r'^(\d{1,2})-(\d{1,2})-(\d{4})$').firstMatch(cleaned);
  final dmySlash = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(cleaned);
  if (iso != null) {
    dt = DateTime(
      int.parse(iso.group(1)!),
      int.parse(iso.group(2)!),
      int.parse(iso.group(3)!),
    );
  } else if (dmy != null) {
    dt = DateTime(
      int.parse(dmy.group(3)!),
      int.parse(dmy.group(2)!),
      int.parse(dmy.group(1)!),
    );
  } else if (dmySlash != null) {
    dt = DateTime(
      int.parse(dmySlash.group(3)!),
      int.parse(dmySlash.group(2)!),
      int.parse(dmySlash.group(1)!),
    );
  }
  dt ??= DateTime.tryParse(cleaned);
  if (dt == null) return raw;
  return '${dt.day} ${_monthShort[dt.month - 1]} ${dt.year}';
}

String _prettyTime(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '';
  final cleaned = raw.trim();
  // Handles plain "HH:mm", "HH:mm:ss", or a full "DD/MM/YYYY hh:mm:ss AM/PM"
  // datetime string — always pulls out just the time portion.
  final match = RegExp(
    r'(\d{1,2}):(\d{2})(?::\d{2})?\s*(AM|PM)?',
    caseSensitive: false,
  ).firstMatch(cleaned);
  if (match == null) return raw;
  final h = int.tryParse(match.group(1)!);
  final m = match.group(2);
  if (h == null || m == null) return raw;
  final explicitPeriod = match.group(3)?.toUpperCase();
  final period = explicitPeriod ?? (h >= 12 ? 'PM' : 'AM');
  var h12 = h % 12;
  if (h12 == 0) h12 = 12;
  return '$h12:$m $period';
}

// ─────────────────────────────────────────────────────────────────────────────
// ITEM DETAIL LIST — only one product is expanded at a time. Tapping a
// product name opens that product alone (tracking + photos + reason) and
// collapses whichever one was open before.
// ─────────────────────────────────────────────────────────────────────────────
// ─────────────────────────────────────────────────────────────────────────────
// ITEM LIST — compact product rows. Tap a product name to open a
// dedicated "Order Tracking" sheet for that product alone.
// ─────────────────────────────────────────────────────────────────────────────
class _OrderDetailItemsList extends StatelessWidget {
  final List<ReturnItem> items;
  final ScrollController scrollController;
  final String Function(double) formatCurrency;
  final void Function(List<String> urls, int initialIndex) onImageTap;

  const _OrderDetailItemsList({
    required this.items,
    required this.scrollController,
    required this.formatCurrency,
    required this.onImageTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder:
          (_, i) => _ReturnItemRow(
            item: items[i],
            formatCurrency: formatCurrency,
            onImageTap: onImageTap,
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ITEM ROW — product summary card. Tapping the product name opens that
// product's own "Order Tracking" bottom sheet (tracking + photos + reason).
// ─────────────────────────────────────────────────────────────────────────────
class _ReturnItemRow extends StatelessWidget {
  final ReturnItem item;
  final String Function(double) formatCurrency;
  final void Function(List<String> urls, int initialIndex) onImageTap;

  const _ReturnItemRow({
    required this.item,
    required this.formatCurrency,
    required this.onImageTap,
  });

  Widget _miniStat(String label, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              color: _inkLight,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              color: _ink,
              fontWeight: FontWeight.w700,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Tap the product name to open ONLY this product's tracking ──
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap:
                      () =>
                          _openProductTrackingSheet(context, item, onImageTap),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              item.productName,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: _accent,
                                decoration: TextDecoration.underline,
                                decorationColor: _accentSoft,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.local_shipping_outlined,
                            size: 16,
                            color: _accent,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.productCategoryName,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: _inkLight,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _StatusPill(stage: item.currentStage),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _miniStat(
                'Qty',
                '${_fmtQtyByUnit(item.qty, item.unitName)} ${item.unitName}'
                    .trim(),
              ),
              const SizedBox(width: 16),
              _miniStat('Rate', formatCurrency(item.rate)),
              const SizedBox(width: 16),
              _miniStat('Value', formatCurrency(item.price)),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT TRACKING SHEET — opened per product, on top of the order sheet.
// Shows ONLY the tapped product: tracking timeline (with photos), then the
// return reason.
// ─────────────────────────────────────────────────────────────────────────────
void _openProductTrackingSheet(
  BuildContext context,
  ReturnItem item,
  void Function(List<String> urls, int initialIndex) onImageTap,
) {
  HapticFeedback.lightImpact();
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder:
        (ctx) => DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.92,
          expand: false,
          builder:
              (ctx, scrollController) => Container(
                decoration: const BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: _border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: _accentSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.local_shipping_rounded,
                              color: _accent,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Order Tracking',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.productName,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: _inkLight,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              color: _inkLight,
                              size: 20,
                            ),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: _border),
                    Expanded(
                      child: ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                        children: [
                          if (item.returnRequestReason.isNotEmpty ||
                              (item.isCanceled &&
                                  item.returnCanceledReason.isNotEmpty)) ...[
                            RichText(
                              text: TextSpan(
                                children: [
                                  const TextSpan(
                                    text: 'Reason : ',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: _ink,
                                    ),
                                  ),
                                  TextSpan(
                                    text:
                                        item.isCanceled &&
                                                item
                                                    .returnCanceledReason
                                                    .isNotEmpty
                                            ? item.returnCanceledReason
                                            : item.returnRequestReason,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: _ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          if (item.imagePaths.isNotEmpty) ...[
                            const Text(
                              'Photos',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: _ink,
                              ),
                            ),
                            const SizedBox(height: 10),
                            _ProductImageStrip(
                              paths: item.imagePaths,
                              onImageTap: onImageTap,
                            ),
                            const SizedBox(height: 18),
                          ],
                          _TrackingTimeline(stages: item.tracking),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
        ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT IMAGE STRIP — used inside the product tracking sheet.
// ─────────────────────────────────────────────────────────────────────────────
class _ProductImageStrip extends StatelessWidget {
  final List<String> paths;
  final void Function(List<String> urls, int initialIndex) onImageTap;

  const _ProductImageStrip({required this.paths, required this.onImageTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 72,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: paths.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final url = ApiService.stockImageProxyUrl(paths[i]);
          return GestureDetector(
            onTap:
                () => onImageTap(
                  paths.map((p) => ApiService.stockImageProxyUrl(p)).toList(),
                  i,
                ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                url,
                width: 72,
                height: 72,
                fit: BoxFit.cover,
                loadingBuilder:
                    (_, child, progress) =>
                        progress == null
                            ? child
                            : Container(
                              width: 72,
                              height: 72,
                              color: _accentSoft,
                              child: const Center(
                                child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: _accent,
                                  ),
                                ),
                              ),
                            ),
                errorBuilder:
                    (_, __, ___) => Container(
                      width: 72,
                      height: 72,
                      color: _surface,
                      child: const Icon(
                        Icons.broken_image_rounded,
                        color: _inkLighter,
                        size: 20,
                      ),
                    ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ORDER CARD
// ─────────────────────────────────────────────────────────────────────────────
class _ReturnOrderCard extends StatelessWidget {
  final ReturnOrder order;
  final int serialNo;
  final String Function(double) formatCurrency;
  final VoidCallback? onTap;
  final VoidCallback? onReject;
  final VoidCallback? onApprove;
  final VoidCallback? onComplete;
  final bool isProcessing;
  // Which specific button ('approve' | 'reject' | 'complete') triggered the
  // in-flight call for this order — so only that button shows a spinner.
  final String? processingAction;
  final void Function(List<String> urls, int initialIndex)? onImageTap;

  const _ReturnOrderCard({
    required this.order,
    required this.serialNo,
    required this.formatCurrency,
    this.onTap,
    this.onReject,
    this.onApprove,
    this.onComplete,
    this.isProcessing = false,
    this.processingAction,
    this.onImageTap,
  });

  String _fmtDDMMYYYY(String raw) {
    if (raw.isEmpty) return raw;
    try {
      final datePart = raw.split(' ').first;
      final parts = datePart.split('-');
      if (parts.length != 3) return raw;
      return '${parts[2]}-${parts[1]}-${parts[0]}';
    } catch (_) {
      return raw;
    }
  }

  // Only the display drops the first 5 chars — order.userId itself is untouched.
  String get _shortUserId {
    final id = order.userId;
    return id.length > 5 ? id.substring(5) : id;
  }

  String _fmtOrderedDate(String raw) {
    if (raw.isEmpty) return '—';
    final datePart = raw.split(' ').first;
    if (datePart.contains('/')) return datePart;
    return _fmtDDMMYYYY(datePart);
  }

  String _fmtQty(double qty, String unit) => _fmtQtyByUnit(qty, unit);

  Widget _infoItem({
    required IconData icon,
    required String text,
    required Color color,
    VoidCallback? onTap,
  }) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              color: onTap != null ? color : _inkLight,
              fontWeight: FontWeight.w600,
              decoration:
                  onTap != null
                      ? TextDecoration.underline
                      : TextDecoration.none,
              decorationColor: color.withOpacity(0.4),
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    if (onTap == null) return content;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: content,
    );
  }

  Future<void> _callNumber(BuildContext context, String number) async {
    // Keep only digits and a leading '+' (removes spaces, dashes, brackets).
    final cleaned = number.trim().replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;

    final uri = Uri.parse('tel:$cleaned');
    var launched = false;
    try {
      // Don't gate on canLaunchUrl(): on Android 11+ / iOS it returns false
      // unless the manifest declares the tel scheme, even when a dialer exists.
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }

    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to open dialer for $cleaned')),
      );
    }
  }

  Widget _buildActionRow() {
    final stage = order.currentStage.toLowerCase();

    // requested → Reject + Approve (both visible)
    if (stage == 'requested') {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Row(
          children: [
            Expanded(
              child: _actionBtn(
                label: 'REJECT',
                filled: false,
                color: _danger,
                onTap: onReject,
                action: 'reject',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _actionBtn(
                label: 'APPROVE',
                filled: true,
                color: _success,
                onTap: onApprove,
                action: 'approve',
              ),
            ),
          ],
        ),
      );
    }

    // picked_up → Complete only (visible)
    if (stage == 'picked_up') {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: _actionBtn(
          label: 'COMPLETE',
          filled: true,
          color: _indigo,
          onTap: onComplete,
          action: 'complete',
        ),
      );
    }

    // All other stages (approved, completed, canceled, rejected) → HIDE EVERYTHING
    return const SizedBox.shrink();
  }

  Widget _actionBtn({
    required String label,
    required bool filled,
    required Color color,
    VoidCallback? onTap,
    bool enabled = true,
    String? action,
  }) {
    // Muted palette for disabled "status" buttons (APPROVED / COMPLETED / REJECTED).
    final Color effectiveColor = enabled ? color : _inkLighter;
    // Only the button whose action actually triggered the call shows a
    // spinner — the sibling button just gets disabled (no spinner) so
    // tapping Approve doesn't also spin Reject, and vice versa.
    final bool showSpinner =
        enabled && isProcessing && processingAction == action;

    return GestureDetector(
      onTap: enabled && !isProcessing ? onTap : null,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? (enabled ? color : _surface) : _white,
          borderRadius: BorderRadius.circular(10),
          border:
              filled
                  ? null
                  : Border.all(
                    color: enabled ? color.withOpacity(0.4) : _border,
                  ),
          boxShadow:
              filled && enabled
                  ? [
                    BoxShadow(
                      color: color.withOpacity(0.25),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                  : null,
        ),
        child:
            showSpinner
                ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: filled ? _white : color,
                  ),
                )
                : Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (!enabled) ...[
                      Icon(
                        label == 'REJECTED'
                            ? Icons.cancel_rounded
                            : Icons.check_circle_rounded,
                        size: 14,
                        color: effectiveColor,
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color:
                            filled
                                ? (enabled ? _white : effectiveColor)
                                : effectiveColor,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _border.withOpacity(0.3)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header (matches the card's white background) ───────────
            Container(
              width: double.infinity,
              color: _white,
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Avatar, name + cluster (grouped like the reference), badge ──
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Rectangular avatar with serial number.
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_accent, _accentDeep],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(9),
                          boxShadow: [
                            BoxShadow(
                              color: _accent.withOpacity(0.22),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            '$serialNo',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: _white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              order.userName.isNotEmpty ? order.userName : '—',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              order.userId.isNotEmpty ? _shortUserId : '—',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: _inkLight,
                                fontWeight: FontWeight.w500,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _StatusPill(stage: order.currentStage),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Mobile (tap to call) · Cluster · Lat/Long — one row
                  Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: _infoItem(
                          icon: Icons.call_outlined,
                          text:
                              order.mobileNumber.isNotEmpty
                                  ? order.mobileNumber
                                  : '—',
                          color: _accent,
                          onTap:
                              order.mobileNumber.isNotEmpty
                                  ? () =>
                                      _callNumber(context, order.mobileNumber)
                                  : null,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 12,
                        color: _border,
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      Expanded(
                        flex: order.latLong.isNotEmpty ? 3 : 4,
                        child: _infoItem(
                          icon: Icons.store_mall_directory_outlined,
                          text:
                              order.clusterName.isNotEmpty
                                  ? order.clusterName
                                  : '—',
                          color: _inkLight,
                        ),
                      ),
                      if (order.latLong.isNotEmpty) ...[
                        Container(
                          width: 1,
                          height: 12,
                          color: _border,
                          margin: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        Expanded(
                          flex: 3,
                          child: _infoItem(
                            icon: Icons.location_on_outlined,
                            text: order.latLong,
                            color: _inkLight,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            // ── Divider (separates header from items now the strip is white) ─
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: Divider(height: 1, color: _border),
            ),
            // ── Items (collapses to 2 + "N more" when longer) ───────────
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              child: _ReturnItemsList(
                guoruId: order.guoruId,
                items: order.items,
                formatCurrency: formatCurrency,
                fmtQty: _fmtQty,
                onImageTap: onImageTap,
              ),
            ),
            // ── Divider (inset, doesn't touch the card corners) ────────
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: Divider(height: 1, color: _border),
            ),
            // ── Ordered date + total return value — aligned as a footer
            // row under the Rate / Price columns above (same 8 + 54 + 8 + 58
            // layout as each item row) ──────────────────────────────────
            Padding(
              padding: EdgeInsets.fromLTRB(
                14,
                10,
                14,
                order.deliveryClusterName.isNotEmpty ? 4 : 14,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      'Ordered: ${_fmtOrderedDate(order.date)}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: _inkLighter,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const SizedBox(
                    width: 54,
                    child: Text(
                      'Total',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _inkLighter,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 58,
                    child: Text(
                      formatCurrency(order.orderReturnValue),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ),
                  // Matches the chevron + gap width in each item row (4 + 18)
                  // so this row's Rate/Price columns line up exactly.
                  const SizedBox(width: 22),
                ],
              ),
            ),
            // ── Delivery cluster name — shown only when the order has
            // been assigned to a delivery cluster ───────────────────────
            if (order.deliveryClusterName.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: Row(
                  children: [
                    const Icon(
                      Icons.local_shipping_outlined,
                      size: 12,
                      color: _inkLighter,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'Cluster: ${order.deliveryClusterName}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: _inkLighter,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            // ── Action buttons — adapt to the order's current stage ──────
            _buildActionRow(),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// EXPANDABLE ITEMS LIST — shows first 2 items, then a "+N more" toggle
// ─────────────────────────────────────────────────────────────────────────────
class _ReturnItemsList extends StatefulWidget {
  final String guoruId;
  final List<ReturnItem> items;
  final String Function(double) formatCurrency;
  final String Function(double, String) fmtQty;
  final void Function(List<String> urls, int initialIndex)? onImageTap;

  const _ReturnItemsList({
    required this.guoruId,
    required this.items,
    required this.formatCurrency,
    required this.fmtQty,
    this.onImageTap,
  });

  @override
  State<_ReturnItemsList> createState() => _ReturnItemsListState();
}

class _ReturnItemsListState extends State<_ReturnItemsList> {
  static const int _collapsedCount = 2;
  bool _expanded = false;

  // Tap a product row → opens that ONE product's "Order Tracking" bottom
  // sheet (timeline + photos), same as before. The arrow is just a visual
  // affordance — it doesn't expand anything inline.
  void _openTracking(ReturnItem item) {
    _openProductTrackingSheet(context, item, widget.onImageTap ?? (urls, i) {});
  }

  Widget _itemRow(ReturnItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openTracking(item),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: _accentSoft,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${widget.fmtQty(item.qty, item.unitName)}x',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: _accent,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                item.productName.isNotEmpty ? item.productName : '—',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 54,
              child: Text(
                widget.formatCurrency(item.rate),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: _inkLight,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 58,
              child: Text(
                widget.formatCurrency(item.price),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.keyboard_arrow_right_rounded,
              size: 18,
              color: _accent,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final hasMore = items.length > _collapsedCount;
    final visible =
        _expanded || !hasMore ? items : items.take(_collapsedCount).toList();
    final hiddenCount = items.length - _collapsedCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.guoruId.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.confirmation_number_outlined,
                  size: 12,
                  color: _inkLighter,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    widget.guoruId,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _inkLight,
                      letterSpacing: 0.2,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        for (final item in visible) _itemRow(item),
        if (hasMore)
          GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.add_circle_outline_rounded,
                    size: 14,
                    color: _accent,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _expanded ? 'Show less' : '$hiddenCount more',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STATUS PILL
// ─────────────────────────────────────────────────────────────────────────────
class _StatusPill extends StatelessWidget {
  final String stage;
  const _StatusPill({required this.stage});

  @override
  Widget build(BuildContext context) {
    final color = stageColor(stage);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          stageLabel(stage),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(width: 4),
        Icon(stageIcon(stage), size: 15, color: color),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TRACKING TIMELINE
// ─────────────────────────────────────────────────────────────────────────────
class _TrackingTimeline extends StatelessWidget {
  final List<ReturnTrackingStage> stages;
  const _TrackingTimeline({required this.stages});

  @override
  Widget build(BuildContext context) {
    if (stages.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'No tracking history yet',
          style: TextStyle(fontSize: 12, color: _inkLight),
        ),
      );
    }
    return Column(
      children: List.generate(stages.length, (i) {
        final s = stages[i];
        final isLast = i == stages.length - 1;
        final isDone = s.isDone;
        final isRejected = s.isRejected;
        final color = isRejected ? _danger : (isDone ? _success : _inkLighter);
        final dateTimeText = [
          _prettyDate(s.date),
          _prettyTime(s.time),
        ].where((e) => e.isNotEmpty).join('  •  ');
        final trailingText =
            dateTimeText.isNotEmpty
                ? dateTimeText
                : (isRejected ? 'Rejected' : 'Pending');

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: isDone || isRejected ? color : _white,
                      shape: BoxShape.circle,
                      border: Border.all(color: color, width: 2),
                    ),
                    child: Icon(
                      isRejected
                          ? Icons.close_rounded
                          : (isDone ? Icons.check_rounded : Icons.circle),
                      size: isDone || isRejected ? 14 : 6,
                      color: isDone || isRejected ? _white : _inkLighter,
                    ),
                  ),
                  if (!isLast)
                    Expanded(
                      child: Container(
                        width: 2,
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        color: isDone ? _success.withOpacity(0.35) : _border,
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 22),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          s.stageName.isNotEmpty
                              ? s.stageName
                              : 'Stage ${s.stage}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: isDone || isRejected ? _ink : _inkLight,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            trailingText,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: isDone ? _inkLight : color,
                            ),
                          ),
                          if (s.employeeName != null &&
                              s.employeeName!.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.person_outline_rounded,
                                  size: 11,
                                  color: _inkLight,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  s.employeeName!,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _inkLight,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHIMMER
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
          height: 108,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE4E8F0)),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 120,
                          height: 13,
                          decoration: BoxDecoration(
                            color: c,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: 160,
                          height: 10,
                          decoration: BoxDecoration(
                            color: c,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 70,
                    height: 20,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Container(width: double.infinity, height: 1, color: c),
              const SizedBox(height: 10),
              Container(
                width: 200,
                height: 10,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FULLSCREEN IMAGE VIEWER
// ─────────────────────────────────────────────────────────────────────────────
class _ImageViewerScreen extends StatefulWidget {
  final List<String> urls;
  final int initialIndex;
  const _ImageViewerScreen({required this.urls, required this.initialIndex});

  @override
  State<_ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<_ImageViewerScreen> {
  late PageController _pageController;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _pageController = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: widget.urls.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder:
                (_, i) => InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4,
                  child: Center(
                    child: Image.network(
                      widget.urls[i],
                      fit: BoxFit.contain,
                      loadingBuilder:
                          (_, child, progress) =>
                              progress == null
                                  ? child
                                  : const Center(
                                    child: CircularProgressIndicator(
                                      color: _white,
                                    ),
                                  ),
                      errorBuilder:
                          (_, __, ___) => const Icon(
                            Icons.broken_image_rounded,
                            color: _white,
                            size: 48,
                          ),
                    ),
                  ),
                ),
          ),
          Positioned(
            top: 44,
            right: 16,
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close_rounded, color: _white, size: 20),
              ),
            ),
          ),
          if (widget.urls.length > 1)
            Positioned(
              bottom: 44,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${_index + 1} / ${widget.urls.length}',
                    style: const TextStyle(
                      color: _white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
