// lib/screens/Payment/payment_approver.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// PAYMENT APPROVAL SCREEN
//
// API used:
//   • approval_list  → paginated payment approval list, grouped by user (guoru_id)
//   • get_slots      → slot filter dropdown (Early Morning, Morning, Noon, …)
//   • update_payment_approved_status → approve all items for a user
//
// UX:
//   • Status tabs with live, colourful counters (Total / Requested / Approved)
//     — defaults to the "Requested" tab on load
//   • Date picker with prev/next day arrows + "Today" jump
//   • Slot filter chip integrated directly into the date row layout
//   • Debounced search
//   • Page-based pagination
//   • Each user card shows their products with quantities and amounts
//   • Card tap → full-screen delivery image viewer with payment overlay details.
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';

/// Opens an image URL in a new browser tab (web) / external viewer.
Future<void> _downloadImageUrl(String url) async {
  if (url.isEmpty) return;
  final uri = Uri.parse(url);
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Formats a "yyyy-MM-dd HH:mm:ss" timestamp (e.g. "2026-09-19 13:29:26",
/// as returned by payment_received_at) into "19 Sep 2026, 1:29 PM".
/// Falls back to the raw text if it doesn't parse.
String _formatDateTime(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return trimmed;
  final dt =
      DateTime.tryParse(trimmed) ??
      DateTime.tryParse(trimmed.replaceFirst(' ', 'T'));
  if (dt == null) return trimmed;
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
  var hour12 = dt.hour % 12;
  if (hour12 == 0) hour12 = 12;
  final minute = dt.minute.toString().padLeft(2, '0');
  final ampm = dt.hour >= 12 ? 'PM' : 'AM';
  return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $hour12:$minute $ampm';
}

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

const Color _success = Color(0xFF10B981);
const Color _warning = Color(0xFFF59E0B);
const Color _danger = Color(0xFFEF4444);
const Color _indigo = Color(0xFF6366F1);
const Color _cyan = Color(0xFF06B6D4);
const Color _purple = Color(0xFF8B5CF6);

// ─────────────────────────────────────────────────────────────────────────────
// CURRENCY TEXT HELPER
// Renders the ₹ symbol in a lighter grey with a space before the amount,
// while the amount keeps whatever color/weight the caller passes in.
// ─────────────────────────────────────────────────────────────────────────────
Widget _currencyText(
  String formatted,
  TextStyle valueStyle, {
  TextAlign? textAlign,
  TextOverflow? overflow,
}) {
  final spaceIdx = formatted.indexOf(' ');
  final symbol = spaceIdx == -1 ? '' : formatted.substring(0, spaceIdx);
  final value = spaceIdx == -1 ? formatted : formatted.substring(spaceIdx + 1);
  return Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '$symbol ',
          style: valueStyle.copyWith(color: _inkLighter),
        ),
        TextSpan(text: value, style: valueStyle),
      ],
    ),
    textAlign: textAlign,
    overflow: overflow,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────

class PaymentItem {
  final String productId;
  final String productName;
  final double qty;
  final double qsQty;
  final String qsUnit;
  final double price;
  final double totalAmount;
  final bool paymentApproved;
  final String date;
  final String noon;
  final String slotId;

  final String deliveryImageOne;
  final String deliveryImageTwo;
  final String deliveryImageThree;

  const PaymentItem({
    required this.productId,
    required this.productName,
    required this.qty,
    this.qsQty = 0,
    this.qsUnit = '',
    required this.price,
    required this.totalAmount,
    this.paymentApproved = false,
    this.date = '',
    this.noon = '',
    this.slotId = '',
    this.deliveryImageOne = '',
    this.deliveryImageTwo = '',
    this.deliveryImageThree = '',
  });

  static double _num(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0.0;
  static bool _bool(dynamic v) => v?.toString()?.toLowerCase() == 'true';

  List<String> get deliveryImages => [
    if (deliveryImageOne.isNotEmpty) deliveryImageOne,
    if (deliveryImageTwo.isNotEmpty) deliveryImageTwo,
    if (deliveryImageThree.isNotEmpty) deliveryImageThree,
  ];

  bool get hasDeliveryImage => deliveryImages.isNotEmpty;

  factory PaymentItem.fromJson(Map<String, dynamic> j) => PaymentItem(
    productId: j['product_id']?.toString() ?? '',
    productName: j['product_name']?.toString() ?? '',
    qty: _num(j['qty']),
    qsQty: _num(j['qs_qty']),
    qsUnit: j['qs_unit']?.toString() ?? '',
    price: _num(j['price']),
    totalAmount: _num(j['total_amount']),
    paymentApproved: _bool(j['payment_approved']),
    date: j['date']?.toString() ?? '',
    noon: j['noon']?.toString() ?? '',
    slotId: j['slot_id']?.toString() ?? '',
    deliveryImageOne: j['delivery_image_one']?.toString() ?? '',
    deliveryImageTwo: j['delivery_image_two']?.toString() ?? '',
    deliveryImageThree: j['delivery_image_three']?.toString() ?? '',
  );
}

/// One entry of the order's payment split (`payments[]` from ApprovalList.php).
class PaymentSplit {
  final int installmentNo;
  final double amount;
  final String mode;
  final String paidAt;
  final String paymentId;
  final String note;
  final String staffName;

  const PaymentSplit({
    this.installmentNo = 0,
    this.amount = 0,
    this.mode = '',
    this.paidAt = '',
    this.paymentId = '',
    this.note = '',
    this.staffName = '',
  });

  factory PaymentSplit.fromJson(Map<String, dynamic> j) {
    final received = j['received_by_name']?.toString() ?? '';
    return PaymentSplit(
      installmentNo: PaymentItem._num(j['installment_no']).toInt(),
      amount: PaymentItem._num(j['amount']),
      mode: j['payment_mode']?.toString() ?? '',
      paidAt: j['paid_at']?.toString() ?? '',
      paymentId: j['payment_id']?.toString() ?? '',
      note: j['note']?.toString() ?? '',
      staffName:
          received.isNotEmpty
              ? received
              : j['added_staff_name']?.toString() ?? '',
    );
  }
}

class PaymentApproverUser {
  final String userId;
  final String guoruId;
  final String name;
  final String orderPlacedOn;
  final String statusCode;
  final String paymentMode;
  final double totalOrderValue;
  final String paymentReceivedAt;
  final String paymentReceivedByName;
  final List<PaymentItem> records;

  // Money-payment info (separate from the approval status above):
  // payment_state = 'paid' | 'partially_paid' | 'unpaid'
  final String paymentState;
  final String paymentStateLabel;
  final bool isPartialPayment;
  final double amountPaid;
  final double balanceAmount;
  final List<PaymentSplit> payments;

  const PaymentApproverUser({
    required this.userId,
    required this.guoruId,
    required this.name,
    this.orderPlacedOn = '',
    this.statusCode = '',
    this.paymentMode = '',
    this.totalOrderValue = 0.0,
    this.paymentReceivedAt = '',
    this.paymentReceivedByName = '',
    required this.records,
    this.paymentState = '',
    this.paymentStateLabel = '',
    this.isPartialPayment = false,
    this.amountPaid = 0.0,
    this.balanceAmount = 0.0,
    this.payments = const [],
  });

  // ── payment badge helpers ──────────────────────────────────────────────
  bool get hasPaymentInfo => paymentState.isNotEmpty || isPartialPayment;
  bool get isPaid => paymentState.toLowerCase() == 'paid';
  bool get isPartiallyPaid =>
      !isPaid &&
      (paymentState.toLowerCase() == 'partially_paid' || isPartialPayment);
  // Popup/ⓘ icon depend ONLY on the partial flag, so a now-"Paid" order that
  // was paid in parts still shows its details.
  bool get showPartialInfo =>
      isPartialPayment || paymentState.toLowerCase() == 'partially_paid';

  double get totalAmount =>
      records.fold(0.0, (sum, item) => sum + item.totalAmount);
  int get itemCount => records.length;
  bool get allApproved =>
      statusCode.toUpperCase() == 'APPROVED' ||
      records.every((item) => item.paymentApproved);

  List<String> get allDeliveryImages {
    final out = <String>[];
    for (final r in records) {
      out.addAll(r.deliveryImages);
    }
    return out;
  }

  /// Images from only the first item/record — used for the card's image
  /// popup, which only ever shows the first product's delivery photos.
  List<String> get firstItemImages =>
      records.isNotEmpty ? records.first.deliveryImages : const <String>[];

  factory PaymentApproverUser.fromJson(Map<String, dynamic> j) {
    final paymentStatus =
        (j['payment_status'] as Map?)?.cast<String, dynamic>() ?? {};
    return PaymentApproverUser(
      userId: j['user_id']?.toString() ?? '',
      guoruId: j['guoru_id']?.toString() ?? '',
      name: j['name']?.toString() ?? '',
      orderPlacedOn: j['order_placed_on']?.toString() ?? '',
      statusCode: paymentStatus['status_code']?.toString() ?? '',
      paymentMode: paymentStatus['payment_mode']?.toString() ?? '',
      totalOrderValue: PaymentItem._num(j['total_order_value']),
      paymentReceivedAt: paymentStatus['payment_received_at']?.toString() ?? '',
      paymentReceivedByName:
          paymentStatus['payment_received_by_name']?.toString() ?? '',
      paymentState: j['payment_state']?.toString() ?? '',
      paymentStateLabel: j['payment_state_label']?.toString() ?? '',
      isPartialPayment:
          j['is_partial_payment'] == true ||
          j['is_partial_payment']?.toString() == '1' ||
          j['is_partial_payment']?.toString().toLowerCase() == 'true',
      amountPaid: PaymentItem._num(j['amount_paid']),
      balanceAmount: PaymentItem._num(j['balance_amount']),
      payments:
          (j['payments'] as List? ?? [])
              .whereType<Map>()
              .map((e) => PaymentSplit.fromJson(Map<String, dynamic>.from(e)))
              .toList(),
      records:
          (j['records'] as List? ?? [])
              .whereType<Map>()
              .map((e) => PaymentItem.fromJson(Map<String, dynamic>.from(e)))
              .toList(),
    );
  }
}

class PaymentModeSummary {
  final String mode;
  final int orderCount;
  final double totalValue;
  final double percentage;
  final List<PaymentStaffSummary> byStaff;

  const PaymentModeSummary({
    required this.mode,
    required this.orderCount,
    required this.totalValue,
    required this.percentage,
    this.byStaff = const [],
  });

  static double _num(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0.0;

  factory PaymentModeSummary.fromJson(
    Map<String, dynamic> j,
  ) => PaymentModeSummary(
    mode: j['payment_mode']?.toString() ?? 'Unknown',
    orderCount: int.tryParse(j['order_count']?.toString() ?? '') ?? 0,
    totalValue: _num(j['total_value']),
    percentage: _num(j['percentage_of_total']),
    byStaff:
        (j['by_staff'] as List? ?? [])
            .whereType<Map>()
            .map(
              (e) => PaymentStaffSummary.fromJson(Map<String, dynamic>.from(e)),
            )
            .toList(),
  );
}

class PaymentStaffSummary {
  final String staffId;
  final String staffName;
  final int orderCount;
  final double totalValue;
  final double percentageOfMode;

  const PaymentStaffSummary({
    required this.staffId,
    required this.staffName,
    required this.orderCount,
    required this.totalValue,
    required this.percentageOfMode,
  });

  static double _num(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0.0;

  factory PaymentStaffSummary.fromJson(Map<String, dynamic> j) =>
      PaymentStaffSummary(
        staffId: j['staff_id']?.toString() ?? '',
        staffName: j['staff_name']?.toString() ?? 'Unknown',
        orderCount: int.tryParse(j['order_count']?.toString() ?? '') ?? 0,
        totalValue: _num(j['total_value']),
        percentageOfMode: _num(j['percentage_of_mode']),
      );
}

class PaymentSummary {
  final int total;
  final int requested;
  final int approved;
  final int pending;
  final double totalValue;
  final List<PaymentModeSummary> byMode;

  const PaymentSummary({
    this.total = 0,
    this.requested = 0,
    this.approved = 0,
    this.pending = 0,
    this.totalValue = 0,
    this.byMode = const [],
  });

  static double _num(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0.0;

  factory PaymentSummary.fromContent(Map<String, dynamic> content) {
    final paymentSummary =
        (content['payment_summary'] as Map?)?.cast<String, dynamic>() ?? {};
    // 🔹 status_counts is returned by the API on every response (see
    // ApprovalList.php's getStatusCounts()) and always reflects the
    // Total / Requested / Approved counts for the current date/noon/
    // user/search/slot filters — independent of whichever action_type
    // tab is currently selected. This is what drives the tab badges.
    final statusCounts =
        (content['status_counts'] as Map?)?.cast<String, dynamic>() ?? {};
    final total = int.tryParse(statusCounts['total']?.toString() ?? '') ?? 0;
    final requested =
        int.tryParse(statusCounts['requested']?.toString() ?? '') ?? 0;
    final approved =
        int.tryParse(statusCounts['approved']?.toString() ?? '') ?? 0;
    return PaymentSummary(
      total: total,
      requested: requested,
      approved: approved,
      pending:
          (total - requested - approved) > 0
              ? (total - requested - approved)
              : 0,
      totalValue: _num(paymentSummary['total_value']),
      byMode:
          (paymentSummary['by_mode'] as List? ?? [])
              .whereType<Map>()
              .map(
                (e) =>
                    PaymentModeSummary.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList(),
    );
  }
}

class SlotOption {
  final String slotId;
  final String slotName;
  final String startTimeFormatted;
  final String endTimeFormatted;

  const SlotOption({
    required this.slotId,
    required this.slotName,
    required this.startTimeFormatted,
    required this.endTimeFormatted,
  });

  String get timeRange => '$startTimeFormatted – $endTimeFormatted';

  factory SlotOption.fromJson(Map<String, dynamic> j) => SlotOption(
    slotId: j['slot_id']?.toString() ?? '',
    slotName: j['slot_name']?.toString() ?? '',
    startTimeFormatted: j['start_time_formatted']?.toString() ?? '',
    endTimeFormatted: j['end_time_formatted']?.toString() ?? '',
  );
}

class _StatusTab {
  final String actionType;
  final String label;
  final IconData icon;
  final Color color;
  final int Function(PaymentSummary) count;

  const _StatusTab(
    this.actionType,
    this.label,
    this.icon,
    this.color,
    this.count,
  );
}

final List<_StatusTab> _kStatusTabs = [
  _StatusTab('all', 'Total', Icons.grid_view_rounded, _accent, (s) => s.total),
  _StatusTab(
    'requested',
    'Requested',
    Icons.assignment_return_rounded,
    _warning,
    (s) => s.requested,
  ),
  _StatusTab(
    'approved',
    'Approved',
    Icons.task_alt_rounded,
    _success,
    (s) => s.approved,
  ),
];

class _PaymentStatusMeta {
  final String label;
  final IconData icon;
  final Color color;
  const _PaymentStatusMeta(this.label, this.icon, this.color);
}

_PaymentStatusMeta _paymentStatusMeta(String code) {
  switch (code.toUpperCase()) {
    case 'WAITING_APPROVAL':
      return const _PaymentStatusMeta(
        'Requested',
        Icons.assignment_return_rounded,
        _warning,
      );
    case 'APPROVED':
      return const _PaymentStatusMeta(
        'Approved',
        Icons.task_alt_rounded,
        _success,
      );
    default:
      return const _PaymentStatusMeta(
        'Pending',
        Icons.hourglass_empty_rounded,
        _inkLight,
      );
  }
}

class _PaymentStatusPill extends StatelessWidget {
  final String statusCode;
  const _PaymentStatusPill({required this.statusCode});

  @override
  Widget build(BuildContext context) {
    final meta = _paymentStatusMeta(statusCode);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          meta.label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: meta.color,
          ),
        ),
        const SizedBox(width: 4),
        Icon(meta.icon, size: 15, color: meta.color),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class PaymentApproverScreen extends StatefulWidget {
  const PaymentApproverScreen({super.key});

  @override
  State<PaymentApproverScreen> createState() => _PaymentApproverScreenState();
}

class _PaymentApproverScreenState extends State<PaymentApproverScreen>
    with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'Operations';

  @override
  String getAnalyticsPageName() => 'PaymentApprover';

  final ApiService _apiService = ApiService();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _searchExpanded = false;
  final ScrollController _listScrollController = ScrollController();
  Timer? _searchDebounce;

  List<PaymentApproverUser> _users = [];
  PaymentSummary _summary = const PaymentSummary();

  bool _isLoading = false;
  String _errorMessage = '';

  DateTime? _selectedDate;
  String _search = '';
  String _actionType = 'requested';

  List<SlotOption> _slots = [];
  SlotOption? _selectedSlot;
  bool _loadingSlots = false;

  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  static const int _perPage = 25;

  String? _processingUserId;

  String _currentEmployeeId = '';
  String _currentEmployeeName = '';

  // 'hyviun' | 'velon' — from getEmployeeProfile()['current_business_type'].
  // Sent with update_payment_approved_status so the server picks the brand
  // of the "Payment Approved" email. Empty -> server falls back to hyviun.
  String _currentBusinessType = '';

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
    if (length <= 3) return '₹ $integerPart$decimalPart';
    final lastThree = integerPart.substring(length - 3);
    final remaining = integerPart.substring(0, length - 3);
    final remainingWithCommas = remaining.replaceAllMapped(
      RegExp(r'(\d{1,2})(?=(\d{2})+(?!\d))'),
      (match) => '${match[1]},',
    );
    return '₹ $remainingWithCommas,$lastThree$decimalPart';
  }

  // Same decimal handling as the order tracking screen: whole numbers drop
  // the decimal entirely, fractional values keep only their significant
  // decimal digits (no trailing zeros).
  String _fmtQty(double qty) {
    if (qty == qty.roundToDouble()) return qty.toInt().toString();
    String s = qty.toString();
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '');
      s = s.replaceFirst(RegExp(r'\.$'), '');
    }
    return s;
  }

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _loadCurrentEmployee();
    _loadSlots();
    _loadPaymentApprovers();
  }

  Future<void> _loadCurrentEmployee() async {
    final profile = await _apiService.getEmployeeProfile();
    if (!mounted) return;
    setState(() {
      _currentEmployeeId = profile['employee_id']?.toString() ?? '';
      _currentEmployeeName = profile['name']?.toString() ?? '';
      _currentBusinessType =
          (profile['current_business_type'] ?? '').toString();
    });
  }

  // Fresh business type at approve time (the user may have switched between
  // Hyviun / Velon since the screen opened). A failure here must never block
  // the approval, so fall back to the cached value ('' -> server uses hyviun).
  Future<String> _resolveBusinessType() async {
    var businessType = _currentBusinessType;
    try {
      final profile = await _apiService.getEmployeeProfile();
      businessType = (profile['current_business_type'] ?? '').toString();
      debugPrint(
        '[PaymentApproval] profile keys=${profile.keys.toList()} '
        'current_business_type="$businessType"',
      );
    } catch (e) {
      debugPrint('[PaymentApproval] getEmployeeProfile failed: $e');
    }
    return businessType.trim().toLowerCase();
  }

  Future<void> _loadSlots() async {
    setState(() => _loadingSlots = true);
    try {
      final list = await _apiService.getSlots();
      if (!mounted) return;
      setState(() {
        _slots = list.map(SlotOption.fromJson).toList();
        _loadingSlots = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingSlots = false);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _listScrollController.dispose();
    _searchDebounce?.cancel();
    _removeToast();
    super.dispose();
  }

  Future<void> _loadPaymentApprovers({bool silent = false}) async {
    if (!mounted) return;

    final double? savedOffset =
        silent && _listScrollController.hasClients
            ? _listScrollController.offset
            : null;

    setState(() {
      if (!silent) _isLoading = true;
      _errorMessage = '';
    });

    try {
      final vcon = <String, dynamic>{
        'action_type': _actionType,
        if (_selectedDate != null) 'projection_date': _fmtApi(_selectedDate!),
        'search': _search,
        if (_selectedSlot != null) 'slot_id': _selectedSlot!.slotId,
        'page': _currentPage,
        'per_page': _perPage,
      };

      final res = await _apiService.callApi(
        requestTag: 'approval_list',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      final content = (res['content'] as Map?)?.cast<String, dynamic>() ?? res;

      if (content['error'] == true) {
        setState(() {
          _errorMessage =
              content['message']?.toString() ??
              'Failed to load payment approvals';
          _isLoading = false;
          _users = [];
        });
        return;
      }

      final rawUsers = content['delivery_list'] as List? ?? [];
      final users = <PaymentApproverUser>[];
      for (var item in rawUsers) {
        try {
          if (item is Map) {
            users.add(
              PaymentApproverUser.fromJson(Map<String, dynamic>.from(item)),
            );
          }
        } catch (_) {}
      }

      final pagination = content['pagination'] as Map<String, dynamic>? ?? {};

      setState(() {
        _users = users;
        _summary = PaymentSummary.fromContent(content);
        _currentPage =
            int.tryParse(
              pagination['current_page']?.toString() ??
                  pagination['page']?.toString() ??
                  '',
            ) ??
            _currentPage;
        _totalPages =
            int.tryParse(pagination['total_pages']?.toString() ?? '') ?? 1;
        _totalRecords =
            int.tryParse(pagination['total_records']?.toString() ?? '') ??
            users.length;
        _isLoading = false;
      });

      if (savedOffset != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_listScrollController.hasClients) return;
          final maxExtent = _listScrollController.position.maxScrollExtent;
          _listScrollController.jumpTo(
            savedOffset.clamp(0, maxExtent).toDouble(),
          );
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _users = [];
      });
    }
  }

  // 🔹 Returns whether the payment was actually approved (true) or the flow
  // was cancelled/failed (false). The full-screen image viewer's Approve
  // button awaits this: on true it shows "Next" (more pending payments) or
  // closes (none left) — see _DeliveryImageViewerPageState._handleApprove.
  Future<bool> _approveUser(PaymentApproverUser user) async {
    if (_currentEmployeeId.isEmpty || _currentEmployeeName.isEmpty) {
      _showSnack(
        'Could not verify your session. Please re-login and try again.',
        success: false,
      );
      return false;
    }

    final confirmed = await _showApproveConfirmation(user);
    if (!confirmed || !mounted) return false;

    setState(() => _processingUserId = user.userId);

    try {
      // 'hyviun' | 'velon' — picks the brand of the "Payment Approved" email.
      final businessType = await _resolveBusinessType();

      final vcon = <String, dynamic>{
        'projection_date': _selectedDate != null ? _fmtApi(_selectedDate!) : '',
        'projection_noon':
            user.records.isNotEmpty ? user.records.first.noon : '',
        'user_id': user.userId,
        'guoru_id': user.guoruId,
        'employee_id': _currentEmployeeId,
        'employee_name': _currentEmployeeName,
        'business_type': businessType,
      };

      final res = await _apiService.callApi(
        requestTag: 'update_payment_approved_status',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return false;

      if (res['error'] == true) {
        _showSnack(
          res['message']?.toString() ?? 'Failed to approve payment',
          success: false,
        );
        return false;
      }

      _showSnack(res['message']?.toString() ?? 'Payment approved successfully');
      // Not awaited: the viewer should react to the success right away
      // (show "Next" / close) while the list refreshes in the background.
      _loadPaymentApprovers(silent: true);
      return true;
    } catch (e) {
      if (!mounted) return false;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
      return false;
    } finally {
      if (mounted) setState(() => _processingUserId = null);
    }
  }

  Future<bool> _showApproveConfirmation(PaymentApproverUser user) async {
    int secondsLeft = 5;
    Timer? ticker;
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, setDialogState) {
              ticker ??= Timer.periodic(const Duration(seconds: 1), (t) {
                if (secondsLeft <= 1) {
                  t.cancel();
                  setDialogState(() => secondsLeft = 0);
                } else {
                  setDialogState(() => secondsLeft -= 1);
                }
              });
              final canApprove = secondsLeft <= 0;
              return _buildApproveConfirmationDialog(
                ctx,
                user,
                canApprove: canApprove,
                secondsLeft: secondsLeft,
              );
            },
          ),
    );
    ticker?.cancel();
    return result ?? false;
  }

  Widget _buildApproveConfirmationDialog(
    BuildContext ctx,
    PaymentApproverUser user, {
    required bool canApprove,
    required int secondsLeft,
  }) {
    return AlertDialog(
      backgroundColor: _white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text(
        'Approve Payment',
        style: TextStyle(fontWeight: FontWeight.w800, color: _ink),
      ),
      contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to approve payment for ${user.name}?',
              style: const TextStyle(color: _inkLight, fontSize: 13.5),
            ),
            const SizedBox(height: 14),
            Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.35,
              ),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Scrollbar(
                thumbVisibility: true,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(right: 4),
                  child: Column(
                    children: [
                      for (int i = 0; i < user.records.length; i++) ...[
                        _buildConfirmationItem(user.records[i]),
                        if (i != user.records.length - 1)
                          const Divider(height: 1, color: _border),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Divider(height: 1, color: _border),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text(
                  'Total',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const Spacer(),
                Text(
                  _formatIndianCurrency(user.totalAmount),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: _accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel', style: TextStyle(color: _inkLight)),
        ),
        ElevatedButton(
          onPressed: canApprove ? () => Navigator.pop(ctx, true) : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: canApprove ? _success : _inkLighter,
            foregroundColor: _white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: Text(canApprove ? 'Approve' : 'Approve (${secondsLeft}s)'),
        ),
      ],
    );
  }

  Widget _buildConfirmationItem(PaymentItem item) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: _accentSoft,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '${_fmtQty(item.qty)}x',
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
              item.productName,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            _formatIndianCurrency(item.totalAmount),
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
        ],
      ),
    );
  }

  // Toast is inserted into the ROOT overlay, so it renders in the middle of
  // the screen above any open modal (image viewer / dialog) and keeps showing
  // after that modal closes — same as the Change Log approver.
  OverlayEntry? _toastEntry;
  Timer? _toastTimer;

  void _showSnack(String message, {bool success = true}) {
    if (!mounted) return;
    _removeToast();
    final overlay = Overlay.of(context, rootOverlay: true);
    final entry = OverlayEntry(
      builder:
          (ctx) => _TopToast(
            message: message,
            color: success ? _success : _danger,
            onDismiss: _removeToast,
          ),
    );
    _toastEntry = entry;
    overlay.insert(entry);
    _toastTimer = Timer(const Duration(seconds: 2), () {
      if (identical(_toastEntry, entry)) _removeToast();
    });
  }

  void _removeToast() {
    _toastTimer?.cancel();
    _toastTimer = null;
    _toastEntry?.remove();
    _toastEntry = null;
  }

  void _goToPage(int page) {
    if (page < 1 || page > _totalPages || page == _currentPage || _isLoading)
      return;
    HapticFeedback.selectionClick();
    setState(() => _currentPage = page);
    _loadPaymentApprovers();
  }

  void _selectTab(_StatusTab tab) {
    if (tab.actionType == _actionType) return;
    HapticFeedback.selectionClick();
    setState(() {
      _actionType = tab.actionType;
      _currentPage = 1;
    });
    _loadPaymentApprovers();
  }

  void _onSearchChanged(String v) {
    _search = v;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      setState(() => _currentPage = 1);
      _loadPaymentApprovers();
    });
  }

  void _changeDate(int days) {
    setState(() {
      _selectedDate =
          _selectedDate?.add(Duration(days: days)) ?? DateTime.now();
      _currentPage = 1;
    });
    _loadPaymentApprovers();
  }

  void _onSlotChanged(SlotOption? slot) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedSlot = slot;
      _currentPage = 1;
    });
    _loadPaymentApprovers();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildDateAndSlotFilterBar(),
            _buildStatusTabs(),
            Expanded(
              child:
                  _isLoading
                      ? _buildShimmer()
                      : _errorMessage.isNotEmpty
                      ? _buildError()
                      : _users.isEmpty
                      ? _buildEmpty()
                      : _buildList(),
            ),
          ],
        ),
      ),
    );
  }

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
          // Icon badge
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
            child: const Icon(Icons.payments_rounded, color: _white, size: 18),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Payment Approval',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          GestureDetector(
            onTap: _showPaymentSummarySheet,
            child: Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.info_outline_rounded,
                color: _accent,
                size: 19,
              ),
            ),
          ),
          const SizedBox(width: 6),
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

  // ── Date and Slot Integrated Bar ──────────────────────────────────────────

  String get _selectedSlotLabel =>
      _selectedSlot == null ? 'All Slots' : _selectedSlot!.slotName;

  Widget _buildDateAndSlotFilterBar() {
    const double h = 44.0;
    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Row 1: Date (with arrows) + Slot dropdown + search toggle ──
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Date field with left/right arrows
              Expanded(
                flex: 1,
                child: SizedBox(
                  height: h,
                  child: Container(
                    decoration: BoxDecoration(
                      color: _surface,
                      border: Border.all(color: _border),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            _changeDate(-1);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            child: const Icon(
                              Icons.chevron_left_rounded,
                              size: 20,
                              color: _accent,
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: _showDatePicker,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.calendar_today_rounded,
                                    size: 14,
                                    color: _accent,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    _selectedDate != null
                                        ? _fmtDisplay(_selectedDate!)
                                        : 'Select Date',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: _ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            _changeDate(1);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            child: const Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: _accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Slot dropdown — same height as the date field
              Expanded(
                flex: 1,
                child: SizedBox(
                  height: h,
                  child: PopupMenuButton<SlotOption?>(
                    enabled: !_loadingSlots,
                    onSelected: _onSlotChanged,
                    offset: Offset(0, h),
                    color: _white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: _border),
                    ),
                    itemBuilder: (ctx) {
                      return [
                        PopupMenuItem<SlotOption?>(
                          value: null,
                          child: Text(
                            'All Slots',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  _selectedSlot == null
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                              color: _selectedSlot == null ? _accent : _ink,
                            ),
                          ),
                        ),
                        for (final s in _slots)
                          PopupMenuItem<SlotOption?>(
                            value: s,
                            child: Text(
                              s.slotName,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight:
                                    _selectedSlot?.slotId == s.slotId
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                color:
                                    _selectedSlot?.slotId == s.slotId
                                        ? _accent
                                        : _ink,
                              ),
                            ),
                          ),
                      ];
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _surface,
                        border: Border.all(color: _border),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _loadingSlots
                              ? const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.5,
                                  color: _accent,
                                ),
                              )
                              : const Icon(
                                Icons.schedule_rounded,
                                size: 14,
                                color: _accent,
                              ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _selectedSlotLabel,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 2),
                          const Icon(
                            Icons.expand_more_rounded,
                            size: 16,
                            color: _inkLight,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Small search toggle icon — tap to expand/collapse the
              // search field below, right next to the slot field.
              SizedBox(
                width: h,
                height: h,
                child: Material(
                  color: _searchExpanded ? _accentSoft : _surface,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _searchExpanded = !_searchExpanded);
                      if (_searchExpanded) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) _searchFocusNode.requestFocus();
                        });
                      }
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: _searchExpanded ? _accent : _border,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        _searchExpanded
                            ? Icons.search_off_rounded
                            : Icons.search_rounded,
                        size: 18,
                        color: _searchExpanded ? _accent : _inkLight,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          // ── Row 2: Search (expands/collapses via the icon above) ──────
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child:
                _searchExpanded
                    ? Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextField(
                        controller: _searchController,
                        focusNode: _searchFocusNode,
                        onChanged: (v) {
                          setState(() {});
                          _onSearchChanged(v);
                        },
                        style: const TextStyle(fontSize: 13, color: _ink),
                        decoration: InputDecoration(
                          hintText: 'Search by name or product…',
                          hintStyle: const TextStyle(
                            fontSize: 13,
                            color: _inkLight,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: _inkLight,
                          ),
                          suffixIcon:
                              _searchController.text.isNotEmpty
                                  ? GestureDetector(
                                    onTap: () {
                                      _searchController.clear();
                                      _onSearchChanged('');
                                    },
                                    child: const Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                      color: _inkLight,
                                    ),
                                  )
                                  : null,
                          filled: true,
                          fillColor: _surface,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: _border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: _border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(
                              color: _accent,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                    )
                    : const SizedBox(width: double.infinity, height: 0),
          ),
        ],
      ),
    );
  }

  // ── Approval-status quick filter — equal-width rectangle chips,
  // aligned with the date/slot/search row above (same 14px side padding).
  Widget _buildStatusTabs() {
    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      child: Row(
        children:
            _kStatusTabs.map((tab) {
              final isActive = tab.actionType == _actionType;
              final isLast = tab == _kStatusTabs.last;
              final count = tab.count(_summary);
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: isLast ? 0 : 8),
                  child: _StatusFilterChip(
                    label: tab.label,
                    selected: isActive,
                    color: tab.color,
                    count: count,
                    onTap: () => _selectTab(tab),
                  ),
                ),
              );
            }).toList(),
      ),
    );
  }

  IconData _paymentModeIcon(String mode) {
    final m = mode.toLowerCase();
    if (m.contains('gpay') || m.contains('upi') || m.contains('phonepe')) {
      return Icons.qr_code_2_rounded;
    }
    if (m.contains('cash')) return Icons.payments_rounded;
    if (m.contains('card')) return Icons.credit_card_rounded;
    if (m.contains('bank') || m.contains('neft') || m.contains('imps')) {
      return Icons.account_balance_rounded;
    }
    return Icons.help_outline_rounded;
  }

  Future<void> _showPaymentSummarySheet() async {
    HapticFeedback.lightImpact();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.7,
          minChildSize: 0.4,
          maxChildSize: 0.92,
          expand: false,
          builder: (ctx, scrollController) {
            return SafeArea(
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
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Payment Summary',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: _ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: _inkLight,
                          ),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
                      child:
                          _summary.byMode.isEmpty
                              ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 40),
                                child: Center(
                                  child: Text(
                                    'No payment mode data',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: _inkLight,
                                    ),
                                  ),
                                ),
                              )
                              : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (final mode in _summary.byMode)
                                    _paymentModeSection(mode),
                                ],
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

  Widget _paymentModeSection(PaymentModeSummary mode) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          leading: Container(
            width: 34,
            height: 34,
            decoration: const BoxDecoration(
              color: _accentSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(_paymentModeIcon(mode.mode), size: 16, color: _accent),
          ),
          title: Text(
            mode.mode,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '${mode.orderCount} orders  •  ${mode.percentage.toStringAsFixed(1)}% of total',
              style: const TextStyle(fontSize: 11.5, color: _inkLight),
            ),
          ),
          trailing: Text(
            _formatIndianCurrency(mode.totalValue),
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: _accent,
            ),
          ),
          children: [
            if (mode.byStaff.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No staff breakdown available',
                  style: TextStyle(fontSize: 12, color: _inkLight),
                ),
              )
            else ...[
              const Divider(height: 1, color: _border),
              const SizedBox(height: 6),
              for (final staff in mode.byStaff) _staffRow(staff),
            ],
          ],
        ),
      ),
    );
  }

  Widget _staffRow(PaymentStaffSummary staff) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _indigo.withOpacity(0.10),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.person_rounded, size: 14, color: _indigo),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  staff.staffName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  '${staff.orderCount} orders  •  ${staff.percentageOfMode.toStringAsFixed(1)}% of mode',
                  style: const TextStyle(fontSize: 10.5, color: _inkLight),
                ),
              ],
            ),
          ),
          Text(
            _formatIndianCurrency(staff.totalValue),
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    // Payments the image viewer can step through with "Next".
    final viewerQueue =
        _users.where((u) => u.firstItemImages.isNotEmpty).toList();
    return RefreshIndicator(
      color: _accent,
      onRefresh: _loadPaymentApprovers,
      child: ListView.separated(
        controller: _listScrollController,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        itemCount: _users.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (ctx, i) {
          final user = _users[i];
          final serial = (_currentPage - 1) * _perPage + i + 1;
          return _PaymentUserCard(
            user: user,
            serialNo: serial,
            formatCurrency: _formatIndianCurrency,
            viewerQueue: viewerQueue,
            onApproveUser: _approveUser,
            isProcessing: _processingUserId == user.userId,
          );
        },
      ),
    );
  }

  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, __) => const _ShimmerCard(),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded, size: 36, color: _danger),
            const SizedBox(height: 16),
            const Text(
              'Could not load payment approvals',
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
            ElevatedButton.icon(
              onPressed: _loadPaymentApprovers,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.payment_rounded, color: _accent, size: 36),
            const SizedBox(height: 16),
            const Text(
              'No payments found',
              style: TextStyle(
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
          ],
        ),
      ),
    );
  }

  Future<void> _showDatePicker() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
        _currentPage = 1;
      });
      _loadPaymentApprovers();
    }
  }
}

// ── Status filter chip (Total / Requested / Approved) — compact
// rectangle with a circular count badge, matching the Packing Approval
// style rather than the old icon + "(count)" text layout.
class _StatusFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final int count;
  final VoidCallback onTap;

  const _StatusFilterChip({
    required this.label,
    required this.selected,
    required this.color,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.10) : _surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? color : _border,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? color : _ink,
                ),
              ),
            ),
            const SizedBox(width: 6),
            _StatusCountBadge(count, color: color, dim: !selected),
          ],
        ),
      ),
    );
  }
}

class _StatusCountBadge extends StatelessWidget {
  final int count;
  final Color color;
  final bool dim;
  const _StatusCountBadge(this.count, {this.color = _accent, this.dim = false});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: dim ? _inkLighter.withOpacity(0.5) : color,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      '$count',
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: _white,
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// PAYMENT USER CARD
// ─────────────────────────────────────────────────────────────────────────────

class _PaymentUserCard extends StatefulWidget {
  final PaymentApproverUser user;
  final int serialNo;
  final String Function(double) formatCurrency;
  // All payments (with images) in the current list — the viewer steps through
  // the pending ones with its "Next" button.
  final List<PaymentApproverUser> viewerQueue;
  final Future<bool> Function(PaymentApproverUser) onApproveUser;
  final bool isProcessing;

  const _PaymentUserCard({
    required this.user,
    required this.serialNo,
    required this.formatCurrency,
    required this.viewerQueue,
    required this.onApproveUser,
    this.isProcessing = false,
  });

  @override
  State<_PaymentUserCard> createState() => _PaymentUserCardState();
}

class _PaymentUserCardState extends State<_PaymentUserCard> {
  static const int _collapsedCount = 2;
  bool _expanded = false;

  PaymentApproverUser get user => widget.user;
  int get serialNo => widget.serialNo;
  String Function(double) get formatCurrency => widget.formatCurrency;
  bool get isProcessing => widget.isProcessing;

  void _openImageViewer() {
    // Only the first product's images are shown when the card is tapped.
    final firstItemImages = user.firstItemImages;
    if (firstItemImages.isEmpty) return;
    final queue = widget.viewerQueue;
    var start = queue.indexWhere((u) => u.userId == user.userId);
    final users = start >= 0 ? queue : [user];
    if (start < 0) start = 0;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => _DeliveryImageViewerPage(
              users: users,
              initialIndex: start,
              onApprove: widget.onApproveUser,
              formatCurrency: formatCurrency,
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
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
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _showPaymentSplit,
            child: Container(
              width: double.infinity,
              color: _white,
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_accent, _accentDeep],
                      ),
                      borderRadius: BorderRadius.circular(9),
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
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                user.name.isNotEmpty ? user.name : '—',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            _PaymentStatusPill(statusCode: user.statusCode),
                            const SizedBox(width: 8),
                            _itemsBadge(user.itemCount),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text:
                                          user.userId.length > 5
                                              ? user.userId.substring(5)
                                              : user.userId,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: _inkLight,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    if (user.guoruId.isNotEmpty) ...[
                                      const TextSpan(
                                        text: '  •  ',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: _inkLighter,
                                        ),
                                      ),
                                      TextSpan(
                                        text: user.guoruId,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: _inkLight,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.visible,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1, thickness: 1, color: _border),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _showPaymentSplit,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  () {
                    final bool canCollapse =
                        user.records.length > _collapsedCount;
                    final int visibleCount =
                        (!canCollapse || _expanded)
                            ? user.records.length
                            : _collapsedCount;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (int i = 0; i < visibleCount; i++)
                          _PaymentItemRow(
                            item: user.records[i],
                            formatCurrency: formatCurrency,
                          ),
                        if (canCollapse)
                          Align(
                            alignment: Alignment.centerRight,
                            child: GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _expanded = !_expanded);
                              },
                              behavior: HitTestBehavior.opaque,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  top: 2,
                                  bottom: 10,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _expanded
                                          ? 'Show less'
                                          : 'View more (${user.records.length - _collapsedCount})',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: _accent,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      _expanded
                                          ? Icons.keyboard_arrow_up_rounded
                                          : Icons.keyboard_arrow_down_rounded,
                                      size: 14,
                                      color: _accent,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  }(),
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: Divider(height: 1, color: _border),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _showPaymentSplit,
            child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Row(
              children: [
                if (user.paymentMode.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _accentSoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      user.paymentMode,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (user.hasPaymentInfo) ...[
                  _paymentBadge(),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child:
                      user.paymentReceivedAt.isEmpty
                          ? const SizedBox.shrink()
                          : Row(
                            children: [
                              const Icon(
                                Icons.schedule_rounded,
                                size: 13,
                                color: _inkLight,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  _formatDateTime(user.paymentReceivedAt),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _inkLight,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Total',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _inkLight,
                  ),
                ),
                const SizedBox(width: 8),
                _currencyText(
                  formatCurrency(user.totalAmount),
                  const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: _accent,
                  ),
                ),
              ],
            ),
            ),
          ),
        ],
      ),
    );
  }

  // Paid / Partially Paid / Unpaid chip. Tapping it opens the payment split;
  // the ⓘ icon marks orders paid in parts.
  Widget _paymentBadge() {
    final isPaid = user.isPaid;
    final isPartial = user.isPartiallyPaid;
    final label =
        isPaid
            ? 'Paid'
            : isPartial
            ? (user.paymentStateLabel.isNotEmpty
                ? user.paymentStateLabel
                : 'Partially Paid')
            : 'Unpaid';
    final color = isPaid ? _accent : (isPartial ? _warning : _danger);
    final bg = isPaid ? _accentSoft : color.withOpacity(0.1);

    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: _showPaymentSplit,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            if (user.showPartialInfo) ...[
              const SizedBox(width: 3),
              Icon(Icons.info_outline_rounded, size: 12, color: color),
            ],
          ],
        ),
      ),
    );
  }

  // Payment split sheet: each payment, then order value / paid / balance.
  void _showPaymentSplit() {
    HapticFeedback.selectionClick();

    Widget row(String label, double v, Color color) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: _inkLight,
              ),
            ),
          ),
          _currencyText(
            formatCurrency(v),
            TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: color),
          ),
        ],
      ),
    );

    Widget splitTile(PaymentSplit p, int index) {
      final details = [
        if (p.paidAt.isNotEmpty) _formatDateTime(p.paidAt),
        if (p.staffName.isNotEmpty) p.staffName,
        if (p.paymentId.isNotEmpty) p.paymentId,
        if (p.note.isNotEmpty) p.note,
      ];
      final number = p.installmentNo > 0 ? p.installmentNo : index + 1;
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _accentSoft,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Payment $number'
                    '${p.mode.isNotEmpty ? '  •  ${p.mode}' : ''}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                  for (final d in details)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        d,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: _inkLight,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _currencyText(
              formatCurrency(p.amount),
              const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: _accent,
              ),
            ),
          ],
        ),
      );
    }

    final orderValue =
        user.totalOrderValue > 0 ? user.totalOrderValue : user.totalAmount;
    // Money counted as paid but missing from the split.
    final unlisted =
        user.amountPaid - user.payments.fold(0.0, (sum, p) => sum + p.amount);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder:
          (ctx) => SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.75,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            user.name.isNotEmpty
                                ? 'Payment Split • ${user.name}'
                                : 'Payment Split',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => Navigator.pop(ctx),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: _inkLight,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (user.payments.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text(
                          'No payment entries for this order.',
                          style: TextStyle(fontSize: 13, color: _inkLight),
                        ),
                      )
                    else
                      for (int i = 0; i < user.payments.length; i++)
                        splitTile(user.payments[i], i),
                    const Divider(height: 14, color: _border),
                    row('Order value', orderValue, _ink),
                    row('Amount paid', user.amountPaid, _success),
                    if (unlisted > 0.009)
                      row('Paid but not in split', unlisted, _warning),
                    row(
                      'Balance',
                      user.balanceAmount,
                      user.balanceAmount > 0 ? _danger : _success,
                    ),
                    if (user.firstItemImages.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openImageViewer();
                        },
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('View delivery photos'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
    );
  }

  // Corner badge showing the item count on the card — matches the
  // delivery_history card's item-count badge.
  Widget _itemsBadge(int itemCount) {
    final label = itemCount == 1 ? '1 item' : '$itemCount items';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: _accentSoft,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.inventory_2_outlined, size: 13, color: _accent),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: _accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentItemRow extends StatelessWidget {
  final PaymentItem item;
  final String Function(double) formatCurrency;

  const _PaymentItemRow({required this.item, required this.formatCurrency});

  // Same decimal handling as the order tracking screen: whole numbers drop
  // the decimal entirely, fractional values keep only their significant
  // decimal digits (no trailing zeros).
  String _fmtQty(double qty) {
    if (qty == qty.roundToDouble()) return qty.toInt().toString();
    String s = qty.toString();
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '');
      s = s.replaceFirst(RegExp(r'\.$'), '');
    }
    return s;
  }

  @override
  Widget build(BuildContext context) {
    // Qty + unit shown next to the product name for every category:
    // qty * qs_qty in qs_unit (e.g. 0.5 x 0.5 Kg = 0.25 Kg). Falls back to
    // plain qty when qs_qty isn't populated. Rounded to 3 decimals to avoid
    // floating-point noise like 0.30000000000000004.
    final hasQs = item.qsQty > 0;
    final rawQty = hasQs ? item.qty * item.qsQty : item.qty;
    final qtyValue = (rawQty * 1000).round() / 1000;
    final unitValue = hasQs ? item.qsUnit : '';
    // Qty rule: unit "Count" -> whole number; any other unit -> 3 decimals;
    // no unit -> old trimmed format.
    final String qtyText;
    if (unitValue.trim().toLowerCase() == 'count') {
      qtyText = qtyValue.toStringAsFixed(0);
    } else if (unitValue.trim().isNotEmpty) {
      qtyText = qtyValue.toStringAsFixed(3);
    } else {
      qtyText = _fmtQty(qtyValue);
    }
    final qtyLabel = '$qtyText $unitValue'.trim();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Product name — truncates so qty and total stay visible/aligned.
          Expanded(
            child: Text(
              item.productName.isNotEmpty ? item.productName : '—',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          // Qty + unit — grey, between the name and the total.
          Text(
            qtyLabel,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: _inkLight,
            ),
            maxLines: 1,
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 62),
            child: _currencyText(
              formatCurrency(item.totalAmount),
              const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DELIVERY IMAGE VIEWER (full-screen page with Image Overlay details)
// ─────────────────────────────────────────────────────────────────────────────

class _DeliveryImageViewerPage extends StatefulWidget {
  // Payments the viewer can step through. Each one shows only its first
  // item's images (PaymentApproverUser.firstItemImages).
  final List<PaymentApproverUser> users;
  final int initialIndex;
  final Future<bool> Function(PaymentApproverUser) onApprove;
  final String Function(double) formatCurrency;

  const _DeliveryImageViewerPage({
    required this.users,
    required this.initialIndex,
    required this.onApprove,
    required this.formatCurrency,
  });

  @override
  State<_DeliveryImageViewerPage> createState() =>
      _DeliveryImageViewerPageState();
}

class _DeliveryImageViewerPageState extends State<_DeliveryImageViewerPage> {
  late PageController _pageCtrl;
  // Which payment (in widget.users) is on screen, and which of its images.
  late int _userIdx;
  int _index = 0;
  bool _approving = false;
  // widget.users is a snapshot taken when the viewer opened, so allApproved
  // never updates on its own after a successful call. Approvals made during
  // this viewer's lifetime are tracked here instead.
  final Set<String> _approvedIds = {};

  PaymentApproverUser get _user => widget.users[_userIdx];
  List<String> get _images => _user.firstItemImages;

  bool _isApproved(PaymentApproverUser u) =>
      u.allApproved || _approvedIds.contains(u.userId);

  @override
  void initState() {
    super.initState();
    _userIdx = widget.initialIndex.clamp(0, widget.users.length - 1);
    _pageCtrl = PageController();
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  /// Index of the next payment (forward first, then wrapping) that has images
  /// AND is still waiting for approval. -1 when there is none.
  int _nextUserIndex() {
    final users = widget.users;
    bool pending(int i) =>
        users[i].firstItemImages.isNotEmpty && !_isApproved(users[i]);
    for (int i = _userIdx + 1; i < users.length; i++) {
      if (pending(i)) return i;
    }
    for (int i = 0; i < _userIdx; i++) {
      if (pending(i)) return i;
    }
    return -1;
  }

  /// Switch the viewer to another payment, starting at its first image.
  void _showUser(int u) {
    if (u < 0 || u >= widget.users.length) return;
    final old = _pageCtrl;
    setState(() {
      _userIdx = u;
      _index = 0;
      _pageCtrl = PageController();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _goTo(int i) {
    final images = _images;
    if (i < 0 || i >= images.length) return;
    _pageCtrl.animateToPage(
      i,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  Widget _navArrow({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(enabled ? 0.55 : 0.25),
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withOpacity(enabled ? 0.25 : 0.1),
            width: 1,
          ),
        ),
        child: Icon(
          icon,
          color: enabled ? _white : _white.withOpacity(0.35),
          size: 22,
        ),
      ),
    );
  }

  Future<void> _handleApprove() async {
    if (_approving) return;
    final user = _user;
    if (_isApproved(user)) return;
    setState(() => _approving = true);
    try {
      // Must await: runs the confirmation dialog + the
      // update_payment_approved_status API call. true only when the server
      // approved the payment (cancelled / failed → false → stay as-is).
      final ok = await widget.onApprove(user);
      if (!mounted || !ok) return;
      setState(() => _approvedIds.add(user.userId));
      // The success message is already showing in the middle of the screen:
      //  • no more pending payments → close the popup
      //  • payments still waiting   → keep it open; the Approve button
      //                               becomes a "Next" button
      if (_nextUserIndex() < 0) {
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _approving = false);
    }
  }

  // Delivery photos (delivery_image_one/two/three) are served through the
  // stock image proxy — the same endpoint delivery_history.dart uses for
  // these exact fields. The old Purchase QC proxy pointed at the wrong
  // endpoint, which is why images weren't loading here.
  String _deliveryImageProxyUrl(String fileName) =>
      ApiService.stockImageProxyUrl(fileName);

  @override
  Widget build(BuildContext context) {
    final images = _images;
    final hasImages = images.isNotEmpty;
    final current = hasImages ? images[_index] : '';
    final approvedHere = _isApproved(_user);
    final nextIdx = _nextUserIndex();
    // Bottom button — same spot/look as the Delivery Approval viewer:
    //  • pending payment, not on the last image → "Next" (next image)
    //  • pending payment, on the last image     → "Approve Payment"
    //  • approved here, more payments waiting   → "Next" (next payment)
    final isLastImage = _index == images.length - 1;
    final showNext = approvedHere && nextIdx >= 0;
    final showNextImage = !approvedHere && hasImages && !isLastImage;
    final showApprove = !approvedHere && hasImages && isLastImage;
    final hasBottomButton = showNext || showNextImage || showApprove;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            if (!hasImages)
              const Center(
                child: Icon(
                  Icons.image_not_supported_outlined,
                  size: 48,
                  color: _inkLighter,
                ),
              )
            else
              PageView.builder(
                key: ValueKey(_user.userId),
                controller: _pageCtrl,
                itemCount: images.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder:
                    (_, i) => InteractiveViewer(
                      child: Center(
                        child: Image.network(
                          _deliveryImageProxyUrl(images[i]),
                          fit: BoxFit.contain,
                          width: double.infinity,
                          height: double.infinity,
                          loadingBuilder: (_, child, event) {
                            if (event == null) return child;
                            return const Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _white,
                              ),
                            );
                          },
                          errorBuilder:
                              (_, __, ___) => const Center(
                                child: Icon(
                                  Icons.broken_image_outlined,
                                  size: 40,
                                  color: _inkLight,
                                ),
                              ),
                        ),
                      ),
                    ),
              ),

            if (images.length > 1) ...[
              // Prev / next chevrons — vertically centered on each side.
              Positioned(
                left: 12,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _navArrow(
                    icon: Icons.chevron_left_rounded,
                    enabled: _index > 0,
                    onTap: () => _goTo(_index - 1),
                  ),
                ),
              ),
              Positioned(
                right: 12,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _navArrow(
                    icon: Icons.chevron_right_rounded,
                    enabled: _index < images.length - 1,
                    onTap: () => _goTo(_index + 1),
                  ),
                ),
              ),
            ],

            // Top Header: title pill & close buttons
            Positioned(
              top: 12,
              left: 10,
              right: 10,
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.image_rounded,
                            size: 14,
                            color: _white,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              images.length > 1
                                  ? '${_user.name}  •  ${_index + 1}/${images.length}'
                                  : _user.name,
                              style: const TextStyle(
                                color: _white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (hasImages)
                    GestureDetector(
                      onTap:
                          () => _downloadImageUrl(
                            _deliveryImageProxyUrl(current),
                          ),
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.download_rounded,
                          color: _white,
                          size: 18,
                        ),
                      ),
                    ),
                  const SizedBox(width: 5),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: _white,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Payment Received Details Overlay on the Image
            Positioned(
              left: 16,
              right: 16,
              bottom: hasBottomButton ? 84 : 32,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.75),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.payments_rounded,
                          size: 15,
                          color: _success,
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          'Payment Received Details',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        _currencyText(
                          widget.formatCurrency(_user.totalAmount),
                          const TextStyle(
                            color: _success,
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          'Mode: ${_user.paymentMode.isNotEmpty ? _user.paymentMode : "Cash"}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                        const Spacer(),
                        if (_user.paymentReceivedByName.isNotEmpty)
                          Text(
                            'By: ${_user.paymentReceivedByName}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11.5,
                            ),
                          ),
                      ],
                    ),
                    if (_user.paymentReceivedAt.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'At: ${_formatDateTime(_user.paymentReceivedAt)}',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Bottom button: "Next" (image) while there are more images,
            // Approve on the last image, "Next" (payment) after approving.
            if (hasBottomButton)
              Positioned(
                left: 16,
                right: 16,
                bottom: 20,
                child:
                    (showNext || showNextImage)
                        ? ElevatedButton(
                          onPressed:
                              showNext
                                  ? () => _showUser(nextIdx)
                                  : () => _goTo(_index + 1),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _accent,
                            elevation: 3,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Next',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _white,
                                ),
                              ),
                              SizedBox(width: 6),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 18,
                                color: _white,
                              ),
                            ],
                          ),
                        )
                        : ElevatedButton.icon(
                          onPressed: _approving ? null : _handleApprove,
                          icon:
                              _approving
                                  ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: _white,
                                    ),
                                  )
                                  : const Icon(
                                    Icons.check_rounded,
                                    size: 18,
                                    color: _white,
                                  ),
                          label: Text(
                            _approving ? 'Approving…' : 'Approve Payment',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: _white,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _success,
                            elevation: 3,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
              ),
          ],
        ),
      ),
    );
  }
}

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
          height: 160,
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
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─── Centered toast (rendered in the root overlay, above modals) ─────────────
// Same look/behaviour as the Change Log approver: small pill in the middle of
// the screen, visible ~2s, never blocks taps, keeps showing after a modal closes.
class _TopToast extends StatefulWidget {
  final String message;
  final Color color;
  final VoidCallback onDismiss;
  const _TopToast({
    required this.message,
    required this.color,
    required this.onDismiss,
  });

  @override
  State<_TopToast> createState() => _TopToastState();
}

class _TopToastState extends State<_TopToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..forward();
  Timer? _fadeTimer;

  @override
  void initState() {
    super.initState();
    // Total on-screen time = 2s: 1.8s visible, then a quick fade-out.
    _fadeTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) _ctrl.reverse();
    });
  }

  @override
  void dispose() {
    _fadeTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      // IgnorePointer: the toast never blocks taps on the page underneath.
      child: IgnorePointer(
        child: Center(
          child: FadeTransition(
            opacity: _ctrl,
            child: Material(
              color: widget.color,
              elevation: 3,
              borderRadius: BorderRadius.circular(20),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width - 48,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  child: Text(
                    widget.message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _white,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}