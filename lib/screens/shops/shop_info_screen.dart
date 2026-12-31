// lib/screens/shops/shop_info_screen.dart
//
// Shop Info Screen
// ─────────────────────────────────────────────────────────────────────────────
// API: get_shops_info   vcon: { shop_id }
//   - Banner photo on top, logo + name below it
//   - Tabs: Products | About | Documents
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

class _C {
  static const white = Color(0xFFFFFFFF);
  static const surface = Color(0xFFF2F4FA);
  static const ink = Color(0xFF111318);
  static const inkLight = Color(0xFF6B7280);
  static const border = Color(0xFFE4E8F0);
  static const primary = Color(0xFF3B6FFF);
  static const primaryDeep = Color(0xFF6C4EFF);
  static const success = Color(0xFF10B981);
  static const danger = Color(0xFFEF4444);
  static const warning = Color(0xFFF59E0B);
}

/// A file shown in the Documents tab.
class _Doc {
  final String type;
  final String path;
  final String uploaded;
  const _Doc(this.type, this.path, [this.uploaded = '']);

  bool get isImage =>
      RegExp(r'\.(jpe?g|png|gif|webp)$', caseSensitive: false).hasMatch(path);
}

String _text(dynamic v) => v?.toString().trim() ?? '';

class ShopInfoScreen extends StatefulWidget {
  final String shopId;

  /// Shown in the AppBar while the details load.
  final String title;

  const ShopInfoScreen({super.key, required this.shopId, this.title = ''});

  @override
  State<ShopInfoScreen> createState() => _ShopInfoScreenState();
}

class _ShopInfoScreenState extends State<ShopInfoScreen> {
  final ApiService _api = ApiService();

  Map<String, dynamic> _shop = {};
  bool _loading = true;
  String _error = '';
  int _banner = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final resp = await _api.callApi(
        requestTag: 'get_shops_info',
        vcon: {'shop_id': widget.shopId},
        requireAuth: true,
      );
      if (!mounted) return;
      final content = (resp['content'] as Map?)?.cast<String, dynamic>() ?? {};
      if (content['error'] == false && content['data'] is Map) {
        setState(() {
          _shop = (content['data'] as Map).cast<String, dynamic>();
          _loading = false;
        });
      } else {
        setState(() {
          _error = content['message']?.toString() ?? 'Failed to load';
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  // ── Helpers ─────────────────────────────────────────────────────────────
  String _s(String key) => _text(_shop[key]);

  String get _name {
    for (final k in ['business_name', 'company_name', 'user_name']) {
      if (_s(k).isNotEmpty) return _s(k);
    }
    return widget.title.isNotEmpty ? widget.title : widget.shopId;
  }

  /// `banner_images` (list) plus `banner_image_one` … `five`.
  List<String> get _banners {
    final out = <String>{};
    final list = _shop['banner_images'];
    if (list is List) {
      for (final b in list) {
        out.add(_text(b is Map ? b['path'] : b));
      }
    }
    for (final n in ['one', 'two', 'three', 'four', 'five']) {
      out.add(_s('banner_image_$n'));
    }
    out.remove('');
    return out.toList();
  }

  List<_Doc> get _documents {
    final docs = <_Doc>[];
    final list = _shop['document_paths'];
    if (list is List) {
      for (final d in list.whereType<Map>()) {
        final path = _text(d['path']);
        if (path.isNotEmpty) {
          docs.add(_Doc(_text(d['type']), path, _text(d['uploaded'])));
        }
      }
    }
    // Other file fields, shown only when the API has a value.
    const extra = {
      'visiting_card_front': 'Visiting Card (Front)',
      'visting_card_back': 'Visiting Card (Back)',
      'brouchure_one': 'Brochure 1',
      'brouchure_two': 'Brochure 2',
      'brouchure_three': 'Brochure 3',
      'brouchure_four': 'Brochure 4',
      'brouchure_five': 'Brochure 5',
      'catalogue_one': 'Catalogue 1',
      'catalogue_two': 'Catalogue 2',
      'catalogue_three': 'Catalogue 3',
      'catalogue_four': 'Catalogue 4',
      'catalogue_five': 'Catalogue 5',
    };
    extra.forEach((key, label) {
      if (_s(key).isNotEmpty) docs.add(_Doc(label, _s(key)));
    });
    return docs;
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Copied'),
          backgroundColor: _C.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _viewImage(_Doc doc) {
    showDialog(
      context: context,
      builder:
          (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: _netImage(
                    ApiService.shopDocumentProxyUrl(doc.path),
                    BoxFit.contain,
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  icon: const Icon(Icons.close_rounded, color: _C.white),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// All shop images are loaded through the PHP proxy (CORS).
  Widget _netImage(String url, BoxFit fit) => Image.network(
    url,
    fit: fit,
    errorBuilder:
        (_, __, ___) => const Center(
      child: Icon(Icons.broken_image_outlined, color: _C.inkLight),
    ),
    loadingBuilder:
        (_, child, progress) =>
    progress == null
        ? child
        : const Center(
      child: CircularProgressIndicator(strokeWidth: 2),
    ),
  );

  // ── Build ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: _C.surface,
        appBar: AppBar(
          backgroundColor: _C.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _C.ink),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            _loading ? widget.title : _name,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _C.ink,
              letterSpacing: -0.3,
            ),
          ),
        ),
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error.isNotEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 44, color: _C.danger),
            const SizedBox(height: 12),
            Text(_error, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }

    return NestedScrollView(
      headerSliverBuilder:
          (_, __) => [
        SliverToBoxAdapter(child: _header()),
        const SliverPersistentHeader(
          pinned: true,
          delegate: _TabBarDelegate(
            TabBar(
              labelColor: _C.primary,
              unselectedLabelColor: _C.inkLight,
              indicatorColor: _C.primary,
              indicatorWeight: 3,
              labelStyle: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
              tabs: [
                Tab(text: 'Products'),
                Tab(text: 'About'),
                Tab(text: 'Documents'),
              ],
            ),
          ),
        ),
      ],
      body: TabBarView(
        children: [_productsTab(), _aboutTab(), _documentsTab()],
      ),
    );
  }

  // ── Banner, then logo ─────────────────────────────────────────────────────
  Widget _header() {
    final banners = _banners;
    final active = _shop['is_active'] == 1 || _shop['is_active'] == true;
    final subtitle = [
      _s('category'),
      _s('shop_type'),
      _s('city'),
    ].where((v) => v.isNotEmpty).join('  ·  ');

    return Container(
      color: _C.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              SizedBox(
                height: 160,
                width: double.infinity,
                child:
                banners.isEmpty
                    ? const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [_C.primary, _C.primaryDeep],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Icon(
                    Icons.storefront_rounded,
                    size: 48,
                    color: Colors.white54,
                  ),
                )
                    : PageView.builder(
                  itemCount: banners.length,
                  onPageChanged: (i) => setState(() => _banner = i),
                  itemBuilder:
                      (_, i) => _netImage(
                    ApiService.shopBannerProxyUrl(banners[i]),
                    BoxFit.cover,
                  ),
                ),
              ),
              if (banners.length > 1)
                Positioned(
                  right: 12,
                  bottom: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${_banner + 1}/${banners.length}',
                      style: const TextStyle(fontSize: 11, color: _C.white),
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF0FC),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child:
                      _s('logo').isEmpty
                          ? const Icon(
                        Icons.storefront_outlined,
                        size: 28,
                        color: _C.primary,
                      )
                          : _netImage(
                        ApiService.shopLogoProxyUrl(_s('logo')),
                        BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _name,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: _C.ink,
                            ),
                          ),
                          if (subtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: const TextStyle(
                                fontSize: 12,
                                color: _C.inkLight,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _chip(
                      active ? 'Active' : 'Inactive',
                      active ? _C.success : _C.danger,
                    ),
                    if (_s('onboarding_status').isNotEmpty)
                      _chip(
                        'Onboarding: ${_s('onboarding_status')}',
                        _s('onboarding_status') == 'Approved'
                            ? _C.success
                            : _C.warning,
                      ),
                    if (_s('payment_status').isNotEmpty)
                      _chip(
                        'Payment: ${_s('payment_status')}',
                        _s('payment_status') == 'Paid'
                            ? _C.success
                            : _C.danger,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    ),
  );

  // ── Tab: Products ───────────────────────────────────────────────────────
  // TODO: connect the shop products API.
  Widget _productsTab() => _empty(
    Icons.inventory_2_outlined,
    'Products are not connected yet',
  );

  Widget _empty(IconData icon, String message) => ListView(
    children: [
      const SizedBox(height: 60),
      Icon(icon, size: 44, color: _C.inkLight),
      const SizedBox(height: 12),
      Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(color: _C.inkLight),
      ),
    ],
  );

  // ── Tab: About ──────────────────────────────────────────────────────────
  Widget _aboutTab() {
    final sections = <Widget?>[
      _section('Business', {
        'Shop ID': _s('shop_id'),
        'Company Name': _s('company_name'),
        'Nature of Business': _s('nature_of_business'),
        'Category': _s('category'),
        'Shop Type': _s('shop_type'),
        'Coupon Code': _s('coupon_code'),
      }),
      _section(
        'Contact',
        {
          'Contact Person': _s('contact_person'),
          'Contact Number': _s('contact_number'),
          'Owner Name': _s('owner_name'),
          'Owner Mobile': _s('owner_mobile_number'),
          'Other Numbers': _s('more_mobile_numbers'),
          'GPay Number': _s('gpay_number'),
          'Email': _s('email'),
          'Website': _s('website'),
          'Emergency Contact': _s('emergency_contact'),
          'Best Time': _s('best_contact_time'),
        },
        copyable: const {'Contact Number', 'Owner Mobile', 'Email'},
      ),
      _section(
        'Address',
        {
          'Address': _s('legal_address'),
          'City': _s('city'),
          'State': _s('state'),
          'Zone': _s('zone'),
          'Pincode': _s('pincode'),
          'Lat, Long': _s('shop_lat_long'),
        },
        copyable: const {'Lat, Long'},
      ),
      _section('Tax & Licences', {
        'GST Number': _s('gst_number'),
        'PAN Number': _masked(_s('pan_number')),
        'Aadhaar Number': _masked(_s('aadhar_number')),
        'FSSAI Licence': _s('fssai_license'),
        'Other Licences': _s('other_licenses'),
      }),
      _section('Bank', {
        'Bank Name': _s('bank_name'),
        'Branch': _s('branch'),
        'Account No': _masked(_s('bank_account_no')),
        'IFSC': _s('ifsc_code'),
        'SWIFT': _s('swift_code'),
        'UPI ID': _s('upi_id'),
      }),
      _section('Operations', {
        'Opening Time': _s('opening_time'),
        'Closing Time': _s('closing_time'),
        'Operational Hours': _s('operational_hours'),
        'Service Radius': _s('service_radius'),
        'Delivery Locations': _s('delivery_locations'),
        'Purchase Timing': _s('preferred_purchase_timing'),
        'Lead Time': _s('lead_time'),
        'Supply Frequency': _s('supply_frequency'),
        'Minimum Order': _s('minimum_order_amount'),
      }),
      _section('Transport', {
        'Mode': _s('transport_mode'),
        'Vehicle Type': _s('vehicle_type'),
        'Vehicle Capacity': _s('vehicle_capacity'),
        'Loading By': _s('loading_responsibility'),
        'Unloading By': _s('unloading_responsibility'),
        'Charges Included': _s('transport_charges_included'),
        'Charge Amount': _s('transport_charge_amount'),
      }),
      _section('Returns', {
        'Quality Rejection': _s('quality_rejection_accepted'),
        'Damaged Goods': _s('damaged_goods_accepted'),
        'Shelf Life Issues': _s('shelf_life_issues_accepted'),
        'Return Within':
        '${_s('return_timeframe_value')} ${_s('return_timeframe_unit')}'
            .trim(),
        'Refund Mode': _s('refund_mode'),
        'Contact Name': _s('returns_contact_name'),
        'Contact Number': _s('returns_contact_number'),
      }),
      _section('Record', {
        'User': _s('user_name'),
        'Added By': _s('added_staff_name'),
        'Approved By': _s('approved_staff_name'),
        'Created': _s('created_at'),
        'Updated': _s('updated_at'),
        'Submitted': _s('submitted_at'),
        'Approved': _s('approved_at'),
        'Rejected': _s('rejected_at'),
        'Review Notes': _s('review_notes'),
      }),
    ];

    return ListView(
      padding: const EdgeInsets.all(12),
      children: sections.whereType<Widget>().toList(),
    );
  }

  /// "ABCDE1234F" → "••••••234F"
  String _masked(String v) =>
      v.length <= 4 ? v : '••••••${v.substring(v.length - 4)}';

  /// Empty rows are hidden; an empty section returns null.
  Widget? _section(
      String title,
      Map<String, String> rows, {
        Set<String> copyable = const {},
      }) {
    final filled = rows.entries.where((e) => e.value.isNotEmpty).toList();
    if (filled.isEmpty) return null;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _C.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: _C.primary,
            ),
          ),
          const SizedBox(height: 6),
          for (final e in filled)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 125,
                    child: Text(
                      e.key,
                      style: const TextStyle(
                        fontSize: 12,
                        color: _C.inkLight,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      e.value,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _C.ink,
                      ),
                    ),
                  ),
                  if (copyable.contains(e.key))
                    GestureDetector(
                      onTap: () => _copy(e.value),
                      child: const Icon(
                        Icons.copy_rounded,
                        size: 15,
                        color: _C.primary,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ── Tab: Documents ──────────────────────────────────────────────────────
  Widget _documentsTab() {
    final docs = _documents;
    if (docs.isEmpty) {
      return _empty(Icons.folder_open_rounded, 'No documents uploaded');
    }

    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.95,
      ),
      itemCount: docs.length,
      itemBuilder: (_, i) {
        final d = docs[i];
        return GestureDetector(
          // Images open full screen; other files (PDF etc.) copy the link.
          onTap: () => d.isImage ? _viewImage(d) : _copy(d.path),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: _C.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _C.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child:
                  d.isImage
                      ? _netImage(
                    ApiService.shopDocumentProxyUrl(d.path),
                    BoxFit.cover,
                  )
                      : const Icon(
                    Icons.description_rounded,
                    size: 44,
                    color: _C.primary,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        d.type.isEmpty ? 'Document' : d.type,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _C.ink,
                        ),
                      ),
                      if (d.uploaded.isNotEmpty)
                        Text(
                          'Uploaded ${d.uploaded}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: _C.inkLight,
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
    );
  }
}

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  const _TabBarDelegate(this.tabBar);

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      Material(color: _C.white, child: tabBar);

  @override
  bool shouldRebuild(_TabBarDelegate oldDelegate) => false;
}