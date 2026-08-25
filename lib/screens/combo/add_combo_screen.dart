// lib/screens/combo/add_combo_screen.dart

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import '../../services/api_service.dart';
import 'combo_listing_screen.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────
const Color _cBg = Color(0xFFF5F7FA);
const Color _cWhite = Color(0xFFFFFFFF);
const Color _cCard = Color(0xFFFFFFFF);
const Color _cBorder = Color(0xFFE8ECF2);
const Color _cInk = Color(0xFF0F1724);
const Color _cSub = Color(0xFF7A849A);
const Color _cPrimary = Color(0xFF4F46E5);
const Color _cPrimaryLight = Color(0xFF818CF8);
const Color _cPrimaryDark = Color(0xFF4338CA);
const Color _cSuccess = Color(0xFF10B981);
const Color _cDanger = Color(0xFFEF4444);
const Color _cWarning = Color(0xFFF59E0B);
const Color _cInfo = Color(0xFF3B82F6);
const Color _cGray = Color(0xFF6B7280);
const Color _cGrayLight = Color(0xFFE5E7EB);
const double _cRadius = 12.0;

// ─── Models ──────────────────────────────────────────────────────────────────

class Category {
  final String id;
  final String name;

  Category({required this.id, required this.name});

  factory Category.fromJson(Map<String, dynamic> j) => Category(
    id: j['category_id']?.toString() ?? '',
    name: j['category_name']?.toString() ?? '',
  );
}

class Unit {
  final String id;
  final String name;

  Unit({required this.id, required this.name});

  factory Unit.fromJson(Map<String, dynamic> j) => Unit(
    id: j['unit_id']?.toString() ?? '',
    name: j['unit_name']?.toString() ?? '',
  );
}

class Area {
  final String id;
  final String name;

  Area({required this.id, required this.name});

  factory Area.fromJson(Map<String, dynamic> j) => Area(
    id: j['area_id']?.toString() ?? '',
    name: j['area_name']?.toString() ?? '',
  );
}

class QSProduct {
  final String id;
  final String name;
  final String unit;
  final String unitId;

  QSProduct({
    required this.id,
    required this.name,
    required this.unit,
    required this.unitId,
  });

  factory QSProduct.fromJson(Map<String, dynamic> j) => QSProduct(
    id: j['product_id']?.toString() ?? '',
    name: j['product_name']?.toString() ?? '',
    unit: j['unit']?.toString() ?? '',
    unitId: j['unit_id']?.toString() ?? '',
  );
}

class SelectedProduct {
  final String? productId;
  final String productName;
  final String displayName;
  final String? tamilName;
  final String? aliasName;
  final String? categoryId;
  final String? categoryName;
  final String? unitId;
  final String? unit;
  final double productQty;
  final double qsQty;
  final String? qsProductId;
  final String? qsProductName;
  final String? qsUnit;
  final String? qsUnitId;
  final String? areaId;
  final String? area;
  final String? description;
  final double? marketPrice;
  final double? pmnPrice;
  final double? nativerPrice;
  final String? spuFromDate;
  final String? spuToDate;
  final bool isNewProduct;
  final bool hasExistingPrice;

  SelectedProduct({
    this.productId,
    required this.productName,
    required this.displayName,
    this.tamilName,
    this.aliasName,
    this.categoryId,
    this.categoryName,
    this.unitId,
    this.unit,
    this.productQty = 1,
    this.qsQty = 0,
    this.qsProductId,
    this.qsProductName,
    this.qsUnit,
    this.qsUnitId,
    this.areaId,
    this.area,
    this.description,
    this.marketPrice,
    this.pmnPrice,
    this.nativerPrice,
    this.spuFromDate,
    this.spuToDate,
    this.isNewProduct = false,
    this.hasExistingPrice = false,
  });

  Map<String, dynamic> toJson() => {
    'product_id': productId,
    'product_name': productName,
    'display_name': displayName,
    'tamil_name': tamilName,
    'alias_name': aliasName,
    'category_id': categoryId,
    'category_name': categoryName,
    'unit_id': unitId,
    'unit': unit,
    'product_qty': productQty,
    'qs_qty': qsQty,
    'qs_product_id': qsProductId,
    'qs_product_name': qsProductName,
    'qs_unit': qsUnit,
    'qs_unit_id': qsUnitId,
    'area_id': areaId,
    'area': area,
    'description': description,
    'market_price': marketPrice,
    'pmn_price': pmnPrice,
    'nativer_price': nativerPrice,
    'spu_from_date': spuFromDate,
    'spu_to_date': spuToDate,
    'is_new_product': isNewProduct,
    'has_existing_price': hasExistingPrice,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// ADD COMBO SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class AddComboScreen extends StatefulWidget {
  final bool isAdmin;

  const AddComboScreen({super.key, this.isAdmin = true});

  @override
  State<AddComboScreen> createState() => _AddComboScreenState();
}

class _AddComboScreenState extends State<AddComboScreen> {
  final _api = ApiService();
  final _formKey = GlobalKey<FormState>();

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
  List<Unit> _units = [];
  List<Area> _areas = [];
  List<QSProduct> _qsProducts = [];

  // ── Selected Values ────────────────────────────────────────────────────────
  String? _selectedCategoryId;
  String? _selectedCategoryName;
  String? _selectedAreaId;
  String? _selectedAreaName;
  bool _preorder = false;
  List<SelectedProduct> _selectedProducts = [];

  // ── Employee ──────────────────────────────────────────────────────────────
  String _employeeId = '';
  String _employeeName = '';

  // ── Loading States ────────────────────────────────────────────────────────
  bool _loading = false;
  bool _submitting = false;
  bool _loadingDropdowns = false;
  bool _addingProduct = false;

  // ── Combo Icon ────────────────────────────────────────────────────────────
  // The combo doesn't have a product_id until it's created, so the picked
  // image is just held in memory and uploaded right after a successful
  // create_combo call (same request/response used by SubProductsScreen's
  // icon upload flow).
  Uint8List? _iconBytes;
  String? _iconFileName;
  bool _pickingIcon = false;

  @override
  void initState() {
    super.initState();
    _loadEmployeeProfile();
    _loadDropdownData();
    _setDefaultDates();
  }

  @override
  void dispose() {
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

  void _setDefaultDates() {
    final today = DateFormat('dd-MM-yyyy').format(DateTime.now());
    _spuFromDateCtrl.text = today;
    _spuToDateCtrl.text = today;
  }

  // Converts a displayed 'dd-MM-yyyy' date string into 'yyyy-MM-dd' for the API.
  // Falls back to the raw text if it can't be parsed.
  String _toApiDate(String displayDate) {
    if (displayDate.trim().isEmpty) return displayDate;
    try {
      final parsed = DateFormat('dd-MM-yyyy').parseStrict(displayDate);
      return DateFormat('yyyy-MM-dd').format(parsed);
    } catch (_) {
      return displayDate;
    }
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

      // Load Units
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

      // Load QS Products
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
  // Product Search
  // ─────────────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> _searchProductNames(
    String searchTerm,
  ) async {
    if (searchTerm.isEmpty || searchTerm.length < 2) return [];

    try {
      final data = await _api.callApi(
        requestTag: 'secondary_product_search',
        vcon: {'search': searchTerm},
      );

      if (data['products'] is List) {
        return (data['products'] as List).cast<Map<String, dynamic>>();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Add Product Modal
  // ─────────────────────────────────────────────────────────────────────────

  void _openAddProductModal({SelectedProduct? initialProduct, int? editIndex}) {
    if (_addingProduct) return;
    setState(() => _addingProduct = true);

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
            initialProduct: initialProduct,
            comboFromDate: _spuFromDateCtrl.text,
            comboToDate: _spuToDateCtrl.text,
            onAdd: (product) {
              setState(() {
                if (editIndex != null) {
                  _selectedProducts[editIndex] = product;
                } else {
                  _selectedProducts.add(product);
                }
              });
              Navigator.pop(ctx);
            },
            onCancel: () => Navigator.pop(ctx),
          ),
    ).whenComplete(() {
      if (mounted) setState(() => _addingProduct = false);
    });
  }

  void _removeProduct(int index) {
    setState(() {
      _selectedProducts.removeAt(index);
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Combo Icon
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _pickIcon() async {
    if (_pickingIcon) return;
    setState(() => _pickingIcon = true);
    try {
      final picker = ImagePicker();
      final XFile? file = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() {
        _iconBytes = bytes;
        _iconFileName = file.name.isNotEmpty ? file.name : 'icon.jpg';
      });
    } catch (e) {
      _showError('Failed to pick image: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _pickingIcon = false);
    }
  }

  void _removeIcon() {
    setState(() {
      _iconBytes = null;
      _iconFileName = null;
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Submit
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _submitCombo() async {
    if (!_formKey.currentState!.validate()) return;

    final comboName = _comboNameCtrl.text.trim();
    final displayName = _displayNameCtrl.text.trim();

    if (comboName.isEmpty || displayName.isEmpty) {
      _showError('Please fill all required fields');
      return;
    }

    if (_selectedCategoryId == null || _selectedCategoryId!.isEmpty) {
      _showError('Please select a category');
      return;
    }

    if (_selectedProducts.length < 2) {
      _showError('Please add at least 2 products to the combo');
      return;
    }

    // Validate price logic
    final priceErrors = _validatePriceLogic();
    if (priceErrors.isNotEmpty) {
      _showError(priceErrors.join('\n'));
      return;
    }

    setState(() => _submitting = true);

    try {
      // Build main combo product
      final mainCombo = {
        'product_name': comboName,
        'display_name': displayName,
        'tamil_name': _tamilNameCtrl.text.trim(),
        'alias_name': _aliasNameCtrl.text.trim(),
        'category_id': _selectedCategoryId,
        'category_name': _selectedCategoryName,
        'description': _descriptionCtrl.text.trim(),
        'preorder': _preorder ? 1 : 0,
        'unit_id': 'UID_00008',
        'unit': 'Count',
        'product_qty': '1',
        'area_id': _selectedAreaId ?? '',
        'area': _selectedAreaName ?? '',
        'qs_product_id': 'QPID_01205',
        'qs_product_name': 'Combo',
        'qs_unit': 'Count',
        'qs_qty': '1',
        'type': 'Combo',
        'market_price': double.tryParse(_marketPriceCtrl.text) ?? 0,
        'pmn_price': 0, // PMN price field is hidden; always sent as 0.
        'nativer_price': double.tryParse(_nativerPriceCtrl.text) ?? 0,
        'spu_from_date': _toApiDate(_spuFromDateCtrl.text),
        'spu_to_date': _toApiDate(_spuToDateCtrl.text),
        'staff_id': _employeeId,
        'staff_name': _employeeName,
        'source': 'web',
        'priority': 1,
        'max_weight_limit': _parseWeightLimits(_maxWeightCtrl.text),
        'product_price_limit':
            double.tryParse(_productPriceLimitCtrl.text) ?? 0,
        'buffer_price': double.tryParse(_bufferPriceCtrl.text) ?? 0,
      };

      // Build combo products
      final comboProducts =
          _selectedProducts.map((p) {
            if (p.isNewProduct) {
              return {
                'product_name': p.productName,
                'display_name': p.displayName,
                'tamil_name': p.tamilName ?? '',
                'alias_name': p.aliasName ?? '',
                'category_id': p.categoryId,
                'category_name': p.categoryName,
                'unit_id': p.unitId,
                'unit': p.unit,
                'product_qty': p.productQty.toString(),
                'description': p.description ?? '',
                'area_id': p.areaId ?? '',
                'area': p.area ?? '',
                'qs_product_id': p.qsProductId ?? '',
                'qs_product_name': p.qsProductName ?? '',
                'qs_unit': p.qsUnit ?? '',
                'qs_unit_id': p.qsUnitId ?? '',
                'qs_qty': p.qsQty.toString(),
                'type': 'Combo_Product',
                'market_price': p.marketPrice ?? 0,
                'pmn_price': p.pmnPrice ?? 0,
                'nativer_price': p.nativerPrice ?? 0,
                'spu_from_date': p.spuFromDate ?? '',
                'spu_to_date': p.spuToDate ?? '',
                'staff_id': _employeeId,
                'staff_name': _employeeName,
                'source': 'web',
                'priority': 1,
              };
            } else {
              return {
                'request_type': 'price_only',
                'product_id': p.productId,
                'market_price': p.marketPrice ?? 0,
                'pmn_price': p.pmnPrice ?? 0,
                'nativer_price': p.nativerPrice ?? 0,
                'spu_from_date': p.spuFromDate ?? '',
                'spu_to_date': p.spuToDate ?? '',
                'staff_id': _employeeId,
                'staff_name': _employeeName,
                'source': 'web',
                'priority': 1,
              };
            }
          }).toList();

      final allProducts = [mainCombo, ...comboProducts];

      final response = await _api.callApi(
        requestTag: 'create_combo',
        vcon: {'products': allProducts},
      );

      // The backend returns HTTP 200 with an { error: true, message: ... }
      // payload on failure (e.g. array-length mismatches), rather than
      // throwing. Treat that as a failure instead of celebrating success.
      final content = response is Map ? response['content'] : null;
      if (content is Map && content['error'] == true) {
        throw Exception(
          content['message']?.toString() ?? 'Combo creation failed',
        );
      }

      // Combo created. If an icon was picked, upload it now using the
      // newly-created combo's product_id — found by looking through
      // content['created_products'] for the entry with type == 'Combo'
      // (mirrors the uploadProductIcon call used in SubProductsScreen).
      String? iconWarning;
      if (_iconBytes != null) {
        try {
          String? comboProductId;
          final productsList =
              content is Map ? content['created_products'] : null;
          if (productsList is List) {
            for (final item in productsList) {
              if (item is Map && item['type'] == 'Combo') {
                comboProductId = item['product_id']?.toString();
                break;
              }
            }
          }

          if (comboProductId != null && comboProductId.isNotEmpty) {
            await _api.uploadProductIcon(
              comboProductId,
              _iconBytes!,
              _iconFileName ?? 'icon.jpg',
            );
          } else {
            iconWarning =
                'Combo created, but icon upload was skipped (combo id not found in response).';
          }
        } catch (e) {
          iconWarning =
              'Combo created, but icon upload failed: ${e.toString().replaceFirst('Exception: ', '')}';
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(iconWarning ?? 'Combo created successfully!'),
            backgroundColor: iconWarning != null ? _cWarning : _cSuccess,
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      _showError(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  List<String> _validatePriceLogic() {
    final errors = <String>[];
    final nativerPrice = double.tryParse(_nativerPriceCtrl.text) ?? 0;
    final bufferPrice = double.tryParse(_bufferPriceCtrl.text) ?? 0;
    final priceLimit = double.tryParse(_productPriceLimitCtrl.text) ?? 0;

    if (bufferPrice > 0 && nativerPrice > 0 && bufferPrice >= nativerPrice) {
      errors.add('Buffer price must be less than Nativer price');
    }

    if (priceLimit > 0 && bufferPrice > 0 && priceLimit <= bufferPrice) {
      errors.add('Product price limit must be greater than Buffer price');
    }

    return errors;
  }

  List<double> _parseWeightLimits(String text) {
    if (text.trim().isEmpty) return [];
    return text
        .split(',')
        .map((e) => double.tryParse(e.trim()) ?? 0)
        .where((e) => e > 0)
        .toList();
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
          'Create Combo',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: _cInk,
            letterSpacing: -0.3,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _cBorder),
        ),
      ),
      body:
          _loadingDropdowns
              ? const Center(child: CircularProgressIndicator(color: _cPrimary))
              : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Basic Info Card ──────────────────────────────────────
                      // Combo Name, Display Name, Category, Description (required)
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
                              required: true,
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // ── Pricing Card ──────────────────────────────────────────
                      // SPU From/To dates (dd-mm-yyyy), Nativer Price, MRP Price.
                      // PMN price is hidden and always submitted as 0.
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
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildDateField(
                                    controller: _spuToDateCtrl,
                                    label: 'To Date',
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
                                    labelColor: _cInfo,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildPriceField(
                                    controller: _marketPriceCtrl,
                                    label: 'MRP (Strike out Price)',
                                  ),
                                ),
                              ],
                            ),
                            // PMN Price field intentionally hidden; sent as 0 by default.
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // ── Advanced Settings Card ──────────────────────────────
                      // Area, Buffer Price & Product Price Limit (same row),
                      // Alias Name, Tamil Name, Preorder.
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
                              hint: 'e.g., 2.0, 1.0',
                              helperText:
                                  'Enter weight limits separated by commas',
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
                                      (v) => setState(
                                        () => _preorder = v ?? false,
                                      ),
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

                      // ── Products Card ─────────────────────────────────────────
                      _buildCard(
                        title: 'Combo Products',
                        icon: Icons.inventory_2_rounded,
                        trailing: Text(
                          '${_selectedProducts.length} products',
                          style: const TextStyle(
                            fontSize: 12,
                            color: _cSub,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: Column(
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed:
                                    _addingProduct
                                        ? null
                                        : _openAddProductModal,
                                icon:
                                    _addingProduct
                                        ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                        : const Icon(
                                          Icons.add_rounded,
                                          size: 18,
                                        ),
                                label: Text(
                                  _addingProduct
                                      ? 'Adding...'
                                      : 'Add Product to Combo',
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _cPrimary,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  elevation: 0,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (_selectedProducts.isEmpty)
                              Container(
                                padding: const EdgeInsets.all(24),
                                decoration: BoxDecoration(
                                  color: _cBg,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: _cBorder),
                                ),
                                child: const Center(
                                  child: Column(
                                    children: [
                                      Icon(
                                        Icons.inbox_rounded,
                                        size: 32,
                                        color: _cSub,
                                      ),
                                      SizedBox(height: 8),
                                      Text(
                                        'No products added yet',
                                        style: TextStyle(
                                          color: _cSub,
                                          fontSize: 13,
                                        ),
                                      ),
                                      Text(
                                        'Tap the button above to add products',
                                        style: TextStyle(
                                          color: _cSub,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else
                              ListView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: _selectedProducts.length,
                                itemBuilder: (ctx, i) {
                                  final p = _selectedProducts[i];
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    decoration: BoxDecoration(
                                      color: _cBg,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: _cBorder),
                                    ),
                                    child: Material(
                                      type: MaterialType.transparency,
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(8),
                                        onTap:
                                            () => _openAddProductModal(
                                              initialProduct: p,
                                              editIndex: i,
                                            ),
                                        child: Padding(
                                          padding: const EdgeInsets.all(12),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      p.displayName,
                                                      style: const TextStyle(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: _cInk,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 6),
                                                    Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 8,
                                                            vertical: 3,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: _cPrimaryLight
                                                            .withOpacity(0.15),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              20,
                                                            ),
                                                      ),
                                                      child: Text(
                                                        '${p.productQty} ${p.unit ?? ''}'
                                                            .trim(),
                                                        style: const TextStyle(
                                                          fontSize: 11,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: _cPrimaryDark,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              IconButton(
                                                onPressed:
                                                    () => _removeProduct(i),
                                                icon: const Icon(
                                                  Icons.close_rounded,
                                                  size: 18,
                                                  color: _cDanger,
                                                ),
                                                padding: EdgeInsets.zero,
                                                constraints:
                                                    const BoxConstraints(
                                                      minWidth: 32,
                                                      minHeight: 32,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            if (_selectedProducts.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  '${_selectedProducts.length} product${_selectedProducts.length > 1 ? 's' : ''} selected',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _cSub,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // ── Combo Icon Card ────────────────────────────────────────
                      _buildCard(
                        title: 'Combo Icon',
                        icon: Icons.image_rounded,
                        child: Row(
                          children: [
                            Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(
                                color: _cBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: _cBorder),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child:
                                  _iconBytes != null
                                      ? Image.memory(
                                        _iconBytes!,
                                        fit: BoxFit.cover,
                                      )
                                      : const Icon(
                                        Icons.image_outlined,
                                        color: _cSub,
                                        size: 28,
                                      ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _iconFileName ?? 'No icon selected',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: _cInk,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    'Uploaded automatically after the combo is created',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: _cSub,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      OutlinedButton.icon(
                                        onPressed:
                                            _pickingIcon ? null : _pickIcon,
                                        icon:
                                            _pickingIcon
                                                ? const SizedBox(
                                                  width: 14,
                                                  height: 14,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                      ),
                                                )
                                                : const Icon(
                                                  Icons.upload_rounded,
                                                  size: 16,
                                                ),
                                        label: Text(
                                          _iconBytes == null
                                              ? 'Choose Image'
                                              : 'Change',
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: _cPrimary,
                                          side: const BorderSide(
                                            color: _cPrimary,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 8,
                                          ),
                                        ),
                                      ),
                                      if (_iconBytes != null) ...[
                                        const SizedBox(width: 8),
                                        TextButton(
                                          onPressed: _removeIcon,
                                          style: TextButton.styleFrom(
                                            foregroundColor: _cDanger,
                                          ),
                                          child: const Text('Remove'),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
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
                          onPressed: _submitting ? null : _submitCombo,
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
                                    'Create Combo',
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
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _cInk,
              ),
            ),
            if (required) const Text(' *', style: TextStyle(color: _cDanger)),
          ],
        ),
        const SizedBox(height: 4),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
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
          ),
          validator:
              required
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
    Color? labelColor,
    bool strikeThrough = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: labelColor ?? _cInk,
            decoration:
                strikeThrough
                    ? TextDecoration.lineThrough
                    : TextDecoration.none,
          ),
        ),
        const SizedBox(height: 4),
        TextFormField(
          controller: controller,
          keyboardType: TextInputType.number,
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
          ),
          validator: (v) {
            if (v != null && v.isNotEmpty) {
              if (double.tryParse(v) == null) return 'Invalid number';
              if (double.parse(v) < 0) return 'Must be positive';
            }
            return null;
          },
        ),
      ],
    );
  }

  Widget _buildDateField({
    required TextEditingController controller,
    required String label,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _cInk,
          ),
        ),
        const SizedBox(height: 4),
        GestureDetector(
          onTap: () async {
            final date = await showDatePicker(
              context: context,
              initialDate: DateTime.now(),
              firstDate: DateTime(2020),
              lastDate: DateTime(2030),
            );
            if (date != null) {
              controller.text = DateFormat('dd-MM-yyyy').format(date);
            }
          },
          child: TextFormField(
            controller: controller,
            enabled: false,
            decoration: InputDecoration(
              hintText: 'dd-mm-yyyy',
              hintStyle: const TextStyle(fontSize: 12, color: _cSub),
              suffixIcon: const Icon(
                Icons.calendar_today_rounded,
                size: 16,
                color: _cSub,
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
            ),
          ),
        ),
      ],
    );
  }

  // Generic searchable/autocomplete dropdown used across the Add Combo page.
  Widget _buildAutocompleteDropdown<T extends Object>({
    required String label,
    required List<T> options,
    required String Function(T) getName,
    required String? selectedId,
    required String? selectedName,
    required void Function(T option) onSelected,
    bool required = false,
    String hint = 'Search...',
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _cInk,
              ),
            ),
            if (required)
              const Text(
                ' *',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _cDanger,
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (context, constraints) {
            return Autocomplete<T>(
              displayStringForOption: getName,
              initialValue: TextEditingValue(text: selectedName ?? ''),
              optionsBuilder: (TextEditingValue value) {
                if (value.text.isEmpty) return options;
                final q = value.text.toLowerCase();
                return options.where(
                  (o) => getName(o).toLowerCase().contains(q),
                );
              },
              onSelected: onSelected,
              fieldViewBuilder: (context, controller, focusNode, onSubmit) {
                return TextFormField(
                  controller: controller,
                  focusNode: focusNode,
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: const TextStyle(fontSize: 12, color: _cSub),
                    suffixIcon: const Icon(
                      Icons.arrow_drop_down_rounded,
                      color: _cSub,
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
                      borderSide: const BorderSide(
                        color: _cPrimary,
                        width: 1.5,
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  style: const TextStyle(fontSize: 13, color: _cInk),
                  validator:
                      required
                          ? (_) =>
                              (selectedId == null || selectedId.isEmpty)
                                  ? 'Required'
                                  : null
                          : null,
                );
              },
              optionsViewBuilder: (context, onSelectedCb, opts) {
                return Align(
                  alignment: Alignment.topLeft,
                  child: Material(
                    elevation: 4,
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: constraints.maxWidth,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 220),
                        child: ListView.builder(
                          padding: EdgeInsets.zero,
                          shrinkWrap: true,
                          itemCount: opts.length,
                          itemBuilder: (ctx, i) {
                            final opt = opts.elementAt(i);
                            return InkWell(
                              onTap: () => onSelectedCb(opt),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Text(
                                  getName(opt),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: _cInk,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildCategoryDropdown() {
    return _buildAutocompleteDropdown<Category>(
      label: 'Category',
      options: _categories,
      getName: (c) => c.name,
      selectedId: _selectedCategoryId,
      selectedName: _selectedCategoryName,
      required: true,
      hint: 'Search category',
      onSelected: (c) {
        setState(() {
          _selectedCategoryId = c.id;
          _selectedCategoryName = c.name;
        });
      },
    );
  }

  Widget _buildAreaDropdown() {
    return _buildAutocompleteDropdown<Area>(
      label: 'Area',
      options: _areas,
      getName: (a) => a.name,
      selectedId: _selectedAreaId,
      selectedName: _selectedAreaName,
      hint: 'Search area (optional)',
      onSelected: (a) {
        setState(() {
          _selectedAreaId = a.id;
          _selectedAreaName = a.name;
        });
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ADD PRODUCT TO COMBO MODAL
// ─────────────────────────────────────────────────────────────────────────────

class AddProductToComboModal extends StatefulWidget {
  final List<Category> categories;
  final List<Unit> units;
  final List<Area> areas;
  final List<QSProduct> qsProducts;
  final SelectedProduct? initialProduct;
  // Combo-level From/To dates (dd-MM-yyyy display format), used to
  // auto-populate this product's dates. The user can still change them.
  final String? comboFromDate;
  final String? comboToDate;
  // When true, only the 4 pricing fields (From Date, To Date, Nativer
  // Price, MRP) are locked/uneditable. Every other field, and the submit
  // button, remain fully usable. Used when the combo's SPU date lock is
  // active — pricing can't change mid-period, but everything else can.
  final bool pricingLocked;
  final void Function(SelectedProduct) onAdd;
  final VoidCallback onCancel;

  const AddProductToComboModal({
    required this.categories,
    required this.units,
    required this.areas,
    required this.qsProducts,
    this.initialProduct,
    this.comboFromDate,
    this.comboToDate,
    this.pricingLocked = false,
    required this.onAdd,
    required this.onCancel,
  });

  @override
  State<AddProductToComboModal> createState() => AddProductToComboModalState();
}

class AddProductToComboModalState extends State<AddProductToComboModal> {
  final _api = ApiService();
  final _formKey = GlobalKey<FormState>();

  // ── Controllers ──────────────────────────────────────────────────────────
  final _productNameCtrl = TextEditingController();
  final _displayNameCtrl = TextEditingController();
  final _tamilNameCtrl = TextEditingController();
  final _aliasNameCtrl = TextEditingController();
  final _categorySearchCtrl = TextEditingController();
  final _qsProductSearchCtrl = TextEditingController();
  final _productQtyCtrl = TextEditingController();
  final _qsQtyDisplayCtrl = TextEditingController();
  final _qsUnitDisplayCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  final _marketPriceCtrl = TextEditingController();
  final _pmnPriceCtrl = TextEditingController();
  final _nativerPriceCtrl = TextEditingController();
  final _spuFromDateCtrl = TextEditingController();
  final _spuToDateCtrl = TextEditingController();

  // ── Selected Values ──────────────────────────────────────────────────────
  String? _selectedCategoryId;
  String? _selectedCategoryName;
  String? _selectedUnitId;
  String? _selectedUnitName;
  String? _selectedAreaId;
  String? _selectedAreaName;
  String? _selectedQsProductId;
  String? _selectedQsProductName;
  String? _selectedQsUnit;
  String? _selectedQsUnitId;

  // ── Calculated QS Qty ────────────────────────────────────────────────────
  double? _calculatedQsQty;
  String? _qsQtyError;

  // ── Suggestions ──────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _productSuggestions = [];
  bool _showSuggestions = false;

  // ── Loading ──────────────────────────────────────────────────────────────
  bool _loading = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _setDefaultDates();
    _prefillFromInitialProduct();
    _productNameCtrl.addListener(_onProductNameChanged);
    _productQtyCtrl.addListener(_calculateQsQty);
  }

  bool get _isEditMode => widget.initialProduct != null;

  void _prefillFromInitialProduct() {
    final p = widget.initialProduct;
    if (p == null) return;

    _productNameCtrl.text = p.productName;
    _displayNameCtrl.text = p.displayName;
    _tamilNameCtrl.text = p.tamilName ?? '';
    _aliasNameCtrl.text = p.aliasName ?? '';
    _productQtyCtrl.text =
        p.productQty == p.productQty.roundToDouble()
            ? p.productQty.toInt().toString()
            : p.productQty.toString();
    _descriptionCtrl.text = p.description ?? '';
    _marketPriceCtrl.text =
        p.marketPrice != null && p.marketPrice != 0
            ? p.marketPrice.toString()
            : '';
    _nativerPriceCtrl.text =
        p.nativerPrice != null && p.nativerPrice != 0
            ? p.nativerPrice.toString()
            : '';
    _spuFromDateCtrl.text =
        p.spuFromDate != null && p.spuFromDate!.isNotEmpty
            ? _fromApiDate(p.spuFromDate!)
            : _spuFromDateCtrl.text;
    _spuToDateCtrl.text =
        p.spuToDate != null && p.spuToDate!.isNotEmpty
            ? _fromApiDate(p.spuToDate!)
            : _spuToDateCtrl.text;

    _selectedCategoryId = p.categoryId;
    _selectedCategoryName = p.categoryName;
    _selectedUnitId = p.unitId;
    _selectedUnitName = p.unit;
    _selectedAreaId = p.areaId;
    _selectedAreaName = p.area;
    _selectedQsProductId = p.qsProductId;
    _selectedQsProductName = p.qsProductName;
    _selectedQsUnit = p.qsUnit;
    _selectedQsUnitId = p.qsUnitId;
    _qsUnitDisplayCtrl.text = p.qsUnit ?? '';

    // The combo API never returns qs_unit_id on a product (only the qs_unit
    // *name* string), so p.qsUnitId is always empty here even though a QS
    // product was already chosen. Without an ID, _recalculateQsQty() can't
    // compute a qty and Update silently fails with "Unit mismatch". Resolve
    // it the same way the QS Product dropdown's onSelected does: look the
    // chosen QS product up in the loaded list by id and take its unitId.
    if ((_selectedQsUnitId == null || _selectedQsUnitId!.isEmpty) &&
        _selectedQsProductId != null &&
        _selectedQsProductId!.isNotEmpty) {
      final match = widget.qsProducts.firstWhere(
        (q) => q.id == _selectedQsProductId,
        orElse: () => QSProduct(id: '', name: '', unit: '', unitId: ''),
      );
      if (match.id.isNotEmpty) {
        _selectedQsUnitId = match.unitId;
        if (_selectedQsUnit == null || _selectedQsUnit!.isEmpty) {
          _selectedQsUnit = match.unit;
          _qsUnitDisplayCtrl.text = match.unit;
        }
      }
    }

    // Pure (no-setState) recalculation — safe to call before the first
    // build, and avoids reentrant setState() calls during initState.
    _recalculateQsQty();
  }

  @override
  void dispose() {
    _productNameCtrl.removeListener(_onProductNameChanged);
    _productQtyCtrl.removeListener(_calculateQsQty);
    _productNameCtrl.dispose();
    _displayNameCtrl.dispose();
    _tamilNameCtrl.dispose();
    _aliasNameCtrl.dispose();
    _categorySearchCtrl.dispose();
    _qsProductSearchCtrl.dispose();
    _productQtyCtrl.dispose();
    _qsQtyDisplayCtrl.dispose();
    _qsUnitDisplayCtrl.dispose();
    _descriptionCtrl.dispose();
    _marketPriceCtrl.dispose();
    _pmnPriceCtrl.dispose();
    _nativerPriceCtrl.dispose();
    _spuFromDateCtrl.dispose();
    _spuToDateCtrl.dispose();
    super.dispose();
  }

  void _setDefaultDates() {
    final today = DateFormat('dd-MM-yyyy').format(DateTime.now());
    // Auto-populate from the combo's From/To dates so each product starts
    // in sync with the combo; the user can still edit these per product.
    _spuFromDateCtrl.text =
        (widget.comboFromDate != null && widget.comboFromDate!.isNotEmpty)
            ? widget.comboFromDate!
            : today;
    _spuToDateCtrl.text =
        (widget.comboToDate != null && widget.comboToDate!.isNotEmpty)
            ? widget.comboToDate!
            : today;
  }

  // Converts a displayed 'dd-MM-yyyy' date string into 'yyyy-MM-dd' for the API.
  String _toApiDate(String displayDate) {
    try {
      final parsed = DateFormat('dd-MM-yyyy').parseStrict(displayDate);
      return DateFormat('yyyy-MM-dd').format(parsed);
    } catch (_) {
      return displayDate;
    }
  }

  // Converts an API 'yyyy-MM-dd' date string into the displayed 'dd-MM-yyyy'.
  String _fromApiDate(String apiDate) {
    try {
      final parsed = DateFormat('yyyy-MM-dd').parseStrict(apiDate);
      return DateFormat('dd-MM-yyyy').format(parsed);
    } catch (_) {
      return apiDate;
    }
  }

  void _onProductNameChanged() {
    final searchTerm = _productNameCtrl.text.trim();
    if (searchTerm.length >= 2) {
      _searchProducts(searchTerm);
    } else {
      setState(() {
        _productSuggestions = [];
        _showSuggestions = false;
      });
    }
  }

  Future<void> _searchProducts(String searchTerm) async {
    try {
      final data = await _api.callApi(
        requestTag: 'secondary_product_search',
        vcon: {'search': searchTerm},
      );

      if (data['products'] is List) {
        setState(() {
          _productSuggestions =
              (data['products'] as List).cast<Map<String, dynamic>>();
          _showSuggestions = true;
        });
      }
    } catch (_) {}
  }

  void _selectProductSuggestion(Map<String, dynamic> product) {
    setState(() {
      _productNameCtrl.text = product['product_name']?.toString() ?? '';
      _displayNameCtrl.text = product['display_name']?.toString() ?? '';
      _showSuggestions = false;
      _productSuggestions = [];
    });
  }

  void _calculateQsQty() {
    setState(_recalculateQsQty);
  }

  // Pure calculation step (no setState) so it can also be called safely
  // from initState() when pre-filling an existing product for editing.
  void _recalculateQsQty() {
    final qty = double.tryParse(_productQtyCtrl.text) ?? 0;

    if (qty <= 0 || _selectedQsUnitId == null || _selectedUnitId == null) {
      _calculatedQsQty = null;
      _qsQtyError = null;
      _qsQtyDisplayCtrl.text = '';
      return;
    }

    double? result;
    String? error;

    switch (_selectedQsUnitId) {
      case 'UID_00001': // KG
        if (_selectedUnitId == 'UID_00001')
          result = qty;
        else if (_selectedUnitId == 'UID_00005')
          result = qty / 1000;
        else
          error = 'Unit mismatch: KG ↔ GM';
        break;
      case 'UID_00002': // L
        if (_selectedUnitId == 'UID_00002')
          result = qty;
        else if (_selectedUnitId == 'UID_00003')
          result = qty / 1000;
        else
          error = 'Unit mismatch: L ↔ ML';
        break;
      case 'UID_00003': // ML
        if (_selectedUnitId == 'UID_00003')
          result = qty;
        else
          error = 'Unit mismatch: ML';
        break;
      case 'UID_00004': // PCS
        if (_selectedUnitId == 'UID_00004')
          result = qty;
        else
          error = 'Unit mismatch: PCS';
        break;
      case 'UID_00005': // GM
        if (_selectedUnitId == 'UID_00005')
          result = qty;
        else
          error = 'Unit mismatch: GM';
        break;
      default:
        error = 'Unknown QS Unit';
    }

    // Actually store the calculated value / error so the "QS Quantity"
    // field reflects the live result instead of a static label.
    _calculatedQsQty = result;
    _qsQtyError = error;
    _qsQtyDisplayCtrl.text =
        error != null ? error : (result?.toStringAsFixed(3) ?? '');
  }

  void _submitProduct() {
    if (!_formKey.currentState!.validate()) return;

    final productName = _productNameCtrl.text.trim();
    final displayName = _displayNameCtrl.text.trim();

    if (productName.isEmpty || displayName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Product Name and Display Name are required'),
          backgroundColor: _cDanger,
        ),
      );
      return;
    }

    if (_selectedCategoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Category is required'),
          backgroundColor: _cDanger,
        ),
      );
      return;
    }

    if (_selectedUnitId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unit is required'),
          backgroundColor: _cDanger,
        ),
      );
      return;
    }

    if (_selectedQsProductId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('QS Product is required'),
          backgroundColor: _cDanger,
        ),
      );
      return;
    }

    if (_selectedAreaId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Area is required'),
          backgroundColor: _cDanger,
        ),
      );
      return;
    }

    if (_descriptionCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Description is required'),
          backgroundColor: _cDanger,
        ),
      );
      return;
    }

    if (_spuFromDateCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('From Date is required'),
          backgroundColor: _cDanger,
        ),
      );
      return;
    }

    if (_spuToDateCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('To Date is required'),
          backgroundColor: _cDanger,
        ),
      );
      return;
    }

    final qty = double.tryParse(_productQtyCtrl.text) ?? 0;
    if (qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Product quantity must be greater than 0'),
          backgroundColor: _cDanger,
        ),
      );
      return;
    }

    // Make sure the calculated value reflects the current qty/unit/QS-unit
    // combination (in case _calculateQsQty hasn't fired yet for some reason).
    _calculateQsQty();

    if (_qsQtyError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_qsQtyError!), backgroundColor: _cWarning),
      );
      return;
    }

    final qsQty = _calculatedQsQty ?? 0;
    if (qsQty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unit mismatch! Please check product unit and QS unit'),
          backgroundColor: _cWarning,
        ),
      );
      return;
    }

    final product = SelectedProduct(
      productId: widget.initialProduct?.productId, // preserved when editing
      productName: productName,
      displayName: displayName,
      tamilName: _tamilNameCtrl.text.trim(),
      aliasName: _aliasNameCtrl.text.trim(),
      categoryId: _selectedCategoryId,
      categoryName: _selectedCategoryName,
      unitId: _selectedUnitId,
      unit: _selectedUnitName,
      productQty: qty,
      qsQty: qsQty,
      qsProductId: _selectedQsProductId,
      qsProductName: _selectedQsProductName,
      qsUnit: _selectedQsUnit,
      qsUnitId: _selectedQsUnitId,
      areaId: _selectedAreaId,
      area: _selectedAreaName,
      description: _descriptionCtrl.text.trim(),
      marketPrice: double.tryParse(_marketPriceCtrl.text) ?? 0,
      pmnPrice: 0, // PMN price field is hidden; always sent as 0.
      nativerPrice: double.tryParse(_nativerPriceCtrl.text) ?? 0,
      spuFromDate: _toApiDate(_spuFromDateCtrl.text),
      spuToDate: _toApiDate(_spuToDateCtrl.text),
      isNewProduct: widget.initialProduct?.isNewProduct ?? true,
      hasExistingPrice: widget.initialProduct?.hasExistingPrice ?? true,
    );

    widget.onAdd(product);
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: _cWhite,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _cGrayLight,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Icon(
                      _isEditMode ? Icons.edit_rounded : Icons.add_box_rounded,
                      color: _cPrimary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _isEditMode
                            ? 'Edit Combo Product'
                            : 'Add Product to Combo',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: _cInk,
                        ),
                      ),
                    ),
                    if (widget.pricingLocked)
                      Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _cWarning.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: _cWarning.withOpacity(0.3)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.lock_rounded,
                              size: 12,
                              color: _cWarning,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Pricing Locked',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: _cWarning,
                              ),
                            ),
                          ],
                        ),
                      ),
                    IconButton(
                      onPressed: widget.onCancel,
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: _cSub,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // ── Product Name with Suggestions ────────────────────
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Product Name *',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _cInk,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                TextFormField(
                                  controller: _productNameCtrl,
                                  decoration: InputDecoration(
                                    hintText: 'Enter product name',
                                    hintStyle: const TextStyle(
                                      fontSize: 12,
                                      color: _cSub,
                                    ),
                                    suffixIcon:
                                        _productNameCtrl.text.isNotEmpty
                                            ? IconButton(
                                              icon: const Icon(
                                                Icons.close_rounded,
                                                size: 16,
                                                color: _cSub,
                                              ),
                                              onPressed: () {
                                                _productNameCtrl.clear();
                                                setState(() {
                                                  _productSuggestions = [];
                                                  _showSuggestions = false;
                                                });
                                              },
                                            )
                                            : null,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8),
                                      borderSide: const BorderSide(
                                        color: _cBorder,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8),
                                      borderSide: const BorderSide(
                                        color: _cBorder,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8),
                                      borderSide: const BorderSide(
                                        color: _cPrimary,
                                        width: 1.5,
                                      ),
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                  ),
                                  validator:
                                      (v) =>
                                          v == null || v.trim().isEmpty
                                              ? 'Required'
                                              : null,
                                ),
                                if (_showSuggestions &&
                                    _productSuggestions.isNotEmpty)
                                  Container(
                                    margin: const EdgeInsets.only(top: 4),
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: _cWhite,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: _cBorder),
                                      boxShadow: [
                                        BoxShadow(
                                          color: _cInk.withOpacity(0.05),
                                          blurRadius: 8,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      children:
                                          _productSuggestions.take(6).map((p) {
                                            return ListTile(
                                              dense: true,
                                              title: Text(
                                                p['product_name']?.toString() ??
                                                    '',
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                              subtitle:
                                                  p['display_name'] != null
                                                      ? Text(
                                                        p['display_name']
                                                            .toString(),
                                                        style: const TextStyle(
                                                          fontSize: 11,
                                                          color: _cSub,
                                                        ),
                                                      )
                                                      : null,
                                              onTap:
                                                  () =>
                                                      _selectProductSuggestion(
                                                        p,
                                                      ),
                                            );
                                          }).toList(),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // ── Display Name ─────────────────────────────────────
                            _buildTextField(
                              controller: _displayNameCtrl,
                              label: 'Display Name',
                              hint: 'Enter display name',
                              required: true,
                            ),
                            const SizedBox(height: 12),

                            // ── Product Qty & Unit ──────────────────────────────
                            Row(
                              children: [
                                Expanded(
                                  child: _buildTextField(
                                    controller: _productQtyCtrl,
                                    label: 'Product Quantity',
                                    hint: '0.00',
                                    required: true,
                                    keyboardType: TextInputType.number,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(child: _buildUnitDropdown()),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // ── QS Product ───────────────────────────────────────
                            _buildQsProductDropdown(),
                            const SizedBox(height: 12),

                            // ── QS Qty & Unit (auto-calculated, disabled) ───────
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _buildTextField(
                                    controller: _qsQtyDisplayCtrl,
                                    label: 'QS Quantity',
                                    hint: 'Auto-calculated',
                                    enabled: false,
                                    hasError: _qsQtyError != null,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildTextField(
                                    controller: _qsUnitDisplayCtrl,
                                    label: 'QS Unit',
                                    hint: 'Auto-filled',
                                    enabled: false,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // ── Area ─────────────────────────────────────────────
                            _buildAreaDropdown(),
                            const SizedBox(height: 12),

                            // ── Description ──────────────────────────────────────
                            _buildTextField(
                              controller: _descriptionCtrl,
                              label: 'Description',
                              hint: 'Product description',
                              maxLines: 2,
                              required: true,
                            ),
                            const SizedBox(height: 12),

                            // ── Category ─────────────────────────────────────────
                            _buildCategoryDropdown(),
                            const SizedBox(height: 12),

                            // ── Tamil & Alias Name ──────────────────────────────
                            Row(
                              children: [
                                Expanded(
                                  child: _buildTextField(
                                    controller: _tamilNameCtrl,
                                    label: 'Tamil Name',
                                    hint: 'தமிழ் பெயர்',
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildTextField(
                                    controller: _aliasNameCtrl,
                                    label: 'Alias Name',
                                    hint: 'Alternative name',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // ── Pricing ──────────────────────────────────────────
                            // From/To Date row, then Nativer + MRP row.
                            // PMN price is hidden and always submitted as 0.
                            // Locked (uneditable) while the combo's SPU period
                            // is active; everything else in this form stays
                            // fully editable.
                            Row(
                              children: [
                                const Text(
                                  'Pricing',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: _cInk,
                                  ),
                                ),
                                if (widget.pricingLocked) ...[
                                  const SizedBox(width: 6),
                                  const Icon(
                                    Icons.lock_rounded,
                                    size: 13,
                                    color: _cWarning,
                                  ),
                                ],
                              ],
                            ),
                            if (widget.pricingLocked)
                              const Padding(
                                padding: EdgeInsets.only(top: 2),
                                child: Text(
                                  'Locked during the SPU period.',
                                  style: TextStyle(fontSize: 11, color: _cSub),
                                ),
                              ),
                            const SizedBox(height: 8),
                            Opacity(
                              opacity: widget.pricingLocked ? 0.6 : 1.0,
                              child: IgnorePointer(
                                ignoring: widget.pricingLocked,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: _buildDateField(
                                            controller: _spuFromDateCtrl,
                                            label: 'From Date',
                                            required: true,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: _buildDateField(
                                            controller: _spuToDateCtrl,
                                            label: 'To Date',
                                            required: true,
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
                                            required: true,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: _buildPriceField(
                                            controller: _marketPriceCtrl,
                                            label: 'MRP (Strike out Price)',
                                            required: true,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            // PMN Price field intentionally hidden; sent as 0 by default.
                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      // ── Submit Button ───────────────────────────────────
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton(
                          onPressed: _submitting ? null : _submitProduct,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _cPrimary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            elevation: 0,
                          ),
                          child:
                              _submitting
                                  ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                  : Text(
                                    _isEditMode
                                        ? 'Update Product'
                                        : 'Add to Combo',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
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

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    String? hint,
    int maxLines = 1,
    bool required = false,
    TextInputType? keyboardType,
    bool enabled = true,
    bool hasError = false,
  }) {
    final borderColor = hasError ? _cDanger : _cBorder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _cInk,
              ),
            ),
            if (required) const Text(' *', style: TextStyle(color: _cDanger)),
          ],
        ),
        const SizedBox(height: 4),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          enabled: enabled,
          style: TextStyle(
            fontSize: 13,
            color: hasError ? _cDanger : (enabled ? _cInk : _cSub),
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(fontSize: 12, color: _cSub),
            filled: !enabled,
            fillColor: _cBg,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: borderColor),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: borderColor),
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
          validator:
              required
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
    bool required = false,
    Color? labelColor,
    bool strikeThrough = false,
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
                color: labelColor ?? _cInk,
                decoration:
                    strikeThrough
                        ? TextDecoration.lineThrough
                        : TextDecoration.none,
              ),
            ),
            if (required) const Text(' *', style: TextStyle(color: _cDanger)),
          ],
        ),
        const SizedBox(height: 4),
        TextFormField(
          controller: controller,
          keyboardType: TextInputType.number,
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
          ),
          validator:
              required
                  ? (v) {
                    if (v == null || v.trim().isEmpty) return 'Required';
                    if (double.tryParse(v) == null) return 'Invalid number';
                    if (double.parse(v) < 0) return 'Must be positive';
                    return null;
                  }
                  : null,
        ),
      ],
    );
  }

  Widget _buildDateField({
    required TextEditingController controller,
    required String label,
    bool required = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _cInk,
              ),
            ),
            if (required) const Text(' *', style: TextStyle(color: _cDanger)),
          ],
        ),
        const SizedBox(height: 4),
        GestureDetector(
          onTap: () async {
            final date = await showDatePicker(
              context: context,
              initialDate: DateTime.now(),
              firstDate: DateTime(2020),
              lastDate: DateTime(2030),
            );
            if (date != null) {
              setState(() {
                controller.text = DateFormat('dd-MM-yyyy').format(date);
              });
            }
          },
          child: TextFormField(
            controller: controller,
            enabled: false,
            decoration: InputDecoration(
              hintText: 'dd-mm-yyyy',
              hintStyle: const TextStyle(fontSize: 12, color: _cSub),
              suffixIcon: const Icon(
                Icons.calendar_today_rounded,
                size: 16,
                color: _cSub,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _cBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _cBorder),
              ),
              disabledBorder: OutlineInputBorder(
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
            validator:
                required
                    ? (v) {
                      if (v == null || v.trim().isEmpty) return 'Required';
                      return null;
                    }
                    : null,
          ),
        ),
      ],
    );
  }

  // Generic searchable/autocomplete dropdown (mirrors the one on the main
  // Add Combo screen) used for all dropdowns inside this modal.
  Widget _buildAutocompleteDropdown<T extends Object>({
    required String label,
    required List<T> options,
    required String Function(T) getName,
    required String? selectedId,
    required String? selectedName,
    required void Function(T option) onSelected,
    bool required = false,
    String hint = 'Search...',
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _cInk,
              ),
            ),
            if (required)
              const Text(
                ' *',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _cDanger,
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (context, constraints) {
            return Autocomplete<T>(
              displayStringForOption: getName,
              initialValue: TextEditingValue(text: selectedName ?? ''),
              optionsBuilder: (TextEditingValue value) {
                if (value.text.isEmpty) return options;
                final q = value.text.toLowerCase();
                return options.where(
                  (o) => getName(o).toLowerCase().contains(q),
                );
              },
              onSelected: onSelected,
              fieldViewBuilder: (context, controller, focusNode, onSubmit) {
                return TextFormField(
                  controller: controller,
                  focusNode: focusNode,
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: const TextStyle(fontSize: 12, color: _cSub),
                    suffixIcon: const Icon(
                      Icons.arrow_drop_down_rounded,
                      color: _cSub,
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
                      borderSide: const BorderSide(
                        color: _cPrimary,
                        width: 1.5,
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  style: const TextStyle(fontSize: 13, color: _cInk),
                  validator:
                      required
                          ? (_) =>
                              (selectedId == null || selectedId.isEmpty)
                                  ? 'Required'
                                  : null
                          : null,
                );
              },
              optionsViewBuilder: (context, onSelectedCb, opts) {
                return Align(
                  alignment: Alignment.topLeft,
                  child: Material(
                    elevation: 4,
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: constraints.maxWidth,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 220),
                        child: ListView.builder(
                          padding: EdgeInsets.zero,
                          shrinkWrap: true,
                          itemCount: opts.length,
                          itemBuilder: (ctx, i) {
                            final opt = opts.elementAt(i);
                            return InkWell(
                              onTap: () => onSelectedCb(opt),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Text(
                                  getName(opt),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: _cInk,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildCategoryDropdown() {
    return _buildAutocompleteDropdown<Category>(
      label: 'Category',
      options: widget.categories,
      getName: (c) => c.name,
      selectedId: _selectedCategoryId,
      selectedName: _selectedCategoryName,
      required: true,
      hint: 'Search category',
      onSelected: (c) {
        setState(() {
          _selectedCategoryId = c.id;
          _selectedCategoryName = c.name;
        });
      },
    );
  }

  Widget _buildAreaDropdown() {
    return _buildAutocompleteDropdown<Area>(
      label: 'Area',
      options: widget.areas,
      getName: (a) => a.name,
      selectedId: _selectedAreaId,
      selectedName: _selectedAreaName,
      required: true,
      hint: 'Search area',
      onSelected: (a) {
        setState(() {
          _selectedAreaId = a.id;
          _selectedAreaName = a.name;
        });
      },
    );
  }

  Widget _buildUnitDropdown() {
    return _buildAutocompleteDropdown<Unit>(
      label: 'Unit',
      options: widget.units,
      getName: (u) => u.name,
      selectedId: _selectedUnitId,
      selectedName: _selectedUnitName,
      required: true,
      hint: 'Search unit',
      onSelected: (u) {
        setState(() {
          _selectedUnitId = u.id;
          _selectedUnitName = u.name;
          _recalculateQsQty();
        });
      },
    );
  }

  Widget _buildQsProductDropdown() {
    return _buildAutocompleteDropdown<QSProduct>(
      label: 'QS Product',
      options: widget.qsProducts,
      getName: (p) => p.name,
      selectedId: _selectedQsProductId,
      selectedName: _selectedQsProductName,
      required: true,
      hint: 'Search QS product',
      onSelected: (p) {
        setState(() {
          _selectedQsProductId = p.id;
          _selectedQsProductName = p.name;
          _selectedQsUnit = p.unit;
          _selectedQsUnitId = p.unitId;
          _qsUnitDisplayCtrl.text = p.unit;
          _recalculateQsQty();
        });
      },
    );
  }
}
