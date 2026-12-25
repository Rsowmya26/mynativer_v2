import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RESPONSIVE HELPER  (identical to the one used in CustomersScreen)
//
// Usage (inside any State or build method):
//   final r = Responsive(context);
//   r.sp(14)   → scaled font size
//   r.w(100)   → scaled width
//   r.h(50)    → scaled height
//   r.p(16)    → scaled padding
//
// Base design size: 360 × 690 (common Android reference)
// ─────────────────────────────────────────────────────────────────────────────
class Responsive {
  final BuildContext context;
  late final double _screenW;
  late final double _screenH;
  late final double _scaleW;
  late final double _scaleH;
  late final double _textScale;

  static const double _baseW = 360.0;
  static const double _baseH = 690.0;

  Responsive(this.context) {
    final mq = MediaQuery.of(context);
    _screenW = mq.size.width;
    _screenH = mq.size.height;
    _scaleW = _screenW / _baseW;
    _scaleH = _screenH / _baseH;
    _textScale = (_scaleW < _scaleH ? _scaleW : _scaleH).clamp(0.85, 1.30);
  }

  double sp(double size) => size * _textScale;
  double w(double px) => px * _scaleW;
  double h(double px) => px * _scaleH;
  double p(double px) => px * _scaleW;

  double get screenWidth => _screenW;
  double get screenHeight => _screenH;
}

// ─────────────────────────────────────────────────────────────────────────────
// USER CALL LOG SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class UserCallLogScreen extends StatefulWidget {
  final String userId;
  final String userName;
  final String mobileNumber;
  final double closingBalance;

  /// When true the page itself is never shown: only the "add call log"
  /// bottom sheet opens (over the current screen) and the route closes
  /// as soon as the sheet is dismissed.
  final bool sheetOnly;

  const UserCallLogScreen({
    super.key,
    required this.userId,
    required this.userName,
    required this.mobileNumber,
    this.closingBalance = 0,
    this.sheetOnly = false,
  });

  /// Opens just the add-log modal for [userId] — no full page.
  static Future<void> showAddLogSheet(
    BuildContext context, {
    required String userId,
    required String userName,
    required String mobileNumber,
    double closingBalance = 0,
  }) {
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.transparent,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder:
            (_, __, ___) => UserCallLogScreen(
              userId: userId,
              userName: userName,
              mobileNumber: mobileNumber,
              closingBalance: closingBalance,
              sheetOnly: true,
            ),
      ),
    );
  }

  @override
  State<UserCallLogScreen> createState() => _UserCallLogScreenState();
}

class _UserCallLogScreenState extends State<UserCallLogScreen> {
  final ApiService _apiService = ApiService();

  bool _loading = true;
  String? _loadError;
  List<Map<String, dynamic>> _logs = [];
  int _callLogsCount = 0;
  String? _msgSubsBody;
  String? _msgPkgBody;

  // ── Design tokens (identical palette to CustomersScreen) ───────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _teal = Color(0xFF14B8A6);

  // ── Call type label ↔ API slug maps ────────────────────────────────────────
  static const Map<String, String> _callTypeSlugs = {
    'Collection Calls': 'collection_calls',
    'Offer Calls': 'offer_calls',
    'Lead Management': 'lead_management',
    'Stopped Customers': 'stopped_customers',
    'Feedback Calls': 'feedback_calls',
    'User Incoming Calls': 'user_incoming_calls',
    'Package Calls': 'package_calls',
  };

  static const Map<String, String> _callTypeLabels = {
    'collection_calls': 'Collection Calls',
    'offer_calls': 'Offer Calls',
    'lead_management': 'Lead Management',
    'stopped_customers': 'Stopped Customers',
    'feedback_calls': 'Feedback Calls',
    'user_incoming_calls': 'User Incoming Calls',
    'package_calls': 'Package Calls',
  };

  @override
  void initState() {
    super.initState();
    if (widget.sheetOnly) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await _showCallLogSheet();
        if (mounted) Navigator.of(context).pop();
      });
      return;
    }
    _loadCallLogs();
  }

  // ── Data fetching ──────────────────────────────────────────────────────────

  Future<void> _loadCallLogs() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final res = await _apiService.getCallLogs(widget.userId);
      if (!mounted) return;
      setState(() {
        _logs = List<Map<String, dynamic>>.from(
          (res['call_logs'] ?? []).map(
            (e) => Map<String, dynamic>.from(e as Map),
          ),
        );
        _callLogsCount = (res['call_logs_count'] ?? 0) as int;
        final mc = res['message_content'];
        if (mc is Map) {
          final subs = mc['subscription'];
          final pkg = mc['package'];
          _msgSubsBody = (subs is Map) ? subs['push_body']?.toString() : null;
          _msgPkgBody = (pkg is Map) ? pkg['push_body']?.toString() : null;
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    final r = Responsive(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: TextStyle(fontSize: r.sp(13))),
        backgroundColor: isError ? _danger : _success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(r.p(12)),
        ),
        margin: EdgeInsets.all(r.p(16)),
      ),
    );
  }

  // ── Add Call Log modal — identical to CustomersScreen._showCallLogSheet ────

  Future<void> _showCallLogSheet() async {
    final userId = widget.userId;
    final userName = widget.userName.isEmpty ? '-' : widget.userName;
    final mobileNumber = widget.mobileNumber;
    final closingBalance = widget.closingBalance;

    final descController = TextEditingController();
    final nextFollowUpController = TextEditingController(
      text: _getTomorrowDate(),
    );
    final otherDurMinsCtrl = TextEditingController();

    String interactionType = 'call';
    String? callType;
    final List<String> callTypeOptions = [
      'Collection Calls',
      'Offer Calls',
      'Lead Management',
      'Stopped Customers',
      'Feedback Calls',
      'User Incoming Calls',
      'Package Calls',
    ];
    String callStatus = 'Completed';
    String duration = '';
    bool showOtherDur = false;
    List<String> behaviours = [];
    List<String> quickOpts = [];
    bool isSubmitting = false;

    final List<Map<String, String>> quickOptions = [
      {'val': 'Stopped', 'lbl': 'Stopped'},
      {'val': 'Followups later', 'lbl': 'Followups later'},
      {'val': 'Out of station', 'lbl': 'Out of station'},
      {'val': 'Prepaid issue', 'lbl': 'Prepaid issue'},
      {'val': 'Delivery issue', 'lbl': 'Delivery issue'},
      {'val': 'Billing issue', 'lbl': 'Billing issue'},
      {'val': 'Quality issue', 'lbl': 'Quality issue'},
      {'val': 'Near by shop available', 'lbl': 'Near by shop available'},
      {'val': 'Shifted Home', 'lbl': 'Shifted Home'},
      {'val': 'Milk demand is low now', 'lbl': 'Milk demand is low now'},
      {'val': 'Health Issues', 'lbl': 'Health Issues'},
      {'val': 'High Price', 'lbl': 'High Price'},
      {'val': 'Converted', 'lbl': 'Converted'},
      {'val': 'Order Placed', 'lbl': 'Order Placed'},
      {'val': 'Not interested', 'lbl': 'Not interested'},
      {'val': 'Update Later', 'lbl': 'Update Later'},
      {'val': 'Interested - send details', 'lbl': 'Interested - send details'},
      {'val': 'call scheduled', 'lbl': 'Call scheduled'},
      {'val': 'ready_to_buy_milk', 'lbl': 'Ready to buy milk'},
      {'val': 'ready_to_buy_non_milk', 'lbl': 'Ready to buy non-milk'},
      {'val': '1 Missed Call', 'lbl': '1 Missed Call'},
      {'val': '2 Missed Calls', 'lbl': '2 Missed Calls'},
      {'val': '3+ Missed Calls', 'lbl': '3+ Missed Calls'},
      {'val': 'Responded Within 1 Hour', 'lbl': 'Responded Within 1 Hour'},
      {'val': 'Responded Within 2 Hours', 'lbl': 'Responded Within 2 Hours'},
      {'val': 'Responded After 3+ Hours', 'lbl': 'Responded After 3+ Hours'},
      {'val': 'Stock Already Available', 'lbl': 'Stock Already Available'},
      {'val': 'Not Answered', 'lbl': 'Not Answered'},
      {'val': 'others', 'lbl': 'Others'},
    ];

    final List<Map<String, String>> behaviourOptions = [
      {'val': 'Very Happy', 'lbl': '😊 Very Happy'},
      {'val': 'Happy', 'lbl': '😀 Happy'},
      {'val': 'Neutral', 'lbl': '😐 Neutral'},
      {'val': 'Disappointed', 'lbl': '🙁 Disappointed'},
      {'val': 'Frustrated', 'lbl': '😡 Frustrated'},
      {'val': 'Network Issue', 'lbl': '📶 Network Issue'},
      {'val': 'Disturbance', 'lbl': '🎧 Disturbance'},
      {'val': 'Polite Interaction', 'lbl': '🙂 Polite Interaction'},
      {'val': 'Rude Behavior', 'lbl': '😒 Rude Behavior'},
      {'val': 'Confused', 'lbl': '🤔 Confused'},
    ];

    final List<Map<String, String>> durationOptions = [
      {'val': '00:00:30', 'lbl': '30 secs'},
      {'val': '00:01:00', 'lbl': '1 min'},
      {'val': '00:02:00', 'lbl': '2 mins'},
      {'val': '00:03:00', 'lbl': '3 mins'},
      {'val': 'other', 'lbl': 'Other'},
      {'val': '00:00:00', 'lbl': 'Not Attended'},
    ];

    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, setSheet) {
              final r = Responsive(ctx);

              Future<void> submit() async {
                if (callType == null || callType!.isEmpty) {
                  _showSnack('Please select a Call Type', isError: true);
                  return;
                }
                if (interactionType == 'call' &&
                    quickOpts.isEmpty &&
                    descController.text.trim().isEmpty) {
                  _showSnack(
                    'Please select a quick option or enter a description',
                    isError: true,
                  );
                  return;
                }

                String finalDuration = duration;
                if (duration == 'other') {
                  final mins = int.tryParse(otherDurMinsCtrl.text.trim()) ?? 0;
                  final secs = mins * 60;
                  final h2 = secs ~/ 3600;
                  final m = (secs % 3600) ~/ 60;
                  final s = secs % 60;
                  finalDuration =
                      '${h2.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
                }

                setSheet(() => isSubmitting = true);
                try {
                  final prefs = SharedPreferencesAsync();
                  final empId = await prefs.getString('employee_id') ?? '';
                  final empName = await prefs.getString('employee_name') ?? '';

                  final Map<String, dynamic> callLogData = {
                    'user_id': userId,
                    'user_name': userName,
                    'mobile_number': mobileNumber,
                    'closing_balance': closingBalance,
                    'interaction_type': interactionType,
                    'call_type': _callTypeSlugs[callType] ?? callType ?? '',
                    'call_status': callStatus,
                    'duration': finalDuration,
                    'description': descController.text.trim(),
                    'customer_behaviour': behaviours.join(', '),
                    'tag': quickOpts.join(', '),
                    'next_follow_up_date': nextFollowUpController.text.trim(),
                    'date': DateTime.now().toIso8601String().split('T')[0],
                    'added_staff_id': empId,
                    'added_staff_name': empName,
                  };

                  final res = await _apiService.addCallLog(callLogData);

                  if (res['error'] == false) {
                    _showSnack(
                      res['message'] ?? 'Call log saved successfully!',
                    );
                    setSheet(() {
                      descController.clear();
                      otherDurMinsCtrl.clear();
                      quickOpts = [];
                      behaviours = [];
                      duration = '';
                      showOtherDur = false;
                      callStatus = 'Completed';
                      interactionType = 'call';
                      callType = null;
                      nextFollowUpController.text = _getTomorrowDate();
                    });
                    // Refresh the screen's own call history list.
                    if (mounted) await _loadCallLogs();
                  } else {
                    throw Exception(
                      res['message'] ?? 'Failed to save call log',
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    _showSnack(
                      'Error: ${e.toString().replaceFirst('Exception: ', '')}',
                      isError: true,
                    );
                  }
                } finally {
                  if (ctx.mounted) setSheet(() => isSubmitting = false);
                }
              }

              return Container(
                height: r.screenHeight * 0.92,
                decoration: BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(r.p(24)),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    children: [
                      // Handle bar
                      Container(
                        margin: EdgeInsets.only(top: r.h(10)),
                        width: r.w(40),
                        height: r.h(4),
                        decoration: BoxDecoration(
                          color: _border,
                          borderRadius: BorderRadius.circular(r.p(2)),
                        ),
                      ),

                      // Header row
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          r.p(20),
                          r.h(14),
                          r.p(16),
                          0,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Add Call Log',
                                    style: TextStyle(
                                      fontSize: r.sp(15),
                                      fontWeight: FontWeight.w700,
                                      color: _ink,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '$userName • $mobileNumber',
                                    style: TextStyle(
                                      fontSize: r.sp(12),
                                      color: _inkLight,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.close_rounded,
                                color: _inkLight,
                                size: r.sp(20),
                              ),
                              onPressed: () => Navigator.pop(ctx),
                            ),
                          ],
                        ),
                      ),
                      Divider(color: _border, height: r.h(20)),

                      // Scrollable body
                      Expanded(
                        child: ListView(
                          padding: EdgeInsets.fromLTRB(
                            r.p(16),
                            0,
                            r.p(16),
                            r.h(32),
                          ),
                          children: [
                            // ── Add call log form ──────────────────────────
                            Container(
                              decoration: BoxDecoration(
                                color: _surface,
                                borderRadius: BorderRadius.circular(r.p(14)),
                                border: Border.all(color: _border),
                              ),
                              padding: EdgeInsets.all(r.p(14)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.add_circle_rounded,
                                        size: r.sp(15),
                                        color: _accent,
                                      ),
                                      SizedBox(width: r.w(6)),
                                      Text(
                                        'Add Call Log',
                                        style: TextStyle(
                                          fontSize: r.sp(13),
                                          fontWeight: FontWeight.w700,
                                          color: _ink,
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: r.h(12)),

                                  // Interaction type + Call type
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            _sheetLabel(
                                              'Interaction Type',
                                              r: r,
                                            ),
                                            SizedBox(height: r.h(6)),
                                            Row(
                                              children: [
                                                _typeChip(
                                                  'call',
                                                  'Call',
                                                  interactionType,
                                                  (v) => setSheet(() {
                                                    interactionType = v;
                                                    quickOpts = [];
                                                  }),
                                                  icon: Icons.call_rounded,
                                                  r: r,
                                                ),
                                                SizedBox(width: r.w(8)),
                                                _typeChip(
                                                  'sms',
                                                  'SMS',
                                                  interactionType,
                                                  (v) => setSheet(() {
                                                    interactionType = v;
                                                    quickOpts = [];
                                                  }),
                                                  icon: Icons.sms_rounded,
                                                  r: r,
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                        SizedBox(width: r.w(12)),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              _sheetLabel('Call Type *', r: r),
                                              SizedBox(height: r.h(6)),
                                              Expanded(
                                                child: Container(
                                                  padding: EdgeInsets.symmetric(
                                                    horizontal: r.p(10),
                                                    vertical: 0,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    border: Border.all(
                                                      color: _border,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          r.p(10),
                                                        ),
                                                    color: _white,
                                                  ),
                                                  child: DropdownButton<String>(
                                                    value: callType,
                                                    hint: Text(
                                                      'Call Type',
                                                      style: TextStyle(
                                                        fontSize: r.sp(12),
                                                        color: _inkLighter,
                                                      ),
                                                    ),
                                                    items:
                                                        callTypeOptions
                                                            .map(
                                                              (
                                                                opt,
                                                              ) => DropdownMenuItem(
                                                                value: opt,
                                                                child: Text(
                                                                  opt,
                                                                  style: TextStyle(
                                                                    fontSize: r
                                                                        .sp(12),
                                                                  ),
                                                                ),
                                                              ),
                                                            )
                                                            .toList(),
                                                    onChanged:
                                                        (v) => setSheet(
                                                          () => callType = v,
                                                        ),
                                                    underline: const SizedBox(),
                                                    isExpanded: true,
                                                    style: TextStyle(
                                                      fontSize: r.sp(12),
                                                      color: _ink,
                                                    ),
                                                    dropdownColor: _white,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          r.p(10),
                                                        ),
                                                    isDense: true,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(height: r.h(12)),

                                  // Status
                                  _sheetLabel('Status', r: r),
                                  SizedBox(height: r.h(6)),
                                  Wrap(
                                    spacing: r.w(8),
                                    runSpacing: r.h(6),
                                    children: [
                                      _statusChip(
                                        'Completed',
                                        callStatus,
                                        (v) => setSheet(() => callStatus = v),
                                        _success,
                                        r: r,
                                      ),
                                      _statusChip(
                                        'Not Completed',
                                        callStatus,
                                        (v) => setSheet(() => callStatus = v),
                                        _danger,
                                        r: r,
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: r.h(12)),

                                  // Duration
                                  _sheetLabel('Duration', r: r),
                                  SizedBox(height: r.h(6)),
                                  Wrap(
                                    spacing: r.w(6),
                                    runSpacing: r.h(6),
                                    children:
                                        durationOptions.map((d) {
                                          final sel = duration == d['val'];
                                          return GestureDetector(
                                            onTap:
                                                () => setSheet(() {
                                                  duration = d['val']!;
                                                  showOtherDur =
                                                      d['val'] == 'other';
                                                }),
                                            child: AnimatedContainer(
                                              duration: const Duration(
                                                milliseconds: 150,
                                              ),
                                              padding: EdgeInsets.symmetric(
                                                horizontal: r.p(12),
                                                vertical: r.h(6),
                                              ),
                                              decoration: BoxDecoration(
                                                color: sel ? _accent : _white,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      r.p(8),
                                                    ),
                                                border: Border.all(
                                                  color:
                                                      sel ? _accent : _border,
                                                ),
                                              ),
                                              child: Text(
                                                d['lbl']!,
                                                style: TextStyle(
                                                  fontSize: r.sp(12),
                                                  fontWeight: FontWeight.w600,
                                                  color:
                                                      sel
                                                          ? Colors.white
                                                          : _inkLight,
                                                ),
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                  ),
                                  if (showOtherDur) ...[
                                    SizedBox(height: r.h(8)),
                                    ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: r.w(160),
                                      ),
                                      child: TextField(
                                        controller: otherDurMinsCtrl,
                                        keyboardType: TextInputType.number,
                                        style: TextStyle(fontSize: r.sp(13)),
                                        decoration: InputDecoration(
                                          hintText: 'Minutes',
                                          suffixText: 'mins',
                                          contentPadding: EdgeInsets.symmetric(
                                            horizontal: r.p(12),
                                            vertical: r.h(8),
                                          ),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              r.p(8),
                                            ),
                                            borderSide: const BorderSide(
                                              color: _border,
                                            ),
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              r.p(8),
                                            ),
                                            borderSide: const BorderSide(
                                              color: _border,
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              r.p(8),
                                            ),
                                            borderSide: const BorderSide(
                                              color: _accent,
                                              width: 1.5,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                  SizedBox(height: r.h(12)),

                                  // Customer Behaviour
                                  _sheetLabel('Customer Behaviour', r: r),
                                  SizedBox(height: r.h(6)),
                                  Wrap(
                                    spacing: r.w(6),
                                    runSpacing: r.h(6),
                                    children:
                                        behaviourOptions.map((b) {
                                          final sel = behaviours.contains(
                                            b['val'],
                                          );
                                          return GestureDetector(
                                            onTap:
                                                () => setSheet(() {
                                                  if (sel) {
                                                    behaviours.remove(b['val']);
                                                  } else {
                                                    behaviours.add(b['val']!);
                                                  }
                                                }),
                                            child: AnimatedContainer(
                                              duration: const Duration(
                                                milliseconds: 150,
                                              ),
                                              padding: EdgeInsets.symmetric(
                                                horizontal: r.p(10),
                                                vertical: r.h(5),
                                              ),
                                              decoration: BoxDecoration(
                                                color:
                                                    sel
                                                        ? _purple.withOpacity(
                                                          0.12,
                                                        )
                                                        : _white,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      r.p(8),
                                                    ),
                                                border: Border.all(
                                                  color:
                                                      sel ? _purple : _border,
                                                  width: sel ? 1.5 : 1,
                                                ),
                                              ),
                                              child: Text(
                                                b['lbl']!,
                                                style: TextStyle(
                                                  fontSize: r.sp(12),
                                                  fontWeight: FontWeight.w500,
                                                  color:
                                                      sel ? _purple : _inkLight,
                                                ),
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                  ),
                                  SizedBox(height: r.h(12)),

                                  // Quick Options (call only)
                                  if (interactionType == 'call') ...[
                                    _sheetLabel(
                                      'Quick Options (auto-fills description)',
                                      r: r,
                                    ),
                                    SizedBox(height: r.h(6)),
                                    Wrap(
                                      spacing: r.w(6),
                                      runSpacing: r.h(6),
                                      children:
                                          quickOptions.map((q) {
                                            final sel = quickOpts.contains(
                                              q['val'],
                                            );
                                            return GestureDetector(
                                              onTap:
                                                  () => setSheet(() {
                                                    if (sel) {
                                                      quickOpts.remove(
                                                        q['val'],
                                                      );
                                                    } else {
                                                      quickOpts.add(q['val']!);
                                                    }
                                                    descController.text =
                                                        quickOpts.join(', ');
                                                  }),
                                              child: AnimatedContainer(
                                                duration: const Duration(
                                                  milliseconds: 150,
                                                ),
                                                padding: EdgeInsets.symmetric(
                                                  horizontal: r.p(10),
                                                  vertical: r.h(5),
                                                ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      sel
                                                          ? _teal.withOpacity(
                                                            0.12,
                                                          )
                                                          : _white,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        r.p(8),
                                                      ),
                                                  border: Border.all(
                                                    color:
                                                        sel ? _teal : _border,
                                                    width: sel ? 1.5 : 1,
                                                  ),
                                                ),
                                                child: Text(
                                                  q['lbl']!,
                                                  style: TextStyle(
                                                    fontSize: r.sp(12),
                                                    fontWeight: FontWeight.w500,
                                                    color:
                                                        sel ? _teal : _inkLight,
                                                  ),
                                                ),
                                              ),
                                            );
                                          }).toList(),
                                    ),
                                    SizedBox(height: r.h(12)),
                                  ],

                                  // Description
                                  _sheetLabel('Description', r: r),
                                  SizedBox(height: r.h(6)),
                                  TextField(
                                    controller: descController,
                                    maxLines: 3,
                                    style: TextStyle(fontSize: r.sp(13)),
                                    decoration: InputDecoration(
                                      hintText: 'Enter call details…',
                                      hintStyle: TextStyle(
                                        color: _inkLighter,
                                        fontSize: r.sp(13),
                                      ),
                                      contentPadding: EdgeInsets.all(r.p(12)),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                          r.p(10),
                                        ),
                                        borderSide: const BorderSide(
                                          color: _border,
                                        ),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                          r.p(10),
                                        ),
                                        borderSide: const BorderSide(
                                          color: _border,
                                        ),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                          r.p(10),
                                        ),
                                        borderSide: const BorderSide(
                                          color: _accent,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: r.h(12)),

                                  // Next Follow-up date
                                  _sheetLabel('Next Follow-up', r: r),
                                  SizedBox(height: r.h(6)),
                                  GestureDetector(
                                    onTap: () async {
                                      final picked = await showDatePicker(
                                        context: ctx,
                                        initialDate: DateTime.now().add(
                                          const Duration(days: 1),
                                        ),
                                        firstDate: DateTime.now(),
                                        lastDate: DateTime.now().add(
                                          const Duration(days: 365),
                                        ),
                                        builder:
                                            (c, child) => Theme(
                                              data: ThemeData.light().copyWith(
                                                colorScheme:
                                                    const ColorScheme.light(
                                                      primary: _accent,
                                                    ),
                                              ),
                                              child: child!,
                                            ),
                                      );
                                      if (picked != null) {
                                        setSheet(
                                          () =>
                                              nextFollowUpController
                                                  .text = _formatDate(picked),
                                        );
                                      }
                                    },
                                    child: Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: r.p(12),
                                        vertical: r.h(12),
                                      ),
                                      decoration: BoxDecoration(
                                        border: Border.all(color: _border),
                                        borderRadius: BorderRadius.circular(
                                          r.p(10),
                                        ),
                                        color: _white,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.calendar_today_rounded,
                                            size: r.sp(15),
                                            color: _accent,
                                          ),
                                          SizedBox(width: r.w(8)),
                                          Flexible(
                                            child: Text(
                                              _formatDisplayDate(
                                                nextFollowUpController.text,
                                              ),
                                              style: TextStyle(
                                                fontSize: r.sp(13),
                                                color: _ink,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: r.h(16)),

                                  // Save button
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      onPressed: isSubmitting ? null : submit,
                                      icon:
                                          isSubmitting
                                              ? SizedBox(
                                                width: r.w(14),
                                                height: r.w(14),
                                                child:
                                                    const CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                      color: Colors.white,
                                                    ),
                                              )
                                              : Icon(
                                                Icons.save_rounded,
                                                size: r.sp(16),
                                              ),
                                      label: Text(
                                        isSubmitting ? 'Saving…' : 'Save Log',
                                        style: TextStyle(
                                          fontSize: r.sp(14),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: _accent,
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        padding: EdgeInsets.symmetric(
                                          vertical: r.h(13),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            r.p(12),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
    );

    descController.dispose();
    nextFollowUpController.dispose();
    otherDurMinsCtrl.dispose();

    // Refresh the screen's own call history after the sheet closes,
    // in case a log was added.
    _loadCallLogs();
  }

  // ── Date helpers ───────────────────────────────────────────────────────────

  String _getTomorrowDate() =>
      _formatDate(DateTime.now().add(const Duration(days: 1)));

  String _formatDate(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  String _formatDisplayDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '-';
    try {
      final date = DateTime.parse(dateStr);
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
      return '${date.day} ${months[date.month - 1]} ${date.year}';
    } catch (_) {
      return dateStr;
    }
  }

  // ── Sheet helper widgets ───────────────────────────────────────────────────

  Widget _sheetLabel(String label, {required Responsive r}) => Text(
    label,
    style: TextStyle(
      fontSize: r.sp(12),
      fontWeight: FontWeight.w600,
      color: _inkLight,
    ),
  );

  Widget _typeChip(
    String val,
    String lbl,
    String current,
    void Function(String) onTap, {
    IconData? icon,
    required Responsive r,
  }) {
    final sel = current == val;
    return GestureDetector(
      onTap: () => onTap(val),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.symmetric(horizontal: r.p(14), vertical: r.h(8)),
        decoration: BoxDecoration(
          color: sel ? _accentSoft : _white,
          borderRadius: BorderRadius.circular(r.p(10)),
          border: Border.all(
            color: sel ? _accent : _border,
            width: sel ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: r.sp(14), color: sel ? _accent : _inkLight),
              SizedBox(width: r.w(6)),
            ],
            Text(
              lbl,
              style: TextStyle(
                fontSize: r.sp(13),
                fontWeight: FontWeight.w600,
                color: sel ? _accent : _inkLight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusChip(
    String label,
    String current,
    void Function(String) onTap,
    Color color, {
    required Responsive r,
  }) {
    final sel = current == label;
    return GestureDetector(
      onTap: () => onTap(label),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.symmetric(horizontal: r.p(16), vertical: r.h(8)),
        decoration: BoxDecoration(
          color: sel ? color : _white,
          borderRadius: BorderRadius.circular(r.p(10)),
          border: Border.all(
            color: sel ? color : _border,
            width: sel ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: r.sp(13),
            fontWeight: FontWeight.w600,
            color: sel ? Colors.white : _inkLight,
          ),
        ),
      ),
    );
  }

  Widget _buildCallLogHistoryCard(
    Map<String, dynamic> log, {
    required Responsive r,
  }) {
    final dateStr = log['date']?.toString();
    final formattedDate = _formatDisplayDate(dateStr);
    final followUpDateStr = log['next_follow_up_date']?.toString();
    final formattedFollowUp = _formatDisplayDate(followUpDateStr);

    final itype = (log['interaction_type'] ?? 'Call').toString();
    final status = (log['call_status'] ?? '-').toString();
    final dur = log['duration']?.toString() ?? '-';
    final desc = log['description']?.toString() ?? 'No description';
    final behaviour = log['customer_behaviour']?.toString() ?? '';
    final staff = log['added_staff_name']?.toString() ?? '-';
    final callTypeRaw = log['call_type']?.toString() ?? '';
    final callType = _callTypeLabels[callTypeRaw] ?? callTypeRaw;

    Color statusColor = _inkLighter;
    Color statusBg = _surface;
    final sl = status.toLowerCase();
    if (sl.contains('completed')) {
      statusColor = _success;
      statusBg = _success.withOpacity(0.1);
    } else if (sl.contains('not completed') || sl.contains('missed')) {
      statusColor = _danger;
      statusBg = _danger.withOpacity(0.1);
    } else if (sl.contains('busy')) {
      statusColor = _warning;
      statusBg = _warning.withOpacity(0.1);
    }

    IconData icon = Icons.phone_rounded;
    Color iconColor = _accent;
    if (itype.toLowerCase().contains('sms')) {
      icon = Icons.sms_rounded;
      iconColor = _success;
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          margin: EdgeInsets.only(bottom: r.h(10)),
          padding: EdgeInsets.all(r.p(12)),
          decoration: BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.circular(r.p(12)),
            border: Border.all(color: _border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row 1 — Date + Status badge (right side reserved for the
              // call-type badge floating in the corner)
              Row(
                children: [
                  Text(
                    formattedDate,
                    style: TextStyle(
                      fontSize: r.sp(11),
                      fontWeight: FontWeight.w600,
                      color: _ink,
                    ),
                  ),
                  SizedBox(width: r.w(8)),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: r.p(6),
                      vertical: r.h(2),
                    ),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(r.p(4)),
                    ),
                    child: Text(
                      status,
                      style: TextStyle(
                        fontSize: r.sp(10),
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ),
                  if (callType.isNotEmpty) Spacer(),
                  if (callType.isNotEmpty) SizedBox(width: r.w(86)),
                ],
              ),
              SizedBox(height: r.h(6)),

              // Row 2 — Interaction type + Duration + Follow-up date
              Wrap(
                spacing: r.w(10),
                runSpacing: r.h(4),
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: r.sp(12), color: iconColor),
                      SizedBox(width: r.w(3)),
                      Text(
                        itype,
                        style: TextStyle(
                          fontSize: r.sp(11),
                          fontWeight: FontWeight.w500,
                          color: iconColor,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: r.sp(11),
                        color: _inkLighter,
                      ),
                      SizedBox(width: r.w(3)),
                      Text(
                        dur,
                        style: TextStyle(fontSize: r.sp(10), color: _inkLight),
                      ),
                    ],
                  ),
                  if (formattedFollowUp != '-')
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.event_rounded,
                          size: r.sp(11),
                          color: _accent,
                        ),
                        SizedBox(width: r.w(2)),
                        Text(
                          formattedFollowUp,
                          style: TextStyle(
                            fontSize: r.sp(10),
                            color: _accent,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              SizedBox(height: r.h(6)),
              Text(desc, style: TextStyle(fontSize: r.sp(12), color: _ink)),
              if (behaviour.isNotEmpty) ...[
                SizedBox(height: r.h(3)),
                Text(
                  behaviour,
                  style: TextStyle(fontSize: r.sp(11), color: _inkLight),
                ),
              ],

              // Employee name — its own row, aligned to the right end
              SizedBox(height: r.h(8)),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(
                    Icons.person_rounded,
                    size: r.sp(11),
                    color: _inkLighter,
                  ),
                  SizedBox(width: r.w(4)),
                  Text(
                    staff,
                    style: TextStyle(fontSize: r.sp(10.5), color: _inkLight),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ],
          ),
        ),

        // Call type — badge anchored to the top-right corner, inside the card
        if (callType.isNotEmpty)
          Positioned(
            top: r.h(10),
            right: r.w(10),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: r.p(8),
                vertical: r.h(3),
              ),
              decoration: BoxDecoration(
                color: _accentSoft,
                borderRadius: BorderRadius.circular(r.p(6)),
                border: Border.all(color: _accent.withOpacity(0.25)),
              ),
              child: Text(
                callType,
                style: TextStyle(
                  fontSize: r.sp(10),
                  fontWeight: FontWeight.w600,
                  color: _accent,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ── Message content helpers ────────────────────────────────────────────────

  /// Returns the message body to pre-fill in SMS/WhatsApp.
  /// - null + null  → returns null (no pre-fill)
  /// - one present  → returns it directly
  /// - both present → shows a picker dialog and returns the chosen one (or null if dismissed)
  Future<String?> _resolveMessageBody(
    BuildContext ctx,
    String? subsBody,
    String? pkgBody,
    Responsive r,
  ) async {
    if (subsBody == null && pkgBody == null) return null;
    if (subsBody != null && pkgBody == null) return subsBody;
    if (pkgBody != null && subsBody == null) return pkgBody;
    return showDialog<String>(
      context: ctx,
      builder:
          (dCtx) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(r.p(16)),
            ),
            backgroundColor: _white,
            insetPadding: EdgeInsets.symmetric(
              horizontal: r.p(28),
              vertical: r.h(60),
            ),
            child: Padding(
              padding: EdgeInsets.all(r.p(20)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Select Message',
                    style: TextStyle(
                      fontSize: r.sp(15),
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  SizedBox(height: r.h(4)),
                  Text(
                    'Choose which message to send',
                    style: TextStyle(fontSize: r.sp(12), color: _inkLight),
                  ),
                  SizedBox(height: r.h(16)),
                  _msgPickerOption(
                    dCtx: dCtx,
                    label: 'Subscription',
                    icon: Icons.subscriptions_rounded,
                    color: _danger,
                    body: subsBody!,
                    r: r,
                  ),
                  SizedBox(height: r.h(10)),
                  _msgPickerOption(
                    dCtx: dCtx,
                    label: 'Package',
                    icon: Icons.inventory_2_rounded,
                    color: _warning,
                    body: pkgBody!,
                    r: r,
                  ),
                  SizedBox(height: r.h(16)),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(dCtx, null),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _inkLight,
                        side: BorderSide(color: _border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(r.p(10)),
                        ),
                        padding: EdgeInsets.symmetric(vertical: r.h(10)),
                      ),
                      child: Text(
                        'Cancel',
                        style: TextStyle(fontSize: r.sp(13)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
  }

  Widget _msgPickerOption({
    required BuildContext dCtx,
    required String label,
    required IconData icon,
    required Color color,
    required String body,
    required Responsive r,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(r.p(10)),
      onTap: () => Navigator.pop(dCtx, body),
      child: Container(
        padding: EdgeInsets.all(r.p(12)),
        decoration: BoxDecoration(
          color: color.withOpacity(0.06),
          borderRadius: BorderRadius.circular(r.p(10)),
          border: Border.all(color: color.withOpacity(0.25)),
        ),
        child: Row(
          children: [
            Icon(icon, size: r.sp(18), color: color),
            SizedBox(width: r.w(10)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: r.sp(12),
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                  SizedBox(height: r.h(2)),
                  Text(
                    body,
                    style: TextStyle(
                      fontSize: r.sp(11),
                      color: _inkLight,
                      height: 1.4,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: r.sp(18),
              color: color.withOpacity(0.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBanner({
    required String label,
    required IconData icon,
    required Color color,
    required String body,
    required Responsive r,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(r.p(12)),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(r.p(10)),
        border: Border.all(color: color.withOpacity(0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.all(r.p(6)),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(r.p(7)),
            ),
            child: Icon(icon, size: r.sp(14), color: color),
          ),
          SizedBox(width: r.w(10)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: r.sp(11),
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                SizedBox(height: r.h(2)),
                Text(
                  body,
                  style: TextStyle(
                    fontSize: r.sp(12),
                    color: _ink,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Action helpers ─────────────────────────────────────────────────────────

  Future<void> _makeCall(String mobile) async {
    try {
      final uri = Uri.parse('tel:$mobile');
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        if (mounted) _showSnack('Could not open dialer', isError: true);
      }
    } catch (_) {
      if (mounted) _showSnack('Could not open dialer', isError: true);
    }
  }

  Future<void> _openWhatsApp(String mobile, {String? body}) async {
    try {
      final cleaned = mobile.replaceAll(RegExp(r'\D'), '');
      final encoded = body != null ? Uri.encodeComponent(body) : '';
      final nativeUri = Uri.parse(
        body != null
            ? 'whatsapp://send?phone=91$cleaned&text=$encoded'
            : 'whatsapp://send?phone=91$cleaned',
      );
      if (await canLaunchUrl(nativeUri)) {
        await launchUrl(nativeUri, mode: LaunchMode.externalApplication);
        return;
      }
      final webUri = Uri.parse(
        body != null
            ? 'https://wa.me/91$cleaned?text=$encoded'
            : 'https://wa.me/91$cleaned',
      );
      if (await canLaunchUrl(webUri)) {
        await launchUrl(webUri, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) _showSnack('Could not open WhatsApp', isError: true);
      }
    } catch (_) {
      if (mounted) _showSnack('Could not open WhatsApp', isError: true);
    }
  }

  Future<void> _sendSms(String mobile, {String? body}) async {
    try {
      final uri =
          body != null
              ? Uri(
                scheme: 'sms',
                path: mobile,
                queryParameters: {'body': body},
              )
              : Uri.parse('sms:$mobile');
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        if (mounted) _showSnack('Could not open SMS', isError: true);
      }
    } catch (_) {
      if (mounted) _showSnack('Could not open SMS', isError: true);
    }
  }

  // ── Screen UI ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (widget.sheetOnly) {
      return const Scaffold(
        backgroundColor: Colors.transparent,
        body: SizedBox.shrink(),
      );
    }
    final r = Responsive(context);
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _white,
        elevation: 0,
        scrolledUnderElevation: 1,
        shadowColor: _border,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: _ink),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.userName.isEmpty ? 'Call log' : widget.userName,
          style: TextStyle(
            fontSize: r.sp(17),
            fontWeight: FontWeight.w800,
            color: _ink,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          Padding(
            padding: EdgeInsets.only(right: r.p(12)),
            child: TextButton.icon(
              onPressed: _showCallLogSheet,
              icon: Icon(Icons.add_call, size: r.sp(18), color: _accent),
              label: Text(
                'Add',
                style: TextStyle(
                  fontSize: r.sp(13.5),
                  fontWeight: FontWeight.w700,
                  color: _accent,
                ),
              ),
              style: TextButton.styleFrom(
                backgroundColor: _accentSoft,
                padding: EdgeInsets.symmetric(
                  horizontal: r.p(12),
                  vertical: r.h(6),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(r.p(10)),
                ),
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _border),
        ),
      ),
      body: Column(
        children: [_buildUserInfoBar(r), Expanded(child: _buildBody(r))],
      ),
    );
  }

  Widget _buildUserInfoBar(Responsive r) => Container(
    margin: EdgeInsets.fromLTRB(r.p(14), r.h(12), r.p(14), r.h(4)),
    padding: EdgeInsets.all(r.p(14)),
    decoration: BoxDecoration(
      color: _white,
      borderRadius: BorderRadius.circular(r.p(14)),
      border: Border.all(color: _border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: r.w(42),
              height: r.w(42),
              decoration: BoxDecoration(
                color: _warning.withOpacity(0.1),
                borderRadius: BorderRadius.circular(r.p(12)),
              ),
              child: Icon(Icons.support_agent_rounded, color: _warning),
            ),
            SizedBox(width: r.w(12)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.userId,
                    style: TextStyle(fontSize: r.sp(11), color: _inkLight),
                  ),
                  Text(
                    widget.mobileNumber,
                    style: TextStyle(
                      fontSize: r.sp(13),
                      fontWeight: FontWeight.w600,
                      color: _ink,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '$_callLogsCount call log${_callLogsCount == 1 ? '' : 's'}',
              style: TextStyle(
                fontSize: r.sp(11.5),
                fontWeight: FontWeight.w600,
                color: _inkLight,
              ),
            ),
          ],
        ),
        SizedBox(height: r.h(12)),
        Row(
          children: [
            Expanded(
              child: _quickActionButton(
                icon: Icons.phone_rounded,
                label: 'Call',
                color: _success,
                onTap: () => _makeCall(widget.mobileNumber),
                r: r,
              ),
            ),
            SizedBox(width: r.w(8)),
            Expanded(
              child: _quickActionButton(
                icon: Icons.chat_rounded,
                label: 'WhatsApp',
                color: _teal,
                onTap: () async {
                  final body = await _resolveMessageBody(
                    context,
                    _msgSubsBody,
                    _msgPkgBody,
                    r,
                  );
                  if (!mounted) return;
                  _openWhatsApp(widget.mobileNumber, body: body);
                },
                r: r,
              ),
            ),
            SizedBox(width: r.w(8)),
            Expanded(
              child: _quickActionButton(
                icon: Icons.sms_rounded,
                label: 'SMS',
                color: _accent,
                onTap: () async {
                  final body = await _resolveMessageBody(
                    context,
                    _msgSubsBody,
                    _msgPkgBody,
                    r,
                  );
                  if (!mounted) return;
                  _sendSms(widget.mobileNumber, body: body);
                },
                r: r,
              ),
            ),
          ],
        ),
        if (_msgSubsBody != null || _msgPkgBody != null) ...[
          SizedBox(height: r.h(10)),
          if (_msgSubsBody != null)
            _buildMessageBanner(
              label: 'Subscription',
              icon: Icons.subscriptions_rounded,
              color: _danger,
              body: _msgSubsBody!,
              r: r,
            ),
          if (_msgSubsBody != null && _msgPkgBody != null)
            SizedBox(height: r.h(8)),
          if (_msgPkgBody != null)
            _buildMessageBanner(
              label: 'Package',
              icon: Icons.inventory_2_rounded,
              color: _warning,
              body: _msgPkgBody!,
              r: r,
            ),
        ],
      ],
    ),
  );

  Widget _quickActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    required Responsive r,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: r.h(9)),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(r.p(10)),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: r.sp(15), color: color),
            SizedBox(width: r.w(5)),
            Text(
              label,
              style: TextStyle(
                fontSize: r.sp(12),
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(Responsive r) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _accent));
    }
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(r.p(32)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: TextStyle(color: _inkLight, fontSize: r.sp(13)),
              ),
              SizedBox(height: r.h(14)),
              ElevatedButton(
                onPressed: _loadCallLogs,
                style: ElevatedButton.styleFrom(backgroundColor: _accent),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (_logs.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.history_rounded, size: r.sp(40), color: _inkLighter),
            SizedBox(height: r.h(10)),
            Text(
              'No call history yet',
              style: TextStyle(color: _inkLight, fontSize: r.sp(13.5)),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(r.p(14), r.h(10), r.p(14), r.h(90)),
      itemCount: _logs.length,
      itemBuilder: (_, i) => _buildCallLogHistoryCard(_logs[i], r: r),
    );
  }
}
