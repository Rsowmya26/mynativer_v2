// lib/screens/Cashback/cashback_screen.dart
//
// Cashback list + approve/disburse flow.

import 'dart:convert';

import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../../services/api_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CONFIG
// ─────────────────────────────────────────────────────────────────────────────
const String _kUploadUrl =
    'https://inferon.in/poc/spotcat/api/cashback/cashback_image_upload.php';

const String _kImageBase = 'https://inferon.in/poc/crums/';

const int _kPerPage = 20;

// ─────────────────────────────────────────────────────────────────────────────
// THEME
// ─────────────────────────────────────────────────────────────────────────────
class _C {
  static const white = Color(0xFFFFFFFF);
  static const ink = Color(0xFF111318);
  static const inkLight = Color(0xFF6B7280);
  static const surface = Color(0xFFF2F4FA);
  static const border = Color(0xFFE4E8F0);

  static const primary = Color(0xFF3B6FFF);
  static const accentDeep = Color(0xFF6C4EFF);
  static const accentSoft = Color(0xFFEAEEFF);
  static const success = Color(0xFF10B981);
  static const warning = Color(0xFFF59E0B);
  static const info = Color(0xFF3B82F6);
  static const danger = Color(0xFFEF4444);

  static const gradient = [primary, accentDeep];
}

// ─────────────────────────────────────────────────────────────────────────────
// HELPERS
// ─────────────────────────────────────────────────────────────────────────────
String _s(dynamic v, [String fallback = '']) =>
    (v == null || v.toString().isEmpty) ? fallback : v.toString();

double _d(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;

String _money(dynamic v) => '₹${_d(v).toStringAsFixed(2)}';

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _fmtDisplay(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

String _fmtDate(dynamic v) {
  if (v == null || v.toString().isEmpty) return '-';
  final d = DateTime.tryParse(v.toString());
  return d == null ? v.toString() : _dmy(d);
}

String _fmtDT(dynamic v) {
  final raw = _s(v).trim();
  if (raw.isEmpty) return '';
  final d = DateTime.tryParse(raw);
  if (d == null) return raw;
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final ap = d.hour >= 12 ? 'PM' : 'AM';
  return '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]}, '
      '${h12.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} $ap';
}

String _displayUserId(String raw) => raw.length > 5 ? raw.substring(5) : raw;

bool _isErr(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';

Color _statusColor(String status) {
  if (status == 'Approved') return _C.info;
  if (status == 'Disbursed') return _C.success;
  if (status == 'Rejected') return _C.danger;
  return _C.warning;
}

/// UPI / online / bank modes require a receipt image + transaction id.
bool _requiresProof(String mode) {
  final m = mode.toLowerCase();
  return m.contains('upi') ||
      m.contains('online') ||
      m.contains('bank') ||
      m.contains('neft') ||
      m.contains('imps') ||
      m.contains('netbanking');
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class CashbackScreen extends StatefulWidget {
  final Map<String, dynamic> employee;

  const CashbackScreen({super.key, required this.employee});

  @override
  State<CashbackScreen> createState() => _CashbackScreenState();
}

class _CashbackScreenState extends State<CashbackScreen> {
  final ApiService _apiService = ApiService();

  String get _employeeId =>
      _s(widget.employee['employee_id'] ?? widget.employee['id']);
  String get _staffName =>
      _s(widget.employee['employee_name'] ?? widget.employee['name']);

  // Filters
  late DateTime _from;
  late DateTime _to;
  String _status = ''; // '' | Pending | Disbursed | Rejected

  // Data
  List<Map<String, dynamic>> _records = [];
  bool _loading = true;
  bool _loadingMore = false;
  String _error = '';
  int _seq = 0;

  // Pagination
  int _page = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  bool get _hasNext => _page < _totalPages;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _to = DateTime(now.year, now.month, now.day);
    _from = _to.subtract(const Duration(days: 7));
    _load();
  }

  Future<Map<String, dynamic>> _call(
    String tag,
    Map<String, dynamic> vcon,
  ) async {
    return await _apiService.callApi(
      requestTag: tag,
      vcon: vcon,
      requireAuth: true,
    );
  }

  Future<void> _load({bool reset = true, bool silent = false}) async {
    if (_from.isAfter(_to)) {
      _toast('From date cannot be after to date.', isError: true);
      return;
    }
    final seq = ++_seq;
    if (reset) _page = 1;
    setState(() {
      if (!reset) {
        _loadingMore = true;
      } else if (!silent) {
        _loading = true;
      }
      _error = '';
    });

    try {
      final data = await _call('get_cashback_list', {
        'request_from': _ymd(_from),
        'request_to': _ymd(_to),
        'status': _status.isEmpty ? null : _status,
        'per_page': _kPerPage,
        'page': _page,
      });
      if (!mounted || seq != _seq) return;

      final content = data['content'];
      if (content is Map && !_isErr(content['error'])) {
        final list = (content['data'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        final pg =
            content['pagination'] is Map ? content['pagination'] as Map : {};
        setState(() {
          _records = reset ? list : [..._records, ...list];
          _totalRecords =
              int.tryParse('${pg['total_records']}') ?? _records.length;
          _totalPages = int.tryParse('${pg['total_pages']}') ?? 1;
          _loading = false;
          _loadingMore = false;
        });
      } else {
        final msg = _s(
          content is Map ? content['message'] : null,
          'Failed to load data',
        );
        if (reset) {
          setState(() {
            _records = [];
            _error = msg;
            _loading = false;
            _loadingMore = false;
          });
        } else {
          _page--;
          setState(() => _loadingMore = false);
          _toast(msg, isError: true);
        }
      }
    } catch (e) {
      if (!mounted || seq != _seq) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      if (reset) {
        setState(() {
          _records = [];
          _error = msg.isEmpty ? 'Failed to load cashback data.' : msg;
          _loading = false;
          _loadingMore = false;
        });
      } else {
        _page--;
        setState(() => _loadingMore = false);
        _toast(msg, isError: true);
      }
    }
  }

  void _toast(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          backgroundColor: isError ? _C.danger : _C.success,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        ),
      );
  }

  // ── Row tap ───────────────────────────────────────────────────────────────
  void _onRecordTap(Map<String, dynamic> r) {
    final status = _s(r['status']);
    if (status == 'Disbursed') {
      _openDetails(r);
    } else if (status == 'Pending' || status == 'Approved') {
      _openDisburse(r);
    }
  }

  void _openDetails(Map<String, dynamic> r) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _C.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _DetailsSheet(r: r),
    );
  }

  Future<void> _openDisburse(Map<String, dynamic> r) async {
    final input = await showModalBottomSheet<_DisburseInput>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _C.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _DisburseSheet(
        r: r,
        employeeId: _employeeId,
        employeeName: _staffName,
      ),
    );
    if (input == null || !mounted) return;
    await _runDisbursement(r, input);
  }

  // ── Disbursement flow ─────────────────────────────────────────────────────
  Future<void> _runDisbursement(
    Map<String, dynamic> r,
    _DisburseInput input,
  ) async {
    final steps = ValueNotifier<List<_StepState>>(
      List.filled(5, _StepState.pending),
    );
    final error = ValueNotifier<String?>(null);

    void setStep(int i, _StepState s) {
      final next = List<_StepState>.from(steps.value);
      next[i] = s;
      steps.value = next;
    }

    void failAt(int i, String message) {
      final next = List<_StepState>.from(steps.value);
      next[i] = _StepState.failed;
      for (var j = i + 1; j < next.length; j++) {
        next[j] = _StepState.cancelled;
      }
      steps.value = next;
      error.value = message;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ProgressDialog(steps: steps, error: error),
    );

    final cashbackId = _s(r['cashback_id']);

    // Step 1 — upload receipt image (only if provided)
    setStep(0, _StepState.active);
    String uploadedName = '';
    try {
      if (input.imageBytes != null && input.imageName != null) {
        uploadedName = await _uploadImage(input.imageBytes!, input.imageName!);
      }
      setStep(0, _StepState.done);
    } catch (e) {
      failAt(
        0,
        e is _UploadException
            ? e.message
            : 'Image upload failed. Please check your connection.',
      );
      return;
    }

    // Step 2 & 3 — UI-only steps
    setStep(1, _StepState.active);
    await Future.delayed(const Duration(milliseconds: 800));
    setStep(1, _StepState.done);
    setStep(2, _StepState.active);
    await Future.delayed(const Duration(milliseconds: 800));
    setStep(2, _StepState.done);

    // Step 4 — approve_disburse_cashback
    setStep(3, _StepState.active);
    try {
      final data = await _call('approve_disburse_cashback', {
        'cashback_id': cashbackId,
        'approved_by_id': _employeeId,
        'approved_by_name': _staffName,
        'approved_reason': input.reason,
        'voucher_no': input.voucherNo,
        'transaction_id': input.txnId,
        'image_name': uploadedName,
      });

      final content = data['content'];
      if (content is Map && !_isErr(content['error'])) {
        setStep(3, _StepState.done);
        setStep(4, _StepState.active);
        await Future.delayed(const Duration(milliseconds: 800));
        setStep(4, _StepState.done);
        await Future.delayed(const Duration(milliseconds: 600));
        if (!mounted) return;
        Navigator.of(context).pop();

        final det =
            content['details'] is Map
                ? content['details'] as Map
                : <dynamic, dynamic>{};
        await showDialog(
          context: context,
          builder: (_) => _SuccessDialog(
            billId: _s(content['bill_id']),
            cashbackId: _s(det['cashback_id']),
            voucherNo: _s(det['voucher_no']),
            transactionId: _s(det['transaction_id']),
            amount: _money(det['remaining_price']),
            balanceAfter: _money(det['closing_balance_after']),
          ),
        );
        if (!mounted) return;
        _load();
      } else {
        failAt(
          3,
          _s(content is Map ? content['message'] : null,
              'Disbursement failed.'),
        );
      }
    } catch (_) {
      failAt(3, 'An unexpected error occurred. Please try again.');
    }
  }

  /// Uploads the picked receipt using raw bytes (works on Web + mobile).
  Future<String> _uploadImage(Uint8List bytes, String fileName) async {
    final req = http.MultipartRequest('POST', Uri.parse(_kUploadUrl))
      ..files.add(
        http.MultipartFile.fromBytes('image', bytes, filename: fileName),
      );
    final streamed = await req.send().timeout(const Duration(seconds: 60));
    final body = await streamed.stream.bytesToString();
    final data = jsonDecode(body);

    if (data is Map &&
        !_isErr(data['error']) &&
        _s(data['fileName']).isNotEmpty) {
      return _s(data['fileName']);
    }
    throw _UploadException(
      _s(data is Map ? data['message'] : null,
          'Image upload failed. Please try again.'),
    );
  }

  // ── Date pickers ──────────────────────────────────────────────────────────
  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  Future<void> _pickDate(bool isFrom) async {
    HapticFeedback.lightImpact();
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _from : _to,
      firstDate: isFrom ? DateTime(2020) : _from,
      lastDate: isFrom ? _to : _today,
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(
            primary: _C.primary,
            onPrimary: _C.white,
            surface: _C.white,
            onSurface: _C.ink,
          ),
          dialogBackgroundColor: _C.white,
        ),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _from = picked;
      } else {
        _to = picked;
      }
    });
    _load();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _C.surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildFilterBar(),
            Expanded(
              child: _loading
                  ? _buildShimmer()
                  : _error.isNotEmpty
                      ? _buildError()
                      : _records.isEmpty
                          ? _buildEmpty()
                          : _buildBody(),
            ),
          ],
        ),
      ),
    );
  }

  // ── AppBar ─────────────────────────────────────────────────────────────────
  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _C.white,
        border: Border(bottom: BorderSide(color: _C.border)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _C.ink, size: 24),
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
                colors: _C.gradient,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.currency_rupee_rounded,
              color: _C.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Cashback',
              maxLines: 1,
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
    );
  }

  // ── Filter bar (dates only) ────────────────────────────────────────────────
  Widget _buildFilterBar() {
    return Container(
      color: _C.white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        children: [
          Expanded(child: _datePicker(_from, isFrom: true)),
          const SizedBox(width: 8),
          Expanded(child: _datePicker(_to, isFrom: false)),
        ],
      ),
    );
  }

  Widget _datePicker(DateTime date, {required bool isFrom}) {
    final canPrev = isFrom || date.isAfter(_from);
    final canNext = isFrom ? date.isBefore(_to) : date.isBefore(_today);

    Widget arrow(IconData icon, bool enabled, VoidCallback onTap) =>
        GestureDetector(
          onTap: enabled
              ? () {
                  HapticFeedback.selectionClick();
                  onTap();
                }
              : null,
          child: Opacity(
            opacity: enabled ? 1 : 0.3,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Icon(icon, size: 18, color: _C.primary),
            ),
          ),
        );

    return Container(
      decoration: BoxDecoration(
        color: _C.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _C.border),
      ),
      child: Row(
        children: [
          arrow(Icons.chevron_left_rounded, canPrev, () {
            setState(() {
              if (isFrom) {
                _from = _from.subtract(const Duration(days: 1));
              } else {
                _to = _to.subtract(const Duration(days: 1));
              }
            });
            _load();
          }),
          Expanded(
            child: GestureDetector(
              onTap: () => _pickDate(isFrom),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _fmtDisplay(date),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: _C.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          arrow(Icons.chevron_right_rounded, canNext, () {
            setState(() {
              if (isFrom) {
                _from = _from.add(const Duration(days: 1));
              } else {
                _to = _to.add(const Duration(days: 1));
              }
            });
            _load();
          }),
        ],
      ),
    );
  }

  // ── Stats strip — tappable filter cards ────────────────────────────────────
  Widget _buildStatsStrip() {
    int pending = 0, disbursed = 0;
    double amount = 0;
    for (final r in _records) {
      final s = _s(r['status']);
      if (s == 'Pending') pending++;
      if (s == 'Disbursed') {
        disbursed++;
        amount += _d(r['remaining_price']);
      }
    }
    final amountText =
        amount % 1 == 0 ? amount.toInt().toString() : amount.toStringAsFixed(2);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      child: Row(
        children: [
          _summaryCard(
            label: 'Total',
            value: '$_totalRecords',
            selected: _status == '',
            onTap: () => _setStatus(''),
          ),
          const SizedBox(width: 8),
          _summaryCard(
            label: 'Pending',
            value: '$pending',
            selected: _status == 'Pending',
            onTap: () => _setStatus('Pending'),
          ),
          const SizedBox(width: 8),
          _summaryCard(
            label: 'Disbursed',
            value: '$disbursed',
            selected: _status == 'Disbursed',
            onTap: () => _setStatus('Disbursed'),
          ),
          const SizedBox(width: 8),
          _summaryCard(
            label: 'Paid out ₹',
            value: amountText,
            selected: false,
            onTap: null,
          ),
        ],
      ),
    );
  }

  void _setStatus(String s) {
    if (_status == s) return;
    HapticFeedback.selectionClick();
    setState(() => _status = s);
    _load();
  }

  Widget _summaryCard({
    required String label,
    required String value,
    required bool selected,
    VoidCallback? onTap,
  }) {
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: _C.gradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(10),
        // No outline — the selected state is shown purely by the soft glow.
        boxShadow: selected
            ? [
                BoxShadow(
                  color: _C.primary.withOpacity(0.45),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _C.white,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: _C.white,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );

    return Expanded(
      child: onTap == null
          ? card
          : GestureDetector(onTap: onTap, child: card),
    );
  }

  // ── Body ───────────────────────────────────────────────────────────────────
  Widget _buildBody() {
    return Column(
      children: [
        _buildStatsStrip(),
        Expanded(
          child: RefreshIndicator(
            color: _C.primary,
            onRefresh: () => _load(silent: true),
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              itemCount: _records.length + (_hasNext ? 1 : 0),
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (ctx, i) {
                if (i == _records.length) return _buildLoadMore();
                final r = _records[i];
                return _RecordCard(r: r, onTap: () => _onRecordTap(r));
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoadMore() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: GestureDetector(
        onTap: _loadingMore
            ? null
            : () {
                _page++;
                _load(reset: false);
              },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: _C.accentSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _C.primary.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_loadingMore)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _C.primary,
                  ),
                )
              else ...[
                const Icon(Icons.expand_more_rounded,
                    color: _C.primary, size: 18),
                const SizedBox(width: 6),
                Text(
                  'Load more (${_totalRecords - _records.length} remaining)',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _C.primary,
                  ),
                ),
              ],
            ],
          ),
        ),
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
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _C.danger.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 36,
                color: _C.danger,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Could not load cashback',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _C.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _error,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _C.inkLight),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: _load,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: _C.gradient),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, color: _C.white, size: 16),
                    SizedBox(width: 6),
                    Text(
                      'Retry',
                      style: TextStyle(
                        color: _C.white,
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

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: _C.accentSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.inbox_rounded,
                color: _C.primary, size: 36),
          ),
          const SizedBox(height: 16),
          const Text(
            'No cashback records found',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _C.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${_fmtDisplay(_from)} – ${_fmtDisplay(_to)}',
            style: const TextStyle(fontSize: 13, color: _C.inkLight),
          ),
        ],
      ),
    );
  }
}

class _UploadException implements Exception {
  final String message;
  _UploadException(this.message);
}

// ─────────────────────────────────────────────────────────────────────────────
// RECORD CARD
// ─────────────────────────────────────────────────────────────────────────────
class _RecordCard extends StatelessWidget {
  final Map<String, dynamic> r;
  final VoidCallback? onTap;
  const _RecordCard({required this.r, this.onTap});

  @override
  Widget build(BuildContext context) {
    final status = _s(r['status']);
    final rejected = status == 'Rejected';
    final tappable = onTap != null &&
        (status == 'Pending' ||
            status == 'Approved' ||
            status == 'Disbursed');
    final sc = _statusColor(status);

    final productLine = [
      _s(r['product_name'], '-'),
      if (_s(r['plan_type_name']).isNotEmpty) _s(r['plan_type_name']),
    ].join(' · ');

    final amount = _d(r['remaining_price']);
    final amountText =
        amount % 1 == 0 ? amount.toInt().toString() : amount.toStringAsFixed(2);

    final requestedBy = [
      _s(r['requested_by_name'], '-'),
      if (_s(r['requested_by_role']).isNotEmpty)
        '(${_s(r['requested_by_role'])})',
    ].join(' ');

    return GestureDetector(
      onTap: tappable
          ? () {
              HapticFeedback.selectionClick();
              onTap!.call();
            }
          : null,
      child: Container(
        decoration: BoxDecoration(
          color: rejected ? const Color(0xFFF3F4F6) : _C.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: rejected ? const Color(0xFFD1D5DB) : _C.border,
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: sc.withOpacity(0.07),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── TOP HALF: user info only ─────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.person_rounded,
                            size: 14, color: _C.inkLight),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            _s(r['user_name'], '—'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _C.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          status.isEmpty ? '-' : status,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: sc,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              const Icon(Icons.badge_outlined,
                                  size: 11, color: _C.inkLight),
                              const SizedBox(width: 3),
                              Expanded(
                                child: Text(
                                  _displayUserId(_s(r['user_id'])),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: _C.inkLight,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_fmtDT(r['request_received_at']).isNotEmpty) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.access_time_rounded,
                              size: 11, color: _C.inkLight),
                          const SizedBox(width: 2),
                          Text(
                            _fmtDT(r['request_received_at']),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: _C.inkLight,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),

              Container(height: 1, color: _C.border),

              // ── BOTTOM HALF (tinted): product · plan | value ────────
              Container(
                color: sc.withOpacity(0.06),
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Icon(Icons.shopping_bag_rounded,
                            size: 13, color: _C.inkLight),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            productLine,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _C.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text.rich(
                          TextSpan(
                            children: [
                              const TextSpan(
                                text: '₹ ',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _C.inkLight,
                                ),
                              ),
                              TextSpan(
                                text: amountText,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: _C.success,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD1FAE5),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _s(r['mode_of_refund'], '-'),
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: _C.success,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            requestedBy,
                            textAlign: TextAlign.right,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _C.inkLight,
                            ),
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
    _anim = Tween<double>(begin: 0.35, end: 0.85).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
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
        final c = Color.lerp(
          const Color(0xFFE4E8F0),
          const Color(0xFFF6F7FA),
          _anim.value,
        )!;
        Widget bar(double w, double h, [double radius = 6]) => Container(
              width: w,
              height: h,
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(radius),
              ),
            );
        return Container(
          height: 110,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE4E8F0)),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [bar(120, 13), const Spacer(), bar(80, 22, 11)]),
              const SizedBox(height: 10),
              Container(height: 1, color: const Color(0xFFE4E8F0)),
              const SizedBox(height: 10),
              bar(double.infinity, 11),
              const SizedBox(height: 7),
              bar(180, 10),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DISBURSED → DETAILS SHEET
// ─────────────────────────────────────────────────────────────────────────────
class _DetailsSheet extends StatelessWidget {
  final Map<String, dynamic> r;
  const _DetailsSheet({required this.r});

  @override
  Widget build(BuildContext context) {
    final imageName = _s(r['image']);
    final imageUrl = imageName.isEmpty ? null : '$_kImageBase$imageName';

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SheetHandle(),
            const _SheetTitle(
              icon: Icons.visibility_rounded,
              color: _C.primary,
              text: 'Disbursement Details',
            ),
            const SizedBox(height: 16),
            _RecordCard(r: r),
            const SizedBox(height: 16),
            _Panel(
              heading: 'Request Info',
              child: _KVGrid(items: [
                ['Requested By', _s(r['requested_by_name'], '—')],
                ['Request Date', _fmtDate(r['request_received_at'])],
                ['Nativer Price', _money(r['nativer_price'])],
                ['Mode of Refund', _s(r['mode_of_refund'], '—')],
              ]),
            ),
            const SizedBox(height: 12),
            _Panel(
              heading: 'Approval Info',
              child: _KVGrid(items: [
                ['Approved By', _s(r['approved_by_name'], '—')],
                ['Approved At', _fmtDate(r['cashback_approved_at'])],
                ['Reason', _s(r['approved_reason'], '—')],
              ]),
            ),
            const SizedBox(height: 12),
            _Panel(
              heading: 'Disbursement Info',
              child: _KVGrid(items: [
                ['Disbursed By', _s(r['disbursed_by_name'], '—')],
                ['Disbursed At', _fmtDate(r['disbursed_at'])],
                ['Voucher No', _s(r['voucher_no'], '—')],
                ['UTR / Ref', _s(r['disbursement_reference'], '—')],
              ]),
            ),
            const SizedBox(height: 12),
            _Panel(
              heading: 'Receipt Image',
              child: imageUrl == null
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: Text(
                          'No receipt image',
                          style: TextStyle(color: _C.inkLight),
                        ),
                      ),
                    )
                  : GestureDetector(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              _ImageViewer(url: imageUrl, name: imageName),
                        ),
                      ),
                      child: Column(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              imageUrl,
                              height: 260,
                              fit: BoxFit.contain,
                              loadingBuilder: (c, w, p) => p == null
                                  ? w
                                  : const SizedBox(
                                      height: 160,
                                      child: Center(
                                        child: CircularProgressIndicator(),
                                      ),
                                    ),
                              errorBuilder: (_, __, ___) => const Padding(
                                padding: EdgeInsets.all(24),
                                child: Column(
                                  children: [
                                    Icon(Icons.image_not_supported_rounded,
                                        size: 40, color: _C.inkLight),
                                    SizedBox(height: 8),
                                    Text('Receipt image not available',
                                        style:
                                            TextStyle(color: _C.inkLight)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '$imageName · tap to zoom',
                            style: const TextStyle(
                                fontSize: 11, color: _C.inkLight),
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
}

class _ImageViewer extends StatelessWidget {
  final String url, name;
  const _ImageViewer({required this.url, required this.name});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(name, style: const TextStyle(fontSize: 13)),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.8,
          maxScale: 5,
          child: Image.network(
            url,
            errorBuilder: (_, __, ___) => const Text(
              'Receipt image not available',
              style: TextStyle(color: Colors.white70),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PENDING / APPROVED → DISBURSE SHEET
// ─────────────────────────────────────────────────────────────────────────────
class _DisburseInput {
  final String reason, voucherNo, txnId;
  final Uint8List? imageBytes;
  final String? imageName;
  _DisburseInput(
    this.reason,
    this.voucherNo,
    this.txnId, {
    this.imageBytes,
    this.imageName,
  });
}

class _DisburseSheet extends StatefulWidget {
  final Map<String, dynamic> r;
  final String employeeId;
  final String employeeName;
  const _DisburseSheet({
    required this.r,
    this.employeeId = '',
    this.employeeName = '',
  });

  @override
  State<_DisburseSheet> createState() => _DisburseSheetState();
}

class _DisburseSheetState extends State<_DisburseSheet> {
  final _reason = TextEditingController();
  final _voucher = TextEditingController();
  final _txn = TextEditingController();

  Uint8List? _imageBytes;
  String? _imageName;

  String? _error;
  bool _picking = false;

  bool get _needsProof => _requiresProof(_s(widget.r['mode_of_refund']));

  @override
  void dispose() {
    _reason.dispose();
    _voucher.dispose();
    _txn.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    if (_picking) return;
    setState(() => _picking = true);

    try {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        backgroundColor: _C.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_rounded),
                title: const Text('Camera'),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded),
                title: const Text('Gallery'),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
      if (source == null) {
        if (mounted) setState(() => _picking = false);
        return;
      }

      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 70,
      );
      if (picked == null) {
        if (mounted) setState(() => _picking = false);
        return;
      }

      final bytes = await picked.readAsBytes();

      String rawExt = '';
      if (picked.name.contains('.')) {
        rawExt = picked.name.split('.').last.toLowerCase();
      } else if (picked.path.contains('.')) {
        rawExt = picked.path.split('.').last.toLowerCase();
      }
      final ext = rawExt.replaceAll(RegExp(r'[^a-z0-9]'), '');
      final safeExt = ext.isEmpty ? 'jpg' : ext;

      if (!['jpg', 'jpeg', 'png', 'gif'].contains(safeExt)) {
        if (!mounted) return;
        setState(() {
          _error = 'Only JPG, JPEG, PNG or GIF images are allowed.';
          _picking = false;
        });
        return;
      }
      if (bytes.length > 5 * 1024 * 1024) {
        if (!mounted) return;
        setState(() {
          _error = 'Image must be 5 MB or smaller.';
          _picking = false;
        });
        return;
      }

      final name =
          'receipt_${DateTime.now().millisecondsSinceEpoch}.$safeExt';

      if (!mounted) return;
      setState(() {
        _imageBytes = bytes;
        _imageName = name;
        _error = null;
        _picking = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not open image picker: $e';
        _picking = false;
      });
    }
  }

  void _submit() {
    final reason = _reason.text.trim();
    final voucher = _voucher.text.trim();
    final txn = _txn.text.trim();

    if (reason.isEmpty) {
      setState(() => _error = 'Please enter an approval reason.');
      return;
    }
    if (voucher.isEmpty) {
      setState(() => _error = 'Voucher number is required.');
      return;
    }
    if (voucher.length > 50) {
      setState(() => _error = 'Voucher number must be 50 characters or fewer.');
      return;
    }
    if (_needsProof && txn.isEmpty) {
      setState(() =>
          _error = 'Transaction / UTR reference is required for this mode.');
      return;
    }
    if (_needsProof && _imageBytes == null) {
      setState(() => _error = 'Receipt image is required for this mode.');
      return;
    }

    Navigator.pop(
      context,
      _DisburseInput(
        reason,
        voucher,
        txn,
        imageBytes: _imageBytes,
        imageName: _imageName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SheetHandle(),
              const _SheetTitle(
                icon: Icons.currency_rupee_rounded,
                color: _C.success,
                text: 'Approve & Disburse Cashback',
              ),
              const SizedBox(height: 16),

              _RecordCard(r: r),

              const SizedBox(height: 18),
              const _FieldLabel('Approval Reason', required: true),
              TextField(
                controller: _reason,
                minLines: 2,
                maxLines: 3,
                decoration: _inputDeco('Enter approval reason...'),
              ),

              const SizedBox(height: 14),
              const _FieldLabel('Voucher No', required: true),
              TextField(
                controller: _voucher,
                maxLength: 50,
                textInputAction: TextInputAction.next,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: _inputDeco('Enter voucher number').copyWith(
                  counterText: '',
                ),
              ),

              const SizedBox(height: 14),
              _FieldLabel(
                'Transaction / UTR Reference',
                required: _needsProof,
              ),
              TextField(
                controller: _txn,
                decoration: _inputDeco(
                  _needsProof
                      ? 'e.g. UTR123456789'
                      : 'Optional reference...',
                ),
              ),

              const SizedBox(height: 14),
              _FieldLabel('Receipt Image', required: _needsProof),
              GestureDetector(
                onTap: _picking ? null : _pick,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _C.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _C.border, width: 1.5),
                  ),
                  child: _picking
                      ? const SizedBox(
                          height: 96,
                          child: Center(
                            child: CircularProgressIndicator(
                              color: _C.primary,
                            ),
                          ),
                        )
                      : _imageBytes == null
                          ? Column(
                              children: [
                                const Icon(Icons.cloud_upload_rounded,
                                    size: 34, color: _C.inkLight),
                                const SizedBox(height: 6),
                                Text(
                                  _needsProof
                                      ? 'Tap to select image (required)'
                                      : 'Tap to select image (optional)',
                                  style: const TextStyle(
                                      fontSize: 13, color: _C.inkLight),
                                ),
                                const Text(
                                  'JPG, JPEG, PNG, GIF · max 5 MB',
                                  style: TextStyle(
                                      fontSize: 11, color: _C.inkLight),
                                ),
                              ],
                            )
                          : Column(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.memory(
                                    _imageBytes!,
                                    height: 200,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _imageName ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 11, color: _C.inkLight),
                                ),
                                const Text(
                                  'Tap to change',
                                  style: TextStyle(
                                      fontSize: 11, color: _C.primary),
                                ),
                              ],
                            ),
                ),
              ),

              if (_error != null) ...[
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        size: 16, color: _C.danger),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _error!,
                        style: const TextStyle(
                            fontSize: 12.5, color: _C.danger),
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 20),

              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _C.ink,
                          side: const BorderSide(color: _C.border),
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _submit,
                        icon: const Icon(Icons.send_rounded, size: 18),
                        label: const Text(
                          'Approve & Disburse',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _C.success,
                          foregroundColor: _C.white,
                          elevation: 0,
                          padding:
                              const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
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

  InputDecoration _inputDeco(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 13, color: _C.inkLight),
        filled: true,
        fillColor: _C.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _C.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _C.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _C.primary, width: 1.5),
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// PROGRESS DIALOG
// ─────────────────────────────────────────────────────────────────────────────
enum _StepState { pending, active, done, failed, cancelled }

class _ProgressDialog extends StatelessWidget {
  final ValueNotifier<List<_StepState>> steps;
  final ValueNotifier<String?> error;
  const _ProgressDialog({required this.steps, required this.error});

  static const _labels = [
    'Uploading receipt image…',
    'Validating cashback record…',
    'Updating cashback status…',
    'Creating collection bill…',
    'Finalizing…',
  ];

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: _C.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: ValueListenableBuilder<String?>(
          valueListenable: error,
          builder: (_, e, __) => Text(
            e == null ? 'Processing Disbursement' : 'Disbursement Failed',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ),
        content: ValueListenableBuilder<List<_StepState>>(
          valueListenable: steps,
          builder: (_, st, __) => ValueListenableBuilder<String?>(
            valueListenable: error,
            builder: (_, e, __) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < _labels.length; i++)
                  _StepRow(
                      label: 'Step ${i + 1}: ${_labels[i]}', state: st[i]),
                if (e != null) ...[
                  const SizedBox(height: 8),
                  Text(e,
                      style: const TextStyle(
                          color: _C.danger, fontSize: 13)),
                ],
              ],
            ),
          ),
        ),
        actions: [
          ValueListenableBuilder<String?>(
            valueListenable: error,
            builder: (ctx, e, __) => e == null
                ? const SizedBox.shrink()
                : TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Close'),
                  ),
          ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  final String label;
  final _StepState state;
  const _StepRow({required this.label, required this.state});

  @override
  Widget build(BuildContext context) {
    Widget icon;
    Color bg = Colors.transparent;
    double opacity = 1;
    switch (state) {
      case _StepState.active:
        icon = const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2.2),
        );
        bg = const Color(0xFFEFF6FF);
        break;
      case _StepState.done:
        icon = const Icon(Icons.check_circle_rounded,
            color: _C.success, size: 22);
        bg = const Color(0xFFF0FDF4);
        break;
      case _StepState.failed:
        icon = const Icon(Icons.cancel_rounded, color: _C.danger, size: 22);
        bg = const Color(0xFFFEF2F2);
        break;
      case _StepState.cancelled:
        icon = const Icon(Icons.radio_button_unchecked_rounded,
            color: _C.inkLight, size: 22);
        opacity = 0.4;
        break;
      case _StepState.pending:
        icon = const Icon(Icons.radio_button_unchecked_rounded,
            color: _C.inkLight, size: 22);
        opacity = 0.6;
    }
    return Opacity(
      opacity: opacity,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            SizedBox(width: 24, child: Center(child: icon)),
            const SizedBox(width: 10),
            Expanded(
                child: Text(label, style: const TextStyle(fontSize: 13))),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SUCCESS DIALOG
// ─────────────────────────────────────────────────────────────────────────────
class _SuccessDialog extends StatelessWidget {
  final String billId, cashbackId, voucherNo, transactionId, amount, balanceAfter;
  const _SuccessDialog({
    required this.billId,
    required this.cashbackId,
    required this.voucherNo,
    required this.transactionId,
    required this.amount,
    required this.balanceAfter,
  });

  @override
  Widget build(BuildContext context) {
    String clean(String v) => v.startsWith('-') ? v.substring(1) : v;

    return Dialog(
      backgroundColor: _C.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: _C.success.withOpacity(0.10),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(
                    Icons.check_circle_rounded,
                    color: _C.success,
                    size: 44,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Disbursed Successfully!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _C.ink,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'The cashback has been approved and paid out.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: _C.inkLight,
                  height: 1.35,
                ),
              ),

              const SizedBox(height: 20),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: _C.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _C.border),
                ),
                child: Column(
                  children: [
                    _SuccessRow(
                      label: 'Bill ID',
                      value: billId.isEmpty ? '—' : billId,
                      mono: true,
                    ),
                    _divider(),
                    _SuccessRow(
                      label: 'Cashback ID',
                      value: cashbackId.isEmpty ? '—' : cashbackId,
                      mono: true,
                    ),
                    _divider(),
                    _SuccessRow(
                      label: 'Voucher No',
                      value: voucherNo.isEmpty ? '—' : voucherNo,
                      mono: true,
                    ),
                    _divider(),
                    _SuccessRow(
                      label: 'Transaction ID',
                      value: transactionId.isEmpty ? '—' : transactionId,
                      mono: true,
                    ),
                    _divider(),
                    _SuccessRow(
                      label: 'Amount',
                      value: clean(amount),
                      valueColor: _C.success,
                      bold: true,
                    ),
                    _divider(),
                    _SuccessRow(
                      label: 'Balance After',
                      value: clean(balanceAfter),
                      bold: true,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _C.success,
                    foregroundColor: _C.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Close',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _divider() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Container(height: 1, color: _C.border),
      );
}

class _SuccessRow extends StatelessWidget {
  final String label;
  final String value;
  final bool mono;
  final bool bold;
  final Color? valueColor;

  const _SuccessRow({
    required this.label,
    required this.value,
    this.mono = false,
    this.bold = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 104,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: _C.inkLight,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            softWrap: true,
            style: TextStyle(
              fontSize: 13,
              height: 1.3,
              fontFamily: mono ? 'monospace' : null,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: valueColor ?? _C.ink,
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHEET BUILDING BLOCKS
// ─────────────────────────────────────────────────────────────────────────────
class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 40,
          height: 4,
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: _C.border,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      );
}

class _SheetTitle extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  const _SheetTitle({
    required this.icon,
    required this.color,
    required this.text,
  });

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: _C.ink,
              ),
            ),
          ),
        ],
      );
}

class _Panel extends StatelessWidget {
  final String? heading;
  final Widget child;
  const _Panel({this.heading, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _C.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _C.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (heading != null) ...[
              Text(
                heading!.toUpperCase(),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _C.inkLight,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 10),
            ],
            child,
          ],
        ),
      );
}

class _KVGrid extends StatelessWidget {
  final List<List<String>> items;
  const _KVGrid({required this.items});

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (int i = 0; i < items.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i == items.length - 1 ? 0 : 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 110,
                    child: Text(
                      items[i][0],
                      style:
                          const TextStyle(fontSize: 12, color: _C.inkLight),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      items[i][1].isEmpty ? '—' : items[i][1],
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _C.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
}

class _FieldLabel extends StatelessWidget {
  final String text;
  final bool required;
  const _FieldLabel(this.text, {this.required = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text.rich(
          TextSpan(
            text: text.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _C.inkLight,
              letterSpacing: 0.4,
            ),
            children: [
              if (required)
                const TextSpan(
                    text: ' *', style: TextStyle(color: _C.danger)),
            ],
          ),
        ),
      );
}