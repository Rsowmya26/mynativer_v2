// lib/screens/AddProductScreen.dart
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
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
  // Same isAdmin flag pattern as SubProductsScreen — passed down from
  // whichever screen determines the logged-in user's role. Non-admins can
  // still see whether a product is active/inactive, but can't flip it.
  final bool isAdmin;

  const AddProductScreen({
    super.key,
    required this.categories,
    required this.units,
    required this.areas,
    required this.onProductAdded,
    this.isAdmin = false,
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
  List<ExistingProduct> _existingProducts = [];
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
        vcon: {},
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
                .map((e) => ExistingProduct.fromJson(e as Map<String, dynamic>))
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

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => AddProductForm(
            qsProduct: _selectedQSProduct,
            existingProduct: null,
            categories: widget.categories,
            units: widget.units,
            areas: widget.areas,
            mode: 'bottomsheet',
            isAdmin: widget.isAdmin,
            onSuccess: () {
              widget.onProductAdded();
              if (_selectedQSProduct != null) {
                // Force a rebuild with a unique timestamp to refresh images
                setState(() {
                  // This will force the entire widget tree to rebuild
                });
                _loadExistingProducts(_selectedQSProduct!.id, silent: true);
              }
              Navigator.of(ctx).pop();
            },
            onCancel: () => Navigator.of(ctx).pop(),
          ),
    );
  }

  // ─── Open Edit Form (Full Screen) ──────────────────────────────────────────
  void _openEditProduct(ExistingProduct p) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => AddProductForm(
              qsProduct: _selectedQSProduct,
              existingProduct: p,
              categories: widget.categories,
              units: widget.units,
              areas: widget.areas,
              mode: 'fullscreen',
              isAdmin: widget.isAdmin,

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

  // ─── Toggle Active ──────────────────────────────────────────────────────
  Future<void> _toggleActive(ExistingProduct p, bool newActive) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(newActive ? 'Enable Product?' : 'Disable Product?'),
            content: Text('${newActive ? "Enable" : "Disable"} "${p.name}"?'),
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
        vcon: {'product_id': p.id, 'active': newActive ? 1 : 0},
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
              _loadingExisting
                  ? const Center(
                    child: CircularProgressIndicator(color: _aPrimary),
                  )
                  : GridView.builder(
                    padding: const EdgeInsets.only(bottom: 4),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.64,
                        ),
                    itemCount: _existingProducts.length + 1,
                    itemBuilder: (_, i) {
                      if (i == _existingProducts.length)
                        return _addProductCard();
                      final p = _existingProducts[i];
                      return _existingProductCard(p);
                    },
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

  Widget _existingProductCard(ExistingProduct p) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openEditProduct(p),
      child: Container(
        width: double.infinity,
        height: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _aBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Container(
                    width: double.infinity,
                    height: double.infinity,
                    color: _aBg,
                    alignment: Alignment.center,
                    child: ProductIcon(
                      productId: p.id,
                      width: 132,
                      height: 132,
                      fit: BoxFit.cover,
                    ),
                  ),
                  if (p.priceBadgeLabel != null)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: _overlapBadge(
                        p.priceBadgeLabel!,
                        color: _aWarning,
                      ),
                    ),
                  Positioned(
                    bottom: 6,
                    right: 6,
                    child: _overlapBadge(
                      p.qtyLabel,
                      color: _aPrimary,
                      bold: true,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _priceRow(p),
                  const SizedBox(height: 4),
                  Text(
                    p.displayName.isNotEmpty ? p.displayName : p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _aInk,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    p.description.isNotEmpty
                        ? p.description
                        : 'No description added',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      color: _aSub,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
            Container(height: 1, color: _aBorder),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              color: _aBg.withOpacity(0.5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Material(
                    color: _aPrimary.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _showProductDetailsSheet(p),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(
                              Icons.remove_red_eye_outlined,
                              size: 13,
                              color: _aPrimary,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Info',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _aPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 34,
                    height: 24,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      // Non-admins still see the normal green/red colors —
                      // just can't tap it. IgnorePointer (not onChanged:
                      // null) so Switch never falls back to its faded
                      // "disabled" color scheme.
                      child: IgnorePointer(
                        ignoring: !widget.isAdmin,
                        child: Switch(
                          value: p.isActive,
                          onChanged: (v) => _toggleActive(p, v),
                          activeColor: _aSuccess,
                          activeTrackColor: _aSuccess.withOpacity(0.35),
                          inactiveThumbColor: _aDanger,
                          inactiveTrackColor: _aDanger.withOpacity(0.3),
                          // M3 otherwise paints its own outline ring on
                          // top of these colors, causing a two-tone glitch.
                          trackOutlineColor: MaterialStateProperty.all(
                            Colors.transparent,
                          ),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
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

  void _showPriceHistorySheet(ExistingProduct p) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return _PriceHistorySheet(
          api: _api,
          productId: p.id,
          productLabel: p.displayName.isNotEmpty ? p.displayName : p.name,
        );
      },
    );
  }

  Widget _overlapBadge(
    String label, {
    required Color color,
    bool bold = false,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: bold ? 8 : 7,
        vertical: bold ? 4 : 3,
      ),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: bold ? 11 : 9.5,
          fontWeight: FontWeight.w800,
          color: Colors.white,
          letterSpacing: -0.1,
        ),
      ),
    );
  }

  String _formatPrice(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  Widget _priceRow(ExistingProduct p) {
    final price = p.displayPrice;
    final strike = p.strikePrice;

    if (price == null) {
      return const Text(
        'No price',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: _aSub,
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          '₹${_formatPrice(price)}',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: _aInk,
          ),
        ),
        if (strike != null && strike > price) ...[
          const SizedBox(width: 6),
          Text(
            '₹${_formatPrice(strike)}',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _aSub,
              decoration: TextDecoration.lineThrough,
              decorationColor: _aSub,
            ),
          ),
        ],
      ],
    );
  }

  // ─── Product Details Sheet ─────────────────────────────────────────────
  void _showProductDetailsSheet(ExistingProduct p) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          minChildSize: 0.4,
          maxChildSize: 0.95,
          expand: false,
          builder: (ctx, scrollController) {
            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: _aGrayLight,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: ProductIcon(
                              productId: p.id,
                              width: 48,
                              height: 48,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.displayName.isNotEmpty
                                      ? p.displayName
                                      : p.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: _aInk,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'ID: ${p.id}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: _aSub,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.of(ctx).pop(),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: _aBg,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: _aSub,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(height: 1, color: _aBorder),
                    Expanded(
                      child: DefaultTabController(
                        length: 2,
                        child: Column(
                          children: [
                            Container(
                              color: Colors.white,
                              child: const TabBar(
                                labelColor: _aPrimary,
                                unselectedLabelColor: _aSub,
                                indicatorColor: _aPrimary,
                                indicatorWeight: 2.4,
                                labelStyle: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                                unselectedLabelStyle: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                                tabs: [
                                  Tab(text: 'Product Info'),
                                  Tab(text: 'Price Details'),
                                ],
                              ),
                            ),
                            Container(height: 1, color: _aBorder),
                            Expanded(
                              child: TabBarView(
                                children: [
                                  _buildProductInfoTab(p, ctx),
                                  _buildPriceDetailsTab(p, ctx),
                                ],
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
          },
        );
      },
    );
  }

  Widget _buildProductInfoTab(ExistingProduct p, BuildContext ctx) {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        40 + MediaQuery.of(ctx).padding.bottom + 40,
      ),
      children: [
        _detailSectionLabel('Product Info'),
        _detailCard([
          _detailRow('Product Name', p.name),
          _detailRow('Display Name', p.displayName),
          if ((p.tamilName ?? '').isNotEmpty)
            _detailRow('Tamil Name', p.tamilName!),
          if ((p.aliasName ?? '').isNotEmpty)
            _detailRow('Alias Name', p.aliasName!),
          _detailRow('Category', p.categoryName),
          _detailRow('Qty / Unit', p.qtyLabel),
          _detailRow('Type', p.type),
          _detailRow('Area', p.area.trim()),
          _detailRow(
            'Description',
            p.description.isNotEmpty ? p.description : 'No description added',
          ),
        ]),
        const SizedBox(height: 16),
        _detailSectionLabel('QS Mapping'),
        _detailCard([
          _detailRow('QS Product', p.qsProductName),
          _detailRow(
            'QS Qty / Unit',
            '${p.qsQty.toStringAsFixed(3)} ${p.qsUnit}',
          ),
        ]),
        const SizedBox(height: 16),
        _detailSectionLabel('Status'),
        _detailCard([
          _detailRow(
            'Active',
            p.isActive ? 'Yes' : 'No',
            valueColor: p.isActive ? _aSuccess : _aDanger,
            bold: true,
          ),
          _detailRow(
            'Hidden',
            p.isHidden ? 'Yes' : 'No',
            valueColor: p.isHidden ? _aWarning : _aSub,
          ),
          _detailRow('Pre-order', p.preorder ? 'Yes' : 'No'),
          if (p.createdAt != null)
            _detailRow(
              'Created At',
              DateFormat('dd MMM yyyy, hh:mm a').format(p.createdAt!),
            ),
          if (p.updatedAt != null)
            _detailRow(
              'Updated At',
              DateFormat('dd MMM yyyy, hh:mm a').format(p.updatedAt!),
            ),
        ]),
      ],
    );
  }

  Widget _buildPriceDetailsTab(ExistingProduct p, BuildContext ctx) {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        40 + MediaQuery.of(ctx).padding.bottom + 40,
      ),
      children: [
        _detailSectionLabel('Pricing'),
        if (p.offerPrice != null) ...[
          _detailSectionLabel('Offer Price'),
          _detailCard([
            _detailRow(
              'Offer Price',
              '₹${p.offerPrice!.offerPrice.toStringAsFixed(2)}',
              valueColor: _aSuccess,
              bold: true,
            ),
            _detailRow('MRP', '₹${p.offerPrice!.mrpPrice.toStringAsFixed(2)}'),
            _detailRow(
              'Discount',
              '₹${p.offerPrice!.discountPrice.toStringAsFixed(2)} (${p.offerPrice!.discountPercentage.toStringAsFixed(1)}%)',
            ),
            _detailRow(
              'Offer Period',
              '${_fmtDate(p.offerPrice!.fromDate)} → ${_fmtDate(p.offerPrice!.toDate)}',
            ),
          ]),
          const SizedBox(height: 16),
        ],
        if (p.spuPrice != null) ...[
          _detailSectionLabel('Regular Price'),
          _detailCard([
            _detailRow(
              'Nativer Price',
              '₹${p.spuPrice!.nativerPrice.toStringAsFixed(2)}',
              valueColor: _aPrimary,
              bold: true,
            ),
            _detailRow(
              'Market Price (MRP)',
              '₹${p.spuPrice!.marketPrice.toStringAsFixed(2)}',
            ),
            _detailRow(
              'Price Period',
              '${_fmtDate(p.spuPrice!.fromDate)} → ${_fmtDate(p.spuPrice!.toDate)}',
            ),
          ]),
          const SizedBox(height: 16),
        ],
        if (p.offerPrice == null && p.spuPrice == null) ...[
          _detailCard([_detailRow('Price', 'Not set', valueColor: _aSub)]),
          const SizedBox(height: 16),
        ],
        if (p.latestUnitPrice != null || p.latestPurchasePrice != null) ...[
          _detailSectionLabel('Last Purchase'),
          _detailCard([
            if (p.latestUnitPrice != null)
              _detailRow(
                'Last Purchase (Unit)',
                '₹${p.latestUnitPrice!.toStringAsFixed(2)}',
              ),
            if (p.latestPurchasePrice != null)
              _detailRow(
                'Last Purchase (Total)',
                '₹${p.latestPurchasePrice!.toStringAsFixed(2)}',
              ),
          ]),
          const SizedBox(height: 16),
        ],
        // ─── Price History Button ──────────────────────────────────────────
        GestureDetector(
          onTap: () {
            Navigator.of(ctx).pop();
            _showPriceHistorySheet(p);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: _aPrimary.withOpacity(0.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _aPrimary.withOpacity(0.25)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Icon(Icons.history_rounded, size: 16, color: _aPrimary),
                SizedBox(width: 6),
                Text(
                  'View full price history',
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
      ],
    );
  }

  Widget _detailSectionLabel(String title) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 7),
    child: Text(
      title,
      style: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: _aSub,
        letterSpacing: 0.2,
      ),
    ),
  );

  Widget _detailCard(List<Widget> rows) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(children: rows),
    );
  }

  Widget _detailRow(
    String label,
    String value, {
    Color? valueColor,
    bool bold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: _aSub,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.left,
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                color: valueColor ?? _aInk,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _fmtDate(String? raw) {
    final s = raw?.trim() ?? '';
    if (s.isEmpty) return '-';
    final parsed = DateTime.tryParse(s);
    if (parsed == null) return s;
    return DateFormat('dd MMM yyyy').format(parsed);
  }
}

// ─── Helper class for category visuals ──────────────────────────────────────
class _CatVisual {
  final IconData icon;
  final Color color;
  const _CatVisual(this.icon, this.color);
}

// ─────────────────────────────────────────────────────────────────────────────
// PRICE HISTORY SHEET
// ─────────────────────────────────────────────────────────────────────────────

class _PriceHistorySheet extends StatefulWidget {
  final ApiService api;
  final String productId;
  final String productLabel;

  const _PriceHistorySheet({
    required this.api,
    required this.productId,
    required this.productLabel,
  });

  @override
  State<_PriceHistorySheet> createState() => _PriceHistorySheetState();
}

class _PriceHistorySheetState extends State<_PriceHistorySheet> {
  bool _loading = true;
  String? _error;
  List<PurchaseHistoryEntry> _purchases = [];
  List<SpuPrice> _regular = [];
  List<OfferPrice> _deals = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.callApi(
        requestTag: 'get_product_price_history',
        vcon: {'product_id': widget.productId, 'limit': 10},
      );
      final content = data['content'];
      if (content != null && content['error'] != true) {
        final purchaseRecords =
            (content['purchase_history']?['records'] as List? ?? [])
                .map(
                  (e) =>
                      PurchaseHistoryEntry.fromJson(e as Map<String, dynamic>),
                )
                .toList();
        final spuRecords =
            (content['spu_history']?['records'] as List? ?? [])
                .map((e) => SpuPrice.fromJson(e as Map<String, dynamic>))
                .toList();
        final offerRecords =
            (content['offer_history']?['records'] as List? ?? [])
                .map((e) => OfferPrice.fromJson(e as Map<String, dynamic>))
                .toList();
        if (mounted) {
          setState(() {
            _purchases = purchaseRecords;
            _regular = spuRecords;
            _deals = offerRecords;
          });
        }
      } else {
        throw Exception(content?['message'] ?? 'Failed to load price history');
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fmtDate(String? raw) {
    final s = raw?.trim() ?? '';
    if (s.isEmpty) return '-';
    final parsed = DateTime.tryParse(s);
    if (parsed == null) return s;
    return DateFormat('dd MMM yyyy').format(parsed);
  }

  String _fmtTime12(String? raw) {
    final s = raw?.trim() ?? '';
    if (s.isEmpty) return '-';
    try {
      final parts = s.split(':');
      final h = int.parse(parts[0]);
      final m = parts.length > 1 ? int.parse(parts[1]) : 0;
      return DateFormat('hh:mm a').format(DateTime(2000, 1, 1, h, m));
    } catch (_) {
      return s;
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (ctx, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _aGrayLight,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Price History',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: _aInk,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.productLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: _aSub,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: const BoxDecoration(
                          color: _aBg,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: _aSub,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Container(height: 1, color: _aBorder),
              Expanded(
                child:
                    _loading
                        ? const Center(
                          child: CircularProgressIndicator(color: _aPrimary),
                        )
                        : _error != null
                        ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                color: _aDanger,
                              ),
                            ),
                          ),
                        )
                        : DefaultTabController(
                          length: 3,
                          child: Column(
                            children: [
                              Container(
                                color: Colors.white,
                                child: const TabBar(
                                  labelColor: _aPrimary,
                                  unselectedLabelColor: _aSub,
                                  indicatorColor: _aPrimary,
                                  indicatorWeight: 2.4,
                                  labelStyle: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  unselectedLabelStyle: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  tabs: [
                                    Tab(text: 'Purchase'),
                                    Tab(text: 'Regular'),
                                    Tab(text: 'Deal'),
                                  ],
                                ),
                              ),
                              Container(height: 1, color: _aBorder),
                              Expanded(
                                child: TabBarView(
                                  children: [
                                    _purchaseTable(),
                                    _regularTable(),
                                    _dealTable(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _emptyState(String label) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        'No $label records found',
        style: const TextStyle(
          fontSize: 13,
          color: _aSub,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
  );

  Widget _purchaseTable() {
    if (_purchases.isEmpty) return _emptyState('purchase');
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: _historyTable(
        columns: const ['Pur Date', 'Qty', 'Rate', 'Price'],
        widths: const [82, 48, 62, 70],
        rows:
            _purchases
                .map(
                  (r) => [
                    _fmtDate(r.billDate),
                    r.billQty == r.billQty.roundToDouble()
                        ? r.billQty.toStringAsFixed(0)
                        : r.billQty.toStringAsFixed(2),
                    '₹${r.billRate.toStringAsFixed(2)}',
                    '₹${r.billPrice.toStringAsFixed(2)}',
                  ],
                )
                .toList(),
      ),
    );
  }

  Widget _regularTable() {
    if (_regular.isEmpty) return _emptyState('regular price');
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: _historyTable(
        columns: const ['From Date', 'To Date', 'Nat Price', 'MRP'],
        widths: const [82, 82, 70, 62],
        rows:
            _regular
                .map(
                  (r) => [
                    _fmtDate(r.fromDate),
                    _fmtDate(r.toDate),
                    '₹${r.nativerPrice.toStringAsFixed(2)}',
                    '₹${r.marketPrice.toStringAsFixed(2)}',
                  ],
                )
                .toList(),
      ),
    );
  }

  Widget _dealTable() {
    if (_deals.isEmpty) return _emptyState('deal');
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: _historyTable(
        columns: const ['Start', 'End', 'Offer', 'MRP'],
        widths: const [78, 78, 62, 58],
        rows:
            _deals
                .map(
                  (r) => [
                    '${_fmtDate(r.fromDate)}\n${_fmtTime12(r.fromTime)}',
                    '${_fmtDate(r.toDate)}\n${_fmtTime12(r.toTime)}',
                    '₹${r.offerPrice.toStringAsFixed(2)}',
                    '₹${r.mrpPrice.toStringAsFixed(2)}',
                  ],
                )
                .toList(),
      ),
    );
  }

  Widget _historyCellText(String text, {required TextStyle style}) {
    if (!text.startsWith('₹')) {
      return Text(
        text,
        maxLines: 2,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '₹ ',
            style: style.copyWith(
              fontWeight: FontWeight.w500,
              color: style.color?.withOpacity(0.55),
            ),
          ),
          TextSpan(text: text.substring(1), style: style),
        ],
      ),
      maxLines: 2,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _historyTable({
    required List<String> columns,
    required List<double> widths,
    required List<List<String>> rows,
  }) {
    const borderWidth = 1.0;
    final rawSum = widths.fold<double>(0, (a, b) => a + b);
    final minBoxWidth = rawSum + borderWidth * 2;

    Widget buildTable(List<double> colWidths, double boxWidth) {
      return Container(
        width: boxWidth,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _aBorder, width: borderWidth),
        ),
        child: Column(
          children: [
            Container(
              color: _aBg,
              child: Row(
                children: List.generate(
                  columns.length,
                  (i) => SizedBox(
                    width: colWidths[i],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      child: Text(
                        columns[i],
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _aSub,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            for (int r = 0; r < rows.length; r++) ...[
              Container(height: 1, color: _aBorder),
              Row(
                children: List.generate(
                  rows[r].length,
                  (i) => SizedBox(
                    width: colWidths[i],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      child: _historyCellText(
                        rows[r][i],
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _aInk,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        if (available.isFinite && available >= minBoxWidth) {
          final inner = available - borderWidth * 2;
          final scale = inner / rawSum;
          final colWidths = widths.map((w) => w * scale).toList();
          return buildTable(colWidths, available);
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: buildTable(widths, minBoxWidth),
        );
      },
    );
  }
}
