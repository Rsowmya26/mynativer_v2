// lib/screens/notification_detail_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../mixins/page_analytics_mixin.dart';
import '../services/api_service.dart';
import '../widgets/app_logo_avatar.dart';

class NotificationDetailScreen extends StatefulWidget {
  final String notificationId;
  final String? titleHint;

  const NotificationDetailScreen({
    super.key,
    required this.notificationId,
    this.titleHint,
  });

  @override
  State<NotificationDetailScreen> createState() =>
      _NotificationDetailScreenState();
}

class _NotificationDetailScreenState extends State<NotificationDetailScreen>
    with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'CRM';

  @override
  String getAnalyticsPageName() => 'Notification Detail';

  final ApiService _apiService = ApiService();

  // ── Design tokens ─────────────────────────────────────────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _successSoft = Color(0xFFECFDF5);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _warningSoft = Color(0xFFFFFBEB);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _dangerSoft = Color(0xFFFFF1F1);
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _purpleSoft = Color(0xFFF5F3FF);

  // ── State ─────────────────────────────────────────────────────────────────
  bool _isLoading = true;
  bool _deliveriesLoading = false; // when status chip changes
  bool _loadingMore = false;
  String? _error;

  Map<String, dynamic> _notification = {};
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _deliveries = [];

  String? _status; // null = all, else success / failed / skipped
  int _page = 1;
  int _total = 0;
  bool _hasNext = false;
  static const int _perPage = 20;

  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  // ── Data ──────────────────────────────────────────────────────────────────
  Future<Map<String, dynamic>> _fetch(int page) async {
    final vcon = <String, dynamic>{
      'view': 'notification_detail',
      'notification_id': widget.notificationId,
      'page': page,
      'per_page': _perPage,
    };
    if (_status != null) vcon['status'] = _status;

    final response = await _apiService.callApi(
      requestTag: 'notification_dashboard',
      vcon: vcon,
      requireAuth: true,
    );
    if (response is Map && response['error'] == true) {
      throw Exception(response['message']?.toString() ?? 'Request failed');
    }
    final data = response['data'] ?? response['content']?['data'] ?? {};
    return Map<String, dynamic>.from(data);
  }

  void _apply(Map<String, dynamic> data, {bool append = false, int page = 1}) {
    final list = List<Map<String, dynamic>>.from(
      (data['deliveries'] as List? ?? []).map(
        (e) => Map<String, dynamic>.from(e as Map),
      ),
    );
    final pg = Map<String, dynamic>.from(data['pagination'] ?? {});
    _notification = Map<String, dynamic>.from(data['notification'] ?? {});
    _summary = Map<String, dynamic>.from(data['summary'] ?? {});
    _deliveries = append ? [..._deliveries, ...list] : list;
    _page = page;
    _total = _toInt(pg['total']);
    _hasNext = pg['has_next'] == true;
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await _fetch(1);
      if (!mounted) return;
      setState(() => _apply(data));
    } catch (e) {
      if (!mounted) return;
      _error = e.toString().replaceFirst('Exception: ', '');
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _changeStatus(String? status) async {
    if (_status == status || _deliveriesLoading) return;
    setState(() {
      _status = status;
      _deliveriesLoading = true;
    });
    try {
      final data = await _fetch(1);
      if (!mounted) return;
      setState(() => _apply(data));
    } catch (e) {
      debugPrint('Delivery filter error: $e');
    }
    if (mounted) setState(() => _deliveriesLoading = false);
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasNext || _deliveriesLoading) return;
    setState(() => _loadingMore = true);
    try {
      final next = _page + 1;
      final data = await _fetch(next);
      if (!mounted) return;
      setState(() => _apply(data, append: true, page: next));
    } catch (e) {
      debugPrint('Load more error: $e');
    }
    if (mounted) setState(() => _loadingMore = false);
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
      _loadMore();
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: DefaultTabController(
        length: 2,
        child: Scaffold(
          backgroundColor: _white,
          appBar: AppBar(
            backgroundColor: _white,
            elevation: 0,
            scrolledUnderElevation: 1,
            shadowColor: _border,
            surfaceTintColor: Colors.transparent,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded, color: _ink),
              onPressed: () => Navigator.pop(context),
            ),
            title: const Text(
              'Notification Details',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
            ),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(50),
              child: Column(
                children: [
                  Container(height: 1, color: _border),
                  ColoredBox(
                    color: _white,
                    child: TabBar(
                      labelColor: _accent,
                      unselectedLabelColor: _inkLight,
                      indicatorColor: _accent,
                      indicatorWeight: 3,
                      indicatorSize: TabBarIndicatorSize.label,
                      dividerColor: Colors.transparent,
                      labelStyle: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                      unselectedLabelStyle: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                      tabs: [
                        const Tab(text: 'Details'),
                        Tab(
                          text:
                              _isLoading || _error != null
                                  ? 'Audience'
                                  : 'Audience ($_total)',
                        ),
                      ],
                    ),
                  ),
                  Container(height: 1, color: _border),
                ],
              ),
            ),
          ),
          body:
              _isLoading
                  ? const Center(
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation<Color>(_accent),
                      ),
                    ),
                  )
                  : _error != null
                  ? _buildError()
                  : TabBarView(
                    children: [_buildDetailsTab(), _buildAudienceTab()],
                  ),
        ),
      ),
    );
  }

  // ── Tab 1: notification details ───────────────────────────────────────────
  Widget _buildDetailsTab() {
    return RefreshIndicator(
      color: _accent,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          _buildNotificationPreview(),
          const SizedBox(height: 10),
          _buildSummaryCard(),
          const SizedBox(height: 10),
          _buildInfoCard(),
        ],
      ),
    );
  }

  // ── Tab 2: audience list ──────────────────────────────────────────────────
  Widget _buildAudienceTab() {
    return RefreshIndicator(
      color: _accent,
      onRefresh: _load,
      child: ListView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
        children: [
          _buildStatusChips(),
          const SizedBox(height: 8),
          if (_deliveriesLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    valueColor: AlwaysStoppedAnimation<Color>(_accent),
                  ),
                ),
              ),
            )
          else if (_deliveries.isEmpty)
            _buildNoDeliveries()
          else
            ..._deliveries.asMap().entries.map(
              (e) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _buildDeliveryCard(e.value, e.key),
              ),
            ),
          if (_loadingMore)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(_accent),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Header: what was sent ─────────────────────────────────────────────────
  // ── Phone-style notification preview ──────────────────────────────────────
  Widget _buildNotificationPreview() {
    final n = _notification;
    final title = n['title']?.toString() ?? widget.titleHint ?? 'Notification';
    final content = n['content']?.toString() ?? '';
    final app = n['target_app']?.toString() ?? '';
    final image = n['image']?.toString() ?? '';
    final ago = _timeAgo(n['sent_at']?.toString() ?? '');

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      decoration: _cardDecoration(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          app.isNotEmpty
              ? AppLogoAvatar(app: app, size: 40)
              : Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _accentSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.notifications_rounded,
                  size: 20,
                  color: _accent,
                ),
              ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                          height: 1.25,
                        ),
                      ),
                    ),
                    if (ago.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          ago,
                          style: const TextStyle(
                            fontSize: 11,
                            color: _inkLight,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (content.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    content,
                    style: const TextStyle(
                      fontSize: 13,
                      color: _inkLight,
                      height: 1.4,
                    ),
                  ),
                ],
                if (image.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      image,
                      width: double.infinity,
                      height: 150,
                      fit: BoxFit.cover,
                      errorBuilder:
                          (_, __, ___) => Container(
                            height: 70,
                            color: _surface,
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.broken_image_rounded,
                              color: _inkLighter,
                            ),
                          ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Remaining notification info ───────────────────────────────────────────
  Widget _buildInfoCard() {
    final n = _notification;

    return _sectionCard('Notification info', Icons.info_outline_rounded, [
      _infoRow(
        Icons.access_time_rounded,
        'Sent at',
        _formatDateTime(n['sent_at']?.toString() ?? ''),
      ),
      _infoRow(
        Icons.person_rounded,
        'Sent by',
        n['sent_by_name']?.toString() ?? '',
      ),
      _infoRow(
        Icons.filter_alt_rounded,
        'Audience filter',
        n['filter_statement']?.toString() ?? '',
      ),
    ]);
  }

  Widget _infoRow(
    IconData icon,
    String label,
    String value, {
    bool copyable = false,
  }) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: _inkLighter),
          const SizedBox(width: 8),
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: _inkLight),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onLongPress:
                  copyable
                      ? () {
                        Clipboard.setData(ClipboardData(text: value));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('$label copied'),
                            duration: const Duration(seconds: 1),
                          ),
                        );
                      }
                      : null,
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _ink,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Summary ───────────────────────────────────────────────────────────────
  Widget _buildSummaryCard() {
    final s = _summary;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: _accent.withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              _heroStat(
                'Target Users',
                _toInt(s['target_users']).toString(),
                Icons.groups_rounded,
              ),
              _vDivider(),
              _heroStat(
                'Delivered',
                _toInt(s['success_count']).toString(),
                Icons.check_circle_outline_rounded,
              ),
              _vDivider(),
              _heroStat(
                'Failed',
                _toInt(s['failure_count']).toString(),
                Icons.error_outline_rounded,
              ),
              _vDivider(),
              _heroStat(
                'Skipped',
                _toInt(s['skipped_count']).toString(),
                Icons.skip_next_rounded,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(height: 1, color: Colors.white24),
          const SizedBox(height: 14),
          Row(
            children: [
              _heroStat(
                'Opened',
                _toInt(s['opened_count']).toString(),
                Icons.mark_email_read_rounded,
              ),
              _vDivider(),
              _heroStat(
                'Unopened',
                _toInt(s['unopened_count']).toString(),
                Icons.mark_email_unread_rounded,
              ),
              _vDivider(),
              _heroStat(
                'Read',
                _toInt(s['read_count']).toString(),
                Icons.done_all_rounded,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _vDivider() => Container(width: 1, height: 52, color: Colors.white24);

  Widget _heroStat(String label, String value, IconData icon) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 18, color: Colors.white70),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: _white,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              color: Colors.white.withOpacity(0.75),
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _sectionCard(String title, IconData icon, List<Widget> rows) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: _accentSoft,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 14, color: _accent),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...rows,
        ],
      ),
    );
  }

  // ── Deliveries ────────────────────────────────────────────────────────────
  Widget _buildDeliveriesHeader() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _accentSoft,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.people_alt_rounded, size: 16, color: _accent),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Audience',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _ink,
                letterSpacing: -0.2,
              ),
            ),
            Text(
              '$_total users',
              style: const TextStyle(fontSize: 11.5, color: _inkLight),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStatusChips() {
    final items = <MapEntry<String?, String>>[
      const MapEntry(null, 'All'),
      const MapEntry('success', 'Success'),
      const MapEntry('failed', 'Failed'),
      const MapEntry('skipped', 'Skipped'),
    ];
    return Row(
      children: [
        for (int i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: () => _changeStatus(items[i].key),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 9),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _status == items[i].key ? _accent : _white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _status == items[i].key ? _accent : _border,
                  ),
                ),
                child: Text(
                  items[i].value,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _status == items[i].key ? _white : _inkLight,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildNoDeliveries() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _accentSoft,
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.person_off_rounded,
              size: 32,
              color: _accent,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'No users found',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeliveryCard(Map<String, dynamic> d, int index) {
    final name = d['user_name']?.toString() ?? 'Unknown';
    final mobile = d['mobile_number']?.toString() ?? '';
    final rawUserId = d['user_id']?.toString() ?? '';
    // Hide the first 5 characters (e.g. TFMU_00002729 -> 00002729)
    final userId = rawUserId.length > 5 ? rawUserId.substring(5) : rawUserId;
    final status = d['user_status']?.toString() ?? '';
    final emailStatus = d['email_status']?.toString() ?? '';
    final sentAt = (d['fcm_sent_at'] ?? d['email_sent_at'])?.toString() ?? '';
    final emailError = d['email_error']?.toString() ?? '';
    final openedPage = d['opened_page']?.toString() ?? '';
    final isOpened = _toInt(d['is_opened']) == 1;
    final isRead = _toInt(d['is_read']) == 1;
    final serial = '${index + 1}';
    final sc = _statusColor(status);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_accent, Color(0xFF6C4EFF)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  serial,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    GestureDetector(
                      onLongPress: () {
                        if (mobile.isEmpty) return;
                        Clipboard.setData(ClipboardData(text: mobile));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Mobile number copied'),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      },
                      child: Text(
                        _joinNonEmpty([mobile, userId], '  •  '),
                        style: const TextStyle(fontSize: 11, color: _inkLight),
                      ),
                    ),
                  ],
                ),
              ),
              _statusPill(status, sc),
            ],
          ),
          const SizedBox(height: 8),
          Container(height: 1, color: _border),
          const SizedBox(height: 8),
          if (emailStatus.isNotEmpty) ...[
            _channelLine(
              Icons.email_rounded,
              'Email',
              emailStatus,
              d['email_sent_at']?.toString() ?? '',
            ),
            const SizedBox(height: 10),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _flag(
                      isOpened
                          ? Icons.drafts_rounded
                          : Icons.mail_outline_rounded,
                      isOpened ? 'Opened' : 'Not opened',
                      isOpened ? _success : _inkLight,
                    ),
                    _flag(
                      Icons.done_all_rounded,
                      isRead ? 'Read' : 'Unread',
                      isRead ? _accent : _inkLight,
                    ),
                    if (openedPage.isNotEmpty)
                      _flag(Icons.open_in_new_rounded, openedPage, _purple),
                  ],
                ),
              ),
              if (sentAt.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  _formatShort(sentAt),
                  style: const TextStyle(fontSize: 10.5, color: _inkLighter),
                ),
              ],
            ],
          ),
          if (emailError.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _dangerSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Email: $emailError',
                style: const TextStyle(fontSize: 11, color: _danger),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _channelLine(IconData icon, String label, String status, String at) {
    final c = _statusColor(status);
    return Row(
      children: [
        Icon(icon, size: 13, color: _inkLight),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 11.5, color: _inkLight)),
        const SizedBox(width: 8),
        Text(
          status.isEmpty ? '—' : _capitalize(status),
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: c,
          ),
        ),
        const Spacer(),
        if (at.isNotEmpty)
          Text(
            _formatDateTime(at),
            style: const TextStyle(fontSize: 10.5, color: _inkLighter),
          ),
      ],
    );
  }

  Widget _statusPill(String status, Color c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _statusSoft(status),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        status.isEmpty ? 'Unknown' : _capitalize(status),
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c),
      ),
    );
  }

  Widget _flag(IconData icon, String text, Color c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: c.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: c),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: c,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: _dangerSoft,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 36,
                color: _danger,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Failed to load details',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _error ?? '',
              style: const TextStyle(fontSize: 12, color: _inkLight),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: _load,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: _accent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  'Retry',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  BoxDecoration _cardDecoration() => BoxDecoration(
    color: _white,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: _border),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withOpacity(0.03),
        blurRadius: 10,
        offset: const Offset(0, 4),
      ),
    ],
  );

  Color _statusColor(String s) {
    switch (s.toLowerCase()) {
      case 'success':
        return _success;
      case 'failed':
        return _danger;
      case 'skipped':
        return _warning;
      default:
        return _inkLight;
    }
  }

  Color _statusSoft(String s) {
    switch (s.toLowerCase()) {
      case 'success':
        return _successSoft;
      case 'failed':
        return _dangerSoft;
      case 'skipped':
        return _warningSoft;
      default:
        return _surface;
    }
  }

  static const List<String> _months = [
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

  String _formatDateTime(String dt) {
    if (dt.isEmpty) return '';
    try {
      final p = DateTime.parse(dt.replaceFirst(' ', 'T'));
      final hour = p.hour % 12 == 0 ? 12 : p.hour % 12;
      final ampm = p.hour < 12 ? 'AM' : 'PM';
      final min = p.minute.toString().padLeft(2, '0');
      return '${p.day} ${_months[p.month - 1]} ${p.year}, $hour:$min $ampm';
    } catch (_) {
      return dt;
    }
  }

  // "just now", "30 min ago", "2 hr ago", "3 days ago"
  String _timeAgo(String dt) {
    if (dt.isEmpty) return '';
    try {
      final p = DateTime.parse(dt.replaceFirst(' ', 'T'));
      final diff = DateTime.now().difference(p);
      if (diff.isNegative || diff.inSeconds < 60) return 'just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
      if (diff.inHours < 24) return '${diff.inHours} hr ago';
      if (diff.inDays < 7) {
        return '${diff.inDays} ${diff.inDays == 1 ? 'day' : 'days'} ago';
      }
      return _formatShort(dt);
    } catch (_) {
      return dt;
    }
  }

  // e.g. 2026-12-02 10:41:22 -> "2 Dec 26  10:41 AM"

  String _formatShort(String dt) {
    if (dt.isEmpty) return '';
    try {
      final p = DateTime.parse(dt.replaceFirst(' ', 'T'));
      final hour = p.hour % 12 == 0 ? 12 : p.hour % 12;
      final ampm = p.hour < 12 ? 'AM' : 'PM';
      final min = p.minute.toString().padLeft(2, '0');
      final yy = (p.year % 100).toString().padLeft(2, '0');
      return '${p.day} ${_months[p.month - 1]} $yy  $hour:$min $ampm';
    } catch (_) {
      return dt;
    }
  }

  String _joinNonEmpty(List<dynamic> parts, String sep) => parts
      .map((e) => e?.toString() ?? '')
      .where((e) => e.isNotEmpty && e != 'null')
      .join(sep);

  String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  int _toInt(dynamic v) =>
      v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0;

  double _toDouble(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '') ?? 0;

  String _pctStr(dynamic v) {
    final d = _toDouble(v);
    return d == d.roundToDouble()
        ? '${d.toInt()}%'
        : '${d.toStringAsFixed(1)}%';
  }
}
