// lib/screens/UniversalProductCreation/BannerManagementScreen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// BANNER MANAGEMENT SCREEN
//
// Two sources, selectable via the toggle at the top:
//   • HYVIUN  → existing path. GetBanner.php / ReorderBanner.php /
//               DeleteBanner.php / RenameBanner.php + banner_image_proxy.php
//   • VELON   → mirrors velon_banner_management_ui.php. All CRUD routed
//               through WEB_API.php (velon_list_banners / velon_rename_banner
//               / velon_delete_banner) + dedicated velon_banner_upload.php.
//               Images served straight from the velon_banner folder (no proxy).
//
// Shared features across both sources:
//   • Live auto-play preview slider
//   • Banner cards, tap to preview, download, delete, rename
//   • Hyviun: drag-to-reorder + Save Order FAB
//   • Velon : Upload card (PNG only, max 350 KB)
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:file_picker/file_picker.dart';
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
// Key is "<type>|<name>" so Hyviun and Velon banners never collide.
final Map<String, Uint8List> _bannerByteCache = {};

String _cacheKeyFor(BannerItem b) => '${b.type.toUpperCase()}|${b.name}';

// ─── Source selector ──────────────────────────────────────────────────────────
enum _BannerSource { hyviun, velon }

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODEL
// ─────────────────────────────────────────────────────────────────────────────

class BannerItem {
  final String name; // e.g. "SPU_00012_3.jpg" (Hyviun) or "promo.png" (Velon)
  final String type; // "SPU" | "OFR" | "VELON"
  final String? baseId; // optional — server may return this
  final String? path; // relative path from API
  int? priority; // parsed from name suffix (_1, _2 …) for Hyviun only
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

  /// Velon banners carry no product/pricing metadata — just a filename.
  factory BannerItem.velon(String fileName) => BannerItem(
    name: fileName,
    type: 'VELON',
    baseId: null,
    path: null,
    priority: null,
    product: null,
  );

  bool get isVelon => type.toUpperCase() == 'VELON';
  bool get isSpu => type.toUpperCase() == 'SPU';

  /// Prefers the linked product's display name, falling back to the product
  /// name, then the raw filename if no product record was matched.
  String get displayLabel {
    if (isVelon) return name;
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
  String get typeLabel {
    if (isVelon) return 'Velon';
    return isSpu ? 'Regular' : 'Deal';
  }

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

  /// Proxy for Hyviun; direct static URL for Velon.
  String get imageUrl {
    final filename = (path ?? name).split('/').last;
    if (isVelon) return ApiService.velonBannerImageUrl(filename);
    return ApiService.bannerImageProxyUrl(filename);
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
  @override
  String getAnalyticsDepartment() => 'Admin';

  @override
  String getAnalyticsPageName() => 'BannerManagement';

  final _api = ApiService();

  _BannerSource _source = _BannerSource.hyviun;

  List<BannerItem> _banners = [];
  bool _loading = false;
  String? _loadError;
  bool _hasChanges = false;
  bool _saving = false;

  // Hyviun-only drag-to-reorder mode.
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
  // API — LOAD (routes by source)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _loadBanners() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      if (_source == _BannerSource.hyviun) {
        final response = await _api.getBannersDirect();
        final data = response['content'] as Map<String, dynamic>? ?? response;
        final items =
            (data['banners'] as List? ?? [])
                .map((e) => BannerItem.fromJson(e as Map<String, dynamic>))
                .toList();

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
      } else {
        final names = await _api.getVelonBannersList();
        final items = names.map(BannerItem.velon).toList();
        if (!mounted) return;
        setState(() {
          _banners = items;
          _hasChanges = false;
          _loading = false;
          _reorderMode = false; // reorder is Hyviun-only
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString();
        _loading = false;
      });
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API — SAVE ORDER (Hyviun only)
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
          _reorderMode = false;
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
  // API — DELETE (routes by source)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _deleteBanner(BannerItem banner) async {
    final confirmed = await _confirmDialog(
      title: 'Delete Banner?',
      content:
          'Are you sure you want to delete "${banner.name}"? '
          'This cannot be undone.',
      confirmLabel: 'Delete',
      confirmColor: _kDanger,
    );
    if (confirmed != true) return;

    try {
      Map<String, dynamic> data;
      if (banner.isVelon) {
        data = await _api.deleteVelonBanner(banner.name);
      } else {
        final response = await _api.deleteBannerDirect(banner.name);
        data = response['content'] as Map<String, dynamic>? ?? response;
      }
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
  // API — RENAME (routes by source)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _renameBanner(BannerItem banner) async {
    final controller = TextEditingController(
      text: banner.name.replaceAll(RegExp(r'\.\w+$'), ''),
    );

    final newName = await showDialog<String>(
      context: context,
      builder:
          (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Text('Rename Banner'),
            content: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'New name (without extension)',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kPrimary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => Navigator.pop(context, controller.text.trim()),
                child: const Text('Rename'),
              ),
            ],
          ),
    );
    if (newName == null || newName.isEmpty) return;

    final ext = banner.isVelon ? '.png' : '.jpg';
    final newNameWithExt =
        newName.toLowerCase().endsWith(ext) ? newName : '$newName$ext';
    if (newNameWithExt == banner.name) return;

    if (_banners.any((b) => b.name == newNameWithExt && b != banner)) {
      _showSnack(
        'A banner named "$newNameWithExt" already exists',
        isError: true,
      );
      return;
    }

    try {
      Map<String, dynamic> data;
      if (banner.isVelon) {
        data = await _api.renameVelonBanner(
          oldName: banner.name,
          newName: newNameWithExt,
        );
      } else {
        final response = await _api.renameBannerDirect(
          banner.name,
          newNameWithExt,
        );
        data = response['content'] as Map<String, dynamic>? ?? response;
      }
      if (data['success'] == true || data['error'] == false) {
        _showSnack('Renamed successfully');
        await _loadBanners();
      } else {
        throw Exception(data['message'] ?? 'Rename failed');
      }
    } catch (e) {
      _showSnack('Rename failed: $e', isError: true);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API — UPLOAD (Velon only)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _openVelonUploadSheet() async {
    Uint8List? picked;
    String? fileName;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _kWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        bool uploading = false;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                16 + MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.cloud_upload_rounded, color: _kPrimary),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Upload Velon Banner',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: _kInk,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: uploading ? null : () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Text(
                    'PNG only · max 350 KB',
                    style: TextStyle(fontSize: 12, color: _kSubtext),
                  ),
                  const SizedBox(height: 16),
                  InkWell(
                    onTap:
                        uploading
                            ? null
                            : () async {
                              final f = await FilePicker.pickFile(
                                type: FileType.custom,
                                allowedExtensions: ['png'],
                              );
                              if (f == null) return;
                              if (!f.name.toLowerCase().endsWith('.png')) {
                                _showSnack(
                                  'Only PNG files are allowed',
                                  isError: true,
                                );
                                return;
                              }
                              final bytes = await f.readAsBytes();
                              if (bytes.isEmpty) return;
                              if (bytes.length > 350 * 1024) {
                                _showSnack(
                                  'File exceeds 350 KB limit '
                                  '(${(bytes.length / 1024).toStringAsFixed(1)} KB)',
                                  isError: true,
                                );
                                return;
                              }
                              setSheetState(() {
                                picked = bytes;
                                fileName = f.name;
                              });
                            },
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 22,
                      ),
                      decoration: BoxDecoration(
                        color: _kPrimarySoft.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _kPrimary.withOpacity(0.4),
                          width: 1.4,
                          style: BorderStyle.solid,
                        ),
                      ),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.add_photo_alternate_rounded,
                            size: 32,
                            color: _kPrimary,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            picked == null
                                ? 'Tap to choose a PNG file'
                                : '$fileName\n'
                                    '(${(picked!.length / 1024).toStringAsFixed(1)} KB)',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _kInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _kPrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed:
                        (picked == null || uploading)
                            ? null
                            : () async {
                              setSheetState(() => uploading = true);
                              try {
                                await _api.uploadVelonBanner(
                                  imageBytes: picked!,
                                  fileName: fileName!,
                                );
                                if (ctx.mounted) Navigator.pop(ctx);
                                _showSnack('Banner uploaded successfully');
                                await _loadBanners();
                              } catch (e) {
                                setSheetState(() => uploading = false);
                                _showSnack('Upload failed: $e', isError: true);
                              }
                            },
                    icon:
                        uploading
                            ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                            : const Icon(Icons.upload_rounded, size: 18),
                    label: Text(
                      uploading ? 'Uploading…' : 'Upload Banner',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DOWNLOAD
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _downloadBanner(BannerItem banner) async {
    try {
      _showSnack('Downloading ${banner.name}...');

      Uint8List? bytes = _bannerByteCache[_cacheKeyFor(banner)];
      bytes ??= await _loadAndCacheBannerBytes(banner);

      if (bytes == null) {
        throw Exception(
          'Image not loaded yet — please wait a moment and try again',
        );
      }

      String savePath;
      if (Platform.isAndroid || Platform.isIOS) {
        final directory = await getApplicationDocumentsDirectory();
        savePath = '${directory.path}/${banner.name}';
      } else if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
        final directory = await getDownloadsDirectory();
        savePath =
            directory != null
                ? '${directory.path}/${banner.name}'
                : './${banner.name}';
      } else {
        savePath = './${banner.name}';
      }

      final file = File(savePath);
      await file.writeAsBytes(bytes);

      _showSnack('Downloaded: ${banner.name}');
    } catch (e) {
      _showSnack('Download failed: $e', isError: true);
    }
  }

  Future<Uint8List?> _loadAndCacheBannerBytes(BannerItem banner) async {
    try {
      final response = await http.get(Uri.parse(banner.imageUrl));
      if (response.statusCode == 200) {
        _bannerByteCache[_cacheKeyFor(banner)] = response.bodyBytes;
        return response.bodyBytes;
      }
    } catch (_) {
      // fall through to null
    }
    return null;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DRAG-AND-DROP REORDER (Hyviun only)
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
  // NAVIGATE — EDIT LINKED PRODUCT (Hyviun cards only)
  // ─────────────────────────────────────────────────────────────────────────

  void _openEditProduct(BannerItem banner) {
    if (banner.isVelon) {
      // Velon banners aren't linked to products — preview instead.
      _openPreview(banner);
      return;
    }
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
      body: Column(
        children: [_buildSourceToggle(), Expanded(child: _buildBody())],
      ),
      // Save Order only shows up once "Enable" has been tapped (Hyviun only).
      floatingActionButton: _reorderMode ? _buildSaveFab() : null,
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }
    if (_loadError != null && _banners.isEmpty) {
      return _buildError();
    }
    if (_banners.isEmpty) {
      return _buildEmpty();
    }
    return _buildContent();
  }

  // ── Source toggle ─────────────────────────────────────────────────────────

  Widget _buildSourceToggle() => Container(
    margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: _kWhite,
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: _kBorder),
    ),
    child: Row(
      children: [
        _sourceTab('Hyviun', _BannerSource.hyviun),
        _sourceTab('Velon', _BannerSource.velon),
      ],
    ),
  );

  Widget _sourceTab(String label, _BannerSource value) {
    final active = _source == value;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_source == value) return;
          setState(() {
            _source = value;
            _banners = [];
            _reorderMode = false;
            _hasChanges = false;
            _loadError = null;
          });
          _loadBanners();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? _kPrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : _kSubtext,
              ),
            ),
          ),
        ),
      ),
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
          Text(
            _source == _BannerSource.velon
                ? 'No Velon Banners'
                : 'No Banners Found',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _source == _BannerSource.velon
                ? 'Upload your first Velon banner\nusing the Upload button'
                : 'Upload banners from product pages\nto see them here',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: _kSubtext),
          ),
          if (_source == _BannerSource.velon) ...[
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _openVelonUploadSheet,
              icon: const Icon(Icons.upload_rounded, size: 16),
              label: const Text('Upload Banner'),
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
        ],
      ),
    ),
  );

  // ── Main Content ──────────────────────────────────────────────────────────

  Widget _buildContent() => Column(
    children: [
      // ── Slider Preview ─────────────────────────────────────────────────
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

      // ── Count + section label + per-source actions ─────────────────────
      Container(
        color: _kWhite,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            const Icon(Icons.grid_view_rounded, size: 14, color: _kSubtext),
            const SizedBox(width: 6),
            Text(
              _source == _BannerSource.velon ? 'VELON BANNERS' : 'ALL BANNERS',
              style: const TextStyle(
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

            // Velon-only "Upload" pill
            if (_source == _BannerSource.velon)
              GestureDetector(
                onTap: _openVelonUploadSheet,
                child: Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _kPrimary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.upload_rounded, size: 14, color: Colors.white),
                      SizedBox(width: 4),
                      Text(
                        'Upload',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Hyviun-only "Enable" toggle for reorder
            if (_source == _BannerSource.hyviun) ...[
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
                        Icon(
                          Icons.swap_vert_rounded,
                          size: 15,
                          color: _kPrimary,
                        ),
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
          ],
        ),
      ),
      Container(height: 1, color: _kBorder),

      // ── Banner Cards ───────────────────────────────────────────────────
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
                        onRename: () => _renameBanner(_banners[index]),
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
                        onRename: () => _renameBanner(_banners[index]),
                      ),
                ),
      ),
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// BANNER SLIDER  (auto-play, same behaviour across sources)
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
                      ClipRect(
                        child: ImageFiltered(
                          imageFilter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
                          child: _BannerImage(item: b, fit: BoxFit.cover),
                        ),
                      ),
                      Container(color: Colors.black.withOpacity(0.18)),
                      _BannerImage(item: b, fit: BoxFit.contain),
                      Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [Color(0x73000000), Colors.transparent],
                          ),
                        ),
                      ),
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
                                      b.isVelon
                                          ? const Color(0xE6FEF3C7)
                                          : b.isSpu
                                          ? const Color(0xE6DBEAFE)
                                          : const Color(0xE6FCE7F3),
                                  textColor:
                                      b.isVelon
                                          ? const Color(0xFF92400E)
                                          : b.isSpu
                                          ? const Color(0xFF1D4ED8)
                                          : const Color(0xFFBE185D),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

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
  final VoidCallback onRename;

  const _BannerCard({
    super.key,
    required this.banner,
    required this.index,
    required this.reorderable,
    required this.onTap,
    required this.onPreview,
    required this.onDelete,
    required this.onDownload,
    required this.onRename,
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
              // ── Thumbnail — tap to preview ────────────────────────────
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
                                  banner.isVelon
                                      ? const Color(0xD9F59E0B)
                                      : banner.priority != null
                                      ? Colors.black54
                                      : const Color(0xD9F59E0B),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              banner.isVelon ? 'VELON' : banner.priorityLabel,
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

              // ── Name + badges — tap to edit (Hyviun) / preview (Velon) ──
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
                                    banner.isVelon
                                        ? const Color(0xE6FEF3C7)
                                        : banner.isSpu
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
                                      banner.isVelon
                                          ? const Color(0xFF92400E)
                                          : banner.isSpu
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

              // ── Actions ────────────────────────────────────────────────
              _IconActionButton(
                icon: Icons.edit_rounded,
                color: _kWarning,
                tooltip: 'Rename',
                onTap: onRename,
              ),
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
// BANNER IMAGE WIDGET (source-aware URL, graceful fallback on error)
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
  late String _cacheKey;

  @override
  void initState() {
    super.initState();
    _rebuild();
    _primeByteCache();
  }

  @override
  void didUpdateWidget(_BannerImage old) {
    super.didUpdateWidget(old);
    if (old.item.name != widget.item.name ||
        old.item.type != widget.item.type) {
      _failed = false;
      _rebuild();
      _primeByteCache();
    }
  }

  void _rebuild() {
    _url = widget.item.imageUrl;
    _cacheKey = _cacheKeyFor(widget.item);
  }

  Future<void> _primeByteCache() async {
    if (_bannerByteCache.containsKey(_cacheKey)) return;
    try {
      final response = await http.get(Uri.parse(_url));
      if (response.statusCode == 200) {
        _bannerByteCache[_cacheKey] = response.bodyBytes;
      }
    } catch (_) {
      // Ignore — download will fall back to fetching on demand.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return _placeholder();

    debugPrint('🖼️ Banner image → $_url');

    return Image.network(
      _url,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      errorBuilder: (_, error, stack) {
        debugPrint('❌ Banner image failed → $_url | $error');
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
// BANNER PRODUCT EDITOR (Hyviun only — untouched from before)
// ─────────────────────────────────────────────────────────────────────────────

class _BannerProductEditor extends StatefulWidget {
  final Map<String, dynamic> product;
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
