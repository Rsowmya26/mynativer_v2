import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/customer_model.dart';
import '../services/api_service.dart';
import 'sales_details_screen.dart';
import 'Collection/add_collection_screen.dart';
import '../mixins/page_analytics_mixin.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RESPONSIVE HELPER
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
    // Text scale uses the smaller of the two axes, clamped so it never
    // gets tiny on wide tablets or huge on small phones.
    _textScale = (_scaleW < _scaleH ? _scaleW : _scaleH).clamp(0.85, 1.30);
  }

  /// Scale a font size
  double sp(double size) => size * _textScale;

  /// Scale a horizontal dimension (padding, width, etc.)
  double w(double px) => px * _scaleW;

  /// Scale a vertical dimension (padding, height, etc.)
  double h(double px) => px * _scaleH;

  /// Uniform padding / radius (uses width scale as the reference axis)
  double p(double px) => px * _scaleW;

  /// Screen width
  double get screenWidth => _screenW;

  /// Screen height
  double get screenHeight => _screenH;
}

// ─────────────────────────────────────────────────────────────────────────────

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'CRM';

  @override
  String getAnalyticsPageName() => 'Customers';
  final ApiService _apiService = ApiService();

  // Data
  List<Map<String, dynamic>> _customers = [];
  List<Map<String, dynamic>> _clusters = [];

  // State
  bool _isLoading = true;
  String _errorMessage = '';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  // Filters
  String? _selectedClusterId;
  String? _userTypeFilter;
  String? _selectedUserRole = 'all'; // 'all' | 'customer' | 'supplier'
  bool _isActive = true;
  List<int> _selectedCustomerGroups = [];
  List<String> _selectedSubscriptionTiers = [];
  List<String> _selectedPackageTiers = [];
  String _billingType = 'all'; // 'all' | 'prepaid' | 'postpaid'
  double? _minBalance;
  double? _maxBalance;
  int? _subscriptionBalanceDays;
  int? _packageBalanceDays;

  // Pagination
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  final int _perPage = 25;

  // Selection
  bool _selectAll = false;
  Set<String> _selectedUserIds = {};

  // Search / Filter panel
  bool _isSearching = false;
  bool _filtersExpanded = false;
  final FocusNode _searchFocusNode = FocusNode();

  // Autocomplete state
  List<Map<String, dynamic>> _autocompleteResults = [];
  bool _autocompleteLoading = false;
  bool _autocompleteVisible = false;
  int _autocompleteSelectedIndex = -1;
  Timer? _autocompleteDebounce;
  bool _autocompleteItemSelected = false;

  // ── Design tokens ──────────────────────────────────────────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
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

  @override
  void initState() {
    super.initState();
    _loadClusters();
    _loadCustomers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _autocompleteDebounce?.cancel();
    super.dispose();
  }

  // ── Data fetching ──────────────────────────────────────────────────────────

  Future<void> _loadClusters() async {
    try {
      final clusters = await _apiService.getClusterList();
      if (mounted) setState(() => _clusters = clusters);
    } catch (e) {
      debugPrint('Error loading clusters: $e');
    }
  }

  Future<void> _loadCustomers({int? page}) async {
    final loadPage = page ?? _currentPage;
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
      if (page == null || page == 1) {
        _selectedUserIds.clear();
        _selectAll = false;
      }
    });

    try {
      final response = await _apiService.getAlertUserList(
        page: loadPage,
        perPage: _perPage,
        search: _searchQuery.isEmpty ? null : _searchQuery,
        clusterId: _selectedClusterId,
        isActive: _isActive,
        hasFcm:
            _userTypeFilter == 'app_installed'
                ? true
                : (_userTypeFilter == 'app_target' ? false : null),
        customerGroups:
            _selectedCustomerGroups.isEmpty ? null : _selectedCustomerGroups,
        subscriptionTiers:
            _selectedSubscriptionTiers.isEmpty
                ? null
                : _selectedSubscriptionTiers,
        packageTiers:
            _selectedPackageTiers.isEmpty ? null : _selectedPackageTiers,
        billingType: _billingType,
        minBalance: _minBalance,
        maxBalance: _maxBalance,
        userRole: _selectedUserRole,
        subscriptionBalanceDays: _subscriptionBalanceDays,
        packageBalanceDays: _packageBalanceDays,
      );

      if (!mounted) return;

      final rawData = response['data'];
      final List<Map<String, dynamic>> data;
      if (rawData is List) {
        data = rawData.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else {
        data = [];
      }

      final pagination = response['pagination'] ?? {};
      setState(() {
        _customers = data;
        _totalRecords = pagination['total_records'] ?? data.length;
        _totalPages = pagination['total_pages'] ?? 1;
        _currentPage = loadPage;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  void _applyFilters() => _loadCustomers(page: 1);

  void _resetFilters() {
    setState(() {
      _selectedClusterId = null;
      _userTypeFilter = null;
      _selectedUserRole = 'all';
      _isActive = true;
      _selectedCustomerGroups = [];
      _selectedSubscriptionTiers = [];
      _selectedPackageTiers = [];
      _billingType = 'all';
      _minBalance = null;
      _maxBalance = null;
      _subscriptionBalanceDays = null;
      _packageBalanceDays = null;
      _searchQuery = '';
      _searchController.clear();
      _autocompleteResults = [];
      _autocompleteVisible = false;
      _autocompleteItemSelected = false;
      _autocompleteSelectedIndex = -1;
    });
    _loadCustomers(page: 1);
  }

  /// A customer can only receive a notification if the backend marks them
  /// as valid via `is_valid`. If `is_valid` is false, there's nothing to
  /// send to, so they should never be selectable in the alert list.
  bool _isNotifiable(Map<String, dynamic> customer) {
    return customer['is_valid'] == true;
  }

  List<Map<String, dynamic>> get _selectableCustomers =>
      _customers.where(_isNotifiable).toList();

  void _toggleSelectAll(bool? value) {
    setState(() {
      _selectAll = value ?? false;
      if (_selectAll) {
        _selectedUserIds =
            _selectableCustomers.map((c) => c['user_id'].toString()).toSet();
      } else {
        _selectedUserIds.clear();
      }
    });
  }

  void _toggleCustomerSelection(String userId) {
    final customer = _customers.firstWhere(
      (c) => c['user_id'].toString() == userId,
      orElse: () => {},
    );
    if (customer.isEmpty || !_isNotifiable(customer)) return;

    setState(() {
      if (_selectedUserIds.contains(userId)) {
        _selectedUserIds.remove(userId);
      } else {
        _selectedUserIds.add(userId);
      }
      final selectable = _selectableCustomers;
      _selectAll =
          selectable.isNotEmpty &&
          selectable.every(
            (c) => _selectedUserIds.contains(c['user_id'].toString()),
          );
    });
  }

  Future<void> _sendNotification() async {
    if (_selectedUserIds.isEmpty) {
      _showSnack('Please select at least one customer', isError: true);
      return;
    }

    // Show confirmation dialog
    final confirmed = await _showSendConfirmationDialog(
      _selectedUserIds.length,
    );
    if (confirmed != true) return;

    final prefs = SharedPreferencesAsync();
    final employeeId = await prefs.getString('employee_id') ?? '';
    final employeeName = await prefs.getString('employee_name') ?? 'Admin';

    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final response = await _apiService.sendUserAlertNotification(
        userIds: _selectedUserIds.toList(),
        sentById: employeeId,
        sentByName: employeeName,
      );

      if (!mounted) return;

      if (response['error'] == false) {
        final summary = response['summary'] ?? {};
        _showSnack(
          '✅ Sent! FCM: ${summary['fcm_sent']} | Email: ${summary['email_sent']}',
          isError: false,
        );
        setState(() {
          _selectedUserIds.clear();
          _selectAll = false;
        });
        // Refresh list so today_notification_count updates immediately
        await _loadCustomers(page: _currentPage);
      } else {
        throw Exception(response['message'] ?? 'Failed to send');
      }
    } catch (e) {
      if (mounted) _showSnack('Error: ${e.toString()}', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<bool?> _showSendConfirmationDialog(int count) {
    final r = Responsive(context);
    return showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder:
          (ctx) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(r.p(20)),
            ),
            backgroundColor: _white,
            insetPadding: EdgeInsets.symmetric(
              horizontal: r.p(24),
              vertical: r.h(40),
            ),
            child: Padding(
              padding: EdgeInsets.all(r.p(24)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // ── Icon ──
                  Container(
                    padding: EdgeInsets.all(r.p(16)),
                    decoration: BoxDecoration(
                      color: _accent.withOpacity(0.10),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.rocket_launch_rounded,
                      color: _accent,
                      size: r.sp(28),
                    ),
                  ),
                  SizedBox(height: r.h(16)),

                  // ── Title ──
                  Text(
                    'Send Notification?',
                    style: TextStyle(
                      fontSize: r.sp(17),
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: r.h(10)),

                  // ── Message ──
                  Text(
                    'You are about to send a notification to $count customer${count == 1 ? '' : 's'}. Are you sure?',
                    style: TextStyle(
                      fontSize: r.sp(13),
                      color: _inkLight,
                      height: 1.5,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: r.h(24)),

                  // ── Buttons ──
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _inkLight,
                            side: BorderSide(color: _border),
                            padding: EdgeInsets.symmetric(vertical: r.h(12)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(r.p(12)),
                            ),
                          ),
                          child: Text(
                            'Cancel',
                            style: TextStyle(
                              fontSize: r.sp(14),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: r.w(12)),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => Navigator.pop(ctx, true),
                          icon: Icon(
                            Icons.rocket_launch_rounded,
                            size: r.sp(16),
                          ),
                          label: Text(
                            'Send',
                            style: TextStyle(
                              fontSize: r.sp(14),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _accent,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: EdgeInsets.symmetric(vertical: r.h(12)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(r.p(12)),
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

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    // CHANGE: use r.p() for margin so snackbar is spaced correctly on all sizes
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

  // ── Call-log modal ─────────────────────────────────────────────────────────

  Future<void> _showCallLogSheet(Map<String, dynamic> customer) async {
    final userId = customer['user_id']?.toString() ?? '';
    final userName = (customer['user_name'] ?? '-').toString();
    final mobileNumber = customer['mobile_number']?.toString() ?? '';
    final closingBalance = (customer['closing_balance'] ?? 0).toDouble();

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
    ];
    String callStatus = 'Completed';
    String duration = '';
    bool showOtherDur = false;
    List<String> behaviours = [];
    List<String> quickOpts = [];
    bool isSubmitting = false;
    bool historyLoading = true;
    List<Map<String, dynamic>> callLogs = [];
    int callLogsCount = 0;
    String historyError = '';
    // message_content from API
    String? msgSubsBody;
    String? msgPkgBody;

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
              // CHANGE: get Responsive inside the builder so it re-evaluates on
              // orientation / size changes.
              final r = Responsive(ctx);

              if (historyLoading && userId.isNotEmpty) {
                historyLoading = false;
                Future.microtask(() async {
                  try {
                    final res = await _apiService.getCallLogs(userId);
                    if (!ctx.mounted) return;
                    setSheet(() {
                      callLogs = List<Map<String, dynamic>>.from(
                        (res['call_logs'] ?? []).map(
                          (e) => Map<String, dynamic>.from(e as Map),
                        ),
                      );
                      callLogsCount = (res['call_logs_count'] ?? 0) as int;
                      // Parse message_content
                      final mc = res['message_content'];
                      if (mc is Map) {
                        final subs = mc['subscription'];
                        final pkg = mc['package'];
                        msgSubsBody =
                            (subs is Map) ? subs['detail']?.toString() : null;
                        msgPkgBody =
                            (pkg is Map) ? pkg['detail']?.toString() : null;
                      }
                    });
                  } catch (e) {
                    if (!ctx.mounted) return;
                    setSheet(() => historyError = e.toString());
                  }
                });
              }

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
                    'call_type': callType ?? '',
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
                    final r2 = await _apiService.getCallLogs(userId);
                    if (ctx.mounted) {
                      setSheet(() {
                        callLogs = List<Map<String, dynamic>>.from(
                          (r2['call_logs'] ?? []).map(
                            (e) => Map<String, dynamic>.from(e as Map),
                          ),
                        );
                        callLogsCount = (r2['call_logs_count'] ?? 0) as int;
                        final mc2 = r2['message_content'];
                        if (mc2 is Map) {
                          final subs = mc2['subscription'];
                          final pkg = mc2['package'];
                          msgSubsBody =
                              (subs is Map) ? subs['detail']?.toString() : null;
                          msgPkgBody =
                              (pkg is Map) ? pkg['detail']?.toString() : null;
                        }
                      });
                    }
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

              // CHANGE: use fraction of screen height so the sheet is always
              // 92 % of the actual screen (works on small and large phones).
              return Container(
                height: r.screenHeight * 0.92,
                decoration: BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(r.p(24)),
                  ),
                ),
                // CHANGE: wrap the whole sheet content in SafeArea so the bottom
                // nav-bar / home indicator does not overlap the Save button.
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
                            // Phone icon — tap to call
                            GestureDetector(
                              onTap: () => _makeCall(mobileNumber),
                              child: Container(
                                padding: EdgeInsets.all(r.p(8)),
                                decoration: BoxDecoration(
                                  color: _success.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(r.p(10)),
                                  border: Border.all(
                                    color: _success.withOpacity(0.35),
                                  ),
                                ),
                                child: Icon(
                                  Icons.phone_rounded,
                                  color: _success,
                                  size: r.sp(18),
                                ),
                              ),
                            ),
                            SizedBox(width: r.w(12)),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    userName,
                                    style: TextStyle(
                                      fontSize: r.sp(15),
                                      fontWeight: FontWeight.w700,
                                      color: _ink,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    mobileNumber,
                                    style: TextStyle(
                                      fontSize: r.sp(12),
                                      color: _inkLight,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // WhatsApp — image has its own background, clip to rounded rect
                            GestureDetector(
                              onTap: () async {
                                final body = await _resolveMessageBody(
                                  ctx,
                                  msgSubsBody,
                                  msgPkgBody,
                                  r,
                                );
                                if (!ctx.mounted) return;
                                _openWhatsApp(mobileNumber, body: body);
                              },
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(r.p(10)),
                                child: Image.asset(
                                  'assets/whatsapp/whatsapp.jpg',
                                  width: r.sp(40),
                                  height: r.sp(40),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            SizedBox(width: r.w(6)),
                            GestureDetector(
                              onTap: () async {
                                final body = await _resolveMessageBody(
                                  ctx,
                                  msgSubsBody,
                                  msgPkgBody,
                                  r,
                                );
                                if (!ctx.mounted) return;
                                _sendSms(mobileNumber, body: body);
                              },
                              child: Container(
                                padding: EdgeInsets.all(r.p(7)),
                                decoration: BoxDecoration(
                                  color: _accentSoft,
                                  borderRadius: BorderRadius.circular(r.p(10)),
                                  border: Border.all(
                                    color: _accent.withOpacity(0.3),
                                  ),
                                ),
                                child: Icon(
                                  Icons.sms_rounded,
                                  size: r.sp(20),
                                  color: _accent,
                                ),
                              ),
                            ),
                            SizedBox(width: r.w(4)),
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

                      // ── Message content banner ──
                      if (msgSubsBody != null || msgPkgBody != null)
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            r.p(16),
                            0,
                            r.p(16),
                            r.h(10),
                          ),
                          child: Column(
                            children: [
                              if (msgSubsBody != null)
                                _buildMessageBanner(
                                  label: 'Subscription',
                                  icon: Icons.subscriptions_rounded,
                                  color: _danger,
                                  body: msgSubsBody!,
                                  r: r,
                                ),
                              if (msgSubsBody != null && msgPkgBody != null)
                                SizedBox(height: r.h(8)),
                              if (msgPkgBody != null)
                                _buildMessageBanner(
                                  label: 'Package',
                                  icon: Icons.inventory_2_rounded,
                                  color: _warning,
                                  body: msgPkgBody!,
                                  r: r,
                                ),
                            ],
                          ),
                        ),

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

                                  // Interaction type + Call type — same height via IntrinsicHeight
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
                                  // CHANGE: Wrap instead of Row so chips wrap on
                                  // narrow screens.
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
                                    // CHANGE: use constraints instead of fixed
                                    // width so it scales with the screen.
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
                                                  if (sel)
                                                    behaviours.remove(b['val']);
                                                  else
                                                    behaviours.add(b['val']!);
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
                                                    if (sel)
                                                      quickOpts.remove(
                                                        q['val'],
                                                      );
                                                    else
                                                      quickOpts.add(q['val']!);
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

                            SizedBox(height: r.h(20)),

                            // Call history
                            Row(
                              children: [
                                Icon(
                                  Icons.history_rounded,
                                  size: r.sp(15),
                                  color: _inkLight,
                                ),
                                SizedBox(width: r.w(6)),
                                Flexible(
                                  child: Text(
                                    'Call History ($callLogsCount records)',
                                    style: TextStyle(
                                      fontSize: r.sp(13),
                                      fontWeight: FontWeight.w700,
                                      color: _ink,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: r.h(10)),

                            if (callLogs.isEmpty && !historyLoading)
                              Container(
                                padding: EdgeInsets.all(r.p(20)),
                                decoration: BoxDecoration(
                                  color: _surface,
                                  borderRadius: BorderRadius.circular(r.p(12)),
                                  border: Border.all(color: _border),
                                ),
                                child: Center(
                                  child: Text(
                                    'No call log records found',
                                    style: TextStyle(
                                      fontSize: r.sp(13),
                                      color: _inkLighter,
                                    ),
                                  ),
                                ),
                              )
                            else if (historyLoading)
                              Center(
                                child: Padding(
                                  padding: EdgeInsets.all(r.p(24)),
                                  child: const CircularProgressIndicator(
                                    color: _accent,
                                  ),
                                ),
                              )
                            else
                              ...callLogs.map(
                                (log) => _buildCallLogHistoryCard(log, r: r),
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
    final callType = log['call_type']?.toString() ?? '';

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

    return Container(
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
          // Top row – CHANGE: wraps on narrow screens
          Wrap(
            spacing: r.w(6),
            runSpacing: r.h(4),
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                formattedDate,
                style: TextStyle(
                  fontSize: r.sp(11),
                  fontWeight: FontWeight.w600,
                  color: _ink,
                ),
              ),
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.person_rounded,
                    size: r.sp(11),
                    color: _inkLighter,
                  ),
                  SizedBox(width: r.w(2)),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: r.w(80)),
                    child: Text(
                      staff,
                      style: TextStyle(fontSize: r.sp(10), color: _inkLight),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              if (formattedFollowUp != '-')
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.event_rounded, size: r.sp(11), color: _accent),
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
          if (callType.isNotEmpty) ...[
            SizedBox(height: r.h(6)),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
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
              ],
            ),
          ],
        ],
      ),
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
    // Both present — ask user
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
      // Try native scheme first (opens WhatsApp app directly on mobile)
      final nativeUri = Uri.parse(
        body != null
            ? 'whatsapp://send?phone=91$cleaned&text=$encoded'
            : 'whatsapp://send?phone=91$cleaned',
      );
      if (await canLaunchUrl(nativeUri)) {
        await launchUrl(nativeUri, mode: LaunchMode.externalApplication);
        return;
      }
      // Fallback to wa.me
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

  // ── Indian number format ───────────────────────────────────────────────────

  String _formatIndian(double value, {bool showDecimal = false}) {
    final isNegative = value < 0;
    final abs = value.abs();
    final intPart = abs.toInt();
    final decPart =
        showDecimal ? (abs - intPart).toStringAsFixed(2).substring(1) : '';

    final s = intPart.toString();
    String result;
    if (s.length <= 3) {
      result = s;
    } else {
      final last3 = s.substring(s.length - 3);
      final rest = s.substring(0, s.length - 3);
      final buf = StringBuffer();
      for (int i = 0; i < rest.length; i++) {
        if (i > 0 && (rest.length - i) % 2 == 0) buf.write(',');
        buf.write(rest[i]);
      }
      result = '${buf.toString()},$last3';
    }
    return '${isNegative ? '-' : ''}₹$result$decPart';
  }

  // ── Filter bottom sheet ────────────────────────────────────────────────────

  void _showFilterDialog() async {
    String? tempClusterId = _selectedClusterId;
    String? tempUserType = _userTypeFilter;
    String? tempUserRole = _selectedUserRole ?? 'all';
    bool tempIsActive = _isActive;
    List<int> tempGroups = List.from(_selectedCustomerGroups);
    List<String> tempSubTiers = List.from(_selectedSubscriptionTiers);
    List<String> tempPkgTiers = List.from(_selectedPackageTiers);
    String tempBillingType = _billingType;
    final minCtrl = TextEditingController(
      text: _minBalance != null ? _minBalance!.toStringAsFixed(0) : '',
    );
    final maxCtrl = TextEditingController(
      text: _maxBalance != null ? _maxBalance!.toStringAsFixed(0) : '',
    );
    final subBalanceDaysCtrl = TextEditingController(
      text:
          _subscriptionBalanceDays != null
              ? _subscriptionBalanceDays.toString()
              : '',
    );
    final pkgBalanceDaysCtrl = TextEditingController(
      text: _packageBalanceDays != null ? _packageBalanceDays.toString() : '',
    );

    // Subscription tier options from API
    final subTierOptions = <Map<String, String>>[
      {'value': 'safe', 'label': 'Safe'},
      {'value': 'warning', 'label': 'Warning'},
      {'value': 'critical', 'label': 'Critical'},
      {'value': 'pre_stop', 'label': 'Pre Stop'},
      {'value': 'post_stop', 'label': 'Post Stop'},
      {'value': 'normal', 'label': 'Normal'},
      {'value': 'healthy', 'label': 'Healthy'},
      {'value': 'lapsed', 'label': 'Lapsed'},
    ];
    final pkgTierOptions = <Map<String, String>>[
      {'value': 'pkg_safe', 'label': 'Safe'},
      {'value': 'pkg_warning', 'label': 'Warning'},
      {'value': 'pkg_critical', 'label': 'Critical'},
      {'value': 'pkg_expired', 'label': 'Expired'},
      {'value': 'pkg_lapsed', 'label': 'Lapsed'},
      {'value': 'pkg_normal', 'label': 'Normal'},
      {'value': 'pkg_healthy', 'label': 'Healthy'},
      {'value': 'pkg_churned', 'label': 'Churned'},
    ];

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (context) => StatefulBuilder(
            builder: (context, setModalState) {
              final r = Responsive(context);
              return Container(
                height: r.screenHeight * 0.92,
                decoration: BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(r.p(20)),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    children: [
                      // ── drag handle ──
                      Container(
                        margin: EdgeInsets.only(top: r.h(10)),
                        width: r.w(36),
                        height: r.h(4),
                        decoration: BoxDecoration(
                          color: _border,
                          borderRadius: BorderRadius.circular(r.p(2)),
                        ),
                      ),
                      // ── header ──
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          r.p(16),
                          r.h(10),
                          r.p(16),
                          0,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.tune_rounded,
                              color: _accent,
                              size: r.sp(18),
                            ),
                            SizedBox(width: r.w(8)),
                            Text(
                              'Filters',
                              style: TextStyle(
                                fontSize: r.sp(16),
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed:
                                  () => setModalState(() {
                                    tempClusterId = null;
                                    tempUserType = null;
                                    tempUserRole = 'all';
                                    tempIsActive = true;
                                    tempGroups = [];
                                    tempSubTiers = [];
                                    tempPkgTiers = [];
                                    tempBillingType = 'all';
                                    minCtrl.clear();
                                    maxCtrl.clear();
                                    subBalanceDaysCtrl.clear();
                                    pkgBalanceDaysCtrl.clear();
                                  }),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.symmetric(
                                  horizontal: r.p(10),
                                  vertical: r.h(6),
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                'Reset',
                                style: TextStyle(
                                  color: _inkLight,
                                  fontSize: r.sp(12),
                                ),
                              ),
                            ),
                            SizedBox(width: r.w(6)),
                            ElevatedButton(
                              onPressed: () {
                                setState(() {
                                  _selectedClusterId = tempClusterId;
                                  _userTypeFilter = tempUserType;
                                  _selectedUserRole = tempUserRole;
                                  _isActive = tempIsActive;
                                  _selectedCustomerGroups = tempGroups;
                                  _selectedSubscriptionTiers = tempSubTiers;
                                  _selectedPackageTiers = tempPkgTiers;
                                  _billingType = tempBillingType;
                                  _minBalance =
                                      minCtrl.text.isNotEmpty
                                          ? double.tryParse(minCtrl.text)
                                          : null;
                                  _maxBalance =
                                      maxCtrl.text.isNotEmpty
                                          ? double.tryParse(maxCtrl.text)
                                          : null;
                                  _subscriptionBalanceDays =
                                      subBalanceDaysCtrl.text.isNotEmpty
                                          ? int.tryParse(
                                            subBalanceDaysCtrl.text,
                                          )
                                          : null;
                                  _packageBalanceDays =
                                      pkgBalanceDaysCtrl.text.isNotEmpty
                                          ? int.tryParse(
                                            pkgBalanceDaysCtrl.text,
                                          )
                                          : null;
                                });
                                _applyFilters();
                                Navigator.pop(context);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _accent,
                                foregroundColor: _white,
                                elevation: 0,
                                padding: EdgeInsets.symmetric(
                                  horizontal: r.p(16),
                                  vertical: r.h(8),
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(r.p(10)),
                                ),
                              ),
                              child: Text(
                                'Apply',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: r.sp(12),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: r.h(6)),
                      Divider(color: _border, height: 1),
                      Expanded(
                        child: ListView(
                          padding: EdgeInsets.symmetric(
                            horizontal: r.p(16),
                            vertical: r.h(12),
                          ),
                          children: [
                            // ── Status ──
                            _buildCompactSection(
                              title: 'Status',
                              icon: Icons.circle_outlined,
                              iconColor: _success,
                              r: r,
                              child: Wrap(
                                spacing: r.w(8),
                                runSpacing: r.h(6),
                                children: [
                                  _buildCompactChip(
                                    label: 'Active',
                                    isSelected: tempIsActive,
                                    color: _success,
                                    r: r,
                                    onTap:
                                        () => setModalState(
                                          () => tempIsActive = true,
                                        ),
                                  ),
                                  _buildCompactChip(
                                    label: 'Inactive',
                                    isSelected: !tempIsActive,
                                    color: _danger,
                                    r: r,
                                    onTap:
                                        () => setModalState(
                                          () => tempIsActive = false,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: r.h(14)),

                            // ── User Role ──
                            _buildCompactSection(
                              title: 'User Role',
                              icon: Icons.badge_rounded,
                              iconColor: _accentDeep,
                              r: r,
                              child: Wrap(
                                spacing: r.w(8),
                                runSpacing: r.h(6),
                                children: [
                                  _buildCompactChip(
                                    label: 'All',
                                    isSelected: tempUserRole == 'all',
                                    color: _accentDeep,
                                    r: r,
                                    onTap:
                                        () => setModalState(
                                          () => tempUserRole = 'all',
                                        ),
                                  ),
                                  _buildCompactChip(
                                    label: 'Customer',
                                    isSelected: tempUserRole == 'customer',
                                    color: _accent,
                                    r: r,
                                    onTap:
                                        () => setModalState(
                                          () => tempUserRole = 'customer',
                                        ),
                                  ),
                                  _buildCompactChip(
                                    label: 'Supplier',
                                    isSelected: tempUserRole == 'supplier',
                                    color: _warning,
                                    r: r,
                                    onTap:
                                        () => setModalState(
                                          () => tempUserRole = 'supplier',
                                        ),
                                  ),
                                ],
                              ),
                            ),

                            // ── App Users ──
                            _buildCompactSection(
                              title: 'App Users',
                              icon: Icons.phone_android_rounded,
                              iconColor: _accent,
                              r: r,
                              child: Wrap(
                                spacing: r.w(8),
                                runSpacing: r.h(6),
                                children: [
                                  _buildCompactChip(
                                    label: 'All',
                                    isSelected: tempUserType == null,
                                    color: _accent,
                                    r: r,
                                    onTap:
                                        () => setModalState(
                                          () => tempUserType = null,
                                        ),
                                  ),
                                  _buildCompactChip(
                                    label: 'App Installed',
                                    isSelected: tempUserType == 'app_installed',
                                    color: _success,
                                    r: r,
                                    onTap:
                                        () => setModalState(
                                          () => tempUserType = 'app_installed',
                                        ),
                                  ),
                                  _buildCompactChip(
                                    label: 'App Target',
                                    isSelected: tempUserType == 'app_target',
                                    color: _warning,
                                    r: r,
                                    onTap:
                                        () => setModalState(
                                          () => tempUserType = 'app_target',
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: r.h(14)),

                            // ── Customer Group ──
                            _buildCompactSection(
                              title: 'Customer Group',
                              icon: Icons.workspace_premium_rounded,
                              iconColor: _purple,
                              r: r,
                              child: Wrap(
                                spacing: r.w(8),
                                runSpacing: r.h(6),
                                children: [
                                  _buildCompactChip(
                                    label: 'Premium',
                                    isSelected: tempGroups.contains(1),
                                    color: _success,
                                    r: r,
                                    onTap:
                                        () => setModalState(
                                          () =>
                                              tempGroups.contains(1)
                                                  ? tempGroups.remove(1)
                                                  : tempGroups.add(1),
                                        ),
                                  ),
                                  _buildCompactChip(
                                    label: 'Elite',
                                    isSelected: tempGroups.contains(2),
                                    color: _warning,
                                    r: r,
                                    onTap:
                                        () => setModalState(
                                          () =>
                                              tempGroups.contains(2)
                                                  ? tempGroups.remove(2)
                                                  : tempGroups.add(2),
                                        ),
                                  ),
                                  _buildCompactChip(
                                    label: 'Starter',
                                    isSelected: tempGroups.contains(3),
                                    color: _teal,
                                    r: r,
                                    onTap:
                                        () => setModalState(
                                          () =>
                                              tempGroups.contains(3)
                                                  ? tempGroups.remove(3)
                                                  : tempGroups.add(3),
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: r.h(14)),

                            // ── Cluster ──
                            _buildCompactSection(
                              title: 'Cluster',
                              icon: Icons.location_on_rounded,
                              iconColor: _teal,
                              r: r,
                              child:
                                  _clusters.isEmpty
                                      ? Text(
                                        'Loading clusters…',
                                        style: TextStyle(
                                          fontSize: r.sp(11),
                                          color: _inkLight,
                                        ),
                                      )
                                      : Wrap(
                                        spacing: r.w(8),
                                        runSpacing: r.h(6),
                                        children: [
                                          _buildCompactChip(
                                            label: 'All',
                                            isSelected: tempClusterId == null,
                                            color: _accent,
                                            r: r,
                                            onTap:
                                                () => setModalState(
                                                  () => tempClusterId = null,
                                                ),
                                          ),
                                          ..._clusters.map(
                                            (c) => _buildCompactChip(
                                              label: c['name'] ?? '',
                                              isSelected:
                                                  tempClusterId == c['id'],
                                              color: _teal,
                                              r: r,
                                              onTap:
                                                  () => setModalState(
                                                    () =>
                                                        tempClusterId = c['id'],
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                            ),
                            SizedBox(height: r.h(14)),

                            // ── Subscription Tier ──
                            _buildCompactSection(
                              title: 'Subscription Tier',
                              icon: Icons.subscriptions_rounded,
                              iconColor: _accentDeep,
                              r: r,
                              child: Wrap(
                                spacing: r.w(8),
                                runSpacing: r.h(6),
                                children:
                                    subTierOptions
                                        .map(
                                          (t) => _buildCompactChip(
                                            label: t['label']!,
                                            isSelected: tempSubTiers.contains(
                                              t['value'],
                                            ),
                                            color: _accentDeep,
                                            r: r,
                                            onTap:
                                                () => setModalState(
                                                  () =>
                                                      tempSubTiers.contains(
                                                            t['value'],
                                                          )
                                                          ? tempSubTiers.remove(
                                                            t['value'],
                                                          )
                                                          : tempSubTiers.add(
                                                            t['value']!,
                                                          ),
                                                ),
                                          ),
                                        )
                                        .toList(),
                              ),
                            ),
                            SizedBox(height: r.h(14)),

                            // ── Package Tier ──
                            _buildCompactSection(
                              title: 'Package Tier',
                              icon: Icons.inventory_2_rounded,
                              iconColor: _purple,
                              r: r,
                              child: Wrap(
                                spacing: r.w(8),
                                runSpacing: r.h(6),
                                children:
                                    pkgTierOptions
                                        .map(
                                          (t) => _buildCompactChip(
                                            label: t['label']!,
                                            isSelected: tempPkgTiers.contains(
                                              t['value'],
                                            ),
                                            color: _purple,
                                            r: r,
                                            onTap:
                                                () => setModalState(
                                                  () =>
                                                      tempPkgTiers.contains(
                                                            t['value'],
                                                          )
                                                          ? tempPkgTiers.remove(
                                                            t['value'],
                                                          )
                                                          : tempPkgTiers.add(
                                                            t['value']!,
                                                          ),
                                                ),
                                          ),
                                        )
                                        .toList(),
                              ),
                            ),
                            SizedBox(height: r.h(14)),

                            // ── Billing Type ──
                            _buildCompactSection(
                              title: 'Billing Type',
                              icon: Icons.receipt_long_rounded,
                              iconColor: _teal,
                              r: r,
                              child: Wrap(
                                spacing: r.w(8),
                                runSpacing: r.h(6),
                                children: [
                                  _buildCompactChip(
                                    label: 'All',
                                    isSelected: tempBillingType == 'all',
                                    color: _teal,
                                    r: r,
                                    onTap:
                                        () => setModalState(
                                          () => tempBillingType = 'all',
                                        ),
                                  ),
                                  _buildCompactChip(
                                    label: 'Prepaid',
                                    isSelected: tempBillingType == 'prepaid',
                                    color: _teal,
                                    r: r,
                                    onTap:
                                        () => setModalState(
                                          () => tempBillingType = 'prepaid',
                                        ),
                                  ),
                                  _buildCompactChip(
                                    label: 'Postpaid',
                                    isSelected: tempBillingType == 'postpaid',
                                    color: _teal,
                                    r: r,
                                    onTap:
                                        () => setModalState(
                                          () => tempBillingType = 'postpaid',
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: r.h(14)),

                            // ── Balance Range ──
                            _buildCompactSection(
                              title: 'Balance Range',
                              icon: Icons.account_balance_wallet_rounded,
                              iconColor: _warning,
                              r: r,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: minCtrl,
                                      keyboardType: TextInputType.number,
                                      style: TextStyle(
                                        fontSize: r.sp(12),
                                        color: _ink,
                                      ),
                                      decoration: InputDecoration(
                                        labelText: 'Min',
                                        labelStyle: TextStyle(
                                          fontSize: r.sp(11),
                                          color: _inkLight,
                                        ),
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: r.p(10),
                                          vertical: r.h(8),
                                        ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            r.p(8),
                                          ),
                                          borderSide: BorderSide(
                                            color: _border,
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            r.p(8),
                                          ),
                                          borderSide: BorderSide(
                                            color: _border,
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            r.p(8),
                                          ),
                                          borderSide: BorderSide(
                                            color: _accent,
                                          ),
                                        ),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: r.p(8),
                                    ),
                                    child: Text(
                                      '–',
                                      style: TextStyle(
                                        color: _inkLight,
                                        fontSize: r.sp(14),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: TextField(
                                      controller: maxCtrl,
                                      keyboardType: TextInputType.number,
                                      style: TextStyle(
                                        fontSize: r.sp(12),
                                        color: _ink,
                                      ),
                                      decoration: InputDecoration(
                                        labelText: 'Max',
                                        labelStyle: TextStyle(
                                          fontSize: r.sp(11),
                                          color: _inkLight,
                                        ),
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: r.p(10),
                                          vertical: r.h(8),
                                        ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            r.p(8),
                                          ),
                                          borderSide: BorderSide(
                                            color: _border,
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            r.p(8),
                                          ),
                                          borderSide: BorderSide(
                                            color: _border,
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            r.p(8),
                                          ),
                                          borderSide: BorderSide(
                                            color: _accent,
                                          ),
                                        ),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: r.h(14)),

                            // ── Balance Days ──
                            _buildCompactSection(
                              title: 'Balance Days',
                              icon: Icons.event_repeat_rounded,
                              iconColor: _teal,
                              r: r,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: subBalanceDaysCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            signed: true,
                                          ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'^-?\d*$'),
                                        ),
                                      ],
                                      style: TextStyle(
                                        fontSize: r.sp(12),
                                        color: _ink,
                                      ),
                                      decoration: InputDecoration(
                                        labelText: 'Subscription Days',
                                        labelStyle: TextStyle(
                                          fontSize: r.sp(11),
                                          color: _inkLight,
                                        ),
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: r.p(10),
                                          vertical: r.h(8),
                                        ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            r.p(8),
                                          ),
                                          borderSide: BorderSide(
                                            color: _border,
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            r.p(8),
                                          ),
                                          borderSide: BorderSide(
                                            color: _border,
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            r.p(8),
                                          ),
                                          borderSide: BorderSide(
                                            color: _accent,
                                          ),
                                        ),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: r.w(10)),
                                  Expanded(
                                    child: TextField(
                                      controller: pkgBalanceDaysCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            signed: true,
                                          ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'^-?\d*$'),
                                        ),
                                      ],
                                      style: TextStyle(
                                        fontSize: r.sp(12),
                                        color: _ink,
                                      ),
                                      decoration: InputDecoration(
                                        labelText: 'Package Days',
                                        labelStyle: TextStyle(
                                          fontSize: r.sp(11),
                                          color: _inkLight,
                                        ),
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: r.p(10),
                                          vertical: r.h(8),
                                        ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            r.p(8),
                                          ),
                                          borderSide: BorderSide(
                                            color: _border,
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            r.p(8),
                                          ),
                                          borderSide: BorderSide(
                                            color: _border,
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            r.p(8),
                                          ),
                                          borderSide: BorderSide(
                                            color: _accent,
                                          ),
                                        ),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: r.h(40)),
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
    if (mounted) setState(() => _filtersExpanded = false);
  }

  Widget _buildCompactSection({
    required String title,
    required IconData icon,
    required Color iconColor,
    required Widget child,
    required Responsive r,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: r.sp(13), color: iconColor),
            SizedBox(width: r.w(6)),
            Text(
              title,
              style: TextStyle(
                fontSize: r.sp(12),
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
          ],
        ),
        SizedBox(height: r.h(8)),
        child,
      ],
    );
  }

  Widget _buildCompactChip({
    required String label,
    required bool isSelected,
    required Color color,
    required VoidCallback onTap,
    required Responsive r,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.symmetric(horizontal: r.p(12), vertical: r.h(6)),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.12) : _surface,
          borderRadius: BorderRadius.circular(r.p(8)),
          border: Border.all(
            color: isSelected ? color : _border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: r.sp(11),
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? color : _inkLight,
          ),
        ),
      ),
    );
  }

  Widget _buildSheetSection({
    required String title,
    required IconData icon,
    required Color iconColor,
    required Widget child,
    required Responsive r,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: r.sp(16), color: iconColor),
            SizedBox(width: r.w(8)),
            Text(
              title,
              style: TextStyle(
                fontSize: r.sp(13),
                fontWeight: FontWeight.w700,
                color: _ink,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
        SizedBox(height: r.h(12)),
        child,
      ],
    );
  }

  Widget _buildToggleChip({
    required String label,
    required bool isSelected,
    required Color color,
    required VoidCallback onTap,
    required Responsive r,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(horizontal: r.p(18), vertical: r.h(10)),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.12) : _surface,
          borderRadius: BorderRadius.circular(r.p(12)),
          border: Border.all(
            color: isSelected ? color : _border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: r.sp(13),
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? color : _inkLight,
          ),
        ),
      ),
    );
  }

  Widget _buildRadioTile({
    required String label,
    required String sublabel,
    required bool isSelected,
    required VoidCallback onTap,
    required Responsive r,
    IconData? icon,
    Color? iconColor,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(horizontal: r.p(14), vertical: r.h(12)),
        decoration: BoxDecoration(
          color: isSelected ? _accentSoft : _surface,
          borderRadius: BorderRadius.circular(r.p(12)),
          border: Border.all(
            color: isSelected ? _accent : _border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: r.sp(18),
                color: isSelected ? _accent : (iconColor ?? _inkLight),
              ),
              SizedBox(width: r.w(10)),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: r.sp(13),
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected ? _accent : _ink,
                    ),
                  ),
                  Text(
                    sublabel,
                    style: TextStyle(fontSize: r.sp(11), color: _inkLight),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle_rounded, size: r.sp(18), color: _accent),
          ],
        ),
      ),
    );
  }

  Widget _buildGroupFilterChip({
    required String label,
    required int value,
    required Color color,
    required List<int> selectedGroups,
    required VoidCallback onTap,
    required Responsive r,
  }) {
    final isSelected = selectedGroups.contains(value);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(horizontal: r.p(16), vertical: r.h(10)),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.12) : _surface,
          borderRadius: BorderRadius.circular(r.p(12)),
          border: Border.all(
            color: isSelected ? color : _border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: r.sp(13),
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? color : _inkLight,
          ),
        ),
      ),
    );
  }

  // ── build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // CHANGE: Responsive is derived from the real build context on every
    // rebuild, so everything stays correct after orientation changes.
    final r = Responsive(context);

    final hasActiveFilters =
        _selectedClusterId != null ||
        _userTypeFilter != null ||
        _selectedCustomerGroups.isNotEmpty ||
        _selectedSubscriptionTiers.isNotEmpty ||
        _selectedPackageTiers.isNotEmpty ||
        _minBalance != null ||
        _maxBalance != null ||
        _subscriptionBalanceDays != null ||
        _packageBalanceDays != null;

    return Scaffold(
      backgroundColor: _surface,
      // CHANGE: The Scaffold itself now respects the safe area for the
      // status-bar and notch through its own resizeToAvoidBottomInset.
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: Text(
          'Customers',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: r.sp(18),
            color: _ink,
          ),
        ),
        backgroundColor: _white,
        foregroundColor: _ink,
        elevation: 0,
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _border),
        ),
        actions: [
          // Pagination arrows in the app bar (like StockEntry)
          if (_totalPages > 1) ...[
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32),
              icon: Icon(
                Icons.chevron_left_rounded,
                size: r.sp(26),
                color: _currentPage > 1 ? _accent : _inkLighter,
              ),
              onPressed:
                  _currentPage > 1 && !_isLoading
                      ? () => _loadCustomers(page: _currentPage - 1)
                      : null,
            ),
            Text(
              '$_currentPage/$_totalPages',
              style: TextStyle(
                fontSize: r.sp(13),
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32),
              icon: Icon(
                Icons.chevron_right_rounded,
                size: r.sp(26),
                color: _currentPage < _totalPages ? _accent : _inkLighter,
              ),
              onPressed:
                  _currentPage < _totalPages && !_isLoading
                      ? () => _loadCustomers(page: _currentPage + 1)
                      : null,
            ),
            const SizedBox(width: 4),
          ],
          IconButton(
            icon: Icon(
              Icons.refresh_rounded,
              color: _isLoading ? _inkLighter : _accent,
            ),
            onPressed:
                _isLoading ? null : () => _loadCustomers(page: _currentPage),
            tooltip: 'Refresh',
          ),
        ],
      ),
      floatingActionButton: Stack(
        clipBehavior: Clip.none,
        children: [
          FloatingActionButton(
            onPressed: _selectedUserIds.isNotEmpty ? _sendNotification : null,
            backgroundColor:
                _selectedUserIds.isNotEmpty ? _accent : _inkLighter,
            tooltip:
                _selectedUserIds.isNotEmpty
                    ? 'Send Notification'
                    : 'Select customers to send notification',
            child: const Icon(Icons.rocket_launch_rounded, color: Colors.white),
          ),
          if (_selectedUserIds.isNotEmpty)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                padding: EdgeInsets.all(r.p(2)),
                decoration: const BoxDecoration(
                  color: _danger,
                  shape: BoxShape.circle,
                ),
                constraints: BoxConstraints(
                  minWidth: r.w(18),
                  minHeight: r.w(18),
                ),
                child: Text(
                  '${_selectedUserIds.length}',
                  style: TextStyle(
                    fontSize: r.sp(10),
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // ── Autocomplete search bar ─────────────────────────────────────
            _buildAutocompleteSearchBar(r, hasActiveFilters),

            Container(height: 1, color: _border),

            // Customer list
            Expanded(
              child:
                  _isLoading
                      ? const Center(
                        child: CircularProgressIndicator(color: _accent),
                      )
                      : _errorMessage.isNotEmpty
                      ? _buildError(r)
                      : _customers.isEmpty
                      ? _buildEmpty(r)
                      : RefreshIndicator(
                        color: _accent,
                        onRefresh: () => _loadCustomers(page: 1),
                        child: ListView.builder(
                          // CHANGE: bottom padding accounts for the
                          // safe area / home indicator.
                          padding: EdgeInsets.fromLTRB(
                            r.p(16),
                            r.h(12),
                            r.p(16),
                            r.h(100),
                          ),
                          itemCount:
                              _customers.length +
                              (_currentPage < _totalPages ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index == _customers.length)
                              return _buildLoadMoreButton(r);
                            return _buildCustomerCard(_customers[index], r: r);
                          },
                        ),
                      ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Autocomplete helpers ───────────────────────────────────────────────────

  /// Trigger autocomplete lookup with 300 ms debounce.
  void _onAutocompleteChanged(String raw) {
    final term = raw.trim();
    _autocompleteDebounce?.cancel();

    if (_autocompleteItemSelected) {
      // User is editing after a selection — treat as fresh typing
      setState(() {
        _autocompleteItemSelected = false;
        _searchQuery = '';
      });
    }

    if (term.length < 2) {
      setState(() {
        _autocompleteVisible = false;
        _autocompleteResults = [];
        _autocompleteSelectedIndex = -1;
      });
      // If field is cleared completely, reload the full list
      if (term.isEmpty) {
        _searchQuery = '';
        _loadCustomers(page: 1);
      }
      return;
    }

    _autocompleteDebounce = Timer(const Duration(milliseconds: 300), () async {
      if (!mounted) return;
      setState(() => _autocompleteLoading = true);
      try {
        final results = await _apiService.getUserAutocomplete(term);
        if (!mounted) return;
        setState(() {
          _autocompleteResults = results;
          _autocompleteVisible = results.isNotEmpty;
          _autocompleteLoading = false;
          _autocompleteSelectedIndex = -1;
        });
      } catch (_) {
        if (mounted) setState(() => _autocompleteLoading = false);
      }
    });
  }

  /// Called when the user picks an item from the dropdown.
  void _onAutocompleteSelect(Map<String, dynamic> user) {
    final userId = (user['user_id'] ?? '').toString();
    final firstName = (user['first_name'] ?? '').toString();
    final lastName = (user['last_name'] ?? '').toString();
    final displayName = '$firstName $lastName'.trim();

    // Fill the text field with the user's display name
    _searchController.text = displayName.isNotEmpty ? displayName : userId;
    // Cursor to end
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: _searchController.text.length),
    );

    setState(() {
      _searchQuery = userId;
      _autocompleteVisible = false;
      _autocompleteResults = [];
      _autocompleteSelectedIndex = -1;
      _autocompleteItemSelected = true;
    });

    _searchFocusNode.unfocus();
    _loadCustomers(page: 1);
  }

  /// Keyboard navigation inside the autocomplete dropdown.
  void _onAutocompleteKeyEvent(KeyEvent event) {
    if (!_autocompleteVisible || _autocompleteResults.isEmpty) return;
    if (event is! KeyDownEvent) return;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() {
        _autocompleteSelectedIndex =
            (_autocompleteSelectedIndex + 1) % _autocompleteResults.length;
      });
    } else if (key == LogicalKeyboardKey.arrowUp) {
      setState(() {
        _autocompleteSelectedIndex =
            _autocompleteSelectedIndex <= 0
                ? _autocompleteResults.length - 1
                : _autocompleteSelectedIndex - 1;
      });
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (_autocompleteSelectedIndex >= 0 &&
          _autocompleteSelectedIndex < _autocompleteResults.length) {
        _onAutocompleteSelect(_autocompleteResults[_autocompleteSelectedIndex]);
      } else {
        // No item highlighted — use raw text as search
        setState(() {
          _searchQuery = _searchController.text.trim();
          _autocompleteVisible = false;
        });
        _searchFocusNode.unfocus();
        _loadCustomers(page: 1);
      }
    } else if (key == LogicalKeyboardKey.escape) {
      setState(() => _autocompleteVisible = false);
      _searchFocusNode.unfocus();
    }
  }

  /// Builds the search field row with the inline dropdown overlay.
  Widget _buildAutocompleteSearchBar(Responsive r, bool hasActiveFilters) {
    return Container(
      color: _white,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── top row: checkbox + field + filter button ──────────────────
          Padding(
            padding: EdgeInsets.fromLTRB(r.p(12), r.h(10), r.p(12), r.h(10)),
            child: Row(
              children: [
                // Select-all checkbox
                if (_selectableCustomers.isNotEmpty) ...[
                  GestureDetector(
                    onTap: () => _toggleSelectAll(!_selectAll),
                    behavior: HitTestBehavior.opaque,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: r.w(22),
                      height: r.w(22),
                      decoration: BoxDecoration(
                        color: _white,
                        borderRadius: BorderRadius.circular(r.p(6)),
                        border: Border.all(
                          color: _selectAll ? _accent : _border,
                          width: _selectAll ? 2 : 1.5,
                        ),
                      ),
                      child:
                          _selectAll
                              ? Icon(
                                Icons.check_rounded,
                                size: r.sp(14),
                                color: _accent,
                              )
                              : null,
                    ),
                  ),
                  SizedBox(width: r.w(8)),
                ],

                // ── Autocomplete text field ──
                Expanded(
                  child: KeyboardListener(
                    focusNode: FocusNode(),
                    onKeyEvent: _onAutocompleteKeyEvent,
                    child: SizedBox(
                      height: r.h(42),
                      child: TextField(
                        controller: _searchController,
                        focusNode: _searchFocusNode,
                        style: TextStyle(fontSize: r.sp(14), color: _ink),
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: 'Search by name, mobile, ID…',
                          hintStyle: TextStyle(
                            fontSize: r.sp(13),
                            color: _inkLighter,
                          ),
                          prefixIcon:
                              _autocompleteLoading
                                  ? Padding(
                                    padding: EdgeInsets.all(r.p(11)),
                                    child: SizedBox(
                                      width: r.w(16),
                                      height: r.w(16),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: _accent,
                                      ),
                                    ),
                                  )
                                  : Icon(
                                    Icons.search_rounded,
                                    size: r.sp(18),
                                    color: _inkLight,
                                  ),
                          suffixIcon:
                              _searchController.text.isNotEmpty
                                  ? IconButton(
                                    icon: Icon(
                                      Icons.close_rounded,
                                      size: r.sp(16),
                                      color: _inkLight,
                                    ),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() {
                                        _searchQuery = '';
                                        _autocompleteVisible = false;
                                        _autocompleteResults = [];
                                        _autocompleteSelectedIndex = -1;
                                        _autocompleteItemSelected = false;
                                      });
                                      _loadCustomers(page: 1);
                                    },
                                  )
                                  : null,
                          filled: true,
                          fillColor: _surface,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: r.p(12),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(r.p(12)),
                            borderSide: BorderSide(color: _border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(r.p(12)),
                            borderSide: BorderSide(color: _border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(r.p(12)),
                            borderSide: BorderSide(color: _accent, width: 1.5),
                          ),
                        ),
                        onChanged: _onAutocompleteChanged,
                        onSubmitted: (_) {
                          if (_autocompleteSelectedIndex >= 0 &&
                              _autocompleteSelectedIndex <
                                  _autocompleteResults.length) {
                            _onAutocompleteSelect(
                              _autocompleteResults[_autocompleteSelectedIndex],
                            );
                          } else {
                            setState(() {
                              _searchQuery = _searchController.text.trim();
                              _autocompleteVisible = false;
                            });
                            _loadCustomers(page: 1);
                          }
                        },
                      ),
                    ),
                  ),
                ),

                SizedBox(width: r.w(8)),

                // ── Filter button ──
                GestureDetector(
                  onTap: () {
                    setState(() => _autocompleteVisible = false);
                    _showFilterDialog();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: r.h(42),
                    width: r.w(42),
                    decoration: BoxDecoration(
                      color: hasActiveFilters ? _accent : _surface,
                      borderRadius: BorderRadius.circular(r.p(12)),
                      border: Border.all(
                        color: hasActiveFilters ? _accent : _border,
                      ),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          size: r.sp(20),
                          color: hasActiveFilters ? _white : _inkLight,
                        ),
                        if (hasActiveFilters)
                          Positioned(
                            top: r.h(7),
                            right: r.w(7),
                            child: Container(
                              width: r.w(7),
                              height: r.w(7),
                              decoration: const BoxDecoration(
                                color: _white,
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

          // ── Dropdown results (inline, below the field) ──────────────────
          if (_autocompleteVisible && _autocompleteResults.isNotEmpty)
            Container(
              constraints: BoxConstraints(maxHeight: r.h(260)),
              margin: EdgeInsets.fromLTRB(r.p(12), 0, r.p(12), r.h(6)),
              decoration: BoxDecoration(
                color: _white,
                borderRadius: BorderRadius.circular(r.p(12)),
                border: Border.all(color: _border),
                boxShadow: [
                  BoxShadow(
                    color: _ink.withOpacity(0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(r.p(12)),
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: _autocompleteResults.length,
                  itemBuilder: (ctx, i) {
                    final user = _autocompleteResults[i];
                    final userId = (user['user_id'] ?? '').toString();
                    final firstName = (user['first_name'] ?? '').toString();
                    final lastName = (user['last_name'] ?? '').toString();
                    final fullName = '$firstName $lastName'.trim();
                    final mobile = (user['mobile_number'] ?? '').toString();
                    final isSelected = i == _autocompleteSelectedIndex;
                    final term = _searchController.text.trim();

                    return GestureDetector(
                      onTap: () => _onAutocompleteSelect(user),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        color: isSelected ? _accentSoft : _white,
                        child: Column(
                          children: [
                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: r.p(14),
                                vertical: r.h(10),
                              ),
                              child: Row(
                                children: [
                                  // Avatar circle
                                  Container(
                                    width: r.w(36),
                                    height: r.w(36),
                                    decoration: BoxDecoration(
                                      color:
                                          isSelected
                                              ? _accent.withOpacity(0.15)
                                              : _surface,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: Text(
                                        (firstName.isNotEmpty
                                                ? firstName[0]
                                                : userId.isNotEmpty
                                                ? userId[0]
                                                : '?')
                                            .toUpperCase(),
                                        style: TextStyle(
                                          fontSize: r.sp(14),
                                          fontWeight: FontWeight.w700,
                                          color:
                                              isSelected ? _accent : _inkLight,
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: r.w(10)),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        // Name with highlight
                                        _buildHighlightedText(
                                          fullName.isNotEmpty
                                              ? fullName
                                              : 'Unknown',
                                          term,
                                          r,
                                          baseStyle: TextStyle(
                                            fontSize: r.sp(13),
                                            fontWeight: FontWeight.w600,
                                            color: _ink,
                                          ),
                                        ),
                                        SizedBox(height: r.h(2)),
                                        Row(
                                          children: [
                                            // User ID badge
                                            _buildHighlightedText(
                                              'ID: $userId',
                                              term,
                                              r,
                                              baseStyle: TextStyle(
                                                fontSize: r.sp(11),
                                                color: _inkLight,
                                              ),
                                            ),
                                            if (mobile.isNotEmpty) ...[
                                              Text(
                                                '  ·  ',
                                                style: TextStyle(
                                                  fontSize: r.sp(11),
                                                  color: _inkLighter,
                                                ),
                                              ),
                                              Icon(
                                                Icons.phone_rounded,
                                                size: r.sp(10),
                                                color: _inkLighter,
                                              ),
                                              SizedBox(width: r.w(2)),
                                              _buildHighlightedText(
                                                mobile,
                                                term,
                                                r,
                                                baseStyle: TextStyle(
                                                  fontSize: r.sp(11),
                                                  color: _inkLight,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isSelected)
                                    Icon(
                                      Icons.keyboard_return_rounded,
                                      size: r.sp(14),
                                      color: _accent,
                                    ),
                                ],
                              ),
                            ),
                            if (i < _autocompleteResults.length - 1)
                              Divider(
                                height: 1,
                                color: _border,
                                indent: r.p(60),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Builds a [RichText] where [query] occurrences inside [text] are
  /// rendered in bold accent colour — mirrors PHP's highlightMatch().
  Widget _buildHighlightedText(
    String text,
    String query,
    Responsive r, {
    required TextStyle baseStyle,
  }) {
    if (query.isEmpty) return Text(text, style: baseStyle);
    final lower = text.toLowerCase();
    final lowerQ = query.toLowerCase();
    final idx = lower.indexOf(lowerQ);
    if (idx == -1) return Text(text, style: baseStyle);

    return RichText(
      text: TextSpan(
        style: baseStyle,
        children: [
          if (idx > 0) TextSpan(text: text.substring(0, idx)),
          TextSpan(
            text: text.substring(idx, idx + query.length),
            style: baseStyle.copyWith(
              color: _accent,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (idx + query.length < text.length)
            TextSpan(text: text.substring(idx + query.length)),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  // ── State widgets ──────────────────────────────────────────────────────────

  Widget _buildError(Responsive r) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(r.p(32)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: EdgeInsets.all(r.p(16)),
              decoration: BoxDecoration(
                color: _danger.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.error_outline_rounded,
                color: _danger,
                size: r.sp(32),
              ),
            ),
            SizedBox(height: r.h(16)),
            Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: TextStyle(color: _inkLight, fontSize: r.sp(14)),
            ),
            SizedBox(height: r.h(16)),
            ElevatedButton.icon(
              onPressed: () => _loadCustomers(page: 1),
              icon: Icon(Icons.refresh_rounded, size: r.sp(16)),
              label: Text('Retry', style: TextStyle(fontSize: r.sp(14))),
              style: ElevatedButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: _white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(r.p(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(Responsive r) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: EdgeInsets.all(r.p(20)),
            decoration: const BoxDecoration(
              color: _accentSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.people_outline_rounded,
              color: _accent,
              size: r.sp(40),
            ),
          ),
          SizedBox(height: r.h(16)),
          Text(
            'No customers found',
            style: TextStyle(
              fontSize: r.sp(16),
              fontWeight: FontWeight.w600,
              color: _ink,
            ),
          ),
          SizedBox(height: r.h(8)),
          Text(
            'Try adjusting your search or filters',
            style: TextStyle(fontSize: r.sp(13), color: _inkLight),
          ),
          SizedBox(height: r.h(16)),
          TextButton.icon(
            onPressed: _resetFilters,
            icon: Icon(Icons.refresh_rounded, size: r.sp(16)),
            label: Text('Reset Filters', style: TextStyle(fontSize: r.sp(14))),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadMoreButton(Responsive r) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: r.h(8)),
      child: Center(
        child: TextButton(
          onPressed: () => _loadCustomers(page: _currentPage + 1),
          child: Text('Load More', style: TextStyle(fontSize: r.sp(14))),
        ),
      ),
    );
  }

  Widget _paginationBtn({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
    required Responsive r,
  }) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        padding: EdgeInsets.all(r.p(4)),
        decoration: BoxDecoration(
          color: enabled ? _accentSoft : _surface,
          borderRadius: BorderRadius.circular(r.p(6)),
          border: Border.all(
            color: enabled ? _accent.withOpacity(0.3) : _border,
          ),
        ),
        child: Icon(
          icon,
          size: r.sp(14),
          color: enabled ? _accent : _inkLighter,
        ),
      ),
    );
  }

  // ── Navigation helpers ───────────────────────────────────────────────────────
  void _openSalesDetails(Map<String, dynamic> customer) {
    final userId = customer['user_id']?.toString() ?? '';
    if (userId.isEmpty) return;
    final userName = (customer['user_name'] ?? '-').toString().trim();
    final mobileNumber = customer['mobile_number']?.toString() ?? '-';
    final clusterName = customer['cluster_name']?.toString() ?? '';
    final closingBalance = (customer['closing_balance'] ?? 0).toDouble();
    final isActive = customer['is_active'] == true;
    final hasFcm = customer['has_fcm'] == true;
    final customerGroup = customer['customer_group'];
    final lastMonthSales = (customer['last_month_sales'] ?? 0).toDouble();
    final dailyUsage = (customer['daily_usage'] ?? 0).toDouble();
    final last90DaysSales = (customer['last_90_days_sales'] ?? 0).toDouble();
    final subscriptionTier = customer['subscription_tier']?.toString();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => SalesDetailsScreen(
              customer: Customer(
                userId: userId,
                username: userName,
                mobileNumber: mobileNumber,
                isAppInstalled: hasFcm,
                clusterName: clusterName,
                teamName: customer['team_name']?.toString(),
                customerGroup: customerGroup,
                isActive: isActive,
                orderCount: 0,
                totalSpend: 0,
                avgOrderValue: 0,
                lastPurchaseDate: customer['last_payment_date']?.toString(),
                daysSinceLastPurchase: 0,
                lastMonthSales: lastMonthSales,
                last90DaysSales: last90DaysSales,
                last90DaysCount: 0,
                dailyUsage: dailyUsage,
                closingBalance: closingBalance,
                subscriptionType: customer['type_subscription']?.toString(),
                userType: subscriptionTier,
              ),
            ),
      ),
    );
  }

  void _openAddCollectionForCustomer(Map<String, dynamic> customer) {
    final userId = customer['user_id']?.toString() ?? '';
    if (userId.isEmpty) return;
    final userName = (customer['user_name'] ?? '-').toString().trim();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => AddCollectionScreen(
              isFromUser: true,
              fromUserId: userId,
              fromUserName: userName,
            ),
      ),
    );
  }

  // ── Customer card ──────────────────────────────────────────────────────────

  Widget _buildCustomerCard(
    Map<String, dynamic> customer, {
    required Responsive r,
  }) {
    final userId = customer['user_id']?.toString() ?? '';
    final userName = (customer['user_name'] ?? '-').toString().trim();
    final mobileNumber = customer['mobile_number']?.toString() ?? '-';
    final emailId = customer['email_id']?.toString() ?? '';
    final clusterName = customer['cluster_name']?.toString() ?? '';
    final closingBalance = (customer['closing_balance'] ?? 0).toDouble();
    final isActive = customer['is_active'] == true;
    final isPrepaid = customer['is_prepaid'] == true;
    final hasFcm = customer['has_fcm'] == true;
    final customerGroup = customer['customer_group'];
    final lastMonthSales = (customer['last_month_sales'] ?? 0).toDouble();
    final dailyUsage = (customer['daily_usage'] ?? 0).toDouble();
    final last90DaysSales = (customer['last_90_days_sales'] ?? 0).toDouble();
    final subscriptionTier = customer['subscription_tier']?.toString();
    final packageTier = customer['package_tier']?.toString();
    final isSelected = userId.isNotEmpty && _selectedUserIds.contains(userId);
    // Backend marks whether this user is eligible to be notified; if not
    // valid, this customer can't be selected for an alert at all.
    final canNotify = customer['is_valid'] == true;
    final userRole = customer['user_role']?.toString() ?? 'customer';
    final todayNotifCount =
        int.tryParse(customer['today_notification_count']?.toString() ?? '0') ??
        0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: EdgeInsets.only(bottom: r.h(10)),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(r.p(16)),
        border: Border.all(
          color: isSelected ? _accent : _border,
          width: isSelected ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color:
                isSelected
                    ? _accent.withOpacity(0.08)
                    : Colors.black.withOpacity(0.03),
            blurRadius: r.p(8),
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () {
              if (userId.isEmpty) return;
              _openAddCollectionForCustomer(customer);
            },
            borderRadius: BorderRadius.circular(r.p(16)),
            child: Padding(
              padding: EdgeInsets.all(r.p(14)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Row 1: checkbox + name
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      canNotify
                          ? GestureDetector(
                            onTap: () {
                              if (userId.isNotEmpty)
                                _toggleCustomerSelection(userId);
                            },
                            behavior: HitTestBehavior.opaque,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              width: r.w(22),
                              height: r.w(22),
                              margin: EdgeInsets.only(top: r.h(1)),
                              decoration: BoxDecoration(
                                color: _white,
                                borderRadius: BorderRadius.circular(r.p(6)),
                                border: Border.all(
                                  color: isSelected ? _accent : _border,
                                  width: isSelected ? 2 : 1.5,
                                ),
                              ),
                              child:
                                  isSelected
                                      ? Icon(
                                        Icons.check_rounded,
                                        size: r.sp(14),
                                        color: _accent,
                                      )
                                      : null,
                            ),
                          )
                          : SizedBox(
                            width: r.w(22),
                            height: r.w(22),
                            child: Tooltip(
                              message: 'Not eligible to be notified',
                              child: Icon(
                                Icons.block_rounded,
                                size: r.sp(14),
                                color: _inkLighter,
                              ),
                            ),
                          ),
                      SizedBox(width: r.w(10)),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: ExpandableText(
                                    userName,
                                    style: TextStyle(
                                      fontSize: r.sp(15),
                                      fontWeight: FontWeight.w700,
                                      color: _ink,
                                    ),
                                    r: r,
                                    maxLinesCollapsed: 1,
                                  ),
                                ),
                                SizedBox(width: r.w(4)),
                                // Role icon badge
                                Tooltip(
                                  message:
                                      userRole == 'supplier'
                                          ? 'Supplier'
                                          : userRole == 'customer'
                                          ? 'Customer'
                                          : 'All',
                                  child: Container(
                                    padding: EdgeInsets.all(r.p(4)),
                                    decoration: BoxDecoration(
                                      color:
                                          userRole == 'supplier'
                                              ? _warning.withOpacity(0.12)
                                              : userRole == 'customer'
                                              ? _accent.withOpacity(0.12)
                                              : _purple.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(
                                        r.p(6),
                                      ),
                                    ),
                                    child: Icon(
                                      userRole == 'supplier'
                                          ? Icons.local_shipping_rounded
                                          : userRole == 'customer'
                                          ? Icons.person_rounded
                                          : Icons.people_rounded,
                                      size: r.sp(13),
                                      color:
                                          userRole == 'supplier'
                                              ? _warning
                                              : userRole == 'customer'
                                              ? _accent
                                              : _purple,
                                    ),
                                  ),
                                ),
                                SizedBox(width: r.w(4)),
                                if (todayNotifCount > 0)
                                  Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: r.p(6),
                                      vertical: r.h(2),
                                    ),
                                    decoration: BoxDecoration(
                                      color: _accent.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(
                                        r.p(6),
                                      ),
                                      border: Border.all(
                                        color: _accent.withOpacity(0.3),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.notifications_rounded,
                                          size: r.sp(10),
                                          color: _accent,
                                        ),
                                        SizedBox(width: r.w(3)),
                                        Text(
                                          '$todayNotifCount',
                                          style: TextStyle(
                                            fontSize: r.sp(10),
                                            fontWeight: FontWeight.w700,
                                            color: _accent,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                SizedBox(width: r.w(6)),
                                _buildCompactBadge(
                                  label: _getCustomerGroupLabel(customerGroup),
                                  color: _getCustomerGroupColor(customerGroup),
                                  r: r,
                                ),
                              ],
                            ),
                            SizedBox(height: r.h(4)),
                            // ID · cluster · email
                            // Layout rules:
                            //  • userId  → Flexible(fit: tight) so it
                            //    shrinks when siblings need space.
                            //  • clusterName → Flexible(flex:1) shares
                            //    leftover space and can overflow-expand.
                            //  • emailId → Flexible(flex:2) gets more of
                            //    the remainder; tappable when truncated.
                            Row(
                              children: [
                                // userId — fixed intrinsic width, no flex
                                Text(
                                  userId.isNotEmpty ? userId : '-',
                                  style: TextStyle(
                                    fontSize: r.sp(11),
                                    color: _inkLight,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (clusterName.isNotEmpty) ...[
                                  SizedBox(width: r.w(4)),
                                  Container(
                                    width: r.w(3),
                                    height: r.w(3),
                                    decoration: const BoxDecoration(
                                      color: _inkLighter,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  SizedBox(width: r.w(4)),
                                  // cluster: flexible, shrinks/grows
                                  Flexible(
                                    flex: 1,
                                    fit: FlexFit.loose,
                                    child: TappableEllipsisText(
                                      clusterName,
                                      style: TextStyle(
                                        fontSize: r.sp(11),
                                        color: _inkLight,
                                        fontWeight: FontWeight.w500,
                                      ),
                                      r: r,
                                      maxLinesCollapsed: 1,
                                    ),
                                  ),
                                ],
                                if (emailId.isNotEmpty) ...[
                                  SizedBox(width: r.w(4)),
                                  Container(
                                    width: r.w(3),
                                    height: r.w(3),
                                    decoration: const BoxDecoration(
                                      color: _inkLighter,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  SizedBox(width: r.w(4)),
                                  // email: gets double the flex share
                                  Flexible(
                                    flex: 2,
                                    fit: FlexFit.loose,
                                    child: TappableEllipsisText(
                                      emailId,
                                      style: TextStyle(
                                        fontSize: r.sp(11),
                                        color: _inkLight,
                                      ),
                                      r: r,
                                      maxLinesCollapsed: 1,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: r.h(8)),

                  // Row 2: status badges
                  Wrap(
                    spacing: r.w(6),
                    runSpacing: r.h(6),
                    children: [
                      _buildAppBadge(hasFcm: hasFcm, r: r),
                      if (subscriptionTier != null &&
                          subscriptionTier.isNotEmpty)
                        _buildStatusBadge(
                          icon: Icons.star_rounded,
                          label: subscriptionTier,
                          color: _purple,
                          bg: _purple.withOpacity(0.1),
                          r: r,
                        ),
                      if (packageTier != null && packageTier.isNotEmpty)
                        _buildStatusBadge(
                          icon: Icons.inventory_2_rounded,
                          label: packageTier,
                          color: _accentDeep,
                          bg: _accentDeep.withOpacity(0.1),
                          r: r,
                        ),
                      _buildStatusBadge(
                        icon:
                            isActive
                                ? Icons.check_circle_rounded
                                : Icons.cancel_rounded,
                        label: isActive ? 'Active' : 'Inactive',
                        color: isActive ? _success : _danger,
                        bg:
                            isActive
                                ? _success.withOpacity(0.1)
                                : _danger.withOpacity(0.1),
                        r: r,
                      ),
                      _buildStatusBadge(
                        icon:
                            isPrepaid
                                ? Icons.account_balance_wallet_rounded
                                : Icons.credit_card_rounded,
                        label: isPrepaid ? 'Prepaid' : 'Postpaid',
                        color: isPrepaid ? _warning : _accent,
                        bg:
                            isPrepaid
                                ? _warning.withOpacity(0.1)
                                : _accent.withOpacity(0.1),
                        r: r,
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(r.p(8)),
                        onTap: () => _openSalesDetails(customer),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: r.p(8),
                            vertical: r.h(4),
                          ),
                          decoration: BoxDecoration(
                            color: _purple.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(r.p(8)),
                            border: Border.all(color: _purple.withOpacity(0.3)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.insights_rounded,
                                size: r.sp(12),
                                color: _purple,
                              ),
                              SizedBox(width: r.w(4)),
                              Text(
                                'View Intel',
                                style: TextStyle(
                                  fontSize: r.sp(11),
                                  fontWeight: FontWeight.w600,
                                  color: _purple,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: r.h(12)),

                  // Row 3: balance / last month / daily usage
                  Row(
                    children: [
                      Expanded(
                        child: _buildCompactInfoChip(
                          icon: Icons.account_balance_wallet_outlined,
                          label: 'Balance',
                          value: _formatIndian(
                            closingBalance,
                            showDecimal: true,
                          ),
                          color: closingBalance > 0 ? _danger : _success,
                          colorValue: true,
                          r: r,
                        ),
                      ),
                      SizedBox(width: r.w(8)),
                      Expanded(
                        child: _buildCompactInfoChip(
                          icon: Icons.trending_up_rounded,
                          label: 'Last Month',
                          value: _formatIndian(lastMonthSales),
                          color: _success,
                          r: r,
                        ),
                      ),
                      SizedBox(width: r.w(8)),
                      Expanded(
                        child: _buildCompactInfoChip(
                          icon: Icons.speed_rounded,
                          label: 'Daily Usage',
                          value: _formatIndian(dailyUsage),
                          color: _purple,
                          r: r,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          Padding(
            padding: EdgeInsets.symmetric(horizontal: r.p(14)),
            child: Divider(color: _border, height: 1),
          ),

          // Call / Add-log buttons
          Padding(
            padding: EdgeInsets.fromLTRB(r.p(14), r.h(8), r.p(14), r.h(12)),
            child: Row(
              children: [
                if (mobileNumber.isNotEmpty && mobileNumber != '-')
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _makeCall(mobileNumber),
                      child: Container(
                        padding: EdgeInsets.symmetric(vertical: r.h(10)),
                        decoration: BoxDecoration(
                          color: _success,
                          borderRadius: BorderRadius.circular(r.p(10)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.call_rounded,
                              size: r.sp(16),
                              color: Colors.white,
                            ),
                            SizedBox(width: r.w(8)),
                            Text(
                              'Call Now',
                              style: TextStyle(
                                fontSize: r.sp(13),
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                SizedBox(width: r.w(10)),
                Expanded(
                  child: GestureDetector(
                    onTap: () => _showCallLogSheet(customer),
                    child: Container(
                      padding: EdgeInsets.symmetric(vertical: r.h(10)),
                      decoration: BoxDecoration(
                        color: _accentSoft,
                        borderRadius: BorderRadius.circular(r.p(10)),
                        border: Border.all(color: _accent.withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.note_add_rounded,
                            size: r.sp(16),
                            color: _accent,
                          ),
                          SizedBox(width: r.w(8)),
                          Text(
                            'Add Log',
                            style: TextStyle(
                              fontSize: r.sp(13),
                              fontWeight: FontWeight.w600,
                              color: _accent,
                            ),
                          ),
                        ],
                      ),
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

  // ── Shared badge / chip widgets ────────────────────────────────────────────

  Widget _buildCompactBadge({
    required String label,
    required Color color,
    required Responsive r,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.p(8), vertical: r.h(2)),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(r.p(6)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: r.sp(10),
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildCompactInfoChip({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required Responsive r,
    bool colorValue = false,
  }) {
    return Row(
      children: [
        Icon(icon, size: r.sp(12), color: color),
        SizedBox(width: r.w(4)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: r.sp(9),
                  color: _inkLighter,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: r.sp(12),
                  fontWeight: FontWeight.w600,
                  color: colorValue ? color : _ink,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// App status badge — icon only, no text.
  ///   has_fcm = true  → green phone + ✓ check
  ///   has_fcm = false → grey phone + ✗ close
  Widget _buildAppBadge({required bool hasFcm, required Responsive r}) {
    final Color color = hasFcm ? _success : const Color(0xFF9CA3AF);
    final Color bg =
        hasFcm ? _success.withOpacity(0.12) : const Color(0xFFF3F4F6);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.p(8), vertical: r.h(4)),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(r.p(8)),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            hasFcm ? Icons.check_circle_rounded : Icons.cancel_rounded,
            size: r.sp(12),
            color: color,
          ),
          SizedBox(width: r.w(4)),
          Text(
            'App',
            style: TextStyle(
              fontSize: r.sp(11),
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge({
    required IconData icon,
    required String label,
    required Color color,
    required Color bg,
    required Responsive r,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.p(8), vertical: r.h(4)),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(r.p(8)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: r.sp(12), color: color),
          SizedBox(width: r.w(4)),
          Text(
            label,
            style: TextStyle(
              fontSize: r.sp(11),
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ── Customer group helpers ─────────────────────────────────────────────────

  String _getCustomerGroupLabel(dynamic group) {
    switch (group) {
      case 1:
        return 'Premium';
      case 2:
        return 'Elite';
      case 3:
        return 'Starter';
      default:
        return '-';
    }
  }

  Color _getCustomerGroupColor(dynamic group) {
    switch (group) {
      case 1:
        return _success;
      case 2:
        return _warning;
      case 3:
        return _teal;
      default:
        return _inkLight;
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // SECTION BUILDERS (used by SalesDetailsScreen)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget buildTodayDeliveriesSection(Map<String, dynamic> data) {
    final todayOrders = data['today_orders'] as Map<String, dynamic>?;
    if (todayOrders == null) return const SizedBox.shrink();

    final r = Responsive(context);

    final orders =
        (todayOrders['orders'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
    final totalOrders = todayOrders['total_orders'] as int? ?? 0;
    final deliveredCount = todayOrders['delivered_count'] as int? ?? 0;
    final pendingCount = todayOrders['pending_count'] as int? ?? 0;
    final date = todayOrders['date']?.toString() ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: EdgeInsets.all(r.p(6)),
              decoration: BoxDecoration(
                color: _warning.withOpacity(0.12),
                borderRadius: BorderRadius.circular(r.p(8)),
              ),
              child: Icon(
                Icons.local_shipping_rounded,
                size: r.sp(16),
                color: _warning,
              ),
            ),
            SizedBox(width: r.w(10)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Today's Deliveries",
                    style: TextStyle(
                      fontSize: r.sp(14),
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  Text(
                    _formatDisplayDate(date),
                    style: TextStyle(fontSize: r.sp(11), color: _inkLight),
                  ),
                ],
              ),
            ),
            Wrap(
              spacing: r.w(6),
              children: [
                _buildTodaySummaryChip('$totalOrders Total', _accent, r: r),
                _buildTodaySummaryChip('$deliveredCount Done', _success, r: r),
                _buildTodaySummaryChip('$pendingCount Pending', _warning, r: r),
              ],
            ),
          ],
        ),
        SizedBox(height: r.h(12)),
        if (orders.isEmpty)
          Container(
            padding: EdgeInsets.all(r.p(16)),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(r.p(12)),
              border: Border.all(color: _border),
            ),
            child: Center(
              child: Text(
                'No deliveries today',
                style: TextStyle(fontSize: r.sp(13), color: _inkLighter),
              ),
            ),
          )
        else
          ...() {
            final amOrders =
                orders.where((o) => o['bill_noon'] == 'AM').toList();
            final pmOrders =
                orders.where((o) => o['bill_noon'] == 'PM').toList();
            final widgets = <Widget>[];

            void addSlot(String slot, List<Map<String, dynamic>> slotOrders) {
              if (slotOrders.isEmpty) return;
              widgets.add(
                Padding(
                  padding: EdgeInsets.only(bottom: r.h(6)),
                  child: Row(
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: r.p(8),
                          vertical: r.h(2),
                        ),
                        decoration: BoxDecoration(
                          color: (slot == 'AM' ? _accent : _accentDeep)
                              .withOpacity(0.1),
                          borderRadius: BorderRadius.circular(r.p(6)),
                        ),
                        child: Text(
                          slot,
                          style: TextStyle(
                            fontSize: r.sp(10),
                            fontWeight: FontWeight.w700,
                            color: slot == 'AM' ? _accent : _accentDeep,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
              for (final order in slotOrders) {
                widgets.add(_buildTodayOrderRow(order, r: r));
              }
            }

            addSlot('AM', amOrders);
            addSlot('PM', pmOrders);
            return widgets;
          }(),
      ],
    );
  }

  Widget _buildTodaySummaryChip(
    String label,
    Color color, {
    required Responsive r,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: r.p(7), vertical: r.h(3)),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(r.p(6)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: r.sp(10),
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildTodayOrderRow(
    Map<String, dynamic> order, {
    required Responsive r,
  }) {
    final productName = order['product_name']?.toString() ?? '-';
    final qty = (order['qs_qty'] ?? 0).toDouble();
    final unitName = order['unit_name']?.toString() ?? '';
    final categoryName = order['category_name']?.toString() ?? '';
    final status = order['delivery_status']?.toString() ?? 'Pending';
    final isDelivered =
        status.toLowerCase().contains('delivered') &&
        !status.toLowerCase().contains('waiting');

    return Container(
      margin: EdgeInsets.only(bottom: r.h(8)),
      padding: EdgeInsets.symmetric(horizontal: r.p(12), vertical: r.h(10)),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(r.p(10)),
        border: Border.all(
          color: isDelivered ? _success.withOpacity(0.3) : _border,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: r.w(8),
            height: r.w(8),
            decoration: BoxDecoration(
              color: isDelivered ? _success : _warning,
              shape: BoxShape.circle,
            ),
          ),
          SizedBox(width: r.w(10)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  productName,
                  style: TextStyle(
                    fontSize: r.sp(13),
                    fontWeight: FontWeight.w600,
                    color: _ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  categoryName,
                  style: TextStyle(fontSize: r.sp(11), color: _inkLight),
                ),
              ],
            ),
          ),
          Text(
            '${qty % 1 == 0 ? qty.toInt() : qty.toStringAsFixed(2)} $unitName',
            style: TextStyle(
              fontSize: r.sp(12),
              fontWeight: FontWeight.w600,
              color: _ink,
            ),
          ),
          SizedBox(width: r.w(10)),
          Container(
            padding: EdgeInsets.symmetric(horizontal: r.p(8), vertical: r.h(3)),
            decoration: BoxDecoration(
              color:
                  isDelivered
                      ? _success.withOpacity(0.1)
                      : _warning.withOpacity(0.1),
              borderRadius: BorderRadius.circular(r.p(6)),
            ),
            child: Text(
              isDelivered ? 'Delivered' : 'Pending',
              style: TextStyle(
                fontSize: r.sp(10),
                fontWeight: FontWeight.w600,
                color: isDelivered ? _success : _warning,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildSubscriptionSection(Map<String, dynamic> data) {
    final subDetails = data['subscription_details'] as Map<String, dynamic>?;
    if (subDetails == null) return const SizedBox.shrink();
    final r = Responsive(context);
    final subscriptions =
        (subDetails['subscriptions'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
    final total = subDetails['total'] as int? ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: EdgeInsets.all(r.p(6)),
              decoration: BoxDecoration(
                color: _teal.withOpacity(0.12),
                borderRadius: BorderRadius.circular(r.p(8)),
              ),
              child: Icon(Icons.repeat_rounded, size: r.sp(16), color: _teal),
            ),
            SizedBox(width: r.w(10)),
            Flexible(
              child: Text(
                'Subscriptions ($total)',
                style: TextStyle(
                  fontSize: r.sp(14),
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: r.h(12)),
        if (subscriptions.isEmpty)
          Container(
            padding: EdgeInsets.all(r.p(16)),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(r.p(12)),
              border: Border.all(color: _border),
            ),
            child: Center(
              child: Text(
                'No active subscriptions',
                style: TextStyle(fontSize: r.sp(13), color: _inkLighter),
              ),
            ),
          )
        else
          ...subscriptions.map((sub) => _buildSubscriptionCard(sub, r: r)),
      ],
    );
  }

  Widget _buildSubscriptionCard(
    Map<String, dynamic> sub, {
    required Responsive r,
  }) {
    final productName = sub['product_name']?.toString() ?? '-';
    final categoryName = sub['product_category_name']?.toString() ?? '';
    final qty = (sub['qty'] ?? 0).toDouble();
    final unitName = sub['unit_name']?.toString() ?? '';
    final noon = sub['noon']?.toString() ?? '';
    final interval = sub['order_interval_name']?.toString() ?? '';
    final status = sub['current_status']?.toString() ?? '';
    final statusLabel = sub['current_status_label']?.toString() ?? status;
    final reason = sub['reason']?.toString() ?? '';
    final updatedAt = sub['updated_at']?.toString() ?? '';

    Color statusColor;
    Color statusBg;
    IconData statusIcon;
    switch (status.toLowerCase()) {
      case 'active':
        statusColor = _success;
        statusBg = _success.withOpacity(0.1);
        statusIcon = Icons.check_circle_rounded;
        break;
      case 'skip':
        statusColor = _warning;
        statusBg = _warning.withOpacity(0.1);
        statusIcon = Icons.skip_next_rounded;
        break;
      case 'pause':
        statusColor = _inkLight;
        statusBg = _surface;
        statusIcon = Icons.pause_circle_rounded;
        break;
      default:
        statusColor = _inkLighter;
        statusBg = _surface;
        statusIcon = Icons.help_outline_rounded;
    }

    return Container(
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
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      productName,
                      style: TextStyle(
                        fontSize: r.sp(13),
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    if (categoryName.isNotEmpty)
                      Text(
                        categoryName,
                        style: TextStyle(fontSize: r.sp(11), color: _inkLight),
                      ),
                  ],
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.p(8),
                  vertical: r.h(4),
                ),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(r.p(8)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: r.sp(12), color: statusColor),
                    SizedBox(width: r.w(4)),
                    Text(
                      status,
                      style: TextStyle(
                        fontSize: r.sp(11),
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: r.h(8)),
          Wrap(
            spacing: r.w(12),
            runSpacing: r.h(4),
            children: [
              _subInfoChip(
                Icons.production_quantity_limits_rounded,
                '${qty % 1 == 0 ? qty.toInt() : qty.toStringAsFixed(2)} $unitName',
                r: r,
              ),
              _subInfoChip(Icons.wb_sunny_rounded, noon, r: r),
              _subInfoChip(Icons.calendar_today_rounded, interval, r: r),
              if (reason.isNotEmpty)
                _subInfoChip(Icons.info_outline_rounded, reason, r: r),
            ],
          ),
          if (statusLabel.isNotEmpty && statusLabel != status) ...[
            SizedBox(height: r.h(4)),
            Text(
              statusLabel,
              style: TextStyle(
                fontSize: r.sp(10),
                color: statusColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (updatedAt.isNotEmpty) ...[
            SizedBox(height: r.h(4)),
            Text(
              'Updated: $updatedAt',
              style: TextStyle(fontSize: r.sp(10), color: _inkLighter),
            ),
          ],
        ],
      ),
    );
  }

  Widget _subInfoChip(IconData icon, String text, {required Responsive r}) {
    if (text.isEmpty || text == 'null') {
      return const SizedBox.shrink();
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: r.sp(11), color: _inkLight),
        SizedBox(width: r.w(3)),
        Text(text, style: TextStyle(fontSize: r.sp(11), color: _inkLight)),
      ],
    );
  }

  Widget buildPackageDetailsSection(Map<String, dynamic> data) {
    final pkgDetails = data['package_details'] as Map<String, dynamic>?;
    if (pkgDetails == null) return const SizedBox.shrink();
    final r = Responsive(context);
    final packages =
        (pkgDetails['packages'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
    final total = pkgDetails['total'] as int? ?? 0;
    final activePackage = pkgDetails['active_package'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: EdgeInsets.all(r.p(6)),
              decoration: BoxDecoration(
                color: _purple.withOpacity(0.12),
                borderRadius: BorderRadius.circular(r.p(8)),
              ),
              child: Icon(
                Icons.inventory_2_rounded,
                size: r.sp(16),
                color: _purple,
              ),
            ),
            SizedBox(width: r.w(10)),
            Expanded(
              child: Text(
                'Package Details ($total)',
                style: TextStyle(
                  fontSize: r.sp(14),
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
            ),
            if (activePackage != null)
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: r.p(8),
                  vertical: r.h(3),
                ),
                decoration: BoxDecoration(
                  color: _success.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(r.p(6)),
                ),
                child: Text(
                  'Active',
                  style: TextStyle(
                    fontSize: r.sp(11),
                    fontWeight: FontWeight.w600,
                    color: _success,
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: r.h(12)),
        if (packages.isEmpty)
          Container(
            padding: EdgeInsets.all(r.p(16)),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(r.p(12)),
              border: Border.all(color: _border),
            ),
            child: Center(
              child: Text(
                'No packages enrolled',
                style: TextStyle(fontSize: r.sp(13), color: _inkLighter),
              ),
            ),
          )
        else
          ...packages.map((pkg) => _buildPackageCard(pkg, r: r)),
      ],
    );
  }

  Widget _buildPackageCard(Map<String, dynamic> pkg, {required Responsive r}) {
    final name =
        pkg['package_name']?.toString() ?? pkg['name']?.toString() ?? '-';
    final status = pkg['status']?.toString() ?? '';
    final isActive = status.toLowerCase() == 'active';

    return Container(
      margin: EdgeInsets.only(bottom: r.h(10)),
      padding: EdgeInsets.all(r.p(12)),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(r.p(12)),
        border: Border.all(
          color: isActive ? _purple.withOpacity(0.3) : _border,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(r.p(8)),
            decoration: BoxDecoration(
              color: _purple.withOpacity(0.1),
              borderRadius: BorderRadius.circular(r.p(8)),
            ),
            child: Icon(
              Icons.inventory_2_rounded,
              size: r.sp(18),
              color: _purple,
            ),
          ),
          SizedBox(width: r.w(12)),
          Expanded(
            child: Text(
              name,
              style: TextStyle(
                fontSize: r.sp(13),
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
            ),
          ),
          if (status.isNotEmpty)
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: r.p(8),
                vertical: r.h(3),
              ),
              decoration: BoxDecoration(
                color: isActive ? _success.withOpacity(0.1) : _surface,
                borderRadius: BorderRadius.circular(r.p(6)),
              ),
              child: Text(
                status,
                style: TextStyle(
                  fontSize: r.sp(11),
                  fontWeight: FontWeight.w600,
                  color: isActive ? _success : _inkLight,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget buildSalesActionsSection(Map<String, dynamic> data) {
    final salesActions = data['sales_actions'] as Map<String, dynamic>?;
    if (salesActions == null) return const SizedBox.shrink();
    final r = Responsive(context);
    final actions =
        (salesActions['actions'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
    final summary = salesActions['summary']?.toString() ?? '';

    if (actions.isEmpty) return const SizedBox.shrink();
    actions.sort(
      (a, b) =>
          (a['priority'] as int? ?? 99).compareTo(b['priority'] as int? ?? 99),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: EdgeInsets.all(r.p(6)),
              decoration: BoxDecoration(
                color: _danger.withOpacity(0.12),
                borderRadius: BorderRadius.circular(r.p(8)),
              ),
              child: Icon(Icons.bolt_rounded, size: r.sp(16), color: _danger),
            ),
            SizedBox(width: r.w(10)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sales Actions',
                    style: TextStyle(
                      fontSize: r.sp(14),
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  if (summary.isNotEmpty)
                    Text(
                      summary,
                      style: TextStyle(fontSize: r.sp(11), color: _inkLight),
                    ),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: r.h(12)),
        ...actions.map((a) => _buildSalesActionCard(a, r: r)),
      ],
    );
  }

  Widget _buildSalesActionCard(
    Map<String, dynamic> action, {
    required Responsive r,
  }) {
    final priority = action['priority'] as int? ?? 3;
    final title = action['title']?.toString() ?? '';
    final detail = action['detail']?.toString() ?? '';
    final actionVerb = action['action_verb']?.toString() ?? 'Action';
    final products =
        (action['products'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList();

    final isUrgent = priority == 1;
    final cardColor = isUrgent ? _danger : _warning;

    IconData verbIcon;
    if (actionVerb.toLowerCase().contains('call')) {
      verbIcon = Icons.call_rounded;
    } else if (actionVerb.toLowerCase().contains('whatsapp')) {
      verbIcon = Icons.chat_rounded;
    } else {
      verbIcon = Icons.notifications_active_rounded;
    }

    return Container(
      margin: EdgeInsets.only(bottom: r.h(10)),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(r.p(12)),
        border: Border.all(color: cardColor.withOpacity(0.3), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: r.p(12),
              vertical: r.h(8),
            ),
            decoration: BoxDecoration(
              color: cardColor.withOpacity(0.08),
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(r.p(11)),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: r.p(7),
                    vertical: r.h(2),
                  ),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(r.p(5)),
                  ),
                  child: Text(
                    isUrgent ? '🔴 URGENT' : '📅 THIS WEEK',
                    style: TextStyle(
                      fontSize: r.sp(10),
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                SizedBox(width: r.w(8)),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: r.sp(12),
                      fontWeight: FontWeight.w700,
                      color: cardColor,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(r.p(12), r.h(10), r.p(12), r.h(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (detail.isNotEmpty)
                  Text(
                    detail,
                    style: TextStyle(
                      fontSize: r.sp(12),
                      color: _inkLight,
                      height: 1.4,
                    ),
                  ),
                if (products.isNotEmpty) ...[
                  SizedBox(height: r.h(8)),
                  Wrap(
                    spacing: r.w(6),
                    runSpacing: r.h(6),
                    children:
                        products
                            .map(
                              (p) => Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: r.p(8),
                                  vertical: r.h(3),
                                ),
                                decoration: BoxDecoration(
                                  color: cardColor.withOpacity(0.08),
                                  borderRadius: BorderRadius.circular(r.p(6)),
                                  border: Border.all(
                                    color: cardColor.withOpacity(0.2),
                                  ),
                                ),
                                child: Text(
                                  p,
                                  style: TextStyle(
                                    fontSize: r.sp(11),
                                    fontWeight: FontWeight.w600,
                                    color: cardColor,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                  ),
                ],
                SizedBox(height: r.h(10)),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {},
                    icon: Icon(verbIcon, size: r.sp(15)),
                    label: Text(
                      actionVerb,
                      style: TextStyle(
                        fontSize: r.sp(13),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: cardColor,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: EdgeInsets.symmetric(vertical: r.h(10)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(r.p(10)),
                      ),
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

  List<Widget> buildSalesDetailsSections(Map<String, dynamic> data) {
    final r = Responsive(context);
    final sectionDivider = SizedBox(height: r.h(20));
    final sectionPadding = EdgeInsets.symmetric(horizontal: r.p(16));

    Widget section(Widget child) =>
        Padding(padding: sectionPadding, child: child);

    return [
      section(buildTodayDeliveriesSection(data)),
      sectionDivider,
      section(buildSubscriptionSection(data)),
      sectionDivider,
      section(buildPackageDetailsSection(data)),
      sectionDivider,
      section(buildSalesActionsSection(data)),
      sectionDivider,
    ];
  }
}

// ---------------------------------------------------------------------------
// TappableEllipsisText
//
// HOW OVERFLOW IS DETECTED (reliably):
//   TextPainter measures the text at the *exact same* constraints that
//   LayoutBuilder reports.  We also resolve the TextStyle through the widget
//   tree so inherited DefaultTextStyle / textScaleFactor are accounted for.
//   After the first frame we also listen for size changes via a post-frame
//   callback so the tappable underline never lags by one frame.
//
// TOUCH ISOLATION:
//   The GestureDetector uses HitTestBehavior.opaque, which consumes the tap
//   event so it never reaches the parent InkWell card navigation.
// ---------------------------------------------------------------------------
class TappableEllipsisText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final Responsive r;
  final int maxLinesCollapsed;

  const TappableEllipsisText(
    this.text, {
    super.key,
    this.style,
    required this.r,
    this.maxLinesCollapsed = 1,
  });

  @override
  State<TappableEllipsisText> createState() => _TappableEllipsisTextState();
}

class _TappableEllipsisTextState extends State<TappableEllipsisText> {
  bool _isExpanded = false;

  /// Measure whether [text] would overflow [maxWidth] given [style].
  /// Uses MediaQuery textScaler so the result matches what Flutter renders.
  bool _doesOverflow(BuildContext ctx, double maxWidth) {
    if (maxWidth <= 0 || maxWidth.isInfinite) return false;

    // Merge widget style on top of the ambient DefaultTextStyle.
    final defaultStyle = DefaultTextStyle.of(ctx).style;
    final resolved = defaultStyle.merge(widget.style);

    // Honour the device text-scale factor exactly as Flutter does.
    final textScaler = MediaQuery.textScalerOf(ctx);

    final span = TextSpan(text: widget.text, style: resolved);
    final tp = TextPainter(
      text: span,
      maxLines: widget.maxLinesCollapsed,
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout(maxWidth: maxWidth);

    return tp.didExceedMaxLines;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (ctx, constraints) {
        final overflows = _doesOverflow(ctx, constraints.maxWidth);

        if (!overflows) {
          return Text(
            widget.text,
            style: widget.style,
            maxLines: widget.maxLinesCollapsed,
            overflow: TextOverflow.ellipsis,
          );
        }

        // Overflowing — make it tappable. Dotted underline signals
        // "tap to expand". GestureDetector absorbs the tap so the parent
        // card's InkWell navigation does NOT fire.
        final baseColor = widget.style?.color ?? const Color(0xFF6B7280);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _isExpanded = !_isExpanded),
          child: Text(
            widget.text,
            style: (widget.style ?? const TextStyle()).copyWith(
              decoration: TextDecoration.underline,
              decorationStyle: TextDecorationStyle.dotted,
              decorationColor: baseColor.withOpacity(0.45),
            ),
            maxLines: _isExpanded ? null : widget.maxLinesCollapsed,
            overflow:
                _isExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// ExpandableText — thin alias kept for all existing call-sites in this file.
// ---------------------------------------------------------------------------
class ExpandableText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final Responsive r;
  final int maxLinesCollapsed;

  const ExpandableText(
    this.text, {
    super.key,
    this.style,
    required this.r,
    this.maxLinesCollapsed = 1,
  });

  @override
  Widget build(BuildContext context) {
    return TappableEllipsisText(
      text,
      style: style,
      r: r,
      maxLinesCollapsed: maxLinesCollapsed,
    );
  }
}
