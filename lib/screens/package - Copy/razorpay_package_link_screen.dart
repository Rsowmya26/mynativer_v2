// lib/screens/package/razorpay_package_link_screen.dart
//
// Razorpay Package Payment Link — mirrors razorpay_package_ui.php
// ─────────────────────────────────────────────────────────────────────────────
// Flow:
//   1. On open → load users (user_dropdown_list) + packages (get_package_razorpay)
//   2. Pick user, pick package  → amount is auto-filled (read-only)
//                               → to_date = from_date + package_duration days
//   3. Pick from / to date and AM / PM session
//   4. Generate → razorpay_package_link → result card (copy link)
//   5. "Payment History" opens razorpay_payment_history_screen.dart
//
// acon (employee_id / session_id) is NOT built here: ApiService.callApi(
// requireAuth: true) adds it, exactly like in package_activation_screen.dart.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import 'razorpay_payment_history_screen.dart';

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
class _PkgOpt {
  final String packageId;
  final String packageName;
  final String priceRaw; // sent back to the server exactly as received
  final double price;
  final int duration;
  const _PkgOpt({
    required this.packageId,
    required this.packageName,
    required this.priceRaw,
    required this.price,
    required this.duration,
  });

  factory _PkgOpt.fromJson(Map<String, dynamic> j) {
    final raw = j['package_price']?.toString() ?? '';
    return _PkgOpt(
      packageId: j['package_id']?.toString() ?? '',
      packageName: j['package_name']?.toString() ?? '',
      priceRaw: raw,
      price: double.tryParse(raw) ?? 0,
      duration: int.tryParse(j['package_duration']?.toString() ?? '') ?? 0,
    );
  }

  String get label => '$packageId - $packageName (₹$priceRaw)';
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

String _str(dynamic v) {
  if (v == null) return 'N/A';
  if (v is List) return v.isEmpty ? 'N/A' : v.join(', ');
  final s = v.toString().trim();
  return s.isEmpty ? 'N/A' : s;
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

class _RazorpayPackageLinkScreenState extends State<RazorpayPackageLinkScreen> {
  final ApiService _api = ApiService();
  final ScrollController _scroll = ScrollController();
  final GlobalKey _resultKey = GlobalKey();

  List<_UserOpt> _users = [];
  List<_PkgOpt> _packages = [];

  bool _initLoading = true;
  bool _submitting = false;

  _UserOpt? _user;
  final TextEditingController _userCtrl = TextEditingController();
  final FocusNode _userFocus = FocusNode();
  _PkgOpt? _pkg;
  final TextEditingController _pkgCtrl = TextEditingController();
  final FocusNode _pkgFocus = FocusNode();
  late DateTime _from;
  late DateTime _to;
  String _session = 'AM'; // AM | PM

  Map<String, dynamic>? _result;

  @override
  void initState() {
    super.initState();
    _from = _today();
    _to = _addDays(_from, 30); // same default as the web form (+30 days)
    _init();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _userCtrl.dispose();
    _userFocus.dispose();
    _pkgCtrl.dispose();
    _pkgFocus.dispose();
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
    final errors = await Future.wait([_fetchUsers(), _fetchPackages()]);
    if (!mounted) return;
    setState(() => _initLoading = false);
    final msg = errors.whereType<String>().join('\n');
    if (msg.isNotEmpty) _toast(msg, error: true);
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

  // ── to_date = from_date + package_duration (only when duration > 0) ────
  void _recalcToDate() {
    final d = _pkg?.duration ?? 0;
    if (d > 0) _to = _addDays(_from, d);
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

  Future<void> _pickToDate() async {
    final initial = _to.isBefore(_from) ? _from : _to;
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: _from,
      lastDate: _addDays(_from, 365 * 3),
    );
    if (d != null) setState(() => _to = d);
  }

  // ── Validation — same order / messages as the web form ──────────────────
  String? _validate() {
    if (_user == null) return 'Please select a user';
    if (_pkg == null) return 'Please select a package';
    if (_pkg!.price <= 0) return 'Please enter a valid package amount';
    if (_to.isBefore(_from)) {
      return 'To date must be greater than or equal to from date';
    }
    if (_session != 'AM' && _session != 'PM') {
      return 'Please select a session (AM/PM)';
    }
    return null;
  }

  // ── API: razorpay_package_link ──────────────────────────────────────────
  Future<void> _generate() async {
    if (_submitting) return; // double-tap guard
    final err = _validate();
    if (err != null) {
      _toast(err, error: true);
      return;
    }

    setState(() => _submitting = true);
    try {
      final content = await _call('razorpay_package_link', {
        'user_id': _user!.userId,
        'package_id': _pkg!.packageId,
        'package_amount': _pkg!.priceRaw,
        'from_date': _ymd(_from),
        'to_date': _ymd(_to),
        'session': _session,
      });

      if (!mounted) return;
      setState(() => _result = content);

      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _resultKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOut,
          );
        }
      });
      _toast('Payment link generated successfully!');
    } catch (e) {
      _toast(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _clearForm({bool announce = false}) {
    _userCtrl.clear();
    _pkgCtrl.clear();
    setState(() {
      _user = null;
      _pkg = null;
      _from = _today();
      _to = _addDays(_from, 30);
      _session = 'AM';
      _result = null;
    });
    if (announce) _toast('Form has been reset');
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    _toast('Payment link copied to clipboard');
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
          children: [
            SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Column(
                children: [
                  _formCard(),
                  if (_result != null) _resultCard(_result!),
                ],
              ),
            ),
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

  // ── AppBar (same as Package Management) ─────────────────────────────────
  AppBar _buildAppBar() => AppBar(
    backgroundColor: _C.white,
    elevation: 0,
    scrolledUnderElevation: 1,
    shadowColor: _C.border,
    surfaceTintColor: Colors.transparent,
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
            'Razorpay Payment Link',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _C.ink,
              letterSpacing: -0.3,
            ),
          ),
        ),
      ],
    ),
    actions: [
      IconButton(
        tooltip: 'Payment History',
        icon: const Icon(Icons.history_rounded, color: _C.primary),
        onPressed:
            () => Navigator.of(context).push(
              MaterialPageRoute(
                builder:
                    (_) =>
                        RazorpayPaymentHistoryScreen(employee: widget.employee),
              ),
            ),
      ),
      const SizedBox(width: 4),
    ],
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
    onPicked: (u) => setState(() => _user = u),
    onCleared: () => setState(() => _user = null),
  );

  Widget _packageField() => _autoField<_PkgOpt>(
    ctrl: _pkgCtrl,
    focus: _pkgFocus,
    items: _packages,
    labelOf: (p) => p.label,
    selectedLabel: _pkg?.label,
    hint: '-- Search & select package --',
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

  // ── Form card ───────────────────────────────────────────────────────────
  Widget _formCard() {
    return Container(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(Icons.person_rounded, 'Select User', required: true),
          _userField(),
          _hint('Type an ID or name to search, then pick a user'),
          const SizedBox(height: 16),

          _label(Icons.inventory_2_rounded, 'Select Package', required: true),
          _packageField(),
          _hint('Type an ID or name to search, then pick a package'),
          const SizedBox(height: 16),

          _label(
            Icons.currency_rupee_rounded,
            'Package Amount',
            badge: 'Auto-filled',
          ),
          _amountBox(),
          _hint('Amount is set from the selected package'),
          const SizedBox(height: 16),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label(Icons.schedule_rounded, 'Payment Validity'),
                    const _ReadOnlyField(
                      icon: Icons.timer_outlined,
                      text: '6 hours',
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 112,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label(Icons.wb_sunny_rounded, 'Session', required: true),
                    _sessionToggle(),
                  ],
                ),
              ),
            ],
          ),
          _hint('Payment link expires in 6 hours · pick AM or PM session'),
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
                    _label(Icons.event_rounded, 'To Date', required: true),
                    _PickerField(
                      leading: Icons.event_outlined,
                      text: _readable(_to),
                      placeholder: 'Select',
                      onTap: _pickToDate,
                    ),
                  ],
                ),
              ),
            ],
          ),
          _hint(
            _pkg != null && _pkg!.duration > 0
                ? 'To date follows the package duration (${_pkg!.duration} days)'
                : 'Start and end date of the package',
          ),
          const SizedBox(height: 16),

          const SizedBox(height: 4),

          Row(
            children: [
              GestureDetector(
                onTap: _submitting ? null : () => _clearForm(announce: true),
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(
                    color: _C.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _C.border),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.refresh_rounded, size: 17, color: _C.inkLight),
                      SizedBox(width: 6),
                      Text(
                        'Reset',
                        style: TextStyle(
                          color: _C.inkLight,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: _submitting ? null : _generate,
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
                        Icon(Icons.link_rounded, color: _C.white, size: 18),
                        SizedBox(width: 8),
                        Text(
                          'Generate Payment Link',
                          style: TextStyle(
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
          ),
        ],
      ),
    );
  }

  // ── "PACKAGE PRICE  ₹3,599        [30 days]" (same as the package card) ──
  Widget _amountBox() {
    final p = _pkg;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        gradient: _C.priceGradient,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _C.primary.withOpacity(0.10)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'PACKAGE PRICE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: _C.primary,
                  ),
                ),
                const SizedBox(height: 1),
                if (p == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      'Select a package to see the amount',
                      style: TextStyle(fontSize: 13, color: _C.inkLight),
                    ),
                  )
                else
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _inr(p.price),
                      style: const TextStyle(
                        fontSize: 24,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                        color: Colors.black,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (p != null && p.duration > 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _C.saveGreen,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.calendar_month_outlined,
                    size: 14,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${p.duration} days',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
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
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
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
    );
  }

  Widget _hint(String t) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(t, style: const TextStyle(fontSize: 11, color: _C.inkLighter)),
  );

  // ── AM / PM — small compact chips, sit in the Payment Validity row ──────
  Widget _sessionToggle() {
    Widget chip(String v) {
      final active = _session == v;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _session = v),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? _C.primary : _C.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: active ? _C.primary : _C.border),
            ),
            child: Text(
              v,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: active ? _C.white : _C.inkLight,
              ),
            ),
          ),
        ),
      );
    }

    return Row(children: [chip('AM'), const SizedBox(width: 6), chip('PM')]);
  }

  // ── Result card ─────────────────────────────────────────────────────────
  Widget _resultCard(Map<String, dynamic> c) {
    final url = c['payment_url']?.toString() ?? '';
    final amt = double.tryParse(c['amount']?.toString() ?? '');

    final rows = <MapEntry<String, String>>[
      MapEntry('Package ID', _str(c['package_id'])),
      MapEntry('Amount', amt == null ? 'N/A' : '₹${amt.toStringAsFixed(2)}'),
      MapEntry('Currency', _str(c['currency'])),
      MapEntry('From Date', _str(c['package_start_date'] ?? _ymd(_from))),
      MapEntry('To Date', _str(c['package_end_date'] ?? _ymd(_to))),
      MapEntry('Session', _str(c['session'] ?? _session)),
      MapEntry('Expires In', _str(c['expires_in'])),
      MapEntry('Reference ID', _str(c['payment_ref_id'])),
      MapEntry('Record ID', _str(c['record_id'])),
      MapEntry('Total Items', _str(c['total_items'])),
      MapEntry('Delivery Days', _str(c['delivery_days'])),
    ];

    return Container(
      key: _resultKey,
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(
            icon: Icons.check_circle_rounded,
            accent: _C.saveGreen,
            title: 'Payment Link Generated',
            subtitle: 'Copy the link below and share it with the customer',
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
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
                  child: SelectableText(
                    url.isEmpty ? 'N/A' : url,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _C.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: url.isEmpty ? null : () => _copy(url),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _C.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.copy_rounded, size: 14, color: _C.white),
                        SizedBox(width: 5),
                        Text(
                          'Copy',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _C.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Payment Information',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: _C.primary,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _C.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _C.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final r in rows)
                  _infoRow(r.key, r.value, highlight: r.key == 'Amount'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value, {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _C.inkLight,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
                color: highlight ? _C.saveGreen : _C.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SMALL WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

/// 3599 -> "₹3,599"   |   130100 -> "₹1,30,100"   (Indian grouping)
String _inr(double v) {
  final isWhole = v == v.roundToDouble();
  final fixed = isWhole ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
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
  return '₹$grouped${parts.length > 1 ? '.${parts[1]}' : ''}';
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
  final VoidCallback onTap;
  final IconData leading;
  final IconData? trailing;
  const _PickerField({
    required this.text,
    required this.placeholder,
    required this.onTap,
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

class _ReadOnlyField extends StatelessWidget {
  final String text;
  final IconData icon;
  const _ReadOnlyField({required this.text, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _C.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: _C.navy),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: _C.navy,
            ),
          ),
        ],
      ),
    );
  }
}
