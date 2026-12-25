// add_product_component.dart
// ─────────────────────────────────────────────────────────────────────────────
// STANDALONE ADD PRODUCT COMPONENT (Two-step flow)
//   Can be used as a bottom sheet, dialog, or full screen
//   Pass QS product data + master data to use
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:typed_data';
import 'dart:ui' show instantiateImageCodec;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import 'AddProductScreen.dart';
import 'png_upload_guard.dart';
import 'product_icon_slots.dart';

// ─── Design tokens ──────────────────────────────────────────────────────────────
const Color _aBg = Color(0xFFF5F6FA);
const Color _aWhite = Color(0xFFFFFFFF);
const Color _aCard = Color(0xFFFFFFFF);
const Color _aBorder = Color(0xFFE8ECF2);
const Color _aInk = Color(0xFF0F1724);
const Color _aSub = Color(0xFF7A849A);
const Color _aPrimary = Color(0xFF2563EB);
const Color _aPrimaryDark = Color(0xFF1D4ED8);
const Color _aSuccess = Color(0xFF10B981);
const Color _aDanger = Color(0xFFEF4444);
const Color _aWarning = Color(0xFFF59E0B);
const Color _aInfo = Color(0xFF3B82F6);
const Color _aGray = Color(0xFF6B7280);
const Color _aGrayLight = Color(0xFFE5E7EB);
const double _aRadius = 12.0;

// ─── Category Visuals ──────────────────────────────────────────────────────────
class _CatVisual {
  final IconData icon;
  final Color color;
  const _CatVisual(this.icon, this.color);
}

const Map<String, _CatVisual> _categoryVisuals = {
  'PCID_00006': _CatVisual(Icons.eco_rounded, Color(0xFFEC4899)),
  'PCID_00004': _CatVisual(Icons.opacity_rounded, Color(0xFFF59E0B)),
  'PCID_00005': _CatVisual(Icons.grain_rounded, Color(0xFFA16207)),
  'PCID_00002': _CatVisual(Icons.grass_rounded, Color(0xFF16A34A)),
  'PCID_00003': _CatVisual(Icons.scatter_plot_rounded, Color(0xFFEA580C)),
};
const _CatVisual _defaultCatVisual = _CatVisual(
  Icons.storefront_rounded,
  _aPrimary,
);

// ─── Unit conversion mapping ──────────────────────────────────────────────────
const Map<String, List<String>> _unitConversions = {
  'UID_00001': ['UID_00001', 'UID_00005'], // KG ↔ GM
  'UID_00002': ['UID_00002', 'UID_00003'], // L ↔ ML
  'UID_00003': ['UID_00002', 'UID_00003'], // ML ↔ L
  'UID_00004': ['UID_00004'], // PCS only
  'UID_00005': ['UID_00001', 'UID_00005'], // GM ↔ KG
};

// ─── Category & Unit Models ──────────────────────────────────────────────────
class Cat {
  final String id;
  final String name;
  Cat({required this.id, required this.name});
}

class Unit {
  final String id;
  final String name;
  Unit({required this.id, required this.name});
}

class Area {
  final String id;
  final String name;
  Area({required this.id, required this.name});
}

// ─── STANDALONE COMPONENT ─────────────────────────────────────────────────────
class AddProductComponent extends StatefulWidget {
  // ── REQUIRED: QS Product Data ──────────────────────────────────────────
  final String qsProductId;
  final String qsProductName;
  final String qsUnit;
  final String qsUnitId;
  final String categoryId;
  final String categoryName;

  // ── REQUIRED: Master Data ──────────────────────────────────────────────
  final List<Cat> categories;
  final List<Unit> units;
  final List<Area> areas;

  // ── OPTIONAL: Edit Mode ────────────────────────────────────────────────
  final ExistingProduct? editProduct;

  // ── CALLBACKS ───────────────────────────────────────────────────────────
  final VoidCallback onProductAdded;
  final VoidCallback? onCancel;

  const AddProductComponent({
    super.key,
    required this.qsProductId,
    required this.qsProductName,
    required this.qsUnit,
    required this.qsUnitId,
    required this.categoryId,
    required this.categoryName,
    required this.categories,
    required this.units,
    required this.areas,
    required this.onProductAdded,
    this.onCancel,
    this.editProduct,
  });

  @override
  State<AddProductComponent> createState() => _AddProductComponentState();
}

class _AddProductComponentState extends State<AddProductComponent>
    with SingleTickerProviderStateMixin {
  final _api = ApiService();

  // ── Form state ──────────────────────────────────────────────────────────
  bool _showingForm = true;
  bool _isEditing = false;
  ExistingProduct? _editingOriginal;

  // ── Step navigation ──────────────────────────────────────────────────
  int _formStep = 0;
  static const _formSteps = ['Product', 'Pricing'];
  late final AnimationController _anim;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  final ScrollController _scrollCtrl = ScrollController();

  // ── Form controllers ──────────────────────────────────────────────────
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _displayNameCtrl;
  late final TextEditingController _tamilNameCtrl;
  late final TextEditingController _aliasNameCtrl;
  late final TextEditingController _descriptionCtrl;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _qsQtyCtrl;
  late final TextEditingController _minPriceCtrl;
  late final TextEditingController _maxPriceCtrl;

  // Price controllers
  late final TextEditingController _marketPriceCtrl;
  late final TextEditingController _pmnPriceCtrl;
  late final TextEditingController _nativerPriceCtrl;
  late final TextEditingController _offerPriceCtrl;
  late final TextEditingController _mrpPriceCtrl;
  late final TextEditingController _discountPriceCtrl;
  late final TextEditingController _discountPercentageCtrl;

  // ── Form values ──────────────────────────────────────────────────────
  String? _unitId;
  String? _unitName;
  String? _areaId;
  String? _areaName;
  String _type = 'Regular';
  // 0 = none, 1 = stock dependent listing, 2 = stock independent listing
  int _preorder = 0;
  bool _isInternalListing = true; // ticked by default
  bool _isAppListing = false;
  String _priceUpdateType = 'spu';

  // SPU fields
  String _spuFromDate = '';
  String _spuToDate = '';
  String _marketPrice = '';
  String _pmnPrice = '';
  String _nativerPrice = '';

  // Offer fields
  String _startDate = '';
  String _startTime = '00:00:00';
  String _endDate = '';
  String _endTime = '23:59:59';
  String _mrpPrice = '';
  String _offerPriceVal = '';
  String _discountPrice = '';
  String _discountPercentage = '';

  bool _submitting = false;
  String? _formError;

  // ── Icon ──────────────────────────────────────────────────────────────
  // Up to 4 icons: index 0 = Icon 1 (PID.png), 1 = Icon 2 (PID_2.png) ...
  // Saved icon file names of the product being edited (`product_image`).
  // null = unknown (add mode / API did not send it).
  List<String>? _imageFiles;
  // Original file name of each picked icon (sent as-is; the backend decides
  // the icon number, so no PID_2 / PID_3 naming is done in the app).
  final List<String> _iconNames = List<String>.filled(kMaxProductIcons, '');
  final List<Uint8List?> _iconSlots = List<Uint8List?>.filled(
    kMaxProductIcons,
    null,
  );
  bool get _hasPickedIcon => _iconSlots.any((b) => b != null);
  String? _editingProductId;

  // ── Computed getters ──────────────────────────────────────────────────
  bool get _isEditingMode => widget.editProduct != null;

  @override
  void initState() {
    super.initState();

    // Initialize controllers
    _nameCtrl = TextEditingController();
    _displayNameCtrl = TextEditingController();
    _tamilNameCtrl = TextEditingController();
    _aliasNameCtrl = TextEditingController();
    _descriptionCtrl = TextEditingController();
    _qtyCtrl = TextEditingController();
    _qsQtyCtrl = TextEditingController();
    _minPriceCtrl = TextEditingController();
    _maxPriceCtrl = TextEditingController();

    _marketPriceCtrl = TextEditingController(text: _marketPrice);
    _pmnPriceCtrl = TextEditingController(text: _pmnPrice);
    _nativerPriceCtrl = TextEditingController(text: _nativerPrice);
    _offerPriceCtrl = TextEditingController(text: _offerPriceVal);
    _mrpPriceCtrl = TextEditingController(text: _mrpPrice);
    _discountPriceCtrl = TextEditingController(text: _discountPrice);
    _discountPercentageCtrl = TextEditingController(text: _discountPercentage);

    // Listeners
    _marketPriceCtrl.addListener(() => _marketPrice = _marketPriceCtrl.text);
    _pmnPriceCtrl.addListener(() => _pmnPrice = _pmnPriceCtrl.text);
    _nativerPriceCtrl.addListener(() => _nativerPrice = _nativerPriceCtrl.text);
    _offerPriceCtrl.addListener(() {
      _offerPriceVal = _offerPriceCtrl.text;
      _calculateOfferDiscount();
    });
    _mrpPriceCtrl.addListener(() {
      _mrpPrice = _mrpPriceCtrl.text;
      _calculateOfferDiscount();
    });
    _displayNameCtrl.addListener(() => setState(() {}));
    _qtyCtrl.addListener(_calculateQsQty);

    // Animation
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _fade = CurvedAnimation(parent: _anim, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0.04, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _anim.forward();

    // Set default dates
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final nextYear = DateTime.now().add(const Duration(days: 365));
    _spuFromDate = today;
    _spuToDate = DateFormat('yyyy-MM-dd').format(nextYear);
    _startDate = today;
    _endDate = DateFormat('yyyy-MM-dd').format(nextYear);

    // Auto-fill from QS product data
    _nameCtrl.text = widget.qsProductName;
    _displayNameCtrl.text = widget.qsProductName;
    _unitId = widget.qsUnitId;
    _unitName = widget.qsUnit;

    // If editing, pre-fill with existing data
    if (_isEditingMode) {
      _loadEditData();
    }
  }

  void _loadEditData() {
    final p = widget.editProduct!;
    _isEditing = true;
    _editingOriginal = p;
    _editingProductId = p.id;
    _imageFiles = p.imageFiles == null ? null : List<String>.of(p.imageFiles!);

    _nameCtrl.text = p.name;
    _displayNameCtrl.text = p.displayName;
    _tamilNameCtrl.text = p.tamilName ?? '';
    _aliasNameCtrl.text = p.aliasName ?? '';
    _descriptionCtrl.text = p.description;

    _qtyCtrl.text =
        p.qty == p.qty.truncateToDouble()
            ? p.qty.toStringAsFixed(0)
            : p.qty.toStringAsFixed(3);
    _qsQtyCtrl.text = p.qsQty.toStringAsFixed(3);

    _unitId = p.unitId;
    _unitName = p.unit;
    _areaId = p.areaId;
    _areaName = p.area;
    _type = p.type.isNotEmpty ? p.type : 'Regular';
    _preorder = p.preorder;
    _isInternalListing = p.isInternalListing;
    _isAppListing = p.isAppListing;
    _minPriceCtrl.text = p.minPrice != null ? _trimNum(p.minPrice!) : '';
    _maxPriceCtrl.text = p.maxPrice != null ? _trimNum(p.maxPrice!) : '';

    if (p.spuPrice != null) {
      _priceUpdateType = 'spu';
      _marketPrice = p.spuPrice!.marketPrice.toStringAsFixed(2);
      _pmnPrice = p.spuPrice!.pmnPrice.toStringAsFixed(2);
      _nativerPrice = p.spuPrice!.nativerPrice.toStringAsFixed(2);
      _spuFromDate = _safeDateOrDefault(p.spuPrice!.fromDate, _spuFromDate);
      _spuToDate = _safeDateOrDefault(p.spuPrice!.toDate, _spuToDate);
    } else if (p.offerPrice != null) {
      _priceUpdateType = 'offer';
      _mrpPrice = p.offerPrice!.mrpPrice.toStringAsFixed(2);
      _offerPriceVal = p.offerPrice!.offerPrice.toStringAsFixed(2);
      _discountPrice = p.offerPrice!.discountPrice.toStringAsFixed(2);
      _discountPercentage = p.offerPrice!.discountPercentage.toStringAsFixed(2);
      _startDate = _safeDateOrDefault(p.offerPrice!.fromDate, _startDate);
      _endDate = _safeDateOrDefault(p.offerPrice!.toDate, _endDate);
      _startTime = p.offerPrice!.fromTime;
      _endTime = p.offerPrice!.toTime;
    } else {
      _priceUpdateType = 'No';
    }

    // Update controllers
    _marketPriceCtrl.text = _marketPrice;
    _pmnPriceCtrl.text = _pmnPrice;
    _nativerPriceCtrl.text = _nativerPrice;
    _offerPriceCtrl.text = _offerPriceVal;
    _mrpPriceCtrl.text = _mrpPrice;
    _discountPriceCtrl.text = _discountPrice;
    _discountPercentageCtrl.text = _discountPercentage;
  }

  String _safeDateOrDefault(String apiDate, String fallback) {
    if (apiDate.isEmpty) return fallback;
    try {
      DateFormat('yyyy-MM-dd').parseStrict(apiDate);
      return apiDate;
    } catch (_) {
      return fallback;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _displayNameCtrl.dispose();
    _tamilNameCtrl.dispose();
    _aliasNameCtrl.dispose();
    _descriptionCtrl.dispose();
    _qtyCtrl.dispose();
    _qsQtyCtrl.dispose();
    _minPriceCtrl.dispose();
    _maxPriceCtrl.dispose();
    _marketPriceCtrl.dispose();
    _pmnPriceCtrl.dispose();
    _nativerPriceCtrl.dispose();
    _offerPriceCtrl.dispose();
    _mrpPriceCtrl.dispose();
    _discountPriceCtrl.dispose();
    _discountPercentageCtrl.dispose();
    _anim.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _goFormStep(int step) {
    if (step == _formStep) return;
    _anim.reset();
    setState(() => _formStep = step);
    _anim.forward();
    _scrollCtrl.animateTo(
      0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  // ─── Unit Conversion ──────────────────────────────────────────────────
  void _calculateQsQty() {
    final productQty = double.tryParse(_qtyCtrl.text.trim()) ?? 0;
    if (_unitId == null || productQty <= 0) {
      setState(() => _qsQtyCtrl.text = '');
      return;
    }

    final compatible =
        _unitConversions[widget.qsUnitId]?.contains(_unitId!) ?? false;

    if (!compatible) {
      setState(() => _qsQtyCtrl.text = '⚠️ Incompatible units');
      return;
    }

    double qsQty = 0;
    final productUnitId = _unitId!;
    final qsUnitId = widget.qsUnitId;

    if (qsUnitId == 'UID_00001') {
      if (productUnitId == 'UID_00001')
        qsQty = productQty;
      else if (productUnitId == 'UID_00005')
        qsQty = productQty / 1000;
    } else if (qsUnitId == 'UID_00002') {
      if (productUnitId == 'UID_00002')
        qsQty = productQty;
      else if (productUnitId == 'UID_00003')
        qsQty = productQty / 1000;
    } else if (qsUnitId == 'UID_00003') {
      if (productUnitId == 'UID_00003')
        qsQty = productQty;
      else if (productUnitId == 'UID_00002')
        qsQty = productQty * 1000;
    } else if (qsUnitId == 'UID_00004') {
      if (productUnitId == 'UID_00004') qsQty = productQty;
    } else if (qsUnitId == 'UID_00005') {
      if (productUnitId == 'UID_00005')
        qsQty = productQty;
      else if (productUnitId == 'UID_00001')
        qsQty = productQty * 1000;
    }

    setState(() => _qsQtyCtrl.text = qsQty > 0 ? qsQty.toStringAsFixed(3) : '');
  }

  void _calculateOfferDiscount() {
    final mrp = double.tryParse(_mrpPrice) ?? 0;
    final offer = double.tryParse(_offerPriceVal) ?? 0;
    if (mrp > 0 && offer > 0 && offer < mrp) {
      final discount = mrp - offer;
      final pct = (discount / mrp) * 100;
      setState(() {
        _discountPrice = discount.toStringAsFixed(2);
        _discountPercentage = pct.toStringAsFixed(2);
      });
    } else {
      setState(() {
        _discountPrice = '';
        _discountPercentage = '';
      });
    }
    _discountPriceCtrl.text = _discountPrice;
    _discountPercentageCtrl.text = _discountPercentage;
  }

  // ─── Product Diff (for edit mode) ────────────────────────────────────
  bool _numChanged(String currentText, double original) {
    final current = double.tryParse(currentText.trim()) ?? 0;
    return (current - original).abs() > 0.001;
  }

  bool _productFieldsChanged() {
    final o = _editingOriginal;
    if (o == null) return true;
    if (_nameCtrl.text.trim() != o.name) return true;
    if (_displayNameCtrl.text.trim() != o.displayName) return true;
    if (_tamilNameCtrl.text.trim() != (o.tamilName ?? '')) return true;
    if (_aliasNameCtrl.text.trim() != (o.aliasName ?? '')) return true;
    if (_descriptionCtrl.text.trim() != o.description) return true;
    if (_numChanged(_qtyCtrl.text, o.qty)) return true;
    if ((_unitId ?? '') != o.unitId) return true;
    if ((_areaId ?? '') != o.areaId) return true;
    if (_preorder != o.preorder) return true;
    if (_isInternalListing != o.isInternalListing) return true;
    if (_isAppListing != o.isAppListing) return true;
    if (_numChanged(_minPriceCtrl.text, o.minPrice ?? 0)) return true;
    if (_numChanged(_maxPriceCtrl.text, o.maxPrice ?? 0)) return true;
    return false;
  }

  bool _priceFieldsChanged() {
    final o = _editingOriginal;
    if (o == null) return true;
    if (_isAppListing && _type != o.type) return true;

    final originalType =
        o.spuPrice != null ? 'spu' : (o.offerPrice != null ? 'offer' : 'No');
    if (_priceUpdateType != originalType) return true;

    if (_priceUpdateType == 'spu') {
      final spu = o.spuPrice!;
      if (_numChanged(_marketPriceCtrl.text, spu.marketPrice)) return true;
      if (_numChanged(_pmnPriceCtrl.text, spu.pmnPrice)) return true;
      if (_numChanged(_nativerPriceCtrl.text, spu.nativerPrice)) return true;
      if (_spuFromDate != spu.fromDate) return true;
      if (_spuToDate != spu.toDate) return true;
      return false;
    }
    if (_priceUpdateType == 'offer') {
      final offer = o.offerPrice!;
      if (_numChanged(_mrpPriceCtrl.text, offer.mrpPrice)) return true;
      if (_numChanged(_offerPriceCtrl.text, offer.offerPrice)) return true;
      if (_startDate != offer.fromDate) return true;
      if (_startTime != offer.fromTime) return true;
      if (_endDate != offer.toDate) return true;
      if (_endTime != offer.toTime) return true;
      return false;
    }
    return false;
  }

  String? _computeUpdateType() {
    final productChanged = _productFieldsChanged();
    final priceChanged = _priceFieldsChanged();
    if (productChanged && priceChanged) return 'both';
    if (priceChanged) return 'price';
    return null;
  }

  // ─── Icon Picker ──────────────────────────────────────────────────────
  Future<void> _pickIcon(int slot) async {
    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    final err = validatePngUpload(fileName: file.name, bytes: bytes);
    if (err != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(err), behavior: SnackBarBehavior.floating),
        );
      return;
    }
    setState(() {
      _iconSlots[slot - 1] = bytes;
      _iconNames[slot - 1] = file.name;
    });
  }

  void _clearPickedIcon(int slot) {
    setState(() {
      _iconSlots[slot - 1] = null;
      _iconNames[slot - 1] = '';
    });
  }

  // Uploads every chosen icon: PID.png, PID_2.png, PID_3.png, PID_4.png
  Future<bool> _safeUploadIcon(String productId) async {
    if (!_hasPickedIcon) return true;
    bool allOk = true;
    for (int i = 0; i < _iconSlots.length; i++) {
      final bytes = _iconSlots[i];
      if (bytes == null) continue;
      final slot = i + 1;
      try {
        await _api.uploadProductIcon(
          productId, // plain product id only (no _2 / _3)
          bytes,
          _iconNames[i], // original picked file name; backend handles the number
          // slot already has an icon -> send its current name from the list
          productImageName: existingIconName(_imageFiles, productId, slot),
        );
        markProductIconsChanged(); // new URL + clear cached image
        final updated = withUploadedIcon(_imageFiles, productId, slot);
        if (mounted) {
          setState(() => _imageFiles = updated);
        } else {
          _imageFiles = updated;
        }
      } catch (_) {
        allOk = false;
      }
    }
    return allOk;
  }

  DateTime? _combineDateTime(String date, String time) {
    try {
      final d = DateFormat('yyyy-MM-dd').parseStrict(date);
      final parts = time.split(':');
      final h = int.tryParse(parts.isNotEmpty ? parts[0] : '0') ?? 0;
      final m = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
      final s = int.tryParse(parts.length > 2 ? parts[2] : '0') ?? 0;
      return DateTime(d.year, d.month, d.day, h, m, s);
    } catch (_) {
      return null;
    }
  }

  // ─── Submit Form ──────────────────────────────────────────────────────
  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) return;
    if (_unitId == null) {
      setState(() => _formError = 'Please select a unit');
      return;
    }
    if (_areaId == null) {
      setState(() => _formError = 'Please select an area');
      return;
    }

    final qty = double.tryParse(_qtyCtrl.text.trim()) ?? 0;
    if (qty <= 0) {
      setState(() => _formError = 'Please enter a valid quantity');
      return;
    }

    final qsQty = double.tryParse(_qsQtyCtrl.text.trim()) ?? 0;
    if (qsQty <= 0) {
      setState(() => _formError = 'Invalid QS quantity');
      return;
    }

    if (_priceUpdateType == 'spu') {
      if (_spuFromDate.isEmpty ||
          _spuToDate.isEmpty ||
          _marketPrice.isEmpty ||
          _nativerPrice.isEmpty) {
        setState(() => _formError = 'Please fill all SPU fields');
        return;
      }
    } else if (_priceUpdateType == 'offer') {
      if (_startDate.isEmpty ||
          _startTime.isEmpty ||
          _endDate.isEmpty ||
          _endTime.isEmpty ||
          _mrpPrice.isEmpty ||
          _offerPriceVal.isEmpty) {
        setState(() => _formError = 'Please fill all Offer fields');
        return;
      }
      final mrp = double.tryParse(_mrpPrice) ?? 0;
      final offer = double.tryParse(_offerPriceVal) ?? 0;
      if (offer >= mrp) {
        setState(() => _formError = 'Offer price must be less than MRP');
        return;
      }
      final startDT = _combineDateTime(_startDate, _startTime);
      final endDT = _combineDateTime(_endDate, _endTime);
      if (startDT == null || endDT == null || !endDT.isAfter(startDT)) {
        setState(() => _formError = 'Offer end must be after start');
        return;
      }
    }

    setState(() {
      _submitting = true;
      _formError = null;
    });

    try {
      // Build price params
      final priceParams = <String, dynamic>{
        'source_type': _priceUpdateType,
        // Type (Regular / Live / Nativer) is only sent for App listed prices.
        if (_isAppListing && _priceUpdateType != 'No') 'type': _type,
      };

      if (_priceUpdateType == 'spu') {
        priceParams['market_price'] = double.tryParse(_marketPrice) ?? 0;
        priceParams['pmn_price'] = 0;
        priceParams['nativer_price'] = double.tryParse(_nativerPrice) ?? 0;
        priceParams['spu_from_date'] = _spuFromDate;
        priceParams['spu_to_date'] = _spuToDate;
      } else if (_priceUpdateType == 'offer') {
        priceParams['mrp_price'] = double.tryParse(_mrpPrice) ?? 0;
        priceParams['offer_price'] = double.tryParse(_offerPriceVal) ?? 0;
        priceParams['discount_price'] = double.tryParse(_discountPrice) ?? 0;
        priceParams['discount_percentage'] =
            double.tryParse(_discountPercentage) ?? 0;
        priceParams['start_date'] = _startDate;
        priceParams['start_time'] = _startTime;
        priceParams['end_date'] = _endDate;
        priceParams['end_time'] = _endTime;
      }

      // Build product params
      final productParams = <String, dynamic>{
        'product_name': _nameCtrl.text.trim(),
        'display_name': _displayNameCtrl.text.trim(),
        'tamil_name': _tamilNameCtrl.text.trim(),
        'alias_name': _aliasNameCtrl.text.trim(),
        'description': _descriptionCtrl.text.trim(),
        'category_id': widget.categoryId,
        'category_name': widget.categoryName,
        'unit_id': _unitId,
        'unit': _unitName ?? '',
        'product_qty': qty,
        'area_id': _areaId,
        'area': _areaName ?? '',
        'qs_product_id': widget.qsProductId,
        'qs_product_name': widget.qsProductName,
        'qs_unit': widget.qsUnit,
        'qs_qty': qsQty.toStringAsFixed(3),
        'preorder': _preorder, // 0 none, 1 stock dependent, 2 stock independent
        if (_minPriceCtrl.text.trim().isNotEmpty ||
            _maxPriceCtrl.text.trim().isNotEmpty)
          'price_range': {
            'min_price': double.tryParse(_minPriceCtrl.text.trim()) ?? 0,
            'max_price': double.tryParse(_maxPriceCtrl.text.trim()) ?? 0,
          },
        'is_internal_listing':
            _priceUpdateType == 'No' ? false : _isInternalListing,
        'is_app_listing': _priceUpdateType == 'No' ? false : _isAppListing,
      };

      final Map<String, dynamic> params;
      String? updateType;
      bool? iconUploadOk;

      if (_isEditingMode) {
        updateType = _computeUpdateType();
        if (updateType == 'price') {
          params = {
            'product_id': _editingProductId,
            'update_type': 'price',
            ...priceParams,
          };
        } else if (updateType == 'both') {
          params = {
            'product_id': _editingProductId,
            'update_type': 'both',
            ...productParams,
            ...priceParams,
          };
        } else {
          params = {'product_id': _editingProductId, ...productParams};
        }

        final futures = <Future>[
          _api.callApi(requestTag: 'update_product_with_price', vcon: params),
        ];
        if (_hasPickedIcon) {
          futures.add(_safeUploadIcon(_editingProductId!));
        }
        final results = await Future.wait(futures);
        final data = results[0] as Map<String, dynamic>;
        if (_hasPickedIcon) iconUploadOk = results[1] as bool;

        if (data['content'] != null && data['content']['error'] != true) {
          _showSuccess('Product updated successfully!', iconUploadOk);
        } else {
          setState(() {
            _formError =
                data['content']?['message']?.toString() ??
                'Failed to update product';
          });
        }
      } else {
        params = {...productParams, ...priceParams};
        final data = await _api.callApi(
          requestTag: 'create_product_with_price',
          vcon: params,
        );

        if (data['content'] != null && data['content']['error'] != true) {
          if (_hasPickedIcon) {
            final newProductId =
                data['content']?['product']?['product_id']?.toString();
            if (newProductId != null && newProductId.isNotEmpty) {
              iconUploadOk = await _safeUploadIcon(newProductId);
            }
          }
          _showSuccess('Product created successfully!', iconUploadOk);
        } else {
          setState(() {
            _formError =
                data['content']?['message']?.toString() ??
                'Failed to create product';
          });
        }
      }
    } catch (e) {
      setState(() => _formError = 'An error occurred: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showSuccess(String message, bool? iconUploadOk) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          iconUploadOk == false
              ? '$message (icon upload failed — you can retry later)'
              : message,
        ),
        backgroundColor: iconUploadOk == false ? _aWarning : _aSuccess,
        behavior: SnackBarBehavior.floating,
      ),
    );
    widget.onProductAdded();
  }

  // ─── Pickers ──────────────────────────────────────────────────────────
  Future<void> _showPicker({
    required String title,
    required List<MapEntry<String, String>> items,
    required String? selectedId,
    required void Function(String id, String name) onSelect,
  }) async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder:
          (_) => DraggableScrollableSheet(
            initialChildSize: 0.6,
            minChildSize: 0.3,
            maxChildSize: 0.9,
            expand: false,
            builder:
                (context, controller) => Container(
                  decoration: const BoxDecoration(
                    color: _aCard,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(22),
                    ),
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
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 10, 10),
                        child: Row(
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: _aInk,
                              ),
                            ),
                            const Spacer(),
                            IconButton(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 20,
                                color: _aSub,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child:
                            items.isEmpty
                                ? const Center(
                                  child: Text(
                                    'No options available',
                                    style: TextStyle(
                                      color: _aSub,
                                      fontSize: 13,
                                    ),
                                  ),
                                )
                                : ListView.separated(
                                  controller: controller,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  itemCount: items.length,
                                  separatorBuilder:
                                      (_, __) => const Divider(
                                        height: 1,
                                        color: _aBorder,
                                      ),
                                  itemBuilder: (_, i) {
                                    final item = items[i];
                                    final selected = item.key == selectedId;
                                    return ListTile(
                                      title: Text(
                                        item.value,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight:
                                              selected
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                          color: selected ? _aPrimary : _aInk,
                                        ),
                                      ),
                                      trailing:
                                          selected
                                              ? const Icon(
                                                Icons.check_circle_rounded,
                                                color: _aPrimary,
                                                size: 20,
                                              )
                                              : null,
                                      onTap: () {
                                        onSelect(item.key, item.value);
                                        Navigator.pop(context);
                                      },
                                    );
                                  },
                                ),
                      ),
                    ],
                  ),
                ),
          ),
    );
  }

  void _pickUnit() => _showPicker(
    title: 'Select Unit',
    items: widget.units.map((u) => MapEntry(u.id, u.name)).toList(),
    selectedId: _unitId,
    onSelect:
        (id, name) => setState(() {
          _unitId = id;
          _unitName = name;
          _calculateQsQty();
        }),
  );

  void _pickArea() => _showPicker(
    title: 'Select Area',
    items: widget.areas.map((a) => MapEntry(a.id, a.name)).toList(),
    selectedId: _areaId,
    onSelect:
        (id, name) => setState(() {
          _areaId = id;
          _areaName = name;
        }),
  );

  Future<void> _pickDate(
    String current,
    void Function(String) onChanged,
  ) async {
    DateTime initial;
    try {
      initial = DateFormat('yyyy-MM-dd').parseStrict(current);
    } catch (_) {
      initial = DateTime.now();
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(primary: _aPrimary),
            ),
            child: child!,
          ),
    );
    if (picked != null) {
      onChanged(DateFormat('yyyy-MM-dd').format(picked));
    }
  }

  Future<void> _pickTime(
    String current,
    void Function(String) onChanged,
  ) async {
    final parts = current.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.isNotEmpty ? parts[0] : '0') ?? 0,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(primary: _aPrimary),
            ),
            child: child!,
          ),
    );
    if (picked != null) {
      final h = picked.hour.toString().padLeft(2, '0');
      final m = picked.minute.toString().padLeft(2, '0');
      onChanged('$h:$m:00');
    }
  }

  String _displayDate(String stored) {
    if (stored.isEmpty) return '';
    try {
      final d = DateFormat('yyyy-MM-dd').parseStrict(stored);
      return DateFormat('dd-MM-yyyy').format(d);
    } catch (_) {
      return stored;
    }
  }

  // ─── Build ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _aWhite,
      appBar: _buildAppBar(),
      body: _buildForm(),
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
        onPressed: widget.onCancel ?? () => Navigator.pop(context),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _isEditingMode ? 'Edit Product' : 'Add Product',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _aInk,
              letterSpacing: -0.3,
            ),
          ),
          Text(
            widget.qsProductName,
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

  Widget _buildForm() {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFF8F9FC),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              // Handle
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDDE1EA),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 20, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isEditingMode ? 'Edit Product' : 'Add New Product',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: _aInk,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Step ${_formStep + 1} of ${_formSteps.length} · '
                            '${_formStep == 0 ? 'Fill in product details' : 'Set the price'}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: _aSub,
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: widget.onCancel ?? () => Navigator.pop(context),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEF0F5),
                          borderRadius: BorderRadius.circular(10),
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
              // Live preview
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: _buildPreviewCard(),
              ),
              const SizedBox(height: 14),
              // Step tabs
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF0F6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    children: List.generate(_formSteps.length, (i) {
                      final active = _formStep == i;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => _goFormStep(i),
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
                                    i == 0
                                        ? Icons.inventory_2_outlined
                                        : Icons.payments_outlined,
                                    size: 14,
                                    color: active ? _aPrimary : _aSub,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    _formSteps[i],
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight:
                                          active
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                      color: active ? _aInk : _aSub,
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
                ),
              ),
              const SizedBox(height: 12),
              // Body
              Expanded(
                child: FadeTransition(
                  opacity: _fade,
                  child: SlideTransition(
                    position: _slide,
                    child: SingleChildScrollView(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      child:
                          _formStep == 0
                              ? _buildProductStep()
                              : _buildPricingStep(),
                    ),
                  ),
                ),
              ),
              // Error
              if (_formError != null)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _aDanger.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _aDanger.withOpacity(0.2)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: _aDanger,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _formError!,
                          style: const TextStyle(
                            color: _aDanger,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              // Bottom bar
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8F9FC),
                  border: Border(top: BorderSide(color: Color(0xFFEBEDF4))),
                ),
                child: Row(
                  children: [
                    if (_formStep > 0)
                      Expanded(
                        child: _OBtn(
                          label: 'Back',
                          icon: Icons.arrow_back_rounded,
                          onTap: () => _goFormStep(_formStep - 1),
                        ),
                      )
                    else
                      Expanded(
                        child: _OBtn(
                          label: 'Cancel',
                          icon: Icons.close_rounded,
                          onTap:
                              widget.onCancel ?? () => Navigator.pop(context),
                        ),
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child:
                          _formStep < _formSteps.length - 1
                              ? _PBtn(
                                label: 'Continue',
                                icon: Icons.arrow_forward_rounded,
                                isLoading: false,
                                onTap: () => _goFormStep(_formStep + 1),
                              )
                              : _PBtn(
                                label:
                                    _isEditingMode
                                        ? 'Update Product'
                                        : 'Save Product',
                                icon: Icons.check_rounded,
                                isLoading: _submitting,
                                onTap: _submitting ? null : _submitForm,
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

  // ─── Preview Card ──────────────────────────────────────────────────────
  Widget _buildPreviewCard() {
    final displayName = _displayNameCtrl.text.trim();
    final productName = _nameCtrl.text.trim();
    final name =
        displayName.isNotEmpty
            ? displayName
            : (productName.isNotEmpty ? productName : 'Your product name');
    final hasName = displayName.isNotEmpty || productName.isNotEmpty;

    final qty = _qtyCtrl.text.trim();
    final unit = _unitName ?? '';
    final hasQty = qty.isNotEmpty && unit.isNotEmpty;

    double? price;
    double? struckPrice;
    Color priceColor = _aSub;
    if (_priceUpdateType == 'spu') {
      price = double.tryParse(_nativerPrice);
      struckPrice = double.tryParse(_marketPrice);
      priceColor = _aPrimary;
    } else if (_priceUpdateType == 'offer') {
      price = double.tryParse(_offerPriceVal);
      struckPrice = double.tryParse(_mrpPrice);
      priceColor = _aSuccess;
    }
    final hasPrice = price != null && price > 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: _aPrimary.withOpacity(0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _aPrimary.withOpacity(0.16)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: hasName ? _aInk : _aSub.withOpacity(0.6),
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hasQty ? '$qty $unit' : 'Qty · Unit',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: hasQty ? _aSub : _aSub.withOpacity(0.6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                hasPrice ? '₹${price!.toStringAsFixed(2)}' : '₹ —',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: hasPrice ? priceColor : _aSub.withOpacity(0.6),
                  letterSpacing: -0.3,
                  height: 1,
                ),
              ),
              if (struckPrice != null && struckPrice > 0) ...[
                const SizedBox(height: 2),
                Text(
                  '₹${struckPrice.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: _aSub,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ─── Product Step ──────────────────────────────────────────────────────
  Widget _buildProductStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Name fields
        _fCard(
          important: true,
          children: [
            _sField(
              ctrl: _nameCtrl,
              label: 'Product Name',
              required: true,
              icon: Icons.inventory_2_outlined,
              validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
            ),
            _fDiv(),
            _sField(
              ctrl: _displayNameCtrl,
              label: 'Display Name',
              required: true,
              icon: Icons.label_outline_rounded,
              validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Qty & Unit
        _fCard(
          important: true,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: _sField(
                    ctrl: _qtyCtrl,
                    label: 'Product Qty',
                    required: true,
                    icon: Icons.scale_outlined,
                    emphasize: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    validator: (v) {
                      final val = double.tryParse(v?.trim() ?? '');
                      if (val == null || val <= 0) return 'Invalid qty';
                      return null;
                    },
                  ),
                ),
                SizedBox(width: 14),
                Expanded(
                  flex: 2,
                  child: GestureDetector(
                    onTap: _pickUnit,
                    child: AbsorbPointer(
                      child: _sField(
                        ctrl: TextEditingController(text: _unitName ?? ''),
                        label: 'Product Unit',
                        required: true,
                        icon: Icons.straighten_rounded,
                        suffix: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: _aSub,
                        ),
                        validator: (_) => _unitId == null ? 'Select' : null,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            _fDiv(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: _sField(
                    ctrl: _qsQtyCtrl,
                    label: 'QS Qty (auto)',
                    readOnly: true,
                    icon: Icons.calculate_outlined,
                  ),
                ),
                SizedBox(width: 14),
                Expanded(
                  flex: 2,
                  child: _sField(
                    ctrl: TextEditingController(text: widget.qsUnit),
                    label: 'QS Unit',
                    readOnly: true,
                    icon: Icons.straighten_rounded,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Area & Pre-order
        _fCard(
          important: true,
          children: [
            GestureDetector(
              onTap: _pickArea,
              child: AbsorbPointer(
                child: _sField(
                  ctrl: TextEditingController(text: _areaName ?? ''),
                  label: 'Area',
                  required: true,
                  icon: Icons.place_outlined,
                  suffix: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: _aSub,
                  ),
                  validator: (_) => _areaId == null ? 'Select an area' : null,
                ),
              ),
            ),
            _fDiv(),
            _listingTypeCard(
              icon: Icons.inventory_2_outlined,
              title: 'Listing Type',
              value: _preorder,
              options: const {
                1: 'Stock dependent listing',
                2: 'Stock independent listing',
              },
              onChanged: (v) => setState(() => _preorder = v),
            ),
            _fDiv(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _sField(
                    ctrl: _minPriceCtrl,
                    label: 'Min Price',
                    icon: Icons.currency_rupee_rounded,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    validator: _validatePriceRange,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _sField(
                    ctrl: _maxPriceCtrl,
                    label: 'Max Price',
                    icon: Icons.currency_rupee_rounded,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    validator: _validatePriceRange,
                  ),
                ),
              ],
            ),
            // "No Price" → nothing to list, so listing options are hidden.
            if (_priceUpdateType != 'No') ...[
              _fDiv(),
              _checkboxCard(
                icon: Icons.business_center_outlined,
                title: 'Internal Listing',
                value: _isInternalListing,
                onChanged: (v) => setState(() => _isInternalListing = v),
              ),
              _fDiv(),
              _checkboxCard(
                icon: Icons.phone_android_rounded,
                title: 'App Listing',
                value: _isAppListing,
                onChanged: (v) => setState(() => _isAppListing = v),
              ),
              // Type only matters when the product is listed on the App.
              if (_isAppListing) ...[
                _fDiv(),
                _radioGroupLabel('Type'),
                _radioGroupCard(
                  title: 'Type',
                  options: const [
                    MapEntry('Regular', 'Regular'),
                    MapEntry('Live', 'Live'),
                    MapEntry('Nativer', 'Nativer'),
                  ],
                  groupValue: _type,
                  onChanged: (v) => setState(() => _type = v),
                ),
              ],
            ],
          ],
        ),
        const SizedBox(height: 14),

        // Tamil & Alias
        _sField(
          ctrl: _tamilNameCtrl,
          label: 'Tamil Name',
          icon: Icons.translate_rounded,
        ),
        const SizedBox(height: 12),
        _sField(
          ctrl: _aliasNameCtrl,
          label: 'Alias Name',
          icon: Icons.short_text_rounded,
        ),
        const SizedBox(height: 14),

        // Description
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 7),
          child: Row(
            children: [
              const Text(
                'Description',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: _aInk,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '(optional)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: _aSub.withOpacity(0.8),
                ),
              ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
          ),
          child: TextFormField(
            controller: _descriptionCtrl,
            maxLines: 3,
            style: const TextStyle(
              fontSize: 15,
              color: _aGray,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              hintText: 'Add any additional notes…',
              hintStyle: TextStyle(fontSize: 14, color: _aSub.withOpacity(0.6)),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(16),
            ),
          ),
        ),
        const SizedBox(height: 14),
        _buildIconPicker(),
      ],
    );
  }

  // ─── Icon Picker ──────────────────────────────────────────────────────
  Widget _buildIconPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 7),
          child: Row(
            children: [
              const Text(
                'Product Icon',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: _aInk,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '(optional)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: _aSub.withOpacity(0.8),
                ),
              ),
            ],
          ),
        ),
        ProductIconSlotsPicker(
          picked: _iconSlots,
          existingProductId: _isEditingMode ? _editingProductId : null,
          existingImages: _imageFiles,
          onPick: _pickIcon,
          onClear: _clearPickedIcon,
        ),
      ],
    );
  }

  // ─── Pricing Step ─────────────────────────────────────────────────────
  Widget _buildPricingStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Price Type
        _radioGroupLabel('Price Type'),
        _radioGroupCard(
          title: 'Price Type',
          options: const [
            MapEntry('spu', 'Regular'),
            MapEntry('offer', 'Deal'),
            MapEntry('No', 'No Price'),
          ],
          groupValue: _priceUpdateType,
          colors: const {'spu': _aPrimary, 'offer': _aSuccess, 'No': _aInk},
          onChanged:
              (v) => setState(() {
                final wasNoPrice = _priceUpdateType == 'No';
                _priceUpdateType = v;
                // No Price → no App / Internal listing.
                if (v == 'No') {
                  _isAppListing = false;
                  _isInternalListing = false;
                } else if (wasNoPrice) {
                  _isInternalListing = true; // ticked by default again
                }
              }),
        ),
        const SizedBox(height: 16),

        // SPU fields
        if (_priceUpdateType == 'spu') ...[
          _fCard(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _sField(
                      ctrl: _nativerPriceCtrl,
                      label: 'Nativer Price',
                      required: true,
                      icon: Icons.local_offer_outlined,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator:
                          (v) =>
                              (double.tryParse(v ?? '') ?? 0) <= 0
                                  ? 'Required'
                                  : null,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _sField(
                      ctrl: _marketPriceCtrl,
                      label: 'MRP',
                      required: true,
                      icon: Icons.trending_up_rounded,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator:
                          (v) =>
                              (double.tryParse(v ?? '') ?? 0) <= 0
                                  ? 'Required'
                                  : null,
                    ),
                  ),
                ],
              ),
              _fDiv(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _dateField(
                      _spuFromDate,
                      (v) => _spuFromDate = v,
                      'Valid From',
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _dateField(
                      _spuToDate,
                      (v) => _spuToDate = v,
                      'Valid To',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],

        // Offer fields
        if (_priceUpdateType == 'offer') ...[
          _fCard(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _sField(
                      ctrl: _offerPriceCtrl,
                      label: 'Offer Price',
                      required: true,
                      icon: Icons.local_offer_outlined,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (v) {
                        final val = double.tryParse(v ?? '') ?? 0;
                        if (val <= 0) return 'Required';
                        final mrp = double.tryParse(_mrpPrice) ?? 0;
                        if (val >= mrp) return 'Must be < MRP';
                        return null;
                      },
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _sField(
                      ctrl: _mrpPriceCtrl,
                      label: 'MRP',
                      required: true,
                      icon: Icons.receipt_long_outlined,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator:
                          (v) =>
                              (double.tryParse(v ?? '') ?? 0) <= 0
                                  ? 'Required'
                                  : null,
                    ),
                  ),
                ],
              ),
              _fDiv(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _sField(
                      ctrl: _discountPriceCtrl,
                      label: 'Discount',
                      readOnly: true,
                      icon: Icons.discount_outlined,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _sField(
                      ctrl: _discountPercentageCtrl,
                      label: 'Discount %',
                      readOnly: true,
                      icon: Icons.percent_rounded,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          _fCard(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _timeField(
                      _startTime,
                      (v) => setState(() => _startTime = v),
                      'Offer Start Time',
                      required: true,
                      accentColor: _aSuccess,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _dateField(
                      _startDate,
                      (v) => setState(() => _startDate = v),
                      'Offer Start Date',
                      accentColor: _aSuccess,
                    ),
                  ),
                ],
              ),
              _fDiv(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _timeField(
                      _endTime,
                      (v) => setState(() => _endTime = v),
                      'Offer End Time',
                      required: true,
                      accentColor: _aDanger,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _dateField(
                      _endDate,
                      (v) => setState(() => _endDate = v),
                      'Offer End Date',
                      accentColor: _aDanger,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],

        if (_priceUpdateType == 'No')
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _aSub.withOpacity(0.06),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Center(
              child: Text(
                'No price will be set. You can update pricing later.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: _aSub,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ─── Form Helpers ──────────────────────────────────────────────────────

  Widget _dateField(
    String value,
    void Function(String) onChanged,
    String label, {
    Color accentColor = _aPrimary,
  }) {
    return GestureDetector(
      onTap: () => _pickDate(value, onChanged),
      child: AbsorbPointer(
        child: _sField(
          ctrl: TextEditingController(text: _displayDate(value)),
          label: label,
          required: true,
          icon: Icons.calendar_today_outlined,
          suffix: Icon(
            Icons.calendar_month_rounded,
            size: 18,
            color: accentColor,
          ),
          keyboardType: TextInputType.datetime,
        ),
      ),
    );
  }

  Widget _timeField(
    String value,
    void Function(String) onChanged,
    String label, {
    bool required = false,
    Color accentColor = _aPrimary,
  }) {
    return GestureDetector(
      onTap: () => _pickTime(value, onChanged),
      child: AbsorbPointer(
        child: _sField(
          ctrl: TextEditingController(text: value),
          label: label,
          required: required,
          icon: Icons.access_time_rounded,
          suffix: Icon(Icons.access_time_rounded, size: 18, color: accentColor),
          keyboardType: TextInputType.datetime,
        ),
      ),
    );
  }

  Widget _radioGroupCard({
    required String title,
    required List<MapEntry<String, String>> options,
    required String groupValue,
    required void Function(String) onChanged,
    Map<String, Color>? colors,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
      ),
      child: Row(
        children:
            options
                .map(
                  (e) => Expanded(
                    child: _radioOption(
                      value: e.key,
                      label: e.value,
                      groupValue: groupValue,
                      activeColor: colors?[e.key] ?? _aPrimary,
                      onChanged: onChanged,
                    ),
                  ),
                )
                .toList(),
      ),
    );
  }

  Widget _radioOption({
    required String value,
    required String label,
    required String groupValue,
    required void Function(String) onChanged,
    Color activeColor = _aPrimary,
  }) {
    final selected = value == groupValue;
    return GestureDetector(
      onTap: () => onChanged(value),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.only(right: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 30,
              height: 30,
              child: Radio<String>(
                value: value,
                groupValue: groupValue,
                onChanged: (v) => onChanged(v!),
                activeColor: activeColor,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? activeColor : _aInk,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _radioGroupLabel(String title, {bool required = true}) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 7),
    child: Row(
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: _aInk,
            letterSpacing: -0.1,
          ),
        ),
        if (required) ...[
          const SizedBox(width: 2),
          const Text(
            '*',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _aDanger,
            ),
          ),
        ],
      ],
    ),
  );

  String _trimNum(double v) =>
      v == v.truncateToDouble() ? v.toStringAsFixed(0) : v.toString();

  /// Validates min/max price pair. Both optional, but if both are given
  /// min must not exceed max, and if one is given the other is required.
  String? _validatePriceRange(String? _) {
    final minT = _minPriceCtrl.text.trim();
    final maxT = _maxPriceCtrl.text.trim();
    if (minT.isEmpty && maxT.isEmpty) return null;
    final mn = double.tryParse(minT);
    final mx = double.tryParse(maxT);
    if (mn == null || mx == null) return 'Enter both min & max';
    if (mn > mx) return 'Min must be ≤ max';
    return null;
  }

  /// Radio options; tapping the selected option again clears it (value 0).
  Widget _listingTypeCard({
    required IconData icon,
    required String title,
    required int value,
    required Map<int, String> options,
    required void Function(int) onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: _aSub),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  color: _aInk,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '(optional)',
                style: TextStyle(fontSize: 12, color: _aSub.withOpacity(0.8)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final e in options.entries)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => onChanged(value == e.key ? 0 : e.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Icon(
                      value == e.key
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      size: 22,
                      color: value == e.key ? _aPrimary : _aSub,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        e.value,
                        style: const TextStyle(
                          fontSize: 14,
                          color: _aInk,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _checkboxCard({
    required IconData icon,
    required String title,
    required bool value,
    required void Function(bool) onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 4, 10, 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: _aSub),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                color: _aInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Checkbox(
            value: value,
            activeColor: _aPrimary,
            onChanged: (v) => onChanged(v ?? false),
          ),
        ],
      ),
    );
  }

  Widget _toggleCard({
    required IconData icon,
    required String title,
    required bool value,
    required void Function(bool) onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: _aSub),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                color: _aInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Switch(value: value, onChanged: onChanged, activeColor: _aPrimary),
        ],
      ),
    );
  }

  Widget _fCard({required List<Widget> children, bool important = false}) =>
      Column(children: children);

  Widget _fDiv() => const SizedBox(height: 10);

  Widget _sField({
    required TextEditingController ctrl,
    required String label,
    bool required = false,
    required IconData icon,
    Widget? suffix,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    bool readOnly = false,
    String? Function(String?)? validator,
    bool emphasize = false,
  }) {
    final Color typedColor = readOnly ? _aSub : (required ? _aInk : _aGray);
    final FontWeight typedWeight = required ? FontWeight.w600 : FontWeight.w500;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 7),
          child: Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: _aInk,
                  letterSpacing: -0.1,
                ),
              ),
              if (required) ...[
                const SizedBox(width: 2),
                const Text(
                  '*',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _aDanger,
                  ),
                ),
              ],
              if (!required && !readOnly) ...[
                const SizedBox(width: 4),
                Text(
                  '(optional)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: _aSub.withOpacity(0.8),
                  ),
                ),
              ],
            ],
          ),
        ),
        TextFormField(
          controller: ctrl,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          readOnly: readOnly,
          style: TextStyle(
            fontSize: 15,
            color: typedColor,
            fontWeight: typedWeight,
          ),
          validator: validator,
          decoration: InputDecoration(
            hintText: label,
            hintStyle: TextStyle(
              fontSize: 14,
              color: _aSub.withOpacity(0.6),
              fontWeight: FontWeight.w500,
            ),
            suffixIcon:
                suffix != null
                    ? Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: suffix,
                    )
                    : null,
            suffixIconConstraints: const BoxConstraints(
              minWidth: 0,
              minHeight: 0,
            ),
            filled: true,
            fillColor: readOnly ? const Color(0xFFF5F6FA) : Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(
                color: Color(0xFFE3E7EF),
                width: 1.2,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(
                color: Color(0xFFE3E7EF),
                width: 1.2,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _aPrimary, width: 1.6),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _aDanger, width: 1.4),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _aDanger, width: 1.6),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            errorStyle: const TextStyle(fontSize: 10.5, height: 0.9),
          ),
        ),
      ],
    );
  }
}

// ─── Button Helpers ──────────────────────────────────────────────────────────
class _OBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  const _OBtn({required this.label, required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE0E4EF), width: 1.5),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: _aSub),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _aInk,
            ),
          ),
        ],
      ),
    ),
  );
}

class _PBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isLoading;
  final VoidCallback? onTap;
  const _PBtn({
    required this.label,
    required this.icon,
    required this.isLoading,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: 48,
      decoration: BoxDecoration(
        gradient:
            onTap == null
                ? null
                : const LinearGradient(
                  colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
        color: onTap == null ? _aGrayLight : null,
        borderRadius: BorderRadius.circular(14),
        boxShadow:
            onTap == null
                ? []
                : [
                  BoxShadow(
                    color: _aPrimary.withOpacity(0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
      ),
      child:
          isLoading
              ? const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                ),
              )
              : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: onTap == null ? _aSub : Colors.white,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    icon,
                    size: 16,
                    color: onTap == null ? _aSub : Colors.white,
                  ),
                ],
              ),
    ),
  );
}

// ─── Add these model classes below ──────────────────────────────────────────

// ─── SpuPrice ───────────────────────────────────────────────────────────
class SpuPrice {
  final String spuId;
  final double marketPrice;
  final double pmnPrice;
  final double nativerPrice;
  final String fromDate;
  final String toDate;

  const SpuPrice({
    this.spuId = '',
    required this.marketPrice,
    this.pmnPrice = 0,
    required this.nativerPrice,
    this.fromDate = '',
    this.toDate = '',
  });

  factory SpuPrice.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    return SpuPrice(
      spuId: j['spu_id']?.toString() ?? '',
      marketPrice: d(j['market_price']),
      pmnPrice: d(j['pmn_price']),
      nativerPrice: d(j['nativer_price']),
      fromDate: j['spu_from_date']?.toString() ?? '',
      toDate: j['spu_to_date']?.toString() ?? '',
    );
  }
}

// ─── OfferPrice ─────────────────────────────────────────────────────────
class OfferPrice {
  final String offerId;
  final double mrpPrice;
  final double offerPrice;
  final double discountPrice;
  final double discountPercentage;
  final String fromDate;
  final String toDate;
  final String fromTime;
  final String toTime;

  const OfferPrice({
    this.offerId = '',
    required this.mrpPrice,
    required this.offerPrice,
    this.discountPrice = 0,
    required this.discountPercentage,
    this.fromDate = '',
    this.toDate = '',
    this.fromTime = '00:00:00',
    this.toTime = '23:59:59',
  });

  factory OfferPrice.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    return OfferPrice(
      offerId: j['offer_id']?.toString() ?? '',
      mrpPrice: d(j['mrp_price']),
      offerPrice: d(j['offer_price']),
      discountPrice: d(j['discount_price']),
      discountPercentage: d(j['discount_percentage']),
      fromDate:
          j['offer_from_date']?.toString() ?? j['start_date']?.toString() ?? '',
      toDate: j['offer_to_date']?.toString() ?? j['end_date']?.toString() ?? '',
      fromTime:
          j['offer_from_time']?.toString() ??
          j['start_time']?.toString() ??
          '00:00:00',
      toTime:
          j['offer_to_time']?.toString() ??
          j['end_time']?.toString() ??
          '23:59:59',
    );
  }
}

// ─── ExistingProduct ────────────────────────────────────────────────────
class ExistingProduct {
  final String id;
  final String name;
  final String displayName;
  final String? tamilName;
  final String? aliasName;
  final String categoryId;
  final String categoryName;
  final String unitId;
  final String unit;
  final double qty;
  final double qsQty;
  final String qsUnit;
  final String qsProductId;
  final String qsProductName;
  final String areaId;
  final String area;
  final String type;
  final bool isActive;
  final bool isHidden;

  /// 0 = none, 1 = stock dependent listing, 2 = stock independent listing
  final int preorder;
  final double? minPrice;
  final double? maxPrice;
  final bool isInternalListing;
  final bool isAppListing;
  final String description;
  final SpuPrice? spuPrice;
  final OfferPrice? offerPrice;
  final double? latestUnitPrice;
  final double? latestPurchasePrice;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Saved icon file names (`product_image`); null = API did not send it.
  final List<String>? imageFiles;

  ExistingProduct({
    required this.id,
    required this.name,
    required this.displayName,
    this.tamilName,
    this.aliasName,
    this.categoryId = '',
    this.categoryName = '',
    this.unitId = '',
    required this.unit,
    required this.qty,
    this.qsQty = 0,
    this.qsUnit = '',
    this.qsProductId = '',
    this.qsProductName = '',
    this.areaId = '',
    this.area = '',
    required this.type,
    required this.isActive,
    this.isHidden = false,
    this.preorder = 0,
    this.minPrice,
    this.maxPrice,
    this.isInternalListing = false,
    this.isAppListing = false,
    required this.description,
    this.spuPrice,
    this.offerPrice,
    this.latestUnitPrice,
    this.latestPurchasePrice,
    this.createdAt,
    this.updatedAt,
    this.imageFiles,
  });

  String get qtyLabel {
    final qtyStr =
        qty == qty.roundToDouble() ? qty.toStringAsFixed(0) : qty.toString();
    final u = unit.trim().toLowerCase();
    String abbrev;
    if (u.startsWith('kg')) {
      abbrev = 'kg';
    } else if (u.startsWith('gram')) {
      abbrev = 'g';
    } else if (u.startsWith('litre') || u.startsWith('liter')) {
      abbrev = 'l';
    } else if (u.startsWith('ml')) {
      abbrev = 'ml';
    } else if (u.startsWith('piece') || u.startsWith('pcs')) {
      abbrev = 'pcs';
    } else {
      abbrev = unit;
    }
    return '$qtyStr$abbrev';
  }

  double? get displayPrice {
    if (offerPrice != null) return offerPrice!.offerPrice;
    if (spuPrice != null) return spuPrice!.nativerPrice;
    return null;
  }

  double? get strikePrice {
    if (offerPrice != null) return offerPrice!.mrpPrice;
    if (spuPrice != null) return spuPrice!.marketPrice;
    return null;
  }

  String? get priceBadgeLabel {
    if (offerPrice != null) return 'Deal';
    if (spuPrice != null) return 'Regular';
    return null;
  }

  factory ExistingProduct.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    final spuJson = j['spu_price'];
    final offerJson = j['offer_price'];
    final purchaseJson = j['latest_purchase_price'];
    return ExistingProduct(
      id: j['product_id']?.toString() ?? '',
      name: j['product_name']?.toString() ?? '',
      displayName: j['display_name']?.toString() ?? '',
      tamilName: j['tamil_name']?.toString(),
      aliasName: j['alias_name']?.toString(),
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      unit: j['unit']?.toString() ?? '',
      qty: d(j['product_qty']),
      qsQty: d(j['qs_qty']),
      qsUnit: j['qs_unit']?.toString() ?? '',
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      areaId: j['area_id']?.toString() ?? '',
      area: j['area']?.toString() ?? '',
      type: j['type']?.toString() ?? '',
      isActive: b(j['active']),
      isHidden: b(j['hide']),
      preorder:
          int.tryParse(j['preorder']?.toString() ?? '') ??
          (b(j['preorder']) ? 1 : 0),
      minPrice:
          j['price_range'] is Map
              ? double.tryParse(
                (j['price_range'] as Map)['min_price']?.toString() ?? '',
              )
              : null,
      maxPrice:
          j['price_range'] is Map
              ? double.tryParse(
                (j['price_range'] as Map)['max_price']?.toString() ?? '',
              )
              : null,
      isInternalListing: b(j['is_internal_listing']),
      isAppListing: b(j['is_app_listing']),
      description: j['description']?.toString() ?? '',
      imageFiles: parseProductImageFiles(j['product_image']),
      spuPrice:
          spuJson is Map<String, dynamic> ? SpuPrice.fromJson(spuJson) : null,
      offerPrice:
          offerJson is Map<String, dynamic>
              ? OfferPrice.fromJson(offerJson)
              : null,
      latestUnitPrice:
          purchaseJson is Map<String, dynamic>
              ? d(purchaseJson['unit_price'])
              : null,
      latestPurchasePrice:
          purchaseJson is Map<String, dynamic>
              ? d(purchaseJson['purchase_price'])
              : null,
      createdAt: null,
      updatedAt: null,
    );
  }
}

// ─── PurchaseHistoryEntry ──────────────────────────────────────────────
class PurchaseHistoryEntry {
  final String billId;
  final String billDate;
  final double billQty;
  final double billRate;
  final double billPrice;

  const PurchaseHistoryEntry({
    required this.billId,
    required this.billDate,
    required this.billQty,
    required this.billRate,
    required this.billPrice,
  });

  factory PurchaseHistoryEntry.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    return PurchaseHistoryEntry(
      billId: j['bill_id']?.toString() ?? '',
      billDate: j['bill_date']?.toString() ?? '',
      billQty: d(j['bill_qty']),
      billRate: d(j['bill_rate']),
      billPrice: d(j['bill_price']),
    );
  }
}

// ─── Product Icon Widget ─────────────────────────────────────────────────────
// Simple placeholder for ProductIcon - you should import your actual one
class ProductIcon extends StatelessWidget {
  final String productId;
  final double width;
  final double height;
  final BoxFit fit;

  const ProductIcon({
    super.key,
    required this.productId,
    required this.width,
    required this.height,
    this.fit = BoxFit.cover,
  });

  @override
  Widget build(BuildContext context) {
    // Replace with your actual ProductIcon implementation
    return Container(
      width: width,
      height: height,
      color: _aBg,
      child: Icon(Icons.inventory_2_rounded, size: width * 0.5, color: _aSub),
    );
  }
}
