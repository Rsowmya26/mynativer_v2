// lib/screens/shops/shop_management_screen.dart
//
// Shop Management Screen
// ─────────────────────────────────────────────────────────────────────────────
// API: get_shops_list
//   - Search + filters (Type, Active, Onboarding, Payment, State, City,
//     Category, Super Admin status)
//   - Pagination (20 per page) — in the AppBar
//   - Card tap → ShopInfoScreen
//   - Tap a phone number → copy
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import 'shop_info_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// THEME (same as Package Listing)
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
  static const success = Color(0xFF10B981);
  static const danger = Color(0xFFEF4444);
  static const warning = Color(0xFFF59E0B);
}

// Filter options: value → label. '' means "no filter".
const Map<String, String> _kTypes = {
  '': 'All Types',
  'Velon Shops': 'Velon Shops',
  'Velon Supplier': 'Velon Supplier',
  'Hyviun Supplier': 'Hyviun Supplier',
};
const Map<String, String> _kActive = {
  '': 'All Status',
  '1': 'Active',
  '0': 'Inactive',
};
const Map<String, String> _kSuperAdmin = {
  '': 'All',
  '1': 'Active',
  '0': 'Inactive',
};
const Map<String, String> _kOnboarding = {
  '': 'All Onboarding',
  'Pending': 'Pending',
  'Submitted': 'Submitted',
  'Approved': 'Approved',
};
const Map<String, String> _kPayment = {
  '': 'All Payments',
  'Paid': 'Paid',
  'Unpaid': 'Unpaid',
};

// ─────────────────────────────────────────────────────────────────────────────
// MODEL
// ─────────────────────────────────────────────────────────────────────────────

class Shop {
  final String shopId;
  final String shopType;
  final String userId;
  final String userName;
  final String businessName;
  final String category;
  final String onboardingStatus;
  final String paymentStatus;
  final bool isActive;
  final bool isSuperAdminActive;
  final String createdAt;
  final String contactPerson;
  final String contactNumber;
  final String email;
  final String logo;

  const Shop({
    required this.shopId,
    required this.shopType,
    required this.userId,
    required this.userName,
    required this.businessName,
    required this.category,
    required this.onboardingStatus,
    required this.paymentStatus,
    required this.isActive,
    required this.isSuperAdminActive,
    required this.createdAt,
    required this.contactPerson,
    required this.contactNumber,
    required this.email,
    required this.logo,
  });

  factory Shop.fromJson(Map<String, dynamic> j) {
    String s(dynamic v) => v?.toString().trim() ?? '';
    bool b(dynamic v) => v == 1 || v == true || v == '1';
    return Shop(
      shopId: s(j['shop_id']),
      shopType: s(j['shop_type']),
      userId: s(j['user_id']),
      userName: s(j['user_name']),
      businessName: s(j['business_name']),
      category: s(j['category']),
      onboardingStatus: s(j['onboarding_status']),
      paymentStatus: s(j['payment_status']),
      isActive: b(j['is_active']),
      isSuperAdminActive: b(j['is_super_admin_active']),
      createdAt: s(j['created_at']),
      contactPerson: s(j['contact_person']),
      contactNumber: s(j['contact_number']),
      email: s(j['email']),
      logo: s(j['logo']),
    );
  }

  /// business_name is often null / "" → fall back to the user / contact name.
  String get title {
    for (final v in [businessName, userName, contactPerson]) {
      if (v.isNotEmpty) return v;
    }
    return shopId;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class ShopManagementScreen extends StatefulWidget {
  const ShopManagementScreen({super.key});

  @override
  State<ShopManagementScreen> createState() => _ShopManagementScreenState();
}

class _ShopManagementScreenState extends State<ShopManagementScreen> {
  final ApiService _api = ApiService();
  final _searchCtrl = TextEditingController();

  // Data
  List<Shop> _shops = [];
  bool _loading = true;
  String _error = '';

  // Pagination
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  static const int _limit = 20;

  // Filters
  String _search = '';
  String _type = '';
  String _active = '';
  String _superAdmin = '';
  String _onboarding = '';
  String _payment = '';
  String _state = '';
  String _city = '';
  String _category = '';

  // Ignores a slow, older response that arrives after a newer one.
  int _requestNo = 0;

  @override
  void initState() {
    super.initState();
    _loadShops();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── Load Shops ──────────────────────────────────────────────────────────
  Future<void> _loadShops({int? page}) async {
    if (!mounted) return;
    final p = page ?? _currentPage;
    final requestNo = ++_requestNo;
    setState(() {
      _loading = true;
      _error = '';
    });

    try {
      // Unset filters are left out of the request.
      final vcon = <String, dynamic>{
        'page': p,
        'limit': _limit,
        if (_search.isNotEmpty) 'search': _search,
        if (_type.isNotEmpty) 'type': _type,
        if (_state.isNotEmpty) 'state': _state,
        if (_city.isNotEmpty) 'city': _city,
        if (_category.isNotEmpty) 'category': _category,
        if (_active.isNotEmpty) 'is_active': int.parse(_active),
        if (_superAdmin.isNotEmpty)
          'is_super_admin_active': int.parse(_superAdmin),
        if (_onboarding.isNotEmpty) 'onboarding_status': _onboarding,
        if (_payment.isNotEmpty) 'payment_status': _payment,
      };

      final resp = await _api.callApi(
        requestTag: 'get_shops_list',
        vcon: vcon,
        requireAuth: true, // ApiService attaches acon
      );
      if (!mounted || requestNo != _requestNo) return;

      final content = (resp['content'] as Map?)?.cast<String, dynamic>() ?? {};

      if (content['error'] == false) {
        final raw = (content['data'] as List?) ?? const [];
        final list =
        raw
            .whereType<Map>()
            .map((e) => Shop.fromJson(e.cast<String, dynamic>()))
            .toList();
        setState(() {
          _shops = list;
          _currentPage = int.tryParse('${content['page']}') ?? p;
          _totalPages = int.tryParse('${content['total_pages']}') ?? 1;
          _totalRecords = int.tryParse('${content['total']}') ?? list.length;
          _loading = false;
        });
      } else {
        _fail(content['message']?.toString() ?? 'Failed to load');
      }
    } catch (e) {
      if (!mounted || requestNo != _requestNo) return;
      _fail(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  void _fail(String message) {
    setState(() {
      _error = message;
      _shops = [];
      _totalPages = 1;
      _totalRecords = 0;
      _loading = false;
    });
  }

  // ── Filters ─────────────────────────────────────────────────────────────
  void _applyFilters() {
    _currentPage = 1;
    _loadShops(page: 1);
  }

  void _clearFilters() {
    _searchCtrl.clear();
    setState(() {
      _search = '';
      _type = '';
      _active = '';
      _superAdmin = '';
      _onboarding = '';
      _payment = '';
      _state = '';
      _city = '';
      _category = '';
    });
    _applyFilters();
  }

  bool get _hasFilters => [
    _search,
    _type,
    _active,
    _superAdmin,
    _onboarding,
    _payment,
    _state,
    _city,
    _category,
  ].any((v) => v.isNotEmpty);

  Future<void> _openMoreFilters() async {
    final result = await showModalBottomSheet<_MoreFilters>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _MoreFiltersSheet(
        initial: _MoreFilters(_state, _city, _category, _superAdmin),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _state = result.state;
      _city = result.city;
      _category = result.category;
      _superAdmin = result.superAdmin;
    });
    _applyFilters();
  }

  void _showDetails(Shop shop) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ShopInfoScreen(shopId: shop.shopId, title: shop.title),
      ),
    );
  }

  Future<void> _copyNumber(String number) async {
    await Clipboard.setData(ClipboardData(text: number));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Copied $number'),
          backgroundColor: _C.success,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  // ── Build ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _C.surface,
      appBar: _buildAppBar(),
      body: Column(
        children: [_buildFilterBar(), Expanded(child: _buildBody())],
      ),
    );
  }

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
          child: const Icon(
            Icons.storefront_rounded,
            size: 17,
            color: _C.white,
          ),
        ),
        const SizedBox(width: 10),
        const Flexible(
          child: Text(
            'Shop Management',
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
      if (_totalPages > 1) ...[
        _pageButton(
          Icons.chevron_left_rounded,
          _currentPage > 1,
          _currentPage - 1,
        ),
        Center(
          child: Text(
            '$_currentPage/$_totalPages',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _C.ink,
            ),
          ),
        ),
        _pageButton(
          Icons.chevron_right_rounded,
          _currentPage < _totalPages,
          _currentPage + 1,
        ),
        const SizedBox(width: 4),
      ],
    ],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _C.border),
    ),
  );

  Widget _pageButton(IconData icon, bool enabled, int target) => IconButton(
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints(minWidth: 32),
    icon: Icon(icon, size: 30, color: enabled ? _C.primary : _C.inkLighter),
    onPressed: enabled && !_loading ? () => _loadShops(page: target) : null,
  );

  // ── Filter bar ──────────────────────────────────────────────────────────
  Widget _buildFilterBar() {
    final moreCount =
        [_state, _city, _category, _superAdmin].where((v) => v.isNotEmpty).length;

    return Container(
      color: _C.white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: _C.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _C.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.search_rounded, size: 19, color: _C.inkLight),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      hintText: 'Search shops...',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    style: const TextStyle(fontSize: 13, color: _C.ink),
                    onChanged: (v) => _search = v.trim(),
                    onSubmitted: (_) => _applyFilters(),
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    FocusScope.of(context).unfocus();
                    _applyFilters();
                  },
                  child: const Icon(
                    Icons.arrow_forward_rounded,
                    size: 18,
                    color: _C.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _dropdown(_type, _kTypes, (v) => _type = v),
                _dropdown(_active, _kActive, (v) => _active = v),
                _dropdown(_onboarding, _kOnboarding, (v) => _onboarding = v),
                _dropdown(_payment, _kPayment, (v) => _payment = v),
                GestureDetector(
                  onTap: _openMoreFilters,
                  child: _chip(
                    moreCount == 0 ? 'More' : 'More ($moreCount)',
                    Icons.tune_rounded,
                    moreCount > 0,
                  ),
                ),
                if (_hasFilters)
                  GestureDetector(
                    onTap: _clearFilters,
                    child: _chip('Clear', Icons.close_rounded, false),
                  ),
              ],
            ),
          ),
          if (!_loading && _error.isEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '$_totalRecords ${_totalRecords == 1 ? 'shop' : 'shops'}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: _C.inkLight,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _dropdown(
      String value,
      Map<String, String> options,
      void Function(String) assign,
      ) {
    return PopupMenuButton<String>(
      onSelected: (v) {
        setState(() => assign(v));
        _applyFilters();
      },
      color: _C.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: _C.border),
      ),
      itemBuilder:
          (_) => [
        for (final e in options.entries)
          PopupMenuItem(
            value: e.key,
            child: Text(
              e.value,
              style: const TextStyle(fontSize: 13, color: _C.ink),
            ),
          ),
      ],
      child: _chip(
        options[value] ?? value,
        Icons.expand_more_rounded,
        value.isNotEmpty,
      ),
    );
  }

  Widget _chip(String label, IconData icon, bool selected) {
    final color = selected ? _C.primary : _C.inkLight;
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: selected ? _C.primary : _C.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(width: 4),
          Icon(icon, size: 15, color: color),
        ],
      ),
    );
  }

  // ── Body ────────────────────────────────────────────────────────────────
  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 44,
                color: _C.danger,
              ),
              const SizedBox(height: 12),
              Text(
                _error,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _C.inkLight),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _C.primary,
                  foregroundColor: _C.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => _loadShops(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: _C.primary,
      onRefresh: () => _loadShops(),
      child:
      _shops.isEmpty
          ? ListView(
        children: const [
          SizedBox(height: 120),
          Icon(Icons.inbox_rounded, size: 44, color: _C.inkLight),
          SizedBox(height: 12),
          Text(
            'No shops found',
            textAlign: TextAlign.center,
            style: TextStyle(color: _C.inkLight),
          ),
        ],
      )
          : ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
        itemCount: _shops.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder:
            (_, i) => _ShopCard(
          shop: _shops[i],
          onTap: () => _showDetails(_shops[i]),
          onCopy: () => _copyNumber(_shops[i].contactNumber),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHOP CARD
// ─────────────────────────────────────────────────────────────────────────────

class _ShopCard extends StatelessWidget {
  final Shop shop;
  final VoidCallback onTap;
  final VoidCallback onCopy;

  const _ShopCard({
    required this.shop,
    required this.onTap,
    required this.onCopy,
  });

  static const _label = Color(0xFF6B7280);
  static const _value = Color(0xFF171A2B);
  static const _link = Color(0xFF2B3A8F);
  static const _line = Color(0xFFEDEFF4);

  // background, text
  static const _green = [Color(0xFFDCFCE7), Color(0xFF166534)];
  static const _amber = [Color(0xFFFEF3D0), Color(0xFF854D0E)];
  static const _red = [Color(0xFFFEE7E7), Color(0xFF9F1D1D)];
  static const _blue = [Color(0xFFE6ECFF), Color(0xFF2B3A8F)];
  static const _grey = [Color(0xFFF1F3F7), Color(0xFF4B5563)];

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        decoration: BoxDecoration(
          color: _C.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _C.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(),
            const SizedBox(height: 8),
            const Divider(height: 1, color: _line),
            const SizedBox(height: 8),
            _pair(
              _field('Category', shop.category),
              _field('Shop', shop.shopType),
            ),
            const SizedBox(height: 6),
            _pair(_field('Owner', shop.contactPerson), _phone()),
            if (shop.email.isNotEmpty) ...[
              const SizedBox(height: 6),
              _field('Email', shop.email),
            ],
            const SizedBox(height: 8),
            _pair(
              _statusBox('Onboarding', shop.onboardingStatus),
              _statusBox('Payment', shop.paymentStatus),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final colors = shop.isActive ? _green : _red;
    return Row(
      children: [
        _ShopAvatar(logo: shop.logo),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                shop.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  color: _value,
                ),
              ),
              // skipped when the title is already the user name
              if (shop.userName.isNotEmpty && shop.userName != shop.title)
                Text(
                  shop.userName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: _label),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3),
              decoration: BoxDecoration(
                color: colors[0],
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                shop.isActive ? 'Active' : 'Inactive',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: colors[1],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _fmtDateTime(shop.createdAt),
              style: const TextStyle(fontSize: 10, color: _label),
            ),
          ],
        ),
      ],
    );
  }

  /// Two equal columns.
  Widget _pair(Widget left, Widget right) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: left),
      const SizedBox(width: 12),
      Expanded(child: right),
    ],
  );

  Widget _field(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 10.5, color: _label)),
      Text(
        value.isEmpty ? '-' : value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: _value,
        ),
      ),
    ],
  );

  /// "9985900002" → "99859 00002", underlined; tap to copy.
  Widget _phone() {
    final n = shop.contactNumber;
    if (n.isEmpty) return _field('Phone', n);
    final shown = n.length == 10 ? '${n.substring(0, 5)} ${n.substring(5)}' : n;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onCopy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Phone', style: TextStyle(fontSize: 10.5, color: _label)),
          Text(
            shown,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _link,
              decoration: TextDecoration.underline,
              decorationColor: _link,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusBox(String label, String value) {
    final colors = switch (value) {
      'Approved' || 'Paid' => _green,
      'Pending' => _amber,
      'Unpaid' => _red,
      'Submitted' => _blue,
      _ => _grey,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors[0],
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Text('$label ', style: const TextStyle(fontSize: 10.5, color: _label)),
          Expanded(
            child: Text(
              value.isEmpty ? '-' : value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: colors[1],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShopAvatar extends StatelessWidget {
  final String logo;
  const _ShopAvatar({required this.logo});

  @override
  Widget build(BuildContext context) {
    const fallback = Center(
      child: Icon(
        Icons.storefront_outlined,
        size: 21,
        color: Color(0xFF2B3A8F),
      ),
    );
    // Loaded through the PHP proxy to avoid CORS.
    final url = logo.isEmpty ? '' : ApiService.shopLogoProxyUrl(logo);

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 38,
        height: 38,
        color: const Color(0xFFEEF0FC),
        child:
        url.isEmpty
            ? fallback
            : Image.network(
          url,
          fit: BoxFit.cover,
          cacheWidth:
          (38 * MediaQuery.of(context).devicePixelRatio).round(),
          errorBuilder: (_, __, ___) => fallback,
          loadingBuilder:
              (_, child, progress) =>
          progress == null ? child : fallback,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MORE FILTERS SHEET
// ─────────────────────────────────────────────────────────────────────────────

class _MoreFilters {
  final String state;
  final String city;
  final String category;
  final String superAdmin;
  const _MoreFilters(this.state, this.city, this.category, this.superAdmin);
}

class _MoreFiltersSheet extends StatefulWidget {
  final _MoreFilters initial;
  const _MoreFiltersSheet({required this.initial});

  @override
  State<_MoreFiltersSheet> createState() => _MoreFiltersSheetState();
}

class _MoreFiltersSheetState extends State<_MoreFiltersSheet> {
  late final _stateCtrl = TextEditingController(text: widget.initial.state);
  late final _cityCtrl = TextEditingController(text: widget.initial.city);
  late final _categoryCtrl = TextEditingController(
    text: widget.initial.category,
  );
  late String _superAdmin = widget.initial.superAdmin;

  @override
  void dispose() {
    _stateCtrl.dispose();
    _cityCtrl.dispose();
    _categoryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      decoration: const BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'More Filters',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: _C.ink,
              ),
            ),
            const SizedBox(height: 14),
            _field('State', _stateCtrl),
            _field('City', _cityCtrl),
            _field('Category', _categoryCtrl),
            const Text(
              'Super Admin Status',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _C.inkLight,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final e in _kSuperAdmin.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: _superAdmin == e.key,
                    onSelected: (_) => setState(() => _superAdmin = e.key),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _C.primary,
                  foregroundColor: _C.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed:
                    () => Navigator.pop(
                  context,
                  _MoreFilters(
                    _stateCtrl.text.trim(),
                    _cityCtrl.text.trim(),
                    _categoryCtrl.text.trim(),
                    _superAdmin,
                  ),
                ),
                child: const Text('Apply'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(String label, TextEditingController ctrl) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: ctrl,
      textCapitalization: TextCapitalization.words,
      style: const TextStyle(fontSize: 13, color: _C.ink),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        filled: true,
        fillColor: _C.surface,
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
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// HELPERS
// ─────────────────────────────────────────────────────────────────────────────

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

/// "2026-12-30 21:32:14" → "30 Dec 2026, 09:32 PM"
String _fmtDateTime(String value) {
  final d = DateTime.tryParse(value);
  if (d == null) return value.isEmpty ? '-' : value;
  String two(int n) => n.toString().padLeft(2, '0');
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final period = d.hour < 12 ? 'AM' : 'PM';
  return '${two(d.day)} ${_kMonths[d.month - 1]} ${d.year}, '
      '${two(hour)}:${two(d.minute)} $period';
}