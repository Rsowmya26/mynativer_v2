// lib/screens/combo/edit_combo_screen.dart

import 'dart:ui';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/api_service.dart';
import 'combo_listing_screen.dart';
import 'add_combo_screen.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────
const Color _cBg = Color(0xFFF5F7FA);
const Color _cWhite = Color(0xFFFFFFFF);
const Color _cCard = Color(0xFFFFFFFF);
const Color _cBorder = Color(0xFFE8ECF2);
const Color _cInk = Color(0xFF0F1724);
const Color _cSub = Color(0xFF7A849A);
const Color _cPrimary = Color(0xFF4F46E5);
const Color _cSuccess = Color(0xFF10B981);
const Color _cDanger = Color(0xFFEF4444);
const Color _cWarning = Color(0xFFF59E0B);
const Color _cInfo = Color(0xFF3B82F6);
const Color _cGrayLight = Color(0xFFE5E7EB);
const double _cRadius = 12.0;

class _ProductDiffResult {
  final ComboProductDetail merged;
  final Map<String, dynamic> changed;
  _ProductDiffResult(this.merged, this.changed);
}

// ─────────────────────────────────────────────────────────────────────────────
// EDIT COMBO SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class EditComboScreen extends StatefulWidget {
  final Combo combo;
  final bool isAdmin;

  const EditComboScreen({super.key, required this.combo, this.isAdmin = true});

  @override
  State<EditComboScreen> createState() => _EditComboScreenState();
}

class _EditComboScreenState extends State<EditComboScreen>
    with SingleTickerProviderStateMixin {
  final _api = ApiService();
  final _formKey = GlobalKey<FormState>();
  late final TabController _tabController;

  // ── Form Controllers ──────────────────────────────────────────────────────
  final _comboNameCtrl = TextEditingController();
  final _displayNameCtrl = TextEditingController();
  final _tamilNameCtrl = TextEditingController();
  final _aliasNameCtrl = TextEditingController();
  final _categorySearchCtrl = TextEditingController();
  final _marketPriceCtrl = TextEditingController();
  final _pmnPriceCtrl = TextEditingController();
  final _nativerPriceCtrl = TextEditingController();
  final _spuFromDateCtrl = TextEditingController();
  final _spuToDateCtrl = TextEditingController();
  final _maxWeightCtrl = TextEditingController();
  final _productPriceLimitCtrl = TextEditingController();
  final _bufferPriceCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();

  // ── Dropdown Data ──────────────────────────────────────────────────────────
  List<Category> _categories = [];
  List<Area> _areas = [];
  List<Unit> _units = [];
  List<QSProduct> _qsProducts = [];

  // ── Selected Values ────────────────────────────────────────────────────────
  String? _selectedCategoryId;
  String? _selectedCategoryName;
  String? _selectedAreaId;
  bool _preorder = false;
  bool _isPricingLocked = false;

  // ── Original Values for Change Detection ──────────────────────────────────
  Map<String, dynamic> _originalValues = {};

  // ── Combo Products (Tab 1 list, tap to edit like Add Combo) ───────────────
  // Local, mutable copy of widget.combo.comboIndex.productDetails so the UI
  // can reflect edits immediately without waiting on a re-fetch.
  List<ComboProductDetail> _comboProducts = [];
  // Pending per-product changes, keyed by product_id. Each value already
  // uses the update_combo API's field names (product_name, display_name,
  // tamil_name, alias_name, description, product_qty, active) and always
  // carries product_id, ready to be appended to vcon.updates on submit.
  final Map<String, Map<String, dynamic>> _productChanges = {};

  // ── Employee ──────────────────────────────────────────────────────────────
  String _employeeId = '';
  String _employeeName = '';

  // ── Loading States ────────────────────────────────────────────────────────
  bool _loading = false;
  bool _submitting = false;
  bool _loadingDropdowns = false;

  // ── Combo Icon ────────────────────────────────────────────────────────────
  // Icon is retrieved the same way the combo listing screen fetches it
  // (ComboIcon widget -> ApiService.productIconProxyUrl). Picking a new
  // image uploads it immediately via the same uploadProductIcon call, since
  // (unlike Add Combo) the combo already has a product_id here.
  bool _pickingIcon = false;
  int _iconRefreshKey = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _comboProducts = _buildComboProducts();
    _loadEmployeeProfile();
    _loadDropdownData();
    _populateForm();
    _checkDateLock();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _comboNameCtrl.dispose();
    _displayNameCtrl.dispose();
    _tamilNameCtrl.dispose();
    _aliasNameCtrl.dispose();
    _categorySearchCtrl.dispose();
    _marketPriceCtrl.dispose();
    _pmnPriceCtrl.dispose();
    _nativerPriceCtrl.dispose();
    _spuFromDateCtrl.dispose();
    _spuToDateCtrl.dispose();
    _maxWeightCtrl.dispose();
    _productPriceLimitCtrl.dispose();
    _bufferPriceCtrl.dispose();
    _descriptionCtrl.dispose();
    super.dispose();
  }

  // combo_index.product_details only carries a sparse subset of fields
  // (product_id, product_name, product_qty, unit, qs_product_id, qs_qty,
  // qs_unit) — it's just an index. The full editable fields (display_name,
  // tamil_name, alias_name, category, unit_id, qs_product_name, area,
  // description, market/pmn/nativer price, spu dates) live on the
  // top-level combo.products list instead. We keep the combo_index order
  // (row i must line up with comboIndex.maxWeightLimit[i], used elsewhere
  // in this screen) but pull the rich data in from combo.products by
  // matching product_id, so the edit modal is fully prefilled.
  List<ComboProductDetail> _buildComboProducts() {
    final index = widget.combo.comboIndex?.productDetails ?? const [];
    final richById = {for (final p in widget.combo.products) p.productId: p};

    if (index.isEmpty) {
      // No index to order by — fall back to the rich list directly.
      return List<ComboProductDetail>.from(widget.combo.products);
    }

    return index.map((sparse) => richById[sparse.productId] ?? sparse).toList();
  }

  Future<void> _loadEmployeeProfile() async {
    try {
      final p = await _api.getEmployeeProfile();
      if (mounted) {
        setState(() {
          _employeeId = p['employee_id']?.toString() ?? '';
          _employeeName = p['employee_name']?.toString() ?? 'Staff';
        });
      }
    } catch (_) {}
  }

  Future<void> _loadDropdownData() async {
    setState(() => _loadingDropdowns = true);

    try {
      // Load Categories
      final catData = await _api.callApi(
        requestTag: 'get_product_category_list',
        vcon: {},
      );
      if (catData['content']?['product_category'] is List) {
        setState(() {
          _categories =
              (catData['content']['product_category'] as List)
                  .map((e) => Category.fromJson(e))
                  .toList();
        });
      }

      // Load Areas
      final areaData = await _api.callApi(
        requestTag: 'get_areas_list',
        vcon: {},
      );
      if (areaData['content']?['areas'] is List) {
        setState(() {
          _areas =
              (areaData['content']['areas'] as List)
                  .map((e) => Area.fromJson(e))
                  .toList();
        });
      }

      // Load Units (needed by the combo-product edit modal)
      final unitData = await _api.callApi(
        requestTag: 'get_units_list',
        vcon: {},
      );
      if (unitData['content']?['units'] is List) {
        setState(() {
          _units =
              (unitData['content']['units'] as List)
                  .map((e) => Unit.fromJson(e))
                  .toList();
        });
      }

      // Load QS Products (needed by the combo-product edit modal)
      final qsData = await _api.callApi(
        requestTag: 'get_quick_store_product_list',
        vcon: {},
      );
      if (qsData['content']?['products'] is List) {
        setState(() {
          _qsProducts =
              (qsData['content']['products'] as List)
                  .map((e) => QSProduct.fromJson(e))
                  .toList();
        });
      }

      // Set selected values after dropdowns loaded
      if (mounted) {
        setState(() {
          // Find and set category
          final category = _categories.firstWhere(
            (c) => c.id == widget.combo.categoryId,
            orElse: () => Category(id: '', name: ''),
          );
          if (category.id.isNotEmpty) {
            _selectedCategoryId = category.id;
            _selectedCategoryName = category.name;
            _categorySearchCtrl.text = category.name;
          }

          // Find and set area
          if (widget.combo.areaId.isNotEmpty) {
            final area = _areas.firstWhere(
              (a) => a.id == widget.combo.areaId,
              orElse: () => Area(id: '', name: ''),
            );
            if (area.id.isNotEmpty) {
              _selectedAreaId = area.id;
            }
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load dropdown data: $e'),
            backgroundColor: _cDanger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingDropdowns = false);
    }
  }

  void _populateForm() {
    final combo = widget.combo;
    final price = combo.currentPrice;
    final index = combo.comboIndex;

    _comboNameCtrl.text = combo.comboName;
    _displayNameCtrl.text = combo.comboDisplayName;
    _tamilNameCtrl.text = combo.comboTamilName ?? '';
    _aliasNameCtrl.text = combo.comboAliasName ?? '';
    _descriptionCtrl.text = combo.description;
    _preorder = combo.preorder == 1;

    if (price != null) {
      _marketPriceCtrl.text = price.marketPrice.toString();
      _pmnPriceCtrl.text = price.pmnPrice.toString();
      _nativerPriceCtrl.text = price.nativerPrice.toString();
      _spuFromDateCtrl.text = price.fromDate;
      _spuToDateCtrl.text = price.toDate;
    }

    if (index != null) {
      _maxWeightCtrl.text = index.maxWeightLimit.join(', ');
      _productPriceLimitCtrl.text = index.productPriceLimit.toString();
      _bufferPriceCtrl.text = index.bufferPrice.toString();
    }

    // Store original values for change detection
    _originalValues = {
      'comboName': _comboNameCtrl.text,
      'displayName': _displayNameCtrl.text,
      'tamilName': _tamilNameCtrl.text,
      'aliasName': _aliasNameCtrl.text,
      'description': _descriptionCtrl.text,
      'categoryId': _selectedCategoryId ?? '',
      'areaId': _selectedAreaId ?? '',
      'marketPrice': _marketPriceCtrl.text,
      'pmnPrice': _pmnPriceCtrl.text,
      'nativerPrice': _nativerPriceCtrl.text,
      'spuFromDate': _spuFromDateCtrl.text,
      'spuToDate': _spuToDateCtrl.text,
      'maxWeight': _maxWeightCtrl.text,
      'productPriceLimit': _productPriceLimitCtrl.text,
      'bufferPrice': _bufferPriceCtrl.text,
      'preorder': _preorder ? 1 : 0,
    };
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Combo Product Edit (tap a row in "Combo Products")
  // ─────────────────────────────────────────────────────────────────────────
  // Reuses the exact same product modal as the "Add Combo" screen
  // (AddProductToComboModal, from add_combo_screen.dart) so editing an
  // existing combo's sub-products has all the same fields — category, unit,
  // QS product, QS qty auto-calc, area, description, pricing, dates — as
  // adding one. Only the fields that actually changed are queued in
  // _productChanges, keyed by product_id, and get appended to vcon.updates
  // on submit.

  // dd-MM-yyyy -> yyyy-MM-dd
  String _toApiDate(String displayDate) {
    try {
      final parsed = DateFormat('dd-MM-yyyy').parseStrict(displayDate);
      return DateFormat('yyyy-MM-dd').format(parsed);
    } catch (_) {
      return displayDate;
    }
  }

  // yyyy-MM-dd -> dd-MM-yyyy
  String _fromApiDate(String apiDate) {
    try {
      final parsed = DateFormat('yyyy-MM-dd').parseStrict(apiDate);
      return DateFormat('dd-MM-yyyy').format(parsed);
    } catch (_) {
      return apiDate;
    }
  }

  SelectedProduct _toSelectedProduct(ComboProductDetail p) {
    return SelectedProduct(
      productId: p.productId,
      productName: p.productName,
      displayName: p.displayName.isNotEmpty ? p.displayName : p.productName,
      tamilName: p.tamilName,
      aliasName: p.aliasName,
      categoryId: p.categoryId.isEmpty ? null : p.categoryId,
      categoryName: p.categoryName.isEmpty ? null : p.categoryName,
      unitId: p.unitId.isEmpty ? null : p.unitId,
      unit: p.unit.isEmpty ? null : p.unit,
      productQty: p.productQty,
      qsQty: p.qsQty,
      qsProductId: p.qsProductId.isEmpty ? null : p.qsProductId,
      qsProductName: p.qsProductName.isEmpty ? null : p.qsProductName,
      qsUnit: p.qsUnit.isEmpty ? null : p.qsUnit,
      qsUnitId: p.qsUnitId.isEmpty ? null : p.qsUnitId,
      areaId: p.areaId.isEmpty ? null : p.areaId,
      area: p.area.isEmpty ? null : p.area,
      description: p.description,
      marketPrice: p.marketPrice == 0 ? null : p.marketPrice,
      pmnPrice: p.pmnPrice == 0 ? null : p.pmnPrice,
      nativerPrice: p.nativerPrice == 0 ? null : p.nativerPrice,
      spuFromDate: p.spuFromDate.isEmpty ? null : p.spuFromDate,
      spuToDate: p.spuToDate.isEmpty ? null : p.spuToDate,
    );
  }

  // Computes the update_combo-ready diff (API field names) between the
  // original ComboProductDetail and the SelectedProduct returned by the
  // modal, and the merged ComboProductDetail to show in the list.
  _ProductDiffResult _diffProductEdit(
    ComboProductDetail original,
    SelectedProduct updated,
  ) {
    final changed = <String, dynamic>{};

    if (updated.productName != original.productName) {
      changed['product_name'] = updated.productName;
    }
    if (updated.displayName != original.displayName) {
      changed['display_name'] = updated.displayName;
    }
    if ((updated.tamilName ?? '') != original.tamilName) {
      changed['tamil_name'] = updated.tamilName ?? '';
    }
    if ((updated.aliasName ?? '') != original.aliasName) {
      changed['alias_name'] = updated.aliasName ?? '';
    }
    if ((updated.categoryId ?? '') != original.categoryId) {
      changed['category_id'] = updated.categoryId ?? '';
      changed['category_name'] = updated.categoryName ?? '';
    }
    if ((updated.unitId ?? '') != original.unitId) {
      changed['unit_id'] = updated.unitId ?? '';
      changed['unit'] = updated.unit ?? '';
    }
    if (updated.productQty != original.productQty) {
      changed['product_qty'] = updated.productQty;
    }
    if ((updated.qsProductId ?? '') != original.qsProductId) {
      changed['qs_product_id'] = updated.qsProductId ?? '';
      changed['qs_product_name'] = updated.qsProductName ?? '';
    }
    if (updated.qsQty != original.qsQty) {
      changed['qs_qty'] = updated.qsQty;
    }
    if ((updated.qsUnit ?? '') != original.qsUnit) {
      changed['qs_unit'] = updated.qsUnit ?? '';
    }
    if ((updated.areaId ?? '') != original.areaId) {
      changed['area_id'] = updated.areaId ?? '';
      changed['area'] = updated.area ?? '';
    }
    if ((updated.description ?? '') != original.description) {
      changed['description'] = updated.description ?? '';
    }
    final newMarket = updated.marketPrice ?? 0;
    if (newMarket != original.marketPrice) {
      changed['market_price'] = newMarket;
    }
    // PMN Price is intentionally hidden/uneditable in the product modal,
    // so `updated.pmnPrice` comes back null there. Fall back to the
    // original value (not 0) so an untouched PMN price is never mistaken
    // for a change and sent to the API as 0.
    final newPmn = updated.pmnPrice ?? original.pmnPrice;
    if (newPmn != original.pmnPrice) {
      changed['pmn_price'] = newPmn;
    }
    final newNativer = updated.nativerPrice ?? 0;
    if (newNativer != original.nativerPrice) {
      changed['nativer_price'] = newNativer;
    }
    final newFromDate =
        updated.spuFromDate != null && updated.spuFromDate!.isNotEmpty
            ? _toApiDate(updated.spuFromDate!)
            : '';
    if (newFromDate != original.spuFromDate) {
      changed['spu_from_date'] = newFromDate;
    }
    final newToDate =
        updated.spuToDate != null && updated.spuToDate!.isNotEmpty
            ? _toApiDate(updated.spuToDate!)
            : '';
    if (newToDate != original.spuToDate) {
      changed['spu_to_date'] = newToDate;
    }

    final merged = original.copyWith(
      productName: updated.productName,
      displayName: updated.displayName,
      tamilName: updated.tamilName ?? '',
      aliasName: updated.aliasName ?? '',
      categoryId: updated.categoryId ?? '',
      categoryName: updated.categoryName ?? '',
      unitId: updated.unitId ?? '',
      unit: updated.unit ?? '',
      productQty: updated.productQty,
      qsProductId: updated.qsProductId ?? '',
      qsProductName: updated.qsProductName ?? '',
      qsQty: updated.qsQty,
      qsUnit: updated.qsUnit ?? '',
      qsUnitId: updated.qsUnitId ?? '',
      areaId: updated.areaId ?? '',
      area: updated.area ?? '',
      description: updated.description ?? '',
      marketPrice: newMarket,
      pmnPrice: newPmn,
      nativerPrice: newNativer,
      spuFromDate: newFromDate,
      spuToDate: newToDate,
    );

    return _ProductDiffResult(merged, changed);
  }

  void _openEditComboProductModal(int index) {
    final product = _comboProducts[index];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => AddProductToComboModal(
            categories: _categories,
            units: _units,
            areas: _areas,
            qsProducts: _qsProducts,
            initialProduct: _toSelectedProduct(product),
            // While the combo is date-locked, only this product's pricing
            // fields (From/To date, Nativer Price, MRP) are locked inside
            // the modal — everything else can still be edited and saved.
            pricingLocked: _isPricingLocked,
            comboFromDate:
                _spuFromDateCtrl.text.isNotEmpty
                    ? _fromApiDate(_spuFromDateCtrl.text)
                    : null,
            comboToDate:
                _spuToDateCtrl.text.isNotEmpty
                    ? _fromApiDate(_spuToDateCtrl.text)
                    : null,
            onAdd: (updatedProduct) {
              final diff = _diffProductEdit(product, updatedProduct);
              final merged = diff.merged;
              final changedFields = diff.changed;
              setState(() {
                _comboProducts[index] = merged;
                if (changedFields.isNotEmpty) {
                  changedFields['product_id'] = product.productId;
                  final existing = _productChanges[product.productId];
                  if (existing != null) {
                    existing.addAll(changedFields);
                  } else {
                    _productChanges[product.productId] = changedFields;
                  }
                }
              });
              Navigator.pop(ctx);
            },
            onCancel: () => Navigator.pop(ctx),
          ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Combo Icon
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _pickAndUploadIcon() async {
    if (_pickingIcon) return;

    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );
    if (file == null) return;

    setState(() => _pickingIcon = true);

    try {
      final bytes = await file.readAsBytes();
      final fileName = file.name.isNotEmpty ? file.name : 'icon.jpg';

      await _api.uploadProductIcon(
        widget.combo.comboProductId,
        bytes,
        fileName,
      );

      if (mounted) {
        setState(() => _iconRefreshKey++); // forces ComboIcon to re-fetch
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Icon updated successfully!'),
            backgroundColor: _cSuccess,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to update icon: ${e.toString().replaceFirst('Exception: ', '')}',
            ),
            backgroundColor: _cDanger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _pickingIcon = false);
    }
  }

  void _checkDateLock() {
    final fromDate = _spuFromDateCtrl.text;
    final toDate = _spuToDateCtrl.text;

    if (fromDate.isEmpty || toDate.isEmpty) {
      setState(() => _isPricingLocked = false);
      return;
    }

    try {
      final today = DateTime.now();
      final from = DateTime.parse(fromDate);
      final to = DateTime.parse(toDate);

      final isAfterFrom = today.isAfter(from) || today.isAtSameMomentAs(from);
      final isBeforeTo = today.isBefore(to) || today.isAtSameMomentAs(to);

      if (isAfterFrom && isBeforeTo) {
        setState(() => _isPricingLocked = true);

        WidgetsBinding.instance.addPostFrameCallback((_) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Pricing (dates & prices) is locked. Current date is within SPU period.',
              ),
              backgroundColor: _cWarning,
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 4),
            ),
          );
        });
      } else {
        setState(() => _isPricingLocked = false);
      }
    } catch (_) {
      setState(() => _isPricingLocked = false);
    }
  }

  Map<String, dynamic> _detectChanges() {
    final changes = <String, dynamic>{};
    final current = {
      'comboName': _comboNameCtrl.text,
      'displayName': _displayNameCtrl.text,
      'tamilName': _tamilNameCtrl.text,
      'aliasName': _aliasNameCtrl.text,
      'description': _descriptionCtrl.text,
      'categoryId': _selectedCategoryId ?? '',
      'areaId': _selectedAreaId ?? '',
      'marketPrice': _marketPriceCtrl.text,
      'pmnPrice': _pmnPriceCtrl.text,
      'nativerPrice': _nativerPriceCtrl.text,
      'spuFromDate': _spuFromDateCtrl.text,
      'spuToDate': _spuToDateCtrl.text,
      'maxWeight': _maxWeightCtrl.text,
      'productPriceLimit': _productPriceLimitCtrl.text,
      'bufferPrice': _bufferPriceCtrl.text,
      'preorder': _preorder ? 1 : 0,
    };

    for (final key in current.keys) {
      if (_originalValues[key] != current[key]) {
        changes[key] = current[key];
      }
    }

    return changes;
  }

  Future<void> _submitChanges() async {
    if (!_formKey.currentState!.validate()) return;

    final changes = _detectChanges();
    if (changes.isEmpty && _productChanges.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No changes detected.'),
          backgroundColor: _cInfo,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _submitting = true);

    try {
      final updates = <Map<String, dynamic>>[];

      // Product basic update
      final basicChanges = [
        'comboName',
        'displayName',
        'tamilName',
        'aliasName',
        'description',
        'categoryId',
        'areaId',
        'preorder',
      ];
      final basicUpdate = <String, dynamic>{};
      bool hasBasicChange = false;

      for (final key in basicChanges) {
        if (changes.containsKey(key)) {
          if (key == 'comboName')
            basicUpdate['product_name'] = changes[key];
          else if (key == 'displayName')
            basicUpdate['display_name'] = changes[key];
          else if (key == 'tamilName')
            basicUpdate['tamil_name'] = changes[key];
          else if (key == 'aliasName')
            basicUpdate['alias_name'] = changes[key];
          else if (key == 'description')
            basicUpdate['description'] = changes[key];
          else if (key == 'categoryId') {
            basicUpdate['category_id'] = changes[key];
            final cat = _categories.firstWhere(
              (c) => c.id == changes[key],
              orElse: () => Category(id: '', name: ''),
            );
            basicUpdate['category_name'] = cat.name;
          } else if (key == 'areaId') {
            basicUpdate['area_id'] = changes[key];
            final area = _areas.firstWhere(
              (a) => a.id == changes[key],
              orElse: () => Area(id: '', name: ''),
            );
            basicUpdate['area'] = area.name;
          } else if (key == 'preorder') {
            basicUpdate['preorder'] = changes[key];
          }
          hasBasicChange = true;
        }
      }

      if (hasBasicChange) {
        basicUpdate['product_id'] = widget.combo.comboProductId;
        updates.add(basicUpdate);
      }

      // Combo index update
      final indexChanges = ['maxWeight', 'productPriceLimit', 'bufferPrice'];
      final indexUpdate = <String, dynamic>{};
      bool hasIndexChange = false;

      for (final key in indexChanges) {
        if (changes.containsKey(key)) {
          if (key == 'maxWeight') {
            final weights =
                (changes[key] as String)
                    .split(',')
                    .map((e) => double.tryParse(e.trim()) ?? 0)
                    .where((e) => e > 0)
                    .toList();
            indexUpdate['max_weight_limit'] = weights;
          } else if (key == 'productPriceLimit') {
            indexUpdate['product_price_limit'] =
                double.tryParse(changes[key]) ?? 0;
          } else if (key == 'bufferPrice') {
            indexUpdate['buffer_price'] = double.tryParse(changes[key]) ?? 0;
          }
          hasIndexChange = true;
        }
      }

      if (hasIndexChange) {
        indexUpdate['type_id'] =
            widget.combo.comboIndex?.comboId ?? widget.combo.comboProductId;
        updates.add(indexUpdate);
      }

      // Price update
      final priceChanges = [
        'marketPrice',
        'pmnPrice',
        'nativerPrice',
        'spuFromDate',
        'spuToDate',
      ];
      final priceUpdate = <String, dynamic>{};
      bool hasPriceChange = false;

      for (final key in priceChanges) {
        if (changes.containsKey(key)) {
          if (key == 'marketPrice')
            priceUpdate['market_price'] = double.tryParse(changes[key]) ?? 0;
          else if (key == 'pmnPrice')
            priceUpdate['pmn_price'] = double.tryParse(changes[key]) ?? 0;
          else if (key == 'nativerPrice')
            priceUpdate['nativer_price'] = double.tryParse(changes[key]) ?? 0;
          else if (key == 'spuFromDate')
            priceUpdate['spu_from_date'] = changes[key];
          else if (key == 'spuToDate')
            priceUpdate['spu_to_date'] = changes[key];
          hasPriceChange = true;
        }
      }

      if (hasPriceChange) {
        // pmn_price is never user-editable here (field intentionally
        // hidden), so it never shows up in `changes`. But update_combo's
        // price update appears to replace the whole price row, so leaving
        // pmn_price out makes the backend zero it. Always carry the
        // existing value through so it survives untouched.
        priceUpdate.putIfAbsent(
          'pmn_price',
          () => double.tryParse(_pmnPriceCtrl.text) ?? 0,
        );
        priceUpdate['product_id'] = widget.combo.comboProductId;
        priceUpdate['staff_id'] = _employeeId;
        priceUpdate['staff_name'] = _employeeName;
        updates.add(priceUpdate);
      }

      // Combo products (Combo_Product rows) — one update object per product
      // that was tapped and edited in the "Combo Products" list.
      if (_productChanges.isNotEmpty) {
        updates.addAll(_productChanges.values);
      }

      if (updates.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No valid changes to submit.'),
            backgroundColor: _cInfo,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      await _api.callApi(
        requestTag: 'update_combo',
        vcon: {'updates': updates},
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Combo updated successfully!'),
            backgroundColor: _cSuccess,
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Error: ${e.toString().replaceFirst('Exception: ', '')}',
            ),
            backgroundColor: _cDanger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _cBg,
      appBar: AppBar(
        backgroundColor: _cWhite,
        elevation: 0,
        scrolledUnderElevation: 1,
        shadowColor: _cBorder,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _cInk),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Edit Combo',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: _cInk,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          if (_isPricingLocked)
            Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _cWarning.withOpacity(0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _cWarning.withOpacity(0.3)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.lock_rounded, size: 14, color: _cWarning),
                  SizedBox(width: 4),
                  Text(
                    'Pricing Locked',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _cWarning,
                    ),
                  ),
                ],
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(58),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: AnimatedBuilder(
              animation: _tabController,
              builder: (context, _) {
                const tabLabels = ['Combo Details', 'Banner'];
                const tabIcons = [
                  Icons.inventory_2_outlined,
                  Icons.image_outlined,
                ];
                return Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF0F6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    children: List.generate(tabLabels.length, (i) {
                      final active = _tabController.index == i;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => _tabController.animateTo(i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            decoration: BoxDecoration(
                              color: active ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                              boxShadow:
                                  active
                                      ? [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.07),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                      : [],
                            ),
                            child: Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    tabIcons[i],
                                    size: 14,
                                    color: active ? _cPrimary : _cSub,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    tabLabels[i],
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight:
                                          active
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                      color: active ? _cInk : _cSub,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                );
              },
            ),
          ),
        ),
      ),
      body:
          _loadingDropdowns
              ? const Center(child: CircularProgressIndicator(color: _cPrimary))
              : TabBarView(
                controller: _tabController,
                children: [
                  _buildProductDetailsTab(),
                  ComboBannerUploadDialog(
                    combo: widget.combo,
                    embedded: true,
                    onSuccess: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Banner uploaded successfully!'),
                          backgroundColor: _cSuccess,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                  ),
                ],
              ),
    );
  }

  Widget _buildProductDetailsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Locked Warning ────────────────────────────────────────
            if (_isPricingLocked)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: _cWarning.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _cWarning.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.lock_rounded, color: _cWarning, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Pricing (From/To Date, Nativer Price, MRP) is locked because the current date falls within the SPU period. Everything else can still be edited.',
                        style: const TextStyle(fontSize: 12, color: _cInk),
                      ),
                    ),
                  ],
                ),
              ),

            // ── Basic Info Card ──────────────────────────────────────
            // Combo Name, Display Name, Category, Description — matches
            // the Add Combo screen's Basic Information card.
            _buildCard(
              title: 'Basic Information',
              icon: Icons.info_outline_rounded,
              child: Column(
                children: [
                  _buildTextField(
                    controller: _comboNameCtrl,
                    label: 'Combo Name',
                    hint: 'e.g., Breakfast Combo',
                    required: true,
                  ),
                  const SizedBox(height: 12),
                  _buildTextField(
                    controller: _displayNameCtrl,
                    label: 'Display Name',
                    hint: 'Customer facing name',
                    required: true,
                  ),
                  const SizedBox(height: 12),
                  _buildCategoryDropdown(),
                  const SizedBox(height: 12),
                  _buildTextField(
                    controller: _descriptionCtrl,
                    label: 'Description',
                    hint: 'Enter combo description',
                    maxLines: 3,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ── Pricing Card ──────────────────────────────────────────
            // From/To dates + Nativer Price, MRP — matches the Add Combo
            // screen's Pricing card. PMN Price is intentionally hidden here
            // too, matching Add Combo (kept internally, just not shown/editable).
            _buildCard(
              title: 'Pricing',
              icon: Icons.price_change_rounded,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _buildDateField(
                          controller: _spuFromDateCtrl,
                          label: 'From Date',
                          readOnly: _isPricingLocked,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildDateField(
                          controller: _spuToDateCtrl,
                          label: 'To Date',
                          readOnly: _isPricingLocked,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildPriceField(
                          controller: _nativerPriceCtrl,
                          label: 'Nativer Price',
                          readOnly: _isPricingLocked,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildPriceField(
                          controller: _marketPriceCtrl,
                          label: 'MRP (Strike out Price)',
                          readOnly: _isPricingLocked,
                        ),
                      ),
                    ],
                  ),
                  // PMN Price field intentionally hidden; existing value is
                  // preserved untouched since nothing writes to its controller.
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ── Advanced Settings Card ──────────────────────────────
            // Area, Max Weight Limit, Product Price Limit & Buffer Price,
            // Alias Name, Tamil Name, Preorder — matches the Add Combo
            // screen's Advanced Settings card.
            _buildCard(
              title: 'Advanced Settings',
              icon: Icons.settings_rounded,
              child: Column(
                children: [
                  _buildAreaDropdown(),
                  const SizedBox(height: 12),
                  _buildTextField(
                    controller: _maxWeightCtrl,
                    label: 'Max Weight Limit',
                    hint: 'e.g., 2.0, 1.5, 1.0',
                    helperText: 'Enter weight limits separated by commas',
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildPriceField(
                          controller: _productPriceLimitCtrl,
                          label: 'Product Price Limit',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildPriceField(
                          controller: _bufferPriceCtrl,
                          label: 'Buffer Price',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildTextField(
                    controller: _aliasNameCtrl,
                    label: 'Alias Name',
                    hint: 'Alternative name',
                  ),
                  const SizedBox(height: 12),
                  _buildTextField(
                    controller: _tamilNameCtrl,
                    label: 'Tamil Name',
                    hint: 'தமிழ் பெயர்',
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Checkbox(
                        value: _preorder,
                        onChanged:
                            (v) => setState(() => _preorder = v ?? false),
                        activeColor: _cPrimary,
                      ),
                      const Text(
                        'Pre-order',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: _cInk,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ── Products Card (tap a product to edit it) ────────────────
            _buildCard(
              title: 'Combo Products',
              icon: Icons.inventory_2_rounded,
              trailing: Text(
                '${_comboProducts.length} products',
                style: const TextStyle(
                  fontSize: 12,
                  color: _cSub,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child:
                  _comboProducts.isEmpty
                      ? Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _cBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _cBorder),
                        ),
                        child: const Center(
                          child: Text(
                            'No products in this combo',
                            style: TextStyle(color: _cSub, fontSize: 13),
                          ),
                        ),
                      )
                      : ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _comboProducts.length,
                        itemBuilder: (ctx, i) {
                          final product = _comboProducts[i];
                          final weight =
                              widget.combo.comboIndex!.maxWeightLimit.length > i
                                  ? widget.combo.comboIndex!.maxWeightLimit[i]
                                  : 0.0;
                          final edited = _productChanges.containsKey(
                            product.productId,
                          );

                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => _openEditComboProductModal(i),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: _cBg,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: edited ? _cPrimary : _cBorder,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  product.productName,
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w700,
                                                    color: _cInk,
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                              if (!product.active) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 1,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: _cDanger.withOpacity(
                                                      0.1,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          4,
                                                        ),
                                                  ),
                                                  child: const Text(
                                                    'Inactive',
                                                    style: TextStyle(
                                                      fontSize: 9,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: _cDanger,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                              if (edited) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 1,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: _cPrimary
                                                        .withOpacity(0.1),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          4,
                                                        ),
                                                  ),
                                                  child: const Text(
                                                    'Edited',
                                                    style: TextStyle(
                                                      fontSize: 9,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: _cPrimary,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          Text(
                                            'Qty: ${product.productQty} ${product.unit}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: _cSub,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _cInfo.withOpacity(0.08),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        'WL: ${weight.toStringAsFixed(1)}',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: _cInfo,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      size: 18,
                                      color: _cSub,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
            ),

            const SizedBox(height: 16),

            // ── Combo Icon Card ────────────────────────────────────────
            // Retrieved the same way the combo listing screen fetches it
            // (ComboIcon widget -> ApiService.productIconProxyUrl). Since
            // the combo already exists here, picking a new image uploads
            // it immediately instead of waiting for a create step.
            _buildCard(
              title: 'Combo Icon',
              icon: Icons.image_rounded,
              child: Row(
                children: [
                  ComboIcon(
                    key: ValueKey(_iconRefreshKey),
                    comboId: widget.combo.comboProductId,
                    width: 72,
                    height: 72,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Combo Icon',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _cInk,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Changing this uploads the new icon right away.',
                          style: TextStyle(fontSize: 11, color: _cSub),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed:
                              (!widget.isAdmin || _pickingIcon)
                                  ? null
                                  : _pickAndUploadIcon,
                          icon:
                              _pickingIcon
                                  ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : const Icon(Icons.upload_rounded, size: 16),
                          label: Text(
                            _pickingIcon ? 'Uploading...' : 'Change Icon',
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _cPrimary,
                            side: const BorderSide(color: _cPrimary),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ── Submit Button ─────────────────────────────────────────
            // SHOW UPDATE BUTTON WHEN NOT LOCKED AND ADMIN
            if (widget.isAdmin)
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submitChanges,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _cPrimary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child:
                      _submitting
                          ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                          : const Text(
                            'Update Combo',
                            style: TextStyle(
                              fontSize: 16,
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

  // ─────────────────────────────────────────────────────────────────────────
  // Build Helpers
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildCard({
    required String title,
    required IconData icon,
    Widget? trailing,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _cWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cBorder),
        boxShadow: [
          BoxShadow(
            color: _cInk.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Icon(icon, size: 18, color: _cPrimary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _cInk,
                  ),
                ),
                if (trailing != null) ...[const Spacer(), trailing],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: child,
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    String? hint,
    String? helperText,
    int maxLines = 1,
    bool required = false,
    bool readOnly = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: readOnly ? _cSub : _cInk,
              ),
            ),
            if (required) const Text(' *', style: TextStyle(color: _cDanger)),
          ],
        ),
        const SizedBox(height: 4),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
          readOnly: readOnly,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(fontSize: 12, color: _cSub),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _cBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _cBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _cPrimary, width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            helperText: helperText,
            helperStyle: const TextStyle(fontSize: 10, color: _cSub),
            filled: readOnly,
            fillColor: readOnly ? _cBg : null,
          ),
          validator:
              required && !readOnly
                  ? (v) {
                    if (v == null || v.trim().isEmpty) return 'Required';
                    return null;
                  }
                  : null,
        ),
      ],
    );
  }

  Widget _buildPriceField({
    required TextEditingController controller,
    required String label,
    bool readOnly = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: readOnly ? _cSub : _cInk,
          ),
        ),
        const SizedBox(height: 4),
        TextFormField(
          controller: controller,
          keyboardType: TextInputType.number,
          readOnly: readOnly,
          decoration: InputDecoration(
            prefixText: '₹ ',
            prefixStyle: const TextStyle(fontSize: 12, color: _cSub),
            hintText: '0.00',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _cBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _cBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _cPrimary, width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            filled: readOnly,
            fillColor: readOnly ? _cBg : null,
          ),
        ),
      ],
    );
  }

  Widget _buildDateField({
    required TextEditingController controller,
    required String label,
    bool readOnly = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: readOnly ? _cSub : _cInk,
          ),
        ),
        const SizedBox(height: 4),
        GestureDetector(
          onTap:
              readOnly
                  ? null
                  : () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: DateTime.now(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2030),
                    );
                    if (date != null) {
                      controller.text = DateFormat('yyyy-MM-dd').format(date);
                    }
                  },
          child: TextFormField(
            controller: controller,
            enabled: false,
            decoration: InputDecoration(
              hintText: 'yyyy-mm-dd',
              hintStyle: const TextStyle(fontSize: 12, color: _cSub),
              suffixIcon: Icon(
                Icons.calendar_today_rounded,
                size: 16,
                color: readOnly ? _cSub : _cSub,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _cBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _cBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _cPrimary, width: 1.5),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              filled: readOnly,
              fillColor: readOnly ? _cBg : null,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryDropdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Category *',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _cInk,
          ),
        ),
        const SizedBox(height: 4),
        DropdownButtonFormField<String>(
          value: _selectedCategoryId,
          hint: const Text(
            'Select Category',
            style: TextStyle(fontSize: 12, color: _cSub),
          ),
          decoration: InputDecoration(
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _cBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _cBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _cPrimary, width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
          ),
          items:
              _categories.map((c) {
                return DropdownMenuItem<String>(
                  value: c.id,
                  child: Text(c.name, style: const TextStyle(fontSize: 13)),
                );
              }).toList(),
          onChanged: (v) {
            setState(() {
              _selectedCategoryId = v;
              _selectedCategoryName =
                  _categories.firstWhere((c) => c.id == v).name;
            });
          },
          validator: (v) => v == null || v.isEmpty ? 'Required' : null,
        ),
      ],
    );
  }

  Widget _buildAreaDropdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Area',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _cInk,
          ),
        ),
        const SizedBox(height: 4),
        DropdownButtonFormField<String>(
          value: _selectedAreaId,
          hint: const Text(
            'Select Area (Optional)',
            style: TextStyle(fontSize: 12, color: _cSub),
          ),
          decoration: InputDecoration(
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _cBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _cBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: _cPrimary, width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
          ),
          items: [
            const DropdownMenuItem<String>(
              value: '',
              child: Text('None', style: TextStyle(fontSize: 13)),
            ),
            ..._areas.map((a) {
              return DropdownMenuItem<String>(
                value: a.id,
                child: Text(a.name, style: const TextStyle(fontSize: 13)),
              );
            }),
          ],
          onChanged: (v) => setState(() => _selectedAreaId = v),
        ),
      ],
    );
  }
}
