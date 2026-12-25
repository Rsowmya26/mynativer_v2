// lib/screens/LiveOrders/order_tracking_screen.dart
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:excel/excel.dart' hide Border;
// Excel's own Border/BorderStyle (Flutter's Border is hidden above), used for cell borders.
import 'package:excel/excel.dart' as xl show Border, BorderStyle;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import 'order_tracking_detail_screen.dart';

/// Price rule: always 2 decimals (rounded) + Indian digit grouping.
/// 5 -> 5.00 | 1234.5 -> 1,234.50 | 100000 -> 1,00,000.00 | 12345678.9 -> 1,23,45,678.90
String _formatPrice(num amount) {
  final value = amount.toDouble();
  if (value.isNaN || value.isInfinite) return '0.00';
  final negative = value < 0;
  final parts = value.abs().toStringAsFixed(2).split('.');
  final intPart = parts[0];
  final decPart = parts[1];

  String grouped;
  if (intPart.length <= 3) {
    grouped = intPart;
  } else {
    final last3 = intPart.substring(intPart.length - 3);
    var rest = intPart.substring(0, intPart.length - 3);
    final chunks = <String>[];
    while (rest.length > 2) {
      chunks.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) chunks.insert(0, rest);
    grouped = '${chunks.join(',')},$last3';
  }
  return '${negative ? '-' : ''}$grouped.$decPart';
}

/// Qty display rule: unit "Count" -> whole number; any other unit -> 3 decimals.
/// No unit -> old behaviour (whole numbers without ".0", else trimmed decimals).
/// Count: 15 -> "15" | Kg: 1.5 -> "1.500" | Ltr: 0.2506 -> "0.251"
String _fmtQtyByUnit(dynamic raw, String unit) {
  final val = double.tryParse(raw.toString());
  if (val == null) return raw.toString();
  final u = unit.trim();
  if (u.toLowerCase() == 'count') return val.toStringAsFixed(0);
  if (u.isNotEmpty) return val.toStringAsFixed(3);
  if (val == val.roundToDouble()) return val.toInt().toString();
  var s = val.toString();
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

// ─────────────────────────────────────────────────────────────────────────────
// BUSINESS TYPES (Hyviun / Velon) — same logos as the All Products screen
// ─────────────────────────────────────────────────────────────────────────────
class _BusinessTypeOption {
  final String value; // sent to the API as vcon.business_type
  final String label;
  final String asset; // logo
  final Color color;
  const _BusinessTypeOption({
    required this.value,
    required this.label,
    required this.asset,
    required this.color,
  });
}

const List<_BusinessTypeOption> _kBusinessTypes = [
  _BusinessTypeOption(
    value: 'hyviun',
    label: 'Hyviun',
    asset: 'assets/hyviun.png',
    color: Color(0xFF2563EB),
  ),
  _BusinessTypeOption(
    value: 'velon',
    label: 'Velon',
    asset: 'assets/velon.jpeg',
    color: Color(0xFFD97706), // amber
  ),
];

_BusinessTypeOption? _businessOption(String? value) {
  final v = (value ?? '').trim().toLowerCase();
  for (final o in _kBusinessTypes) {
    if (o.value == v) return o;
  }
  return null;
}

/// Round logo avatar for a business type (hyviun.png / velon.jpeg).
/// Renders nothing when the type is empty / unknown; falls back to a store
/// icon when the logo asset fails to load.
class _BusinessAvatar extends StatelessWidget {
  final String? businessType;
  final double size;
  const _BusinessAvatar({required this.businessType, this.size = 28});

  @override
  Widget build(BuildContext context) {
    final opt = _businessOption(businessType);
    if (opt == null) return const SizedBox.shrink();
    final fallback = Container(
      color: const Color(0xFFF2F4FA),
      alignment: Alignment.center,
      child: Icon(
        Icons.storefront_outlined,
        size: size * 0.5,
        color: const Color(0xFF6B7280),
      ),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(color: opt.color.withOpacity(0.45), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.12),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipOval(
        child: Image.asset(
          opt.asset,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────

class OrderTrackingResponse {
  final bool error;
  final String message;
  final TrackingFilter filters;
  final int ordersCount;
  final OrderSummary summary;
  final List<TrackingOrderModel> orders;

  const OrderTrackingResponse({
    required this.error,
    required this.message,
    required this.filters,
    required this.ordersCount,
    required this.summary,
    required this.orders,
  });

  factory OrderTrackingResponse.fromJson(Map<String, dynamic> json) {
    final content = (json['content'] as Map<String, dynamic>?) ?? json;
    return OrderTrackingResponse(
      error: content['error'] == true,
      message: content['message']?.toString() ?? '',
      filters: TrackingFilter.fromJson(
        Map<String, dynamic>.from(content['filters'] ?? {}),
      ),
      ordersCount: (content['orders_count'] as num?)?.toInt() ?? 0,
      summary: OrderSummary.fromJson(
        Map<String, dynamic>.from(content['summary'] ?? {}),
      ),
      orders:
          (content['orders'] as List? ?? [])
              .whereType<Map>()
              .map(
                (o) =>
                    TrackingOrderModel.fromJson(Map<String, dynamic>.from(o)),
              )
              .toList(),
    );
  }
}

class TrackingFilter {
  final String date;
  final String slotId;
  final String search;
  final String status;
  final String delayedStage;
  final List<String> businessTypes;

  const TrackingFilter({
    required this.date,
    required this.slotId,
    this.search = '',
    this.status = '',
    this.delayedStage = '',
    this.businessTypes = const [],
  });

  factory TrackingFilter.fromJson(Map<String, dynamic> json) => TrackingFilter(
    date: json['date']?.toString() ?? '',
    slotId: json['slot_id']?.toString() ?? '',
    search: json['search']?.toString() ?? '',
    status: json['status']?.toString() ?? '',
    delayedStage: json['delayed_stage']?.toString() ?? '',
    businessTypes:
        (json['business_type'] as List? ?? [])
            .map((e) => e.toString())
            .toList(),
  );
}

class OrderSummary {
  final int totalOrders;
  final int delayedOrdersCount;
  final Map<String, int> stageDelayCounts;
  // perfect / good / delayed / pending / n/a — always over the whole
  // date + slot (not the filtered list), so the status cards stay stable.
  final Map<String, int> statusCounts;

  const OrderSummary({
    required this.totalOrders,
    required this.delayedOrdersCount,
    required this.stageDelayCounts,
    this.statusCounts = const {},
  });

  factory OrderSummary.fromJson(Map<String, dynamic> json) {
    final rawDelays = Map<String, dynamic>.from(
      json['stage_delay_counts'] ?? {},
    );
    return OrderSummary(
      totalOrders: (json['total_orders'] as num?)?.toInt() ?? 0,
      delayedOrdersCount: (json['delayed_orders_count'] as num?)?.toInt() ?? 0,
      stageDelayCounts: rawDelays.map(
        (k, v) => MapEntry(k, (v as num?)?.toInt() ?? 0),
      ),
      statusCounts: Map<String, dynamic>.from(
        json['status_counts'] ?? {},
      ).map((k, v) => MapEntry(k.toLowerCase(), (v as num?)?.toInt() ?? 0)),
    );
  }
}

/// One paid installment (order.partial_payment.payments[]).
class TrackingPartialInstallment {
  final int installmentNo;
  final double amount;
  final String status;
  final String paidAt;
  final String paymentId;
  final String note;
  final String staffName;

  const TrackingPartialInstallment({
    required this.installmentNo,
    required this.amount,
    required this.status,
    required this.paidAt,
    required this.paymentId,
    required this.note,
    required this.staffName,
  });

  factory TrackingPartialInstallment.fromJson(Map<String, dynamic> j) {
    String s(String k) => j[k]?.toString() ?? '';
    return TrackingPartialInstallment(
      installmentNo: int.tryParse(s('installment_no')) ?? 0,
      amount: double.tryParse(s('amount')) ?? 0,
      status: s('status'),
      paidAt: s('paid_at'),
      paymentId: s('payment_id'),
      note: s('note'),
      staffName: s('added_staff_name'),
    );
  }
}

/// order.partial_payment
class TrackingPartialPayment {
  final double orderValue;
  final double amountPaid;
  final double balanceAmount;
  final bool isFullyPaid;
  final List<TrackingPartialInstallment> payments; // paid installments only

  const TrackingPartialPayment({
    required this.orderValue,
    required this.amountPaid,
    required this.balanceAmount,
    required this.isFullyPaid,
    required this.payments,
  });

  factory TrackingPartialPayment.fromJson(Map<String, dynamic> j) {
    double dn(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;
    return TrackingPartialPayment(
      orderValue: dn(j['order_value']),
      amountPaid: dn(j['amount_paid']),
      balanceAmount: dn(j['balance_amount']),
      isFullyPaid:
          j['is_fully_paid'] == true || j['is_fully_paid']?.toString() == '1',
      payments:
          (j['payments'] as List? ?? [])
              .whereType<Map>()
              .map(
                (e) => TrackingPartialInstallment.fromJson(
                  Map<String, dynamic>.from(e),
                ),
              )
              .where((x) => x.status.toLowerCase() == 'paid')
              .toList(),
    );
  }
}

class TrackingOrderModel {
  final String guoruId;
  final String userId;
  final String userName;
  final String mobileNumber;
  final String alterMobileNumber;
  final String address;
  final String area;
  final String city;
  final String pincode;
  final String clusterName;
  final String latLong;
  final String deliveryDate;
  final String deliverySlot;
  final String slotId;
  final String noon;
  final String orderPlacedOn;
  final String teamId;
  final String teamName;
  final String orderSource;
  final String addedStaffId;
  final String addedStaffName;
  final String transactionId;
  final String paymentStatus;
  final String paymentMode;
  final String businessType; // hyviun | velon | ''
  final bool isBilled;
  final int itemsCount;
  final num orderValue;
  final bool hasDelay;
  final List<String> delayedStages;
  final Map<String, num> stageAverages;
  final num? overallDurationMinutes;
  final String overallStatus;
  final List<TrackingItemModel> items;
  final TrackingPartialPayment? partialPayment;

  const TrackingOrderModel({
    required this.guoruId,
    required this.userId,
    required this.userName,
    required this.mobileNumber,
    required this.alterMobileNumber,
    required this.address,
    required this.area,
    required this.city,
    required this.pincode,
    required this.clusterName,
    required this.latLong,
    required this.deliveryDate,
    required this.deliverySlot,
    required this.slotId,
    required this.noon,
    required this.orderPlacedOn,
    required this.teamId,
    required this.teamName,
    required this.orderSource,
    required this.addedStaffId,
    required this.addedStaffName,
    required this.transactionId,
    required this.paymentStatus,
    required this.paymentMode,
    this.businessType = '',
    required this.isBilled,
    required this.itemsCount,
    required this.orderValue,
    required this.hasDelay,
    required this.delayedStages,
    required this.stageAverages,
    required this.overallDurationMinutes,
    required this.overallStatus,
    required this.items,
    this.partialPayment,
  });

  factory TrackingOrderModel.fromJson(Map<String, dynamic> json) {
    final rawAverages = Map<String, dynamic>.from(json['stage_averages'] ?? {});
    final Map<String, num> stageAvgs = {};
    rawAverages.forEach((key, val) {
      if (val is num) {
        stageAvgs[key] = val;
      } else if (val != null) {
        final parsed = num.tryParse(val.toString());
        if (parsed != null) stageAvgs[key] = parsed;
      }
    });

    num? overallDur;
    if (json['overall_duration_minutes'] is num) {
      overallDur = json['overall_duration_minutes'] as num;
    } else if (json['overall_duration_minutes'] != null) {
      overallDur = num.tryParse(json['overall_duration_minutes'].toString());
    }

    // business_type may be null / missing → fall back to business_types[0].
    String rawBusiness =
        (json['business_type']?.toString() ?? '').trim().toLowerCase();
    if (rawBusiness.isEmpty || rawBusiness == 'null') {
      final list = json['business_types'];
      rawBusiness =
          (list is List && list.isNotEmpty)
              ? list.first.toString().trim().toLowerCase()
              : '';
    }

    return TrackingOrderModel(
      guoruId: json['guoru_id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      userName: json['user_name']?.toString() ?? '',
      mobileNumber: json['mobile_number']?.toString() ?? '',
      alterMobileNumber: json['alter_mobile_number']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
      area: json['area']?.toString() ?? '',
      city: json['city']?.toString() ?? '',
      pincode: json['pincode']?.toString() ?? '',
      clusterName: json['cluster_name']?.toString() ?? '',
      latLong: json['lat_long']?.toString() ?? '',
      deliveryDate: json['delivery_date']?.toString() ?? '',
      deliverySlot: json['delivery_slot']?.toString() ?? '',
      slotId: json['slot_id']?.toString() ?? '',
      noon: json['noon']?.toString() ?? '',
      orderPlacedOn: json['order_placed_on']?.toString() ?? '',
      teamId: json['team_id']?.toString() ?? '',
      teamName: json['team_name']?.toString() ?? '',
      orderSource: json['order_source']?.toString() ?? '',
      addedStaffId: json['added_staff_id']?.toString() ?? '',
      addedStaffName: json['added_staff_name']?.toString() ?? '',
      transactionId: json['transaction_id']?.toString() ?? '',
      paymentStatus: json['payment_status']?.toString() ?? 'unpaid',
      paymentMode: json['payment_mode']?.toString() ?? '',
      businessType: rawBusiness,
      isBilled: json['is_billed'] == true,
      itemsCount: (json['items_count'] as num?)?.toInt() ?? 0,
      orderValue: (json['order_value'] as num?) ?? 0,
      hasDelay: json['has_delay'] == true,
      delayedStages:
          (json['delayed_stages'] as List? ?? [])
              .map((e) => e.toString())
              .toList(),
      stageAverages: stageAvgs,
      overallDurationMinutes: overallDur,
      overallStatus: json['overall_status']?.toString() ?? 'N/A',
      items:
          (json['items'] as List? ?? [])
              .whereType<Map>()
              .map(
                (i) => TrackingItemModel.fromJson(Map<String, dynamic>.from(i)),
              )
              .toList(),
      partialPayment:
          json['partial_payment'] is Map
              ? TrackingPartialPayment.fromJson(
                Map<String, dynamic>.from(json['partial_payment'] as Map),
              )
              : null,
    );
  }

  bool get isStaffOrder => orderSource.toLowerCase().contains('staff');
  bool get isPaid => paymentStatus.toLowerCase() == 'paid';
}

class TrackingItemModel {
  final String changeLogId;
  final String productId;
  final String productName;
  final num qty;
  final String unit;
  final String qsQty;
  final String qsUnit;
  final num rate;
  final num price;
  final String itemType;
  final bool canceled;
  final bool isDelayed;
  final List<String> delayedStages;
  final num? avgStageDelayMinutes;
  final List<TrackingStepModel> tracking;

  const TrackingItemModel({
    required this.changeLogId,
    required this.productId,
    required this.productName,
    required this.qty,
    required this.unit,
    required this.qsQty,
    required this.qsUnit,
    required this.rate,
    required this.price,
    required this.itemType,
    required this.canceled,
    required this.isDelayed,
    required this.delayedStages,
    required this.avgStageDelayMinutes,
    required this.tracking,
  });

  factory TrackingItemModel.fromJson(Map<String, dynamic> json) {
    num? avgDelay;
    if (json['avg_stage_delay_minutes'] is num) {
      avgDelay = json['avg_stage_delay_minutes'] as num;
    } else if (json['avg_stage_delay_minutes'] != null) {
      avgDelay = num.tryParse(json['avg_stage_delay_minutes'].toString());
    }

    return TrackingItemModel(
      changeLogId: json['change_log_id']?.toString() ?? '',
      productId: json['product_id']?.toString() ?? '',
      productName: json['product_name']?.toString() ?? '',
      qty: (json['qty'] as num?) ?? 0,
      unit: json['unit']?.toString() ?? '',
      qsQty: json['qs_qty']?.toString() ?? '',
      qsUnit: json['qs_unit']?.toString() ?? '',
      rate: (json['rate'] as num?) ?? 0,
      price: (json['price'] as num?) ?? 0,
      itemType: json['item_type']?.toString() ?? '',
      canceled: json['canceled'] == true,
      isDelayed: json['is_delayed'] == true,
      delayedStages:
          (json['delayed_stages'] as List? ?? [])
              .map((e) => e.toString())
              .toList(),
      avgStageDelayMinutes: avgDelay,
      tracking:
          (json['tracking'] as List? ?? [])
              .whereType<Map>()
              .map(
                (t) => TrackingStepModel.fromJson(Map<String, dynamic>.from(t)),
              )
              .toList(),
    );
  }
}

class TrackingStepModel {
  final String stage;
  final bool completed;
  final String staffId;
  final String staffName;
  final String timestamp;
  final String paymentMode;
  final String deliveryClusterId;
  final String deliveryClusterName;
  final String canceledByRole;
  final String cancelReason;
  final num? delayMinutes;
  final String delayStatus;

  const TrackingStepModel({
    required this.stage,
    required this.completed,
    required this.staffId,
    required this.staffName,
    required this.timestamp,
    required this.paymentMode,
    required this.deliveryClusterId,
    required this.deliveryClusterName,
    required this.canceledByRole,
    required this.cancelReason,
    required this.delayMinutes,
    required this.delayStatus,
  });

  factory TrackingStepModel.fromJson(Map<String, dynamic> json) {
    num? dMins;
    if (json['delay_minutes'] is num) {
      dMins = json['delay_minutes'] as num;
    } else if (json['delay_minutes'] != null) {
      dMins = num.tryParse(json['delay_minutes'].toString());
    }

    return TrackingStepModel(
      stage: json['stage']?.toString() ?? '',
      completed: json['completed'] == true,
      staffId: json['staff_id']?.toString() ?? '',
      staffName: json['staff_name']?.toString() ?? '',
      timestamp: json['timestamp']?.toString() ?? '',
      paymentMode: json['payment_mode']?.toString() ?? '',
      deliveryClusterId: json['delivery_cluster_id']?.toString() ?? '',
      deliveryClusterName: json['delivery_cluster_name']?.toString() ?? '',
      canceledByRole: json['canceled_by_role']?.toString() ?? '',
      cancelReason: json['cancel_reason']?.toString() ?? '',
      delayMinutes: dMins,
      delayStatus: json['delay_status']?.toString() ?? 'N/A',
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class OrderTrackingScreen extends StatefulWidget {
  final String title;
  final List<Color> gradientColors;
  final IconData icon;

  const OrderTrackingScreen({
    super.key,
    this.title = 'Order Tracking',
    this.gradientColors = const [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
    this.icon = Icons.timeline_rounded,
  });

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> {
  final ApiService _apiService = ApiService();
  final TextEditingController _searchCtrl = TextEditingController();

  // Design Tokens
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _success = Color(0xFF10B981);

  static const List<Map<String, String>> _slotOptions = [
    {'id': '', 'label': 'All Slots'},
    {'id': 'SLT_0001', 'label': 'Early Morning'},
    {'id': 'SLT_0002', 'label': 'Morning'},
    {'id': 'SLT_0003', 'label': 'Noon'},
    {'id': 'SLT_0004', 'label': 'Afternoon'},
    {'id': 'SLT_0005', 'label': 'Evening'},
  ];

  OrderTrackingResponse? _data;
  List<TrackingOrderModel> _filtered = [];
  bool _isLoading = true;
  bool _isRefreshing = false; // filter/search reload (keeps the list on screen)
  int _requestSeq = 0; // ignores out-of-order responses
  Timer? _searchDebounce;
  bool _isExporting = false;
  String _errorMessage = '';
  DateTime _selectedDate = DateTime.now();
  String _selectedSlotId = '';
  String _search = '';
  String _selectedStatusFilter = ''; // '', 'perfect', 'good', 'delayed'
  String _selectedDelayedStage = '';
  List<String> _businessTypeFilter = ['hyviun']; // default: Hyviun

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

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  // silent = filter/search change: keep the current list visible and show a
  // thin progress bar instead of the full-screen spinner.
  Future<void> _loadOrders({bool silent = false}) async {
    if (!mounted) return;
    final seq = ++_requestSeq;
    setState(() {
      if (silent) {
        _isRefreshing = true;
      } else {
        _isLoading = true;
      }
      _errorMessage = '';
    });

    try {
      // Filters are applied by the backend (OrderTracking.php).
      final res = await _apiService.callApi(
        requestTag: 'order_tracking',
        vcon: {
          'date': _fmtApi(_selectedDate),
          'slot_id': _selectedSlotId,
          'search': _search.trim(),
          'status': _selectedStatusFilter,
          'delayed_stage': _selectedDelayedStage,
          'business_type': _businessTypeFilter,
        },
        requireAuth: true,
      );

      if (!mounted || seq != _requestSeq)
        return; // a newer request superseded this one
      final parsed = OrderTrackingResponse.fromJson(res);

      if (parsed.error) {
        setState(() {
          _errorMessage =
              parsed.message.isNotEmpty
                  ? parsed.message
                  : 'Failed to load tracking data';
          _isLoading = false;
          _isRefreshing = false;
        });
        return;
      }

      setState(() {
        _data = parsed;
        _applyFilter();
        _isLoading = false;
        _isRefreshing = false;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _isRefreshing = false;
      });
    }
  }

  // Filtering (search / status / delayed stage) now happens on the server,
  // so the list is simply what the API returned.
  void _applyFilter() {
    _filtered = List<TrackingOrderModel>.of(
      _data?.orders ?? const <TrackingOrderModel>[],
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2023, 1, 1),
      lastDate: DateTime.now().add(const Duration(days: 14)),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
      _loadOrders();
    }
  }

  Future<void> _exportToExcel() async {
    final data = _data;
    if (data == null || _isExporting) return;
    setState(() => _isExporting = true);

    try {
      final excel = Excel.createExcel();
      const sheetName = 'Order Tracking';
      final Sheet sheet = excel[sheetName];
      excel.setDefaultSheet(sheetName);
      if (excel.sheets.containsKey('Sheet1') && sheetName != 'Sheet1') {
        excel.delete('Sheet1');
      }

      // ── Layout ────────────────────────────────────────────────────────
      // Banner + summary cards on top, then one highlighted row per ORDER
      // (with its ITEMS listed underneath). Every tracking stage has its own
      // colour and a group of 3 columns (Who | When | Taken) under a merged
      // stage heading; delayed stages are shown in red. "When" carries the
      // date AND time. A grand-total row (overall order value) closes the sheet.
      const stageColumns = [
        'Order Placed',
        'Order Approved',
        'Packed',
        'Packing Approved',
        'Delivery Grouped',
        'Delivery Approved',
        'Payment Received',
        'Payment Approved',
        'Delivered',
        'Billed',
      ];
      // One colour per stage: strong shade for the heading, soft tint for Who/When/Taken.
      const stageColors = [
        '#4F46E5',
        '#2563EB',
        '#0284C7',
        '#0D9488',
        '#059669',
        '#4D7C0F',
        '#D97706',
        '#EA580C',
        '#DB2777',
        '#7C3AED',
      ];
      const stageTints = [
        '#E0E7FF',
        '#DBEAFE',
        '#E0F2FE',
        '#CCFBF1',
        '#D1FAE5',
        '#ECFCCB',
        '#FEF3C7',
        '#FFEDD5',
        '#FCE7F3',
        '#EDE9FE',
      ];
      const fixedHeaders = [
        'Order ID',
        'User ID',
        'User Name',
        'Order Placed On',
        'Order Value (₹)',
        'Payment Status',
        'Overall Status',
        'Taken (mins)',
        'Item',
        'Qty',
        'Price (₹)',
      ];
      const subHeaders = ['Who', 'When', 'Taken (mins)'];
      const perStage = 3; // columns per stage (Who | When | Taken)
      const stageStart = 11; // index of the first stage column
      const orderColCount = 8; // columns 0-7 = order info, 8-10 = item info
      final stageCols = stageColumns.length * perStage;
      final totalCols = fixedHeaders.length + stageCols;

      // ── Palette ───────────────────────────────────────────────────────
      const ink = '#111318';
      const red = '#DC2626';
      const grey = '#9CA3AF';
      const orderBand = '#EAEEFF';
      const gridGrey = '#D9DEE8';
      const navy = '#1E1B4B';
      const white = '#FFFFFF';

      CellIndex ci(int c, int r) =>
          CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r);

      xl.Border edge(String hex, {bool medium = false}) => xl.Border(
        borderStyle: medium ? xl.BorderStyle.Medium : xl.BorderStyle.Thin,
        borderColorHex: ExcelColor.fromHexString(hex),
      );

      CellStyle mk({
        bool bold = false,
        bool italic = false,
        String font = ink,
        String? bg,
        HorizontalAlign h = HorizontalAlign.Left,
        int size = 11,
        bool wrap = false,
        bool border = false,
        String borderHex = gridGrey,
        String? leftHex, // thick coloured left edge = start of a stage group
      }) => CellStyle(
        textWrapping: wrap ? TextWrapping.WrapText : null,
        bold: bold,
        italic: italic,
        fontSize: size,
        fontColorHex: ExcelColor.fromHexString(font),
        backgroundColorHex:
            bg != null ? ExcelColor.fromHexString(bg) : ExcelColor.none,
        horizontalAlign: h,
        verticalAlign: VerticalAlign.Center,
        leftBorder:
            border
                ? (leftHex != null
                    ? edge(leftHex, medium: true)
                    : edge(borderHex))
                : null,
        rightBorder: border ? edge(borderHex) : null,
        topBorder: border ? edge(borderHex) : null,
        bottomBorder: border ? edge(borderHex) : null,
      );

      int row = 0;
      void put(int col, CellValue value, CellStyle style) {
        final cell = sheet.cell(ci(col, row));
        cell.value = value;
        cell.cellStyle = style;
      }

      // ── Banner ────────────────────────────────────────────────────────
      const bannerCols = 11;
      final bannerStyle = mk(bold: true, size: 18, font: white, bg: navy);
      for (int c = 0; c < bannerCols; c++) {
        put(
          c,
          TextCellValue(c == 0 ? '  Order Tracking Report' : ''),
          bannerStyle,
        );
      }
      sheet.merge(
        ci(0, row),
        ci(bannerCols - 1, row),
        customValue: TextCellValue('  Order Tracking Report'),
      );
      sheet.setRowHeight(row, 36);
      row++;
      row++; // spacer

      final infoLabel = mk(bold: true, font: '#4B5563');
      final infoValue = mk(bold: true, font: navy);
      final now = DateTime.now();
      final nowStamp =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:00';

      put(0, TextCellValue('Report Date'), infoLabel);
      put(1, TextCellValue(_excelReportDate(data.filters.date)), infoValue);
      row++;
      put(0, TextCellValue('Generated On'), infoLabel);
      put(1, TextCellValue(_excelPlacedOn(nowStamp)), infoValue);
      row++;

      final appliedFilters = <String>[
        if (_selectedStatusFilter.isNotEmpty) 'Status: $_selectedStatusFilter',
        if (_selectedDelayedStage.isNotEmpty)
          'Delayed at: $_selectedDelayedStage',
        if (_search.trim().isNotEmpty) 'Search: ${_search.trim()}',
      ];
      if (appliedFilters.isNotEmpty) {
        put(0, TextCellValue('Filters'), infoLabel);
        put(1, TextCellValue(appliedFilters.join('  |  ')), infoValue);
        row++;
      }
      row++; // spacer before the summary

      // ── Summary cards ─────────────────────────────────────────────────
      // Exports exactly what is on screen (the API already applied the filters).
      int statusCount(String key) =>
          data.summary.statusCounts.isNotEmpty
              ? (data.summary.statusCounts[key] ?? 0)
              : data.orders
                  .where((o) => o.overallStatus.toLowerCase() == key)
                  .length;
      final delayedCount = data.orders.where((o) => o.hasDelay).length;
      final totalOrderValue = data.orders.fold<num>(
        0,
        (sum, o) => sum + o.orderValue,
      );

      final summaryHeaderStyle = mk(
        bold: true,
        font: white,
        bg: '#6C4EFF',
        h: HorizontalAlign.Center,
        border: true,
        borderHex: white,
      );
      put(0, TextCellValue('Summary'), summaryHeaderStyle);
      put(1, TextCellValue('Count'), summaryHeaderStyle);
      sheet.setRowHeight(row, 22);
      row++;

      final kpis = <Map<String, Object>>[
        {
          'label': 'Total Orders',
          'value': IntCellValue(
            data.summary.totalOrders > 0
                ? data.summary.totalOrders
                : data.orders.length,
          ),
          'font': '#1D4ED8',
          'bg': '#DBEAFE',
        },
        {
          'label': 'Perfect Orders',
          'value': IntCellValue(statusCount('perfect')),
          'font': '#047857',
          'bg': '#D1FAE5',
        },
        {
          'label': 'Good Orders',
          'value': IntCellValue(statusCount('good')),
          'font': '#0369A1',
          'bg': '#E0F2FE',
        },
        {
          'label': 'Delayed Orders',
          'value': IntCellValue(
            delayedCount > 0 ? delayedCount : statusCount('delayed'),
          ),
          'font': red,
          'bg': '#FEE2E2',
        },
        {
          'label': 'Pending Orders',
          'value': IntCellValue(statusCount('pending')),
          'font': '#B45309',
          'bg': '#FEF3C7',
        },
        {
          'label': 'Overall Order Value (₹)',
          'value': TextCellValue(_indianFormat(totalOrderValue)),
          'font': '#6C4EFF',
          'bg': '#EDE9FE',
        },
      ];
      for (final k in kpis) {
        final font = k['font'] as String;
        put(
          0,
          TextCellValue(k['label'] as String),
          mk(bold: true, font: font, bg: k['bg'] as String, border: true),
        );
        put(
          1,
          k['value'] as CellValue,
          mk(
            bold: true,
            size: 12,
            font: font,
            bg: white,
            h: HorizontalAlign.Center,
            border: true,
          ),
        );
        sheet.setRowHeight(row, 22);
        row++;
      }
      row++; // spacer before the table

      // ── Column headings (two rows) ────────────────────────────────────
      final headRow1 = row;
      final headRow2 = row + 1;

      // Fixed headings span both header rows. Order info = blue, item info = teal.
      for (int c = 0; c < fixedHeaders.length; c++) {
        final headStyle = mk(
          bold: true,
          font: white,
          bg: c < orderColCount ? '#3B6FFF' : '#0D9488',
          h: HorizontalAlign.Center,
          wrap: true,
          border: true,
          borderHex: white,
        );
        row = headRow1;
        put(c, TextCellValue(fixedHeaders[c]), headStyle);
        row = headRow2;
        put(c, TextCellValue(''), headStyle);
        sheet.merge(
          ci(c, headRow1),
          ci(c, headRow2),
          customValue: TextCellValue(fixedHeaders[c]),
        );
      }

      // Stage headings: coloured title on top (merged), tinted Who | When | Taken below
      for (int i = 0; i < stageColumns.length; i++) {
        final c0 = stageStart + i * perStage;
        final titleStyle = mk(
          bold: true,
          size: 12,
          font: white,
          bg: stageColors[i],
          h: HorizontalAlign.Center,
          border: true,
          borderHex: white,
        );
        row = headRow1;
        put(c0, TextCellValue(stageColumns[i]), titleStyle);
        for (int k = 1; k < perStage; k++) {
          put(c0 + k, TextCellValue(''), titleStyle);
        }
        sheet.merge(
          ci(c0, headRow1),
          ci(c0 + perStage - 1, headRow1),
          customValue: TextCellValue(stageColumns[i]),
        );

        row = headRow2;
        for (int k = 0; k < perStage; k++) {
          put(
            c0 + k,
            TextCellValue(subHeaders[k]),
            mk(
              bold: true,
              font: stageColors[i],
              bg: stageTints[i],
              h: HorizontalAlign.Center,
              border: true,
              borderHex: white,
            ),
          );
        }
      }
      sheet.setRowHeight(headRow1, 28);
      sheet.setRowHeight(headRow2, 22);
      row = headRow2 + 1;

      // Status colours for the order row
      Map<String, String> statusColors(String status) {
        switch (status.toLowerCase()) {
          case 'perfect':
            return {'font': '#047857', 'bg': '#D1FAE5'};
          case 'good':
            return {'font': '#0369A1', 'bg': '#E0F2FE'};
          case 'delayed':
            return {'font': red, 'bg': '#FEE2E2'};
          case 'pending':
            return {'font': '#B45309', 'bg': '#FEF3C7'};
          default:
            return {'font': ink, 'bg': orderBand};
        }
      }

      // ── Orders + items ────────────────────────────────────────────────
      for (final order in data.orders) {
        final status = order.overallStatus;
        final sc = statusColors(status);

        // Order row (highlighted band)
        final bandLeft = mk(bold: true, bg: orderBand, border: true);
        final bandCenter = mk(
          bold: true,
          bg: orderBand,
          h: HorizontalAlign.Center,
          border: true,
        );
        final bandRight = mk(
          bold: true,
          bg: orderBand,
          h: HorizontalAlign.Right,
          border: true,
        );
        put(
          0,
          TextCellValue(order.guoruId),
          mk(bold: true, font: '#3B6FFF', bg: orderBand, border: true),
        );
        put(1, TextCellValue(_last8(order.userId)), bandLeft);
        put(2, TextCellValue(order.userName), bandLeft);
        put(3, TextCellValue(_excelPlacedOn(order.orderPlacedOn)), bandLeft);
        put(
          4,
          TextCellValue(_indianFormat(order.orderValue)),
          mk(
            bold: true,
            font: '#6C4EFF',
            bg: orderBand,
            h: HorizontalAlign.Right,
            border: true,
          ),
        );
        put(
          5,
          TextCellValue(order.isPaid ? 'Paid' : 'Unpaid'),
          mk(
            bold: true,
            font: order.isPaid ? '#047857' : red,
            bg: orderBand,
            h: HorizontalAlign.Center,
            border: true,
          ),
        );
        put(
          6,
          TextCellValue(status),
          mk(
            bold: true,
            font: sc['font']!,
            bg: sc['bg']!,
            h: HorizontalAlign.Center,
            border: true,
          ),
        );
        put(
          7,
          order.overallDurationMinutes != null
              ? DoubleCellValue(
                double.parse(order.overallDurationMinutes!.toStringAsFixed(1)),
              )
              : TextCellValue('—'),
          bandCenter,
        );
        put(8, TextCellValue('${order.items.length} item(s)'), bandLeft);
        put(9, TextCellValue(''), bandLeft);
        put(10, TextCellValue(''), bandRight);
        for (int i = 0; i < stageColumns.length; i++) {
          for (int k = 0; k < perStage; k++) {
            put(
              stageStart + i * perStage + k,
              TextCellValue(''),
              mk(
                bg: orderBand,
                border: true,
                leftHex: k == 0 ? stageColors[i] : null,
              ),
            );
          }
        }
        sheet.setRowHeight(row, 24);
        row++;

        // Item rows: tracking stages under their column headings
        final blankCell = mk(border: true);
        for (final item in order.items) {
          for (int c = 0; c < orderColCount; c++) {
            put(c, TextCellValue(''), blankCell);
          }
          put(
            8,
            TextCellValue(
              item.canceled
                  ? '${item.productName} (Canceled)'
                  : item.productName,
            ),
            item.canceled
                ? mk(font: red, italic: true, border: true)
                : mk(border: true),
          );
          put(
            9,
            TextCellValue(
              '${_fmtQtyByUnit(item.qsQty, item.qsUnit)} ${item.qsUnit}'.trim(),
            ),
            mk(h: HorizontalAlign.Center, border: true),
          );
          put(
            10,
            TextCellValue(_indianFormat(item.price)),
            mk(h: HorizontalAlign.Right, border: true),
          );

          for (int i = 0; i < stageColumns.length; i++) {
            final stageName = stageColumns[i];
            TrackingStepModel? step;
            for (final t in item.tracking) {
              if (t.stage == stageName) {
                step = t;
                break;
              }
            }

            final c0 = stageStart + i * perStage;
            // Same look for all 3 cells of a stage; only the first carries the
            // thick coloured left edge that marks the start of the group.
            CellStyle cell(
              int k, {
              String? font,
              String? bg,
              bool bold = false,
            }) => mk(
              font: font ?? ink,
              bg: bg,
              bold: bold,
              h: HorizontalAlign.Center,
              border: true,
              leftHex: k == 0 ? stageColors[i] : null,
            );

            if (step == null) {
              // Stage not applicable for this item
              for (int k = 0; k < perStage; k++) {
                put(c0 + k, TextCellValue('—'), cell(k, font: grey));
              }
            } else if (!step.completed) {
              put(c0, TextCellValue('—'), cell(0, font: grey, bg: '#F3F4F6'));
              put(
                c0 + 1,
                TextCellValue('Pending'),
                cell(1, font: grey, bg: '#F3F4F6'),
              );
              put(
                c0 + 2,
                TextCellValue('—'),
                cell(2, font: grey, bg: '#F3F4F6'),
              );
            } else {
              final delayed = step.delayStatus.toLowerCase() == 'delayed';
              final font = delayed ? red : ink;
              final bg = delayed ? '#FEE2E2' : null;

              // Who
              put(
                c0,
                TextCellValue(step.staffName.isNotEmpty ? step.staffName : '—'),
                cell(0, font: font, bg: bg, bold: delayed),
              );
              // When — date AND time, e.g. "19 Sep 2026, 09:39 AM"
              final when = _excelPlacedOn(step.timestamp);
              put(
                c0 + 1,
                TextCellValue(when.isNotEmpty ? when : '—'),
                cell(1, font: font, bg: bg, bold: delayed),
              );
              // Taken (minutes, numeric) — not applicable for 'Order Placed'
              if (stageName != 'Order Placed' && step.delayMinutes != null) {
                put(
                  c0 + 2,
                  DoubleCellValue(
                    double.parse(step.delayMinutes!.toStringAsFixed(1)),
                  ),
                  cell(2, font: font, bg: bg, bold: delayed),
                );
              } else {
                put(c0 + 2, TextCellValue('—'), cell(2, font: grey, bg: bg));
              }
            }
          }
          sheet.setRowHeight(row, 20);
          row++;
        }
      }

      // ── Grand total row ───────────────────────────────────────────────
      final totalStyle = mk(
        bold: true,
        size: 12,
        font: white,
        bg: navy,
        border: true,
        borderHex: navy,
      );
      final totalRight = mk(
        bold: true,
        size: 12,
        font: white,
        bg: navy,
        h: HorizontalAlign.Right,
        border: true,
        borderHex: navy,
      );
      for (int c = 0; c < totalCols; c++) {
        put(c, TextCellValue(''), totalStyle);
      }
      put(0, TextCellValue('GRAND TOTAL'), totalStyle);
      put(2, TextCellValue('${data.orders.length} order(s)'), totalStyle);
      put(3, TextCellValue('Overall Order Value (₹)'), totalStyle);
      put(4, TextCellValue(_indianFormat(totalOrderValue)), totalRight);
      sheet.setRowHeight(row, 26);
      row++;

      // ── Column widths ─────────────────────────────────────────────────
      const widths = <double>[22, 14, 20, 24, 16, 14, 14, 12, 28, 10, 13];
      for (int c = 0; c < widths.length; c++) {
        sheet.setColumnWidth(c, widths[c]);
      }
      for (int i = 0; i < stageColumns.length; i++) {
        final c0 = stageStart + i * perStage;
        sheet.setColumnWidth(c0, 18); // Who
        sheet.setColumnWidth(c0 + 1, 23); // When (date + time)
        sheet.setColumnWidth(c0 + 2, 13); // Taken (mins)
      }

      final fileName = 'Order_Tracking_${data.filters.date}.xlsx';

      // Flutter web has no app-documents directory (path_provider throws
      // MissingPluginException) and no dart:io files — trigger a normal
      // browser download instead.
      if (kIsWeb) {
        final saved = excel.save(fileName: fileName);
        if (saved == null) throw Exception('Could not create the Excel file');
        if (!mounted) return;
        _showToast('Excel report downloaded');
        return;
      }

      final bytes = excel.encode();
      if (bytes == null) throw Exception('Could not encode workbook');

      final directory = await getApplicationDocumentsDirectory();
      final path = '${directory.path}/$fileName';
      final file = File(path);
      await file.writeAsBytes(bytes, flush: true);

      if (!mounted) return;
      _showToast('Excel report saved successfully');
      await Share.shareXFiles([
        XFile(path),
      ], text: 'Order Tracking Report - ${data.filters.date}');
    } catch (e) {
      if (!mounted) return;
      _showToast(
        'Export failed: ${e.toString().replaceFirst('Exception: ', '')}',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  // ── Excel helpers ─────────────────────────────────────────────────────────
  // "09:39 AM" from "19/09/2026 09:39:48 AM" or "2026-09-19 15:24:44".
  String _excelClockTime(String raw) {
    final m = RegExp(
      r'(\d{1,2}):(\d{2})(?::\d{2})?\s*([AaPp][Mm])?',
    ).firstMatch(raw);
    if (m == null) return '';
    var h = int.parse(m.group(1)!);
    final min = m.group(2)!;
    var ap = m.group(3)?.toUpperCase();
    if (ap == null) {
      ap = h >= 12 ? 'PM' : 'AM';
      h = h % 12;
      if (h == 0) h = 12;
    }
    return '${h.toString().padLeft(2, '0')}:$min $ap';
  }

  // "19 Sep 2026, 09:39 AM" from "2026-09-19 09:39:48 AM".
  String _excelPlacedOn(String raw) {
    if (raw.isEmpty) return '';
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
    String? d, mo, y;
    final iso = RegExp(r'(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
    final dmy = RegExp(r'(\d{2})/(\d{2})/(\d{4})').firstMatch(raw);
    if (iso != null) {
      y = iso.group(1);
      mo = iso.group(2);
      d = iso.group(3);
    } else if (dmy != null) {
      d = dmy.group(1);
      mo = dmy.group(2);
      y = dmy.group(3);
    }
    final monthIdx = int.tryParse(mo ?? '');
    if (d == null ||
        y == null ||
        monthIdx == null ||
        monthIdx < 1 ||
        monthIdx > 12)
      return raw;
    final time = _excelClockTime(raw);
    return '$d ${months[monthIdx - 1]} $y${time.isNotEmpty ? ', $time' : ''}';
  }

  // "TFMU_00000008" -> "00000008" (last 8 chars only).
  String _last8(String id) => id.length > 8 ? id.substring(id.length - 8) : id;

  // "19 Sep 2026" from "2026-09-19".
  String _excelReportDate(String raw) {
    if (raw.isEmpty) return '';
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
    final iso = RegExp(r'(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
    if (iso == null) return raw;
    final y = iso.group(1)!;
    final monthIdx = int.tryParse(iso.group(2)!);
    final d = iso.group(3)!;
    if (monthIdx == null || monthIdx < 1 || monthIdx > 12) return raw;
    return '$d ${months[monthIdx - 1]} $y';
  }

  // 1065.65 -> "1,065.65", 100000 -> "1,00,000.00" (Indian digit grouping).
  String _indianFormat(num value) {
    final isNegative = value < 0;
    final parts = value.abs().toStringAsFixed(2).split('.');
    final intPart = parts[0];
    final decPart = parts[1];

    final lastThree =
        intPart.length > 3 ? intPart.substring(intPart.length - 3) : intPart;
    var otherDigits =
        intPart.length > 3 ? intPart.substring(0, intPart.length - 3) : '';
    if (otherDigits.isNotEmpty) {
      otherDigits = otherDigits.replaceAllMapped(
        RegExp(r'\B(?=(\d{2})+(?!\d))'),
        (m) => ',',
      );
    }
    final grouped =
        otherDigits.isNotEmpty ? '$otherDigits,$lastThree' : lastThree;
    final formatted = '$grouped.$decPart';
    return isNegative ? '-$formatted' : formatted;
  }

  // 0 -> "0 min", 1 -> "1 min", 2 -> "2 mins"
  String _fmtMins(num m) {
    final n = m.round();
    return n == 1 || n == 0 ? '$n min' : '$n mins';
  }

  // 1.0 -> "1", 0.25 -> "0.25"
  String _fmtQty(num q) =>
      q == q.roundToDouble() ? q.toInt().toString() : q.toString();

  void _showToast(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        backgroundColor: isError ? _danger : _success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: widget.gradientColors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(widget.icon, size: 18, color: _white),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                  letterSpacing: -0.3,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon:
                _isExporting
                    ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _accent,
                      ),
                    )
                    : const Icon(Icons.file_download_rounded, color: _inkLight),
            tooltip: 'Export to Excel',
            onPressed: (_isExporting || _data == null) ? null : _exportToExcel,
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: _inkLight),
            tooltip: 'Refresh',
            onPressed: _isLoading ? null : _loadOrders,
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _border),
        ),
      ),
      body: Column(
        children: [
          _buildFilterBar(),
          if (_isRefreshing)
            const LinearProgressIndicator(
              minHeight: 2,
              color: _accent,
              backgroundColor: _accentSoft,
            ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  // ── Filter Bar ─────────────────────────────────────────────────────────────
  Widget _buildFilterBar() {
    return Container(
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                flex: 6,
                child: Container(
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _selectedDate = _selectedDate.subtract(
                              const Duration(days: 1),
                            );
                          });
                          _loadOrders();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                          child: const Icon(
                            Icons.chevron_left_rounded,
                            size: 18,
                            color: _accent,
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: _pickDate,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.calendar_today_rounded,
                                size: 14,
                                color: _accent,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _fmtDisplay(_selectedDate),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _selectedDate = _selectedDate.add(
                              const Duration(days: 1),
                            );
                          });
                          _loadOrders();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                          child: const Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: _accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 5,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedSlotId,
                      isExpanded: true,
                      icon: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: _inkLight,
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                      items:
                          _slotOptions
                              .map(
                                (s) => DropdownMenuItem(
                                  value: s['id'],
                                  child: Text(s['label']!),
                                ),
                              )
                              .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => _selectedSlotId = v);
                        _loadOrders();
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) {
                    _search = v;
                    setState(() {}); // refresh the clear (x) button
                    // Debounced so we don't hit the API on every keystroke.
                    _searchDebounce?.cancel();
                    _searchDebounce = Timer(
                      const Duration(milliseconds: 400),
                      () {
                        if (mounted) _loadOrders(silent: true);
                      },
                    );
                  },
                  style: const TextStyle(fontSize: 13.5, color: _ink),
                  decoration: InputDecoration(
                    hintText: 'Search order ID, customer, mobile, city…',
                    hintStyle: const TextStyle(fontSize: 13, color: _inkLight),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: _inkLight,
                    ),
                    suffixIcon:
                        _search.isNotEmpty
                            ? GestureDetector(
                              onTap: () {
                                _searchDebounce?.cancel();
                                _searchCtrl.clear();
                                setState(() => _search = '');
                                _loadOrders(silent: true);
                              },
                              child: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: _inkLight,
                              ),
                            )
                            : null,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 9,
                      horizontal: 12,
                    ),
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
                      borderSide: const BorderSide(color: _accent, width: 1.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildStageFilterButton(),
              const SizedBox(width: 8),
              SizedBox(width: 84, child: _buildBusinessToggle()),
            ],
          ),
          if (_selectedDelayedStage.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (_selectedDelayedStage.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      setState(() => _selectedDelayedStage = '');
                      _loadOrders(silent: true);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _danger.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _selectedDelayedStage,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _danger,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.close_rounded,
                            size: 12,
                            color: _danger,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── Hyviun / Velon logo toggle (same look as All Products screen) ───────────
  bool _isBusinessOn(String v) => _businessTypeFilter.contains(v);

  void _toggleBusiness(String v) {
    // Switch between Hyviun / Velon (one at a time).
    if (_businessTypeFilter.length == 1 && _businessTypeFilter.first == v) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _businessTypeFilter = [v]);
    _loadOrders(silent: true);
  }

  Widget _buildBusinessToggle() {
    return Container(
      height: 42,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F3F9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          for (final o in _kBusinessTypes)
            Expanded(
              child: GestureDetector(
                onTap: () => _toggleBusiness(o.value),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color:
                        _isBusinessOn(o.value)
                            ? Colors.white
                            : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color:
                          _isBusinessOn(o.value)
                              ? o.color.withOpacity(0.55)
                              : Colors.transparent,
                      width: 1.2,
                    ),
                    boxShadow:
                        _isBusinessOn(o.value)
                            ? [
                              BoxShadow(
                                color: o.color.withOpacity(0.15),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ]
                            : null,
                  ),
                  child: Opacity(
                    opacity: _isBusinessOn(o.value) ? 1.0 : 0.55,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(color: o.color.withOpacity(0.35)),
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          o.asset,
                          fit: BoxFit.cover,
                          errorBuilder:
                              (_, __, ___) => Icon(
                                Icons.storefront_outlined,
                                size: 14,
                                color: o.color,
                              ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Stage-delay filter (icon next to the search box) ────────────────────────
  // Stages that can be flagged 'Delayed' (Order Placed is the starting point,
  // so it has nothing to compare against).
  static const List<String> _delayableStages = [
    'Order Approved',
    'Packed',
    'Packing Approved',
    'Delivery Grouped',
    'Delivery Approved',
    'Payment Received',
    'Payment Approved',
    'Delivered',
    'Billed',
  ];

  Widget _buildStageFilterButton() {
    final active = _selectedDelayedStage.isNotEmpty;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        _showStageFilterSheet();
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: active ? _accentSoft : _surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: active ? _accent : _border),
            ),
            child: Icon(
              Icons.filter_list_rounded,
              size: 20,
              color: active ? _accent : _inkLight,
            ),
          ),
          if (active)
            Positioned(
              top: -3,
              right: -3,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: _danger,
                  shape: BoxShape.circle,
                  border: Border.all(color: _white, width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showStageFilterSheet() {
    // Counts come from the API summary (whole date/slot, not the filtered list).
    final counts = _data?.summary.stageDelayCounts ?? const <String, int>{};
    final stages = [
      ..._delayableStages,
      ...counts.keys.where((k) => !_delayableStages.contains(k)),
    ];

    void choose(BuildContext ctx, String stage) {
      Navigator.pop(ctx);
      setState(() => _selectedDelayedStage = stage);
      _loadOrders(silent: true);
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (ctx) => SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
                    child: Text(
                      'Filter delays by stage',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ),
                  _stageSheetRow(
                    label: 'All stages',
                    selected: _selectedDelayedStage.isEmpty,
                    onTap: () => choose(ctx, ''),
                  ),
                  for (final stage in stages)
                    _stageSheetRow(
                      label: stage,
                      count: counts[stage] ?? 0,
                      selected: _selectedDelayedStage == stage,
                      onTap:
                          () => choose(
                            ctx,
                            _selectedDelayedStage == stage ? '' : stage,
                          ),
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
    );
  }

  Widget _stageSheetRow({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    int? count,
  }) {
    final hasDelays = (count ?? 0) > 0;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? _accent : _ink,
                ),
              ),
            ),
            if (count != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: hasDelays ? _danger.withOpacity(0.1) : _surface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  hasDelays ? '$count delayed' : 'No delays',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: hasDelays ? _danger : _inkLight,
                  ),
                ),
              ),
            const SizedBox(width: 10),
            Icon(
              selected ? Icons.check_circle_rounded : Icons.circle_outlined,
              size: 20,
              color: selected ? _accent : _border,
            ),
          ],
        ),
      ),
    );
  }

  // ── Body ───────────────────────────────────────────────────────────────────
  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: _accent));
    }
    if (_errorMessage.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: _danger.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.error_outline_rounded,
                  color: _danger,
                  size: 36,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Could not load order tracking',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _errorMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: _inkLight),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: _loadOrders,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Retry'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: _white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final data = _data;
    if (data == null || _filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: const BoxDecoration(
                color: _accentSoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.inbox_rounded, color: _accent, size: 36),
            ),
            const SizedBox(height: 14),
            const Text(
              'No orders found',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${_fmtDisplay(_selectedDate)}  ·  ${_selectedSlotId.isNotEmpty ? _selectedSlotId : "All slots"}',
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: _accent,
      onRefresh: _loadOrders,
      child: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _buildStatsStrip(data.summary),
          const SizedBox(height: 4),
          for (final order in _filtered)
            _OrderTrackingCard(
              key: ValueKey(order.guoruId),
              order: order,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => OrderTrackingDetailScreen(order: order),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // ── Stats Strip: 4 Blue Cards ───────────────────────────────────────────────
  Widget _buildStatsStrip(OrderSummary s) {
    // Counts come from the API summary (whole date/slot, unaffected by the
    // active filters). Falls back to counting the list for an older backend.
    final all = _data?.orders ?? const <TrackingOrderModel>[];
    int count(String key) =>
        s.statusCounts.isNotEmpty
            ? (s.statusCounts[key] ?? 0)
            : all.where((o) => o.overallStatus.toLowerCase() == key).length;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          _summaryCard('Total Orders', s.totalOrders, 'total'),
          const SizedBox(width: 6),
          _summaryCard('Perfect', count('perfect'), 'perfect'),
          const SizedBox(width: 6),
          _summaryCard('Good', count('good'), 'good'),
          const SizedBox(width: 6),
          _summaryCard('Delayed', count('delayed'), 'delayed'),
          const SizedBox(width: 6),
          _summaryCard('Pending', count('pending'), 'pending'),
        ],
      ),
    );
  }

  Widget _summaryCard(String label, int count, String filterKey) {
    final isActive = _selectedStatusFilter == filterKey;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() {
            // 'Total' (or tapping the active card again) clears the status filter.
            _selectedStatusFilter =
                (filterKey == 'total' || _selectedStatusFilter == filterKey)
                    ? ''
                    : filterKey;
          });
          _loadOrders(silent: true);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors:
                  isActive ? [_accentDeep, _accent] : [_accent, _accentDeep],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(12),
            border: isActive ? Border.all(color: _white, width: 1.5) : null,
            boxShadow: [
              BoxShadow(
                color: _accent.withOpacity(isActive ? 0.4 : 0.2),
                blurRadius: isActive ? 10 : 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            children: [
              Text(
                '$count',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ORDER TRACKING CARD
// ─────────────────────────────────────────────────────────────────────────────

class _OrderTrackingCard extends StatefulWidget {
  final TrackingOrderModel order;
  final VoidCallback onTap;

  const _OrderTrackingCard({Key? key, required this.order, required this.onTap})
    : super(key: key);

  @override
  State<_OrderTrackingCard> createState() => _OrderTrackingCardState();
}

class _OrderTrackingCardState extends State<_OrderTrackingCard> {
  // Stage timeline is hidden by default; toggled from the "Taken" row.
  bool _expanded = false;

  TrackingOrderModel get order => widget.order;
  VoidCallback get onTap => widget.onTap;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);

  // 0 -> "0 min", 1 -> "1 min", 2 -> "2 mins", 11.5 -> "11.5 mins"
  static String _fmtMins(num m) {
    final label = m % 1 == 0 ? m.toInt().toString() : m.toStringAsFixed(1);
    return (m == 0 || m == 1) ? '$label min' : '$label mins';
  }

  static String _displayUserId(String raw) =>
      raw.length > 5 ? raw.substring(5) : raw;

  static String _fmtDDMMYYYY(String raw) {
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

  static String _fmtDuration(num? minutes) {
    if (minutes == null) return 'N/A';
    if (minutes < 1) return '< 1 min';
    if (minutes < 60) return '${minutes.toStringAsFixed(1)} mins';
    final hrs = (minutes / 60).floor();
    final mins = (minutes % 60).round();
    return '$hrs hr $mins mins';
  }

  // Format timestamp like "19 Sep, 10:15:18 AM"
  static String _fmtOrderPlaced(String raw) {
    if (raw.isEmpty) return raw;
    try {
      final parts = raw.trim().split(' ');
      if (parts.length >= 3) {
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
        final datePart = parts[0].split('-');
        if (datePart.length == 3) {
          final month = int.tryParse(datePart[1]);
          if (month != null && month >= 1 && month <= 12) {
            final day = datePart[2];
            final monthStr = months[month - 1];
            final timePart = parts[1];
            final ampm = parts[2];
            return '$day $monthStr, $timePart $ampm';
          }
        }
      }
      return raw;
    } catch (_) {
      return raw;
    }
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'perfect':
        return _success;
      case 'good':
        return const Color(0xFF0284C7);
      case 'delayed':
        return _danger;
      case 'pending':
        return _warning;
      default:
        return _inkLight;
    }
  }

  // Build a synthetic timeline of the stage averages, sorted by typical order
  List<MapEntry<String, num>> _sortedStageAverages() {
    const stageOrder = [
      'Order Approved',
      'Packed',
      'Packing Approved',
      'Delivery Grouped',
      'Delivery Approved',
      'Payment Received',
      'Payment Approved',
      'Delivered',
      'Billed',
    ];
    final entries = order.stageAverages.entries.toList();
    entries.sort((a, b) {
      final ai = stageOrder.indexWhere(
        (s) => s.toLowerCase() == a.key.toLowerCase(),
      );
      final bi = stageOrder.indexWhere(
        (s) => s.toLowerCase() == b.key.toLowerCase(),
      );
      final aIdx = ai == -1 ? 999 : ai;
      final bIdx = bi == -1 ? 999 : bi;
      return aIdx.compareTo(bIdx);
    });
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _statusColor(order.overallStatus);
    // Brand colour of the order's business type (null when unknown).
    final bizColor = _businessOption(order.businessType)?.color;
    // ~4% brand tint over white; plain white if business type is unknown.
    final cardBg =
        bizColor == null
            ? _white
            : Color.alphaBlend(bizColor.withOpacity(0.04), Colors.white);
    // Delayed orders keep the accent border; otherwise ~35% brand colour.
    final cardBorder =
        order.hasDelay
            ? _accent.withOpacity(0.5)
            : (bizColor != null
                ? bizColor.withOpacity(0.35)
                : (order.isStaffOrder ? const Color(0xFFE9D5FF) : _border));

    final stages = _sortedStageAverages();

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: cardBorder,
            width: order.hasDelay ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: statusColor.withOpacity(0.07),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            color: cardBg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── TOP HALF: User Details ────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Row 1: person icon | user name | overall status pill
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.person_rounded,
                            size: 14,
                            color: _inkLight,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              order.userName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: statusColor.withOpacity(0.3),
                              ),
                            ),
                            child: Text(
                              order.overallStatus,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: statusColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),

                      // Row 2: user ID | order placed on timestamp
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.badge_outlined,
                                  size: 11,
                                  color: _inkLight,
                                ),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(
                                    _displayUserId(order.userId),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: _inkLight,
                                      fontFamily: 'monospace',
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (order.orderPlacedOn.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.access_time_rounded,
                              size: 11,
                              color: _inkLight,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              _fmtOrderPlaced(order.orderPlacedOn),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: _inkLight,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),

                      // Row 3: Location | Mobile
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_rounded,
                            size: 13,
                            color:
                                order.latLong.isNotEmpty
                                    ? const Color(0xFF34A853)
                                    : _inkLight,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: GestureDetector(
                              onTap:
                                  order.latLong.isNotEmpty
                                      ? () async {
                                        final parts = order.latLong.split(',');
                                        final lat =
                                            parts.isNotEmpty
                                                ? parts[0].trim()
                                                : '';
                                        final lng =
                                            parts.length > 1
                                                ? parts[1].trim()
                                                : '';
                                        final nativeUri = Uri.parse(
                                          'geo:$lat,$lng?q=$lat,$lng',
                                        );
                                        final webUri = Uri.parse(
                                          'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
                                        );
                                        try {
                                          await launchUrl(
                                            nativeUri,
                                            mode:
                                                LaunchMode.externalApplication,
                                          );
                                        } catch (_) {
                                          await launchUrl(
                                            webUri,
                                            mode:
                                                LaunchMode.externalApplication,
                                          );
                                        }
                                      }
                                      : null,
                              child: Text(
                                [
                                  order.area,
                                  order.city,
                                ].where((s) => s.isNotEmpty).join(', '),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _inkLight,
                                  fontWeight:
                                      order.latLong.isNotEmpty
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (order.mobileNumber.isNotEmpty)
                            GestureDetector(
                              onTap: () async {
                                final uri = Uri(
                                  scheme: 'tel',
                                  path: order.mobileNumber,
                                );
                                if (await canLaunchUrl(uri)) launchUrl(uri);
                              },
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.call_rounded,
                                    size: 13,
                                    color: _accent,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    order.mobileNumber,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: _accent,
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

                // Full-width divider line
                Container(height: 1, color: _border),

                // ── BOTTOM HALF: Order details + Vertical Tracking ──────────
                Container(
                  color: cardBg,
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // One business avatar shared by the Order ID row and the
                      // delivery row (replaces the receipt / truck icons).
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          if (_businessOption(order.businessType) != null) ...[
                            _BusinessAvatar(
                              businessType: order.businessType,
                              size: 36,
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Row 1: Order ID | items count | order value
                                Row(
                                  children: [
                                    Expanded(
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              order.guoruId,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    order.hasDelay
                                                        ? _danger
                                                        : _ink,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const Icon(
                                      Icons.inventory_2_rounded,
                                      size: 13,
                                      color: _inkLight,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      '${order.itemsCount}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: _inkLight,
                                      ),
                                    ),
                                    if (order.orderValue > 0) ...[
                                      const SizedBox(width: 8),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.currency_rupee_rounded,
                                            size: 12,
                                            color: _inkLight,
                                          ),
                                          const SizedBox(width: 2),
                                          Text(
                                            _formatPrice(order.orderValue),
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                              color: _success,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 4),

                                // Row 2: Delivery date + slot chip + payment
                                Row(
                                  children: [
                                    Text(
                                      _fmtDDMMYYYY(order.deliveryDate),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: _inkLight,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFD1FAE5),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '${order.deliverySlot} (${order.noon})',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: _success,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    if (order.paymentMode.isNotEmpty) ...[
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _warning.withOpacity(0.12),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          order.paymentMode,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: _warning,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    Text(
                                      order.isPaid ? 'Paid' : 'Unpaid',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color:
                                            order.isPaid ? _success : _danger,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 10),
                      Divider(height: 1, color: _border.withOpacity(0.6)),
                      const SizedBox(height: 10),

                      // ── Taken row (tap to show / hide tracking) ────────
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap:
                            stages.isEmpty
                                ? null
                                : () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _expanded = !_expanded);
                                },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.timer_outlined,
                                size: 14,
                                color: _accent,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Taken: ${_fmtDuration(order.overallDurationMinutes)}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: _ink,
                                ),
                              ),
                              const Spacer(),
                              if (stages.isNotEmpty) ...[
                                Text(
                                  _expanded ? 'Hide tracking' : 'Show tracking',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: _accent,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                AnimatedRotation(
                                  turns: _expanded ? 0.5 : 0,
                                  duration: const Duration(milliseconds: 200),
                                  child: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 20,
                                    color: _accent,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),

                      // ── Vertical Timeline of stages (expanded only) ────
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeInOut,
                        alignment: Alignment.topCenter,
                        child:
                            (_expanded && stages.isNotEmpty)
                                ? Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: _buildVerticalStagesTimeline(stages),
                                )
                                : const SizedBox(width: double.infinity),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Vertical timeline: matches OrderTrackingDetailScreen style ─────────────
  Widget _buildVerticalStagesTimeline(List<MapEntry<String, num>> stages) {
    return Column(
      children: List.generate(stages.length, (index) {
        final stage = stages[index];
        final isLast = index == stages.length - 1;
        final isDelayed = order.delayedStages.contains(stage.key);

        // Green for on-time completed stages, red for delayed stages
        final dotColor = isDelayed ? _danger : _success;
        final lineColor =
            isDelayed ? _danger.withOpacity(0.3) : _success.withOpacity(0.4);

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Timeline track: dot + connecting line
              SizedBox(
                width: 22,
                child: Column(
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      margin: const EdgeInsets.only(top: 2),
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                        border: Border.all(color: dotColor, width: 2),
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 8,
                        color: _white,
                      ),
                    ),
                    if (!isLast)
                      Expanded(
                        child: Container(
                          width: 2,
                          margin: const EdgeInsets.symmetric(vertical: 2),
                          color: lineColor,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),

              // Stage content
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          stage.key,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isDelayed ? _danger : _ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      // Duration pill (green for on-time, red for delayed)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: dotColor.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: dotColor.withOpacity(0.3)),
                        ),
                        child: Text(
                          _fmtMins(stage.value),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: dotColor,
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
      }),
    );
  }
}
