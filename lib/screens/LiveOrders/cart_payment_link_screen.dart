// lib/screens/operations/cart_payment_link_screen.dart
//
// Cart → Razorpay payment link (order is placed automatically after payment).
// Opened from the "Generate Link" button next to "Place Order" in the cart
// (placeOrder: true) and from a completed order's detail screen
// (placeOrder: false → order already exists, the link only collects payment).
//
// Layout (same look as razorpay_package_link_screen.dart):
//   1. User card (hero) + order details (date, slot, items)
//   2. Bill Summary
//   3. Info note: order is placed automatically once the customer pays
//   4. Generate Link button  →  link card (Copy / WhatsApp)
//
// API: razorpay_order_link  (acon is added by ApiService.callApi(requireAuth: true))
//
// COLLECTION MODE — CartPaymentLinkScreen.collection()
// Opened from the Collections screen. No cart: the user is picked here (with
// autocomplete), then amount / reason / validity, user card, bill summary and
// the Hyviun wallet card (Total Payment & Add Funds To Wallet only).
// API: razorpay_collection_link

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import 'place_order_screen.dart' show Customer, CartItem;

// ─────────────────────────────────────────────────────────────────────────────
// THEME
// ─────────────────────────────────────────────────────────────────────────────
class _C {
  static const white = Color(0xFFFFFFFF);
  static const surface = Color(0xFFF2F4FA);
  static const ink = Color(0xFF111318);
  static const inkLight = Color(0xFF6B7280);
  static const inkLighter = Color(0xFF9AA1AC);
  static const border = Color(0xFFE4E8F0);
  static const primary = Color(0xFF3B6FFF);
  static const primaryDeep = Color(0xFF6C4EFF);
  static const primarySoft = Color(0xFFEAEEFF);
  static const success = Color(0xFF10B981);
  static const saveGreen = Color(0xFF1B7F3B);
  static const danger = Color(0xFFEF4444);
  static const warning = Color(0xFFF59E0B);
  static const navy = Color(0xFF14246B);
}

BoxDecoration _cardDecoration() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(22),
  boxShadow: [
    BoxShadow(
      color: _C.navy.withOpacity(0.10),
      blurRadius: 18,
      offset: const Offset(0, 6),
    ),
  ],
);

/// same remote settings file the package payment-link screen uses
const String _kConfigUrl =
    'https://ni.nativer.in/ac/gamma/crista/api/package/razorpay.php';

// ─────────────────────────────────────────────────────────────────────────────
// MODELS / HELPERS
// ─────────────────────────────────────────────────────────────────────────────

/// one fee line → { type: number|percentage, free_badge: yes|no, charge }
class _FeeRule {
  final bool percent;
  final bool free;
  final double value;
  const _FeeRule({
    required this.percent,
    required this.free,
    required this.value,
  });

  double amountOn(double base) {
    final v = percent ? base * value / 100 : value;
    return (v * 100).round() / 100;
  }

  double chargedOn(double base) => free ? 0 : amountOn(base);

  factory _FeeRule.fromJson(dynamic j, String name) {
    if (j is! Map) throw FormatException('missing "$name"');
    final type = j['type']?.toString().trim().toLowerCase();
    final free = j['free_badge']?.toString().trim().toLowerCase();
    final v = double.tryParse(j['charge']?.toString() ?? '');
    if ((type != 'number' && type != 'percentage') ||
        (free != 'yes' && free != 'no') ||
        v == null ||
        v < 0) {
      throw FormatException('invalid "$name"');
    }
    return _FeeRule(
      percent: type == 'percentage',
      free: free == 'yes',
      value: v,
    );
  }
}

/// how the customer wants to pay (same options as the package link screen)
enum _PayMode {
  wallet, //   Pay from Wallet  → always disabled for now
  linkOnly, // settled account  → link for the order amount (no choice shown)
  dueFull, //  Total Payment    → order + full due
  duePart, //  Minimum Payment  → order + (due - 300) or more
  dueSkip, //  Package Only     → order only, due stays (only if due <= 300)
  dueAddOn, // Add Funds To Wallet → collection only: any amount, no limit
  partial, //  Partial Payment  → Velon only: % of the placed order (razorpay_partial_payment_link)
}

/// razorpay.php settings: fees, min due limit, option subtitles
class _Fees {
  final _FeeRule delivery;
  final _FeeRule platform;
  final _FeeRule handling;
  final double minDueLimit;
  final String subTotal;
  final String subMinimum;
  final String subPartial;
  final double partialMinPercent;
  final String subPackageOnly;
  final String subWallet;
  const _Fees({
    required this.delivery,
    required this.platform,
    required this.handling,
    required this.minDueLimit,
    required this.subTotal,
    required this.subMinimum,
    required this.subPartial,
    required this.partialMinPercent,
    required this.subPackageOnly,
    required this.subWallet,
  });

  factory _Fees.fromJson(Map<String, dynamic> j) {
    final ch = j['charges'];
    final sub = j['option_subtitles'];
    if (ch is! Map || sub is! Map) {
      throw const FormatException('missing sections');
    }
    final limit = double.tryParse(j['min_due_limit']?.toString() ?? '');
    if (limit == null) throw const FormatException('invalid "min_due_limit"');
    final pct = double.tryParse(
      j['velon_partial_min_percent']?.toString() ?? '',
    );
    if (pct == null || pct <= 0 || pct > 100) {
      throw const FormatException('invalid "velon_partial_min_percent"');
    }
    String str(dynamic v, String key) {
      final x = v?.toString().trim() ?? '';
      if (x.isEmpty) throw FormatException('invalid "$key"');
      return x;
    }

    return _Fees(
      delivery: _FeeRule.fromJson(ch['delivery_charge'], 'delivery_charge'),
      platform: _FeeRule.fromJson(ch['platform_fee'], 'platform_fee'),
      handling: _FeeRule.fromJson(ch['handling_fee'], 'handling_fee'),
      minDueLimit: limit,
      subTotal: str(sub['total_payment'], 'total_payment'),
      subMinimum: str(sub['minimum_payment'], 'minimum_payment'),
      subPartial: str(sub['partial_payment'], 'partial_payment'),
      partialMinPercent: pct,
      subPackageOnly: str(sub['package_only'], 'package_only'),
      subWallet: str(sub['pay_from_wallet'], 'pay_from_wallet'),
    );
  }
}

/// numbers shown in the Bill Summary (local estimate → replaced by the
/// server's payment_breakdown once the link is generated)
class _Bill {
  final double orderAmount;
  final double existingDue;
  final double delivery;
  final double platform;
  final double handling;
  final double gst;
  final double total;
  const _Bill({
    required this.orderAmount,
    required this.existingDue,
    required this.delivery,
    required this.platform,
    required this.handling,
    required this.gst,
    required this.total,
  });

  double get charges => delivery + platform + handling + gst;

  factory _Bill.fromBreakdown(Map<String, dynamic> b, double fallbackTotal) {
    double n(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;
    return _Bill(
      orderAmount: n(b['order_amount']),
      existingDue: n(b['existing_due']),
      delivery: n(b['delivery_charge']),
      platform: n(b['platform_fee']),
      handling: n(b['handling_fee']),
      gst: n(b['gst']),
      total: b['total_amount'] == null ? fallbackTotal : n(b['total_amount']),
    );
  }
}

class _Wallet {
  final String mobile;
  final String altMobile;
  final String place;
  final double closingBalance;
  final double availableCredit;
  const _Wallet({
    required this.mobile,
    required this.altMobile,
    required this.place,
    required this.closingBalance,
    required this.availableCredit,
  });

  factory _Wallet.fromJson(Map<String, dynamic> c) {
    final d = (c['user_details'] as Map?)?.cast<String, dynamic>() ?? {};
    String t(dynamic v) => v?.toString().trim() ?? '';
    double n(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;
    return _Wallet(
      closingBalance: n(c['closing_balance']),
      availableCredit: n(c['available_credit']),
      mobile: t(d['mobile_number']),
      altMobile: t(d['alter_mobile_number']),
      place: [
        [
          t(d['address']),
          t(d['address_two']),
        ].where((e) => e.isNotEmpty).join(' '),
        t(d['area']),
        t(d['city']),
        t(d['pincode']),
      ].where((e) => e.isNotEmpty).join(', '),
    );
  }
}

class _LinkResult {
  final String url;
  final String expiresIn;
  final String refId;
  final double amount;
  const _LinkResult({
    required this.url,
    required this.expiresIn,
    required this.refId,
    required this.amount,
  });
}

bool _isError(Map<String, dynamic> c) {
  final e = c['error'];
  return e == true || e?.toString() == 'true' || e?.toString() == '1';
}

String _amtStr(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

/// 1234567.5 → 12,34,567.50
String _inr(double v) {
  final parts = v.abs().toStringAsFixed(2).split('.');
  final i = parts[0];
  var out = i;
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    final rest = i.substring(0, i.length - 3);
    final b = StringBuffer();
    for (int k = 0; k < rest.length; k++) {
      if (k > 0 && (rest.length - k) % 2 == 0) b.write(',');
      b.write(rest[k]);
    }
    out = '$b,$last3';
  }
  return '${v < 0 ? '-' : ''}$out.${parts[1]}';
}

const _kMonths = [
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
String _readable(String ymd) {
  final d = DateTime.tryParse(ymd);
  if (d == null) return ymd;
  return '${d.day.toString().padLeft(2, '0')} ${_kMonths[d.month - 1]} ${d.year}';
}

Widget _money(double v, {required double size, Color color = _C.ink}) {
  return Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '₹',
          style: TextStyle(
            fontSize: size * 0.62,
            fontWeight: FontWeight.w600,
            color: _C.inkLight,
          ),
        ),
        WidgetSpan(child: SizedBox(width: size * 0.22)),
        TextSpan(
          text: _inr(v),
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    ),
  );
}

String _feeStr(double v) => '₹${_inr(v)}';
String _plain(double v) => _inr(v).replaceAll(RegExp(r'\.00$'), '');

/// blue bold "FREE" text
Widget _freeBadge() => const Text(
  'FREE',
  style: TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w800,
    color: _C.primary,
  ),
);

/// fee value cell:
///  • amount 0            → FREE (alone)
///  • waived (struck)     → FREE  ~~₹amount~~
///  • otherwise           → ₹amount
///  • plain: always the amount (used for the popup Total)
Widget _feeValue(
  double amount, {
  bool struck = false,
  bool bold = false,
  bool plain = false,
}) {
  if (!plain && amount <= 0) return _freeBadge();
  if (plain || !struck) {
    return Text(
      _feeStr(amount),
      style: TextStyle(
        fontSize: 14,
        fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
        color: _C.ink,
      ),
    );
  }
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _freeBadge(),
      const SizedBox(width: 8),
      Text(
        _feeStr(amount),
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: _C.inkLighter,
          decoration: TextDecoration.lineThrough,
        ),
      ),
    ],
  );
}

class _TriangleClipper extends CustomClipper<Path> {
  final bool pointUp;
  const _TriangleClipper({required this.pointUp});

  @override
  Path getClip(Size size) {
    final p = Path();
    if (pointUp) {
      p.moveTo(0, size.height);
      p.lineTo(size.width / 2, 0);
      p.lineTo(size.width, size.height);
    } else {
      p.moveTo(0, 0);
      p.lineTo(size.width, 0);
      p.lineTo(size.width / 2, size.height);
    }
    p.close();
    return p;
  }

  @override
  bool shouldReclip(covariant _TriangleClipper old) => old.pointUp != pointUp;
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class CartPaymentLinkScreen extends StatefulWidget {
  final Customer customer;
  final List<CartItem> items;

  /// true  → cart: the order is placed automatically once the customer pays
  /// false → completed order: already placed, the link only collects payment
  final bool placeOrder;

  /// `modify_noon` sent in the request (AM / PM)
  final String noon;

  /// true → opened from Collections: no cart, the user is picked on this screen
  final bool isCollection;

  /// order id (guoru_id) of the placed order — needed by the Velon
  /// Partial Payment link (razorpay_partial_payment_link)
  final String guoruId;

  /// amount still unpaid on the order (Velon Partial Payment upper limit);
  /// null → the full order value
  final double? balanceAmount;

  const CartPaymentLinkScreen({
    super.key,
    required this.customer,
    required this.items,
    this.placeOrder = true,
    this.noon = 'PM',
    this.isCollection = false,
    this.guoruId = '',
    this.balanceAmount,
  });

  /// Collection payment link (razorpay_collection_link) — opened from Collections.
  /// Pass [userId] / [userName] to open with that user already selected.
  CartPaymentLinkScreen.collection({
    super.key,
    String userId = '',
    String userName = '',
  }) : customer = Customer(userId: userId, name: userName),
       items = const <CartItem>[],
       placeOrder = false,
       noon = 'PM',
       isCollection = true,
       guoruId = '',
       balanceAmount = null;

  @override
  State<CartPaymentLinkScreen> createState() => _CartPaymentLinkScreenState();
}

class _CartPaymentLinkScreenState extends State<CartPaymentLinkScreen> {
  final ApiService _api = ApiService();
  final ScrollController _scroll = ScrollController();

  // ── Collection mode (user is picked on this screen) ─────────────────────
  late Customer _customer = widget.customer;
  List<Customer> _customers = [];
  bool _loadingCustomers = false;
  final TextEditingController _userCtrl = TextEditingController();
  final FocusNode _userFocus = FocusNode();
  final TextEditingController _amtCtrl = TextEditingController();
  final TextEditingController _noteCtrl = TextEditingController();
  bool get _customerSelected => _customer.userId.isNotEmpty;
  // Opened with a user already chosen → the user dropdown is hidden.
  late final bool _userPrefilled =
      widget.isCollection && widget.customer.userId.isNotEmpty;
  double get _collAmt => double.tryParse(_amtCtrl.text.trim()) ?? 0;

  _Wallet? _wallet;
  bool _walletLoading = true;
  String? _walletError;

  /// payment-link validity in hours (slider: 6 → 48), sent to the API as `validity`
  static const int _validityMin = 6;
  static const int _validityMax = 48;
  static const int _validityDefault = 24;
  int _validity = _validityDefault;
  _PayMode? _payMode;
  final TextEditingController _partCtrl = TextEditingController();

  _Fees? _fees;
  bool _feesLoading = true;

  /// 'velon' → Minimum Payment is replaced by Partial Payment
  bool _isVelon = false;
  // Partial Payment exists only on the order detail screen (placed order)
  bool get _velonPartial =>
      _isVelon && !widget.isCollection && !widget.placeOrder;

  bool _submitting = false;
  _LinkResult? _link;
  _Bill? _serverBill;
  bool _copied = false;
  final GlobalKey _gstKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.isCollection) {
      _walletLoading = false; // no user picked yet
      _loadCustomers();
      // opened with a pre-selected user → load their wallet straight away
      if (_customerSelected) _loadWallet();
    } else {
      _loadWallet();
    }
    _loadFees();
    _loadBusinessType();
  }

  Future<void> _loadBusinessType() async {
    try {
      final p = await _api.getEmployeeProfile();
      final bt =
          (p['current_business_type']?.toString() ?? '').trim().toLowerCase();
      if (mounted) setState(() => _isVelon = bt == 'velon');
    } catch (_) {
      // keep the Hyviun layout when the business type cannot be read
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _partCtrl.dispose();
    _userCtrl.dispose();
    _userFocus.dispose();
    _amtCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  // ── derived values ─────────────────────────────────────────────────────
  List<CartItem> get _items => widget.items;

  double get _itemsTotal =>
      _items.fold(0.0, (s, i) => s + i.product.nativePrice * i.quantity);

  /// true → the placed order is already partly paid (balanceAmount < order
  /// value), so only the REMAINING part of the order is payable now
  bool get _isPartialOrder {
    final b = widget.balanceAmount;
    return !widget.isCollection &&
        !widget.placeOrder &&
        b != null &&
        b > 0 &&
        b < _itemsTotal - 0.005;
  }

  /// Velon: use razorpay_partial_payment_link when the Partial Payment option
  /// is chosen, or when the order is already partly paid and the customer
  /// pays the current order only. Otherwise razorpay_order_link.
  bool get _usePartialApi =>
      _velonPartial &&
      (_mode == _PayMode.partial ||
          (_isPartialOrder &&
              (_mode == _PayMode.dueSkip || _mode == _PayMode.linkOnly)));

  /// amount sent to razorpay_partial_payment_link
  double get _partialApiAmount =>
      _mode == _PayMode.partial ? _partAmt : _orderPayable;

  /// order amount still to be paid: the remaining balance for a partly paid
  /// order, otherwise the full order value
  double get _orderPayable =>
      _isPartialOrder ? widget.balanceAmount! : _itemsTotal;

  /// part of the order that is already paid (0 when nothing is paid yet)
  double get _alreadyPaid =>
      _isPartialOrder ? _itemsTotal - widget.balanceAmount! : 0;

  /// the link covers ONE delivery date (request has a single modify_date)
  Set<String> get _dates => _items.map((i) => i.selectedDate).toSet();
  bool get _singleDate => widget.isCollection || _dates.length == 1;

  CartItem get _first => _items.first;

  // ── Prepaid / postpaid (closing balance: negative = prepaid credit) ────
  bool get _isPrepaid => (_wallet?.closingBalance ?? 0) < 0;

  /// collection · Add Funds To Wallet (prepaid user): default / lowest amount
  static const double _prepaidDefaultAdd = 1000;
  static const double _prepaidMinAdd = 1;

  /// collection · Add Funds To Wallet: lowest amount allowed
  ///   prepaid            → ₹1
  ///   postpaid, due ≤ min_due_limit → the full due
  ///   postpaid, due >  min_due_limit → due − min_due_limit
  /// (min_due_limit comes from razorpay.php)
  double get _addFundsMin {
    if (_isPrepaid) return _prepaidMinAdd;
    final limit = _fees?.minDueLimit ?? 0;
    return _dues <= limit ? _dues : _dues - limit;
  }

  /// value pre-filled in the amount field when Add Funds To Wallet is chosen
  ///   prepaid → ₹1000 · postpaid → the minimum above
  double get _addFundsDefault => _isPrepaid ? _prepaidDefaultAdd : _addFundsMin;
  double get _dues {
    final c = _wallet?.closingBalance ?? 0;
    return c > 0 ? c : 0;
  }

  double get _walletBal => _isPrepaid ? (_wallet?.availableCredit ?? 0) : 0;
  double get _partAmt => double.tryParse(_partCtrl.text.trim()) ?? 0;

  /// least amount of the due that must be paid with the order (due - 300)
  double get _minPay {
    final m = _dues - (_fees?.minDueLimit ?? 0);
    return m > 0 ? m : 0;
  }

  // ── Velon Partial Payment (percent of the placed order) ──
  /// lowest allowed amount = partialMinPercent % of the order (rounded up to paise)
  double get _partialMin {
    final pct = _fees?.partialMinPercent ?? 10;
    final m = (_itemsTotal * pct).ceilToDouble() / 100;
    // last installment: when less than the minimum is left, pay what is left
    return m > _partialMax ? _partialMax : m;
  }

  /// highest allowed amount = what is still unpaid on the order
  double get _partialMax {
    final b = widget.balanceAmount;
    if (b != null && b > 0 && b < _itemsTotal) return b;
    return _itemsTotal;
  }

  double _partialPctAmt(double pct) =>
      (_itemsTotal * pct).roundToDouble() / 100;

  /// typed amount as a percent of the order (for the badge)
  String get _partialPctText {
    if (_itemsTotal <= 0 || _partAmt <= 0) return '';
    final v = _partAmt / _itemsTotal * 100;
    final t = v.toStringAsFixed(1);
    return '${t.endsWith('.0') ? t.substring(0, t.length - 2) : t}%';
  }

  /// chosen option; a settled account (closing 0) needs no choice
  _PayMode? get _mode {
    if (_wallet == null) return null;
    if (widget.isCollection) {
      // prepaid: Total Payment is blocked → Add Funds is the only choice
      if (_isPrepaid) return _PayMode.dueAddOn;
      // settled account: no options
      if (_dues <= 0) return null;
      if (_payMode == _PayMode.dueFull || _payMode == _PayMode.dueAddOn) {
        return _payMode;
      }
      return null;
    }
    // Velon Partial Payment depends on the order value only, not the balance
    if (_velonPartial && _payMode == _PayMode.partial) return _PayMode.partial;
    // settled account: only Current Order Only is possible → pre-selected
    if (_wallet!.closingBalance == 0) return _PayMode.dueSkip;
    // prepaid: Package Only is the only option → pre-selected; postpaid must pick
    if (_payMode == null && _isPrepaid) return _PayMode.dueSkip;
    return _payMode;
  }

  /// title of the selected payment option, sent to the API as `payment_type`
  /// (a settled account shows no options → order amount only)
  String get _paymentType {
    if (widget.isCollection && _wallet != null) {
      if (_isPrepaid) return 'Add Funds To Wallet';
      // settled account (no due): free amount
      if (_dues <= 0) return 'Total Payment';
    }
    switch (_mode) {
      case _PayMode.dueFull:
        return 'Total Payment';
      case _PayMode.duePart:
        return 'Minimum Payment';
      case _PayMode.partial:
        return 'Partial Payment';
      case _PayMode.dueAddOn:
        return 'Add Funds To Wallet';
      case _PayMode.wallet:
        return 'Pay from Wallet';
      case _PayMode.dueSkip:
      case _PayMode.linkOnly:
      default:
        return 'Current Order Only';
    }
  }

  /// due amount that goes into this link (existing_due)
  double get _existingDue {
    if (widget.isCollection) return 0; // collection amount is its own field
    switch (_mode) {
      case _PayMode.dueFull:
        return _dues;
      case _PayMode.duePart:
        return _partAmt;
      default:
        return 0;
    }
  }

  /// amount the percentage fees are calculated on (order + due paid now)
  double get _feeBase => _orderPayable + _existingDue;

  _Bill get _localBill {
    // Velon Partial Payment: the link is exactly the typed amount, no fees added
    if (_usePartialApi) {
      return _Bill(
        orderAmount: _orderPayable,
        existingDue: 0,
        delivery: 0,
        platform: 0,
        handling: 0,
        gst: 0,
        total: _partialApiAmount,
      );
    }
    final base = _feeBase;
    final f = _fees;
    final delivery = f?.delivery.chargedOn(base) ?? 0;
    final platform = f?.platform.chargedOn(base) ?? 0;
    final handling = f?.handling.chargedOn(base) ?? 0;
    return _Bill(
      orderAmount: _orderPayable,
      existingDue: _existingDue,
      delivery: delivery,
      platform: platform,
      handling: handling,
      gst: 0,
      total: base + delivery + platform + handling,
    );
  }

  String? _validate() {
    if (_walletLoading) return 'Loading user wallet, please wait';
    if (_wallet == null) return 'User wallet details could not be loaded';
    if (_itemsTotal <= 0) return 'Please enter a valid order amount';
    final m = _mode;
    if (m == null) return 'Please choose a payment option';
    final limit = _fees?.minDueLimit ?? 0;
    if (m == _PayMode.wallet) return 'Wallet order is not available right now';
    if (m == _PayMode.partial) {
      if (widget.guoruId.isEmpty) return 'Order id missing for this order';
      if (_partAmt <= 0) return 'Enter the partial payment amount';
      if (_partAmt < _partialMin - 0.005) {
        return 'Partial payment must be at least ${_inr(_partialMin)} (${_amtStr(_fees?.partialMinPercent ?? 10)}% of order)';
      }
      if (_partAmt > _partialMax + 0.005) {
        return 'Payment cannot be more than ${_inr(_partialMax)}';
      }
    }
    if (m == _PayMode.duePart) {
      if (_partAmt <= 0) return 'Enter the minimum payment amount';
      if (_partAmt < _minPay - 0.005)
        return 'Minimum payment is ${_inr(_minPay)}';
      if (_partAmt > _dues) return 'Payment cannot be more than the due';
    }
    if (m == _PayMode.dueSkip && _dues > limit) {
      return 'Package only is not available for this due';
    }
    return null;
  }

  // Always show the app's own calculation (what was actually requested);
  // the server's breakdown is not used for display, so To Pay stays correct
  _Bill get _bill =>
      widget.isCollection ? (_serverBill ?? _localBill) : _localBill;

  String get _phone {
    final w = _wallet;
    if (w != null && w.mobile.isNotEmpty) return w.mobile;
    if (w != null && w.altMobile.isNotEmpty) return w.altMobile;
    return _customer.mobileNumber;
  }

  // ── API ────────────────────────────────────────────────────────────────
  Future<Map<String, dynamic>> _call(
    String tag,
    Map<String, dynamic> vcon,
  ) async {
    final resp = await _api.callApi(
      requestTag: tag,
      vcon: vcon,
      requireAuth: true,
    );
    final content = (resp['content'] as Map?)?.cast<String, dynamic>() ?? {};
    if (_isError(content)) {
      throw Exception(content['message']?.toString() ?? 'Request failed');
    }
    return content;
  }

  Future<void> _loadWallet() async {
    if (mounted) {
      setState(() {
        _walletLoading = true;
        _walletError = null;
        _payMode = null;
        _partCtrl.clear();
      });
    }
    final uid = _customer.userId;
    try {
      final c = await _call('user_start_subscription_list', {'user_id': uid});
      if (!mounted || uid != _customer.userId) return;
      setState(() {
        _wallet = _Wallet.fromJson(c);
        // collection: Total Payment is pre-selected (amount = full due)
        if (widget.isCollection && _dues > 0) {
          _payMode = _PayMode.dueFull;
          _amtCtrl.text = _amtStr(_dues);
        } else if (widget.isCollection && _isPrepaid) {
          // prepaid: Add Funds To Wallet, starting at ₹1000 (min ₹1)
          _payMode = _PayMode.dueAddOn;
          _amtCtrl.text = _amtStr(_prepaidDefaultAdd);
        }
      });
    } catch (e) {
      if (mounted && uid == _customer.userId) {
        setState(
          () => _walletError = e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted && uid == _customer.userId) {
        setState(() => _walletLoading = false);
      }
    }
  }

  Future<void> _loadFees() async {
    if (mounted) setState(() => _feesLoading = true);
    try {
      final res = await http
          .get(Uri.parse(_kConfigUrl))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      if (j is! Map<String, dynamic>)
        throw const FormatException('not an object');
      final f = _Fees.fromJson(j);
      if (!mounted) return;
      setState(() => _fees = f);
    } catch (_) {
      if (mounted) {
        setState(() => _fees = null);
        _toast('Could not load charges. Please retry.', error: true);
      }
    } finally {
      if (mounted) setState(() => _feesLoading = false);
    }
  }

  /// same item mapping as the cart's Place Order
  List<Map<String, dynamic>> _orderItems() {
    return _items.map((item) {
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
  }

  // ═══════════════════════════════════════════════════════════════════════
  // COLLECTION MODE
  // ═══════════════════════════════════════════════════════════════════════
  /// User id with the first 5 characters hidden
  String _shortUserId(String id) => id.length > 5 ? id.substring(5) : id;

  /// "username (user id)" - first 5 chars of the id are hidden
  String _custLabel(Customer c) =>
      c.name.isEmpty
          ? _shortUserId(c.userId)
          : '${c.name} (${_shortUserId(c.userId)})';

  Future<void> _loadCustomers() async {
    if (mounted) setState(() => _loadingCustomers = true);
    try {
      final res = await _api.callApi(
        requestTag: 'user_dropdown_list',
        vcon: {'per_page': 200, 'is_active': 1},
        requireAuth: true,
      );
      final users = (res['content']?['users'] as List? ?? []);
      final list =
          users
              .whereType<Map>()
              .map(
                (u) => Customer(
                  userId: u['user_id']?.toString() ?? '',
                  name: u['first_name']?.toString() ?? '',
                  mobileNumber: u['mobile_number']?.toString() ?? '',
                ),
              )
              .where((c) => c.userId.isNotEmpty)
              .toList();
      if (!mounted) return;
      setState(() => _customers = list);
    } catch (e) {
      _toast(
        'Failed to load users: ${e.toString().replaceFirst('Exception: ', '')}',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _loadingCustomers = false);
    }
  }

  void _resetCollectionState() {
    _wallet = null;
    _walletError = null;
    _walletLoading = false;
    _payMode = null;
    _partCtrl.clear();
    _amtCtrl.clear();
    _link = null;
    _serverBill = null;
    _copied = false;
  }

  void _selectCustomer(Customer c) {
    FocusScope.of(context).unfocus();
    setState(() {
      _customer = c;
      _resetCollectionState();
    });
    _loadWallet();
  }

  void _clearCustomer() {
    setState(() {
      _customer = const Customer(userId: '', name: ''); // empty customer
      _resetCollectionState();
    });
  }

  String? _validateCollection() {
    if (!_customerSelected) return 'Please select a user';
    if (_walletLoading) return 'Loading user wallet, please wait';
    if (_wallet == null) return 'User wallet details could not be loaded';
    final hasDue = _dues > 0;
    final m = _mode;
    final a = _collAmt;
    if (a <= 0) return 'Please enter a valid amount';
    if (_noteCtrl.text.trim().isEmpty) return 'Please enter the reason';
    // settled account: any amount is allowed
    if (!hasDue && !_isPrepaid) return null;
    if (m == null) return 'Please choose a payment option';
    if (m == _PayMode.dueFull && (a - _dues).abs() > 0.005) {
      return 'Total payment must be ₹${_inr(_dues)}';
    }
    if (m == _PayMode.dueAddOn && a < _addFundsMin - 0.005) {
      return 'Add funds amount cannot be less than ₹${_inr(_addFundsMin)}';
    }
    return null;
  }

  Future<void> _generateCollection() async {
    if (_fees == null) {
      _toast('Charges not loaded. Please retry.', error: true);
      return;
    }
    final err = _validateCollection();
    if (err != null) {
      _toast(err, error: true);
      return;
    }
    setState(() => _submitting = true);
    try {
      final amount = _collAmt;
      final content = await _call('razorpay_collection_link', {
        'user_id': _customer.userId,
        'amount': _amtStr(amount),
        'note': _noteCtrl.text.trim(),
        'validity': _validity, // link validity in hours
        'payment_type': _paymentType, // Total Payment | Add Funds To Wallet
      });
      if (!mounted) return;
      final amt =
          double.tryParse(content['amount']?.toString() ?? '') ?? amount;
      setState(() {
        _copied = false;
        _serverBill = null;
        _link = _LinkResult(
          url: content['payment_url']?.toString() ?? '',
          expiresIn: content['expires_in']?.toString() ?? '',
          refId: content['payment_ref_id']?.toString() ?? '',
          amount: amt,
        );
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
      });
    } catch (e) {
      _toast(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _generate() async {
    if (_submitting) return;
    if (widget.isCollection) {
      await _generateCollection();
      return;
    }
    if (_items.isEmpty) {
      _toast('Cart is empty', error: true);
      return;
    }
    if (!_singleDate) {
      _toast(
        'Payment link works for one delivery date. Keep all items on the same date.',
        error: true,
      );
      return;
    }
    if (_fees == null) {
      _toast('Charges not loaded. Please retry.', error: true);
      return;
    }

    final err = _validate();
    if (err != null) {
      _toast(err, error: true);
      return;
    }

    setState(() => _submitting = true);
    try {
      final authCtx = await _api.getAuthContext();
      final profile = await _api.getEmployeeProfile();
      final staffId = authCtx['employee_id'] ?? '';
      final staffName = profile['name'] ?? '';
      final b = _localBill;

      final Map<String, dynamic> content;
      if (_usePartialApi) {
        content = await _call('razorpay_partial_payment_link', {
          'user_id': _customer.userId,
          'guoru_id': widget.guoruId,
          'order_amount': double.parse(_amtStr(_itemsTotal)),
          'amount': double.parse(_amtStr(_partialApiAmount)),
          'validity': _validity,
          'note': 'Advance Payment',
        });
      } else {
        content = await _call('razorpay_order_link', {
          'order_type': 'spu',
          'user_id': _customer.userId,
          'user_name': _customer.name,
          'modify_date': _first.selectedDate,
          'modify_noon': widget.noon,
          'slot_id': _first.selectedSlotId,
          'slot_name': _first.selectedSlotName,
          'is_approved': '0',
          'added_staff_id': staffId,
          'added_staff_name': staffName,
          'place_order': widget.placeOrder,
          'existing_due': _amtStr(_existingDue),
          'platform_fee': _amtStr(b.platform),
          'delivery_charge': _amtStr(b.delivery),
          'handling_fee': _amtStr(b.handling),
          'gst': _amtStr(b.gst),
          'validity': _validity.toString(), // link validity in hours (6–48)
          'payment_type': _paymentType, // selected option title
          'order': _orderItems(),
          // always sent (empty for a new cart order that has no order id yet)
          'guoru_id': widget.guoruId,
          // partly paid order: tell the server to charge only the remaining part
          if (_isPartialOrder) ...{
            'order_value': double.parse(_amtStr(_itemsTotal)),
            'amount_paid': double.parse(_amtStr(_alreadyPaid)),
            'order_balance_amount': double.parse(_amtStr(_orderPayable)),
          },
        });
      }

      if (!mounted) return;
      final amt =
          widget.isCollection
              ? (double.tryParse(content['amount']?.toString() ?? '') ??
                  b.total)
              : b.total; // order link: show the expected amount, not the server's
      final bd =
          (content['payment_breakdown'] as Map?)?.cast<String, dynamic>();
      setState(() {
        _copied = false;
        _serverBill = bd == null ? null : _Bill.fromBreakdown(bd, amt);
        _link = _LinkResult(
          url: content['payment_url']?.toString() ?? '',
          expiresIn: content['expires_in']?.toString() ?? '',
          refId: content['payment_ref_id']?.toString() ?? '',
          amount: amt,
        );
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
      });
    } catch (e) {
      _toast(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // ── WhatsApp ───────────────────────────────────────────────────────────
  String? _waNumber(String raw) {
    var d = raw.replaceAll(RegExp(r'\D'), '');
    if (d.length == 11 && d.startsWith('0')) d = d.substring(1);
    if (d.length == 10) d = '91$d';
    return d.length >= 10 ? d : null;
  }

  Future<void> _openWhatsApp(_LinkResult l) async {
    final num = _waNumber(_phone);
    if (num == null) {
      _toast('Customer mobile number not available', error: true);
      return;
    }
    final who = _customer.name.isEmpty ? '' : ' ${_customer.name}';
    final note = _noteCtrl.text.trim();
    final msg =
        widget.isCollection
            ? 'Hello$who,\n\nHere is your Hyviun payment link for ₹${_inr(l.amount)}${note.isEmpty ? '' : ' ($note)'}. '
                'Please complete the payment using this link:\n${l.url}'
            : 'Hello$who,\n\nHere is your Hyviun payment link for your order (₹${_inr(l.amount)}). '
                '${widget.placeOrder ? 'Your order will be placed automatically once the payment is done' : 'Please complete the payment using this link'}:\n${l.url}';
    final uri = Uri.parse(
      'https://wa.me/$num?text=${Uri.encodeComponent(msg)}',
    );
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) _toast('Could not open WhatsApp', error: true);
    } catch (_) {
      _toast('Could not open WhatsApp', error: true);
    }
  }

  /// true → a link was generated, so the cart screen clears / refreshes itself
  void _close() => Navigator.pop(context, _link != null);

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          backgroundColor: error ? _C.danger : _C.success,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        ),
      );
  }

  // ─────────────────────────────────────────────────────────────────────
  // UI
  // ─────────────────────────────────────────────────────────────────────
  AppBar _appBar() => AppBar(
    backgroundColor: _C.white,
    elevation: 0,
    scrolledUnderElevation: 1,
    shadowColor: _C.border,
    surfaceTintColor: Colors.transparent,
    leadingWidth: 48,
    titleSpacing: 0,
    leading: IconButton(
      icon: const Icon(Icons.arrow_back_rounded, color: _C.ink),
      onPressed: _close,
    ),
    title: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [_C.primary, _C.primaryDeep],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(Icons.link_rounded, size: 17, color: _C.white),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            widget.isCollection
                ? 'Collection Payment Link'
                : 'Order Payment Link',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _C.ink,
            ),
          ),
        ),
      ],
    ),
  );

  // ── User card (hero) + order details ────────────────────────────────────
  Widget _detailsCard() {
    final c = _customer;
    final name = c.name.isEmpty ? c.userId : c.name;
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    final shortId = _shortUserId(c.userId);
    final place = _wallet?.place ?? '';

    final hero = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4048D8), Color(0xFF1E2A8A)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.22),
                ),
                child: Text(
                  initial,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'ID $shortId',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withOpacity(0.8),
                      ),
                    ),
                  ],
                ),
              ),
              if (_phone.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.phone_outlined,
                        size: 14,
                        color: Color(0xFF1E2A8A),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _phone,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E2A8A),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (_walletLoading)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Loading user details…',
                    style: TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ],
              ),
            )
          else if (place.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 17,
                    color: Colors.white.withOpacity(0.85),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      place,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: Colors.white.withOpacity(0.92),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    // user card only (products are in their own card below)
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      decoration: _cardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: hero,
    );
  }

  // ── Products card (separate from the user card) ─────────────────────────
  Widget _productsCard() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.shopping_bag_outlined,
                size: 20,
                color: _C.primary,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Order Items',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _C.ink,
                  ),
                ),
              ),
              Text(
                _singleDate
                    ? _readable(_first.selectedDate)
                    : 'Different dates',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: _singleDate ? _C.inkLight : _C.danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _dashed(),
          const SizedBox(height: 14),
          for (int i = 0; i < _items.length; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            _itemRow(_items[i]),
          ],
        ],
      ),
    );
  }

  Widget _itemRow(CartItem item) {
    final p = item.product;
    final q = item.quantity;
    final hasRange = p.minPrice > 0 && p.maxPrice > p.minPrice;
    final right =
        hasRange
            ? '${_plain(p.minPrice * q)} - ${_plain(p.maxPrice * q)}'
            : '₹${_inr(p.nativePrice * q)}';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: _C.primarySoft,
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(
            Icons.inventory_2_outlined,
            size: 20,
            color: _C.primary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.displayName.isEmpty ? p.productName : p.displayName,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _C.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                [
                  'Qty $q',
                  if (item.selectedSlotName.isNotEmpty) item.selectedSlotName,
                  if (!_singleDate) _readable(item.selectedDate),
                ].join(' · '),
                style: const TextStyle(fontSize: 12, color: _C.inkLight),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          right,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: _C.ink,
          ),
        ),
      ],
    );
  }

  // ── Link validity (label + slider, 6 – 48 hours) ────────────────────────
  Widget _validityCard() {
    final days = _validity ~/ 24;
    final hrs = _validity % 24;
    final human =
        days == 0
            ? '$_validity hrs'
            : (hrs == 0
                ? '$days day${days > 1 ? 's' : ''}'
                : '$days day $hrs hrs');
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: const [
                Icon(Icons.timer_outlined, size: 13, color: _C.inkLight),
                SizedBox(width: 6),
                Text(
                  'LINK VALIDITY',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: _C.inkLight,
                  ),
                ),
                SizedBox(width: 3),
                Text(
                  '*',
                  style: TextStyle(
                    fontSize: 14,
                    height: 1,
                    fontWeight: FontWeight.w800,
                    color: _C.danger,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            decoration: BoxDecoration(
              color: _C.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _C.border),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.hourglass_bottom_rounded,
                      size: 18,
                      color: _C.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$_validity hours',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _C.ink,
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (_validity >= 24)
                      Text(
                        '($human)',
                        style: const TextStyle(
                          fontSize: 12,
                          color: _C.inkLight,
                        ),
                      ),
                  ],
                ),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: _C.primary,
                    inactiveTrackColor: _C.primarySoft,
                    thumbColor: _C.primary,
                    overlayColor: _C.primary.withOpacity(0.12),
                    trackHeight: 5,
                    showValueIndicator: ShowValueIndicator.onDrag,
                  ),
                  child: Slider(
                    value: _validity.toDouble(),
                    min: _validityMin.toDouble(),
                    max: _validityMax.toDouble(),
                    divisions: _validityMax - _validityMin,
                    label: '$_validity hrs',
                    onChanged:
                        _submitting
                            ? null
                            : (v) => setState(() => _validity = v.round()),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '6 hrs',
                        style: TextStyle(fontSize: 11, color: _C.inkLighter),
                      ),
                      Text(
                        '48 hrs',
                        style: TextStyle(fontSize: 11, color: _C.inkLighter),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Velon Partial Payment: % chips + amount field with % badge ─────────
  Widget _partialInput() {
    final f = _fees;
    final minPct = f?.partialMinPercent ?? 10;
    final min = _partialMin;
    final max = _partialMax;
    final pctText = _partialPctText;
    final hasText = _partCtrl.text.trim().isNotEmpty;
    final tooLow = hasText && _partAmt < min - 0.005;
    final chips = <double>[10, 25, 50].where((p) => p >= minPct).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children:
              chips.map((p) {
                final amt = _partialPctAmt(p);
                final on = hasText && (_partAmt - amt).abs() < 0.005;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () => setState(() => _partCtrl.text = _amtStr(amt)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: on ? _C.primary : _C.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: on ? _C.primary : _C.border),
                      ),
                      child: Text(
                        '${_amtStr(p)}%',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: on ? _C.white : _C.ink,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _partCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$')),
            TextInputFormatter.withFunction((oldV, newV) {
              final v = double.tryParse(newV.text);
              if (v != null && v > max + 0.005) return oldV;
              return newV;
            }),
          ],
          onChanged: (_) => setState(() {}),
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: _C.ink,
          ),
          decoration: InputDecoration(
            isDense: true,
            errorText:
                tooLow
                    ? 'Amount cannot be less than ${_inr(min)} (${_amtStr(minPct)}%)'
                    : null,
            errorStyle: const TextStyle(fontSize: 11.5, color: _C.danger),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _C.danger),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _C.danger),
            ),
            prefixText: '₹ ',
            hintText: 'Min ${_inr(min)} – max ${_inr(max)}',
            hintStyle: const TextStyle(fontSize: 12.5, color: _C.inkLighter),
            suffixIconConstraints: const BoxConstraints(
              minWidth: 0,
              minHeight: 0,
            ),
            suffixIcon:
                pctText.isEmpty
                    ? null
                    : Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: (tooLow ? _C.danger : _C.primary).withOpacity(
                            0.12,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          pctText,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: tooLow ? _C.danger : _C.primary,
                          ),
                        ),
                      ),
                    ),
            filled: true,
            fillColor: _C.white,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _C.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _C.border),
            ),
          ),
        ),
      ],
    );
  }

  // ── Payment option tile (radio + text) ──────────────────────────────────
  Widget _optTile({
    required _PayMode mode,
    required String title,
    required String subtitle,
    bool enabled = true,
    Widget? child,
    VoidCallback? onSelected,
  }) {
    final sel = _mode == mode;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GestureDetector(
        onTap:
            enabled
                ? () => setState(() {
                  _payMode = mode;
                  if (!sel) onSelected?.call();
                })
                : null,
        behavior: HitTestBehavior.opaque,
        child: Opacity(
          opacity: enabled ? 1 : 0.55,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                sel
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 20,
                color: sel ? _C.primary : _C.inkLighter,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: sel ? _C.primary : _C.ink,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          color: _C.inkLight,
                        ),
                      ),
                    ],
                    if (child != null && sel) ...[
                      const SizedBox(height: 8),
                      child,
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Hyviun wallet balance + payment options (prepaid / postpaid) ────────
  Widget _proceedCard() {
    if (_walletLoading) return const SizedBox.shrink();
    final w = _wallet;
    if (w == null) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: _cardDecoration(),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _walletError ?? 'User wallet details could not be loaded',
                style: const TextStyle(fontSize: 13, color: _C.danger),
              ),
            ),
            TextButton(onPressed: _loadWallet, child: const Text('Retry')),
          ],
        ),
      );
    }
    final f = _fees;
    if (f == null) return const SizedBox.shrink();

    String money(double v) => _inr(v);
    final dues = _dues;
    final minPay = _minPay;
    final prepaid = _isPrepaid;

    final opts = <Widget>[
      _optTile(
        mode: _PayMode.dueFull,
        title: 'Total Payment',
        subtitle: widget.isCollection ? '' : f.subTotal,
        enabled: !prepaid && (widget.isCollection || dues > 0),
        onSelected:
            widget.isCollection ? () => _amtCtrl.text = _amtStr(dues) : null,
      ),
      if (_velonPartial)
        _optTile(
          mode: _PayMode.partial,
          title: 'Partial Payment',
          subtitle: f.subPartial,
          enabled: _itemsTotal > 0, // based on the order value only
          onSelected: () => _partCtrl.text = _amtStr(_partialMin),
          child: _partialInput(),
        )
      else if (!widget.isCollection)
        _optTile(
          mode: _PayMode.duePart,
          title: 'Minimum Payment',
          subtitle: f.subMinimum,
          enabled: !prepaid && dues > f.minDueLimit,
          onSelected: () => _partCtrl.text = _amtStr(minPay),
          child: TextField(
            controller: _partCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$')),
              TextInputFormatter.withFunction((oldV, newV) {
                final v = double.tryParse(newV.text);
                if (v != null && v > dues + 0.005) return oldV;
                return newV;
              }),
            ],
            onChanged: (_) => setState(() {}),
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: _C.ink,
            ),
            decoration: InputDecoration(
              isDense: true,
              errorText:
                  (_partCtrl.text.trim().isNotEmpty &&
                          _partAmt < minPay - 0.005)
                      ? 'Amount cannot be less than ${money(minPay)}'
                      : null,
              errorStyle: const TextStyle(fontSize: 11.5, color: _C.danger),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _C.danger),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _C.danger),
              ),
              prefixText: '₹ ',
              hintText: 'Min ${money(minPay)} – max ${money(dues)}',
              hintStyle: const TextStyle(fontSize: 12.5, color: _C.inkLighter),
              filled: true,
              fillColor: _C.white,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _C.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _C.border),
              ),
            ),
          ),
        ),
      if (widget.isCollection)
        _optTile(
          mode: _PayMode.dueAddOn,
          title: 'Add Funds To Wallet',
          subtitle: '',
          enabled: true,
          onSelected: () => _amtCtrl.text = _amtStr(_addFundsDefault),
        ),
      if (!widget.isCollection)
        _optTile(
          mode: _PayMode.dueSkip,
          title: 'Current Order Only',
          subtitle: f.subPackageOnly,
          enabled: dues <= f.minDueLimit, // prepaid has no due → always on
        ),
      if (!widget.isCollection)
        _optTile(
          mode: _PayMode.wallet,
          title: 'Pay from Wallet',
          subtitle: f.subWallet,
          enabled: false, // always disabled for now
        ),
    ];

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Expanded(
                child: Text(
                  'Hyviun wallet balance',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _C.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _money(
                prepaid ? _walletBal : dues,
                size: 24,
                color: prepaid ? _C.saveGreen : (dues > 0 ? _C.danger : _C.ink),
              ),
            ],
          ),
          if (prepaid || (widget.isCollection && dues <= 0)) ...[
            const SizedBox(height: 6),
            Text(
              widget.isCollection
                  ? (prepaid
                      ? 'This user has wallet credit. Minimum ₹${_inr(_prepaidMinAdd)} can be added.'
                      : 'No pending balance. You can collect any amount.')
                  : 'Note: Ordering from the Hyviun wallet is not available right '
                      'now, so please pay by link.',
              style: TextStyle(fontSize: 12, height: 1.35, color: _C.inkLight),
            ),
          ],
          if (!(widget.isCollection && dues <= 0 && !prepaid)) ...[
            const SizedBox(height: 16),
            const Divider(height: 1, color: _C.border),
            const SizedBox(height: 14),
            ...opts,
          ],
          // collection: amount field sits just below the last option
          if (widget.isCollection) ...[
            if (dues <= 0 && !prepaid) const SizedBox(height: 16),
            _collectionAmountField(),
          ],
        ],
      ),
    );
  }

  // ── Bill summary ────────────────────────────────────────────────────────
  Widget _dashed() => LayoutBuilder(
    builder: (context, box) {
      final n = (box.maxWidth / 6).floor();
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: List.generate(
          n,
          (_) => Container(width: 3, height: 1, color: _C.border),
        ),
      );
    },
  );

  Widget _billRow(
    IconData icon,
    String title,
    Widget value, {
    VoidCallback? onTap,
    Key? labelKey,
  }) {
    final row = Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _C.primarySoft,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 18, color: _C.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            key: labelKey,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: _C.ink,
              decoration: onTap != null ? TextDecoration.underline : null,
              decorationStyle: TextDecorationStyle.dotted,
            ),
          ),
        ),
        value,
      ],
    );
    return onTap == null
        ? row
        : GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: row,
        );
  }

  void _showChargesInfo() {
    final f = _fees;
    if (f == null) return;
    final box = _gstKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return;
    final topLeft = box.localToGlobal(Offset.zero);
    final anchor = topLeft & box.size; // the tapped "GST & Other Charges" label

    final feeBase = _feeBase;

    Widget fee(String name, _FeeRule rule) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: _C.ink,
              ),
            ),
          ),
          _feeValue(rule.amountOn(feeBase), struck: rule.free),
        ],
      ),
    );

    final chargesTotal = _bill.charges;

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: Colors.black.withOpacity(0.35),
      transitionDuration: const Duration(milliseconds: 160),
      transitionBuilder:
          (ctx, anim, _, child) => FadeTransition(opacity: anim, child: child),
      pageBuilder: (ctx, _, __) {
        const sideGap = 24.0;
        const arrowW = 20.0;
        const arrowH = 10.0;
        final media = MediaQuery.of(ctx);
        final cardW = media.size.width - sideGap * 2;
        // popup goes above the label; flips below when there is no room
        final above = anchor.top > 330;
        // arrow centre follows the label, kept inside the rounded card
        final arrowCx =
            (anchor.center.dx - sideGap)
                .clamp(24.0 + arrowW / 2, cardW - 24.0 - arrowW / 2)
                .toDouble();

        final card = Container(
          width: cardW,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _C.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: _C.navy.withOpacity(0.18),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'GST & Other Charges',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _C.ink,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.of(ctx).pop(),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: _C.inkLight,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              fee('Delivery charge', f.delivery),
              fee('Platform fee', f.platform),
              fee('Handling fee', f.handling),
              const SizedBox(height: 8),
              _dashed(),
              const SizedBox(height: 10),
              const Text(
                'GST',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: _C.ink,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Product price includes GST (if applicable)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _C.primary,
                ),
              ),
              const SizedBox(height: 10),
              _dashed(),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Total',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _C.ink,
                      ),
                    ),
                  ),
                  _feeValue(chargesTotal, bold: true, plain: true),
                ],
              ),
            ],
          ),
        );

        // the little triangle that points at the tapped label
        final pointer = Padding(
          padding: EdgeInsets.only(left: arrowCx - arrowW / 2),
          child: ClipPath(
            clipper: _TriangleClipper(pointUp: !above),
            child: Container(width: arrowW, height: arrowH, color: _C.white),
          ),
        );

        final bubble = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: above ? [card, pointer] : [pointer, card],
        );

        return Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Positioned(
                left: sideGap,
                width: cardW,
                // 4px gap between the pointer tip and the label
                bottom: above ? media.size.height - anchor.top + 4 : null,
                top: above ? null : anchor.bottom + 4,
                child: bubble,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _billSummary() {
    final b = _bill;
    final loading = _feesLoading && _serverBill == null;
    // postpaid + Minimum Payment only: due left in the wallet after this payment
    final showRemaining =
        _mode == _PayMode.duePart && !_isPrepaid && b.existingDue > 0;
    final remainingAfter =
        (_dues - b.existingDue) < 0 ? 0.0 : (_dues - b.existingDue);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.receipt_long_rounded, size: 20, color: _C.primary),
              SizedBox(width: 10),
              Text(
                'Bill Summary',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _C.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _dashed(),
          const SizedBox(height: 14),
          _billRow(
            Icons.shopping_bag_outlined,
            'Total cart value',
            _money(_itemsTotal, size: 14),
          ),
          if (_isPartialOrder) ...[
            const SizedBox(height: 12),
            _billRow(
              Icons.check_circle_outline_rounded,
              'Already paid',
              Text(
                '- ${_inr(_alreadyPaid)}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: _C.ink,
                ),
              ),
            ),
            const SizedBox(height: 12),
            _billRow(
              Icons.hourglass_bottom_rounded,
              'Remaining order amount',
              _money(_orderPayable, size: 14),
            ),
          ],
          if (_mode == _PayMode.partial) ...[
            const SizedBox(height: 12),
            _billRow(
              Icons.pie_chart_outline_rounded,
              _partialPctText.isEmpty
                  ? 'Partial Payment'
                  : 'Partial Payment ($_partialPctText)',
              _money(_partAmt, size: 14),
            ),
          ],
          if (b.existingDue > 0 &&
              (_mode == _PayMode.dueFull || _mode == _PayMode.duePart)) ...[
            const SizedBox(height: 12),
            _billRow(
              Icons.payments_outlined,
              'Due',
              _money(b.existingDue, size: 14),
            ),
          ],
          if (!_usePartialApi) ...[
            const SizedBox(height: 12),
            _billRow(
              Icons.percent_rounded,
              'GST & Other Charges',
              loading
                  ? const Text(
                    '--',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  )
                  : _feeValue(b.charges, bold: true),
              onTap: loading ? null : _showChargesInfo,
              labelKey: _gstKey,
            ),
          ],
          const SizedBox(height: 14),
          _dashed(),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _C.primary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.bookmark_rounded,
                  size: 18,
                  color: _C.primary,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'To Pay',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _C.ink,
                      ),
                    ),
                    Text(
                      'Inclusive of all taxes & charges',
                      style: TextStyle(fontSize: 11, color: _C.inkLight),
                    ),
                  ],
                ),
              ),
              loading
                  ? const Text(
                    '--',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  )
                  : _money(b.total, size: 17),
            ],
          ),
          if (showRemaining) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: _C.primarySoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 18,
                    color: _C.primary,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'After this due payment, your Hyviun wallet balance will be',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: _C.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _money(
                    remainingAfter,
                    size: 15,
                    color: remainingAfter > 0 ? _C.danger : _C.saveGreen,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Info note (before the Generate button) ──────────────────────────────
  Widget _infoNote() => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _C.primarySoft,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _C.primary.withOpacity(0.18)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline_rounded, size: 18, color: _C.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            widget.isCollection
                ? 'This link only collects the payment. Share it with the customer so they can pay online.'
                : widget.placeOrder
                ? 'When the customer pays through this link, the order will be placed automatically. '
                    'No need to place the order separately.'
                : 'This order is already placed. This link is only to collect the payment for it.',
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: _C.primary,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _generateButton() {
    final canGenerate =
        !_submitting &&
        !_feesLoading &&
        !_walletLoading &&
        _fees != null &&
        _singleDate &&
        (!widget.isCollection || _customerSelected);
    if (!_feesLoading && _fees == null) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _loadFees,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Retry loading charges'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      );
    }
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: canGenerate ? _generate : null,
        icon: const Icon(Icons.link_rounded, size: 20),
        label: Text(_link == null ? 'Generate Link' : 'Generate New Link'),
        style: ElevatedButton.styleFrom(
          backgroundColor: _C.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 54),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }

  // ── Link card: link + Copy + WhatsApp ───────────────────────────────────
  Widget _linkCard() {
    const waGreen = Color(0xFF25D366);
    final l = _link!;
    final url = l.url;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _C.saveGreen.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: _C.saveGreen,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Payment Link Generated',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.black,
                      ),
                    ),
                    Text(
                      l.expiresIn.isEmpty
                          ? 'Share the link with the customer'
                          : 'Valid for ${l.expiresIn} · share with the customer',
                      style: const TextStyle(fontSize: 12, color: _C.inkLight),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _C.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _C.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.link_rounded, size: 18, color: _C.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    url.isEmpty ? 'N/A' : url,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _C.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed:
                      url.isEmpty
                          ? null
                          : () async {
                            await Clipboard.setData(ClipboardData(text: url));
                            if (mounted) setState(() => _copied = true);
                          },
                  icon: Icon(
                    _copied ? Icons.check_rounded : Icons.copy_rounded,
                    size: 18,
                  ),
                  label: Text(_copied ? 'Copied' : 'Copy'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _C.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(0, 52),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: url.isEmpty ? null : () => _openWhatsApp(l),
                  icon: const FaIcon(FontAwesomeIcons.whatsapp, size: 20),
                  label: const Text('WhatsApp'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: waGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(0, 52),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  // COLLECTION MODE — UI
  //   form card (user · amount · reason · validity) → user card →
  //   bill summary → Hyviun wallet card (Total / Minimum) → note → button
  // ─────────────────────────────────────────────────────────────────────
  List<Widget> _collectionBody() => [
    if (!_userPrefilled)
      IgnorePointer(ignoring: _link != null, child: _collectionUserCard()),
    if (_customerSelected) ...[
      _detailsCard(),
      IgnorePointer(ignoring: _link != null, child: _proceedCard()),
      IgnorePointer(ignoring: _link != null, child: _collectionFieldsCard()),
      _collectionBill(),
      _infoNote(),
    ],
    if (_link == null) _generateButton(),
    if (_link != null) _linkCard(),
  ];

  Widget _fieldLabel(IconData icon, String text, {bool required = true}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 13, color: _C.inkLight),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: _C.inkLight,
            ),
          ),
          if (required) ...[
            const SizedBox(width: 3),
            const Text(
              '*',
              style: TextStyle(
                fontSize: 14,
                height: 1,
                fontWeight: FontWeight.w800,
                color: _C.danger,
              ),
            ),
          ],
        ],
      ),
    );
  }

  InputDecoration _inputDeco({
    String? hint,
    String? prefixText,
    Widget? prefixIcon,
    Widget? suffixIcon,
    String? helper,
    String? error,
  }) {
    OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: c, width: w),
    );
    return InputDecoration(
      isDense: true,
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 12.5, color: _C.inkLighter),
      prefixText: prefixText,
      prefixStyle: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: _C.inkLight,
      ),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      helperText: helper,
      helperMaxLines: 2,
      helperStyle: const TextStyle(fontSize: 11.5, color: _C.inkLight),
      errorText: error,
      errorMaxLines: 2,
      errorStyle: const TextStyle(fontSize: 11.5, color: _C.danger),
      filled: true,
      fillColor: _C.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: b(_C.border),
      enabledBorder: b(_C.border),
      disabledBorder: b(_C.border),
      focusedBorder: b(_C.primary, 1.5),
      errorBorder: b(_C.danger),
      focusedErrorBorder: b(_C.danger),
    );
  }

  /// User autocomplete (name / id / mobile) with a dropdown of matches
  Widget _userField() {
    return LayoutBuilder(
      builder: (context, box) {
        return RawAutocomplete<Customer>(
          textEditingController: _userCtrl,
          focusNode: _userFocus,
          displayStringForOption: _custLabel,
          optionsBuilder: (v) {
            final q = v.text.trim().toLowerCase();
            if (_customers.isEmpty) return const Iterable<Customer>.empty();
            if (q.isEmpty) return _customers.take(30);
            return _customers
                .where(
                  (c) =>
                      c.name.toLowerCase().contains(q) ||
                      c.userId.toLowerCase().contains(q) ||
                      c.mobileNumber.contains(q),
                )
                .take(30);
          },
          onSelected: _selectCustomer,
          fieldViewBuilder: (ctx, ctrl, focus, onSubmit) {
            return TextField(
              controller: ctrl,
              focusNode: focus,
              enabled: !_submitting,
              textInputAction: TextInputAction.search,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _C.ink,
              ),
              onChanged: (t) {
                // editing the text after picking a user un-picks them
                if (_customerSelected && t != _custLabel(_customer)) {
                  _clearCustomer();
                } else {
                  setState(() {});
                }
              },
              decoration: _inputDeco(
                hint:
                    _loadingCustomers
                        ? 'Loading users…'
                        : 'Search by name, ID or mobile',
                prefixIcon: const Icon(
                  Icons.person_search_rounded,
                  size: 20,
                  color: _C.primary,
                ),
                suffixIcon:
                    _loadingCustomers
                        ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                        : (ctrl.text.isNotEmpty
                            ? IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: _C.inkLight,
                              ),
                              onPressed: () {
                                ctrl.clear();
                                _clearCustomer();
                              },
                            )
                            : null),
              ),
            );
          },
          optionsViewBuilder: (ctx, onSel, options) {
            final list = options.toList();
            return Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 6,
                color: _C.white,
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: 240,
                    maxWidth: box.maxWidth,
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: list.length,
                    separatorBuilder:
                        (_, __) => const Divider(height: 1, color: _C.border),
                    itemBuilder: (_, i) {
                      final c = list[i];
                      return InkWell(
                        onTap: () => onSel(c),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _custLabel(c),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: _C.ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Top card: the user field alone
  Widget _collectionUserCard() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(Icons.person_outline_rounded, 'USER'),
          _userField(),
          if (!_loadingCustomers && _customers.isEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _loadCustomers,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Retry loading users'),
              ),
            ),
        ],
      ),
    );
  }

  /// Amount field — lives inside the Hyviun wallet card, below the options
  Widget _collectionAmountField() {
    final mode = _mode;
    final locked = mode == _PayMode.dueFull;
    final ready = _customerSelected && _wallet != null;

    String helper;
    String? error;
    if (_walletLoading) {
      helper = 'Loading balance…';
    } else if (_wallet == null) {
      helper = 'User balance could not be loaded';
    } else if (_dues <= 0 && !_isPrepaid) {
      helper = 'No pending balance · enter the amount to collect';
    } else if (mode == null) {
      helper =
          'Pending balance ₹${_inr(_dues)} · choose a payment option above';
    } else if (mode == _PayMode.dueFull) {
      helper = 'Total pending balance';
    } else {
      helper = 'Minimum ₹${_inr(_addFundsMin)} to add to the wallet';
      if (_amtCtrl.text.trim().isNotEmpty && _collAmt < _addFundsMin - 0.005) {
        error = 'Amount cannot be less than ₹${_inr(_addFundsMin)}';
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(Icons.currency_rupee_rounded, 'AMOUNT'),
        TextField(
          controller: _amtCtrl,
          enabled: ready && !_submitting,
          readOnly: locked,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$')),
          ],
          onChanged: (_) => setState(() {}),
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: _C.ink,
          ),
          decoration: _inputDeco(
            hint: 'Enter amount',
            prefixText: '₹ ',
            helper: helper,
            error: error,
          ),
        ),
      ],
    );
  }

  /// Below the wallet card: link validity → reason
  Widget _collectionFieldsCard() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _validityCard(),
          _fieldLabel(Icons.notes_rounded, 'REASON'),
          TextField(
            controller: _noteCtrl,
            enabled: !_submitting,
            maxLines: 2,
            minLines: 1,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _C.ink,
            ),
            decoration: _inputDeco(
              hint: 'e.g. Pending balance payment',
            ).copyWith(counterText: ''),
          ),
        ],
      ),
    );
  }

  /// Bill summary for a collection: pending balance → amount → balance left
  Widget _collectionBill() {
    final pay = _link?.amount ?? _collAmt;
    // "Add Funds To Wallet": the row is titled Additional Fund
    final isAddOn = _mode == _PayMode.dueAddOn;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.receipt_long_rounded, size: 20, color: _C.primary),
              SizedBox(width: 10),
              Text(
                'Bill Summary',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _C.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _dashed(),
          const SizedBox(height: 14),
          _billRow(
            isAddOn
                ? Icons.add_circle_outline_rounded
                : Icons.payments_outlined,
            isAddOn ? 'Additional Fund' : 'Due',
            _money(pay, size: 14),
          ),
          const SizedBox(height: 14),
          _dashed(),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _C.primary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.bookmark_rounded,
                  size: 18,
                  color: _C.primary,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'To Pay',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _C.ink,
                  ),
                ),
              ),
              _money(pay, size: 17),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        _close();
        return false;
      },
      child: Scaffold(
        backgroundColor: _C.white,
        appBar: _appBar(),
        body: SafeArea(
          top: false,
          child: Stack(
            children: [
              SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                child: Column(
                  children:
                      widget.isCollection
                          ? _collectionBody()
                          : [
                            _detailsCard(),
                            _productsCard(),
                            IgnorePointer(
                              ignoring: _link != null,
                              child: Column(
                                children: [_proceedCard(), _validityCard()],
                              ),
                            ),
                            _billSummary(),
                            _infoNote(),
                            if (_link == null) _generateButton(),
                            if (_link != null) _linkCard(),
                          ],
                ),
              ),
              if (_submitting)
                Positioned.fill(
                  child: Container(
                    color: Colors.white.withOpacity(0.85),
                    child: const Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
