// lib/screens/UniversalProductCreation/EditProductFromBannerScreen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// EDIT PRODUCT FROM BANNER
//
// Entry point used when a banner card is tapped in BannerManagementScreen.
// Takes the `product` JSON block that GetBanner.php already attaches to each
// banner (same shape as GetProductWithPrice.php's per-product object), loads
// the supporting category/unit/area lists, then hands off to the exact same
// AddProductForm UI used everywhere else in the app (fullscreen edit mode,
// including its Product / Pricing / Banner tabs) — no UI is duplicated here.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../Products/AllProductScreen.dart' show Cat, Unit, Area;
import '../Products/add_product_models.dart';
import '../Products/add_product_form.dart';

const Color _kBg      = Color(0xFFF2F4FA);
const Color _kInk     = Color(0xFF111318);
const Color _kSubtext = Color(0xFF6B7280);
const Color _kPrimary = Color(0xFF3B6FFF);
const Color _kDanger  = Color(0xFFEF4444);

class EditProductFromBannerScreen extends StatefulWidget {
  /// The `product` map exactly as returned inside GetBanner.php's
  /// `banners[].product` (product_id, display_name, spu_price / offer_price, …).
  final Map<String, dynamic> product;

  /// Called after a successful save so the caller (banner list) can refresh.
  final VoidCallback? onSuccess;

  const EditProductFromBannerScreen({
    super.key,
    required this.product,
    this.onSuccess,
  });

  @override
  State<EditProductFromBannerScreen> createState() =>
      _EditProductFromBannerScreenState();
}

class _EditProductFromBannerScreenState
    extends State<EditProductFromBannerScreen> {
  final _api = ApiService();

  bool _loading = true;
  String? _loadError;

  List<Cat>  _categories = [];
  List<Unit> _units      = [];
  List<Area> _areas      = [];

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
      _loading   = true;
      _loadError = null;
    });

    try {
      await Future.wait([
        _loadCategories(),
        _loadUnits(),
        _loadAreas(),
      ]);

      if (!mounted) return;

      if (_units.isEmpty || _areas.isEmpty) {
        setState(() {
          _loadError = 'Could not load units/areas. Check your connection and try again.';
          _loading   = false;
        });
        return;
      }

      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString();
        _loading   = false;
      });
    }
  }

  Future<void> _loadCategories() async {
    final data = await _api.callApi(requestTag: 'get_product_category_list', vcon: {});
    if (data['content']?['product_category'] is List) {
      _categories = (data['content']['product_category'] as List)
          .map((e) => Cat.fromJson(e))
          .toList();
    }
  }

  Future<void> _loadUnits() async {
    final data = await _api.callApi(requestTag: 'get_units_list', vcon: {});
    if (data['content']?['units'] is List) {
      _units = (data['content']['units'] as List)
          .map((e) => Unit.fromJson(e))
          .toList();
    }
  }

  Future<void> _loadAreas() async {
    final data = await _api.callApi(requestTag: 'get_areas_list', vcon: {});
    if (data['content']?['areas'] is List) {
      _areas = (data['content']['areas'] as List)
          .map((e) => Area.fromJson(e))
          .toList();
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Build the models AddProductForm expects, straight from the banner's
  // product JSON — its field names already line up with ExistingProduct.fromJson.
  // ─────────────────────────────────────────────────────────────────────────
  QSProduct _buildQsProduct(Map<String, dynamic> p) {
    final qsId   = p['qs_product_id']?.toString() ?? '';
    final qsName = p['qs_product_name']?.toString() ?? '';
    return QSProduct(
      id:           qsId.isNotEmpty ? qsId : (p['product_id']?.toString() ?? ''),
      name:         qsName.isNotEmpty ? qsName : (p['product_name']?.toString() ?? ''),
      displayName:  p['display_name']?.toString() ?? '',
      categoryId:   p['category_id']?.toString() ?? '',
      categoryName: p['category_name']?.toString() ?? '',
      unitId:       p['unit_id']?.toString() ?? '',
      unit:         p['unit']?.toString() ?? '',
      description:  p['description']?.toString(),
      tamilName:    p['tamil_name']?.toString(),
      aliasName:    p['alias_name']?.toString(),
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
                const Icon(Icons.error_outline_rounded, color: _kDanger, size: 48),
                const SizedBox(height: 16),
                const Text(
                  'Failed to load product editor',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _kInk),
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
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Everything loaded — hand off to the exact same edit UI used app-wide.
    return AddProductForm(
      qsProduct:       _buildQsProduct(widget.product),
      existingProduct: ExistingProduct.fromJson(widget.product),
      categories:      _categories,
      units:           _units,
      areas:           _areas,
      mode:            'fullscreen',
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