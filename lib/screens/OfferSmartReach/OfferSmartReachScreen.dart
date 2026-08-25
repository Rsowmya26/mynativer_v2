// lib/screens/smart_reach/smart_reach_screen.dart
//
// Offer Smart Reach screen
// ─────────────────────────────────────────────────────────────────────────
// Uses the app's shared ApiService (lib/services/api_service.dart) — same
// pattern as sales_intelligence_filter_screen.dart:
//
//   final res = await _api.callApi(
//     requestTag: 'get_smart_reach_campaigns',
//     vcon: const {},
//     requireAuth: true,
//   );
//   final content = res['content'] as Map<String, dynamic>? ?? {};
//
// ApiService owns the base URL, endpoint path, and acon (employee_id /
// session_id) — this screen never builds the request envelope or touches
// http directly, so there's no base URL / endpoint to configure here.
//
// Calls used:
//   1) requestTag: 'get_smart_reach_campaigns'   vcon: {}
//   2) requestTag: 'get_smart_reach_customers'   vcon: { 'campaign_id': ... }
// ─────────────────────────────────────────────────────────────────────────

// ─────────────────────────────────────────────────────────────────────────
// DEPENDENCY REQUIRED — add to pubspec.yaml under dependencies:
//   font_awesome_flutter: ^10.7.0
// then run: flutter pub get
// Used for the real WhatsApp brand icon + polished call/sms/email/bell
// icons in the customer card action row.
// ─────────────────────────────────────────────────────────────────────────

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';

class SmartReachScreen extends StatefulWidget {
  const SmartReachScreen({super.key, this.campaignId, this.isAdmin = false});

  // When set (with isAdmin true), the screen loads locked to this single
  // campaign — used when an admin drills in from the Smart Reach Report
  // screen's campaign list. The campaign selector is then read-only.
  final String? campaignId;
  final bool isAdmin;

  @override
  State<SmartReachScreen> createState() => _SmartReachScreenState();
}

class _SmartReachScreenState extends State<SmartReachScreen> {
  final ApiService _api = ApiService();

  // ── Campaigns ──────────────────────────────────────────────────────────
  List<_Campaign> _campaigns = [];
  _Campaign? _selectedCampaign;
  bool _campaignsLoading = true;
  String _campaignsError = '';

  // ── Customers (for the selected campaign) ─────────────────────────────
  List<_Customer> _customers = [];
  List<_Customer> _filteredCustomers = [];
  bool _customersLoading = false;
  String _customersError = '';

  // ── Pagination (matches StockEntryScreen's page / per_page pattern) ──
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalCount = 0;

  // Customer status summary strip (from 'customer_status_summary' in the
  // get_smart_reach_customers response) — total / pending / contacted /
  // converted / dropped counts for the selected campaign.
  bool _hasStatusSummary = false;
  int _summaryTotal = 0;
  int _summaryPending = 0;
  int _summaryContacted = 0;
  int _summaryConverted = 0;
  int _summaryDropped = 0;
  static const int _perPage = 25;

  // ── Search ─────────────────────────────────────────────────────────────
  // Server-side: the query text is sent to the backend as vcon.search
  // alongside campaign_id/status/followup filters, so results come back
  // already filtered (not just the current page's 25 rows). Debounced so
  // we don't fire a request on every keystroke.
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  Timer? _searchDebounce;
  static const Duration _searchDebounceDuration = Duration(milliseconds: 400);

  // ── Filters (sent to get_smart_reach_customers alongside campaign_id) ──
  String?
  _filterStatus; // null = All — 'pending'/'contacted'/'converted'/'dropped'
  bool? _filterFollowupRequired; // null = All
  DateTime? _filterFollowupDate;
  bool get _hasActiveFilters =>
      _filterStatus != null ||
      _filterFollowupRequired != null ||
      _filterFollowupDate != null;

  // Width of the campaign autocomplete field, captured in its
  // fieldViewBuilder so the options list below it can match it exactly.
  double _campaignFieldWidth = 280;

  // ── Content templates (front-end only — set via the "Set Content"
  // button next to search; used to prefill the send dialogs, still
  // editable per-customer before sending) ────────────────────────────────
  String _templatePushTitle = '';
  String _templatePushBody = '';
  String _templateEmailSubject = '';
  String _templateEmailBody = '';
  String _templateSmsMessage = '';
  String _templateWhatsappMessage = '';

  // ── Design tokens (matches employee_screen.dart) ──────────────────────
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
    if (widget.isAdmin && widget.campaignId != null) {
      // Admin drilled in from a specific campaign — seed a placeholder so
      // the UI (search bar, filters) isn't gated on the campaign list
      // resolving first; _loadCampaigns() fills in the real name below.
      _selectedCampaign = _Campaign(
        campaignId: widget.campaignId!,
        campaignName: '',
        fromDate: '',
        toDate: '',
        status: '',
        createdByName: '',
      );
      _loadCustomers(widget.campaignId!, page: 1);
    }
    _loadCampaigns();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────
  // DATA LOADING — uses the shared ApiService, same as every other screen
  // ─────────────────────────────────────────────────────────────────────

  Future<void> _loadCampaigns() async {
    if (!mounted) return;
    setState(() {
      _campaignsLoading = true;
      _campaignsError = '';
    });

    try {
      // Expected response.content:
      // { "error": false, "message": "...", "data": [ {campaign_id, campaign_name, ...} ], "total": n }
      final res = await _api.callApi(
        requestTag: 'get_smart_reach_campaigns',
        vcon: const {},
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
        if (widget.isAdmin && widget.campaignId != null) {
          // Locked to one campaign — pick up its full name/date/status
          // once the list resolves (customers were already requested).
          final match =
              campaigns
                  .where((c) => c.campaignId == widget.campaignId)
                  .toList();
          if (match.isNotEmpty) _selectedCampaign = match.first;
        } else if (_selectedCampaign != null) {
          // Keep whatever was selected (if it still exists in the new
          // list); don't auto-pick one — the person chooses from the
          // dropdown.
          final stillExists = campaigns.any(
            (c) => c.campaignId == _selectedCampaign!.campaignId,
          );
          if (!stillExists) _selectedCampaign = null;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _campaignsError = e.toString().replaceFirst('Exception: ', '');
        _campaignsLoading = false;
      });
    }
  }

  Future<void> _loadCustomers(String campaignId, {int? page}) async {
    if (!mounted) return;
    if (page != null) _currentPage = page;
    setState(() {
      _customersLoading = true;
      _customersError = '';
    });

    try {
      // Expected response.content:
      // { "error": false, "message": "...", "campaign": {...}, "data": [ {...} ], "pagination": {...} }
      final res = await _api.callApi(
        requestTag: 'get_smart_reach_customers',
        vcon: {
          'campaign_id': campaignId,
          'page': _currentPage,
          'per_page': _perPage,
          if (_searchQuery.trim().isNotEmpty) 'search': _searchQuery.trim(),
          if (_filterStatus != null) 'status': _filterStatus,
          // A follow-up date filter always implies followup_required:
          // true — the two are sent together so the backend gets the
          // same shape regardless of whether the "Required" toggle was
          // touched directly.
          if (_filterFollowupDate != null) ...{
            'followup_required': true,
            'followup_date': _fmtDateIso(_filterFollowupDate!),
          } else if (_filterFollowupRequired != null)
            'followup_required': _filterFollowupRequired,
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Request failed');
      }

      final rawList = (content['data'] as List?) ?? [];
      final customers =
          rawList
              .whereType<Map>()
              .map((e) => _Customer.fromJson(Map<String, dynamic>.from(e)))
              .toList();

      final pagination = content['pagination'] as Map<String, dynamic>?;
      if (pagination != null) {
        final p = _Pagination.fromJson(pagination);
        _currentPage = p.currentPage;
        _totalPages = p.totalPages;
        _totalCount = p.totalCount;
      } else {
        _totalPages = 1;
        _totalCount = customers.length;
      }

      final summaryJson =
          content['customer_status_summary'] as Map<String, dynamic>?;

      if (!mounted) return;
      setState(() {
        _customers = customers;
        // Backend already applied vcon.search (+ status/followup filters),
        // so what comes back IS the filtered set — no local re-filtering.
        _filteredCustomers = customers;
        _customersLoading = false;
        if (summaryJson != null) {
          _hasStatusSummary = true;
          _summaryTotal = _Customer._i(summaryJson['total_customers']);
          _summaryPending = _Customer._i(summaryJson['pending']);
          _summaryContacted = _Customer._i(summaryJson['contacted']);
          _summaryConverted = _Customer._i(summaryJson['converted']);
          _summaryDropped = _Customer._i(summaryJson['dropped']);
        } else {
          _hasStatusSummary = false;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _customersError = e.toString().replaceFirst('Exception: ', '');
        _customersLoading = false;
      });
    }
  }

  Future<void> _goToPage(int page) async {
    if (_selectedCampaign == null) return;
    if (page < 1 || page > _totalPages || page == _currentPage) return;
    if (_customersLoading) return;
    await _loadCustomers(_selectedCampaign!.campaignId, page: page);
  }

  Future<void> _onCampaignSelected(_Campaign campaign) async {
    if (campaign.campaignId == _selectedCampaign?.campaignId) return;
    _searchDebounce?.cancel();
    setState(() {
      _selectedCampaign = campaign;
      _searchQuery = '';
      _searchController.clear();
      _filterStatus = null;
      _filterFollowupRequired = null;
      _filterFollowupDate = null;
      _currentPage = 1;
      _totalPages = 1;
      _totalCount = 0;
      _hasStatusSummary = false;
    });
    await _loadCustomers(campaign.campaignId, page: 1);
  }

  // ── Filter bottom sheet (Status / Follow-up Required / Follow-up Date) ─
  Future<void> _openFilterSheet() async {
    if (_selectedCampaign == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select a campaign first'),
          backgroundColor: _danger,
        ),
      );
      return;
    }
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _CustomerFilterSheet(
            initialStatus: _filterStatus,
            initialFollowupRequired: _filterFollowupRequired,
            initialFollowupDate: _filterFollowupDate,
          ),
    );
    if (result == null) return; // dismissed without applying
    setState(() {
      _filterStatus = result['status'] as String?;
      _filterFollowupRequired = result['followupRequired'] as bool?;
      _filterFollowupDate = result['followupDate'] as DateTime?;
      _currentPage = 1;
    });
    await _loadCustomers(_selectedCampaign!.campaignId, page: 1);
  }

  Future<void> _refresh() async {
    if (_selectedCampaign != null) {
      await _loadCustomers(_selectedCampaign!.campaignId, page: _currentPage);
    } else {
      await _loadCampaigns();
    }
  }

  // Local re-filter — only used to keep _filteredCustomers in sync with
  // _customers right after an in-place optimistic update (e.g. bumping a
  // send count after a push/email goes out). Not used for the search box
  // itself anymore; that now goes to the backend via vcon.search.
  List<_Customer> _applySearch(List<_Customer> source, String query) {
    if (query.trim().isEmpty) return source;
    final q = query.trim().toLowerCase();
    return source
        .where(
          (c) =>
              c.username.toLowerCase().contains(q) ||
              c.mobileNumber.contains(q) ||
              c.clusterName.toLowerCase().contains(q),
        )
        .toList();
  }

  // Called on every keystroke in the search field. Updates the UI
  // immediately (so the clear button / label react instantly) and
  // debounces the actual backend request — get_smart_reach_customers is
  // re-fired with vcon.search set, resetting back to page 1.
  void _onSearchChanged(String query) {
    setState(() => _searchQuery = query);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(_searchDebounceDuration, () {
      if (_selectedCampaign == null) return;
      _loadCustomers(_selectedCampaign!.campaignId, page: 1);
    });
  }

  // Used by the search field's clear (×) button — skips the debounce so
  // clearing feels instant.
  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() => _searchQuery = '');
    if (_selectedCampaign != null) {
      _loadCustomers(_selectedCampaign!.campaignId, page: 1);
    }
  }

  Future<void> _callCustomer(String mobile) async {
    final uri = Uri(scheme: 'tel', path: mobile);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  // ── SMS (SMS action button) ─────────────────────────────────────────
  // Unlike push/email, SMS isn't sent through the backend — the message
  // is composed here, then handed off to the phone's own SMS app to
  // actually send (the log of it going out is recorded separately via
  // "Add Log" on the customer detail screen).
  Future<void> _openSmsDialog(_Customer c) async {
    if (c.mobileNumber.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This customer has no mobile number on file.'),
          backgroundColor: _danger,
        ),
      );
      return;
    }
    final result = await showDialog<Map<String, String>>(
      context: context,
      barrierDismissible: true,
      builder:
          (_) => _SmsDialog(
            customerName: c.username,
            initialMessage: _templateSmsMessage,
          ),
    );
    if (result == null) return; // cancelled
    final message = result['message'] ?? '';
    await _launchSms(c.mobileNumber, message);
  }

  Future<void> _launchSms(String mobile, String message) async {
    // NOTE: Uri(..., queryParameters: {...}) form-encodes the value,
    // which turns spaces into '+' — fine for a real HTTP query string
    // (decoded properly by a server), but many phones' SMS apps parse
    // the custom `sms:` scheme loosely and don't convert '+' back to
    // a space, so the message shows literal '+' signs. Building the
    // query manually with Uri.encodeComponent uses %20 for spaces
    // instead, which SMS apps handle correctly.
    final uri = Uri.parse('sms:$mobile?body=${Uri.encodeComponent(message)}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open the SMS app on this device.'),
          backgroundColor: _danger,
        ),
      );
    }
  }

  // ── WhatsApp (WhatsApp action button) ───────────────────────────────
  // Same idea as SMS: compose here, then hand off to the WhatsApp app —
  // this only covers the plain-text case. An image attached alongside
  // the message isn't something a wa.me link can carry, so that would
  // need the share sheet instead (a separate flow from this one).
  Future<void> _openWhatsappDialog(_Customer c) async {
    if (c.mobileNumber.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This customer has no mobile number on file.'),
          backgroundColor: _danger,
        ),
      );
      return;
    }
    final result = await showDialog<Map<String, String>>(
      context: context,
      barrierDismissible: true,
      builder:
          (_) => _WhatsappDialog(
            customerName: c.username,
            initialMessage: _templateWhatsappMessage,
          ),
    );
    if (result == null) return; // cancelled
    final message = result['message'] ?? '';
    await _launchWhatsapp(c.mobileNumber, message);
  }

  Future<void> _launchWhatsapp(String mobile, String message) async {
    // wa.me needs the FULL international number — country code + number,
    // digits only (no '+', spaces, or dashes). It does NOT look up the
    // phone's saved contacts to fill in a missing country code the way
    // the native dialer/SMS apps effectively do — a bare 10-digit local
    // number is rejected with "missing a country code or has the wrong
    // one" even if that same number is already saved on the device.
    //
    // Our stored mobile_number is a plain 10-digit Indian number with no
    // country code, so prepend '91' before building the link. If a
    // number ever does arrive already carrying a country code (11+
    // digits), leave it as-is instead of double-prefixing.
    var digits = mobile.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 10) {
      digits = '91$digits';
    }
    final uri = Uri.https('wa.me', '/$digits', {'text': message});
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open WhatsApp on this device.'),
          backgroundColor: _danger,
        ),
      );
    }
  }

  // ── Push notification (Notification action button) ────────────────────
  Future<void> _openPushNotificationDialog(_Customer c) async {
    if (c.smartReachCustomerId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This customer record is missing its ID. Pull to refresh and try again.',
          ),
          backgroundColor: _danger,
        ),
      );
      return;
    }
    try {
      final result = await showDialog<Map<String, String>>(
        context: context,
        barrierDismissible: true,
        builder:
            (_) => _PushNotificationDialog(
              customerName: c.username,
              initialTitle: _templatePushTitle,
              initialBody: _templatePushBody,
            ),
      );
      if (result == null) return; // cancelled
      await _sendPushNotification(
        c,
        title: result['title'] ?? '',
        body: result['body'] ?? '',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not open notification form: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
          backgroundColor: _danger,
        ),
      );
    }
  }

  Future<void> _sendPushNotification(
    _Customer c, {
    required String title,
    required String body,
  }) async {
    try {
      // Request shape:
      // { vcon: { smart_reach_customer_id, communication_type: 'push',
      //           push_title, push_body } }
      final res = await _api.callApi(
        requestTag: 'update_smart_reach_campaign_detail',
        vcon: {
          'smart_reach_customer_id': c.smartReachCustomerId,
          'communication_type': 'push',
          'push_title': title,
          'push_body': body,
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Request failed');
      }

      // Prefer the fresh counts the API sends back; fall back to a local
      // increment if the API doesn't echo the customer object.
      final customerJson = content['customer'] as Map<String, dynamic>?;
      final updatedPushCount =
          customerJson != null
              ? _Customer._i(customerJson['push_count'])
              : c.pushCount + 1;
      final customerMonthCounts = customerJson?['this_month_counts'] as Map?;
      final updatedMonthPushCount =
          customerMonthCounts != null
              ? _Customer._i(customerMonthCounts['push'])
              : c.monthPushCount + 1;

      if (!mounted) return;
      setState(() {
        _customers =
            _customers
                .map(
                  (x) =>
                      x.smartReachCustomerId == c.smartReachCustomerId
                          ? x.copyWith(
                            pushCount: updatedPushCount,
                            monthPushCount: updatedMonthPushCount,
                          )
                          : x,
                )
                .toList();
        _filteredCustomers = _applySearch(_customers, _searchQuery);
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(content['message']?.toString() ?? 'Notification sent'),
          backgroundColor: _success,
        ),
      );

      // Refresh the page so every count/eligibility/summary reflects what
      // the backend now has, not just the one customer we patched locally.
      if (_selectedCampaign != null) {
        await _loadCustomers(_selectedCampaign!.campaignId);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: _danger,
        ),
      );
    }
  }

  // ── Email (Email action button) ─────────────────────────────────────
  Future<void> _openEmailDialog(_Customer c) async {
    if (c.smartReachCustomerId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This customer record is missing its ID. Pull to refresh and try again.',
          ),
          backgroundColor: _danger,
        ),
      );
      return;
    }
    try {
      final result = await showDialog<Map<String, String>>(
        context: context,
        barrierDismissible: true,
        builder:
            (_) => _EmailDialog(
              customerName: c.username,
              initialSubject: _templateEmailSubject,
              initialBody: _templateEmailBody,
            ),
      );
      if (result == null) return; // cancelled
      await _sendEmail(
        c,
        subject: result['subject'] ?? '',
        body: result['body'] ?? '',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not open email form: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
          backgroundColor: _danger,
        ),
      );
    }
  }

  Future<void> _sendEmail(
    _Customer c, {
    required String subject,
    required String body,
  }) async {
    try {
      // Request shape:
      // { vcon: { smart_reach_customer_id, communication_type: 'email',
      //           email_subject, email_body } }
      final res = await _api.callApi(
        requestTag: 'update_smart_reach_campaign_detail',
        vcon: {
          'smart_reach_customer_id': c.smartReachCustomerId,
          'communication_type': 'email',
          'email_subject': subject,
          'email_body': body,
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Request failed');
      }

      final customerJson = content['customer'] as Map<String, dynamic>?;
      final updatedEmailCount =
          customerJson != null
              ? _Customer._i(customerJson['email_count'])
              : c.emailCount + 1;
      final customerMonthCounts = customerJson?['this_month_counts'] as Map?;
      final updatedMonthEmailCount =
          customerMonthCounts != null
              ? _Customer._i(customerMonthCounts['email'])
              : c.monthEmailCount + 1;

      if (!mounted) return;
      setState(() {
        _customers =
            _customers
                .map(
                  (x) =>
                      x.smartReachCustomerId == c.smartReachCustomerId
                          ? x.copyWith(
                            emailCount: updatedEmailCount,
                            monthEmailCount: updatedMonthEmailCount,
                          )
                          : x,
                )
                .toList();
        _filteredCustomers = _applySearch(_customers, _searchQuery);
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(content['message']?.toString() ?? 'Email sent'),
          backgroundColor: _success,
        ),
      );

      // Refresh the page so every count/eligibility/summary reflects what
      // the backend now has, not just the one customer we patched locally.
      if (_selectedCampaign != null) {
        await _loadCustomers(_selectedCampaign!.campaignId);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: _danger,
        ),
      );
    }
  }

  // ── Set Content (template) dialog — front-end only. Lets the user
  // pre-fill a default notification title/content and email
  // subject/body; these just prefill the per-customer dialogs above and
  // remain editable there before sending. ──────────────────────────────
  Future<void> _openSetContentDialog() async {
    final result = await showDialog<Map<String, String>>(
      context: context,
      barrierDismissible: true,
      builder:
          (_) => _ContentTemplateDialog(
            initialPushTitle: _templatePushTitle,
            initialPushBody: _templatePushBody,
            initialEmailSubject: _templateEmailSubject,
            initialEmailBody: _templateEmailBody,
            initialSmsMessage: _templateSmsMessage,
            initialWhatsappMessage: _templateWhatsappMessage,
          ),
    );
    if (result == null) return; // cancelled
    setState(() {
      _templatePushTitle = result['pushTitle'] ?? '';
      _templatePushBody = result['pushBody'] ?? '';
      _templateEmailSubject = result['emailSubject'] ?? '';
      _templateEmailBody = result['emailBody'] ?? '';
      _templateSmsMessage = result['smsMessage'] ?? '';
      _templateWhatsappMessage = result['whatsappMessage'] ?? '';
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Default content saved'),
        backgroundColor: _success,
      ),
    );
  }

  // ── Customer detail screen (tap anywhere on a card) ────────────────────
  Future<void> _openCustomerDetail(_Customer c) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => _CustomerDetailScreen(
              api: _api,
              customer: c,
              onCustomerUpdated: _applyCustomerUpdate,
            ),
      ),
    );
    // Coming back from the detail screen — refresh the list from the
    // server (keeps the current page/filters) so counts, status, and
    // any other server-side changes made while on that screen show up
    // immediately instead of relying only on the locally patched copy.
    if (_selectedCampaign != null) {
      await _loadCustomers(_selectedCampaign!.campaignId, page: _currentPage);
    }
  }

  void _applyCustomerUpdate(_Customer updated) {
    if (!mounted) return;
    setState(() {
      _customers =
          _customers
              .map(
                (x) =>
                    x.smartReachCustomerId == updated.smartReachCustomerId
                        ? updated
                        : x,
              )
              .toList();
      _filteredCustomers = _applySearch(_customers, _searchQuery);
    });
  }

  // 8 gradient pairs, colour derived from user_id — matches employee_screen style
  static const List<List<Color>> _avatarGradients = [
    [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
    [Color(0xFF10B981), Color(0xFF059669)],
    [Color(0xFFFF6B35), Color(0xFFEF4444)],
    [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
    [Color(0xFF14B8A6), Color(0xFF0D9488)],
    [Color(0xFFF59E0B), Color(0xFFD97706)],
    [Color(0xFFEC4899), Color(0xFFDB2777)],
    [Color(0xFF06B6D4), Color(0xFF0891B2)],
  ];

  List<Color> _gradientFor(String key) =>
      _avatarGradients[(key.isEmpty ? '?' : key).hashCode.abs() %
          _avatarGradients.length];

  // ISO format (yyyy-mm-dd) — sent to the backend in the vcon.
  String _fmtDateIso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ─────────────────────────────────────────────────────────────────────
  // UI
  // ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            if (!_campaignsLoading && _campaignsError.isEmpty)
              Container(
                color: _white,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  children: [
                    _buildCampaignDropdown(),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: _buildSearchBar()),
                        const SizedBox(width: 8),
                        _buildSetContentButton(),
                      ],
                    ),
                    if (_hasStatusSummary) ...[
                      const SizedBox(height: 10),
                      _buildStatusSummaryStrip(),
                    ],
                  ],
                ),
              ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  // Tiny "cute" strip of status counts — Total / Pending / Contacted /
  // Converted / Dropped — from 'customer_status_summary'. Sits right
  // under the search bar so the campaign's overall mix is visible at a
  // glance without opening the filter sheet.
  Widget _buildStatusSummaryStrip() {
    Widget pill(String label, int count, IconData icon, Color color) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: color.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withOpacity(0.18)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: color,
                  height: 1,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                label,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: color.withOpacity(0.85),
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        pill('Total', _summaryTotal, Icons.groups_rounded, _ink),
        const SizedBox(width: 6),
        pill('Pending', _summaryPending, Icons.schedule_rounded, _warning),
        const SizedBox(width: 6),
        pill('Contacted', _summaryContacted, Icons.call_rounded, _accent),
        const SizedBox(width: 6),
        pill(
          'Converted',
          _summaryConverted,
          Icons.check_circle_rounded,
          _success,
        ),
        const SizedBox(width: 6),
        pill('Dropped', _summaryDropped, Icons.cancel_rounded, _danger),
      ],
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
                  'Offer Smart Reach',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                    letterSpacing: -0.3,
                  ),
                ),
                if (!_customersLoading && _customers.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    '$_totalCount customers assigned',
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
                  _currentPage > 1 && !_customersLoading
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
                  _currentPage < _totalPages && !_customersLoading
                      ? () => _goToPage(_currentPage + 1)
                      : null,
            ),
            const SizedBox(width: 2),
          ],
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: _accent, size: 22),
            onPressed: _refresh,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  // ── Campaign selector — autocomplete field (reduced width) + filter
  // button that opens the Status / Follow-up bottom sheet. ───────────────
  Widget _buildCampaignDropdown() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _buildCampaignAutocomplete()),
        const SizedBox(width: 8),
        _buildFilterButton(),
      ],
    );
  }

  Widget _buildCampaignAutocomplete() {
    if (widget.isAdmin) {
      // Admin drilled in from a specific campaign — lock the field so it
      // can't be changed to another campaign from here.
      return Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            const Icon(Icons.campaign_outlined, size: 18, color: _inkLighter),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                (_selectedCampaign?.campaignName.isNotEmpty ?? false)
                    ? _selectedCampaign!.campaignName
                    : 'Loading campaign…',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: _ink,
                ),
              ),
            ),
            const Icon(
              Icons.lock_outline_rounded,
              size: 16,
              color: _inkLighter,
            ),
          ],
        ),
      );
    }
    return Autocomplete<_Campaign>(
      key: ValueKey(_selectedCampaign?.campaignId ?? '_none'),
      displayStringForOption: (c) => c.campaignName,
      initialValue: TextEditingValue(
        text: _selectedCampaign?.campaignName ?? '',
      ),
      optionsBuilder: (TextEditingValue value) {
        if (value.text.isEmpty) return _campaigns;
        final q = value.text.toLowerCase();
        return _campaigns.where(
          (c) => c.campaignName.toLowerCase().contains(q),
        );
      },
      onSelected: _onCampaignSelected,
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
        return LayoutBuilder(
          builder: (context, constraints) {
            _campaignFieldWidth = constraints.maxWidth;
            return Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // The actual TextField - without prefix/suffix icons
                  TextField(
                    controller: controller,
                    focusNode: focusNode,
                    onSubmitted: (_) => onFieldSubmitted(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: _ink,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Select a campaign',
                      hintStyle: const TextStyle(
                        fontSize: 14,
                        color: _inkLighter,
                        fontWeight: FontWeight.w600,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                  // Left icon (campaign icon) - positioned absolutely
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    child: SizedBox(
                      width: 34,
                      child: Center(
                        child: Icon(
                          Icons.campaign_outlined,
                          size: 18,
                          color: _inkLighter,
                        ),
                      ),
                    ),
                  ),
                  // Right icon (dropdown/close) - positioned absolutely
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    child: SizedBox(
                      width: 34,
                      child: Center(
                        child:
                            controller.text.isNotEmpty
                                ? IconButton(
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 34,
                                    minHeight: 18,
                                  ),
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: _inkLighter,
                                  ),
                                  onPressed: () {
                                    controller.clear();
                                    setState(() {
                                      _selectedCampaign = null;
                                      _customers = [];
                                      _filteredCustomers = [];
                                      _hasStatusSummary = false;
                                    });
                                  },
                                )
                                : const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: _inkLight,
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
      optionsViewBuilder: (context, onSelected, options) {
        final list = options.toList();
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 6,
            color: _white,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: 260,
                minWidth: _campaignFieldWidth,
                maxWidth: _campaignFieldWidth,
              ),
              child:
                  list.isEmpty
                      ? const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'No campaigns match',
                          style: TextStyle(fontSize: 13, color: _inkLighter),
                        ),
                      )
                      : ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        shrinkWrap: true,
                        itemCount: list.length,
                        separatorBuilder:
                            (_, __) => Container(height: 1, color: _border),
                        itemBuilder: (context, i) {
                          final c = list[i];
                          return InkWell(
                            onTap: () => onSelected(c),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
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
                                      maxLines: 1,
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

  Widget _buildFilterButton() {
    return Tooltip(
      message: 'Filter customers',
      child: Material(
        color: _hasActiveFilters ? _accentSoft : _surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: _openFilterSheet,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 48,
            width: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _hasActiveFilters ? _accent : _border),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.filter_list_rounded,
                  size: 22,
                  color: _hasActiveFilters ? _accent : _inkLight,
                ),
                if (_hasActiveFilters)
                  Positioned(
                    right: 8,
                    top: 8,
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
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        enabled: _selectedCampaign != null,
        onChanged: _onSearchChanged,
        style: const TextStyle(fontSize: 14, color: _ink),
        decoration: InputDecoration(
          hintText:
              _selectedCampaign == null
                  ? 'Select a campaign first'
                  : 'Search name, mobile or cluster',
          hintStyle: const TextStyle(fontSize: 14, color: _inkLighter),
          prefixIcon: const Icon(
            Icons.search_rounded,
            size: 20,
            color: _inkLighter,
          ),
          suffixIcon:
              _searchQuery.isNotEmpty
                  ? IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: _inkLighter,
                    ),
                    onPressed: _clearSearch,
                  )
                  : null,
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
        ),
      ),
    );
  }

  Widget _buildSetContentButton() {
    return Tooltip(
      message: 'Set default notification / email content',
      child: Material(
        color: _accentSoft,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: _openSetContentDialog,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 40,
            width: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: const Icon(
              Icons.edit_note_rounded,
              size: 22,
              color: _accent,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_campaignsLoading) return _buildShimmer();
    if (_campaignsError.isNotEmpty) {
      return _buildErrorState(_campaignsError, _loadCampaigns);
    }
    if (_campaigns.isEmpty) {
      return _buildEmptyState(
        icon: Icons.campaign_outlined,
        title: 'No campaigns found',
        subtitle: 'Pull down to refresh',
      );
    }
    if (_selectedCampaign == null) {
      return _buildEmptyState(
        icon: Icons.touch_app_outlined,
        title: 'Select a campaign',
        subtitle: 'Choose a campaign above to see its assigned users',
      );
    }
    if (_customersLoading) return _buildShimmer();
    if (_customersError.isNotEmpty) {
      return _buildErrorState(
        _customersError,
        () => _loadCustomers(_selectedCampaign!.campaignId),
      );
    }
    if (_customers.isEmpty) {
      return _buildEmptyState(
        icon: Icons.people_outline_rounded,
        title: 'No customers assigned',
        subtitle: 'Nobody has been assigned to this campaign yet',
      );
    }
    if (_filteredCustomers.isEmpty) {
      return _buildEmptyState(
        icon: Icons.search_off_rounded,
        title: 'No customers match',
        subtitle: '"$_searchQuery"',
      );
    }

    return RefreshIndicator(
      color: _accent,
      onRefresh: _refresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        itemCount: _filteredCustomers.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) => _buildCustomerCard(_filteredCustomers[i], i),
      ),
    );
  }

  // ── Customer card ───────────────────────────────────────────────────
  // Formats a date-only ISO string (e.g. "2026-08-15") as "15 Aug 2026"
  // for the follow-up date shown next to the mobile number on each card.
  static const List<String> _cardMonthAbbr = [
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

  String _formatFollowupDate(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    return '${dt.day} ${_cardMonthAbbr[dt.month - 1]} ${dt.year}';
  }

  // Display-only masking for the user id shown on the customer card —
  // hides the first 5 characters (the fixed source prefix, e.g.
  // "TFMU_") so only the distinguishing part is shown, e.g.
  // "TFMU_00002952" -> "00002952". Falls back to the raw id if it's too
  // short to have a 5-char prefix to strip.
  String _maskUserId(String userId) {
    if (userId.length <= 5) return userId;
    return userId.substring(5);
  }

  Widget _buildCustomerCard(_Customer c, int index) {
    final gradient = _gradientFor(c.userId);
    final statusColor = _statusColor(c.status);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openCustomerDetail(c),
      child: Container(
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: gradient,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${index + 1}',
                    style: const TextStyle(
                      color: _white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.username.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      // Wrap (not Row) — user id + mobile + follow-up date
                      // is more content than the old mobile-only row, so
                      // this lets it fall to a second line on narrow
                      // screens instead of overflowing.
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (c.userId.isNotEmpty) ...[
                            const Icon(
                              Icons.badge_outlined,
                              size: 11,
                              color: _inkLighter,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              _maskUserId(c.userId),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: _inkLight,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          if (c.mobileNumber.isNotEmpty) ...[
                            if (c.userId.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Text(
                                '•',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: _inkLighter,
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            const Icon(
                              Icons.call_outlined,
                              size: 11,
                              color: _inkLighter,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              c.mobileNumber,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: _inkLight,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          if (c.latestFollowupDate.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              '•',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: _inkLighter,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.event_repeat_rounded,
                              size: 12,
                              color: _warning,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              _formatFollowupDate(c.latestFollowupDate),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: _warning,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                _statusBadge(c.status, statusColor),
              ],
            ),
            const SizedBox(height: 12),
            Container(height: 1, color: _border),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _actionButton(
                    icon: FontAwesomeIcons.bell, // Use icon parameter
                    color: const Color(0xFF8B5CF6),
                    tooltip: 'Notification',
                    count: c.pushCount,
                    monthlyUsed: c.pushEligibility.sentThisMonth,
                    monthlyLimit: c.pushEligibility.monthlyLimit,
                    allowed: c.pushEligibility.allowed,
                    onTap: () => _openPushNotificationDialog(c),
                  ),
                ),
                Expanded(
                  child: _actionButton(
                    icon: FontAwesomeIcons.whatsapp,
                    color: const Color(0xFF25D366),
                    tooltip: 'WhatsApp',
                    count: c.whatsappCount,
                    monthlyUsed: c.whatsappEligibility.sentThisMonth,
                    monthlyLimit: c.whatsappEligibility.monthlyLimit,
                    allowed: c.whatsappEligibility.allowed,
                    onTap: () => _openWhatsappDialog(c),
                  ),
                ),
                Expanded(
                  child: _actionButton(
                    icon: FontAwesomeIcons.commentSms,
                    color: _success,
                    tooltip: 'SMS',
                    count: c.smsCount,
                    monthlyUsed: c.smsEligibility.sentThisMonth,
                    monthlyLimit: c.smsEligibility.monthlyLimit,
                    allowed: c.smsEligibility.allowed,
                    onTap: () => _openSmsDialog(c),
                  ),
                ),
                Expanded(
                  child: _actionButton(
                    icon: FontAwesomeIcons.envelope,
                    color: _warning,
                    tooltip: 'Email',
                    count: c.emailCount,
                    monthlyUsed: c.emailEligibility.sentThisMonth,
                    monthlyLimit: c.emailEligibility.monthlyLimit,
                    allowed: c.emailEligibility.allowed,
                    onTap: () => _openEmailDialog(c),
                  ),
                ),
                Expanded(
                  child: _actionButton(
                    icon: FontAwesomeIcons.phone,
                    color: _accent,
                    tooltip: 'Call',
                    count: c.callCount,
                    monthlyUsed: c.callEligibility.sentThisMonth,
                    monthlyLimit: c.callEligibility.monthlyLimit,
                    allowed: c.callEligibility.allowed,
                    onTap: () => _callCustomer(c.mobileNumber),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionButton({
    required dynamic icon,
    required Color color,
    required String tooltip,
    required VoidCallback onTap,
    int count = 0,
    int monthlyUsed = 0,
    int monthlyLimit = 0,
    bool allowed = true,
  }) {
    final bool showLimit = monthlyLimit > 0;
    final bool overLimit = showLimit && monthlyUsed >= monthlyLimit;
    // Disabled (not allowed) buttons go fully grey — flat grey background,
    // grey icon, no color hint at all — instead of a blurred/opacity'd
    // version of the colored icon, so it reads unambiguously as "off".
    final Color displayColor = allowed ? color : _inkLighter;
    final Color bgColor = allowed ? color.withOpacity(0.10) : _surface;
    return Tooltip(
      message: allowed ? tooltip : '$tooltip unavailable',
      child: Padding(
        // Reserves room above the button so the badge can sit in the
        // corner without overlapping the divider line above the row.
        padding: const EdgeInsets.only(top: 7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Material(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      onTap: allowed ? onTap : null,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border:
                              allowed
                                  ? null
                                  : Border.all(color: _border, width: 1),
                        ),
                        child: FaIcon(icon, size: 15, color: displayColor),
                      ),
                    ),
                  ),
                ),
                if (count > 0)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        constraints: const BoxConstraints(
                          minWidth: 15,
                          minHeight: 15,
                        ),
                        decoration: BoxDecoration(
                          color: _danger,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _white, width: 1.5),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          count > 99 ? '99+' : '$count',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                            color: _white,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            // Monthly usage — "sent this month / monthly limit", e.g.
            // "3/5". Both values come straight from the API's
            // send_eligibility object for this channel.
            if (showLimit) ...[
              const SizedBox(height: 3),
              Text(
                '$monthlyUsed/$monthlyLimit',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: overLimit ? _danger : _inkLight,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _statusBadge(String status, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        status[0].toUpperCase() + status.substring(1),
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'contacted':
        return _success;
      case 'converted':
        return _success;
      case 'pending':
        return _warning;
      case 'dropped':
        return _danger;
      // Kept for any records saved before the status list changed.
      case 'failed':
      case 'declined':
        return _danger;
      default:
        return _inkLight;
    }
  }

  // ── Shimmer / empty / error states ─────────────────────────────────
  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, __) => _ShimmerCard(),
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
    required dynamic icon,
    required String title,
    required String subtitle,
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
        ],
      ),
    );
  }
}

// ─── Push notification composer dialog ─────────────────────────────────
// Asks only for title + content; smart_reach_customer_id and
// communication_type ('push') are supplied by the caller / backend.
class _PushNotificationDialog extends StatefulWidget {
  final String customerName;
  final String initialTitle;
  final String initialBody;
  const _PushNotificationDialog({
    required this.customerName,
    this.initialTitle = '',
    this.initialBody = '',
  });

  @override
  State<_PushNotificationDialog> createState() =>
      _PushNotificationDialogState();
}

class _PushNotificationDialogState extends State<_PushNotificationDialog> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF2F4FA);

  late final _formKey = GlobalKey<FormState>();
  late final _titleController = TextEditingController(
    text: widget.initialTitle,
  );
  late final _bodyController = TextEditingController(text: widget.initialBody);

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop({
      'title': _titleController.text.trim(),
      'body': _bodyController.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: _white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: const Color(0xFF8B5CF6).withOpacity(0.10),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.notifications_rounded,
                      color: Color(0xFF8B5CF6),
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Send Notification',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                        Text(
                          widget.customerName.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: _inkLight,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Text(
                'Title',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _titleController,
                autofocus: true,
                maxLength: 60,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: InputDecoration(
                  hintText: 'e.g. We miss you!',
                  hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
                  filled: true,
                  fillColor: _surface,
                  counterText: '',
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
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
                    borderSide: const BorderSide(color: _accent, width: 1.4),
                  ),
                ),
                validator:
                    (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Title is required'
                            : null,
              ),
              const SizedBox(height: 14),
              const Text(
                'Content',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _bodyController,
                maxLines: 3,
                maxLength: 200,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: InputDecoration(
                  hintText: 'e.g. Come back for 10% off your next order',
                  hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
                  filled: true,
                  fillColor: _surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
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
                    borderSide: const BorderSide(color: _accent, width: 1.4),
                  ),
                ),
                validator:
                    (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Content is required'
                            : null,
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        color: _inkLight,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  ElevatedButton(
                    onPressed: _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: _white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Send',
                      style: TextStyle(fontWeight: FontWeight.w800),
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
}

// ─── Email composer dialog ───────────────────────────────────────────
// Asks only for subject + body; smart_reach_customer_id and
// communication_type ('email') are supplied by the caller / backend.
class _EmailDialog extends StatefulWidget {
  final String customerName;
  final String initialSubject;
  final String initialBody;
  const _EmailDialog({
    required this.customerName,
    this.initialSubject = '',
    this.initialBody = '',
  });

  @override
  State<_EmailDialog> createState() => _EmailDialogState();
}

class _EmailDialogState extends State<_EmailDialog> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF2F4FA);

  late final _formKey = GlobalKey<FormState>();
  late final _subjectController = TextEditingController(
    text: widget.initialSubject,
  );
  late final _bodyController = TextEditingController(text: widget.initialBody);

  @override
  void dispose() {
    _subjectController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop({
      'subject': _subjectController.text.trim(),
      'body': _bodyController.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: _white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: _warning.withOpacity(0.10),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.email_rounded,
                      color: _warning,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Send Email',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                        Text(
                          widget.customerName.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: _inkLight,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Text(
                'Subject',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _subjectController,
                autofocus: true,
                maxLength: 80,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: InputDecoration(
                  hintText: 'e.g. We miss you!',
                  hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
                  filled: true,
                  fillColor: _surface,
                  counterText: '',
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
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
                    borderSide: const BorderSide(color: _accent, width: 1.4),
                  ),
                ),
                validator:
                    (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Subject is required'
                            : null,
              ),
              const SizedBox(height: 14),
              const Text(
                'Body',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _bodyController,
                maxLines: 4,
                maxLength: 400,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: InputDecoration(
                  hintText: 'e.g. Come back for 10% off your next order',
                  hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
                  filled: true,
                  fillColor: _surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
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
                    borderSide: const BorderSide(color: _accent, width: 1.4),
                  ),
                ),
                validator:
                    (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Body is required'
                            : null,
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        color: _inkLight,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  ElevatedButton(
                    onPressed: _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: _white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Send',
                      style: TextStyle(fontWeight: FontWeight.w800),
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
}

// ─── SMS compose dialog ──────────────────────────────────────────────
// Just one field (Message), prefilled from the default SMS content set
// in "Set Default Content" and still editable per customer here. On
// Send, the caller hands the message off to the phone's native SMS app
// rather than sending it through the backend.
class _SmsDialog extends StatefulWidget {
  final String customerName;
  final String initialMessage;
  const _SmsDialog({required this.customerName, this.initialMessage = ''});

  @override
  State<_SmsDialog> createState() => _SmsDialogState();
}

class _SmsDialogState extends State<_SmsDialog> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF2F4FA);

  late final _formKey = GlobalKey<FormState>();
  late final _messageController = TextEditingController(
    text: widget.initialMessage,
  );

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop({'message': _messageController.text.trim()});
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: _white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: _success.withOpacity(0.10),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.sms_rounded,
                      color: _success,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Send SMS',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                        Text(
                          widget.customerName.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: _inkLight,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Text(
                'Message',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _messageController,
                autofocus: true,
                maxLines: 3,
                maxLength: 300,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: InputDecoration(
                  hintText: 'e.g. We miss you! Use code WINBACK10 for 10% off.',
                  hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
                  filled: true,
                  fillColor: _surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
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
                    borderSide: const BorderSide(color: _accent, width: 1.4),
                  ),
                ),
                validator:
                    (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Message is required'
                            : null,
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        color: _inkLight,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  ElevatedButton(
                    onPressed: _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: _white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Send',
                      style: TextStyle(fontWeight: FontWeight.w800),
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
}

// ─── WhatsApp compose dialog ─────────────────────────────────────────
// Same shape as the SMS dialog: one Message field, prefilled from the
// default WhatsApp content set in "Set Default Content". Text-only —
// an image would need the OS share sheet instead of this deep link.
class _WhatsappDialog extends StatefulWidget {
  final String customerName;
  final String initialMessage;
  const _WhatsappDialog({required this.customerName, this.initialMessage = ''});

  @override
  State<_WhatsappDialog> createState() => _WhatsappDialogState();
}

class _WhatsappDialogState extends State<_WhatsappDialog> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _whatsapp = Color(0xFF25D366);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF2F4FA);

  late final _formKey = GlobalKey<FormState>();
  late final _messageController = TextEditingController(
    text: widget.initialMessage,
  );

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop({'message': _messageController.text.trim()});
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: _white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: _whatsapp.withOpacity(0.10),
                      shape: BoxShape.circle,
                    ),
                    child: FaIcon(
                      FontAwesomeIcons.whatsapp,
                      color: _whatsapp,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Send WhatsApp',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                        Text(
                          widget.customerName.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: _inkLight,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Text(
                'Message',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _messageController,
                autofocus: true,
                maxLines: 3,
                maxLength: 300,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: InputDecoration(
                  hintText: 'e.g. We miss you! Use code WINBACK10 for 10% off.',
                  hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
                  filled: true,
                  fillColor: _surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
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
                    borderSide: const BorderSide(color: _accent, width: 1.4),
                  ),
                ),
                validator:
                    (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Message is required'
                            : null,
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        color: _inkLight,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  ElevatedButton(
                    onPressed: _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: _white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Send',
                      style: TextStyle(fontWeight: FontWeight.w800),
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
}

// ─── Set Content (template) dialog ───────────────────────────────────
// Front-end only: lets the user pick Notification or Email and edit its
// default title/content (or subject/body). Saved values just prefill
// the per-customer send dialogs above — still editable there.
class _ContentTemplateDialog extends StatefulWidget {
  final String initialPushTitle;
  final String initialPushBody;
  final String initialEmailSubject;
  final String initialEmailBody;
  final String initialSmsMessage;
  final String initialWhatsappMessage;
  const _ContentTemplateDialog({
    required this.initialPushTitle,
    required this.initialPushBody,
    required this.initialEmailSubject,
    required this.initialEmailBody,
    this.initialSmsMessage = '',
    this.initialWhatsappMessage = '',
  });

  @override
  State<_ContentTemplateDialog> createState() => _ContentTemplateDialogState();
}

class _ContentTemplateDialogState extends State<_ContentTemplateDialog> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _success = Color(0xFF10B981);
  static const Color _whatsapp = Color(0xFF25D366);

  // 0 = Notification, 1 = Email, 2 = SMS, 3 = WhatsApp
  int _selectedType = 0;

  late final _pushTitleController = TextEditingController(
    text: widget.initialPushTitle,
  );
  late final _pushBodyController = TextEditingController(
    text: widget.initialPushBody,
  );
  late final _emailSubjectController = TextEditingController(
    text: widget.initialEmailSubject,
  );
  late final _emailBodyController = TextEditingController(
    text: widget.initialEmailBody,
  );
  late final _smsMessageController = TextEditingController(
    text: widget.initialSmsMessage,
  );
  late final _whatsappMessageController = TextEditingController(
    text: widget.initialWhatsappMessage,
  );

  @override
  void dispose() {
    _pushTitleController.dispose();
    _pushBodyController.dispose();
    _emailSubjectController.dispose();
    _emailBodyController.dispose();
    _smsMessageController.dispose();
    _whatsappMessageController.dispose();
    super.dispose();
  }

  void _save() {
    Navigator.of(context).pop({
      'pushTitle': _pushTitleController.text.trim(),
      'pushBody': _pushBodyController.text.trim(),
      'emailSubject': _emailSubjectController.text.trim(),
      'emailBody': _emailBodyController.text.trim(),
      'smsMessage': _smsMessageController.text.trim(),
      'whatsappMessage': _whatsappMessageController.text.trim(),
    });
  }

  InputDecoration _decoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
      filled: true,
      fillColor: _surface,
      counterText: '',
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
        borderSide: const BorderSide(color: _accent, width: 1.4),
      ),
    );
  }

  Widget _typeChip(String label, dynamic icon, int index, Color color) {
    final selected = _selectedType == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedType = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          decoration: BoxDecoration(
            color: selected ? color.withOpacity(0.12) : _surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? color : _border,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: selected ? color : _inkLight),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? color : _inkLight,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isPush = _selectedType == 0;
    final isEmail = _selectedType == 1;
    final isSms = _selectedType == 2;
    return Dialog(
      backgroundColor: _white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: _accentSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.edit_note_rounded,
                    color: _accent,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Set Default Content',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Prefills the send dialog — still editable per customer.',
              style: TextStyle(fontSize: 11.5, color: _inkLight),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _typeChip('Push', Icons.notifications_rounded, 0, _purple),
                const SizedBox(width: 6),
                _typeChip('WhatsApp', FontAwesomeIcons.whatsapp, 3, _whatsapp),
                const SizedBox(width: 6),
                _typeChip('SMS', Icons.sms_rounded, 2, _success),
                const SizedBox(width: 6),
                _typeChip('Email', Icons.email_rounded, 1, _warning),
              ],
            ),
            const SizedBox(height: 16),
            if (isPush) ...[
              const Text(
                'Title',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _pushTitleController,
                maxLength: 60,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: _decoration('e.g. We miss you!'),
              ),
              const SizedBox(height: 14),
              const Text(
                'Content',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _pushBodyController,
                maxLines: 3,
                maxLength: 200,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: _decoration(
                  'e.g. Come back for 10% off your next order',
                ),
              ),
            ] else if (isEmail) ...[
              const Text(
                'Subject',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _emailSubjectController,
                maxLength: 80,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: _decoration('e.g. We miss you!'),
              ),
              const SizedBox(height: 14),
              const Text(
                'Body',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _emailBodyController,
                maxLines: 4,
                maxLength: 400,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: _decoration(
                  'e.g. Come back for 10% off your next order',
                ),
              ),
            ] else if (isSms) ...[
              // SMS — just the one field.
              const Text(
                'Message',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _smsMessageController,
                maxLines: 3,
                maxLength: 300,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: _decoration(
                  'e.g. We miss you! Use code WINBACK10 for 10% off.',
                ),
              ),
            ] else ...[
              // WhatsApp — also just the one field.
              const Text(
                'Message',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _whatsappMessageController,
                maxLines: 3,
                maxLength: 300,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: _decoration(
                  'e.g. We miss you! Use code WINBACK10 for 10% off.',
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(
                      color: _inkLight,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                ElevatedButton(
                  onPressed: _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: _white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Save',
                    style: TextStyle(fontWeight: FontWeight.w800),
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

// ─── Customer filter bottom sheet ────────────────────────────────────
// Status / Follow-up Required / Follow-up Date — matches the
// get_smart_reach_customers vcon params (status, followup_required,
// followup_date). Returns null if dismissed without applying, or a map
// with 'status' (String?), 'followupRequired' (bool?), 'followupDate'
// (DateTime?) on Apply.
class _CustomerFilterSheet extends StatefulWidget {
  final String? initialStatus;
  final bool? initialFollowupRequired;
  final DateTime? initialFollowupDate;
  const _CustomerFilterSheet({
    this.initialStatus,
    this.initialFollowupRequired,
    this.initialFollowupDate,
  });

  @override
  State<_CustomerFilterSheet> createState() => _CustomerFilterSheetState();
}

class _CustomerFilterSheetState extends State<_CustomerFilterSheet> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF2F4FA);

  // Same statuses as the customer status dropdown elsewhere in this file.
  static const _statuses = ['pending', 'contacted', 'converted', 'dropped'];

  late String? _status = widget.initialStatus;
  late bool? _followupRequired = widget.initialFollowupRequired;
  late DateTime? _followupDate = widget.initialFollowupDate;

  String _cap(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  // Display format (dd-mm-yyyy) — shown on screen only.
  String _fmtDateDisplay(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year.toString().padLeft(4, '0')}';

  Future<void> _pickFollowupDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _followupDate ?? now,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) {
      // Picking a date implies the follow-up filter should be "required"
      // so the two stay in sync — matches how the backend expects them
      // to be sent together.
      setState(() {
        _followupDate = picked;
        _followupRequired = true;
      });
    }
  }

  void _clearAll() {
    setState(() {
      _status = null;
      _followupRequired = null;
      _followupDate = null;
    });
  }

  void _apply() {
    Navigator.of(context).pop({
      'status': _status,
      'followupRequired': _followupRequired,
      'followupDate': _followupDate,
    });
  }

  Widget _label(String s) => Text(
    s,
    style: const TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: _inkLight,
    ),
  );

  // Radio-style option row — used instead of the wrap-chip layout so every
  // row is the same width and the options line up evenly. Plain row, no
  // card/box background around it.
  Widget _radioOption(
    String label,
    bool selected,
    VoidCallback onTap, {
    bool fullWidth = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: fullWidth ? double.infinity : null,
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? _accent : _inkLighter,
                  width: 1.6,
                ),
              ),
              alignment: Alignment.center,
              child:
                  selected
                      ? Container(
                        width: 9,
                        height: 9,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: _accent,
                        ),
                      )
                      : null,
            ),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: selected ? _accent : _ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        decoration: const BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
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
                        'Filter Customers',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _clearAll,
                      child: const Text(
                        'Clear all',
                        style: TextStyle(
                          color: _inkLight,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _label('Status'),
                const SizedBox(height: 8),
                Builder(
                  builder: (context) {
                    final statusOptions = [
                      MapEntry<String, String?>('All', null),
                      ..._statuses.map((s) => MapEntry(_cap(s), s)),
                    ];
                    return GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 4.2,
                      children:
                          statusOptions
                              .map(
                                (e) => _radioOption(
                                  e.key,
                                  _status == e.value,
                                  () => setState(() => _status = e.value),
                                  fullWidth: true,
                                ),
                              )
                              .toList(),
                    );
                  },
                ),
                const SizedBox(height: 18),
                _label('Follow-up Required'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _radioOption(
                        'All',
                        _followupRequired == null,
                        () => setState(() => _followupRequired = null),
                        fullWidth: true,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _radioOption(
                        'Yes',
                        _followupRequired == true,
                        () => setState(() => _followupRequired = true),
                        fullWidth: true,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _radioOption(
                        'No',
                        _followupRequired == false,
                        () => setState(() => _followupRequired = false),
                        fullWidth: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _label('Follow-up Date'),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: _pickFollowupDate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _border),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.calendar_today_rounded,
                          size: 16,
                          color: _inkLight,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _followupDate == null
                                ? 'Any date'
                                : _fmtDateDisplay(_followupDate!),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _followupDate == null ? _inkLighter : _ink,
                            ),
                          ),
                        ),
                        if (_followupDate != null)
                          GestureDetector(
                            onTap: () => setState(() => _followupDate = null),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: _inkLighter,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _apply,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: _white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Apply Filters',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Customer detail screen (opened by tapping a customer card) ────────
class _CustomerDetailScreen extends StatefulWidget {
  final ApiService api;
  final _Customer customer;
  final void Function(_Customer updated) onCustomerUpdated;

  const _CustomerDetailScreen({
    required this.api,
    required this.customer,
    required this.onCustomerUpdated,
  });

  @override
  State<_CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<_CustomerDetailScreen> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _purple = Color(0xFF8B5CF6);

  late _Customer _customer = widget.customer;
  bool _submitting = false;

  // Inline radio selection for the Add Log section (shown directly on
  // this screen — no bottom sheet).
  String? _selectedLogType; // 'call' / 'sms' / 'whatsapp'

  // Smart Reach History — 5 channel buttons (Call / SMS / Email / Push /
  // WhatsApp), same row style as the main screen. Tapping one expands (or
  // collapses) an inline list of what was sent + when, for that channel.
  // Fetched once (lazily, on first tap) via 'get_smart_reach_customer_detail'.
  List<Map<String, dynamic>> _historyDetails = [];
  bool _historyLoaded = false;
  bool _historyLoading = false;
  String _historyError = '';
  String? _selectedHistoryChannel =
      'call'; // 'call'/'sms'/'email'/'push'/'whatsapp' — call open by default

  @override
  void initState() {
    super.initState();
    // Call history is expanded by default, so fetch it immediately
    // instead of waiting for the person to tap the Call tab.
    _loadHistory();
  }

  // Latest remarks / customer feedback — sourced from the same
  // 'get_smart_reach_customer_detail' call as the history details, shown
  // under the History card's subtitle once loaded (omitted if empty).
  String _latestRemarks = '';
  String _latestCustomerFeedback = '';
  String _latestFollowupDate = '';

  void _notifyUpdated(_Customer updated) {
    if (!mounted) return;
    setState(() => _customer = updated);
    widget.onCustomerUpdated(updated);
  }

  // Small rounded pill for a status label — same visual language as the
  // customer card's status badge on the main list screen.
  Widget _statusBadge(String status, Color color) {
    final label =
        status.isEmpty
            ? 'Unknown'
            : status[0].toUpperCase() + status.substring(1);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  // Color for the customer's current status — shown as a small pill next
  // to the "Add Log" title so the status is visible right where logs get
  // added, without having to scroll to find it elsewhere.
  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'contacted':
      case 'converted':
        return _success;
      case 'pending':
        return _warning;
      case 'dropped':
        return _danger;
      case 'failed':
      case 'declined':
        return _danger;
      default:
        return _inkLight;
    }
  }

  // ── Refresh Offer Smart Reach History after a log is added ────────────
  // Whenever a new log (call / SMS / WhatsApp / etc.) is recorded, the
  // cached _historyDetails list goes stale — invalidate it so the next
  // time a channel panel is opened it re-fetches, and if a panel is
  // already expanded, reload it immediately so the new entry shows up
  // right away without the user having to collapse/re-expand it.
  Future<void> _refreshHistoryAfterLog() async {
    if (!mounted) return;
    setState(() => _historyLoaded = false);
    if (_selectedHistoryChannel != null) {
      await _loadHistory();
    }
  }

  // ── Add Log flow (Call / SMS / WhatsApp) — fires immediately as soon as
  // a radio option is tapped (no separate "Continue" step).
  Future<void> _proceedWithLog(String choice) async {
    if (!mounted) return;

    if (choice == 'call') {
      final updated = await showDialog<_Customer>(
        context: context,
        builder:
            (_) => _CallLogFormScreen(api: widget.api, customer: _customer),
      );
      if (updated != null) {
        _notifyUpdated(updated);
        // Call log was added — refresh Offer Smart Reach History.
        await _refreshHistoryAfterLog();
      }
      return;
    }

    // sms or whatsapp
    final result = await showDialog<Map<String, String>>(
      context: context,
      barrierDismissible: true,
      builder:
          (_) => _AddLogMessageDialog(
            type: choice,
            customerName: _customer.username,
          ),
    );
    if (result == null) return;
    await _submitMessageLog(
      type: choice,
      status: result['status'] ?? 'Done',
      message: result['message'] ?? '',
    );
  }

  Future<void> _submitMessageLog({
    required String type, // 'sms' or 'whatsapp'
    required String status,
    required String message,
  }) async {
    setState(() => _submitting = true);
    try {
      final vcon = <String, dynamic>{
        'smart_reach_customer_id': _customer.smartReachCustomerId,
        'communication_type': type,
        'communication_status': status,
        // Sending an SMS/WhatsApp log counts as having contacted the
        // customer — tell the backend to move the customer status to
        // 'contacted' (same field the call log / feedback dialogs send).
        'update_customer_status': 'contacted',
      };
      if (type == 'sms') {
        vcon['sms_message'] = message;
      } else {
        vcon['whatsapp_message'] = message;
      }

      final res = await widget.api.callApi(
        requestTag: 'update_smart_reach_campaign_detail',
        vcon: vcon,
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Request failed');
      }

      // Preserve every other field on the customer — only bump the count
      // the API actually echoes back.
      final customerJson = content['customer'] as Map<String, dynamic>?;
      final updatedCount =
          customerJson != null
              ? _Customer._i(
                customerJson[type == 'sms' ? 'sms_count' : 'whatsapp_count'],
              )
              : (type == 'sms'
                  ? _customer.smsCount + 1
                  : _customer.whatsappCount + 1);
      final customerMonthCounts = customerJson?['this_month_counts'] as Map?;
      final updatedMonthCount =
          customerMonthCounts != null
              ? _Customer._i(customerMonthCounts[type])
              : (type == 'sms'
                  ? _customer.monthSmsCount + 1
                  : _customer.monthWhatsappCount + 1);
      // Backend echoes back the customer's new status once
      // update_customer_status is honoured — fall back to 'contacted'
      // (what we sent) if it isn't present in the response.
      final updatedStatus =
          (customerJson != null && customerJson['status'] != null)
              ? customerJson['status'].toString()
              : 'contacted';
      final updated =
          type == 'sms'
              ? _customer.copyWith(
                smsCount: updatedCount,
                monthSmsCount: updatedMonthCount,
                status: updatedStatus,
              )
              : _customer.copyWith(
                whatsappCount: updatedCount,
                monthWhatsappCount: updatedMonthCount,
                status: updatedStatus,
              );

      if (!mounted) return;
      _notifyUpdated(updated);
      // SMS / WhatsApp log was added — refresh Offer Smart Reach History.
      await _refreshHistoryAfterLog();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            content['message']?.toString() ?? 'Logged successfully',
          ),
          backgroundColor: _success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: _danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // ── Smart Reach History — 5 channel buttons, inline expand/collapse ───
  Future<void> _onHistoryChannelTap(String channel) async {
    if (_selectedHistoryChannel == channel) {
      // tapping the already-open channel collapses it
      setState(() => _selectedHistoryChannel = null);
      return;
    }
    setState(() => _selectedHistoryChannel = channel);
    if (_historyLoaded || _historyLoading) return;
    await _loadHistory();
  }

  Future<void> _loadHistory() async {
    if (!mounted) return;
    setState(() {
      _historyLoading = true;
      _historyError = '';
    });
    try {
      // Expected response.content:
      // { "error": false, "message": "...", "customer": {...},
      //   "campaign": {...}, "details": [ {...} ], "total_details": n }
      final res = await widget.api.callApi(
        requestTag: 'get_smart_reach_customer_detail',
        vcon: {'smart_reach_customer_id': _customer.smartReachCustomerId},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Request failed');
      }

      final rawDetails = (content['details'] as List?) ?? [];
      final details =
          rawDetails
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();

      if (!mounted) return;
      setState(() {
        _historyDetails = details;
        _historyLoaded = true;
        _historyLoading = false;
        _latestRemarks = content['latest_remarks']?.toString().trim() ?? '';
        _latestCustomerFeedback =
            content['latest_customer_feedback']?.toString().trim() ?? '';
        _latestFollowupDate =
            content['latest_followup_date']?.toString().trim() ?? '';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _historyError = e.toString().replaceFirst('Exception: ', '');
        _historyLoading = false;
      });
    }
  }

  // ── "+ Feedback" button on a history item — same modal for every
  // channel (call / sms / email / push / whatsapp). ─────────────────────
  Future<void> _openFeedbackDialog(Map<String, dynamic> detail) async {
    final detailId = _historyDetailId(detail);
    if (detailId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This history entry is missing its ID. Pull to refresh and try again.',
          ),
          backgroundColor: _danger,
        ),
      );
      return;
    }
    // The backend requires communication_type on every update call
    // ('push' | 'whatsapp' | 'sms' | 'email' | 'call'). Prefer the value
    // recorded on the tapped entry itself; fall back to whichever channel
    // tab is currently open.
    final channel =
        (detail['communication_type']?.toString().trim().isNotEmpty ?? false)
            ? detail['communication_type'].toString().trim()
            : (_selectedHistoryChannel ?? 'call');

    // If this history entry already has feedback recorded, prefill the
    // dialog with it (and switch it into "update" mode) instead of
    // opening blank.
    final existingRemarks = detail['remarks']?.toString().trim() ?? '';
    final existingFeedback =
        detail['customer_feedback']?.toString().trim() ?? '';
    final existingFollowupRequired = detail['followup_required'] == true;
    final existingFollowupDateRaw =
        detail['followup_date']?.toString().trim() ?? '';
    // Only treat the stored date as meaningful when follow-up was actually
    // marked required — some backend records carry a followup_date value
    // (e.g. the log's own date) even when no follow-up was requested.
    final existingFollowupDate =
        (existingFollowupRequired && existingFollowupDateRaw.isNotEmpty)
            ? DateTime.tryParse(existingFollowupDateRaw)
            : null;
    final existingCommStatus =
        detail['communication_status']?.toString().trim() ?? '';
    final existingIsDone =
        existingCommStatus.isEmpty
            ? true
            : existingCommStatus.toLowerCase() != 'not done';
    final isUpdate = existingRemarks.isNotEmpty || existingFeedback.isNotEmpty;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: true,
      builder:
          (_) => _FeedbackDialog(
            customerName: _customer.username,
            initialStatus: _customer.status,
            isUpdate: isUpdate,
            initialIsDone: existingIsDone,
            initialRemarks: existingRemarks,
            initialCustomerFeedback: existingFeedback,
            initialFollowupRequired: existingFollowupRequired,
            initialFollowupDate: existingFollowupDate,
          ),
    );
    if (result == null) return; // cancelled
    await _submitFeedback(detailId, channel, result);
  }

  Future<void> _submitFeedback(
    int detailId,
    String communicationType,
    Map<String, dynamic> data,
  ) async {
    setState(() => _submitting = true);
    try {
      // Request shape:
      // { vcon: { smart_reach_customer_id, smart_reach_detail_id,
      //           communication_type, remarks, customer_feedback,
      //           followup_required, followup_date, update_customer_status } }
      // smart_reach_customer_id is included (same as every other update
      // call in this file) since it's already on hand and the backend
      // may need it to scope the detail_id to this customer.
      // communication_type is required by the backend — must be one of
      // push / whatsapp / sms / email / call.
      // communication_status is also required — 'Done' / 'Not done'.
      final followupRequired = data['followupRequired'] == true;
      final vcon = <String, dynamic>{
        'smart_reach_customer_id': _customer.smartReachCustomerId,
        'smart_reach_detail_id': detailId,
        'communication_type': communicationType,
        'communication_status':
            data['communicationStatus']?.toString() ?? 'Done',
        'remarks': data['remarks']?.toString() ?? '',
        'customer_feedback': data['customerFeedback']?.toString() ?? '',
        'followup_required': followupRequired,
        if (followupRequired && data['followupDate'] != null)
          'followup_date': data['followupDate'],
        'update_customer_status':
            data['updateCustomerStatus']?.toString() ?? _customer.status,
      };

      final res = await widget.api.callApi(
        requestTag: 'update_smart_reach_campaign_detail',
        vcon: vcon,
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Request failed');
      }

      final customerJson = content['customer'] as Map<String, dynamic>?;
      final updatedStatus =
          (customerJson != null && customerJson['status'] != null)
              ? customerJson['status'].toString()
              : (data['updateCustomerStatus']?.toString() ?? _customer.status);

      if (!mounted) return;
      _notifyUpdated(_customer.copyWith(status: updatedStatus));

      // Refresh the history list so the newly-added feedback is reflected.
      setState(() => _historyLoaded = false);
      await _loadHistory();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(content['message']?.toString() ?? 'Feedback submitted'),
          backgroundColor: _success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: _danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  List<Map<String, dynamic>> _historyForChannel(String channel) {
    final list =
        _historyDetails
            .where(
              (d) =>
                  (d['communication_type']?.toString().toLowerCase() ?? '') ==
                  channel,
            )
            .toList();
    list.sort((a, b) {
      final aTime = _historyTime(a);
      final bTime = _historyTime(b);
      return bTime.compareTo(aTime); // most recent first
    });
    return list;
  }

  // What was actually sent — message text if there is one, otherwise
  // fall back to remarks / customer feedback (used for calls).
  String _historyTime(Map<String, dynamic> detail) {
    final notification = detail['notification'] as Map?;
    final sentAt = notification?['sent_at']?.toString();
    if (sentAt != null && sentAt.isNotEmpty) return sentAt;
    return detail['created_at']?.toString() ?? '';
  }

  // The record id this history entry represents on the backend —
  // 'smart_reach_detail_id' in the vcon of the feedback update call.
  int _historyDetailId(Map<String, dynamic> detail) {
    final id = detail['smart_reach_detail_id'] ?? detail['id'];
    return _Customer._i(id);
  }

  // Formats an ISO-ish timestamp as e.g. "31 Jul 2026 02:45 PM".
  static const List<String> _monthAbbr = [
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

  String _formatHistoryDateTime(String raw) {
    if (raw.trim().isEmpty) return '—';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    int hour12 = dt.hour % 12;
    if (hour12 == 0) hour12 = 12;
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    final hh = hour12.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${_monthAbbr[dt.month - 1]} ${dt.year} $hh:$mm $period';
  }

  // Formats a date-only ISO string as e.g. "12 Jun 2026".
  String _formatDateOnly(String raw) {
    if (raw.trim().isEmpty) return '—';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    return '${dt.day} ${_monthAbbr[dt.month - 1]} ${dt.year}';
  }

  String _historyChannelLabel(String value) {
    switch (value) {
      case 'call':
        return 'Call';
      case 'sms':
        return 'SMS';
      case 'email':
        return 'Email';
      case 'push':
        return 'Push notification';
      case 'whatsapp':
        return 'WhatsApp';
      default:
        return value;
    }
  }

  int _historyCountForChannel(String channel) {
    switch (channel) {
      case 'call':
        return _customer.callCount;
      case 'sms':
        return _customer.smsCount;
      case 'email':
        return _customer.emailCount;
      case 'push':
        return _customer.pushCount;
      case 'whatsapp':
        return _customer.whatsappCount;
      default:
        return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _buildAddLogSection(),
                  const SizedBox(height: 16),
                  _buildHistorySection(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
            onPressed: () => Navigator.of(context).pop(),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 8),
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_accent, _purple],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(13),
            ),
            alignment: Alignment.center,
            child: Text(
              _customer.username.trim().isNotEmpty
                  ? _customer.username.trim()[0].toUpperCase()
                  : '?',
              style: const TextStyle(
                color: _white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _customer.username.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _customer.mobileNumber,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: _inkLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Add Log — inline card (title + 3 radio options; tapping one opens
  // the relevant flow immediately — no separate confirm step) ───────────
  Widget _buildAddLogSection() {
    return Container(
      padding: const EdgeInsets.all(16),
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
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _accent.withOpacity(0.10),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.playlist_add_check_rounded,
                  color: _accent,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Add Log',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
              if (_submitting) ...[
                const SizedBox(width: 10),
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _accent,
                  ),
                ),
              ],
              const Spacer(),
              _statusBadge(_customer.status, _statusColor(_customer.status)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _addLogButton(
                  icon: FontAwesomeIcons.whatsapp,
                  color: const Color(0xFF25D366),
                  label: 'WhatsApp',
                  value: 'whatsapp',
                ),
              ),
              Expanded(
                child: _addLogButton(
                  icon: FontAwesomeIcons.commentSms,
                  color: _success,
                  label: 'SMS',
                  value: 'sms',
                ),
              ),
              Expanded(
                child: _addLogButton(
                  icon: FontAwesomeIcons.phone,
                  color: _accent,
                  label: 'Call',
                  value: 'call',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Add Log option button — same visual language as the History channel
  // row below (colour-tinted rounded tile, icon, brief highlight while
  // selected), with a label underneath since there's no tooltip here.
  // Fires the relevant flow immediately on tap, same as before.
  Widget _addLogButton({
    required dynamic icon,
    required Color color,
    required String label,
    required String value,
  }) {
    final bool isSelected = _selectedLogType == value;
    void select() {
      if (_submitting) return;
      setState(() => _selectedLogType = value);
      _proceedWithLog(value);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Material(
        color: color.withOpacity(isSelected ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: _submitting ? null : select,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 10),
            alignment: Alignment.center,
            decoration:
                isSelected
                    ? BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: color.withOpacity(0.5)),
                    )
                    : null,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FaIcon(icon, size: 16, color: color),
                const SizedBox(height: 5),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Offer Smart Reach History — same 5-icon row as the main screen's
  // customer card; tapping a channel loads (once) and expands its history
  // inline, right below the row — no modal/bottom sheet.
  // Latest remarks / customer feedback / follow-up date — plain inline
  // lines shown right under the History title (no card wrapper). Each
  // line is skipped when empty, and nothing renders when all are empty.
  Widget _buildLatestNotesLines() {
    final hasRemarks = _latestRemarks.isNotEmpty;
    final hasFeedback = _latestCustomerFeedback.isNotEmpty;
    final hasFollowup = _latestFollowupDate.isNotEmpty;
    if (!hasRemarks && !hasFeedback && !hasFollowup) {
      return const SizedBox.shrink();
    }

    Widget line(String label, String value) {
      return Padding(
        padding: const EdgeInsets.only(left: 42, top: 3),
        child: RichText(
          text: TextSpan(
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: _ink,
            ),
            children: [
              TextSpan(
                text: '$label: ',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
              TextSpan(text: value),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasRemarks) line('Latest Remarks', _latestRemarks),
        if (hasFeedback) line('Latest Feedback', _latestCustomerFeedback),
        if (hasFollowup)
          line('Latest Follow-up Date', _formatDateOnly(_latestFollowupDate)),
      ],
    );
  }

  Widget _buildHistorySection() {
    return Container(
      padding: const EdgeInsets.all(16),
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
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _purple.withOpacity(0.10),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.history_rounded,
                  color: _purple,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Offer Smart Reach History',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
              if (_historyLoading) ...[
                const SizedBox(width: 10),
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _purple,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          _buildLatestNotesLines(),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _historyChannelButton(
                  icon: FontAwesomeIcons.bell,
                  color: _purple,
                  tooltip: 'Notification',
                  channel: 'push',
                ),
              ),
              Expanded(
                child: _historyChannelButton(
                  icon: FontAwesomeIcons.whatsapp,
                  color: const Color(0xFF25D366),
                  tooltip: 'WhatsApp',
                  channel: 'whatsapp',
                ),
              ),
              Expanded(
                child: _historyChannelButton(
                  icon: FontAwesomeIcons.commentSms,
                  color: _success,
                  tooltip: 'SMS',
                  channel: 'sms',
                ),
              ),
              Expanded(
                child: _historyChannelButton(
                  icon: FontAwesomeIcons.envelope,
                  color: _warning,
                  tooltip: 'Email',
                  channel: 'email',
                ),
              ),
              Expanded(
                child: _historyChannelButton(
                  icon: FontAwesomeIcons.phone,
                  color: _accent,
                  tooltip: 'Call',
                  channel: 'call',
                ),
              ),
            ],
          ),
          if (_selectedHistoryChannel != null) ...[
            const SizedBox(height: 14),
            Container(height: 1, color: _border),
            const SizedBox(height: 12),
            _buildHistoryPanel(_selectedHistoryChannel!),
          ],
        ],
      ),
    );
  }

  Widget _historyChannelButton({
    required dynamic icon,
    required Color color,
    required String tooltip,
    required String channel,
  }) {
    final bool isSelected = _selectedHistoryChannel == channel;
    final int count = _historyCountForChannel(channel);
    return Tooltip(
      message: tooltip,
      child: Padding(
        // Reserves room above the button so the count badge can sit in
        // the corner without being clipped.
        padding: const EdgeInsets.only(top: 7),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Material(
                color: color.withOpacity(isSelected ? 0.18 : 0.10),
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  onTap: () => _onHistoryChannelTap(channel),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    alignment: Alignment.center,
                    decoration:
                        isSelected
                            ? BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: color.withOpacity(0.5)),
                            )
                            : null,
                    child: FaIcon(icon, size: 15, color: color),
                  ),
                ),
              ),
            ),
            if (count > 0)
              Positioned(
                top: 0,
                right: 0,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    constraints: const BoxConstraints(
                      minWidth: 15,
                      minHeight: 15,
                    ),
                    decoration: BoxDecoration(
                      color: _danger,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _white, width: 1.5),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      count > 99 ? '99+' : '$count',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        color: _white,
                        height: 1.1,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryPanel(String channel) {
    if (_historyLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: _purple),
          ),
        ),
      );
    }

    if (_historyError.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, size: 16, color: _danger),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _historyError,
                style: const TextStyle(fontSize: 12.5, color: _danger),
              ),
            ),
            TextButton(
              onPressed: _loadHistory,
              child: const Text('Retry', style: TextStyle(fontSize: 12.5)),
            ),
          ],
        ),
      );
    }

    final items = _historyForChannel(channel);
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(
          'No ${_historyChannelLabel(channel).toLowerCase()} history yet.',
          style: const TextStyle(fontSize: 12.5, color: _inkLight),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_historyChannelLabel(channel)} history',
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
        const SizedBox(height: 8),
        ...items.map((d) => _historyItemTile(d)),
      ],
    );
  }

  Widget _historyItemTile(Map<String, dynamic> detail) {
    final commType =
        detail['communication_type']?.toString().toLowerCase() ?? '';

    // Push and email get a stripped-down card: just the title/subject,
    // body, when it was sent, and remarks/feedback if recorded — no
    // follow-up badge or call meta.
    if (commType == 'push' || commType == 'email') {
      final notification = detail['notification'] as Map?;
      final notifText = notification?['text'] as Map?;
      String heading = '';
      if (notifText != null) {
        final raw =
            commType == 'push' ? notifText['title'] : notifText['subject'];
        heading = raw?.toString().trim() ?? '';
      }
      final body = notifText?['body']?.toString().trim() ?? '';
      final remarks = detail['remarks']?.toString().trim() ?? '';
      final feedback = detail['customer_feedback']?.toString().trim() ?? '';
      return _simpleHistoryCard(
        detail: detail,
        heading: heading,
        body: body,
        remarks: remarks,
        feedback: feedback,
      );
    }

    final remarks = detail['remarks']?.toString().trim() ?? '';
    final feedback = detail['customer_feedback']?.toString().trim() ?? '';
    final followupRequired = detail['followup_required'] == true;
    final followupDateRaw = detail['followup_date']?.toString().trim() ?? '';
    final hasFollowup = followupRequired && followupDateRaw.isNotEmpty;
    final headerText = _historyHeaderText(detail);

    // Call-only metadata — customer behaviour, tag, call status — shown
    // as small chips, only for 'call' entries and only when present.
    final isCall =
        detail['communication_type']?.toString().toLowerCase() == 'call';
    final callData = isCall ? detail['call'] as Map? : null;
    final callStatus = callData?['call_status']?.toString().trim() ?? '';
    final customerBehaviour =
        callData?['customer_behaviour']?.toString().trim() ?? '';
    final callTag = callData?['tag']?.toString().trim() ?? '';
    final hasCallMeta =
        callStatus.isNotEmpty ||
        customerBehaviour.isNotEmpty ||
        callTag.isNotEmpty;

    // For call entries, the header shows the remarks text (calls have no
    // sent-message text) so the follow-up badge sits on the same line as
    // the remarks instead of a blank header. Other channels keep the
    // sent-message header as before.
    final displayHeader = isCall ? remarks : headerText;
    // Remarks already appear in the header for calls, so skip repeating
    // them in the body section below to avoid duplication.
    final showRemarksInBody = !isCall && remarks.isNotEmpty;
    final hasBody = showRemarksInBody || feedback.isNotEmpty || hasFollowup;

    // Whole card is tappable — tapping it opens the feedback modal
    // (pre-filled with existing feedback, if any). Wrapped in a bordered
    // Container (outside the ripple) with a bottom-padding gap so
    // consecutive cards read as distinct rather than merged together.
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () => _openFeedbackDialog(detail),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (displayHeader.isNotEmpty)
                      Expanded(
                        child: Text(
                          displayHeader,
                          style: const TextStyle(
                            fontSize: 13,
                            color: _ink,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                      ),
                    // Follow-up indication — only shown when this entry
                    // has a follow-up date set.
                    if (hasFollowup) ...[
                      if (displayHeader.isNotEmpty) const SizedBox(width: 8),
                      _followupBadge(followupDateRaw),
                    ],
                  ],
                ),
                // Call metadata chips — call status, customer behaviour,
                // tag — only for call entries that have at least one. Extra
                // breathing room above so the header row doesn't feel
                // crowded against the chips.
                if (hasCallMeta) ...[
                  SizedBox(
                    height: displayHeader.isNotEmpty || hasFollowup ? 12 : 0,
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (callStatus.isNotEmpty) _metaChip(callStatus, _accent),
                      if (customerBehaviour.isNotEmpty)
                        _metaChip(customerBehaviour, _purple),
                      if (callTag.isNotEmpty) _metaChip(callTag, _success),
                    ],
                  ),
                ],
                // Feedback + follow-up date (and remarks, for non-call
                // channels), only shown once recorded for this entry.
                if (hasBody) ...[
                  SizedBox(
                    height: displayHeader.isNotEmpty || hasCallMeta ? 8 : 0,
                  ),
                  if (displayHeader.isNotEmpty || hasCallMeta) ...[
                    Container(height: 1, color: _border),
                    const SizedBox(height: 8),
                  ],
                  if (showRemarksInBody)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _historyFeedbackRow(
                        icon: Icons.sticky_note_2_outlined,
                        label: 'Remarks',
                        value: remarks,
                      ),
                    ),
                  if (feedback.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _historyFeedbackRow(
                        icon: Icons.reviews_outlined,
                        label: 'Feedback',
                        value: feedback,
                      ),
                    ),
                  if (hasFollowup)
                    _historyFeedbackRow(
                      icon: Icons.event_repeat_rounded,
                      label: 'Follow-up',
                      value: _formatFollowupDate(followupDateRaw),
                    ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.access_time_rounded,
                      size: 12,
                      color: _inkLighter,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        _formatHistoryDateTime(_historyTime(detail)),
                        style: const TextStyle(fontSize: 11, color: _inkLight),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Stripped-down card used for push and email entries — the
  // title/subject, the body, remarks/feedback if recorded, and when it
  // was sent. No follow-up badge or call metadata.
  Widget _simpleHistoryCard({
    required Map<String, dynamic> detail,
    required String heading,
    required String body,
    String remarks = '',
    String feedback = '',
  }) {
    final hasNotes = remarks.isNotEmpty || feedback.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () => _openFeedbackDialog(detail),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (heading.isNotEmpty)
                  Text(
                    heading,
                    style: const TextStyle(
                      fontSize: 13,
                      color: _ink,
                      fontWeight: FontWeight.w800,
                      height: 1.35,
                    ),
                  ),
                if (body.isNotEmpty) ...[
                  if (heading.isNotEmpty) const SizedBox(height: 3),
                  Text(
                    body,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: _inkLight,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                    ),
                  ),
                ],
                if (hasNotes) ...[
                  SizedBox(
                    height: heading.isNotEmpty || body.isNotEmpty ? 8 : 0,
                  ),
                  if (heading.isNotEmpty || body.isNotEmpty) ...[
                    Container(height: 1, color: _border),
                    const SizedBox(height: 8),
                  ],
                  if (remarks.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _historyFeedbackRow(
                        icon: Icons.sticky_note_2_outlined,
                        label: 'Remarks',
                        value: remarks,
                      ),
                    ),
                  if (feedback.isNotEmpty)
                    _historyFeedbackRow(
                      icon: Icons.reviews_outlined,
                      label: 'Feedback',
                      value: feedback,
                    ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.access_time_rounded,
                      size: 12,
                      color: _inkLighter,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        _formatHistoryDateTime(_historyTime(detail)),
                        style: const TextStyle(fontSize: 11, color: _inkLight),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Card header text — the sent message for SMS/WhatsApp only. Remarks
  // and customer feedback are always shown as their own labeled rows in
  // the card body instead, so they're never hidden behind the header.
  String _historyHeaderText(Map<String, dynamic> detail) {
    final notification = detail['notification'] as Map?;
    final text = notification?['text'] as Map?;
    final message = text?['message']?.toString().trim();
    if (message != null && message.isNotEmpty) return message;
    return '';
  }

  // Small pill shown on a history card when it has a follow-up date set.
  Widget _followupBadge(String followupDateRaw) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: _warning.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.event_repeat_rounded, size: 11, color: _warning),
          const SizedBox(width: 3),
          Text(
            _formatFollowupDate(followupDateRaw),
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: _warning,
            ),
          ),
        ],
      ),
    );
  }

  // Small colored pill used for call-only metadata (call status, customer
  // behaviour, tag) on a history card.
  Widget _metaChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  // Small "icon + label: value" row used to display saved remarks / the
  // follow-up date inline on a history card.
  Widget _historyFeedbackRow({
    required dynamic icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 12, color: _purple),
        const SizedBox(width: 6),
        Expanded(
          child: RichText(
            text: TextSpan(
              children: [
                TextSpan(
                  text: '$label: ',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                TextSpan(
                  text: value,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _inkLight,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // Follow-up date is stored as 'YYYY-MM-DD' — render as dd-mm-yyyy, e.g.
  // "12-08-2026".
  String _formatFollowupDate(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    return '${dt.day.toString().padLeft(2, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.year.toString().padLeft(4, '0')}';
  }
}

// ─── SMS / WhatsApp log dialog ────────────────────────────────────────
// Asks only for status (Done / Not done) + message.
class _AddLogMessageDialog extends StatefulWidget {
  final String type; // 'sms' | 'whatsapp'
  final String customerName;
  const _AddLogMessageDialog({required this.type, required this.customerName});

  @override
  State<_AddLogMessageDialog> createState() => _AddLogMessageDialogState();
}

class _AddLogMessageDialogState extends State<_AddLogMessageDialog> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF2F4FA);

  final _formKey = GlobalKey<FormState>();
  final _messageController = TextEditingController();

  bool get _isSms => widget.type == 'sms';

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop({
      // No status toggle — every logged message is recorded as 'Done'.
      'status': 'Done',
      'message': _messageController.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final color = _isSms ? _success : const Color(0xFF25D366);
    final icon =
        _isSms ? FontAwesomeIcons.commentSms : FontAwesomeIcons.whatsapp;
    final title = _isSms ? 'Log SMS' : 'Log WhatsApp';

    return Dialog(
      backgroundColor: _white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.10),
                      shape: BoxShape.circle,
                    ),
                    child: FaIcon(icon, color: color, size: 16),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                        Text(
                          widget.customerName.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: _inkLight,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Text(
                'Message',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _messageController,
                autofocus: true,
                maxLines: 3,
                maxLength: 300,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: InputDecoration(
                  hintText: 'e.g. We miss you! Use code WINBACK10 for 10% off.',
                  hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
                  filled: true,
                  fillColor: _surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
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
                    borderSide: const BorderSide(color: _accent, width: 1.4),
                  ),
                ),
                validator:
                    (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Message is required'
                            : null,
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        color: _inkLight,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  ElevatedButton(
                    onPressed: _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: _white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Save Log',
                      style: TextStyle(fontWeight: FontWeight.w800),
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
}

// ─── Call log form screen ────────────────────────────────────────────
// More fields than SMS/WhatsApp, so it's a full screen rather than a
// small dialog.
class _CallLogFormScreen extends StatefulWidget {
  final ApiService api;
  final _Customer customer;
  const _CallLogFormScreen({required this.api, required this.customer});

  @override
  State<_CallLogFormScreen> createState() => _CallLogFormScreenState();
}

class _CallLogFormScreenState extends State<_CallLogFormScreen> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _danger = Color(0xFFEF4444);

  static const _callStatuses = [
    'Connected',
    'Not Connected',
    'Busy',
    'No Answer',
    'Switched Off',
  ];
  static const _behaviours = [
    '😊 Very Happy',
    '😀 Happy',
    '😐 Neutral',
    '🙁 Disappointed',
    '😡 Frustrated',
    '📶 Network Issue',
    '🎧 Disturbance',
    '🙂 Polite Interaction',
    '😒 Rude Behavior',
    '🤔 Confused',
  ];
  static const _customerStatuses = [
    'pending',
    'contacted',
    'converted',
    'dropped',
  ];
  static const _offerTags = [
    'Interested',
    'Not Interested',
    'Offer Accepted',
    'Offer Rejected',
    'Price Objection',
    'Already Subscribed',
    'Winback',
    'Callback Requested',
    'Follow Up Needed',
    'Wrong Number',
    'Do Not Disturb',
    'Converted',
    'Other',
  ];
  static const _durationOptions = [
    '30 secs',
    '1 min',
    '2 min',
    '3 min',
    'Other',
  ];
  // Preset duration options mapped to seconds; 'Other' is handled separately
  // via the custom-minutes text field.
  static const _durationPresetSeconds = {
    '30 secs': 30,
    '1 min': 60,
    '2 min': 120,
    '3 min': 180,
  };

  final _durationController = TextEditingController();
  final _customerFeedbackController = TextEditingController();
  final _remarksController = TextEditingController();
  final _tagController = TextEditingController();

  String _callStatus = _callStatuses.first;
  String _customerBehaviour = _behaviours.first;
  String _selectedTag = _offerTags.first;
  String _selectedDuration = _durationOptions.first;
  String _updateCustomerStatus = 'contacted';
  DateTime? _followupDate;
  bool _submitting = false;

  // Follow-up is considered required whenever a date has been picked —
  // there's no separate toggle to manage.
  bool get _followupRequired => _followupDate != null;

  @override
  void dispose() {
    _durationController.dispose();
    _customerFeedbackController.dispose();
    _remarksController.dispose();
    _tagController.dispose();
    super.dispose();
  }

  // ISO format (yyyy-mm-dd) — sent to the backend in the vcon.
  String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // Display format (dd-mm-yyyy) — shown on screen only.
  String _fmtDateDisplay(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year.toString().padLeft(4, '0')}';

  String _cap(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  Future<void> _pickFollowupDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _followupDate ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _followupDate = picked);
  }

  // If "Other" is selected, use whatever custom text was typed; otherwise
  // use the chosen offer tag directly.
  String get _resolvedTag =>
      _selectedTag == 'Other' ? _tagController.text.trim() : _selectedTag;

  // Resolves the selected duration option to whole seconds for the backend.
  // 'Other' reads the custom minutes typed by the user and converts to
  // seconds; presets are looked up directly.
  int? get _resolvedDurationSeconds {
    if (_selectedDuration == 'Other') {
      final minutes = int.tryParse(_durationController.text.trim());
      if (minutes == null) return null;
      return minutes * 60;
    }
    return _durationPresetSeconds[_selectedDuration];
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      final vcon = <String, dynamic>{
        'smart_reach_customer_id': widget.customer.smartReachCustomerId,
        'communication_type': 'call',
        // No status toggle — every logged call is recorded as 'Done'.
        'communication_status': 'Done',
        'customer_feedback': _customerFeedbackController.text.trim(),
        'remarks': _remarksController.text.trim(),
        // No Call Type / Interaction Type fields on screen — every call
        // logged here is an offer call, so these are fixed defaults.
        'call_type': 'Offer Calls',
        'interaction_type': 'Call',
        'call_status': _callStatus,
        if (_resolvedDurationSeconds != null)
          'duration': _resolvedDurationSeconds,
        'customer_behaviour': _customerBehaviour,
        'followup_required': _followupRequired,
        if (_followupRequired && _followupDate != null)
          'followup_date': _fmtDate(_followupDate!),
        'update_customer_status': _updateCustomerStatus,
        if (_resolvedTag.isNotEmpty) 'tag': _resolvedTag,
      };

      final res = await widget.api.callApi(
        requestTag: 'update_smart_reach_campaign_detail',
        vcon: vcon,
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Request failed');
      }

      final customerJson = content['customer'] as Map<String, dynamic>?;
      final updatedCallCount =
          customerJson != null
              ? _Customer._i(customerJson['call_count'])
              : widget.customer.callCount + 1;
      final customerMonthCounts = customerJson?['this_month_counts'] as Map?;
      final updatedMonthCallCount =
          customerMonthCounts != null
              ? _Customer._i(customerMonthCounts['call'])
              : widget.customer.monthCallCount + 1;
      final updatedStatus =
          (customerJson != null && customerJson['status'] != null)
              ? customerJson['status'].toString()
              : _updateCustomerStatus;

      final updated = widget.customer.copyWith(
        callCount: updatedCallCount,
        monthCallCount: updatedMonthCallCount,
        status: updatedStatus,
      );

      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: _danger,
        ),
      );
      setState(() => _submitting = false);
    }
  }

  InputDecoration _decoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
      filled: true,
      fillColor: _surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
        borderSide: const BorderSide(color: _accent, width: 1.4),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: _inkLight,
      ),
    ),
  );

  Widget _dropdown({
    required String label,
    required String value,
    required List<String> items,
    required void Function(String) onChanged,
    String Function(String)? labelBuilder,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _border),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: _inkLight,
              ),
              items:
                  items
                      .map(
                        (e) => DropdownMenuItem(
                          value: e,
                          child: Text(
                            labelBuilder != null ? labelBuilder(e) : e,
                            style: const TextStyle(fontSize: 14, color: _ink),
                          ),
                        ),
                      )
                      .toList(),
              onChanged: (v) {
                if (v != null) onChanged(v);
              },
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.85;
    return Dialog(
      backgroundColor: _white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight, maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Log Call',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                        Text(
                          widget.customer.username.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: _inkLight,
                            fontWeight: FontWeight.w600,
                          ),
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
                    onPressed:
                        _submitting ? null : () => Navigator.of(context).pop(),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: _border),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Row 1: Connection Status / Duration ──
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _dropdown(
                            label: 'Connection Status',
                            value: _callStatus,
                            items: _callStatuses,
                            onChanged: (v) => setState(() => _callStatus = v),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _dropdown(
                            label: 'Duration',
                            value: _selectedDuration,
                            items: _durationOptions,
                            onChanged:
                                (v) => setState(() => _selectedDuration = v),
                          ),
                        ),
                      ],
                    ),
                    if (_selectedDuration == 'Other') ...[
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _label('Custom Duration (mins)'),
                                TextFormField(
                                  controller: _durationController,
                                  keyboardType: TextInputType.number,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: _ink,
                                  ),
                                  decoration: _decoration('e.g. 5'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(child: SizedBox.shrink()),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    // ── Row 2: Customer Behaviour / Update Status ──
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _dropdown(
                            label: 'Customer Behaviour',
                            value: _customerBehaviour,
                            items: _behaviours,
                            onChanged:
                                (v) => setState(() => _customerBehaviour = v),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _dropdown(
                            label: 'Update Status',
                            value: _updateCustomerStatus,
                            items: _customerStatuses,
                            labelBuilder: _cap,
                            onChanged:
                                (v) =>
                                    setState(() => _updateCustomerStatus = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // ── Row 3: Tag / Follow-up (+ custom tag if 'Other') ──
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _dropdown(
                            label: 'Tag',
                            value: _selectedTag,
                            items: _offerTags,
                            onChanged: (v) => setState(() => _selectedTag = v),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (_selectedTag == 'Other') ...[
                                _label('Custom Tag'),
                                TextFormField(
                                  controller: _tagController,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: _ink,
                                  ),
                                  decoration: _decoration('Enter custom tag'),
                                ),
                                const SizedBox(height: 10),
                              ],
                              _label('Follow-up Date'),
                              GestureDetector(
                                onTap: _pickFollowupDate,
                                child: AbsorbPointer(
                                  child: TextFormField(
                                    key: ValueKey(_followupDate),
                                    initialValue:
                                        _followupDate == null
                                            ? ''
                                            : _fmtDateDisplay(_followupDate!),
                                    readOnly: true,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: _ink,
                                    ),
                                    decoration: _decoration(
                                      'Select date',
                                    ).copyWith(
                                      prefixIcon: const Icon(
                                        Icons.calendar_today_rounded,
                                        size: 16,
                                        color: _inkLight,
                                      ),
                                      prefixIconConstraints:
                                          const BoxConstraints(
                                            minWidth: 34,
                                            minHeight: 0,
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
                    const SizedBox(height: 12),
                    _label('Customer Feedback'),
                    TextFormField(
                      controller: _customerFeedbackController,
                      style: const TextStyle(fontSize: 14, color: _ink),
                      decoration: _decoration('e.g. Interested'),
                    ),
                    const SizedBox(height: 12),
                    _label('Remarks'),
                    TextFormField(
                      controller: _remarksController,
                      maxLines: 2,
                      style: const TextStyle(fontSize: 14, color: _ink),
                      decoration: _decoration('e.g. Asked about price'),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: _border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed:
                          _submitting
                              ? null
                              : () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          color: _inkLight,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: _submitting ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: _white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child:
                          _submitting
                              ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: _white,
                                ),
                              )
                              : const Text(
                                'Save Call Log',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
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
    );
  }
}

// ─── Feedback dialog ──────────────────────────────────────────────────
// Same modal for every history entry, regardless of channel (call / sms /
// email / push / whatsapp). Submits against a specific
// smart_reach_detail_id, e.g.:
//   { "redir": { "for": "web", "request": "update_smart_reach_campaign_detail" },
//     "acon": { "employee_id": "EMP1023", "employee_name": "Ravi Kumar" },
//     "vcon": { "smart_reach_detail_id": 4, "remarks": "Asked about price",
//               "customer_feedback": "Interested, wants a callback",
//               "followup_required": true, "followup_date": "2026-08-15",
//               "update_customer_status": "contacted" } }
// (acon is attached automatically by ApiService — this dialog only builds
// the vcon fields.)
class _FeedbackDialog extends StatefulWidget {
  final String customerName;
  final String initialStatus;
  // True when this history entry already has feedback recorded — flips
  // the dialog's copy from "Add Feedback" to "Update Feedback" and
  // prefills the fields below with what was previously saved.
  final bool isUpdate;
  final bool initialIsDone;
  final String initialRemarks;
  final String initialCustomerFeedback;
  final bool initialFollowupRequired;
  final DateTime? initialFollowupDate;
  const _FeedbackDialog({
    required this.customerName,
    this.initialStatus = 'contacted',
    this.isUpdate = false,
    this.initialIsDone = true,
    this.initialRemarks = '',
    this.initialCustomerFeedback = '',
    this.initialFollowupRequired = false,
    this.initialFollowupDate,
  });

  @override
  State<_FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends State<_FeedbackDialog> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF2F4FA);

  static const _customerStatuses = [
    'pending',
    'contacted',
    'converted',
    'dropped',
  ];

  final _formKey = GlobalKey<FormState>();
  late final _remarksController = TextEditingController(
    text: widget.initialRemarks,
  );
  late final _feedbackController = TextEditingController(
    text: widget.initialCustomerFeedback,
  );
  late DateTime? _followupDate = widget.initialFollowupDate;
  late String _updateCustomerStatus =
      _customerStatuses.contains(widget.initialStatus)
          ? widget.initialStatus
          : 'contacted';

  // Follow-up is considered required whenever a date has been picked —
  // there's no separate toggle to manage.
  bool get _followupRequired => _followupDate != null;

  @override
  void dispose() {
    _remarksController.dispose();
    _feedbackController.dispose();
    super.dispose();
  }

  String _cap(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  // ISO format (yyyy-mm-dd) — sent to the backend in the vcon.
  String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // Display format (dd-mm-yyyy) — shown on screen only.
  String _fmtDateDisplay(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year.toString().padLeft(4, '0')}';

  Future<void> _pickFollowupDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _followupDate ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _followupDate = picked);
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop({
      // No status toggle anymore — every submission is recorded as 'Done'.
      'communicationStatus': 'Done',
      'remarks': _remarksController.text.trim(),
      'customerFeedback': _feedbackController.text.trim(),
      'followupRequired': _followupRequired,
      'followupDate':
          _followupRequired && _followupDate != null
              ? _fmtDate(_followupDate!)
              : null,
      'updateCustomerStatus': _updateCustomerStatus,
    });
  }

  InputDecoration _decoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
      filled: true,
      fillColor: _surface,
      counterText: '',
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
        borderSide: const BorderSide(color: _accent, width: 1.4),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: _inkLight,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: _white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: _purple.withOpacity(0.10),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.rate_review_rounded,
                        color: _purple,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.isUpdate
                                ? 'Update Feedback'
                                : 'Add Feedback',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                          Text(
                            widget.customerName.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: _inkLight,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _label('Remarks'),
                TextFormField(
                  controller: _remarksController,
                  maxLines: 2,
                  maxLength: 300,
                  style: const TextStyle(fontSize: 14, color: _ink),
                  decoration: _decoration('e.g. Asked about price'),
                  validator:
                      (v) =>
                          (v == null || v.trim().isEmpty)
                              ? 'Remarks are required'
                              : null,
                ),
                const SizedBox(height: 12),
                _label('Customer Feedback'),
                TextFormField(
                  controller: _feedbackController,
                  maxLines: 2,
                  maxLength: 300,
                  style: const TextStyle(fontSize: 14, color: _ink),
                  decoration: _decoration('e.g. Interested, wants a callback'),
                  validator:
                      (v) =>
                          (v == null || v.trim().isEmpty)
                              ? 'Feedback is required'
                              : null,
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label('Customer Status'),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: _surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _border),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _updateCustomerStatus,
                                isExpanded: true,
                                icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: _inkLight,
                                ),
                                items:
                                    _customerStatuses
                                        .map(
                                          (e) => DropdownMenuItem(
                                            value: e,
                                            child: Text(
                                              _cap(e),
                                              style: const TextStyle(
                                                fontSize: 14,
                                                color: _ink,
                                              ),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _updateCustomerStatus = v);
                                  }
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label('Follow-up Date'),
                          GestureDetector(
                            onTap: _pickFollowupDate,
                            child: AbsorbPointer(
                              child: TextFormField(
                                key: ValueKey(_followupDate),
                                initialValue:
                                    _followupDate == null
                                        ? ''
                                        : _fmtDateDisplay(_followupDate!),
                                readOnly: true,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: _ink,
                                ),
                                decoration: _decoration('Select date').copyWith(
                                  prefixIcon: const Icon(
                                    Icons.calendar_today_rounded,
                                    size: 16,
                                    color: _inkLight,
                                  ),
                                  prefixIconConstraints: const BoxConstraints(
                                    minWidth: 34,
                                    minHeight: 0,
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
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          color: _inkLight,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    ElevatedButton(
                      onPressed: _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: _white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 11,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        widget.isUpdate ? 'Update Feedback' : 'Submit Feedback',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Shimmer card ─────────────────────────────────────────────────────
class _ShimmerCard extends StatefulWidget {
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
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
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
        final shimmer =
            Color.lerp(
              const Color(0xFFE4E8F0),
              const Color(0xFFF8F9FC),
              _anim.value,
            )!;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE4E8F0)),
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
                      color: shimmer,
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 12,
                          width: 130,
                          decoration: BoxDecoration(
                            color: shimmer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          height: 10,
                          width: 80,
                          decoration: BoxDecoration(
                            color: shimmer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    height: 24,
                    width: 60,
                    decoration: BoxDecoration(
                      color: shimmer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(height: 1, color: const Color(0xFFE4E8F0)),
              const SizedBox(height: 12),
              Row(
                children: List.generate(
                  5,
                  (i) => Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: i == 4 ? 0 : 6),
                      child: Container(
                        height: 34,
                        decoration: BoxDecoration(
                          color: shimmer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─── Data models ────────────────────────────────────────────────────────
class _Pagination {
  final int currentPage;
  final int totalPages;
  final int totalCount;

  _Pagination({
    required this.currentPage,
    required this.totalPages,
    required this.totalCount,
  });

  factory _Pagination.fromJson(Map<String, dynamic> j) => _Pagination(
    currentPage: int.tryParse(j['current_page']?.toString() ?? '1') ?? 1,
    totalPages: int.tryParse(j['total_pages']?.toString() ?? '1') ?? 1,
    // API returns total_records for the overall count
    totalCount: int.tryParse(j['total_records']?.toString() ?? '0') ?? 0,
  );
}

class _Campaign {
  final String campaignId;
  final String campaignName;
  final String fromDate;
  final String toDate;
  final String status;
  final String createdByName;

  _Campaign({
    required this.campaignId,
    required this.campaignName,
    required this.fromDate,
    required this.toDate,
    required this.status,
    required this.createdByName,
  });

  factory _Campaign.fromJson(Map<String, dynamic> j) {
    return _Campaign(
      campaignId: j['campaign_id']?.toString() ?? '',
      campaignName: j['campaign_name']?.toString() ?? 'Unnamed campaign',
      fromDate: j['from_date']?.toString() ?? '',
      toDate: j['to_date']?.toString() ?? '',
      status: j['status']?.toString() ?? 'unknown',
      createdByName: j['created_by_name']?.toString() ?? '',
    );
  }
}

// One channel's entry from the API's `send_eligibility` object — e.g.
// send_eligibility.push = {monthly_limit, sent_this_month,
// remaining_this_month, allowed, reason, ...}. Read directly from the
// customer JSON so limits always reflect what the backend enforces.
class _ChannelEligibility {
  final int monthlyLimit;
  final int sentThisMonth;
  final int remainingThisMonth;
  final bool allowed;
  final String? reason;

  const _ChannelEligibility({
    this.monthlyLimit = 0,
    this.sentThisMonth = 0,
    this.remainingThisMonth = 0,
    this.allowed = true,
    this.reason,
  });

  factory _ChannelEligibility.fromJson(Map? j) {
    if (j == null) return const _ChannelEligibility();
    int i(dynamic v) {
      if (v == null) return 0;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString()) ?? 0;
    }

    return _ChannelEligibility(
      monthlyLimit: i(j['monthly_limit']),
      sentThisMonth: i(j['sent_this_month']),
      remainingThisMonth: i(j['remaining_this_month']),
      allowed: j['allowed'] != false,
      reason: j['reason']?.toString(),
    );
  }
}

class _Customer {
  final String userId;
  final int smartReachCustomerId;
  final String username;
  final String mobileNumber;
  final String status;
  final int orderCount;
  final double totalSpend;
  final double lifetimeValue;
  final int daysSinceLastPurchase;
  final String clusterName;
  final String teamName;
  final bool isAppInstalled;
  final String userType;
  final bool latestFollowupRequired;
  final String latestFollowupDate;
  final int callCount;
  final int smsCount;
  final int emailCount;
  final int whatsappCount;
  final int pushCount;

  // Usage within the current calendar month only — sourced from the
  // API's `this_month_counts` object. Kept for reference; the action
  // buttons now render "sent this month / monthly limit" using the
  // *Eligibility fields below instead, which come from the API's
  // `send_eligibility` object.
  final int monthCallCount;
  final int monthSmsCount;
  final int monthEmailCount;
  final int monthWhatsappCount;
  final int monthPushCount;

  // Per-channel monthly limit / usage / allowed flag — sourced straight
  // from the API's `send_eligibility` object, not a local config file.
  final _ChannelEligibility callEligibility;
  final _ChannelEligibility smsEligibility;
  final _ChannelEligibility emailEligibility;
  final _ChannelEligibility whatsappEligibility;
  final _ChannelEligibility pushEligibility;

  _Customer({
    required this.userId,
    required this.smartReachCustomerId,
    required this.username,
    required this.mobileNumber,
    required this.status,
    required this.orderCount,
    required this.totalSpend,
    required this.lifetimeValue,
    required this.daysSinceLastPurchase,
    required this.clusterName,
    required this.teamName,
    required this.isAppInstalled,
    required this.userType,
    this.latestFollowupRequired = false,
    this.latestFollowupDate = '',
    required this.callCount,
    required this.smsCount,
    required this.emailCount,
    required this.whatsappCount,
    required this.pushCount,
    this.monthCallCount = 0,
    this.monthSmsCount = 0,
    this.monthEmailCount = 0,
    this.monthWhatsappCount = 0,
    this.monthPushCount = 0,
    this.callEligibility = const _ChannelEligibility(),
    this.smsEligibility = const _ChannelEligibility(),
    this.emailEligibility = const _ChannelEligibility(),
    this.whatsappEligibility = const _ChannelEligibility(),
    this.pushEligibility = const _ChannelEligibility(),
  });

  static double _d(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  static int _i(dynamic v) {
    if (v == null) return 0;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString()) ?? 0;
  }

  factory _Customer.fromJson(Map<String, dynamic> j) {
    final monthCounts =
        (j['this_month_counts'] as Map?)?.cast<String, dynamic>() ?? const {};
    final eligibility =
        (j['send_eligibility'] as Map?)?.cast<String, dynamic>() ?? const {};
    return _Customer(
      userId: j['user_id']?.toString() ?? '',
      smartReachCustomerId: _i(j['smart_reach_customer_id']),
      username: j['username']?.toString() ?? 'Unknown',
      mobileNumber: j['mobile_number']?.toString() ?? '',
      status: j['status']?.toString() ?? 'pending',
      orderCount: _i(j['order_count']),
      totalSpend: _d(j['total_spend']),
      lifetimeValue: _d(j['lifetime_value']),
      daysSinceLastPurchase: _i(j['days_since_last_purchase']),
      clusterName: j['cluster_name']?.toString() ?? '',
      teamName: j['team_name']?.toString() ?? '',
      isAppInstalled: _i(j['is_app_installed']) == 1,
      userType: j['user_type']?.toString() ?? '',
      latestFollowupRequired: j['latest_followup_required'] == true,
      latestFollowupDate: j['latest_followup_date']?.toString().trim() ?? '',
      callCount: _i(j['call_count']),
      smsCount: _i(j['sms_count']),
      emailCount: _i(j['email_count']),
      whatsappCount: _i(j['whatsapp_count']),
      pushCount: _i(j['push_count']),
      monthCallCount: _i(monthCounts['call']),
      monthSmsCount: _i(monthCounts['sms']),
      monthEmailCount: _i(monthCounts['email']),
      monthWhatsappCount: _i(monthCounts['whatsapp']),
      monthPushCount: _i(monthCounts['push']),
      callEligibility: _ChannelEligibility.fromJson(
        eligibility['call'] as Map?,
      ),
      smsEligibility: _ChannelEligibility.fromJson(eligibility['sms'] as Map?),
      emailEligibility: _ChannelEligibility.fromJson(
        eligibility['email'] as Map?,
      ),
      whatsappEligibility: _ChannelEligibility.fromJson(
        eligibility['whatsapp'] as Map?,
      ),
      pushEligibility: _ChannelEligibility.fromJson(
        eligibility['push'] as Map?,
      ),
    );
  }

  _Customer copyWith({
    int? callCount,
    int? smsCount,
    int? emailCount,
    int? whatsappCount,
    int? pushCount,
    int? monthCallCount,
    int? monthSmsCount,
    int? monthEmailCount,
    int? monthWhatsappCount,
    int? monthPushCount,
    String? status,
  }) {
    return _Customer(
      userId: userId,
      smartReachCustomerId: smartReachCustomerId,
      username: username,
      mobileNumber: mobileNumber,
      status: status ?? this.status,
      orderCount: orderCount,
      totalSpend: totalSpend,
      lifetimeValue: lifetimeValue,
      daysSinceLastPurchase: daysSinceLastPurchase,
      clusterName: clusterName,
      teamName: teamName,
      isAppInstalled: isAppInstalled,
      userType: userType,
      latestFollowupRequired: latestFollowupRequired,
      latestFollowupDate: latestFollowupDate,
      callCount: callCount ?? this.callCount,
      smsCount: smsCount ?? this.smsCount,
      emailCount: emailCount ?? this.emailCount,
      whatsappCount: whatsappCount ?? this.whatsappCount,
      pushCount: pushCount ?? this.pushCount,
      monthCallCount: monthCallCount ?? this.monthCallCount,
      monthSmsCount: monthSmsCount ?? this.monthSmsCount,
      monthEmailCount: monthEmailCount ?? this.monthEmailCount,
      monthWhatsappCount: monthWhatsappCount ?? this.monthWhatsappCount,
      monthPushCount: monthPushCount ?? this.monthPushCount,
      callEligibility: callEligibility,
      smsEligibility: smsEligibility,
      emailEligibility: emailEligibility,
      whatsappEligibility: whatsappEligibility,
      pushEligibility: pushEligibility,
    );
  }
}
