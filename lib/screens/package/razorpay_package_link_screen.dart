// lib/screens/package/razorpay_package_link_screen.dart
//
// Razorpay Package Payment Link — mirrors razorpay_package_ui.php
// ─────────────────────────────────────────────────────────────────────────────
// Flow:
//   1. On open → load users, packages (get_package_razorpay) and slots (get_slots)
//   2. Pick user, pick package  → amount is auto-filled (read-only)
//                               → to_date = from_date + (package_duration - 1) days
//   3. Pick from date (to date auto) and a slot (session AM/PM derived)
//   4. Generate → razorpay_package_link → link card below the bill summary (Copy / WhatsApp)
//
// Layout: 2 tabs + floating bottom button (Next / Generate)
//   Tab 1 "Package Details" → user, package + slot, dates, link validity, live packages
//   Tab 2 "Payment Link"    → user card + wallet, payment options, bill summary,
//                      generate-link button, generated link card
//
// acon (employee_id / session_id) is NOT built here: ApiService.callApi(
// requireAuth: true) adds it, exactly like in package_activation_screen.dart.
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';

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

  /// Soft price-box gradient: blue tint fading into mint (same as package card).
  static const priceGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFFE9EEFF), Color(0xFFE6F6EE)],
  );
}

/// White rounded card with the soft navy shadow used by the package cards.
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

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────

/// user from user_dropdown_list  →  { user_id, first_name, last_name }
class _UserOpt {
  final String userId;
  final String name;
  const _UserOpt({required this.userId, required this.name});

  factory _UserOpt.fromJson(Map<String, dynamic> j) {
    final first = j['first_name']?.toString() ?? '';
    final last = j['last_name']?.toString() ?? '';
    final full = '$first $last'.trim();
    return _UserOpt(userId: j['user_id']?.toString() ?? '', name: full);
  }

  /// Display-only id: first 5 chars hidden (the full [userId] is still what
  /// gets sent to the API and still works for searching).
  String get shortId => userId.length > 5 ? userId.substring(5) : userId;

  String get label => name.isEmpty ? shortId : '$name ($shortId)';

  /// Text used for searching — includes the full id so typing it still works.
  String get searchText => name.isEmpty ? userId : '$name ($userId)';
}

/// package from get_package_razorpay →
/// { package_id, package_name, package_price, package_duration }
/// how the customer wants to pay for this package order
enum _PayMode {
  wallet, //   Pay from Wallet   → prepaid users with balance; wallet covers part/all of the package
  linkOnly, // settled account   → link for the package amount (no choice shown)
  dueFull, //  Total Payment     → package + full due
  duePart, //  Minimum Payment   → package + (due - 300) or more
  dueSkip, //  Package Order Only → package only, due stays (only if due <= 300)
}

/// remote settings file (min due limit, fees, option subtitles)
const String _kConfigUrl =
    'https://ni.nativer.in/ac/gamma/crista/api/package/razorpay.php';

/// one fee line from razorpay.json → { type: number|percentage, free_badge: yes|no, charge }
class _FeeRule {
  final bool percent; // true → `value` is a % of (package + due being paid)
  final bool free; // true → fee is waived: struck out + "Free" badge, pays 0
  final double value;
  const _FeeRule({
    required this.percent,
    required this.free,
    required this.value,
  });

  /// the fee amount before any waiver (2 decimals)
  double amountOn(double base) {
    final v = percent ? base * value / 100 : value;
    return (v * 100).round() / 100;
  }

  /// what the customer actually pays
  double chargedOn(double base) => free ? 0 : amountOn(base);

  String get percentLabel =>
      value == value.roundToDouble()
          ? value.toStringAsFixed(0)
          : value.toString();

  factory _FeeRule.fromJson(dynamic j, String name) {
    if (j is! Map) throw FormatException('razorpay.json: missing "$name"');
    final type = j['type']?.toString().trim().toLowerCase();
    final free = j['free_badge']?.toString().trim().toLowerCase();
    final v = double.tryParse(j['charge']?.toString() ?? '');
    if ((type != 'number' && type != 'percentage') ||
        (free != 'yes' && free != 'no') ||
        v == null ||
        v < 0) {
      throw FormatException('razorpay.json: invalid "$name"');
    }
    return _FeeRule(
      percent: type == 'percentage',
      free: free == 'yes',
      value: v,
    );
  }
}

/// settings loaded from the config URL (no built-in defaults — it is required)
class _PayConfig {
  final double minDueLimit;
  final _FeeRule delivery;
  final _FeeRule platform;
  final _FeeRule handling;
  final String subTotal;
  final String subMinimum;
  final String subPackageOnly;
  final String subWallet;
  const _PayConfig({
    required this.minDueLimit,
    required this.delivery,
    required this.platform,
    required this.handling,
    required this.subTotal,
    required this.subMinimum,
    required this.subPackageOnly,
    required this.subWallet,
  });

  factory _PayConfig.fromJson(Map<String, dynamic> j) {
    final ch = j['charges'];
    final sub = j['option_subtitles'];
    if (ch is! Map || sub is! Map) {
      throw const FormatException('razorpay.json: missing sections');
    }
    final limit = double.tryParse(j['min_due_limit']?.toString() ?? '');
    if (limit == null) {
      throw const FormatException('razorpay.json: invalid "min_due_limit"');
    }
    String str(dynamic v, String key) {
      final x = v?.toString().trim() ?? '';
      if (x.isEmpty) throw FormatException('razorpay.json: invalid "$key"');
      return x;
    }

    return _PayConfig(
      minDueLimit: limit,
      delivery: _FeeRule.fromJson(ch['delivery_charge'], 'delivery_charge'),
      platform: _FeeRule.fromJson(ch['platform_fee'], 'platform_fee'),
      handling: _FeeRule.fromJson(ch['handling_fee'], 'handling_fee'),
      subTotal: str(sub['total_payment'], 'total_payment'),
      subMinimum: str(sub['minimum_payment'], 'minimum_payment'),
      subPackageOnly: str(sub['package_only'], 'package_only'),
      subWallet: str(sub['pay_from_wallet'], 'pay_from_wallet'),
    );
  }
}

/// slot from get_slots → { slot_id, slot_name, start/end_time_formatted }
class _SlotOpt {
  final String slotId;
  final String name;
  final String start;
  final String end;
  const _SlotOpt({
    required this.slotId,
    required this.name,
    required this.start,
    required this.end,
  });

  // "05:00:00 AM" → "05:00 AM"
  static String _short(String t) =>
      t.replaceFirst(RegExp(r':\d\d (?=AM|PM)'), ' ');

  factory _SlotOpt.fromJson(Map<String, dynamic> j) => _SlotOpt(
    slotId: j['slot_id']?.toString() ?? '',
    name: j['slot_name']?.toString() ?? '',
    start: _short(j['start_time_formatted']?.toString() ?? ''),
    end: _short(j['end_time_formatted']?.toString() ?? ''),
  );

  String get range => '$start - $end';
  String get label => '$name ($range)';
}

/// user wallet / profile from user_start_subscription_list
class _WalletInfo {
  final String mobile;
  final String altMobile;
  final String address;
  final String area;
  final String city;
  final String pincode;
  final String cluster;
  final double closingBalance;
  final double upcomingAmount;
  final double availableCredit;
  final bool hasPrepaidCredit;
  final int livePackages;
  const _WalletInfo({
    required this.mobile,
    required this.altMobile,
    required this.address,
    required this.area,
    required this.city,
    required this.pincode,
    required this.cluster,
    required this.closingBalance,
    required this.upcomingAmount,
    required this.availableCredit,
    required this.hasPrepaidCredit,
    required this.livePackages,
  });

  factory _WalletInfo.fromJson(Map<String, dynamic> c) {
    final d = (c['user_details'] as Map?)?.cast<String, dynamic>() ?? {};
    String t(dynamic v) => v?.toString().trim() ?? '';
    double n(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;
    return _WalletInfo(
      mobile: t(d['mobile_number']),
      altMobile: t(d['alter_mobile_number']),
      address: [
        t(d['address']),
        t(d['address_two']),
      ].where((e) => e.isNotEmpty).join(' '),
      area: t(d['area']),
      city: t(d['city']),
      pincode: t(d['pincode']),
      cluster: t(d['cluster_name']),
      closingBalance: n(c['closing_balance']),
      upcomingAmount: n(c['upcoming_amount']),
      availableCredit: n(c['available_credit']),
      hasPrepaidCredit: c['has_prepaid_credit'] == true,
      livePackages:
          int.tryParse(c['live_packages_count']?.toString() ?? '') ?? 0,
    );
  }
}

/// one entry of `live_packages` from user_start_subscription_list
class _LivePackageItem {
  final String referenceId;
  final String packageId;
  final String packageName;
  final String startDate; // yyyy-MM-dd
  final String endDate; // yyyy-MM-dd
  final String duration;
  final int daysUntilEnd;
  final String endsInLabel;
  final String status;
  final String slotName;
  const _LivePackageItem({
    required this.referenceId,
    required this.packageId,
    required this.packageName,
    required this.startDate,
    required this.endDate,
    required this.duration,
    required this.daysUntilEnd,
    required this.endsInLabel,
    required this.status,
    required this.slotName,
  });

  factory _LivePackageItem.fromJson(Map<String, dynamic> j) {
    String t(String k) => j[k]?.toString() ?? '';
    return _LivePackageItem(
      referenceId: t('reference_id'),
      packageId: t('package_id'),
      packageName: t('package_name'),
      startDate: t('start_date'),
      endDate: t('end_date'),
      duration: t('duration'),
      daysUntilEnd: (double.tryParse(t('days_until_end')) ?? 0).toInt(),
      endsInLabel: t('ends_in_label'),
      status: t('status'),
      slotName: t('slot_name'),
    );
  }

  /// "2026-10-15" → "15 Oct 2026" (falls back to the raw text)
  static String prettyDate(String ymd) {
    final d = DateTime.tryParse(ymd);
    if (d == null) return ymd;
    return '${_p(d.day)} ${_kMonths[d.month - 1]} ${d.year}';
  }
}

class _PkgProduct {
  final String name;
  final String rule; // DAILY / WEEKDAY
  final List<String> weekdays;
  final double totalQty;
  final String unit;
  const _PkgProduct({
    required this.name,
    required this.rule,
    required this.weekdays,
    required this.totalQty,
    required this.unit,
  });

  factory _PkgProduct.fromJson(Map<String, dynamic> j) => _PkgProduct(
    name: j['product_name']?.toString() ?? '',
    rule: j['delivery_rule']?.toString().toUpperCase() ?? '',
    weekdays:
        (j['allowed_weekdays'] is List)
            ? (j['allowed_weekdays'] as List).map((e) => e.toString()).toList()
            : <String>[],
    totalQty: double.tryParse(j['total_qty']?.toString() ?? '') ?? 0,
    unit: j['unit']?.toString() ?? '',
  );

  String get schedule {
    if (rule == 'DAILY') return 'Daily';
    if (weekdays.isNotEmpty) {
      return weekdays
          .map((d) => d.length > 3 ? d.substring(0, 3) : d)
          .join(', ');
    }
    return '';
  }

  String get qtyText {
    if (totalQty <= 0) return '';
    var t = totalQty.toStringAsFixed(2);
    t = t.replaceFirst(RegExp(r'\.?0+$'), '');
    return unit.isEmpty ? t : '$t $unit';
  }
}

class _PkgOpt {
  final List<_PkgProduct> products;
  final String packageId;
  final String packageName;
  final String priceRaw; // sent back to the server exactly as received
  final double price;
  final int duration;
  const _PkgOpt({
    required this.products,
    required this.packageId,
    required this.packageName,
    required this.priceRaw,
    required this.price,
    required this.duration,
  });

  factory _PkgOpt.fromJson(Map<String, dynamic> j) {
    final raw = j['package_price']?.toString() ?? '';
    return _PkgOpt(
      products:
          (j['package_products'] is List)
              ? (j['package_products'] as List)
                  .whereType<Map>()
                  .map((e) => _PkgProduct.fromJson(e.cast<String, dynamic>()))
                  .toList()
              : <_PkgProduct>[],
      packageId: j['package_id']?.toString() ?? '',
      packageName: j['package_name']?.toString() ?? '',
      priceRaw: raw,
      price: double.tryParse(raw) ?? 0,
      duration: int.tryParse(j['package_duration']?.toString() ?? '') ?? 0,
    );
  }

  String get label => '$packageName (₹$priceRaw)';

  // searching still matches the id, but the id is never displayed
  String get searchText => '$packageName $packageId';
}

/// the payment link just generated (shown as a card under the bill summary)
class _LinkResult {
  final String url;
  final String phone;
  final String customerName;
  final String packageName;
  final String amount;
  const _LinkResult({
    required this.url,
    required this.phone,
    required this.customerName,
    required this.packageName,
    required this.amount,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// HELPERS
// ─────────────────────────────────────────────────────────────────────────────

String _p(int n) => n.toString().padLeft(2, '0');
String _ymd(DateTime d) => '${d.year}-${_p(d.month)}-${_p(d.day)}';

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
String _readable(DateTime d) =>
    '${_p(d.day)} ${_kMonths[d.month - 1]} ${d.year}';

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

DateTime _addDays(DateTime d, int n) {
  final r = DateTime(d.year, d.month, d.day).add(Duration(days: n));
  return DateTime(r.year, r.month, r.day);
}

bool _isError(Map<String, dynamic> content) {
  final e = content['error'];
  return e == true || e?.toString() == 'true' || e?.toString() == '1';
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class RazorpayPackageLinkScreen extends StatefulWidget {
  final Map<String, dynamic> employee;
  const RazorpayPackageLinkScreen({super.key, this.employee = const {}});

  @override
  State<RazorpayPackageLinkScreen> createState() =>
      _RazorpayPackageLinkScreenState();
}

class _RazorpayPackageLinkScreenState extends State<RazorpayPackageLinkScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _api = ApiService();
  late final TabController _tabs;
  final ScrollController _scrollDetails = ScrollController(); // tab 1
  final ScrollController _scroll = ScrollController(); // tab 2 (payment)
  List<_LivePackageItem> _livePackages = [];

  List<_UserOpt> _users = [];
  List<_PkgOpt> _packages = [];

  bool _initLoading = true;
  bool _submitting = false;

  _UserOpt? _user;
  _WalletInfo? _wallet;
  bool _walletLoading = false;
  _PayMode? _payMode;
  late _PayConfig _cfg; // loaded from razorpay.json
  bool _cfgLoaded = false;
  _LinkResult? _link; // generated link shown as a card below the bill summary
  bool _linkCopied = false;
  final GlobalKey _gstKey = GlobalKey();
  final TextEditingController _partCtrl = TextEditingController();
  String? _walletError;
  final TextEditingController _userCtrl = TextEditingController();
  final FocusNode _userFocus = FocusNode();
  _PkgOpt? _pkg;
  final TextEditingController _pkgCtrl = TextEditingController();
  final FocusNode _pkgFocus = FocusNode();
  late DateTime _from;
  late DateTime _to;
  List<_SlotOpt> _slots = [];
  _SlotOpt? _slot;
  final TextEditingController _slotCtrl = TextEditingController();
  final FocusNode _slotFocus = FocusNode();

  /// payment-link validity in hours (slider: 6 → 48), sent to the API as `validity`
  static const int _validityMin = 6;
  static const int _validityMax = 48;
  static const int _validityDefault = 24;
  int _validity = _validityDefault;

  /// first 2 slots (Early Morning, Morning) → AM, the other 3 → PM
  String? get _session {
    final i = _slot == null ? -1 : _slots.indexOf(_slot!);
    if (i < 0) return null;
    return i < 2 ? 'AM' : 'PM';
  }

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _tabs.addListener(() {
      if (mounted) setState(() {}); // keeps the tab bar highlight in sync
    });
    _from = _today();
    _to = _addDays(_from, 30); // same default as the web form (+30 days)
    _init();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _scrollDetails.dispose();
    _scroll.dispose();
    _userCtrl.dispose();
    _userFocus.dispose();
    _pkgCtrl.dispose();
    _pkgFocus.dispose();
    _slotCtrl.dispose();
    _slotFocus.dispose();
    _partCtrl.dispose();
    super.dispose();
  }

  // ── Generic API call: returns `content`, throws on content.error ────────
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

  // ── Init: both lists in parallel ────────────────────────────────────────
  Future<void> _init() async {
    if (mounted) setState(() => _initLoading = true);
    final errors = await Future.wait([
      _fetchUsers(),
      _fetchPackages(),
      _fetchSlots(),
      _fetchConfig(),
    ]);
    if (!mounted) return;
    setState(() => _initLoading = false);
    final msg = errors.whereType<String>().join('\n');
    if (msg.isNotEmpty) _toast(msg, error: true);
  }

  /// razorpay.json → min due limit, fees, option subtitles (required).
  Future<String?> _fetchConfig() async {
    try {
      final res = await http
          .get(Uri.parse(_kConfigUrl))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        throw Exception('HTTP ${res.statusCode}');
      }
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      if (j is! Map<String, dynamic>) {
        throw const FormatException('razorpay.json is not an object');
      }
      _cfg = _PayConfig.fromJson(j);
      _cfgLoaded = true;
      return null;
    } catch (e) {
      _cfgLoaded = false;
      return 'Could not load payment settings. Please retry.';
    }
  }

  /// API: user_dropdown_list
  Future<String?> _fetchUsers() async {
    try {
      final content = await _call('user_dropdown_list', const {});
      final raw = (content['users'] as List?) ?? const [];
      _users =
          raw
              .whereType<Map>()
              .map((e) => _UserOpt.fromJson(e.cast<String, dynamic>()))
              .toList();
      return null;
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  /// API: get_slots → content.data[]
  Future<String?> _fetchSlots() async {
    try {
      final content = await _call('get_slots', const {});
      final raw = (content['data'] as List?) ?? const [];
      _slots =
          raw
              .whereType<Map>()
              .map((e) => _SlotOpt.fromJson(e.cast<String, dynamic>()))
              .toList();
      return null;
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  /// API: get_package_razorpay
  Future<String?> _fetchPackages() async {
    try {
      final content = await _call('get_package_razorpay', const {});
      final raw = (content['packages'] as List?) ?? const [];
      _packages =
          raw
              .whereType<Map>()
              .map((e) => _PkgOpt.fromJson(e.cast<String, dynamic>()))
              .toList();
      return null;
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  /// API: user_start_subscription_list → wallet + profile of the picked user
  Future<void> _fetchWallet(String userId) async {
    setState(() {
      _payMode = null;
      _partCtrl.clear();
      _wallet = null;
      _walletError = null;
      _livePackages = [];
      _walletLoading = true;
    });
    try {
      final content = await _call('user_start_subscription_list', {
        'user_id': userId,
      });
      if (!mounted || _user?.userId != userId) return; // user changed meanwhile
      final rawLive = (content['live_packages'] as List?) ?? const [];
      setState(() {
        _wallet = _WalletInfo.fromJson(content);
        _livePackages =
            rawLive
                .whereType<Map>()
                .map(
                  (e) => _LivePackageItem.fromJson(e.cast<String, dynamic>()),
                )
                .toList();
        _walletLoading = false;
      });
    } catch (e) {
      if (!mounted || _user?.userId != userId) return;
      setState(() {
        _walletError = e.toString().replaceFirst('Exception: ', '');
        _walletLoading = false;
      });
    }
  }

  void _resetWallet() {
    _payMode = null;
    _partCtrl.clear();
    _wallet = null;
    _walletError = null;
    _livePackages = [];
    _walletLoading = false;
  }

  // ── Toast (same look as the package screen snackbar) ───────────────────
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

  // ── to_date = from_date + (package_duration - 1) (only when duration > 0)
  // The start day itself counts as day 1, so a 30-day package starting on
  // 1 Jan ends on 30 Jan (not 31 Jan).
  void _recalcToDate() {
    final d = _pkg?.duration ?? 0;
    if (d > 0) _to = _addDays(_from, d - 1);
  }

  // ── Pickers ─────────────────────────────────────────────────────────────
  Future<void> _pickFromDate() async {
    final today = _today();
    final initial = _from.isBefore(today) ? today : _from;
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: _addDays(today, 365 * 3),
    );
    if (d != null) {
      setState(() {
        _from = d;
        _recalcToDate();
      });
    }
  }

  // ── Validation — same order / messages as the web form ──────────────────
  // ── Prepaid / postpaid (closing balance: negative = prepaid credit) ────
  bool get _isPrepaid => (_wallet?.closingBalance ?? 0) < 0;
  double get _dues {
    final c = _wallet?.closingBalance ?? 0;
    return c > 0 ? c : 0;
  }

  double get _walletBal => _isPrepaid ? (_wallet?.availableCredit ?? 0) : 0;
  double get _partAmt => double.tryParse(_partCtrl.text.trim()) ?? 0;

  /// wallet money used for this order (only in "Pay from Wallet" mode):
  /// the wallet balance, capped at the package value
  double get _walletUsed {
    if (_mode != _PayMode.wallet || _pkg == null) return 0;
    final price = _pkg!.price;
    final used = _walletBal < price ? _walletBal : price;
    return used > 0 ? used : 0;
  }

  /// what is still to be paid by link: package - wallet + due + charges
  double get _payableNow {
    final p = _pkg;
    if (p == null) return 0;
    final v = p.price - _walletUsed + _existingDue + _chargesTotal;
    return v > 0 ? v : 0;
  }

  /// least amount of the due that must be paid with the package (due - 300)
  double get _minPay {
    final m = _dues - _cfg.minDueLimit;
    return m > 0 ? m : 0;
  }

  /// chosen option; a settled account (closing 0) needs no choice
  _PayMode? get _mode {
    if (_wallet == null) return null;
    if (_wallet!.closingBalance == 0) return _PayMode.linkOnly;
    // prepaid: Package Order Only is the only option, so it is pre-selected;
    // postpaid must pick an option
    if (_payMode == null && _isPrepaid) return _PayMode.dueSkip;
    return _payMode;
  }

  /// title of the selected payment option, sent to the API as `payment_type`
  /// (a settled account shows no options → package amount only)
  String get _paymentType {
    switch (_mode) {
      case _PayMode.dueFull:
        return 'Total Payment';
      case _PayMode.duePart:
        return 'Minimum Payment';
      case _PayMode.wallet:
        return 'Pay from Wallet';
      case _PayMode.dueSkip:
      case _PayMode.linkOnly:
      default:
        return 'Package Only';
    }
  }

  /// due amount that goes into this payment link (existing_due)
  double get _existingDue {
    switch (_mode) {
      case _PayMode.dueFull:
        return _dues;
      case _PayMode.duePart:
        return _partAmt;
      default:
        return 0;
    }
  }

  /// amount the percentage fees are calculated on (package + due paid now)
  double get _feeBase => (_pkg?.price ?? 0) + _existingDue;

  double get _chargesTotal {
    final b = _feeBase;
    return _cfg.delivery.chargedOn(b) +
        _cfg.platform.chargedOn(b) +
        _cfg.handling.chargedOn(b);
  }

  /// "295" / "295.50" — sent to the server as a string
  String _amtStr(double v) {
    final r = (v * 100).round() / 100;
    return r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toStringAsFixed(2);
  }

  String? _validate() {
    if (_user == null) return 'Please select a user';
    if (_pkg == null) return 'Please select a package';
    if (_pkg!.price <= 0) return 'Please enter a valid package amount';
    if (_to.isBefore(_from)) {
      return 'To date must be greater than or equal to from date';
    }
    if (_slot == null || _session == null) {
      return 'Please select a slot';
    }
    if (_walletLoading) return 'Loading user wallet, please wait';
    if (_wallet == null) return 'User wallet details could not be loaded';
    final m = _mode;
    if (m == null) return 'Please choose a payment option';
    if (m == _PayMode.wallet && _walletBal <= 0) {
      return 'No Hyviun wallet balance available';
    }
    if (m == _PayMode.duePart) {
      if (_partAmt <= 0) return 'Enter the minimum payment amount';
      if (_partAmt < _minPay - 0.005) {
        return 'Minimum payment is ${_inr(_minPay)}';
      }
      if (_partAmt > _dues) return 'Payment cannot be more than the due';
    }
    if (m == _PayMode.dueSkip && _dues > _cfg.minDueLimit) {
      return 'Package Only is not available for this due';
    }
    return null;
  }

  // ── Order straight from the Hyviun wallet (no payment link) ──────────────
  Future<void> _placeWalletOrder() async {
    // TODO: no API has been shared yet for placing a package order from the
    // Hyviun wallet. Plug the request in here (user_id, package_id, dates,
    // slot_id, session …) once its request/response is available.
    _toast('Wallet order API is not connected yet', error: true);
  }

  // ── API: razorpay_package_link ──────────────────────────────────────────
  Future<void> _generate() async {
    if (_submitting) return; // double-tap guard
    final err = _validate();
    if (err != null) {
      // errors about user / package / slot / dates belong to tab 1
      if (_user == null ||
          _pkg == null ||
          _pkg!.price <= 0 ||
          _to.isBefore(_from) ||
          _slot == null) {
        _tabs.animateTo(0);
      }
      _toast(err, error: true);
      return;
    }
    // wallet covers everything (nothing left to pay by link) → wallet order
    if (_mode == _PayMode.wallet && _payableNow <= 0) {
      await _placeWalletOrder();
      return;
    }

    // same number the customer card shows (falls back to the alternate one)
    final w = _wallet;
    final custPhone =
        (w?.mobile.isNotEmpty ?? false) ? w!.mobile : (w?.altMobile ?? '');
    final custName = _user?.name ?? '';
    final pkgName = _pkg?.packageName ?? '';

    setState(() => _submitting = true);
    Map<String, dynamic>? created;
    try {
      final due = _existingDue;
      final base = _pkg!.price + due;
      final walletUsed = _walletUsed;
      // amount still to pay by link (wallet part is already deducted)
      final total = base - walletUsed + _chargesTotal;
      created = await _call('razorpay_package_link', {
        'user_id': _user!.userId,
        'package_id': _pkg!.packageId,
        'package_amount': _pkg!.priceRaw,
        'wallet_amount_used': _amtStr(walletUsed),
        'existing_due': _amtStr(due),
        'delivery_charge': _amtStr(_cfg.delivery.chargedOn(base)),
        'platform_fee': _amtStr(_cfg.platform.chargedOn(base)),
        'handling_fee': _amtStr(_cfg.handling.chargedOn(base)),
        'gst': '0',
        'total_amount': _amtStr(total),
        'from_date': _ymd(_from),
        'to_date': _ymd(_to),
        'session': _session,
        'slot_id': _slot!.slotId,
        'slot_name': _slot!.name,
        'validity': _validity.toString(), // link validity in hours (6–48)
        'payment_type': _paymentType, // selected option title
      });
    } catch (e) {
      _toast(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }

    // link ready → show it as a card below the bill summary
    if (created != null && mounted) {
      final data = created;
      final amt = double.tryParse(data['amount']?.toString() ?? '');
      setState(() {
        _linkCopied = false;
        _link = _LinkResult(
          url: data['payment_url']?.toString() ?? '',
          phone: custPhone,
          customerName: custName,
          packageName: pkgName,
          amount: amt == null ? '' : _inr(amt),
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
    }
  }

  void _clearForm({bool announce = false}) {
    _userCtrl.clear();
    _pkgCtrl.clear();
    _slotCtrl.clear();
    setState(() {
      _link = null;
      _linkCopied = false;
      _user = null;
      _resetWallet();
      _pkg = null;
      _from = _today();
      _to = _addDays(_from, 30);
      _slot = null;
      _validity = _validityDefault;
    });
    _tabs.animateTo(0);
    if (announce) _toast('Form has been reset');
  }

  /// digits only, with the India code added → "919876543210" (null if invalid)
  String? _waNumber(String raw) {
    var d = raw.replaceAll(RegExp(r'\D'), '');
    if (d.length == 11 && d.startsWith('0')) d = d.substring(1);
    if (d.length == 10) d = '91$d';
    return d.length >= 10 ? d : null;
  }

  Future<void> _openWhatsApp({
    required String url,
    required String phone,
    required String customerName,
    required String packageName,
    required String amount,
  }) async {
    final num = _waNumber(phone);
    if (num == null) {
      _toast('Customer mobile number not available', error: true);
      return;
    }
    final who = customerName.isEmpty ? '' : ' $customerName';
    final pkg = packageName.isEmpty ? 'your package' : packageName;
    final amt = amount.isEmpty ? '' : ' ($amount)';
    final msg =
        'Hello$who,\n\nHere is your Hyviun payment link for $pkg$amt:\n$url';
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

  // ── Payment link card (below the bill summary): link + Copy + WhatsApp ──
  Widget _linkCard() {
    const waGreen = Color(0xFF25D366);
    final l = _link!;
    final url = l.url;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(
            icon: Icons.check_circle_rounded,
            accent: _C.saveGreen,
            title: 'Payment Link Generated',
            subtitle: 'Share the link with the customer',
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
                            if (mounted) setState(() => _linkCopied = true);
                          },
                  icon: Icon(
                    _linkCopied ? Icons.check_rounded : Icons.copy_rounded,
                    size: 18,
                  ),
                  label: Text(_linkCopied ? 'Copied' : 'Copy'),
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
                  onPressed:
                      url.isEmpty
                          ? null
                          : () => _openWhatsApp(
                            url: url,
                            phone: l.phone,
                            customerName: l.customerName,
                            packageName: l.packageName,
                            amount: l.amount,
                          ),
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
  // BUILD
  // ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _C.white,
      appBar: _buildAppBar(),
      body: SafeArea(
        top: false,
        child: Stack(
          fit:
              StackFit
                  .expand, // fill full width/height so spinner centers on screen
          children: [
            if (_cfgLoaded)
              Column(
                children: [
                  _tabBar(),
                  Expanded(
                    child: TabBarView(
                      controller: _tabs,
                      // swipe disabled: the validity slider is horizontal
                      physics: const NeverScrollableScrollPhysics(),
                      children: [_detailsTab(), _paymentTab()],
                    ),
                  ),
                ],
              )
            else if (_initLoading)
              const SizedBox.expand() // spinner overlay shows on top
            else
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                child: _configErrorCard(),
              ),
            if (_cfgLoaded && MediaQuery.of(context).viewInsets.bottom == 0)
              _floatingAction(),
            if (_initLoading || _submitting)
              Positioned.fill(
                child: Container(
                  color: Colors.white.withOpacity(0.85),
                  child: const Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ── Floating bottom-fixed action: Next (tab 1) / Generate (tab 2) ───────
  Widget _floatingAction() {
    return Positioned(
      left: 16,
      right: 16,
      bottom: 12,
      child: _tabs.index == 0 ? _nextButton() : _generateButton(),
    );
  }

  // ── Generate button (floating, bottom of tab 2) ─────────────────────────
  Widget _generateButton() {
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap:
                _submitting
                    ? null
                    : (_link != null ? () => _clearForm() : () => _generate()),
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: _C.primary,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: _C.primary.withOpacity(0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _link != null
                        ? Icons.add_link_rounded
                        : (_mode == _PayMode.wallet && _payableNow <= 0)
                        ? Icons.account_balance_wallet_rounded
                        : Icons.link_rounded,
                    color: _C.white,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _link != null
                        ? 'Generate Next Payment Link'
                        : (_mode == _PayMode.wallet && _payableNow <= 0)
                        ? 'Place Order from Wallet'
                        : 'Generate Payment Link',
                    style: const TextStyle(
                      color: _C.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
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

  // ── Tab bar: Package Details · Payment Link ──────────────────────────────────────
  Widget _tabBar() {
    return Container(
      decoration: const BoxDecoration(
        color: _C.white,
        border: Border(bottom: BorderSide(color: _C.border)),
      ),
      child: TabBar(
        controller: _tabs,
        labelColor: _C.primary,
        unselectedLabelColor: _C.inkLight,
        indicatorColor: _C.primary,
        indicatorWeight: 3,
        labelStyle: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
        ),
        unselectedLabelStyle: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        tabs: const [
          Tab(height: 44, text: 'Package Details'),
          Tab(height: 44, text: 'Payment Link'),
        ],
      ),
    );
  }

  Widget _configErrorCard() => Padding(
    padding: const EdgeInsets.only(top: 80),
    child: Column(
      children: [
        const Icon(Icons.cloud_off_rounded, size: 48, color: _C.ink),
        const SizedBox(height: 12),
        const Text(
          'Could not load payment settings',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: _init,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Retry'),
        ),
      ],
    ),
  );

  // ── AppBar (same as Package Management) ─────────────────────────────────
  AppBar _buildAppBar() => AppBar(
    backgroundColor: _C.white,
    elevation: 0,
    scrolledUnderElevation: 1,
    shadowColor: _C.border,
    surfaceTintColor: Colors.transparent,
    leadingWidth: 48, // default is 56 → trims the gap before the title
    titleSpacing: 0, // default is 16 → title sits right next to the back button
    leading: IconButton(
      icon: const Icon(Icons.arrow_back_rounded, color: _C.ink),
      onPressed: () => Navigator.pop(context),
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
        const Flexible(
          child: Text(
            'Razorpay Package Payment Link',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _C.ink,
              letterSpacing: -0.3,
            ),
          ),
        ),
      ],
    ),
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _C.border),
    ),
  );

  // ── Card header: round icon + title / subtitle (like the package card) ──
  Widget _cardHeader({
    required IconData icon,
    required String title,
    required String subtitle,
    Color accent = _C.primary,
  }) {
    return Row(
      children: [
        _IconAvatar(icon: icon, accent: accent),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15.5,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.25,
                  color: _C.inkLight,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Inline dropdown with autocomplete search (user + package) ───────────
  Widget _userField() => _autoField<_UserOpt>(
    ctrl: _userCtrl,
    focus: _userFocus,
    items: _users,
    labelOf: (u) => u.label,
    searchOf: (u) => u.searchText,
    selectedLabel: _user?.label,
    hint: '-- Search & select user --',
    icon: Icons.person_outline_rounded,
    rowIcon: Icons.person_rounded,
    onPicked: (u) {
      setState(() => _user = u);
      _fetchWallet(u.userId);
    },
    onCleared:
        () => setState(() {
          _user = null;
          _resetWallet();
        }),
  );

  Widget _packageField() => _autoField<_PkgOpt>(
    ctrl: _pkgCtrl,
    focus: _pkgFocus,
    items: _packages,
    labelOf: (p) => p.label,
    searchOf: (p) => p.searchText,
    selectedLabel: _pkg?.label,
    hint: 'Select package',
    icon: Icons.inventory_2_outlined,
    rowIcon: Icons.inventory_2_rounded,
    onPicked:
        (p) => setState(() {
          _pkg = p;
          _recalcToDate();
        }),
    onCleared: () => setState(() => _pkg = null),
  );

  Widget _autoField<T extends Object>({
    required TextEditingController ctrl,
    required FocusNode focus,
    required List<T> items,
    required String Function(T) labelOf,
    String Function(T)? searchOf,
    required String? selectedLabel,
    required String hint,
    required IconData icon,
    required IconData rowIcon,
    required void Function(T) onPicked,
    required VoidCallback onCleared,
  }) {
    return LayoutBuilder(
      builder: (context, box) {
        return RawAutocomplete<T>(
          textEditingController: ctrl,
          focusNode: focus,
          displayStringForOption: labelOf,
          optionsBuilder: (v) {
            final q = v.text.trim().toLowerCase();
            final list =
                q.isEmpty
                    ? items
                    : items.where(
                      (e) => (searchOf ?? labelOf)(e).toLowerCase().contains(q),
                    );
            return list.take(50);
          },
          onSelected: onPicked,
          fieldViewBuilder: (context, c, f, onSubmit) {
            return Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: _C.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _C.border),
              ),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: _C.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: c,
                      focusNode: f,
                      decoration: InputDecoration(
                        hintText: hint,
                        hintStyle: const TextStyle(
                          fontSize: 13,
                          color: _C.inkLighter,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 13,
                        ),
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _C.ink,
                      ),
                      // typing after a pick invalidates the pick
                      onChanged: (v) {
                        if (selectedLabel != null && v != selectedLabel) {
                          onCleared();
                        }
                      },
                      onSubmitted: (_) => onSubmit(),
                    ),
                  ),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: c,
                    builder:
                        (_, val, __) =>
                            val.text.isNotEmpty
                                ? GestureDetector(
                                  onTap: () {
                                    c.clear();
                                    onCleared();
                                    f.requestFocus();
                                  },
                                  child: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: _C.inkLight,
                                  ),
                                )
                                : GestureDetector(
                                  onTap: () => f.requestFocus(),
                                  child: const Icon(
                                    Icons.expand_more_rounded,
                                    size: 18,
                                    color: _C.inkLight,
                                  ),
                                ),
                  ),
                ],
              ),
            );
          },
          optionsViewBuilder: (context, onSelected, options) {
            final opts = options.toList();
            return Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Material(
                  color: _C.white,
                  elevation: 6,
                  shadowColor: _C.navy.withOpacity(0.25),
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: Container(
                    width: box.maxWidth,
                    constraints: const BoxConstraints(maxHeight: 240),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _C.border),
                    ),
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      shrinkWrap: true,
                      itemCount: opts.length,
                      separatorBuilder:
                          (_, __) => const Divider(
                            height: 1,
                            color: _C.border,
                            indent: 12,
                            endIndent: 12,
                          ),
                      itemBuilder: (ctx, i) {
                        final hi = AutocompleteHighlightedOption.of(ctx) == i;
                        return InkWell(
                          onTap: () => onSelected(opts[i]),
                          child: Container(
                            color: hi ? _C.primarySoft : Colors.transparent,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: const BoxDecoration(
                                    color: _C.primarySoft,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    rowIcon,
                                    size: 15,
                                    color: _C.primary,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    labelOf(opts[i]),
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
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
              ),
            );
          },
        );
      },
    );
  }

  // ── Tab 1: Details (user, package + slot, dates, validity, live packages) ─
  Widget _detailsTab() {
    return SingleChildScrollView(
      controller: _scrollDetails,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(Icons.person_rounded, 'Select User', required: true),
          _userField(),
          const SizedBox(height: 16),

          // Package + Slot share one row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label(
                      Icons.inventory_2_rounded,
                      'Package',
                      required: true,
                      height: 22,
                    ),
                    _packageField(),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label(
                      Icons.schedule_rounded,
                      'Slot',
                      required: true,
                      height: 22,
                    ),
                    _slotPicker(),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label(
                      Icons.calendar_month_rounded,
                      'From Date',
                      required: true,
                      height: 22,
                    ),
                    _PickerField(
                      leading: Icons.calendar_month_outlined,
                      text: _readable(_from),
                      placeholder: 'Select',
                      onTap: _pickFromDate,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label(
                      Icons.event_rounded,
                      'To Date',
                      badge: 'Auto-calculated',
                      height: 22,
                    ),
                    _PickerField(
                      leading: Icons.event_outlined,
                      text: _readable(_to),
                      placeholder: 'Select a package',
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _label(Icons.timer_outlined, 'Link Validity', required: true),
          _validitySlider(),
          const SizedBox(height: 16),
          _livePackagesSection(),
        ],
      ),
    );
  }

  // ── Live packages of the picked user (shown under Link Validity) ────────
  Widget _livePackagesSection() {
    if (_user == null) return const SizedBox.shrink();
    if (_walletLoading) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 16),
        child: Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 10),
            Text(
              'Checking live packages…',
              style: TextStyle(fontSize: 12, color: _C.inkLight),
            ),
          ],
        ),
      );
    }
    if (_livePackages.isEmpty) return const SizedBox.shrink();

    final running = _livePackages.where((p) => p.status == 'Start').length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.inventory_2_rounded,
                size: 16,
                color: _C.primaryDeep,
              ),
              const SizedBox(width: 6),
              const Text(
                'Live Packages',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: _C.ink,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: _C.primarySoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${_livePackages.length}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: _C.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (running > 0)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFCA5A5)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: Color(0xFFB91C1C),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'This customer has $running live package(s) running.',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFB91C1C),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ..._livePackages.map(
            (p) => _LivePackageCard(
              item: p,
              isSamePackage: _pkg != null && p.packageId == _pkg!.packageId,
            ),
          ),
        ],
      ),
    );
  }

  // ── "Next" button at the bottom of tab 1 → goes to Payment tab ──────────
  Widget _nextButton() {
    return Padding(
      padding: EdgeInsets.zero,
      child: GestureDetector(
        onTap: () {
          if (_user == null) {
            _toast('Please select a user', error: true);
          } else if (_pkg == null) {
            _toast('Please select a package', error: true);
          } else if (_slot == null) {
            _toast('Please select a slot', error: true);
          } else {
            _tabs.animateTo(1);
          }
        },
        child: Container(
          height: 48,
          decoration: BoxDecoration(
            color: _C.primary,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: _C.primary.withOpacity(0.25),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Next: Payment Link',
                style: TextStyle(
                  color: _C.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              SizedBox(width: 8),
              Icon(Icons.arrow_forward_rounded, color: _C.white, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  // ── Tab 2: Payment (user card + wallet, options, bill, generate) ────────
  Widget _paymentTab() {
    return SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_user == null || _pkg == null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _C.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: _C.primary,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Select a user and a package in the Package Details tab first.',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _C.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          _detailsCard(),
          _proceedCard(),
          _billSummary(),
          if (_link != null) ...[const SizedBox(height: 16), _linkCard()],
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  // ── Details card: indigo hero (user) + white package section ───────────
  Widget _detailsCard() {
    final u = _user;
    final p = _pkg;
    if (u == null && p == null) return const SizedBox.shrink();
    final w = _wallet;

    final phone =
        (w?.mobile.isNotEmpty ?? false) ? w!.mobile : (w?.altMobile ?? '');
    final place =
        w == null
            ? ''
            : [
              w.address,
              w.area,
              w.city,
              w.pincode,
            ].where((e) => e.isNotEmpty).join(', ');

    const heroGradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF4048D8), Color(0xFF1E2A8A)],
    );

    Widget hero() {
      final name = u!.name.isEmpty ? u.shortId : u.name;
      final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        decoration: const BoxDecoration(gradient: heroGradient),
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
                        'ID ${u.shortId}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withOpacity(0.8),
                        ),
                      ),
                    ],
                  ),
                ),
                if (phone.isNotEmpty) ...[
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
                          phone,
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
            else if (_walletError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _walletError!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFFFFC9C9),
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _fetchWallet(u.userId),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Retry'),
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
    }

    Widget packageSection() {
      const indigo = Color(0xFF2F3BC4);
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    p!.packageName,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: _C.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _money(p.price, size: 21, color: indigo),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${_readable(_from)} to ${_readable(_to)}',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _C.inkLight,
              ),
            ),
            if (p.duration > 0) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: const LinearProgressIndicator(
                        value: 0,
                        minHeight: 7,
                        backgroundColor: Color(0xFFE3E7FF),
                        valueColor: AlwaysStoppedAnimation(indigo),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '0 / ${p.duration}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _C.inkLight,
                    ),
                  ),
                ],
              ),
            ],
            if (p.products.isNotEmpty) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final pr in p.products)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF0FF),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: indigo,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              pr.qtyText.isEmpty
                                  ? pr.name
                                  : '${pr.name} · Qty ${pr.qtyText}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: indigo,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      decoration: _cardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [if (u != null) hero(), if (p != null) packageSection()],
      ),
    );
  }

  // ── Bill Summary: wallet + package value + dues + to pay (blue theme) ──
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
    Object value, {
    Color? color,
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
          child: Align(
            alignment: Alignment.centerLeft,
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
        ),
        value is Widget
            ? value
            : value is double
            ? _money(value, size: 14, color: color ?? _C.ink)
            : Text(
              value.toString(),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: color ?? _C.ink,
              ),
            ),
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

  // plain text option (radio + text, no box) used in "How to proceed"
  Widget _optTile({
    required _PayMode mode,
    required String title,
    required String subtitle,
    bool enabled = true,
    String? disabledNote,
    Widget? child,
    VoidCallback? onSelected, // runs when the tile becomes selected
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
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: _C.inkLight,
                      ),
                    ),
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

  // ── "How to proceed" card (prepaid / postpaid options) ──────────────────
  Widget _proceedCard() {
    final w = _wallet;
    if (_user == null || w == null || w.closingBalance == 0) {
      return const SizedBox.shrink();
    }
    String money(double v) => _inr(v);
    final dues = _dues;
    final walletBal = _walletBal;

    // ── payment options: always the same 4 (prepaid & postpaid) ──
    final minPay = _minPay;
    final opts = <Widget>[
      _optTile(
        mode: _PayMode.dueFull,
        title: 'Total Payment',
        subtitle: _cfg.subTotal,
        enabled: !_isPrepaid,
        disabledNote: 'Not available for prepaid users',
      ),
      _optTile(
        mode: _PayMode.duePart,
        title: 'Minimum Payment',
        subtitle: _cfg.subMinimum,
        enabled: !_isPrepaid && dues > _cfg.minDueLimit,
        disabledNote:
            _isPrepaid
                ? 'Not available for prepaid users'
                : 'Not available for this due',
        onSelected: () => _partCtrl.text = _amtStr(minPay),
        child: TextField(
          controller: _partCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            // digits with one dot and at most 2 decimals
            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$')),
            // can never go above the full due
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
                (_partCtrl.text.trim().isNotEmpty && _partAmt < minPay - 0.005)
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
      _optTile(
        mode: _PayMode.dueSkip,
        title: 'Package Only',
        subtitle: _cfg.subPackageOnly,
        enabled: dues <= _cfg.minDueLimit, // prepaid has no due → always on
        disabledNote: 'Not available for this due',
      ),
      _optTile(
        mode: _PayMode.wallet,
        title: 'Pay from Wallet',
        subtitle: _cfg.subWallet,
        enabled: _isPrepaid && walletBal > 0, // prepaid with balance only
        disabledNote:
            _isPrepaid
                ? 'No wallet balance available'
                : 'Available for prepaid users only',
      ),
    ];

    final prepaid = _isPrepaid;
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
                prepaid ? walletBal : dues,
                size: 24,
                color: prepaid ? _C.saveGreen : _C.danger,
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: _C.border),
          const SizedBox(height: 14),
          ...opts,
        ],
      ),
    );
  }

  // ── "GST & Other Charges" breakdown popup (speech bubble + pointer) ─────
  // Rules come from the config: number / percentage, and a Free badge when waived.
  void _showChargesInfo() {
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
              fee('Delivery charge', _cfg.delivery),
              fee('Platform fee', _cfg.platform),
              fee('Handling fee', _cfg.handling),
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
                  _feeValue(_chargesTotal, bold: true, plain: true),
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

  // ── Bill Summary: wallet / charges only ─────────────────────────────────
  Widget _billSummary() {
    final p = _pkg;

    final price = p?.price ?? 0;
    final mode = _mode;
    final payingDue = _existingDue;
    final toPay = p == null ? null : _payableNow;
    final walletUsed = _walletUsed;
    // wallet is not enough → customer settles the rest by link
    final walletShort =
        mode == _PayMode.wallet && p != null && walletUsed < price;

    // postpaid + Minimum Payment only: due left in the wallet after this payment
    final showRemaining =
        mode == _PayMode.duePart && !_isPrepaid && payingDue > 0;
    final remainingDue = (_dues - payingDue) < 0 ? 0.0 : (_dues - payingDue);

    final rows = <Widget>[
      _billRow(
        Icons.inventory_2_outlined,
        'Package order value',
        p == null ? '--' : price,
      ),
      if (mode == _PayMode.wallet && p != null)
        _billRow(
          Icons.account_balance_wallet_outlined,
          'Hyviun wallet',
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '- ',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: _C.saveGreen,
                ),
              ),
              _money(walletUsed, size: 14, color: _C.saveGreen),
            ],
          ),
        ),
      if (payingDue > 0) _billRow(Icons.payments_outlined, 'Due', payingDue),
      _billRow(
        Icons.percent_rounded,
        'GST & Other Charges',
        p == null ? '--' : _feeValue(_chargesTotal, bold: true),
        onTap: _showChargesInfo,
        labelKey: _gstKey,
      ),
    ];

    return Container(
      width: double.infinity,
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
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            rows[i],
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'To Pay',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _C.ink,
                      ),
                    ),
                    Text(
                      mode == _PayMode.wallet
                          ? (walletShort
                              ? 'Remaining after Hyviun wallet'
                              : (toPay != null && toPay <= 0
                                  ? 'Paid from Hyviun wallet'
                                  : 'Inclusive of all taxes & charges'))
                          : 'Inclusive of all taxes & charges',
                      style: const TextStyle(fontSize: 11, color: _C.inkLight),
                    ),
                  ],
                ),
              ),
              toPay == null
                  ? const Text(
                    '--',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: _C.ink,
                    ),
                  )
                  : _money(toPay, size: 17),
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
                    remainingDue,
                    size: 15,
                    color: remainingDue > 0 ? _C.danger : _C.saveGreen,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Small uppercase label (like "WHAT'S INCLUDED") ──────────────────────
  Widget _label(
    IconData icon,
    String text, {
    bool required = false,
    String? badge,
    double? height,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            Icon(icon, size: 13, color: _C.inkLight),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text.toUpperCase(),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: _C.inkLight,
                ),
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
            if (badge != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: _C.primarySoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: _C.primary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Link validity slider (6 – 48 hours) ────────────────────────────────
  Widget _validitySlider() {
    final days = _validity ~/ 24;
    final hrs = _validity % 24;
    final human =
        days == 0
            ? '$_validity hrs'
            : (hrs == 0
                ? '$days day${days > 1 ? 's' : ''}'
                : '$days day $hrs hrs');
    return Container(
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
                  style: const TextStyle(fontSize: 12, color: _C.inkLight),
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
    );
  }

  // ── Slot dropdown (from get_slots) — same field as user / package ──────
  Widget _slotPicker() => _autoField<_SlotOpt>(
    ctrl: _slotCtrl,
    focus: _slotFocus,
    items: _slots,
    labelOf: (x) => x.label,
    selectedLabel: _slot?.label,
    hint: 'Select slot',
    icon: Icons.schedule_rounded,
    rowIcon: Icons.access_time_rounded,
    onPicked: (x) => setState(() => _slot = x),
    onCleared: () => setState(() => _slot = null),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SMALL WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

/// 3599 -> "₹3,599"   |   130100 -> "₹1,30,100"   (Indian grouping)
/// grouped Indian number without the rupee symbol ("1,905.00")
String _inrNum(double v, {bool fixed2 = false}) {
  final isWhole = v == v.roundToDouble();
  final fixed =
      (isWhole && !fixed2) ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
  final parts = fixed.split('.');
  final s = parts[0];
  String grouped;
  if (s.length <= 3) {
    grouped = s;
  } else {
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final buf = <String>[];
    while (rest.length > 2) {
      buf.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) buf.insert(0, rest);
    grouped = '${buf.join(',')},$last3';
  }
  return '$grouped${parts.length > 1 ? '.${parts[1]}' : ''}';
}

String _inr(double v) => '₹${_inrNum(v)}';

/// fee amount with two decimals → "₹40.00"
String _feeStr(double v) => '₹${_inrNum(v, fixed2: true)}';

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

/// Amount with a small ₹ symbol, a little gap, then the (bigger) value.
Widget _money(
  double v, {
  required double size,
  FontWeight weight = FontWeight.w800,
  Color color = _C.ink,
  bool fixed2 = true,
}) {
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
          text: _inrNum(v, fixed2: fixed2),
          style: TextStyle(fontSize: size, fontWeight: weight, color: color),
        ),
      ],
    ),
  );
}

/// Round icon avatar with soft shadow — same look as the package icon.
class _IconAvatar extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final double size;
  const _IconAvatar({
    required this.icon,
    this.accent = _C.primary,
    this.size = 50,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(color: Colors.white, width: 4),
        boxShadow: [
          BoxShadow(
            color: accent.withOpacity(0.18),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Center(
        child: Icon(icon, size: size * 0.46, color: accent.withOpacity(0.85)),
      ),
    );
  }
}

class _PickerField extends StatelessWidget {
  final String? text;
  final String placeholder;
  final VoidCallback? onTap;
  final IconData leading;
  final IconData? trailing;
  const _PickerField({
    required this.text,
    required this.placeholder,
    this.onTap,
    required this.leading,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final has = text != null && text!.isNotEmpty;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: _C.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _C.border),
        ),
        child: Row(
          children: [
            Icon(leading, size: 18, color: _C.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                has ? text! : placeholder,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: has ? FontWeight.w600 : FontWeight.w400,
                  color: has ? _C.ink : _C.inkLighter,
                ),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 6),
              Icon(trailing, size: 18, color: _C.inkLight),
            ],
          ],
        ),
      ),
    );
  }
}

/// Read-only card for one live package (same look as the package order screen).
class _LivePackageCard extends StatelessWidget {
  final _LivePackageItem item;
  final bool isSamePackage;
  const _LivePackageCard({required this.item, this.isSamePackage = false});

  String get _emoji {
    final n = item.packageName.toLowerCase();
    if (n.contains('buffalo')) return '🐃';
    if (n.contains('milk')) return '🐄';
    return '📦';
  }

  Color get _statusColor {
    if (item.status == 'Start') return _C.success;
    if (item.status == 'Stop') return _C.danger;
    if (item.status == 'Pause') return _C.warning;
    return _C.inkLight;
  }

  // urgency of the "ends in" pill
  Color get _endsColor {
    if (item.daysUntilEnd <= 7) return _C.danger;
    if (item.daysUntilEnd <= 15) return _C.warning;
    return _C.primary;
  }

  Widget _dateCol(String label, String value, {bool end = false}) => Expanded(
    child: Column(
      crossAxisAlignment:
          end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: _C.inkLight)),
        const SizedBox(height: 1),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _C.ink,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSamePackage ? _C.danger.withOpacity(0.6) : _C.border,
        ),
        boxShadow: [
          BoxShadow(
            color: _C.ink.withOpacity(0.04),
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
            // icon + name / duration + status
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _C.primarySoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: Text(_emoji, style: const TextStyle(fontSize: 20)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.packageName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _C.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item.duration} Days  •  ${item.referenceId}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: _C.inkLight,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _statusColor.withOpacity(0.09),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _statusColor.withOpacity(0.25)),
                  ),
                  child: Text(
                    item.status,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(color: _C.border, height: 1),
            const SizedBox(height: 12),

            // start | end | slot
            Row(
              children: [
                _dateCol('Start', _LivePackageItem.prettyDate(item.startDate)),
                _dateCol('End', _LivePackageItem.prettyDate(item.endDate)),
                _dateCol(
                  'Slot',
                  item.slotName.isNotEmpty ? item.slotName : '-',
                  end: true,
                ),
              ],
            ),
            const SizedBox(height: 12),

            // ends-in pill (+ same-package hint)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (item.endsInLabel.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: _endsColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.hourglass_bottom_rounded,
                          size: 13,
                          color: _endsColor,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          item.endsInLabel,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: _endsColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (isSamePackage)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: _C.danger.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.copy_rounded, size: 13, color: _C.danger),
                        SizedBox(width: 5),
                        Text(
                          'Same package',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: _C.danger,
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
    );
  }
}

/// small triangle used as the pointer of the charges popup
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
