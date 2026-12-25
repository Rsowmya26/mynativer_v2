// lib/screens/combo/edit_combo_screen.dart

import 'dart:ui';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/api_service.dart';
import 'combo_listing_screen.dart';
import 'add_combo_screen.dart';
import '../Products/product_icon_slots.dart';
import '../Products/png_upload_guard.dart';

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

// ─── Indian number formatting helpers ────────────────────────────────────────
// Groups digits Indian-style: 1234567 -> 12,34,567
String _indianGroup(String digits) {
  if (digits.length <= 3) return digits;
  final last3 = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '${parts.join(',')},$last3';
}

// For text fields: 1500 -> "1,500", 1500.5 -> "1,500.5", 1500.0 -> "1,500"
String _fmtPriceInput(num v) {
  var s = v.toStringAsFixed(2);
  if (s.endsWith('.00')) {
    s = s.substring(0, s.length - 3);
  } else if (s.endsWith('0')) {
    s = s.substring(0, s.length - 1);
  }
  final dot = s.indexOf('.');
  final intPart = dot == -1 ? s : s.substring(0, dot);
  final frac = dot == -1 ? '' : s.substring(dot);
  return _indianGroup(intPart) + frac;
}

// For read-only display: always 2 decimals -> "1,23,456.00"
String _fmtInr(double v) {
  final s = v.abs().toStringAsFixed(2);
  final dot = s.indexOf('.');
  return '${v < 0 ? '-' : ''}${_indianGroup(s.substring(0, dot))}${s.substring(dot)}';
}

// Accepts bool / 1 / 0 / '1' / 'true' (whatever the Combo model exposes).
bool _asFlag(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';

// Parses a price text that may contain Indian-format commas.
double? _parsePrice(String? s) =>
    double.tryParse((s ?? '').replaceAll(',', '').trim());

// Live Indian-format (lakh/crore) comma formatter for price inputs.
class _IndianPriceFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;
    final cursor = newValue.selection.baseOffset.clamp(0, raw.length);

    final intBuf = StringBuffer();
    final fracBuf = StringBuffer();
    bool dotSeen = false;
    int sigBefore = 0; // digits/dot before the cursor

    for (int i = 0; i < raw.length; i++) {
      final ch = raw[i];
      final isDigit = ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57;
      if (isDigit) {
        if (dotSeen) {
          if (fracBuf.length < 2) {
            fracBuf.write(ch);
            if (i < cursor) sigBefore++;
          }
        } else {
          intBuf.write(ch);
          if (i < cursor) sigBefore++;
        }
      } else if (ch == '.' && !dotSeen) {
        dotSeen = true;
        if (i < cursor) sigBefore++;
      }
    }

    // Strip leading zeros ("007" -> "7")
    var intPart = intBuf.toString();
    while (intPart.length > 1 && intPart.startsWith('0')) {
      intPart = intPart.substring(1);
      if (sigBefore > 0) sigBefore--;
    }
    if (intPart.isEmpty && dotSeen) {
      intPart = '0';
      sigBefore++;
    }

    final formatted =
        _indianGroup(intPart) + (dotSeen ? '.${fracBuf.toString()}' : '');

    // Put the cursor after the same number of digits as before.
    final totalSig = intPart.length + (dotSeen ? 1 + fracBuf.length : 0);
    final target = sigBefore.clamp(0, totalSig);
    int offset = 0;
    int seen = 0;
    while (offset < formatted.length && seen < target) {
      if (formatted[offset] != ',') seen++;
      offset++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}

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

  const EditComboScreen({super.key, required this.combo});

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
  int _preorder =
      0; // 0 = not selected, 1 = stock dependent, 2 = stock independent
  bool _isInternalListing = false; // Combo row only (not Combo_Product)
  bool _isAppListing = false; // Combo row only (not Combo_Product)
  bool _isPricingLocked = false;
  // Combo already has a price -> shown as read-only cards (with a delete
  // button on each), not editable. Prices deleted in this session don't count.
  final Set<String> _hiddenSpuIds = {};
  final Set<String> _busySpuIds = {};
  bool get _hasPrice =>
      ComboSpuPriceCards.pricesOf(
        widget.combo,
      ).any((p) => !_hiddenSpuIds.contains(p.spuId));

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
  bool _listingError = false; // shown after a submit with no listing chosen
  bool _loadingDropdowns = false;

  // ── Combo Icons (up to 4) ─────────────────────────────────────────────────
  // Saved icons come from the combo's `product_image` list (only those files
  // are requested). Picking an image uploads it immediately with the plain
  // product_id; when the slot already has an icon, its current name from the
  // list is sent as `product_image_name`.
  bool _pickingIcon = false;
  late List<String>? _imageFiles =
      widget.combo.imageFiles == null
          ? null
          : List<String>.of(widget.combo.imageFiles!);
  final List<Uint8List?> _noPicked = List<Uint8List?>.filled(
    kMaxProductIcons,
    null,
  );

  // ── Server-side update errors ─────────────────────────────────────────────
  // Per-product errors returned by update_combo, keyed by product_id so
  // editing that product again automatically clears its error.
  final Map<String, String> _productErrors = {};
  // Error for the combo's own name (e.g. "already exists").
  String? _comboNameError;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _comboProducts = _buildComboProducts();
    _loadEmployeeProfile();
    _loadDropdownData();
    _populateForm();
    // Product Price Limit & Buffer Price follow the Nativer Price. Attached
    // after _populateForm so loading the form doesn't trigger it.
    _nativerPriceCtrl.addListener(_onNativerChanged);
    _checkDateLock();
  }

  @override
  void dispose() {
    _nativerPriceCtrl.removeListener(_onNativerChanged);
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
    return List<ComboProductDetail>.from(widget.combo.mergedProducts);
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

  // ─────────────────────────────────────────────────────────────────────────
  // Delete a saved price (same call the product edit form uses:
  // update_product_listing { spu_id, hide: true })
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _hideSavedPrice(String spuId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Delete this price?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Delete', style: TextStyle(color: _cDanger)),
              ),
            ],
          ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _busySpuIds.add(spuId));
    var ok = false;
    String message;
    try {
      final data = await _api.callApi(
        requestTag: 'update_product_listing',
        vcon: {'spu_id': spuId, 'hide': true},
      );
      final c = data['content'] is Map ? data['content'] : data;
      ok = c['error'] != true;
      message = c['message']?.toString() ?? '';
      if (message.isEmpty) {
        message = ok ? 'Price deleted' : 'Could not delete the price';
      }
    } catch (e) {
      message = 'Could not delete the price: ${e.toString().replaceFirst('Exception: ', '')}';
    }
    if (!mounted) return;

    setState(() {
      _busySpuIds.remove(spuId);
      if (ok) {
        _hiddenSpuIds.add(spuId);
        // No saved price left → back to the editable Pricing card, empty.
        if (!_hasPrice) _clearPricingFields();
      }
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: ok ? _cSuccess : _cDanger,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  /// All saved prices were deleted: empty the pricing fields that were filled
  /// from the old price, and treat that empty state as the "original" so it
  /// isn't sent as a change on Save.
  void _clearPricingFields() {
    _marketPriceCtrl.clear();
    _pmnPriceCtrl.clear();
    _nativerPriceCtrl.clear(); // also clears price limit / buffer (listener)
    _spuFromDateCtrl.clear();
    _spuToDateCtrl.clear();
    _productPriceLimitCtrl.clear();
    _bufferPriceCtrl.clear();
    _isPricingLocked = false;
    _isInternalListing = true; // default
    _isAppListing = false;
    _listingError = false;
    _originalValues.addAll({
      'marketPrice': '',
      'pmnPrice': '',
      'nativerPrice': '',
      'spuFromDate': '',
      'spuToDate': '',
      'productPriceLimit': '',
      'bufferPrice': '',
      'internalListing': 1,
      'appListing': 0,
    });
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
    _preorder =
        (combo.preorder == 1 || combo.preorder == 2) ? combo.preorder : 0;
    _isInternalListing = _asFlag(combo.isInternalListing);
    _isAppListing = _asFlag(combo.isAppListing);
    // No price yet (editable Pricing card) and nothing chosen → Internal
    // Listing is selected by default.
    if (!_hasPrice && !_isInternalListing && !_isAppListing) {
      _isInternalListing = true;
    }

    if (price != null) {
      _marketPriceCtrl.text = _fmtPriceInput(price.marketPrice);
      _pmnPriceCtrl.text = price.pmnPrice.toString();
      _nativerPriceCtrl.text = _fmtPriceInput(price.nativerPrice);
      // Show dates as dd-MM-yyyy (same as Add Combo); converted back to
      // yyyy-MM-dd only when sent to the API.
      _spuFromDateCtrl.text = _fromApiDate(price.fromDate);
      _spuToDateCtrl.text = _fromApiDate(price.toDate);
    }

    if (index != null) {
      _maxWeightCtrl.text = index.maxWeightLimit.join(', ');
      _productPriceLimitCtrl.text = _fmtPriceInput(index.productPriceLimit);
      _bufferPriceCtrl.text = _fmtPriceInput(index.bufferPrice);
    }

    // Remember what is currently stored, then show the auto-calculated
    // values (85% / 5% of Nativer Price). If they differ from what is stored
    // they count as a change and get saved with the next update.
    final storedPriceLimit = _productPriceLimitCtrl.text;
    final storedBuffer = _bufferPriceCtrl.text;
    _recalcDerivedPrices();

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
      'productPriceLimit': storedPriceLimit,
      'bufferPrice': storedBuffer,
      'preorder': _preorder,
      'internalListing': _isInternalListing ? 1 : 0,
      'appListing': _isAppListing ? 1 : 0,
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
      final trimmed = apiDate.trim();
      final datePart = trimmed.length > 10 ? trimmed.substring(0, 10) : trimmed;
      final parsed = DateFormat('yyyy-MM-dd').parseStrict(datePart);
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
      spuFromDate: p.spuFromDate.isEmpty ? null : _fromApiDate(p.spuFromDate),
      spuToDate: p.spuToDate.isEmpty ? null : _fromApiDate(p.spuToDate),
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
    // get_combo_details returns children with `current_price: null` /
    // `spu_prices: []` when they have no price row of their own (the price
    // lives on the combo). The modal then shows blank prices and dates. Only treat the price
    // block as changed if the child already had a price, or the user actually
    // typed one - otherwise an untouched child would be sent with 0 prices
    // and empty dates, creating an unwanted price row.
    final newMarket = updated.marketPrice ?? 0;
    final newNativer = updated.nativerPrice ?? 0;
    final priceRelevant =
        original.hasCurrentPrice || newMarket != 0 || newNativer != 0;
    final newPmn = updated.pmnPrice ?? original.pmnPrice;
    final newFromDate =
        updated.spuFromDate != null && updated.spuFromDate!.isNotEmpty
            ? _toApiDate(updated.spuFromDate!)
            : '';
    final newToDate =
        updated.spuToDate != null && updated.spuToDate!.isNotEmpty
            ? _toApiDate(updated.spuToDate!)
            : '';

    if (priceRelevant) {
      if (newMarket != original.marketPrice) {
        changed['market_price'] = newMarket;
      }
      // PMN Price is hidden in the modal; fall back to the original so an
      // untouched value is never sent as 0.
      if (newPmn != original.pmnPrice) {
        changed['pmn_price'] = newPmn;
      }
      if (newNativer != original.nativerPrice) {
        changed['nativer_price'] = newNativer;
      }
      if (newFromDate != _toApiDate(_fromApiDate(original.spuFromDate))) {
        changed['spu_from_date'] = newFromDate;
      }
      if (newToDate != _toApiDate(_fromApiDate(original.spuToDate))) {
        changed['spu_to_date'] = newToDate;
      }
      // A child getting its first price needs the full set in one update.
      if (!original.hasCurrentPrice &&
          (changed.containsKey('market_price') ||
              changed.containsKey('nativer_price'))) {
        changed['market_price'] = newMarket;
        changed['nativer_price'] = newNativer;
        changed['spu_from_date'] = newFromDate;
        changed['spu_to_date'] = newToDate;
      }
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
      marketPrice: priceRelevant ? newMarket : original.marketPrice,
      pmnPrice: newPmn,
      nativerPrice: priceRelevant ? newNativer : original.nativerPrice,
      spuFromDate: priceRelevant ? newFromDate : original.spuFromDate,
      spuToDate: priceRelevant ? newToDate : original.spuToDate,
    );

    return _ProductDiffResult(merged, changed);
  }

  Widget _productPriceChip(String label, double value, Color color) {
    final txt =
        value == value.roundToDouble()
            ? value.toStringAsFixed(0)
            : value.toStringAsFixed(2);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Text(
        '$label ₹$txt',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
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
            // The combo's date lock applies only to a child that has its
            // own current price. An unpriced child has nothing to lock.
            pricingLocked: _isPricingLocked && product.hasCurrentPrice,
            // The child shows only its own values, so the combo's dates are
            // not passed in (blank when the child has none).
            comboFromDate: null,
            comboToDate: null,
            onAdd: (updatedProduct) {
              final diff = _diffProductEdit(product, updatedProduct);
              final merged = diff.merged;
              final changedFields = diff.changed;
              setState(() {
                _productErrors.remove(product.productId);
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

  Future<void> _pickAndUploadIcon(int slot) async {
    if (_pickingIcon) return;

    final picker = ImagePicker();
    // No imageQuality here: it would re-encode the PNG as a JPEG.
    final XFile? file = await picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;

    final bytes = await file.readAsBytes();
    final err = validatePngUpload(fileName: file.name, bytes: bytes);
    if (err != null) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(err),
              backgroundColor: _cDanger,
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
      return;
    }

    setState(() => _pickingIcon = true);

    try {
      final id = widget.combo.apiProductId;
      await _api.uploadProductIcon(
        id, // plain product id only
        bytes,
        file.name, // original file name; backend handles the number
        // slot already has an icon -> send its current name from the list
        productImageName: existingIconName(_imageFiles, id, slot),
      );
      markProductIconsChanged();
      ComboIcon.refresh(id);

      if (mounted) {
        setState(() => _imageFiles = withUploadedIcon(_imageFiles, id, slot));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Icon $slot updated successfully!'),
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
      final from = DateFormat('dd-MM-yyyy').parseStrict(fromDate);
      final to = DateFormat('dd-MM-yyyy').parseStrict(toDate);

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

  // ── Auto-calculated prices ────────────────────────────────────────────────
  // Product Price Limit = 85% of Nativer Price, Buffer Price = 5% of it.
  // Both fields are read-only and always derived from the Nativer Price.
  static const double _priceLimitPercent = 0.85;
  static const double _bufferPercent = 0.05;

  void _onNativerChanged() => _recalcDerivedPrices(clearIfEmpty: true);

  void _recalcDerivedPrices({bool clearIfEmpty = false}) {
    final nativer = _parsePrice(_nativerPriceCtrl.text);
    if (nativer == null || nativer <= 0) {
      // On first load keep whatever is stored; when the user empties the
      // Nativer Price field, clear the derived fields too.
      if (clearIfEmpty) {
        _productPriceLimitCtrl.clear();
        _bufferPriceCtrl.clear();
      }
      return;
    }
    _productPriceLimitCtrl.text = _fmtPriceInput(nativer * _priceLimitPercent);
    _bufferPriceCtrl.text = _fmtPriceInput(nativer * _bufferPercent);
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
      'preorder': _preorder,
      'internalListing': _isInternalListing ? 1 : 0,
      'appListing': _isAppListing ? 1 : 0,
    };

    for (final key in current.keys) {
      if (_originalValues[key] != current[key]) {
        changes[key] = current[key];
      }
    }

    return changes;
  }

  Future<void> _submitChanges() async {
    if (!_formKey.currentState!.validate()) {
      _showError('Please fill all required fields');
      return;
    }

    if (_comboNameCtrl.text.trim().isEmpty ||
        _displayNameCtrl.text.trim().isEmpty ||
        _descriptionCtrl.text.trim().isEmpty) {
      _showError('Please fill all required fields');
      return;
    }

    if (_selectedCategoryId == null || _selectedCategoryId!.isEmpty) {
      _showError('Please select a category');
      return;
    }

    if (_selectedAreaId == null || _selectedAreaId!.isEmpty) {
      _showError('Please select an area');
      return;
    }

    // At least one of Internal Listing / App Listing is compulsory.
    // Skipped when a price already exists: listing is read-only then.
    if (!_hasPrice && !_isInternalListing && !_isAppListing) {
      setState(() => _listingError = true);
      _showError(
        'Select at least one listing: Internal Listing or App Listing',
      );
      return;
    }

    // Validate price logic
    final priceErrors = _validatePriceLogic();
    if (priceErrors.isNotEmpty) {
      _showError(priceErrors.join('\n'));
      return;
    }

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

    setState(() {
      _submitting = true;
      _productErrors.clear();
      _comboNameError = null;
    });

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
        basicUpdate['product_id'] = widget.combo.apiProductId;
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
            indexUpdate['product_price_limit'] = _parsePrice(changes[key]) ?? 0;
          } else if (key == 'bufferPrice') {
            indexUpdate['buffer_price'] = _parsePrice(changes[key]) ?? 0;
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
        'internalListing',
        'appListing',
      ];
      final priceUpdate = <String, dynamic>{};
      bool hasPriceChange = false;

      for (final key in priceChanges) {
        if (changes.containsKey(key)) {
          if (key == 'marketPrice')
            priceUpdate['market_price'] = _parsePrice(changes[key]) ?? 0;
          else if (key == 'pmnPrice')
            priceUpdate['pmn_price'] = double.tryParse(changes[key]) ?? 0;
          else if (key == 'nativerPrice')
            priceUpdate['nativer_price'] = _parsePrice(changes[key]) ?? 0;
          else if (key == 'spuFromDate')
            priceUpdate['spu_from_date'] = _toApiDate(changes[key]);
          else if (key == 'spuToDate')
            priceUpdate['spu_to_date'] = _toApiDate(changes[key]);
          else if (key == 'internalListing')
            priceUpdate['is_internal_listing'] = changes[key];
          else if (key == 'appListing')
            priceUpdate['is_app_listing'] = changes[key];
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
        // Listing flags live on the price (SPU) row, so a price update must
        // always carry them, together with the full price/date set, even
        // when only one of those fields was touched.
        priceUpdate.putIfAbsent(
          'market_price',
          () => _parsePrice(_marketPriceCtrl.text) ?? 0,
        );
        priceUpdate.putIfAbsent(
          'nativer_price',
          () => _parsePrice(_nativerPriceCtrl.text) ?? 0,
        );
        // Never send blank dates (a combo whose price row isn't loaded into
        // the controllers would otherwise wipe them).
        if (_spuFromDateCtrl.text.trim().isNotEmpty) {
          priceUpdate.putIfAbsent(
            'spu_from_date',
            () => _toApiDate(_spuFromDateCtrl.text),
          );
        }
        if (_spuToDateCtrl.text.trim().isNotEmpty) {
          priceUpdate.putIfAbsent(
            'spu_to_date',
            () => _toApiDate(_spuToDateCtrl.text),
          );
        }
        priceUpdate.putIfAbsent(
          'is_internal_listing',
          () => _isInternalListing ? 1 : 0,
        );
        priceUpdate.putIfAbsent('is_app_listing', () => _isAppListing ? 1 : 0);
        priceUpdate['product_id'] = widget.combo.apiProductId;
        priceUpdate['staff_id'] = _employeeId;
        priceUpdate['staff_name'] = _employeeName;
        updates.add(priceUpdate);
      }

      // Combo products (Combo_Product rows) — one update object per product
      // that was tapped and edited in the "Combo Products" list.
      // Backend requires pmn_price on every product update. The field is
      // hidden in the modal, so it is usually absent from the diff: carry
      // the existing value through, and send 0 when there isn't one.
      if (_productChanges.isNotEmpty) {
        for (final entry in _productChanges.entries) {
          final update = Map<String, dynamic>.from(entry.value);
          ComboProductDetail? current;
          for (final p in _comboProducts) {
            if (p.productId == entry.key) {
              current = p;
              break;
            }
          }
          update['pmn_price'] ??= current?.pmnPrice ?? 0;
          // Price edits must carry who made them (same as the combo-level
          // price update).
          const priceKeys = [
            'market_price',
            'nativer_price',
            'spu_from_date',
            'spu_to_date',
          ];
          if (priceKeys.any(update.containsKey)) {
            update['staff_id'] = _employeeId;
            update['staff_name'] = _employeeName;
          }
          updates.add(update);
        }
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

      final response = await _api.callApi(
        requestTag: 'update_combo',
        vcon: {'updates': updates},
      );

      // The backend may return HTTP 200 with an { error: true, message: ... }
      // payload on failure rather than throwing. Treat that as a failure
      // instead of celebrating success.
      final content = response is Map ? response['content'] : null;
      if (content is Map && content['error'] == true) {
        _handleUpdateFailure(content);
        return; // `finally` below resets the submitting state.
      }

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
        _showError(e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // Shows exactly WHICH product failed and WHY, both in a dialog and inline
  // on the failed product card / combo name field.
  void _handleUpdateFailure(Map content) {
    final message = content['message']?.toString() ?? 'Combo update failed';

    // Collect (name -> error) pairs from the failed list. Accepts the
    // same shape create_combo uses (failed_products) plus common variants.
    final failures = <MapEntry<String, String>>[];
    final failureIds = <String, String>{}; // product_id -> error
    dynamic raw = content['failed_products'];
    raw ??= content['failed_updates'];
    raw ??= content['errors'];
    if (raw is List) {
      for (final f in raw) {
        if (f is Map) {
          final name = f['product_name']?.toString().trim() ?? '';
          final id = f['product_id']?.toString().trim() ?? '';
          final err =
              f['error']?.toString() ??
              f['message']?.toString() ??
              'Unknown error';
          failures.add(
            MapEntry(
              name.isNotEmpty ? name : (id.isNotEmpty ? id : 'Unknown product'),
              err,
            ),
          );
          if (id.isNotEmpty) failureIds[id] = err;
        }
      }
    }

    // Nothing structured to show -> fall back to the plain message.
    if (failures.isEmpty) {
      _showError(message);
      return;
    }

    String norm(String s) => s.trim().toLowerCase();
    final comboKey = norm(_comboNameCtrl.text);
    final productErrors = <String, String>{};
    String? comboErr;

    for (final f in failures) {
      final key = norm(f.key);
      if (key == comboKey || norm(f.key) == norm(widget.combo.comboName)) {
        comboErr = f.value;
      }
      for (final p in _comboProducts) {
        if (norm(p.productName) == key) {
          productErrors[p.productId] = f.value;
        }
      }
    }
    failureIds.forEach((id, err) {
      if (id == widget.combo.apiProductId ||
          id == widget.combo.comboProductId) {
        comboErr = err;
      } else if (_comboProducts.any((p) => p.productId == id)) {
        productErrors[id] = err;
      }
    });

    if (!mounted) return;
    setState(() {
      _productErrors
        ..clear()
        ..addAll(productErrors);
      _comboNameError = comboErr;
    });

    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: const [
                Icon(Icons.error_outline_rounded, color: _cDanger),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Couldn\'t update combo',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _cInk,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message,
                      style: const TextStyle(fontSize: 13, color: _cSub),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${failures.length} item${failures.length > 1 ? 's' : ''} failed:',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _cInk,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...failures.map(
                      (f) => Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _cDanger.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _cDanger.withOpacity(0.3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              f.key,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _cInk,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              f.value,
                              style: const TextStyle(
                                fontSize: 12,
                                color: _cDanger,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK', style: TextStyle(color: _cPrimary)),
              ),
            ],
          ),
    );
  }

  List<String> _validatePriceLogic() {
    final errors = <String>[];
    final nativerPrice = _parsePrice(_nativerPriceCtrl.text) ?? 0;
    final bufferPrice = _parsePrice(_bufferPriceCtrl.text) ?? 0;
    final priceLimit = _parsePrice(_productPriceLimitCtrl.text) ?? 0;
    final mrpPrice = _parsePrice(_marketPriceCtrl.text) ?? 0;

    if (nativerPrice > 0 && mrpPrice <= nativerPrice) {
      errors.add('MRP must be greater than Nativer price');
    }

    if (bufferPrice > 0 && nativerPrice > 0 && bufferPrice >= nativerPrice) {
      errors.add('Buffer price must be less than Nativer price');
    }

    if (priceLimit > 0 && bufferPrice > 0 && priceLimit <= bufferPrice) {
      errors.add('Product price limit must be greater than Buffer price');
    }

    return errors;
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: _cDanger,
        behavior: SnackBarBehavior.floating,
      ),
    );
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
          if (_isPricingLocked && !_hasPrice)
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
            if (_isPricingLocked && !_hasPrice)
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
                  SecondaryProductSearchField(
                    controller: _comboNameCtrl,
                    label: 'Combo Name',
                    hint: 'e.g., Breakfast Combo',
                    required: true,
                    errorText: _comboNameError,
                    onChanged: (_) {
                      if (_comboNameError != null) {
                        setState(() => _comboNameError = null);
                      }
                    },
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
                    required: true,
                  ),
                  const SizedBox(height: 12),
                  ComboPreorderField(
                    value: _preorder,
                    onChanged: (v) => setState(() => _preorder = v),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ── Pricing ───────────────────────────────────────────────
            // When a price exists it is displayed exactly like the details
            // page (read-only cards); prices can't be edited on their own.
            // The editable Pricing card below is only for combos with no
            // price yet.
            if (_hasPrice) ...[
              ComboSpuPriceCards(
                combo: widget.combo,
                api: _api,
                onDelete: _hideSavedPrice,
                hiddenSpuIds: _hiddenSpuIds,
                busySpuIds: _busySpuIds,
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: _buildPurchaseCostPanel(),
              ),
              // Listing type is shown (read-only) in the price card's
              // "List: ..." chip; no separate editable Listing card.
            ] else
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
                            required: true,
                            readOnly: _isPricingLocked,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildDateField(
                            controller: _spuToDateCtrl,
                            label: 'To Date',
                            required: true,
                            readOnly: _isPricingLocked,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _buildPriceField(
                            controller: _nativerPriceCtrl,
                            label: 'Nativer Price',
                            required: true,
                            readOnly: _isPricingLocked,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildPriceField(
                            controller: _marketPriceCtrl,
                            label: 'MRP (Strike out Price)',
                            required: true,
                            readOnly: _isPricingLocked,
                            extraValidator: (v) {
                              final m = _parsePrice(v);
                              final n = _parsePrice(_nativerPriceCtrl.text);
                              if (m != null && n != null && n > 0 && m <= n) {
                                return 'MRP must be greater than Nativer Price';
                              }
                              return null;
                            },
                          ),
                        ),
                      ],
                    ),
                    // Purchase cost + recommended sales price (read-only reference,
                    // same data the All Products price view uses).
                    _buildPurchaseCostPanel(),
                    // PMN Price field intentionally hidden; existing value is
                    // preserved untouched since nothing writes to its controller.
                    const SizedBox(height: 4),
                    ComboListingFlags(
                      isInternalListing: _isInternalListing,
                      isAppListing: _isAppListing,
                      errorText:
                          (_listingError &&
                                  !_isInternalListing &&
                                  !_isAppListing)
                              ? 'Select at least one listing'
                              : null,
                      onInternalChanged:
                          (v) => setState(() => _isInternalListing = v),
                      onAppChanged: (v) => setState(() => _isAppListing = v),
                    ),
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
                    required: true,
                    extraValidator: (v) {
                      final parts =
                          (v ?? '')
                              .split(',')
                              .map((e) => e.trim())
                              .where((e) => e.isNotEmpty)
                              .toList();
                      if (parts.isEmpty) return 'Required';
                      for (final part in parts) {
                        final n = double.tryParse(part);
                        if (n == null || n <= 0) {
                          return 'Enter valid numbers > 0, separated by commas';
                        }
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _buildPriceField(
                          controller: _productPriceLimitCtrl,
                          label: 'Product Price Limit',
                          required: true,
                          autoCalculated: true,
                          helperText: '85% of Nativer Price',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildPriceField(
                          controller: _bufferPriceCtrl,
                          label: 'Buffer Price',
                          required: true,
                          autoCalculated: true,
                          helperText: '5% of Nativer Price',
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
                                    color:
                                        _productErrors.containsKey(
                                              product.productId,
                                            )
                                            ? _cDanger
                                            : (edited ? _cPrimary : _cBorder),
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
                                          const SizedBox(height: 6),
                                          if (product.hasCurrentPrice ||
                                              product.nativerPrice > 0 ||
                                              product.marketPrice > 0)
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 4,
                                              children: [
                                                _productPriceChip(
                                                  'Nativer',
                                                  product.nativerPrice,
                                                  _cPrimary,
                                                ),
                                                _productPriceChip(
                                                  'MRP',
                                                  product.marketPrice,
                                                  _cSub,
                                                ),
                                                if (product.pmnPrice > 0)
                                                  _productPriceChip(
                                                    'PMN',
                                                    product.pmnPrice,
                                                    _cWarning,
                                                  ),
                                              ],
                                            )
                                          else
                                            const Text(
                                              'Price not updated',
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w600,
                                                color: _cWarning,
                                              ),
                                            ),
                                          if (_productErrors[product
                                                  .productId] !=
                                              null)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 4,
                                              ),
                                              child: Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  const Icon(
                                                    Icons.error_outline_rounded,
                                                    size: 13,
                                                    color: _cDanger,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Expanded(
                                                    child: Text(
                                                      _productErrors[product
                                                          .productId]!,
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                        color: _cDanger,
                                                      ),
                                                    ),
                                                  ),
                                                ],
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

            // ── Combo Icons Card (up to 4) ─────────────────────────────
            // Saved icons come from `product_image`; tapping a tile picks a
            // PNG and uploads it right away.
            _buildCard(
              title: 'Combo Icons',
              icon: Icons.image_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ProductIconSlotsPicker(
                    picked: _noPicked,
                    existingProductId: widget.combo.apiProductId,
                    existingImages: _imageFiles,
                    readOnly: _pickingIcon,
                    onPick: _pickAndUploadIcon,
                    onClear: (_) {},
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (_pickingIcon) ...[
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          _pickingIcon
                              ? 'Uploading...'
                              : 'Tap an icon to change it. It uploads right away.',
                          style: const TextStyle(fontSize: 11, color: _cSub),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ── Submit Button ─────────────────────────────────────────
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
  // Purchase Cost & Recommended Sales Price
  // ─────────────────────────────────────────────────────────────────────────

  // Rupee amount as a span: small grey "₹", one space, then the value in
  // Indian comma format. `base` is the style of the surrounding text.
  InlineSpan _rsSpan(double? v, TextStyle base) {
    if (v == null) return const TextSpan(text: '—');
    return TextSpan(
      children: [
        TextSpan(
          text: '₹ ',
          style: TextStyle(
            fontSize: (base.fontSize ?? 14) * 0.75,
            fontWeight: FontWeight.w500,
            color: _cSub,
          ),
        ),
        TextSpan(text: _fmtInr(v)),
      ],
    );
  }

  String _fmtQty(double v) =>
      v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

  String _fmtBillDate(String s) {
    if (s.trim().isEmpty) return '';
    try {
      return DateFormat('d MMM yyyy').format(DateTime.parse(s.trim()));
    } catch (_) {
      return s.trim();
    }
  }

  Widget _costStat(String label, double? amount, Color color) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            color: _cSub,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Builder(
          builder: (_) {
            final style = TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: color,
            );
            return Text.rich(
              TextSpan(style: style, children: [_rsSpan(amount, style)]),
            );
          },
        ),
      ],
    ),
  );

  Widget _buildPurchaseCostPanel() {
    final pc = widget.combo.purchaseCost;
    if (pc == null) return const SizedBox.shrink();

    final purchase = pc.purchasePrice;
    final rec = pc.recommendedSalesPrice;
    final missing = pc.missingNames;

    // Rebuild live as the Nativer Price field changes.
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _nativerPriceCtrl,
      builder: (context, value, _) {
        final sale = _parsePrice(value.text);
        final hasSale = sale != null && sale > 0;

        final belowRec = hasSale && rec != null && sale < rec;

        return Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _cBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: const [
                    Icon(Icons.receipt_long_rounded, size: 15, color: _cInfo),
                    SizedBox(width: 6),
                    Text(
                      'Purchase Cost & Recommended Price',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: _cInk,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _costStat('Purchase Cost', purchase, _cInfo),
                    _costStat('Recommended', rec, _cSuccess),
                  ],
                ),

                // Incomplete purchase data → recommended price withheld
                if (!pc.isComplete && missing.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _cWarning.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _cWarning.withOpacity(0.35)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: _cWarning,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Recommended price unavailable — no purchase bill for: '
                            '${missing.join(', ')}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: _cInk,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // Compare the price being entered against the recommendation
                if (hasSale && rec != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Builder(
                          builder: (_) {
                            const style = TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: _cInk,
                            );
                            return Text.rich(
                              TextSpan(
                                style: style,
                                children: [
                                  const TextSpan(text: 'Your price '),
                                  _rsSpan(sale, style),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: (belowRec ? _cWarning : _cSuccess).withOpacity(
                            0.12,
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          belowRec ? 'Below recommended' : 'Meets recommended',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: belowRec ? _cWarning : _cSuccess,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                // Per-product cost breakdown
                if (pc.children.isNotEmpty)
                  Theme(
                    data: Theme.of(
                      context,
                    ).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        'Cost breakdown (${pc.children.length} products)',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _cPrimary,
                        ),
                      ),
                      children:
                          pc.children.map((c) {
                            final date = _fmtBillDate(c.billDate);
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          c.productName,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: _cInk,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Builder(
                                          builder: (_) {
                                            final style = TextStyle(
                                              fontSize: 10.5,
                                              color:
                                                  c.hasPurchase
                                                      ? _cSub
                                                      : _cWarning,
                                            );
                                            return Text.rich(
                                              TextSpan(
                                                style: style,
                                                children:
                                                    c.hasPurchase
                                                        ? [
                                                          TextSpan(
                                                            text:
                                                                '${_fmtQty(c.qsQty)} × ',
                                                          ),
                                                          _rsSpan(
                                                            c.unitPrice,
                                                            style,
                                                          ),
                                                          if (date.isNotEmpty)
                                                            TextSpan(
                                                              text: ' · $date',
                                                            ),
                                                        ]
                                                        : const [
                                                          TextSpan(
                                                            text:
                                                                'No purchase bill found',
                                                          ),
                                                        ],
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Builder(
                                    builder: (_) {
                                      const style = TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: _cInk,
                                      );
                                      return Text.rich(
                                        TextSpan(
                                          style: style,
                                          children: [
                                            _rsSpan(c.purchasePrice, style),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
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
    String? errorText,
    ValueChanged<String>? onChanged,
    String? Function(String?)? extraValidator,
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
          onChanged: onChanged,
          decoration: InputDecoration(
            errorText: errorText,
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
          validator: (v) {
            if (readOnly) return null;
            if (required && (v == null || v.trim().isEmpty)) return 'Required';
            return extraValidator?.call(v);
          },
        ),
      ],
    );
  }

  Widget _buildPriceField({
    required TextEditingController controller,
    required String label,
    bool readOnly = false,
    bool required = false,
    bool autoCalculated = false,
    String? helperText,
    String? Function(String?)? extraValidator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: (readOnly || autoCalculated) ? _cSub : _cInk,
                ),
              ),
            ),
            if (required) const Text(' *', style: TextStyle(color: _cDanger)),
          ],
        ),
        const SizedBox(height: 4),
        TextFormField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [_IndianPriceFormatter()],
          readOnly: readOnly || autoCalculated,
          style: TextStyle(fontSize: 13, color: autoCalculated ? _cSub : _cInk),
          decoration: InputDecoration(
            prefixText: '₹ ',
            prefixStyle: const TextStyle(fontSize: 12, color: _cSub),
            hintText: '0.00',
            helperText: helperText,
            helperStyle: const TextStyle(fontSize: 10, color: _cSub),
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
            filled: readOnly || autoCalculated,
            fillColor: (readOnly || autoCalculated) ? _cBg : null,
          ),
          validator: (v) {
            if (autoCalculated) {
              final n = _parsePrice(v);
              return (n == null || n <= 0) ? 'Enter Nativer Price first' : null;
            }
            if (readOnly) return null;
            final text = (v ?? '').replaceAll(',', '').trim();
            if (text.isEmpty) return required ? 'Required' : null;
            final n = double.tryParse(text);
            if (n == null) return 'Invalid number';
            if (n < 0) return 'Must be positive';
            if (required && n <= 0) return 'Must be greater than 0';
            return extraValidator?.call(v);
          },
        ),
      ],
    );
  }

  Widget _buildDateField({
    required TextEditingController controller,
    required String label,
    bool readOnly = false,
    bool required = false,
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
        GestureDetector(
          onTap:
              readOnly
                  ? null
                  : () async {
                    DateTime initial = DateTime.now();
                    try {
                      initial = DateFormat(
                        'dd-MM-yyyy',
                      ).parseStrict(controller.text);
                    } catch (_) {}
                    final date = await showDatePicker(
                      context: context,
                      initialDate: initial,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2030),
                    );
                    if (date != null) {
                      controller.text = DateFormat('dd-MM-yyyy').format(date);
                    }
                  },
          // AbsorbPointer keeps the tap on the GestureDetector (date picker)
          // while the field stays enabled so its validator actually runs
          // (a disabled FormField is skipped by Form.validate()).
          child: AbsorbPointer(
            child: TextFormField(
              controller: controller,
              readOnly: true,
              validator: (v) {
                if (readOnly) return null;
                if (required && (v == null || v.trim().isEmpty)) {
                  return 'Required';
                }
                return null;
              },
              decoration: InputDecoration(
                hintText: 'dd-mm-yyyy',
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
        Row(
          children: const [
            Text(
              'Area',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _cInk,
              ),
            ),
            Text(' *', style: TextStyle(color: _cDanger)),
          ],
        ),
        const SizedBox(height: 4),
        DropdownButtonFormField<String>(
          value:
              (_selectedAreaId == null || _selectedAreaId!.isEmpty)
                  ? null
                  : _selectedAreaId,
          hint: const Text(
            'Select Area',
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
              _areas.map((a) {
                return DropdownMenuItem<String>(
                  value: a.id,
                  child: Text(a.name, style: const TextStyle(fontSize: 13)),
                );
              }).toList(),
          onChanged: (v) => setState(() => _selectedAreaId = v),
          validator: (v) => v == null || v.isEmpty ? 'Required' : null,
        ),
      ],
    );
  }
}
