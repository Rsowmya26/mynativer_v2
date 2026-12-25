// lib/screens/AddProductScreen.dart
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import 'AllProductScreen.dart';
import 'add_product_models.dart';
import 'add_product_form.dart';

// ─── Design tokens ──────────────────────────────────────────────────────────────
const Color _aBg = Color(0xFFF5F6FA);
const Color _aWhite = Color(0xFFFFFFFF);
const Color _aBorder = Color(0xFFE8ECF2);
const Color _aInk = Color(0xFF0F1724);
const Color _aSub = Color(0xFF7A849A);
const Color _aPrimary = Color(0xFF2563EB);
const Color _aSuccess = Color(0xFF10B981);
const Color _aDanger = Color(0xFFEF4444);
const Color _aWarning = Color(0xFFF59E0B);
const Color _aInfo = Color(0xFF3B82F6);
const Color _aGray = Color(0xFF6B7280);
const Color _aGrayLight = Color(0xFFE5E7EB);
const double _aRadius = 12.0;

class AddProductScreen extends StatefulWidget {
  final List<Cat> categories;
  final List<Unit> units;
  final List<Area> areas;
  final VoidCallback onProductAdded;

  /// Only admins can use the active/inactive switch on the product cards
  /// (same rule as the main product list). Defaults to true so existing
  /// callers keep today's behaviour; pass `isAdmin: widget.isAdmin` from
  /// AllProductsScreen to match the main list exactly.
  final bool isAdmin;

  /// Logged-in employee, passed on to the product form.
  final Map<String, dynamic>? employee;

  const AddProductScreen({
    this.employee,
    super.key,
    required this.categories,
    required this.units,
    required this.areas,
    required this.onProductAdded,
    this.isAdmin = true,
  });

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _api = ApiService();

  // ── Step 1: QS Product List ────────────────────────────────────────────
  List<QSProduct> _qsProducts = [];
  bool _loadingQS = false;
  String? _qsError;
  final _qsSearchCtrl = TextEditingController();
  final _qsSearchFocus = FocusNode();
  bool _qsDropdownOpen = false;

  // ── Selected QS Product ─────────────────────────────────────────────────
  QSProduct? _selectedQSProduct;

  // ── Step 2: Existing products ──────────────────────────────────────────
  // Same model as the main list, so the cards / info page are identical.
  List<ListProduct> _existingProducts = [];
  bool _loadingExisting = false;

  // ── Quick action categories ─────────────────────────────────────────────
  static const List<Map<String, String>> _quickActionCategories = [
    {'id': 'PCID_00006', 'label': 'Fruits'},
    {'id': 'PCID_00004', 'label': 'Oils'},
    {'id': 'PCID_00005', 'label': 'Dry Fruits and Nuts'},
    {'id': 'PCID_00002', 'label': 'Vegetables'},
    {'id': 'PCID_00003', 'label': 'Pulses and Spices'},
  ];

  static const Map<String, _CatVisual> _categoryVisuals = {
    'PCID_00006': _CatVisual(Icons.eco_rounded, Color(0xFFEC4899)),
    'PCID_00004': _CatVisual(Icons.opacity_rounded, Color(0xFFF59E0B)),
    'PCID_00005': _CatVisual(Icons.grain_rounded, Color(0xFFA16207)),
    'PCID_00002': _CatVisual(Icons.grass_rounded, Color(0xFF16A34A)),
    'PCID_00003': _CatVisual(Icons.scatter_plot_rounded, Color(0xFFEA580C)),
  };
  static const _CatVisual _defaultCatVisual = _CatVisual(
    Icons.storefront_rounded,
    _aPrimary,
  );

  static const double _quickActionGap = 10.0;
  static const double _quickActionCardHeight = 90.0;

  @override
  void initState() {
    super.initState();
    _loadQSProducts();
  }

  @override
  void dispose() {
    _qsSearchCtrl.dispose();
    _qsSearchFocus.dispose();
    super.dispose();
  }

  // ─── API: Load QS Products ──────────────────────────────────────────────
  Future<void> _loadQSProducts() async {
    setState(() {
      _loadingQS = true;
      _qsError = null;
    });
    try {
      final data = await _api.callApi(
        requestTag: 'get_quick_store_product_list',
        vcon: {'status_filter': 'all'},
      );
      if (data['content'] != null && data['content']['error'] != true) {
        final list =
            (data['content']['products'] as List? ?? [])
                .map((e) => QSProduct.fromJson(e as Map<String, dynamic>))
                .toList();
        if (mounted) setState(() => _qsProducts = list);
      } else {
        throw Exception(data['content']?['message'] ?? 'Failed to load');
      }
    } catch (e) {
      if (mounted) setState(() => _qsError = e.toString());
    } finally {
      if (mounted) setState(() => _loadingQS = false);
    }
  }

  // ─── API: Load Existing Products ────────────────────────────────────────
  Future<void> _loadExistingProducts(
    String qsProductId, {
    bool silent = false,
  }) async {
    setState(() {
      _loadingExisting = true;
      if (!silent) _existingProducts = [];
    });
    try {
      final data = await _api.callApi(
        requestTag: 'get_product_with_price',
        vcon: {'qs_product_id': qsProductId, 'page': 1, 'per_page': 100},
      );
      if (data['content'] != null && data['content']['error'] != true) {
        final list =
            (data['content']['products'] as List? ?? [])
                .map(
                  (e) =>
                      ListProduct.fromJson(Map<String, dynamic>.from(e as Map)),
                )
                .toList();
        if (mounted) setState(() => _existingProducts = list);
      }
    } catch (e) {
      // Silent fail
    } finally {
      if (mounted) setState(() => _loadingExisting = false);
    }
  }

  // ─── Select QS Product ──────────────────────────────────────────────────
  void _selectQSProduct(QSProduct product) {
    _qsSearchCtrl.text = product.name;
    _qsSearchFocus.unfocus();
    setState(() {
      _selectedQSProduct = product;
      _qsDropdownOpen = false;
    });
    _loadExistingProducts(product.id);
  }

  void _clearQSSelection() {
    setState(() {
      _selectedQSProduct = null;
      _existingProducts = [];
      _qsSearchCtrl.clear();
      _qsDropdownOpen = true;
    });
    _qsSearchFocus.requestFocus();
  }

  void _showAddForm() {
    if (_selectedQSProduct == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a master product first'),
          backgroundColor: _aWarning,
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (ctx) => AddProductForm(
              employee: widget.employee,
              qsProduct: _selectedQSProduct,
              existingProduct: null,
              categories: widget.categories,
              units: widget.units,
              areas: widget.areas,
              mode: 'fullscreen',
              onSuccess: () {
                widget.onProductAdded();
                if (_selectedQSProduct != null) {
                  setState(() {});
                  _loadExistingProducts(_selectedQSProduct!.id, silent: true);
                }
                Navigator.of(ctx).pop();
              },
              onCancel: () => Navigator.of(ctx).pop(),
            ),
      ),
    );
  }

  // ─── Product details (get_product_details) ────────────────────────────────
  // The listing (get_product_with_price) only carries what the cards need.
  // Info page and Edit load the FULL product from get_product_details —
  // exactly like the main product list.
  bool _openingDetails = false; // blocks double-taps while a fetch is running

  Future<ListProduct?> _fetchProductDetails(String productId) async {
    if (_openingDetails) return null;
    _openingDetails = true;
    showDialog(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder:
          (_) => const PopScope(
            canPop: false,
            child: Center(child: CircularProgressIndicator(color: _aPrimary)),
          ),
    );
    ListProduct? result;
    String? error;
    try {
      final data = await _api.callApi(
        requestTag: 'get_product_details',
        vcon: {'product_id': productId},
      );
      final content = data['content'];
      if (content != null &&
          content['error'] != true &&
          content['product'] is Map) {
        result = ListProduct.fromJson(
          Map<String, dynamic>.from(content['product'] as Map),
        );
      } else {
        error = content?['message']?.toString() ?? 'Failed to load product';
      }
    } catch (e) {
      error = 'Error: $e';
    } finally {
      _openingDetails = false;
      if (mounted) Navigator.of(context, rootNavigator: true).pop(); // loader
    }
    if (result == null && error != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(error),
            backgroundColor: _aDanger,
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
    return result;
  }

  // ─── Open Edit Form (Full Screen) ──────────────────────────────────────────
  Future<void> _openEditProduct(ListProduct listed) async {
    final product = await _fetchProductDetails(listed.productId);
    if (product == null || !mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => AddProductForm(
              onPriceChanged: () {
                widget.onProductAdded();
                if (_selectedQSProduct != null) {
                  _loadExistingProducts(_selectedQSProduct!.id, silent: true);
                }
              },
              employee: widget.employee,
              qsProduct: _selectedQSProduct ?? listProductToQS(product),
              existingProduct: listProductToExisting(product),
              categories: widget.categories,
              units: widget.units,
              areas: widget.areas,
              mode: 'fullscreen',
              onSuccess: () {
                widget.onProductAdded();
                if (_selectedQSProduct != null) {
                  _loadExistingProducts(_selectedQSProduct!.id, silent: true);
                }
                Navigator.pop(context);
              },
              onCancel: () => Navigator.pop(context),
            ),
      ),
    );
  }

  // ─── Info page (Price Details · Product Info) ─────────────────────────────
  Future<void> _openDetails(BuildContext context, ListProduct listed) async {
    final product = await _fetchProductDetails(listed.productId);
    if (product == null || !context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => ProductDetailsPage(
              product: product,
              api: _api,
              onViewIcon: () => _openIconPreview(context, product),
            ),
      ),
    );
  }

  void _openIconPreview(BuildContext context, ListProduct product) {
    showDialog(
      context: context,
      builder:
          (_) => ProductIconPreviewDialog(
            productId: product.productId,
            productName: product.productName,
            imageFiles: product.imageFiles,
            onChanged: () {
              widget.onProductAdded();
              if (_selectedQSProduct != null) {
                _loadExistingProducts(_selectedQSProduct!.id, silent: true);
              }
            },
          ),
    );
  }

  // ─── Toggle Active (admin-only via UI gate in ProductListCard) ────────────
  Future<void> _toggleActive(ListProduct p, bool newActive) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(newActive ? 'Enable Product?' : 'Disable Product?'),
            content: Text(
              '${newActive ? "Enable" : "Disable"} "${p.productName}"?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: newActive ? _aSuccess : _aDanger,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => Navigator.pop(context, true),
                child: Text(newActive ? 'Enable' : 'Disable'),
              ),
            ],
          ),
    );
    if (confirm != true || !mounted) return;

    try {
      final data = await _api.callApi(
        requestTag: 'enable_disable_product',
        vcon: {'product_id': p.productId, 'active': newActive ? 1 : 0},
      );
      if (data['content'] != null && data['content']['error'] != true) {
        if (_selectedQSProduct != null) {
          _loadExistingProducts(_selectedQSProduct!.id, silent: true);
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data['content']?['message'] ?? 'Failed to update'),
              backgroundColor: _aDanger,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: _aDanger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // ─── Quick Actions Helpers ─────────────────────────────────────────────
  List<QSProduct> _recentProductsInCategory(
    String categoryId, {
    int limit = 5,
  }) {
    final inCategory =
        _qsProducts.where((p) => p.categoryId == categoryId).toList();
    if (inCategory.isEmpty) return [];

    final withDates =
        inCategory.where((p) => p.createdAt != null).toList()
          ..sort((a, b) => b.createdAt!.compareTo(a.createdAt!));
    final withoutDates = inCategory.where((p) => p.createdAt == null).toList();

    return [...withDates, ...withoutDates].take(limit).toList();
  }

  // ─── Build ──────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _aWhite,
      appBar: _buildAppBar(),
      body: _buildMainScreen(),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: _aWhite,
      elevation: 0,
      scrolledUnderElevation: 1,
      shadowColor: _aBorder,
      surfaceTintColor: Colors.transparent,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: _aInk),
        onPressed: () => Navigator.pop(context),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Add Product',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _aInk,
              letterSpacing: -0.3,
            ),
          ),
          if (_selectedQSProduct != null)
            Text(
              _selectedQSProduct!.name,
              style: const TextStyle(
                fontSize: 11,
                color: _aSub,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: _aBorder),
      ),
    );
  }

  // ─── Main Screen ────────────────────────────────────────────────────────
  Widget _buildMainScreen() {
    return Stack(
      children: [
        if (_qsDropdownOpen)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                setState(() => _qsDropdownOpen = false);
                _qsSearchFocus.unfocus();
              },
              child: const SizedBox.expand(),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Builder(
            builder: (context) {
              final showingSearchResults =
                  _qsDropdownOpen && _qsSearchCtrl.text.trim().isNotEmpty;
              final showingExistingSection =
                  _selectedQSProduct != null && !_qsDropdownOpen;
              const fieldHeight = 52.0;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_selectedQSProduct == null) ...[
                        SizedBox(
                          height: fieldHeight,
                          child: _buildQSProductField(),
                        ),
                      ],
                      if (showingExistingSection) ...[
                        Expanded(child: _buildExistingAndAddSection()),
                      ] else
                        Expanded(child: _buildQuickActionsSection()),
                    ],
                  ),
                  if (showingSearchResults)
                    Positioned(
                      top: fieldHeight + 6,
                      left: 0,
                      right: 0,
                      child: _buildQSDropdownList(),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  // ─── QS Product Field ──────────────────────────────────────────────────
  Widget _buildQSProductField() {
    return TextField(
      controller: _qsSearchCtrl,
      focusNode: _qsSearchFocus,
      style: const TextStyle(fontSize: 13.5),
      decoration: InputDecoration(
        hintText: 'Select the master product',
        hintStyle: const TextStyle(fontSize: 13, color: _aSub),
        prefixIcon: const Icon(Icons.search_rounded, size: 18, color: _aSub),
        suffixIcon:
            _selectedQSProduct != null
                ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 16, color: _aSub),
                  tooltip: 'Change product',
                  onPressed: _clearQSSelection,
                )
                : _qsSearchCtrl.text.isNotEmpty
                ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 16, color: _aSub),
                  onPressed: () {
                    _qsSearchCtrl.clear();
                    setState(() {});
                  },
                )
                : null,
        filled: true,
        fillColor: _aBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_aRadius),
          borderSide: const BorderSide(color: _aBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_aRadius),
          borderSide: const BorderSide(color: _aBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_aRadius),
          borderSide: const BorderSide(color: _aPrimary, width: 1.5),
        ),
      ),
      onTap: () {
        if (_selectedQSProduct != null) _qsSearchCtrl.clear();
        setState(() => _qsDropdownOpen = true);
      },
      onChanged: (_) => setState(() {}),
    );
  }

  // ─── Dropdown ───────────────────────────────────────────────────────────
  Widget _buildQSDropdownList() {
    final filtered =
        _qsProducts.where((p) {
          final query = _qsSearchCtrl.text.toLowerCase().trim();
          if (query.isEmpty) return true;
          return p.name.toLowerCase().contains(query) ||
              p.id.toLowerCase().contains(query) ||
              p.categoryName.toLowerCase().contains(query);
        }).toList();

    return Container(
      constraints: const BoxConstraints(maxHeight: 300),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(_aRadius),
        border: Border.all(color: _aBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child:
          _loadingQS
              ? const Padding(
                padding: EdgeInsets.all(20),
                child: Center(
                  child: CircularProgressIndicator(color: _aPrimary),
                ),
              )
              : _qsError != null
              ? Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      _qsError!,
                      style: const TextStyle(color: _aSub, fontSize: 12.5),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _loadQSProducts,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              )
              : filtered.isEmpty
              ? const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Contact admin for the master product creation',
                  style: TextStyle(color: _aSub, fontSize: 12.5),
                  textAlign: TextAlign.center,
                ),
              )
              : ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: filtered.length,
                separatorBuilder:
                    (_, __) => const Divider(height: 1, color: _aBorder),
                itemBuilder: (_, i) {
                  final p = filtered[i];
                  return ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 2,
                    ),
                    leading: _buildCategoryIcon(p.categoryId),
                    title: Text(
                      p.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                        color: _aInk,
                      ),
                    ),
                    subtitle: Text(
                      '${p.id}  •  ${p.categoryName}  •  ${p.unit}',
                      style: const TextStyle(fontSize: 11.5, color: _aSub),
                    ),
                    onTap: () => _selectQSProduct(p),
                  );
                },
              ),
    );
  }

  Widget _buildCategoryIcon(String categoryId) {
    final visual = _categoryVisuals[categoryId];

    if (visual == null) {
      return Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: _aPrimary.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.category_rounded, color: _aPrimary, size: 20),
      );
    }

    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: visual.color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(visual.icon, color: visual.color, size: 20),
    );
  }

  // ─── Quick Actions Section ─────────────────────────────────────────────
  Widget _buildQuickActionsSection() {
    if (_loadingQS) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.only(top: 32),
          child: CircularProgressIndicator(color: _aPrimary),
        ),
      );
    }

    final groups =
        _quickActionCategories
            .map(
              (c) => MapEntry(c['label']!, _recentProductsInCategory(c['id']!)),
            )
            .where((e) => e.value.isNotEmpty)
            .toList();

    if (groups.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.only(top: 32),
          child: Text(
            'Search for a master product above',
            style: TextStyle(color: _aSub, fontSize: 14),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.bolt_rounded, size: 15, color: _aPrimary),
              SizedBox(width: 6),
              Text(
                'RECENTLY ADDED',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: _aSub,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < groups.length; i++)
            Padding(
              padding: EdgeInsets.only(
                bottom: i == groups.length - 1 ? 28 : 10,
              ),
              child: _quickActionCategoryGroup(groups[i].key, groups[i].value),
            ),
        ],
      ),
    );
  }

  Widget _quickActionCategoryGroup(
    String categoryLabel,
    List<QSProduct> products,
  ) {
    final visual =
        _categoryVisuals[products.first.categoryId] ?? _defaultCatVisual;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: visual.color.withOpacity(0.10),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(visual.icon, size: 13, color: visual.color),
                  const SizedBox(width: 6),
                  Text(
                    categoryLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: visual.color,
                      letterSpacing: 0.1,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Container(height: 1, color: _aBorder)),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth =
                (constraints.maxWidth - (_quickActionGap * 2)) / 1.55;
            return SizedBox(
              height: _quickActionCardHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: products.length,
                separatorBuilder:
                    (_, __) => const SizedBox(width: _quickActionGap),
                itemBuilder: (_, i) {
                  return SizedBox(
                    width: cardWidth,
                    child: _quickActionProductTile(products[i]),
                  );
                },
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _quickActionProductTile(QSProduct p) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _selectQSProduct(p),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _aBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                child: SizedBox(
                  height: 34,
                  child: Text(
                    p.displayName.isNotEmpty ? p.displayName : p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    strutStyle: const StrutStyle(
                      fontSize: 13.5,
                      height: 1.25,
                      forceStrutHeight: true,
                    ),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: _aInk,
                      height: 1.25,
                    ),
                  ),
                ),
              ),
              Container(height: 1, color: _aBorder),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(
                            Icons.inventory_2_rounded,
                            size: 10,
                            color: _aInfo,
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              p.unit,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: _aInk,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(width: 1, height: 11, color: _aBorder),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 10,
                            color: _aInfo,
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              p.shelfLifeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: _aInk,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(width: 1, height: 11, color: _aBorder),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(
                            Icons.inventory_rounded,
                            size: 10,
                            color: _aInfo,
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              '${p.itemsCount} items',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: _aInk,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Existing Products ──────────────────────────────────────────────────
  Widget _buildExistingAndAddSection() {
    final selected = _selectedQSProduct!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _aPrimary.withOpacity(0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _aPrimary.withOpacity(0.2)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selected.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _aPrimary,
                      ),
                    ),
                    Text(
                      '${selected.unit}  •  ${selected.categoryName}',
                      style: const TextStyle(fontSize: 12, color: _aSub),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _clearQSSelection,
                icon: const Icon(Icons.close_rounded, color: _aPrimary),
                tooltip: 'Clear selection',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Row(
          children: [
            const Text(
              'Existing Products',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: _aInk,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: _aBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_existingProducts.length}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _aSub,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        Expanded(
          child:
              (_loadingExisting && _existingProducts.isEmpty)
                  ? const Center(
                    child: CircularProgressIndicator(color: _aPrimary),
                  )
                  : Stack(
                    children: [
                      GridView.builder(
                        padding: const EdgeInsets.only(bottom: 4),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              mainAxisExtent: 292, // same as the main list
                            ),
                        itemCount: _existingProducts.length + 1,
                        itemBuilder: (_, i) {
                          if (i == _existingProducts.length) {
                            return _addProductCard();
                          }
                          final p = _existingProducts[i];
                          return ProductListCard(
                            product: p,
                            isAdmin: widget.isAdmin,
                            onTap: () => _openEditProduct(p),
                            onIconTap: () => _openIconPreview(context, p),
                            onToggle: (v) => _toggleActive(p, v),
                            onInfoTap: () => _openDetails(context, p),
                          );
                        },
                      ),
                      if (_loadingExisting)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: LinearProgressIndicator(
                            minHeight: 3,
                            backgroundColor: _aPrimary.withOpacity(0.1),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              _aPrimary,
                            ),
                          ),
                        ),
                    ],
                  ),
        ),
      ],
    );
  }

  Widget _addProductCard() {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _showAddForm,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            color: _aPrimary.withOpacity(0.04),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _aPrimary.withOpacity(0.35), width: 1.4),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _aPrimary.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: _aPrimary,
                  size: 24,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Add Product',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _aPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Helper class for category visuals ──────────────────────────────────────
class _CatVisual {
  final IconData icon;
  final Color color;
  const _CatVisual(this.icon, this.color);
}
