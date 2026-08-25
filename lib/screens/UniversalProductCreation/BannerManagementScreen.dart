// lib/screens/UniversalProductCreation/BannerManagementScreen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// BANNER MANAGEMENT SCREEN
//
// Flutter port of Banners.php — gives the same functionality:
//   • Live preview slider (auto-plays sorted by priority, pauses on hover)
//   • Banner cards grid showing all banners
//   • Drag-and-drop reorder
//   • View / preview full-size banner with download
//   • Tap a card to edit the linked product (opens AddProductForm directly,
//     landing on its Banner tab)
//   • Delete banner with confirmation
//   • Save order → calls ReorderBanner.php directly
//   • Download banner image
//
// APIs used (Direct calls - matching Banners.php):
//   • GetBanner.php          → load banners list (direct call)
//   • ReorderBanner.php      → save drag-drop order (direct call)
//   • DeleteBanner.php       → delete a banner (direct call)
//   • banner_image_proxy.php → display banner images (direct proxy)
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import '../Products/AllProductScreen.dart' show Cat, Unit, Area;
import '../Products/add_product_models.dart';
import '../Products/add_product_form.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────
const Color _kBg = Color(0xFFF2F4FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE4E8F0);
const Color _kInk = Color(0xFF111318);
const Color _kSubtext = Color(0xFF6B7280);
const Color _kPrimary = Color(0xFF3B6FFF);
const Color _kPrimarySoft = Color(0xFFEAEEFF);
const Color _kSuccess = Color(0xFF10B981);
const Color _kDanger = Color(0xFFEF4444);
const Color _kWarning = Color(0xFFF59E0B);
const Color _kInfo = Color(0xFF3B82F6);

// ─── In-memory image cache ────────────────────────────────────────────────────
// Holds the raw bytes for each banner once its thumbnail has loaded, so that
// "Download" can save the file straight from what's already on screen —
// no second network call to a separate download endpoint.
final Map<String, Uint8List> _bannerByteCache = {};

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODEL
// ─────────────────────────────────────────────────────────────────────────────

class BannerItem {
  final String name; // e.g. "SPU_00012_3.jpg"
  final String type; // "SPU" | "OFR"
  final String? baseId; // optional — server may return this
  final String? path; // relative path from API
  int? priority; // parsed from name suffix (_1, _2 …)
  final Map<String, dynamic>?
  product; // product details attached by GetBanner.php

  BannerItem({
    required this.name,
    required this.type,
    this.baseId,
    this.path,
    this.priority,
    this.product,
  });

  factory BannerItem.fromJson(Map<String, dynamic> j) {
    int? priority;
    if (j['priority'] != null) {
      priority = int.tryParse(j['priority'].toString());
    }
    // Fall back to extracting priority from filename ("SPU_00012_3.jpg" → 3)
    if (priority == null) {
      final match = RegExp(r'_(\d+)\.\w+$').firstMatch(j['name'] ?? '');
      if (match != null) priority = int.tryParse(match.group(1)!);
    }
    return BannerItem(
      name: j['name']?.toString() ?? '',
      type: j['type']?.toString() ?? 'SPU',
      baseId: j['baseId']?.toString(),
      path: j['path']?.toString(),
      priority: priority,
      product:
          j['product'] is Map<String, dynamic>
              ? j['product'] as Map<String, dynamic>
              : null,
    );
  }

  /// Prefers the linked product's display name, falling back to the product
  /// name, then the raw filename if no product record was matched.
  String get displayLabel {
    final display = product?['display_name']?.toString().trim();
    if (display != null && display.isNotEmpty) return display;
    final productName = product?['product_name']?.toString().trim();
    if (productName != null && productName.isNotEmpty) return productName;
    return name;
  }

  /// Derives the product group key from baseId or filename.
  String get groupKey {
    String pid = baseId ?? name.replaceAll(RegExp(r'\.\w+$'), '');
    final m = RegExp(r'^(SPU|OFR)_(\d+)').firstMatch(pid);
    return m != null ? m.group(2)! : pid;
  }

  String get priorityLabel => priority != null ? '#$priority' : 'No Priority';
  bool get isSpu => type.toUpperCase() == 'SPU';
  String get typeLabel => isSpu ? 'Regular' : 'Deal';

  /// Pricing pulled from the linked product's spu_price block, if present.
  Map<String, dynamic>? get _spuPrice =>
      product?['spu_price'] is Map<String, dynamic>
          ? product!['spu_price'] as Map<String, dynamic>
          : null;

  double? get marketPrice {
    final v = _spuPrice?['market_price'];
    if (v == null) return null;
    return double.tryParse(v.toString());
  }

  double? get nativerPrice {
    final v = _spuPrice?['nativer_price'];
    if (v == null) return null;
    return double.tryParse(v.toString());
  }

  bool get hasPricing => nativerPrice != null;

  /// Returns the proxy URL for the banner image.
  /// Uses the proxy to avoid CORS issues and to keep the image path consistent.
  String get imageUrl {
    // Extract just the filename from path if available, otherwise use name
    final filename = (path ?? name).split('/').last;
    // Use the proxy URL with cache-busting
    return ApiService.bannerImageProxyUrl(filename);
  }

  /// Returns the direct URL for downloading the image
  String get downloadUrl {
    final filename = (path ?? name).split('/').last;
    return 'https://ni.nativer.in/hc/mobility/banner/$filename';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class BannerManagementScreen extends StatefulWidget {
  const BannerManagementScreen({super.key});

  @override
  State<BannerManagementScreen> createState() => _BannerManagementScreenState();
}

class _BannerManagementScreenState extends State<BannerManagementScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Admin';

  @override
  String getAnalyticsPageName() => 'BannerManagement';
  final _api = ApiService();

  List<BannerItem> _banners = []; // flat list in current display order
  bool _loading = false;
  String? _loadError;
  bool _hasChanges = false;
  bool _saving = false;

  // When false: plain scrollable list, nothing draggable (default).
  // When true: drag handles appear on each card and the list becomes
  // reorderable. Toggled from the small button next to "ALL BANNERS".
  bool _reorderMode = false;

  @override
  void initState() {
    super.initState();
    _loadBanners();
  }

  @override
  void dispose() {
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API — LOAD (Direct GetBanner.php call)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _loadBanners() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      // Call GetBanner.php directly
      final response = await _api.getBannersDirect();

      // The response from GetBanner.php already has the correct structure:
      // { "success": true, "banners": [...] }
      final data = response['content'] as Map<String, dynamic>? ?? response;
      final items =
          (data['banners'] as List? ?? [])
              .map((e) => BannerItem.fromJson(e as Map<String, dynamic>))
              .toList();

      // Sort by priority ascending (null = last)
      items.sort((a, b) {
        if (a.priority == null && b.priority == null) return 0;
        if (a.priority == null) return 1;
        if (b.priority == null) return -1;
        return a.priority!.compareTo(b.priority!);
      });

      if (!mounted) return;
      setState(() {
        _banners = items;
        _hasChanges = items.any((b) => b.priority == null);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString();
        _loading = false;
      });
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API — SAVE ORDER (Direct ReorderBanner.php call)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _saveOrder() async {
    setState(() => _saving = true);
    try {
      final orderData =
          _banners
              .asMap()
              .entries
              .map(
                (e) => {
                  'oldName': e.value.name,
                  'newPriority': e.key + 1,
                  'baseId': e.value.groupKey,
                },
              )
              .toList();

      final response = await _api.reorderBannersDirect(orderData);
      final data = response['content'] as Map<String, dynamic>? ?? response;
      if (data['success'] == true || data['error'] == false) {
        _showSnack('Banner order saved!');
        await _loadBanners();
        setState(() {
          _hasChanges = false;
          _reorderMode = false; // back to plain scroll + "Enable" button
        });
      } else {
        throw Exception(data['message'] ?? 'Save failed');
      }
    } catch (e) {
      _showSnack('Save failed: $e', isError: true);
      await _loadBanners();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API — DELETE (Direct DeleteBanner.php call)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _deleteBanner(BannerItem banner) async {
    final confirmed = await _confirmDialog(
      title: 'Delete Banner?',
      content:
          'Are you sure you want to delete "${banner.name}"? This cannot be undone.',
      confirmLabel: 'Delete',
      confirmColor: _kDanger,
    );
    if (confirmed != true) return;

    try {
      final response = await _api.deleteBannerDirect(banner.name);
      final data = response['content'] as Map<String, dynamic>? ?? response;
      if (data['success'] == true || data['error'] == false) {
        _showSnack(data['message']?.toString() ?? 'Banner deleted');
        await _loadBanners();
      } else {
        throw Exception(data['message'] ?? 'Delete failed');
      }
    } catch (e) {
      _showSnack('Delete failed: $e', isError: true);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DOWNLOAD FUNCTIONALITY
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _downloadBanner(BannerItem banner) async {
    try {
      _showSnack('Downloading ${banner.name}...');

      // Reuse the bytes already loaded for the on-screen thumbnail/preview —
      // no separate "download" API call to the server.
      Uint8List? bytes = _bannerByteCache[banner.name];

      // Rare fallback: thumbnail hasn't finished loading yet (e.g. user taps
      // download the instant the card appears). Load it once via the same
      // image proxy the UI already uses, then cache it like normal.
      bytes ??= await _loadAndCacheBannerBytes(banner);

      if (bytes == null) {
        throw Exception(
          'Image not loaded yet — please wait a moment and try again',
        );
      }

      // Get the save directory
      String savePath;
      if (Platform.isAndroid || Platform.isIOS) {
        // For mobile, save to documents folder
        final directory = await getApplicationDocumentsDirectory();
        savePath = '${directory.path}/${banner.name}';
      } else if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
        // For desktop, save to downloads folder
        final directory = await getDownloadsDirectory();
        savePath =
            directory != null
                ? '${directory.path}/${banner.name}'
                : './${banner.name}';
      } else {
        // For web, use a different approach
        savePath = './${banner.name}';
      }

      // Save the file
      final file = File(savePath);
      await file.writeAsBytes(bytes);

      _showSnack('Downloaded: ${banner.name}');
    } catch (e) {
      _showSnack('Download failed: $e', isError: true);
    }
  }

  /// Fallback used only if a thumbnail's bytes weren't cached yet.
  /// Still goes through the same image proxy URL the UI displays —
  /// not a separate download endpoint — and caches the result.
  Future<Uint8List?> _loadAndCacheBannerBytes(BannerItem banner) async {
    try {
      final response = await http.get(Uri.parse(banner.imageUrl));
      if (response.statusCode == 200) {
        _bannerByteCache[banner.name] = response.bodyBytes;
        return response.bodyBytes;
      }
    } catch (_) {
      // fall through to null
    }
    return null;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DRAG-AND-DROP REORDER
  // ─────────────────────────────────────────────────────────────────────────

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex--;
      final item = _banners.removeAt(oldIndex);
      _banners.insert(newIndex, item);
      _hasChanges = true;
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DIALOGS
  // ─────────────────────────────────────────────────────────────────────────

  Future<bool?> _confirmDialog({
    required String title,
    required String content,
    required String confirmLabel,
    Color confirmColor = _kDanger,
  }) => showDialog<bool>(
    context: context,
    builder:
        (_) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(title),
          content: Text(content),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: confirmColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(confirmLabel),
            ),
          ],
        ),
  );

  // ─────────────────────────────────────────────────────────────────────────
  // NAVIGATE — EDIT LINKED PRODUCT (tapping anywhere on a banner card)
  // ─────────────────────────────────────────────────────────────────────────

  void _openEditProduct(BannerItem banner) {
    final product = banner.product;
    if (product == null) {
      _showSnack('No product is linked to this banner', isError: true);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => _BannerProductEditor(
              product: product,
              onSuccess: () => _loadBanners(),
            ),
      ),
    );
  }

  void _openPreview(BannerItem banner) {
    showDialog<void>(
      context: context,
      builder:
          (_) => Dialog(
            backgroundColor: Colors.transparent,
            child: Stack(
              alignment: Alignment.topRight,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: _BannerImage(
                    item: banner,
                    fit: BoxFit.contain,
                    width: double.infinity,
                  ),
                ),
                // Download button
                Positioned(
                  bottom: 10,
                  right: 10,
                  child: GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                      _downloadBanner(banner);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _kPrimary,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.download_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                ),
                // Close button
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ],
            ),
          ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? _kDanger : _kSuccess,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: _buildAppBar(),
      body:
          _loading
              ? const Center(child: CircularProgressIndicator(color: _kPrimary))
              : _loadError != null && _banners.isEmpty
              ? _buildError()
              : _banners.isEmpty
              ? _buildEmpty()
              : _buildContent(),
      // Save Order only shows up once "Enable" has been tapped and the
      // cards are actually draggable — not floating around all the time.
      floatingActionButton: _reorderMode ? _buildSaveFab() : null,
    );
  }

  Widget _buildSaveFab() => FloatingActionButton.extended(
    onPressed: _saving ? null : _saveOrder,
    backgroundColor: _kPrimary,
    foregroundColor: Colors.white,
    elevation: 3,
    icon:
        _saving
            ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: Colors.white,
              ),
            )
            : const Icon(Icons.save_rounded, size: 20),
    label: Text(
      _saving ? 'Saving…' : 'Save Order',
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
    ),
  );

  AppBar _buildAppBar() => AppBar(
    backgroundColor: _kWhite,
    elevation: 0,
    scrolledUnderElevation: 1,
    shadowColor: _kBorder,
    surfaceTintColor: Colors.transparent,
    leading: IconButton(
      icon: const Icon(Icons.arrow_back_rounded, color: _kInk),
      onPressed: () => Navigator.pop(context),
    ),
    title: const Row(
      children: [
        Icon(Icons.photo_library_rounded, color: _kPrimary, size: 22),
        SizedBox(width: 8),
        Text(
          'Banner Management',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _kInk,
            letterSpacing: -0.3,
          ),
        ),
      ],
    ),
    actions: [
      IconButton(
        icon: Icon(
          Icons.refresh_rounded,
          color: _loading ? _kSubtext : _kPrimary,
        ),
        onPressed: _loading ? null : _loadBanners,
        tooltip: 'Refresh',
      ),
    ],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _kBorder),
    ),
  );

  // ── Error / Empty ─────────────────────────────────────────────────────────

  Widget _buildError() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded, color: _kDanger, size: 48),
          const SizedBox(height: 16),
          const Text(
            'Failed to load banners',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _loadError ?? '',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: _kSubtext),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _loadBanners,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Retry'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _kPrimary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              elevation: 0,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _buildEmpty() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.image_not_supported_outlined,
            size: 52,
            color: _kSubtext.withOpacity(0.5),
          ),
          const SizedBox(height: 16),
          const Text(
            'No Banners Found',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Upload banners from product pages\nto see them here',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: _kSubtext),
          ),
        ],
      ),
    ),
  );

  // ── Main Content ──────────────────────────────────────────────────────────

  Widget _buildContent() => Column(
    children: [
      // ── Slider Preview (inside a card container) ───────────────────────
      Container(
        margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: _BannerSlider(banners: _banners, onBannerTap: _openPreview),
        ),
      ),

      // ── Count Badge + Section Label ───────────────────────────────────────
      Container(
        color: _kWhite,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            const Icon(Icons.grid_view_rounded, size: 14, color: _kSubtext),
            const SizedBox(width: 6),
            const Text(
              'ALL BANNERS',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.12,
                color: _kSubtext,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: _kPrimarySoft,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${_banners.length} banners',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _kPrimary,
                ),
              ),
            ),
            const Spacer(),
            // ── "Enable" — turns on drag-to-swap; Save Order FAB (bottom
            // right) then takes over until the order is saved ────────────
            if (!_reorderMode)
              GestureDetector(
                onTap: () => setState(() => _reorderMode = true),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _kPrimarySoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.swap_vert_rounded, size: 15, color: _kPrimary),
                      SizedBox(width: 4),
                      Text(
                        'Enable',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _kPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              const Text(
                'Touch & drag a card to reorder',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: _kPrimary,
                ),
              ),
          ],
        ),
      ),
      Container(height: 1, color: _kBorder),

      // ── Banner Cards — plain scroll by default, reorderable when toggled ──
      Expanded(
        child:
            _reorderMode
                ? ReorderableListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _banners.length,
                  onReorder: _onReorder,
                  buildDefaultDragHandles: false,
                  proxyDecorator:
                      (child, index, animation) => Material(
                        elevation: 8,
                        shadowColor: Colors.black26,
                        borderRadius: BorderRadius.circular(14),
                        child: child,
                      ),
                  itemBuilder:
                      (_, index) => _BannerCard(
                        key: ValueKey(_banners[index].name),
                        banner: _banners[index],
                        index: index,
                        reorderable: true,
                        onTap: () => _openEditProduct(_banners[index]),
                        onPreview: () => _openPreview(_banners[index]),
                        onDelete: () => _deleteBanner(_banners[index]),
                        onDownload: () => _downloadBanner(_banners[index]),
                      ),
                )
                : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _banners.length,
                  itemBuilder:
                      (_, index) => _BannerCard(
                        key: ValueKey(_banners[index].name),
                        banner: _banners[index],
                        index: index,
                        reorderable: false,
                        onTap: () => _openEditProduct(_banners[index]),
                        onPreview: () => _openPreview(_banners[index]),
                        onDelete: () => _deleteBanner(_banners[index]),
                        onDownload: () => _downloadBanner(_banners[index]),
                      ),
                ),
      ),
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// BANNER SLIDER  (auto-play, same behaviour as Banners.php slider)
// ─────────────────────────────────────────────────────────────────────────────

class _BannerSlider extends StatefulWidget {
  final List<BannerItem> banners;
  final void Function(BannerItem) onBannerTap;
  const _BannerSlider({required this.banners, required this.onBannerTap});

  @override
  State<_BannerSlider> createState() => _BannerSliderState();
}

class _BannerSliderState extends State<_BannerSlider> {
  late final PageController _ctrl;
  int _current = 0;
  bool _paused = false;
  Timer? _timer;

  static const _interval = Duration(seconds: 6);

  @override
  void initState() {
    super.initState();
    _ctrl = PageController();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(_interval, (_) {
      if (!mounted || _paused || widget.banners.isEmpty) return;
      final next = (_current + 1) % widget.banners.length;
      _ctrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.banners.isEmpty) return const SizedBox.shrink();

    return GestureDetector(
      onPanDown: (_) => setState(() => _paused = true),
      onPanEnd: (_) => setState(() => _paused = false),
      child: Container(
        height: 200,
        color: const Color(0xFF0F172A),
        child: Stack(
          children: [
            // Pages
            PageView.builder(
              controller: _ctrl,
              itemCount: widget.banners.length,
              onPageChanged: (i) => setState(() => _current = i),
              itemBuilder: (_, i) {
                final b = widget.banners[i];
                return GestureDetector(
                  onTap: () => widget.onBannerTap(b),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Blurred zoomed copy fills the frame (no flat bars)
                      ClipRect(
                        child: ImageFiltered(
                          imageFilter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
                          child: _BannerImage(item: b, fit: BoxFit.cover),
                        ),
                      ),
                      // Soft dark scrim so the blurred backdrop doesn't compete
                      // with the sharp banner on top
                      Container(color: Colors.black.withOpacity(0.18)),
                      // Sharp banner, never cropped
                      _BannerImage(item: b, fit: BoxFit.contain),
                      // Gradient overlay (matches PHP slide-overlay)
                      Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [Color(0x73000000), Colors.transparent],
                          ),
                        ),
                      ),
                      // Info
                      Positioned(
                        left: 14,
                        bottom: 14,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 240,
                              child: Text(
                                b.displayLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  shadows: [Shadow(blurRadius: 4)],
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                _SliderBadge(
                                  label: b.priorityLabel,
                                  color: Colors.black54,
                                ),
                                const SizedBox(width: 6),
                                _SliderBadge(
                                  label: b.typeLabel,
                                  color:
                                      b.isSpu
                                          ? const Color(0xE6DBEAFE)
                                          : const Color(0xE6FCE7F3),
                                  textColor:
                                      b.isSpu
                                          ? const Color(0xFF1D4ED8)
                                          : const Color(0xFFBE185D),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ), // Stack
                ); // GestureDetector
              },
            ),

            // Prev / Next
            _SliderButton(
              icon: Icons.chevron_left_rounded,
              alignment: Alignment.centerLeft,
              onTap: () {
                final prev =
                    (_current - 1 + widget.banners.length) %
                    widget.banners.length;
                _ctrl.animateToPage(
                  prev,
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeInOut,
                );
              },
            ),
            _SliderButton(
              icon: Icons.chevron_right_rounded,
              alignment: Alignment.centerRight,
              onTap: () {
                final next = (_current + 1) % widget.banners.length;
                _ctrl.animateToPage(
                  next,
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeInOut,
                );
              },
            ),

            // Counter
            Positioned(
              top: 12,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.black45,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_current + 1} / ${widget.banners.length}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),

            // Dot indicators
            Positioned(
              bottom: 10,
              right: 14,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(widget.banners.length, (i) {
                  final active = i == _current;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    width: active ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color:
                          active ? Colors.white : Colors.white.withOpacity(0.4),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                }),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SliderBadge extends StatelessWidget {
  final String label;
  final Color color;
  final Color textColor;
  const _SliderBadge({
    required this.label,
    required this.color,
    this.textColor = Colors.white,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w700,
        color: textColor,
      ),
    ),
  );
}

class _SliderButton extends StatelessWidget {
  final IconData icon;
  final AlignmentGeometry alignment;
  final VoidCallback onTap;
  const _SliderButton({
    required this.icon,
    required this.alignment,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Align(
    alignment: alignment,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8),
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: Colors.white24,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white30),
        ),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// BANNER CARD
// ─────────────────────────────────────────────────────────────────────────────

class _BannerCard extends StatelessWidget {
  final BannerItem banner;
  final int index;
  final bool reorderable;
  final VoidCallback onTap;
  final VoidCallback onPreview;
  final VoidCallback onDelete;
  final VoidCallback onDownload;

  const _BannerCard({
    super.key,
    required this.banner,
    required this.index,
    required this.reorderable,
    required this.onTap,
    required this.onPreview,
    required this.onDelete,
    required this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    final card = Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: reorderable ? _kPrimary : _kBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // ── Thumbnail — tap to preview + download ────────────────
              InkWell(
                onTap: onPreview,
                borderRadius: BorderRadius.circular(10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 78,
                    height: 58,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _BannerImage(item: banner, fit: BoxFit.cover),
                        // Priority badge (top-left, small)
                        Positioned(
                          top: 3,
                          left: 3,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  banner.priority != null
                                      ? Colors.black54
                                      : const Color(0xD9F59E0B),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              banner.priorityLabel,
                              style: const TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 10),

              // ── Name + type badge — tap anywhere here to edit ───────
              Expanded(
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          banner.displayLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _kInk,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            if (banner.hasPricing) ...[
                              Text(
                                '₹${banner.nativerPrice!.toStringAsFixed(0)}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: _kInk,
                                ),
                              ),
                              if (banner.marketPrice != null) ...[
                                const SizedBox(width: 6),
                                Text(
                                  '₹${banner.marketPrice!.toStringAsFixed(0)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: _kSubtext,
                                    decoration: TextDecoration.lineThrough,
                                    decorationColor: _kSubtext,
                                  ),
                                ),
                              ],
                              const SizedBox(width: 6),
                            ],
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    banner.isSpu
                                        ? const Color(0xE6DBEAFE)
                                        : const Color(0xE6FCE7F3),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                banner.typeLabel,
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color:
                                      banner.isSpu
                                          ? const Color(0xFF1D4ED8)
                                          : const Color(0xFFBE185D),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // ── Actions (right next to the name, no dead space) ─────
              _IconActionButton(
                icon: Icons.delete_rounded,
                color: _kDanger,
                tooltip: 'Delete',
                onTap: onDelete,
              ),
              _IconActionButton(
                icon: Icons.download_rounded,
                color: _kPrimary,
                tooltip: 'Download',
                onTap: onDownload,
              ),
            ],
          ),
        ),
      ),
    );

    // While reorder mode is on, touching anywhere on the card starts a
    // drag/swap. Outside reorder mode the card is just a plain, scrollable
    // list item — no listener attached at all.
    return reorderable
        ? ReorderableDragStartListener(index: index, child: card)
        : card;
  }
}

class _IconActionButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;
  const _IconActionButton({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 16, color: color),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// BANNER IMAGE WIDGET (proxy URL → graceful fallback on error)
// ─────────────────────────────────────────────────────────────────────────────

class _BannerImage extends StatefulWidget {
  final BannerItem item;
  final BoxFit fit;
  final double? width;
  final double? height;

  const _BannerImage({
    required this.item,
    required this.fit,
    this.width,
    this.height,
  });

  @override
  State<_BannerImage> createState() => _BannerImageState();
}

class _BannerImageState extends State<_BannerImage> {
  bool _failed = false;
  late String _url;

  @override
  void initState() {
    super.initState();
    _buildUrl();
    _primeByteCache();
  }

  @override
  void didUpdateWidget(_BannerImage old) {
    super.didUpdateWidget(old);
    if (old.item.name != widget.item.name) {
      _failed = false;
      _buildUrl();
      _primeByteCache();
    }
  }

  void _buildUrl() {
    // Use the imageUrl getter which now returns the proxy URL
    _url = widget.item.imageUrl;
  }

  /// Loads the banner's bytes once (via the same proxy URL used for display)
  /// and stashes them in the shared cache, so "Download" can reuse exactly
  /// what's on screen instead of making a separate server call later.
  Future<void> _primeByteCache() async {
    if (_bannerByteCache.containsKey(widget.item.name)) return;
    try {
      final response = await http.get(Uri.parse(_url));
      if (response.statusCode == 200) {
        _bannerByteCache[widget.item.name] = response.bodyBytes;
      }
    } catch (_) {
      // Ignore — download will fall back to fetching on demand.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return _placeholder();

    return Image.network(
      _url,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      errorBuilder: (_, __, ___) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _failed = true);
        });
        return _placeholder();
      },
      loadingBuilder: (_, child, event) {
        if (event == null) return child;
        return Container(
          width: widget.width,
          height: widget.height,
          color: _kBg,
          child: const Center(
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: _kPrimary,
            ),
          ),
        );
      },
    );
  }

  Widget _placeholder() => Container(
    width: widget.width,
    height: widget.height,
    color: _kBg,
    child: const Center(
      child: Icon(Icons.broken_image_outlined, size: 28, color: _kSubtext),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// BANNER PRODUCT EDITOR (inline replacement for EditProductFromBannerScreen)
//
// Takes the `product` JSON block that GetBanner.php already attaches to each
// banner (same shape as GetProductWithPrice.php's per-product object), loads
// the supporting category/unit/area lists, then hands off directly to
// AddProductForm — the exact same UI used everywhere else in the app — with
// openedFromBanner: true so it opens on the Banner tab with Product/Pricing
// shown read-only. No separate screen file or UI is involved.
// ─────────────────────────────────────────────────────────────────────────────

class _BannerProductEditor extends StatefulWidget {
  /// The `product` map exactly as returned inside GetBanner.php's
  /// `banners[].product` (product_id, display_name, spu_price / offer_price, …).
  final Map<String, dynamic> product;

  /// Called after a successful save so the caller (banner list) can refresh.
  final VoidCallback? onSuccess;

  const _BannerProductEditor({required this.product, this.onSuccess});

  @override
  State<_BannerProductEditor> createState() => _BannerProductEditorState();
}

class _BannerProductEditorState extends State<_BannerProductEditor> {
  final _api = ApiService();

  bool _loading = true;
  String? _loadError;

  List<Cat> _categories = [];
  List<Unit> _units = [];
  List<Area> _areas = [];

  @override
  void initState() {
    super.initState();
    _loadSupportData();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Load categories / units / areas (same requestTags used elsewhere)
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _loadSupportData() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      await Future.wait([_loadCategories(), _loadUnits(), _loadAreas()]);

      if (!mounted) return;

      if (_units.isEmpty || _areas.isEmpty) {
        setState(() {
          _loadError =
              'Could not load units/areas. Check your connection and try again.';
          _loading = false;
        });
        return;
      }

      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadCategories() async {
    final data = await _api.callApi(
      requestTag: 'get_product_category_list',
      vcon: {},
    );
    if (data['content']?['product_category'] is List) {
      _categories =
          (data['content']['product_category'] as List)
              .map((e) => Cat.fromJson(e))
              .toList();
    }
  }

  Future<void> _loadUnits() async {
    final data = await _api.callApi(requestTag: 'get_units_list', vcon: {});
    if (data['content']?['units'] is List) {
      _units =
          (data['content']['units'] as List)
              .map((e) => Unit.fromJson(e))
              .toList();
    }
  }

  Future<void> _loadAreas() async {
    final data = await _api.callApi(requestTag: 'get_areas_list', vcon: {});
    if (data['content']?['areas'] is List) {
      _areas =
          (data['content']['areas'] as List)
              .map((e) => Area.fromJson(e))
              .toList();
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Build the models AddProductForm expects, straight from the banner's
  // product JSON — its field names already line up with ExistingProduct.fromJson.
  // ─────────────────────────────────────────────────────────────────────────
  QSProduct _buildQsProduct(Map<String, dynamic> p) {
    final qsId = p['qs_product_id']?.toString() ?? '';
    final qsName = p['qs_product_name']?.toString() ?? '';
    return QSProduct(
      id: qsId.isNotEmpty ? qsId : (p['product_id']?.toString() ?? ''),
      name: qsName.isNotEmpty ? qsName : (p['product_name']?.toString() ?? ''),
      displayName: p['display_name']?.toString() ?? '',
      categoryId: p['category_id']?.toString() ?? '',
      categoryName: p['category_name']?.toString() ?? '',
      unitId: p['unit_id']?.toString() ?? '',
      unit: p['unit']?.toString() ?? '',
      description: p['description']?.toString(),
      tamilName: p['tamil_name']?.toString(),
      aliasName: p['alias_name']?.toString(),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: _kBg,
        appBar: _buildAppBar(),
        body: const Center(child: CircularProgressIndicator(color: _kPrimary)),
      );
    }

    if (_loadError != null) {
      return Scaffold(
        backgroundColor: _kBg,
        appBar: _buildAppBar(),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: _kDanger,
                  size: 48,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Failed to load product editor',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _loadError ?? '',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: _kSubtext),
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: _loadSupportData,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Retry'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kPrimary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    elevation: 0,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Everything loaded — hand off directly to AddProductForm, opened on its
    // Banner tab with Product/Pricing shown read-only.
    return AddProductForm(
      qsProduct: _buildQsProduct(widget.product),
      existingProduct: ExistingProduct.fromJson(widget.product),
      categories: _categories,
      units: _units,
      areas: _areas,
      mode: 'fullscreen',
      openedFromBanner: true,
      onSuccess: () {
        widget.onSuccess?.call();
        Navigator.pop(context);
      },
      onCancel: () => Navigator.pop(context),
    );
  }

  AppBar _buildAppBar() => AppBar(
    backgroundColor: Colors.white,
    elevation: 0,
    scrolledUnderElevation: 1,
    leading: IconButton(
      icon: const Icon(Icons.arrow_back_rounded, color: _kInk),
      onPressed: () => Navigator.pop(context),
    ),
    title: const Text(
      'Edit Product',
      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _kInk),
    ),
  );
}
