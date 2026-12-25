// lib/screens/campaign_verify_send_screen.dart
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/api_service.dart';
import '../widgets/app_logo_avatar.dart';

// ═══════════════════════════════════════════════════════════════════════════
// CAMPAIGN → VERIFY & SEND SCREEN
//   1. Notification preview   (how the push will look)
//   2. Audience summary card  (name, filters, total / selected customers)
//   3. Search + customer list (select / unselect customers)
//   4. Send                   (push_notification for the selected customers)
//
// Opened from the New campaign screen once a notification AND an audience
// are chosen. Pops with `true` when the campaign was sent.
//
// Selection model: every customer of the audience is selected by default
// ("all mode"); unticking a customer adds it to `_excluded`. After
// "Select all" is turned off the screen switches to "pick mode" where only
// ticked customers (`_included`) are sent. This way a big audience never
// has to be fully loaded just to be selected.
//
// Hyviun sends spu_id as product_id, Velon sends product_id.
// ═══════════════════════════════════════════════════════════════════════════
class CampaignVerifySendScreen extends StatefulWidget {
  final ApiService api;
  final Map<String, dynamic> notification;
  final Map<String, dynamic> audience;

  const CampaignVerifySendScreen({
    super.key,
    required this.api,
    required this.notification,
    required this.audience,
  });

  @override
  State<CampaignVerifySendScreen> createState() =>
      _CampaignVerifySendScreenState();
}

class _CampaignVerifySendScreenState extends State<CampaignVerifySendScreen> {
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

  static const int _perPage = 20;

  // notification image is served through the PHP proxy (avoids CORS)
  static const String _imgProxyHost = 'ni.nativer.in';
  static const String _imgProxyPath =
      '/ac/gamma/crista/api/Notification/getnotificationimage.php';

  // ── shortcuts to the passed-in data ──
  Map<String, dynamic> get _n => widget.notification;
  Map<String, dynamic> get _a => widget.audience;

  String get _type => (_n['type'] ?? '').toString().toLowerCase();
  String get _bt => (_n['business_type'] ?? '').toString().toLowerCase();

  /// Hyviun → spu_id, Velon → product_id (only for product notifications)
  String get _productId {
    if (_type != 'product') return '';
    if (_bt == 'velon') return (_n['product_id'] ?? '').toString();
    // hyviun: product_id of the saved row already holds the spu_id
    final pid = (_n['product_id'] ?? '').toString();
    if (pid.startsWith('SPU_')) return pid;
    final spu = (_n['spu_id'] ?? '').toString();
    return spu.isNotEmpty ? spu : _spuFromLookup; // old rows: look it up
  }

  // Hyviun: if the saved row has no spu_id, it is looked up from product_id
  String _spuFromLookup = '';
  bool _spuResolving = false;

  Future<void> _resolveSpu() async {
    if (_type != 'product' || _bt == 'velon') return;
    if ((_n['spu_id'] ?? '').toString().isNotEmpty) return;
    final pid = (_n['product_id'] ?? '').toString();
    if (pid.isEmpty || pid.startsWith('SPU_')) return;
    _spuResolving = true; // called from initState: no setState needed
    try {
      final today = DateTime.now().toIso8601String().substring(0, 10);
      for (final order in const ['Regular Order', 'Preorder']) {
        final dynamic res = await widget.api.callApi(
          requestTag: 'get_app_product_list',
          vcon: {
            'order_type': order,
            'type': '',
            'search_term': '',
            'product_id': pid,
            'current_date': today,
            'page': 1,
            'per_page': 20,
          },
          requireAuth: true,
        );
        final c =
            (res is Map && res['content'] is Map)
                ? Map<String, dynamic>.from(res['content'] as Map)
                : <String, dynamic>{};
        for (final e in (c['list'] as List? ?? [])) {
          if (e is Map &&
              '${e['product_id']}' == pid &&
              e['active_price'] is Map) {
            final spu = ((e['active_price'] as Map)['spu_id'] ?? '').toString();
            if (spu.isNotEmpty) {
              if (mounted) setState(() => _spuFromLookup = spu);
              return;
            }
          }
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _spuResolving = false);
    }
  }

  String get _contentId =>
      (_n['notification_content_id'] ??
              _n['content_id'] ??
              _n['notification_id'] ??
              _n['id'] ??
              '')
          .toString();

  String get _audienceId => (_a['audience_id'] ?? '').toString();

  /// Problems that make sending impossible (shown above the Send button).
  String? get _blockingError {
    if (_type == 'product' && _productId.isEmpty) {
      if (_spuResolving) return 'Checking product…';
      return 'This notification has no product saved. Create it again '
          'with a product selected.';
    }
    if (_contentId.isEmpty || _audienceId.isEmpty) {
      return 'Missing notification or audience id';
    }
    return null;
  }

  // ── customers ──
  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _debounce;
  String _query = '';

  List<Map<String, dynamic>> _users = [];
  int _uPage = 1;
  int _uTotal = 0;
  int _uReq = 0;
  bool _uHasNext = false;
  bool _uLoading = true;
  bool _uLoadingMore = false;
  bool _loadingAll = false; // loading every page so search covers everyone
  String? _uError;
  String? _moreError;

  // ── selection ──
  bool _allMode = true;
  final Set<String> _excluded = {}; // all mode: customers that are unticked
  final Set<String> _included = {}; // pick mode: customers that are ticked
  final Set<String> _noApp =
      {}; // loaded customers without the app (not selectable)
  final Map<String, String> _names = {}; // user_id → username

  // ── ui ──
  bool _stmtOpen = false;
  Future<Uint8List?>? _imgFuture;

  // ── send ──
  bool _sending = false;
  String _sendStage = '';
  String? _sendError;
  static const int _sendWaitSecs = 5; // "please wait" countdown while sending
  int _waitSecs = 0;
  Timer? _waitTimer;

  @override
  void initState() {
    super.initState();
    final raw = (_n['image'] ?? '').toString().trim();
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      _imgFuture = _fetchImage(raw);
    }
    _scroll.addListener(() {
      if (_query.isNotEmpty || !_scroll.hasClients) return;
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
        _loadUsers(more: true);
      }
    });
    _searchFocus.addListener(() {
      if (mounted) setState(() {});
    });
    _loadUsers();
    _resolveSpu();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _waitTimer?.cancel();
    _scroll.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  // ── helpers ───────────────────────────────────────────────────────────────
  int _toInt(dynamic v) =>
      v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0;

  Map<String, dynamic> _mapOf(dynamic v) =>
      v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

  List<Map<String, dynamic>> _listOf(dynamic v) =>
      v is List
          ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];

  String _uid(Map<String, dynamic> u) => (u['user_id'] ?? '').toString();

  /// Unwraps {content:{...}} or the top-level body and throws on error.
  Map<String, dynamic> _bodyOf(dynamic res) {
    if (res is! Map) throw Exception('Unexpected response');
    final root = Map<String, dynamic>.from(res);
    final inner =
        root['content'] is Map
            ? Map<String, dynamic>.from(root['content'] as Map)
            : root;
    if (root['error'] == true || inner['error'] == true) {
      throw Exception(
        (inner['message'] ?? root['message'] ?? 'Request failed').toString(),
      );
    }
    return inner;
  }

  // ── image (via proxy) ─────────────────────────────────────────────────────
  Future<Uint8List?> _fetchImage(String url) async {
    try {
      final res = await http
          .get(
            Uri.https(_imgProxyHost, _imgProxyPath, {'url': url}),
            headers: const {'Accept': 'image/*'},
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) return null;
      return res.bodyBytes;
    } catch (e) {
      debugPrint('Preview image load failed: $e');
      return null;
    }
  }

  // ── load customers (get_notification_audience) ───────────────────────────
  /// One page of customers, using the audience's saved filters.
  Future<({List<Map<String, dynamic>> list, int total, bool hasNext})>
  _fetchUsersPage(int page, int perPage) async {
    final vcon = <String, dynamic>{
      ..._mapOf(_a['filters']),
      'action': 'get_audience',
      'page': page,
      'per_page': perPage,
    };
    final res = await widget.api.callApi(
      requestTag: 'get_notification_audience',
      vcon: vcon,
      requireAuth: true,
    );
    final body = _bodyOf(res);
    final pg = _mapOf(body['pagination']);
    final st = _mapOf(body['statement']);
    return (
      list: _listOf(body['data']),
      total: _toInt(pg['total_records'] ?? st['audience_size']),
      hasNext: pg['has_next_page'] == true,
    );
  }

  /// Returns true when the page was loaded.
  Future<bool> _loadUsers({bool more = false}) async {
    if (more && (_uLoadingMore || _uLoading || !_uHasNext)) return false;
    final id = ++_uReq;
    final page = more ? _uPage + 1 : 1;
    setState(() {
      if (more) {
        _uLoadingMore = true;
        _moreError = null;
      } else {
        _uLoading = true;
        _uError = null;
      }
    });
    try {
      final r = await _fetchUsersPage(page, _perPage);
      if (!mounted || id != _uReq) return false;
      if (!more) _noApp.clear();
      for (final u in r.list) {
        final uid = _uid(u);
        if (uid.isNotEmpty) _names[uid] = (u['username'] ?? '').toString();
        if (uid.isNotEmpty && !_hasApp(u)) _noApp.add(uid);
      }
      setState(() {
        _users = more ? [..._users, ...r.list] : r.list;
        _uPage = page;
        _uTotal = r.total;
        _uHasNext = r.hasNext && r.list.isNotEmpty;
        _uLoading = false;
        _uLoadingMore = false;
      });
      return true;
    } catch (e) {
      if (!mounted || id != _uReq) return false;
      final msg = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _uLoading = false;
        _uLoadingMore = false;
        if (more) {
          _moreError = msg;
        } else {
          _uError = msg;
        }
      });
      return false;
    }
  }

  /// Search works on loaded customers, so while a search is active every
  /// remaining page is loaded in the background.
  Future<void> _loadAllRemaining() async {
    if (_loadingAll) return;
    setState(() => _loadingAll = true);
    try {
      while (mounted && _query.isNotEmpty && _uHasNext) {
        if (_uLoading || _uLoadingMore) {
          await Future.delayed(const Duration(milliseconds: 150));
          continue;
        }
        final ok = await _loadUsers(more: true);
        if (!ok) break;
      }
    } finally {
      if (mounted) setState(() => _loadingAll = false);
    }
  }

  void _onSearchChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() => _query = v.trim().toLowerCase());
      if (_query.isNotEmpty && _uHasNext) _loadAllRemaining();
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _search.clear();
    setState(() => _query = '');
  }

  List<Map<String, dynamic>> get _filtered {
    if (_query.isEmpty) return _users;
    return _users.where((u) {
      final hay = [
        u['username'],
        u['mobile_number'],
        u['user_id'],
        u['cluster_name'],
        u['customer_group_name'],
      ].map((e) => (e ?? '').toString().toLowerCase()).join(' ');
      return hay.contains(_query);
    }).toList();
  }

  // ── selection ─────────────────────────────────────────────────────────────
  /// Only customers who have the app installed can be selected.
  bool _hasApp(Map<String, dynamic> u) => u['is_app_installed'] == true;

  /// Customers of the audience that can be selected (no-app ones left out;
  /// settles as more pages are loaded).
  int get _selectableTotal {
    final c = _uTotal - _noApp.length;
    return c < 0 ? 0 : c;
  }

  bool _isSel(String id) =>
      _allMode ? !_excluded.contains(id) : _included.contains(id);

  void _setSel(String id, bool v) {
    if (_allMode) {
      v ? _excluded.remove(id) : _excluded.add(id);
    } else {
      v ? _included.add(id) : _included.remove(id);
    }
  }

  int get _selCount {
    if (!_allMode) return _included.length;
    final c = _uTotal - _noApp.length - _excluded.length;
    return c < 0 ? 0 : c;
  }

  void _toggleUser(Map<String, dynamic> u) {
    final id = _uid(u);
    if (id.isEmpty || _sending || !_hasApp(u))
      return; // no app → not selectable
    setState(() {
      _setSel(id, !_isSel(id));
      _sendError = null;
    });
  }

  /// Header checkbox. Without a search it flips the whole audience; with a
  /// search it only flips the customers that match.
  void _toggleAll() {
    if (_sending) return;
    setState(() {
      _sendError = null;
      if (_query.isNotEmpty) {
        final ids =
            _filtered
                .where(_hasApp)
                .map(_uid)
                .where((e) => e.isNotEmpty)
                .toList();
        final allOn = ids.isNotEmpty && ids.every(_isSel);
        for (final id in ids) {
          _setSel(id, !allOn);
        }
      } else {
        final allOn = _selectableTotal > 0 && _selCount >= _selectableTotal;
        _allMode = !allOn;
        _excluded.clear();
        _included.clear();
      }
    });
  }

  bool? get _headerCheck {
    if (_query.isNotEmpty) {
      final ids =
          _filtered
              .where(_hasApp)
              .map(_uid)
              .where((e) => e.isNotEmpty)
              .toList();
      if (ids.isEmpty) return false;
      final on = ids.where(_isSel).length;
      return on == 0 ? false : (on == ids.length ? true : null);
    }
    final c = _selCount;
    if (c == 0) return false;
    return c >= _selectableTotal ? true : null;
  }

  // ── send ──────────────────────────────────────────────────────────────────
  Future<void> _send() async {
    if (_sending) return;
    final err = _blockingError;
    if (err != null) {
      setState(() => _sendError = err);
      return;
    }
    final count = _selCount;
    if (count == 0) return;

    final ok = await _confirmDialog(count);
    if (ok != true || !mounted) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _sendError = null;
      _sendStage = 'Preparing…';
      _waitSecs = _sendWaitSecs;
    });
    // 5 second "please wait" countdown; the API call runs in parallel and the
    // result is shown once both are finished.
    _waitTimer?.cancel();
    _waitTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _waitSecs = _waitSecs > 0 ? _waitSecs - 1 : 0);
      if (_waitSecs <= 0) t.cancel();
    });
    final minWait = Future.delayed(const Duration(seconds: _sendWaitSecs));

    try {
      // 1) the user ids to send to
      final names = <String, String>{};
      if (_allMode) {
        // whole audience minus the unticked ones → load the remaining pages
        final all = <Map<String, dynamic>>[..._users];
        var page = _uPage;
        var hasNext = _uHasNext;
        while (hasNext) {
          page++;
          if (!mounted) return;
          setState(
            () => _sendStage = 'Collecting users ${all.length}/$_uTotal',
          );
          final r = await _fetchUsersPage(page, _perPage);
          all.addAll(r.list);
          hasNext = r.hasNext && r.list.isNotEmpty;
        }
        for (final u in all) {
          final uid = _uid(u);
          if (uid.isEmpty || _excluded.contains(uid) || !_hasApp(u)) continue;
          names[uid] = (u['username'] ?? '').toString();
        }
      } else {
        for (final uid in _included) {
          names[uid] = _names[uid] ?? '';
        }
      }
      if (names.isEmpty) throw Exception('No customers selected');

      // 2) push_notification
      if (!mounted) return;
      setState(() => _sendStage = 'Sending to ${names.length} customers…');
      final auth = await widget.api.getAuthContext();
      final vcon = <String, dynamic>{
        'notification_content_id': _contentId,
        'audience_id': _audienceId,
        if (_productId.isNotEmpty) 'product_id': _productId,
        'sent_by_id': auth['employee_id'] ?? '',
        'sent_by_name': auth['employee_name'] ?? '',
        'notifications': [
          for (final uid in names.keys) {'user_id': uid},
        ],
      };
      final res = await widget.api.callApi(
        requestTag: 'push_notification',
        vcon: vcon,
        requireAuth: true,
      );
      if (res is Map && res['error'] == true) {
        throw Exception(res['message']?.toString() ?? 'Send failed');
      }
      if (!mounted) return;
      final result = _parseResult(res, names);
      await minWait; // make sure the 5 sec wait has completed
      if (!mounted) return;
      _waitTimer?.cancel();
      setState(() {
        _sending = false;
        _sendStage = '';
        _waitSecs = 0;
      });
      await _showResult(result);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      _waitTimer?.cancel();
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sendStage = '';
        _waitSecs = 0;
        _sendError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  /// Slightly tilted paper-plane icon used on the send button and popup.
  Widget _sendIcon({double size = 18, Color? color}) => Transform.rotate(
    angle: -0.45, // ≈ -26° → plane points up-right
    child: Icon(Icons.send_rounded, size: size, color: color),
  );

  /// Centered confirmation popup with the audience summary.
  Future<bool?> _confirmDialog(int count) {
    final title = (_n['title'] ?? '').toString();
    final audience = (_a['audience_name'] ?? '').toString();

    Widget row(IconData icon, String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: _inkLight),
          const SizedBox(width: 8),
          Text(
            '$label  ',
            style: const TextStyle(fontSize: 12.5, color: _inkLight),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
          ),
        ],
      ),
    );

    return showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder:
          (ctx) => Dialog(
            backgroundColor: _white,
            insetPadding: const EdgeInsets.symmetric(horizontal: 28),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: const BoxDecoration(
                      color: _accentSoft,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: _sendIcon(size: 26, color: _accent),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Send notification?',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Please confirm the summary below',
                    style: TextStyle(fontSize: 12.5, color: _inkLight),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: _accentSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        Text(
                          '$count',
                          style: const TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                            color: _accent,
                            height: 1.1,
                          ),
                        ),
                        Text(
                          count == 1
                              ? 'customer selected'
                              : 'customers selected',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  row(
                    Icons.notifications_active_rounded,
                    'Notification',
                    title.isEmpty ? 'No title' : title,
                  ),
                  row(
                    Icons.groups_rounded,
                    'Audience',
                    audience.isEmpty ? 'Untitled audience' : audience,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _ink,
                              side: const BorderSide(color: _border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Cancel',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: ElevatedButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _accent,
                              foregroundColor: _white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _sendIcon(size: 16),
                                const SizedBox(width: 6),
                                const Text(
                                  'Send',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14.5,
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
            ),
          ),
    );
  }

  /// Handles both response shapes (batch object / per-user list + summary).
  /// "error: false" can still carry failures, so counts are read, not the flag.
  Map<String, dynamic> _parseResult(dynamic res, Map<String, String> names) {
    final root = _mapOf(res);
    final inner = root['content'] is Map ? _mapOf(root['content']) : root;
    final data = inner['data'];
    final summary = _mapOf(inner['summary']);
    final users = <Map<String, dynamic>>[];
    var total = 0, saved = 0, failed = 0, pushSent = 0;

    if (data is Map) {
      final d = Map<String, dynamic>.from(data);
      total = _toInt(d['total_users']);
      saved = _toInt(d['total_successful']);
      failed = _toInt(d['total_failed']);
      pushSent = _toInt(d['total_fcm_sent']);
      for (final r in _listOf(d['results'])) {
        users.addAll(_listOf(r['results']));
      }
    } else if (data is List) {
      users.addAll(_listOf(data));
      total = _toInt(summary['total']);
      saved = _toInt(summary['successful']);
      failed = _toInt(summary['failed']);
      pushSent = _toInt(summary['fcm_sent']);
    }
    if (total == 0) total = users.length;

    final problems = <Map<String, String>>[];
    for (final u in users) {
      final fcm = _mapOf(u['fcm']);
      final statusOk = (u['status'] ?? '').toString() == 'success';
      final pushed = fcm['sent'] == true;
      if (statusOk && pushed) continue;
      final uid = (u['user_id'] ?? '').toString();
      var name = names[uid] ?? '';
      if (name.isEmpty) name = (u['user_name'] ?? '').toString();
      final reason =
          (u['error_message'] ?? fcm['error'] ?? 'Not delivered').toString();
      problems.add({'id': uid, 'name': name, 'reason': reason});
    }
    return {
      'message': (inner['message'] ?? root['message'] ?? '').toString(),
      'total': total,
      'saved': saved,
      'failed': failed,
      'pushSent': pushSent,
      'problems': problems,
    };
  }

  Future<void> _showResult(Map<String, dynamic> r) {
    final problems = (r['problems'] as List).cast<Map<String, String>>();
    final total = r['total'] as int;
    final pushSent = r['pushSent'] as int;
    final allGood = problems.isEmpty;

    Widget tile(String v, String l, Color bg, Color fg) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              v,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
            Text(
              l,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.8,
            ),
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            decoration: const BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        allGood
                            ? Icons.check_circle_rounded
                            : Icons.warning_amber_rounded,
                        color: allGood ? _success : _warning,
                        size: 24,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          allGood ? 'Campaign sent' : 'Sent with issues',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if ((r['message'] as String).isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      r['message'] as String,
                      style: const TextStyle(fontSize: 12.5, color: _inkLight),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      tile('$total', 'Total', _accentSoft, _accent),
                      const SizedBox(width: 8),
                      tile(
                        '$pushSent',
                        'Push sent',
                        const Color(0xFFDCFCE7),
                        const Color(0xFF059669),
                      ),
                      const SizedBox(width: 8),
                      tile(
                        '${problems.length}',
                        'Not delivered',
                        problems.isEmpty ? _surface : const Color(0xFFFEE2E2),
                        problems.isEmpty ? _inkLight : _danger,
                      ),
                    ],
                  ),
                  if (problems.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Text(
                      'NOT DELIVERED',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: _inkLight,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: problems.length,
                        separatorBuilder:
                            (_, __) =>
                                const Divider(height: 14, color: _border),
                        itemBuilder: (_, i) {
                          final p = problems[i];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p['name']!.isEmpty ? p['id']! : p['name']!,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                p['reason']!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: _danger,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: _white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Done',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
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

  // ── small UI pieces ───────────────────────────────────────────────────────
  Widget _pill(String t, Color bg, Color fg, {IconData? icon}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
        ],
        Text(
          t,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
      ],
    ),
  );

  BoxDecoration _cardDeco() => BoxDecoration(
    color: _white,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: _border),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withOpacity(0.04),
        blurRadius: 14,
        offset: const Offset(0, 5),
      ),
    ],
  );

  Widget _spinner() => const Center(
    child: SizedBox(
      width: 26,
      height: 26,
      child: CircularProgressIndicator(
        strokeWidth: 2.5,
        valueColor: AlwaysStoppedAnimation<Color>(_accent),
      ),
    ),
  );

  // ── 1. notification preview ───────────────────────────────────────────────
  Widget _previewImage() {
    return FutureBuilder<Uint8List?>(
      future: _imgFuture,
      builder: (_, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Container(color: _surface, child: _spinner());
        }
        final bytes = snap.data;
        if (bytes == null) {
          return Container(
            color: _surface,
            alignment: Alignment.center,
            child: const Icon(
              Icons.image_not_supported_rounded,
              size: 26,
              color: _inkLighter,
            ),
          );
        }
        return Image.memory(
          bytes,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder:
              (_, __, ___) => Container(
                color: _surface,
                alignment: Alignment.center,
                child: const Icon(
                  Icons.broken_image_rounded,
                  size: 26,
                  color: _inkLighter,
                ),
              ),
        );
      },
    );
  }

  Widget _notificationPreview() {
    final title = (_n['title'] ?? '').toString();
    final content = (_n['content'] ?? '').toString();
    final hasImage = _imgFuture != null;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppLogoAvatar(app: _bt, size: 20),
              const SizedBox(width: 6),
              Text(
                _bt.isEmpty ? 'APP' : _bt.toUpperCase(),
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: _inkLight,
                  letterSpacing: 0.5,
                ),
              ),
              const Text(
                '  •  now',
                style: TextStyle(fontSize: 10.5, color: _inkLighter),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            title.isEmpty ? 'No title' : title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          if (content.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              content,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                color: _inkLight,
                height: 1.3,
              ),
            ),
          ],
          if (hasImage) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 110,
                width: double.infinity,
                child: _previewImage(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── 2. audience summary card ──────────────────────────────────────────────
  Widget _audienceSummary() {
    final name = (_a['audience_name'] ?? '').toString();
    final statement = (_a['filter_statement'] ?? '').toString();

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _accentSoft,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.groups_rounded,
                  size: 19,
                  color: _accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? 'Untitled audience' : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (statement.isNotEmpty) ...[
            const SizedBox(height: 6),
            GestureDetector(
              onTap:
                  statement.length > 90
                      ? () => setState(() => _stmtOpen = !_stmtOpen)
                      : null,
              behavior: HitTestBehavior.opaque,
              child: Text(
                statement,
                maxLines: _stmtOpen ? null : 2,
                overflow:
                    _stmtOpen ? TextOverflow.visible : TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: _inkLight,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// One slim line shown instead of the two cards while searching, so the
  /// customer list gets the whole screen.
  Widget _summaryStrip() {
    final title = (_n['title'] ?? '').toString();
    final aud = (_a['audience_name'] ?? '').toString();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.notifications_active_rounded,
            size: 14,
            color: _accent,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              title.isEmpty ? 'No title' : title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Icon(
              Icons.arrow_forward_rounded,
              size: 13,
              color: _inkLighter,
            ),
          ),
          const Icon(Icons.groups_rounded, size: 14, color: _accent),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              aud.isEmpty ? 'Audience' : aud,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── 3. search + select all (pinned) ───────────────────────────────────────
  Widget _controls() {
    final searching = _query.isNotEmpty;
    final matches = searching ? _filtered.length : 0;
    return Container(
      color: _surface,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        children: [
          SizedBox(
            height: 42,
            child: TextField(
              controller: _search,
              focusNode: _searchFocus,
              onChanged: _onSearchChanged,
              enabled: !_sending,
              textAlignVertical: TextAlignVertical.center,
              style: const TextStyle(fontSize: 14, color: _ink),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.zero,
                hintText: 'Search by name, mobile or cluster',
                hintStyle: const TextStyle(color: _inkLight, fontSize: 14),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: _inkLight,
                  size: 20,
                ),
                suffixIcon:
                    _search.text.isEmpty
                        ? null
                        : IconButton(
                          onPressed: _clearSearch,
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: _inkLight,
                          ),
                        ),
                filled: true,
                fillColor: _white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _accent),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: InkWell(
              onTap: _uLoading || _selectableTotal == 0 ? null : _toggleAll,
              child: Row(
                children: [
                  Checkbox(
                    value: _headerCheck,
                    tristate: true,
                    activeColor: _accent,
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
                    onChanged:
                        _uLoading || _selectableTotal == 0 || _sending
                            ? null
                            : (_) => _toggleAll(),
                  ),
                  Expanded(
                    child: Text(
                      searching
                          ? 'Select all matches ($matches)'
                          : 'Select all',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ),
                  Text(
                    _uLoading
                        ? '…'
                        : '$_selCount of $_selectableTotal selected',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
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

  Widget _userRow(Map<String, dynamic> u) {
    final id = _uid(u);
    final installed = u['is_app_installed'] == true;
    final selected = installed && id.isNotEmpty && _isSel(id);
    final name = (u['username'] ?? '').toString().trim();
    final mobile = (u['mobile_number'] ?? '').toString();
    final group = (u['customer_group_name'] ?? '').toString();
    final cluster = (u['cluster_name'] ?? '').toString();
    return GestureDetector(
      onTap: installed ? () => _toggleUser(u) : null,
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: installed ? 1 : 0.5, // dimmed: no app → cannot be selected
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          padding: const EdgeInsets.fromLTRB(2, 2, 10, 2),
          decoration: BoxDecoration(
            color: selected ? _accentSoft : _white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? _accent : _border,
              width: selected ? 1.3 : 1,
            ),
          ),
          child: Row(
            children: [
              Checkbox(
                value: selected,
                activeColor: _accent,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
                onChanged:
                    (_sending || !installed) ? null : (_) => _toggleUser(u),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? id : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    Text(
                      [mobile, cluster].where((s) => s.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: _inkLight),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (group.isNotEmpty) _pill(group, _surface, _inkLight),
                  if (group.isNotEmpty) const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        installed
                            ? Icons.phone_android_rounded
                            : Icons.phonelink_erase_rounded,
                        size: 11,
                        color: installed ? _success : _inkLighter,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        installed ? 'App' : 'No app',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: installed ? _success : _inkLighter,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _message(String msg, {VoidCallback? onRetry}) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          msg,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: _inkLight),
        ),
        if (onRetry != null)
          TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );

  /// The customer list, as slivers under the pinned search header.
  List<Widget> _userSlivers() {
    if (_uLoading) {
      return [
        SliverToBoxAdapter(
          child: Padding(padding: const EdgeInsets.all(28), child: _spinner()),
        ),
      ];
    }
    if (_uError != null) {
      return [
        SliverToBoxAdapter(child: _message(_uError!, onRetry: _loadUsers)),
      ];
    }
    final list = _filtered;
    if (list.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: _message(
            _query.isNotEmpty && (_uHasNext || _loadingAll)
                ? 'Searching all customers…'
                : _query.isNotEmpty
                ? 'No customers match your search'
                : 'No customers in this audience',
          ),
        ),
      ];
    }
    return [
      SliverList(
        delegate: SliverChildBuilderDelegate(
          (_, i) => _userRow(list[i]),
          childCount: list.length,
        ),
      ),
      if (_uLoadingMore || _loadingAll)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(14),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
        ),
      if (_moreError != null)
        SliverToBoxAdapter(
          child: _message(
            'Could not load more customers',
            onRetry: () => _loadUsers(more: true),
          ),
        ),
    ];
  }

  // ── 4. bottom bar ─────────────────────────────────────────────────────────
  Widget _bottomBar() {
    final count = _selCount;
    final busy = _uLoadingMore || _loadingAll;
    final blocking = _blockingError;

    String label;
    VoidCallback? action;
    if (_sending) {
      label =
          _waitSecs > 0
              ? 'Sending… please wait ${_waitSecs}s'
              : (_sendStage.isEmpty ? 'Sending…' : _sendStage);
    } else if (_uLoading) {
      label = 'Loading customers…';
    } else if (_uError != null) {
      label = 'Could not load customers';
    } else if (_uTotal == 0) {
      label = 'No customers in this audience';
    } else if (count == 0) {
      label = 'Select at least one customer';
    } else if (busy) {
      label = 'Loading customers…';
    } else if (blocking != null) {
      label = 'Cannot send';
    } else {
      label = 'Send Notification';
      action = _send;
    }

    final error = _sendError ?? blocking;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(top: BorderSide(color: _border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  error,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _danger,
                  ),
                ),
              ),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton(
                onPressed: _sending ? null : action,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: _white,
                  disabledBackgroundColor:
                      _sending ? _accent.withOpacity(0.7) : _border,
                  disabledForegroundColor: _sending ? _white : _inkLight,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child:
                    _sending
                        ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  _white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                label,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        )
                        : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (action != null) ...[
                              _sendIcon(size: 18),
                              const SizedBox(width: 8),
                            ],
                            Flexible(
                              child: Text(
                                label,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_sending,
      child: Scaffold(
        backgroundColor: _surface,
        appBar: AppBar(
          backgroundColor: _white,
          elevation: 0,
          scrolledUnderElevation: 0,
          iconTheme: const IconThemeData(color: _ink),
          title: const Text(
            'Verify & send',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(height: 1, color: _border),
          ),
        ),
        body: CustomScrollView(
          controller: _scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics:
              _sending
                  ? const NeverScrollableScrollPhysics()
                  : const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: AnimatedSize(
                duration: const Duration(milliseconds: 180),
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child:
                      (_searchFocus.hasFocus || _query.isNotEmpty)
                          ? _summaryStrip()
                          : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _notificationPreview(),
                              const SizedBox(height: 8),
                              _audienceSummary(),
                            ],
                          ),
                ),
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _PinnedBox(height: 94, child: _controls()),
            ),
            ..._userSlivers(),
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
          ],
        ),
        bottomNavigationBar: _bottomBar(),
      ),
    );
  }
}

/// Fixed-height header that stays pinned under the app bar while scrolling.
class _PinnedBox extends SliverPersistentHeaderDelegate {
  final double height;
  final Widget child;
  _PinnedBox({required this.height, required this.child});

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => SizedBox.expand(child: child);

  // the child depends on the screen state, so always rebuild
  @override
  bool shouldRebuild(covariant _PinnedBox oldDelegate) => true;
}
