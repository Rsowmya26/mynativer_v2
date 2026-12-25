// lib/screens/OfferSmartReach/smart_reach_report_screen.dart
//
// Offer Smart Reach Report screen
// ─────────────────────────────────────────────────────────────────────────
// Dashboard for GetSmartReachReport.php — how many SmartReach
// communications were logged, broken down by campaign, by employee, and
// by day, with per-channel (push/whatsapp/sms/email/call) counts.
//
// Uses the app's shared ApiService (lib/services/api_service.dart) — same
// pattern as smart_reach_screen.dart:
//
//   final res = await _api.callApi(
//     requestTag: 'get_smart_reach_report',
//     vcon: {'from_date': ..., 'to_date': ...},
//     requireAuth: true,
//   );
//   final content = res['content'] as Map<String, dynamic>? ?? {};
//
// Calls used:
//   1) requestTag: 'get_smart_reach_campaigns'   vcon: {status: 'all'}
//      → populates the campaign filter dropdown (same call
//        smart_reach_screen.dart uses for its campaign selector).
//        status: 'all' ensures campaigns of every status show up here,
//        not just active ones.
//   2) requestTag: 'get_smart_reach_report'      vcon: {from_date, to_date,
//      campaign_id?, user_id?, employee_id?}
//      → the report itself. Its response also carries an all-time,
//        unfiltered "employees" roster (employee_id + employee_name) that
//        this screen uses to populate the employee filter dropdown, so no
//        separate employee-list call is needed.
//
// GetSmartReachReport.php requires at least one filter (date range,
// campaign_id, user_id, or employee_id) — this screen always sends a date
// range (defaulting to "today"), so every call it makes is valid.
// ─────────────────────────────────────────────────────────────────────────

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../../services/api_service.dart';
import 'OfferSmartReachScreen.dart';

// ─────────────────────────────────────────────────────────────────────────
// DATE FORMATTING HELPERS — shared display format across this screen:
// "8 Aug 2026" (no leading zero on day).
// ─────────────────────────────────────────────────────────────────────────
const List<String> _monthAbbr = [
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

/// Formats a [DateTime] as "8 Aug 2026".
String fmtDisplayDate(DateTime d) =>
    '${d.day} ${_monthAbbr[d.month - 1]} ${d.year}';

/// Formats an API date string ("YYYY-MM-DD" or "YYYY-MM-DD HH:mm:ss") as
/// "8 Aug 2026". Falls back to the raw string if it can't be parsed.
String fmtApiDateString(String raw) {
  if (raw.isEmpty) return raw;
  try {
    final datePart = raw.split(' ').first;
    final parts = datePart.split('-');
    if (parts.length != 3) return raw;
    final y = int.parse(parts[0]);
    final m = int.parse(parts[1]);
    final d = int.parse(parts[2]);
    return '$d ${_monthAbbr[m - 1]} $y';
  } catch (_) {
    return raw;
  }
}

class SmartReachReportScreen extends StatefulWidget {
  /// true when shown inside a tab (e.g. the Notifications & Campaigns
  /// dashboard): hides this screen's own back/title bar and Scaffold.
  final bool embedded;
  const SmartReachReportScreen({super.key, this.embedded = false});

  @override
  State<SmartReachReportScreen> createState() => _SmartReachReportScreenState();
}

enum _ReportTab { campaigns, employees, daily }

class _SmartReachReportScreenState extends State<SmartReachReportScreen> {
  final ApiService _api = ApiService();

  // ── Filters ────────────────────────────────────────────────────────────
  // Date range is optional — leaving both blank is fine as long as a
  // campaign or employee filter is applied instead.
  DateTime? _fromDate;
  DateTime? _toDate;
  _Campaign? _selectedCampaign;
  _EmployeeOption? _selectedEmployee;
  // Status filter is optional: active | pending | completed | cancelled | all
  String? _selectedStatus;

  // Options shown in the status filter dropdown (value, display label).
  static const List<MapEntry<String, String>> _statusOptions = [
    MapEntry('active', 'Active'),
    MapEntry('pending', 'Pending'),
    MapEntry('completed', 'Completed'),
    MapEntry('cancelled', 'Cancelled'),
    MapEntry('all', 'All'),
  ];

  // ── Campaign autocomplete field (inline, below the date row) ───────────
  final TextEditingController _campaignFieldController =
      TextEditingController();
  final FocusNode _campaignFieldFocus = FocusNode();

  // ── Campaign dropdown source ──────────────────────────────────────────
  List<_Campaign> _campaigns = [];
  bool _campaignsLoading = true;

  // ── Report data ────────────────────────────────────────────────────────
  bool _reportLoading = true;
  String _reportError = '';
  _ReportSummary? _summary;
  List<_CampaignRow> _byCampaign = [];
  List<_EmployeeRow> _byEmployee = [];
  List<_DateRow> _byDate = [];
  List<_EmployeeOption> _employees = [];

  _ReportTab _activeTab = _ReportTab.campaigns;

  // ── Campaign status update (tap the status badge on a campaign card) ───
  // Holds the campaign_id currently being updated so we can show a spinner
  // on that one card and block double-taps while the request is in flight.
  String? _updatingCampaignId;

  // ── Design tokens (matches smart_reach_screen.dart / employee_screen.dart) ──
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);

  @override
  void initState() {
    super.initState();
    // Default date range: last 7 days up to today.
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _toDate = today;
    _fromDate = today.subtract(const Duration(days: 7));
    _loadCampaigns();
    _loadReport();
  }

  @override
  void dispose() {
    _campaignFieldController.dispose();
    _campaignFieldFocus.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────
  // DATA LOADING
  // ─────────────────────────────────────────────────────────────────────

  Future<void> _loadCampaigns() async {
    if (!mounted) return;
    setState(() => _campaignsLoading = true);
    try {
      final res = await _api.callApi(
        requestTag: 'get_smart_reach_campaigns',
        vcon: const {'status': 'all'},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Request failed');
      }
      final rawList = (content['data'] as List?) ?? [];
      final campaigns =
          rawList
              .whereType<Map>()
              .map((e) => _Campaign.fromJson(Map<String, dynamic>.from(e)))
              .toList();
      if (!mounted) return;
      setState(() {
        _campaigns = campaigns;
        _campaignsLoading = false;
        if (_selectedCampaign != null &&
            !campaigns.contains(_selectedCampaign)) {
          _selectedCampaign = null;
        }
      });
    } catch (_) {
      // Campaign dropdown is a filter convenience, not core to the report —
      // fail quietly and just leave it as "All campaigns".
      if (!mounted) return;
      setState(() => _campaignsLoading = false);
    }
  }

  String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// GetSmartReachReport.php requires at least one filter. True when the
  /// user hasn't picked a date range, campaign, or employee.
  bool get _hasNoFilters =>
      _fromDate == null &&
      _toDate == null &&
      _selectedCampaign == null &&
      _selectedEmployee == null;

  Future<void> _loadReport() async {
    if (!mounted) return;

    if (_hasNoFilters) {
      setState(() {
        _reportLoading = false;
        _reportError = '';
        _summary = null;
        _byCampaign = [];
        _byEmployee = [];
        _byDate = [];
      });
      return;
    }

    setState(() {
      _reportLoading = true;
      _reportError = '';
    });

    try {
      final vcon = <String, dynamic>{
        if (_fromDate != null) 'from_date': _fmtDate(_fromDate!),
        if (_toDate != null) 'to_date': _fmtDate(_toDate!),
        if (_selectedCampaign != null)
          'campaign_id': _selectedCampaign!.campaignId,
        if (_selectedEmployee != null)
          'employee_id': _selectedEmployee!.employeeId,
        if (_selectedStatus != null) 'status': _selectedStatus,
      };

      final res = await _api.callApi(
        requestTag: 'get_smart_reach_report',
        vcon: vcon,
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Request failed');
      }

      final summaryJson = content['summary'] as Map<String, dynamic>? ?? {};
      final summary = _ReportSummary.fromJson(summaryJson);

      final byCampaign =
          ((content['by_campaign'] as List?) ?? [])
              .whereType<Map>()
              .map((e) => _CampaignRow.fromJson(Map<String, dynamic>.from(e)))
              .toList();

      final byEmployee =
          ((content['by_employee'] as List?) ?? [])
              .whereType<Map>()
              .map((e) => _EmployeeRow.fromJson(Map<String, dynamic>.from(e)))
              .toList();

      final byDate =
          ((content['by_date'] as List?) ?? [])
              .whereType<Map>()
              .map((e) => _DateRow.fromJson(Map<String, dynamic>.from(e)))
              .toList();

      // All-time, unfiltered roster from the API — used to populate the
      // employee filter dropdown regardless of the currently applied filters.
      final employees =
          ((content['employees'] as List?) ?? [])
              .whereType<Map>()
              .map(
                (e) => _EmployeeOption.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList();

      if (!mounted) return;
      setState(() {
        _summary = summary;
        _byCampaign = byCampaign;
        _byEmployee = byEmployee;
        _byDate = byDate;
        _employees = employees;
        if (_selectedEmployee != null &&
            !employees.contains(_selectedEmployee)) {
          _selectedEmployee = null;
        }
        _reportLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _reportError = e.toString().replaceFirst('Exception: ', '');
        _reportLoading = false;
      });
    }
  }

  Future<void> _refresh() async {
    await Future.wait([_loadCampaigns(), _loadReport()]);
  }

  // Opens a custom date-picker dialog (CalendarDatePicker + Clear/Cancel/OK
  // actions). "Clear date" replaces the old per-field close (×) button and
  // clears BOTH the from and to dates at once.
  Future<void> _pickDate({required bool isFrom}) async {
    final now = DateTime.now();
    DateTime tempSelected =
        (isFrom ? _fromDate : _toDate) ??
        (isFrom ? (_toDate ?? now) : (_fromDate ?? now));

    final result = await showDialog<_DatePickResult>(
      context: context,
      builder: (ctx) {
        return Theme(
          data: Theme.of(ctx).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _accent,
              onPrimary: _white,
              surface: _white,
              onSurface: _ink,
            ),
          ),
          child: StatefulBuilder(
            builder: (ctx, setDialogState) {
              return Dialog(
                backgroundColor: _white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CalendarDatePicker(
                        initialDate: tempSelected,
                        firstDate: DateTime(2020, 1, 1),
                        lastDate: now,
                        onDateChanged: (d) => tempSelected = d,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            TextButton(
                              onPressed:
                                  () => Navigator.pop(
                                    ctx,
                                    const _DatePickResult.clear(),
                                  ),
                              child: const Text(
                                'Clear date',
                                style: TextStyle(
                                  color: _danger,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Row(
                              children: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('Cancel'),
                                ),
                                TextButton(
                                  onPressed:
                                      () => Navigator.pop(
                                        ctx,
                                        _DatePickResult.picked(tempSelected),
                                      ),
                                  child: const Text(
                                    'OK',
                                    style: TextStyle(
                                      color: _accent,
                                      fontWeight: FontWeight.w700,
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
              );
            },
          ),
        );
      },
    );

    if (result == null) return;

    if (result.cleared) {
      // Clearing from the picker clears BOTH date fields.
      setState(() {
        _fromDate = null;
        _toDate = null;
      });
      _loadReport();
      return;
    }

    final picked = result.date!;
    setState(() {
      if (isFrom) {
        _fromDate = picked;
        if (_toDate != null && _fromDate!.isAfter(_toDate!)) {
          _toDate = _fromDate;
        }
      } else {
        _toDate = picked;
        if (_fromDate != null && _toDate!.isBefore(_fromDate!)) {
          _fromDate = _toDate;
        }
      }
    });
    _loadReport();
  }

  void _shiftDate({required bool isFrom, required int days}) {
    final now = DateTime.now();
    setState(() {
      if (isFrom) {
        _fromDate = (_fromDate ?? now).add(Duration(days: days));
        if (_toDate != null && _fromDate!.isAfter(_toDate!)) {
          _toDate = _fromDate;
        }
      } else {
        _toDate = (_toDate ?? now).add(Duration(days: days));
        if (_fromDate != null && _toDate!.isBefore(_fromDate!)) {
          _fromDate = _toDate;
        }
      }
    });
    _loadReport();
  }

  // ─────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return Material(
        color: _surface,
        child: Column(
          children: [
            Container(
              color: _white,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: _buildFilterPanel(),
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            Container(
              color: _white,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: _buildFilterPanel(),
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
            onPressed: () => Navigator.pop(context),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Smart Reach Report',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                    letterSpacing: -0.3,
                  ),
                ),
                if (!_reportLoading && _summary != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    '${_summary!.total} communications',
                    style: const TextStyle(
                      fontSize: 12,
                      color: _inkLight,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: _accent, size: 22),
            onPressed: (_reportLoading) ? null : _refresh,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  // ── Filter panel: date range (optional) + tune button on top row,
  // campaign autocomplete field inline underneath ────────────────────────
  Widget _buildFilterPanel() {
    final hasSheetFilters =
        _selectedEmployee != null || _selectedStatus != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _dateChip(label: 'From', date: _fromDate, isFrom: true),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _dateChip(label: 'To', date: _toDate, isFrom: false),
            ),
            const SizedBox(width: 10),
            GestureDetector(
              onTap: _openFilterSheet,
              child: Container(
                height: 48,
                width: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: hasSheetFilters ? _accentSoft : _white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: hasSheetFilters ? _accent : _border,
                  ),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 20,
                      color: hasSheetFilters ? _accent : _inkLight,
                    ),
                    if (hasSheetFilters)
                      Positioned(
                        right: -3,
                        top: -3,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: _accent,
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
        const SizedBox(height: 10),
        _buildCampaignAutocompleteField(),
      ],
    );
  }

  // ── Date chip: prev/next-day arrows + tap-to-open picker. No "From"/"To"
  // label and no per-field close (×) button — clearing is done from the
  // "Clear date" action inside the date-picker dialog (clears both fields).
  // Uses FittedBox so the date text never truncates/cuts off. ────────────
  Widget _dateChip({
    required String label,
    required DateTime? date,
    required bool isFrom,
  }) {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => _shiftDate(isFrom: isFrom, days: -1),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              child: const Icon(
                Icons.chevron_left_rounded,
                size: 16,
                color: _accent,
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => _pickDate(isFrom: isFrom),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.calendar_today_rounded,
                    size: 12,
                    color: date != null ? _accent : _inkLighter,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        date != null ? fmtDisplayDate(date) : 'Any date',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: date != null ? _ink : _inkLighter,
                          fontWeight: FontWeight.w700,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          GestureDetector(
            onTap: () => _shiftDate(isFrom: isFrom, days: 1),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              child: const Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: _accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Campaign filter: inline autocomplete field below the date row.
  // Typing searches the campaign list by name; white dropdown, square
  // option cards (matches the channel-count chip styling elsewhere). ─────
  Widget _buildCampaignAutocompleteField() {
    return Autocomplete<_Campaign>(
      displayStringForOption: (c) => c.campaignName,
      optionsBuilder: (textValue) {
        if (textValue.text.isEmpty) return _campaigns;
        final q = textValue.text.toLowerCase();
        return _campaigns.where(
          (c) => c.campaignName.toLowerCase().contains(q),
        );
      },
      onSelected: (c) {
        setState(() => _selectedCampaign = c);
        _loadReport();
      },
      fieldViewBuilder: (context, controller, focusNode, onSubmitted) {
        // Keep the visible text in sync with the current selection —
        // Autocomplete clears its own controller on rebuild otherwise.
        if (_selectedCampaign == null && controller.text.isNotEmpty) {
          controller.text = '';
        } else if (_selectedCampaign != null &&
            controller.text != _selectedCampaign!.campaignName) {
          controller.text = _selectedCampaign!.campaignName;
        }
        return Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: Row(
            children: [
              Icon(Icons.campaign_outlined, size: 18, color: _inkLighter),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  onSubmitted: (_) => onSubmitted(),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText:
                        _campaignsLoading
                            ? 'Loading campaigns…'
                            : 'All campaigns — search by name',
                    hintStyle: const TextStyle(
                      fontSize: 14,
                      color: _inkLighter,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _ink,
                  ),
                ),
              ),
              if (_selectedCampaign != null)
                GestureDetector(
                  onTap: () {
                    controller.clear();
                    setState(() => _selectedCampaign = null);
                    _loadReport();
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: _inkLighter,
                    ),
                  ),
                )
              else
                const Icon(Icons.search_rounded, size: 18, color: _inkLighter),
            ],
          ),
        );
      },
      optionsViewBuilder: (context, onSelected, options) {
        final optionsList = options.toList();
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            color: _white,
            elevation: 4,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: MediaQuery.of(context).size.width - 32,
              constraints: const BoxConstraints(maxHeight: 280),
              decoration: BoxDecoration(
                color: _white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              padding: const EdgeInsets.all(8),
              child:
                  optionsList.isEmpty
                      ? const Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 10,
                        ),
                        child: Text(
                          'No campaigns match',
                          style: TextStyle(
                            fontSize: 13,
                            color: _inkLight,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                      : ListView.separated(
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        itemCount: optionsList.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, index) {
                          final c = optionsList[index];
                          return GestureDetector(
                            onTap: () => onSelected(c),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 11,
                              ),
                              decoration: BoxDecoration(
                                color: _white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: _border),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    margin: const EdgeInsets.only(right: 9),
                                    decoration: BoxDecoration(
                                      color:
                                          c.status.toLowerCase() == 'active'
                                              ? _success
                                              : _inkLighter,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      c.campaignName,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: _ink,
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
  }

  // ── Filter bottom sheet: status + employee dropdowns ────────────────────
  Future<void> _openFilterSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Container(
                decoration: const BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: _border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Filters',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Status',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _inkLight,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildStatusDropdown(setModalState),
                    const SizedBox(height: 16),
                    const Text(
                      'Employee',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _inkLight,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildEmployeeDropdown(setModalState),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              setModalState(() {});
                              setState(() {
                                _selectedStatus = null;
                                _selectedEmployee = null;
                              });
                            },
                            child: Container(
                              height: 46,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: _border),
                              ),
                              child: const Text(
                                'Reset',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _inkLight,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: GestureDetector(
                            onTap: () {
                              Navigator.pop(ctx);
                              _loadReport();
                            },
                            child: Container(
                              height: 46,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _accent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                'Apply Filters',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _white,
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
            );
          },
        );
      },
    );
  }

  Widget _buildStatusDropdown(StateSetter setModalState) {
    Widget radioOption(String key, String label) {
      final isAll = key == 'all';
      final selected = isAll ? _selectedStatus == null : _selectedStatus == key;
      return GestureDetector(
        onTap: () {
          setState(() => _selectedStatus = isAll ? null : key);
          setModalState(() {});
        },
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: 20,
                color: selected ? _accent : _inkLighter,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: selected ? _ink : _inkLight,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Two options per row.
    final rows = <Widget>[];
    for (int i = 0; i < _statusOptions.length; i += 2) {
      final first = _statusOptions[i];
      final second =
          i + 1 < _statusOptions.length ? _statusOptions[i + 1] : null;
      rows.add(
        Row(
          children: [
            Expanded(child: radioOption(first.key, first.value)),
            if (second != null)
              Expanded(child: radioOption(second.key, second.value))
            else
              const Expanded(child: SizedBox.shrink()),
          ],
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }

  Widget _buildEmployeeDropdown(StateSetter setModalState) {
    return Container(
      width: double.infinity,
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _selectedEmployee != null ? _accent : _border,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<_EmployeeOption?>(
          isExpanded: true,
          dropdownColor: _white,
          value: _selectedEmployee,
          hint: Row(
            children: [
              const Icon(Icons.badge_outlined, size: 18, color: _inkLighter),
              const SizedBox(width: 10),
              Text(
                _employees.isEmpty && _reportLoading
                    ? 'Loading employees…'
                    : 'All employees',
                style: const TextStyle(
                  fontSize: 14,
                  color: _inkLighter,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: _inkLight),
          items: [
            const DropdownMenuItem<_EmployeeOption?>(
              value: null,
              child: Text(
                'All employees',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: _ink,
                ),
              ),
            ),
            ..._employees.map((e) {
              return DropdownMenuItem<_EmployeeOption?>(
                value: e,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: Text(
                    e.employeeName.isEmpty ? e.employeeId : e.employeeName,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: _ink,
                    ),
                  ),
                ),
              );
            }),
          ],
          onChanged: (e) {
            setState(() => _selectedEmployee = e);
            setModalState(() {});
          },
        ),
      ),
    );
  }

  // ── Body ─────────────────────────────────────────────────────────────
  Widget _buildBody() {
    if (_reportLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_reportError.isNotEmpty) {
      return _buildErrorState(_reportError, _loadReport);
    }
    if (_hasNoFilters) {
      return _buildEmptyState(
        icon: Icons.filter_alt_outlined,
        title: 'Pick a filter to see a report',
        subtitle: 'Choose a date range, campaign, or employee above.',
      );
    }
    final summary = _summary;
    if (summary == null || summary.total == 0) {
      // A campaign is picked in the dropdown but it has no entries yet →
      // instead of a dead end, offer a button that opens the Smart Reach
      // screen (customers list) for that campaign.
      final picked = _selectedCampaign;
      if (picked != null) {
        return _buildEmptyState(
          icon: Icons.campaign_outlined,
          title: 'No communications yet',
          subtitle: '"${picked.campaignName}" has no entries in this range.',
          action: ElevatedButton.icon(
            onPressed: () => _openCampaignById(picked.campaignId),
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: const Text('Move to campaign'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _accent,
              foregroundColor: _white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
      }
      return _buildEmptyState(
        icon: Icons.insights_outlined,
        title: 'No communications found',
        subtitle: 'Try widening the date range or clearing a filter.',
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      color: _accent,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSummaryCard(summary),
            const SizedBox(height: 18),
            _buildTabSelector(),
            const SizedBox(height: 12),
            _buildTabContent(),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard(_ReportSummary summary) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (int i = 0; i < _channelMeta.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Center(
                    child: _channelSquareCard(
                      _channelMeta[i],
                      summary.channelTotals[_channelMeta[i].key] ?? 0,
                      summary.total,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ── Channel tile matching the customer-card badge style: a compact
  // colored icon badge on top, with the "count/total" fraction underneath
  // (not colored, not boxed) — no outer card/border around the pair. ────
  Widget _channelSquareCard(_ChannelMeta meta, int count, int total) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: meta.color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: FaIcon(meta.icon as FaIconData?, size: 17, color: meta.color),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: 48,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$count/$total',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
              maxLines: 1,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTabSelector() {
    Widget pill(_ReportTab tab, String label, IconData icon) {
      final active = _activeTab == tab;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _activeTab = tab),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: active ? _white : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 15, color: active ? _ink : _inkLight),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: active ? _ink : _inkLight,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          pill(_ReportTab.campaigns, 'Campaigns', Icons.campaign_outlined),
          pill(_ReportTab.employees, 'Employees', Icons.badge_outlined),
          pill(_ReportTab.daily, 'Daily', Icons.calendar_month_outlined),
        ],
      ),
    );
  }

  Widget _buildTabContent() {
    switch (_activeTab) {
      case _ReportTab.campaigns:
        if (_byCampaign.isEmpty) {
          return _buildInlineEmpty('No campaign activity in this range.');
        }
        return Column(
          children: [
            for (final row in _byCampaign) ...[
              _buildCampaignCard(row),
              const SizedBox(height: 10),
            ],
          ],
        );
      case _ReportTab.employees:
        if (_byEmployee.isEmpty) {
          return _buildInlineEmpty('No employee activity in this range.');
        }
        return Column(
          children: [
            for (final row in _byEmployee) ...[
              _buildEmployeeCard(row),
              const SizedBox(height: 10),
            ],
          ],
        );
      case _ReportTab.daily:
        if (_byDate.isEmpty) {
          return _buildInlineEmpty('No daily activity in this range.');
        }
        return Column(
          children: [
            for (final row in _byDate) ...[
              _buildDateCard(row),
              const SizedBox(height: 10),
            ],
          ],
        );
    }
  }

  Widget _buildInlineEmpty(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Text(
          message,
          style: const TextStyle(fontSize: 13, color: _inkLight),
        ),
      ),
    );
  }

  // Campaign statuses this screen can set. Kept in sync with
  // UpdateSmartReachCampaign.php's VALID_CAMPAIGN_STATUSES.
  static const List<String> _campaignStatusOptions = [
    'active',
    'pending',
    'completed',
    'cancelled',
  ];

  /// Display label for a campaign status — "completed" (as stored) shows
  /// as "Completed". The underlying value sent to/from the API stays
  /// lowercase; this only affects what's rendered.
  String _campaignStatusLabel(String status) {
    if (status.isEmpty) return status;
    return status[0].toUpperCase() + status.substring(1).toLowerCase();
  }

  Color _campaignStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'active':
        return _success;
      case 'pending':
        return _warning;
      case 'completed':
        return _accent;
      case 'cancelled':
        return _danger;
      default:
        return _inkLighter;
    }
  }

  Widget _buildCampaignCard(_CampaignRow row) {
    final hasRange =
        row.campaignFromDate.isNotEmpty && row.campaignToDate.isNotEmpty;
    final statusColor = _campaignStatusColor(row.status);
    return _RowCard(
      leadingIcon: Icons.campaign_rounded,
      leadingColor: statusColor,
      title: row.campaignName,
      subtitle:
          hasRange
              ? '${fmtApiDateString(row.campaignFromDate)} → ${fmtApiDateString(row.campaignToDate)}  ·  ${row.createdByName}'
              : row.createdByName,
      total: row.total,
      channelCounts: row.channelCounts,
      badge: _campaignStatusLabel(row.status),
      badgeColor: statusColor,
      badgeLoading: _updatingCampaignId == row.campaignId,
      onBadgeTap:
          _updatingCampaignId != null
              ? null
              : () => _openCampaignStatusSheet(row),
      onCardTap: () => _openCampaignDetail(row),
    );
  }

  // ── Tap a campaign card → drill into that campaign's customers on the
  // Smart Reach screen. Passed in "admin" mode with the campaign_id so
  // that screen loads locked to this campaign — no switching campaigns
  // from there. ────────────────────────────────────────────────────────
  void _openCampaignDetail(_CampaignRow row) =>
      _openCampaignById(row.campaignId);

  void _openCampaignById(String campaignId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SmartReachScreen(campaignId: campaignId),
      ),
    );
  }

  // ── Tap the status badge → pick a new status → call update_campaign ────
  Future<void> _openCampaignStatusSheet(_CampaignRow row) async {
    final currentStatus = row.status.toLowerCase();
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return SafeArea(
          child: Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.campaignName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Set campaign status',
                  style: TextStyle(fontSize: 12, color: _inkLight),
                ),
                const SizedBox(height: 12),
                for (final status in _campaignStatusOptions) ...[
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(status),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color:
                            status == currentStatus
                                ? _campaignStatusColor(status).withOpacity(0.10)
                                : _white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color:
                              status == currentStatus
                                  ? _campaignStatusColor(status)
                                  : _border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(right: 10),
                            decoration: BoxDecoration(
                              color: _campaignStatusColor(status),
                              shape: BoxShape.circle,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              status[0].toUpperCase() + status.substring(1),
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color:
                                    status == currentStatus
                                        ? _campaignStatusColor(status)
                                        : _ink,
                              ),
                            ),
                          ),
                          if (status == currentStatus)
                            Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: _campaignStatusColor(status),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (status != _campaignStatusOptions.last)
                    const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        );
      },
    );

    if (selected == null || selected == currentStatus) return;
    await _updateCampaignStatus(row, selected);
  }

  Future<void> _updateCampaignStatus(_CampaignRow row, String newStatus) async {
    if (!mounted) return;
    setState(() => _updatingCampaignId = row.campaignId);

    try {
      final res = await _api.callApi(
        requestTag: 'update_campaign',
        vcon: {'campaign_id': row.campaignId, 'status': newStatus},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Request failed');
      }

      if (!mounted) return;
      setState(() {
        final idx = _byCampaign.indexWhere(
          (c) => c.campaignId == row.campaignId,
        );
        if (idx != -1) {
          _byCampaign[idx] = _byCampaign[idx].copyWith(status: newStatus);
        }
      });

      // Keep the filter dropdown's campaign list in sync too.
      unawaited(_loadCampaigns());

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Campaign marked as $newStatus'),
            backgroundColor: _campaignStatusColor(newStatus),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not update status: ${e.toString()}'),
          backgroundColor: _danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _updatingCampaignId = null);
    }
  }

  Widget _buildEmployeeCard(_EmployeeRow row) {
    return _RowCard(
      leadingIcon: Icons.person_rounded,
      leadingColor: _accent,
      title: row.employeeName.isEmpty ? row.employeeId : row.employeeName,
      subtitle: row.employeeId,
      total: row.total,
      channelCounts: row.channelCounts,
    );
  }

  Widget _buildDateCard(_DateRow row) {
    return _RowCard(
      leadingIcon: Icons.today_rounded,
      leadingColor: _warning,
      title: fmtApiDateString(row.date),
      subtitle: null,
      total: row.total,
      channelCounts: row.channelCounts,
    );
  }

  Widget _buildErrorState(String message, Future<void> Function() onRetry) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _danger.withOpacity(0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                color: _danger,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Something went wrong',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
            const SizedBox(height: 18),
            GestureDetector(
              onTap: onRetry,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: _accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Retry',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? action,
  }) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _accent.withOpacity(0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: _accent, size: 36),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: _inkLight),
          ),
          if (action != null) ...[const SizedBox(height: 18), action],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// SHARED ROW CARD — used for campaign / employee / date breakdown rows
// ─────────────────────────────────────────────────────────────────────────
class _RowCard extends StatelessWidget {
  final IconData leadingIcon;
  final Color leadingColor;
  final String title;
  final String? subtitle;
  final int total;
  final Map<String, int> channelCounts;
  final String? badge;
  final Color? badgeColor;
  // When set, the badge becomes tappable (used by campaign cards to open the
  // status picker). Null means "not editable" — e.g. employee/date cards.
  final VoidCallback? onBadgeTap;
  // Shows a small spinner in place of the badge chevron while a status
  // update is in flight, and disables further taps via onBadgeTap being null.
  final bool badgeLoading;
  // When set, tapping anywhere on the card (outside the badge) triggers
  // this — used by campaign cards to drill into that campaign's customers.
  final VoidCallback? onCardTap;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF2F4FA);

  const _RowCard({
    required this.leadingIcon,
    required this.leadingColor,
    required this.title,
    required this.subtitle,
    required this.total,
    required this.channelCounts,
    this.badge,
    this.badgeColor,
    this.onBadgeTap,
    this.badgeLoading = false,
    this.onCardTap,
  });

  @override
  Widget build(BuildContext context) {
    final card = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: leadingColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(leadingIcon, size: 18, color: leadingColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: onBadgeTap,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: (badgeColor ?? _inkLight).withOpacity(
                                  0.12,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    badge!,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: badgeColor ?? _inkLight,
                                    ),
                                  ),
                                  if (badgeLoading) ...[
                                    const SizedBox(width: 5),
                                    SizedBox(
                                      width: 8,
                                      height: 8,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.4,
                                        valueColor: AlwaysStoppedAnimation(
                                          badgeColor ?? _inkLight,
                                        ),
                                      ),
                                    ),
                                  ] else if (onBadgeTap != null) ...[
                                    const SizedBox(width: 3),
                                    Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 12,
                                      color: badgeColor ?? _inkLight,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: _inkLight,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ..._channelMeta.map((m) {
                final count = channelCounts[m.key] ?? 0;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: m.color.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FaIcon(m.icon as FaIconData?, size: 11, color: m.color),
                      const SizedBox(width: 5),
                      Text(
                        '$count',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: m.color,
                        ),
                      ),
                    ],
                  ),
                );
              }),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Total',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: _inkLight,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '$total',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _ink,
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

    if (onCardTap == null) return card;
    return InkWell(
      onTap: onCardTap,
      borderRadius: BorderRadius.circular(16),
      child: card,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// CHANNEL METADATA — icon/color/label per communication_type, shared by the
// summary card and every row card so channels look the same everywhere.
// ─────────────────────────────────────────────────────────────────────────
class _ChannelMeta {
  final String key;
  final String label;
  final FaIconData icon; // <-- Change here
  final Color color;
  const _ChannelMeta(this.key, this.label, this.icon, this.color);
}

const List<_ChannelMeta> _channelMeta = [
  _ChannelMeta('push', 'Push', FontAwesomeIcons.bell, Color(0xFF8B5CF6)),
  _ChannelMeta(
    'whatsapp',
    'WhatsApp',
    FontAwesomeIcons.whatsapp,
    Color(0xFF25D366),
  ),
  _ChannelMeta('sms', 'SMS', FontAwesomeIcons.commentSms, Color(0xFF10B981)),
  _ChannelMeta('email', 'Email', FontAwesomeIcons.envelope, Color(0xFFF59E0B)),
  _ChannelMeta('call', 'Call', FontAwesomeIcons.phone, Color(0xFF3B82F6)),
];

Map<String, int> _channelCountsFromJson(Map<String, dynamic> j) {
  final out = <String, int>{};
  for (final m in _channelMeta) {
    final v = j[m.key];
    out[m.key] = v is int ? v : int.tryParse('$v') ?? 0;
  }
  return out;
}

// ─────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────

// Result of the custom date-picker dialog: either a picked date, or a
// "cleared" signal (user tapped "Clear date", which clears both fields).
class _DatePickResult {
  final DateTime? date;
  final bool cleared;

  const _DatePickResult.picked(DateTime d) : date = d, cleared = false;
  const _DatePickResult.clear() : date = null, cleared = true;
}

class _Campaign {
  final String campaignId;
  final String campaignName;
  final String status;

  _Campaign({
    required this.campaignId,
    required this.campaignName,
    required this.status,
  });

  factory _Campaign.fromJson(Map<String, dynamic> j) {
    return _Campaign(
      campaignId: j['campaign_id']?.toString() ?? '',
      campaignName: j['campaign_name']?.toString() ?? 'Unnamed campaign',
      status: j['status']?.toString() ?? 'unknown',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _Campaign && other.campaignId == campaignId;

  @override
  int get hashCode => campaignId.hashCode;
}

class _EmployeeOption {
  final String employeeId;
  final String employeeName;

  _EmployeeOption({required this.employeeId, required this.employeeName});

  factory _EmployeeOption.fromJson(Map<String, dynamic> j) {
    return _EmployeeOption(
      employeeId: j['employee_id']?.toString() ?? '',
      employeeName: j['employee_name']?.toString() ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _EmployeeOption && other.employeeId == employeeId;

  @override
  int get hashCode => employeeId.hashCode;
}

class _ReportSummary {
  final int total;
  final Map<String, int> channelTotals;

  _ReportSummary({required this.total, required this.channelTotals});

  factory _ReportSummary.fromJson(Map<String, dynamic> j) {
    final channelJson =
        j['channel_totals'] as Map<String, dynamic>? ?? const {};
    return _ReportSummary(
      total: (j['total_communications'] as num?)?.toInt() ?? 0,
      channelTotals: _channelCountsFromJson(channelJson),
    );
  }
}

class _CampaignRow {
  final String campaignId;
  final String campaignName;
  final String status;
  final String campaignFromDate;
  final String campaignToDate;
  final String createdBy;
  final String createdByName;
  final Map<String, int> channelCounts;
  final int total;

  _CampaignRow({
    required this.campaignId,
    required this.campaignName,
    required this.status,
    required this.campaignFromDate,
    required this.campaignToDate,
    required this.createdBy,
    required this.createdByName,
    required this.channelCounts,
    required this.total,
  });

  factory _CampaignRow.fromJson(Map<String, dynamic> j) {
    final channelJson =
        j['channel_counts'] as Map<String, dynamic>? ?? const {};
    return _CampaignRow(
      campaignId: j['campaign_id']?.toString() ?? '',
      campaignName: j['campaign_name']?.toString() ?? 'Unnamed campaign',
      status: j['status']?.toString() ?? 'unknown',
      campaignFromDate: j['campaign_from_date']?.toString() ?? '',
      campaignToDate: j['campaign_to_date']?.toString() ?? '',
      createdBy: j['created_by']?.toString() ?? '',
      createdByName: j['created_by_name']?.toString() ?? '',
      channelCounts: _channelCountsFromJson(channelJson),
      total: (j['total'] as num?)?.toInt() ?? 0,
    );
  }

  _CampaignRow copyWith({String? status}) {
    return _CampaignRow(
      campaignId: campaignId,
      campaignName: campaignName,
      status: status ?? this.status,
      campaignFromDate: campaignFromDate,
      campaignToDate: campaignToDate,
      createdBy: createdBy,
      createdByName: createdByName,
      channelCounts: channelCounts,
      total: total,
    );
  }
}

class _EmployeeRow {
  final String employeeId;
  final String employeeName;
  final Map<String, int> channelCounts;
  final int total;

  _EmployeeRow({
    required this.employeeId,
    required this.employeeName,
    required this.channelCounts,
    required this.total,
  });

  factory _EmployeeRow.fromJson(Map<String, dynamic> j) {
    final channelJson =
        j['channel_counts'] as Map<String, dynamic>? ?? const {};
    return _EmployeeRow(
      employeeId: j['employee_id']?.toString() ?? '',
      employeeName: j['employee_name']?.toString() ?? '',
      channelCounts: _channelCountsFromJson(channelJson),
      total: (j['total'] as num?)?.toInt() ?? 0,
    );
  }
}

class _DateRow {
  final String date;
  final Map<String, int> channelCounts;
  final int total;

  _DateRow({
    required this.date,
    required this.channelCounts,
    required this.total,
  });

  factory _DateRow.fromJson(Map<String, dynamic> j) {
    final channelJson =
        j['channel_counts'] as Map<String, dynamic>? ?? const {};
    return _DateRow(
      date: j['date']?.toString() ?? '',
      channelCounts: _channelCountsFromJson(channelJson),
      total: (j['total'] as num?)?.toInt() ?? 0,
    );
  }
}
