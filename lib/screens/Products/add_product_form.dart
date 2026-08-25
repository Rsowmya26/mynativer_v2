// lib/screens/add_product_form.dart
import 'dart:typed_data';
import 'dart:ui' show instantiateImageCodec;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import 'AllProductScreen.dart';
import 'add_product_models.dart';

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

class AddProductForm extends StatefulWidget {
  final QSProduct? qsProduct;
  final ExistingProduct? existingProduct;
  final List<Cat> categories;
  final List<Unit> units;
  final List<Area> areas;
  final VoidCallback onSuccess;
  final VoidCallback onCancel;
  final String mode;
  final bool isAdmin;

  // When true, this form was opened from the Banner Management screen
  // (tapping a banner card to view/edit its linked product). In this
  // context — regardless of admin or non-admin — the user gets access to
  // all 3 tabs (Product, Pricing, Banner), the form opens directly on the
  // Banner tab, and the Product + Pricing tabs are shown read-only so only
  // the Banner tab can actually be edited from here.
  final bool openedFromBanner;

  const AddProductForm({
    super.key,
    this.qsProduct,
    this.existingProduct,
    required this.categories,
    required this.units,
    required this.areas,
    required this.onSuccess,
    required this.onCancel,
    this.mode = 'bottomsheet',
    this.isAdmin = false,
    this.openedFromBanner = false,
  });

  @override
  State<AddProductForm> createState() => _AddProductFormState();
}

class _AddProductFormState extends State<AddProductForm>
    with SingleTickerProviderStateMixin {
  final _api = ApiService();

  // ── Form state ──────────────────────────────────────────────────────
  bool _submitting = false;
  String? _formError;
  bool _isEditing = false;
  ExistingProduct? _editingOriginal;

  // ── Read-only mode for non-admins ───────────────────────────────────
  // Previously this locked the ENTIRE form (icon picker, field pickers,
  // submit button) read-only for non-admins during edit. Pricing is now
  // shown-but-locked and skipped in validation separately for non-admins
  // (see _isPriceReadOnly below), so there's no longer any reason to block
  // the rest of the Product tab.
  //
  // Exception: when this form was opened from the Banner Management screen
  // (widget.openedFromBanner), the Product tab (and the submit action tied
  // to it) is locked read-only — only the Banner tab stays editable there.
  bool get _isReadOnly => widget.openedFromBanner;

  // Non-admins can VIEW the Pricing tab while editing an existing product,
  // but every field in it is locked. Non-admins never touch pricing while
  // creating a new product (the tab is hidden entirely in that case — see
  // _formStepKeys), and admins can always edit pricing. When opened from
  // the Banner Management screen, Pricing is always locked read-only too,
  // regardless of admin status.
  bool get _isPriceReadOnly =>
      widget.openedFromBanner || (!widget.isAdmin && _isEditing);

  // ── Step navigation ──────────────────────────────────────────────────────
  int _formStep = 0;

  // Step keys drive everything (labels, icons, subtitle, body) so hiding a
  // step for non-admins never desyncs the index-based lookups below.
  // Non-admins see the 'Pricing' step/tab only while editing an existing
  // product (read-only there — see _isPriceReadOnly); it stays hidden for
  // non-admins while creating a new product.
  //
  // When opened from the Banner Management screen, all 3 tabs are always
  // shown — regardless of admin status — since Product/Pricing are simply
  // read-only there rather than hidden.
  List<String> get _formStepKeys {
    if (widget.openedFromBanner) return const ['product', 'pricing', 'banner'];
    final keys = <String>['product'];
    if (widget.isAdmin || _isEditing) keys.add('pricing');
    if (_isEditing) keys.add('banner');
    return keys;
  }

  List<String> get _formSteps =>
      _formStepKeys.map((k) {
        switch (k) {
          case 'product':
            return 'Product';
          case 'pricing':
            return 'Pricing';
          case 'banner':
            return 'Banner';
          default:
            return '';
        }
      }).toList();
  late final AnimationController _anim;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  final ScrollController _scrollCtrl = ScrollController();

  // ── Form controllers ──────────────────────────────────────────────────────
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _displayNameCtrl;
  late final TextEditingController _tamilNameCtrl;
  late final TextEditingController _aliasNameCtrl;
  late final TextEditingController _descriptionCtrl;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _qsQtyCtrl;

  late final TextEditingController _marketPriceCtrl;
  late final TextEditingController _pmnPriceCtrl;
  late final TextEditingController _nativerPriceCtrl;
  late final TextEditingController _offerPriceCtrl;
  late final TextEditingController _mrpPriceCtrl;
  late final TextEditingController _discountPriceCtrl;
  late final TextEditingController _discountPercentageCtrl;

  // ── Form data ──────────────────────────────────────────────────────────
  QSProduct? _qsProduct;
  String? _categoryId;
  String? _categoryName;
  String? _unitId;
  String? _unitName;
  String? _areaId;
  String? _areaName;
  String _type = 'Regular';
  bool _preorder = false;

  // Price fields
  String _priceUpdateType = 'spu';
  String _spuFromDate = '';
  String _spuToDate = '';
  String _marketPrice = '';
  String _pmnPrice = '';
  String _nativerPrice = '';
  String _startDate = '';
  String _startTime = '00:00:00';
  String _endDate = '';
  String _endTime = '23:59:59';
  String _mrpPrice = '';
  String _offerPriceVal = '';
  String _discountPrice = '';
  String _discountPercentage = '';

  // ── Icon (frontend-only staging) ────────────────────────────────────────
  Uint8List? _iconBytes;
  String? _iconFileName;

  // ── Unit conversion mapping ─────────────────────────────────────────────
  static const Map<String, List<String>> _unitConversions = {
    'UID_00001': ['UID_00001', 'UID_00005'],
    'UID_00002': ['UID_00002', 'UID_00003'],
    'UID_00003': ['UID_00002', 'UID_00003'],
    'UID_00004': ['UID_00004'],
    'UID_00005': ['UID_00001', 'UID_00005'],
  };

  @override
  void initState() {
    super.initState();
    _qsProduct = widget.qsProduct;
    _isEditing = widget.existingProduct != null;

    _initControllers();
    _initAnimations();
    _initDates();

    if (_isEditing) {
      _loadExistingProduct(widget.existingProduct!);
    } else if (_qsProduct != null) {
      _prefillFromQSProduct(_qsProduct!);
    }

    // Opened from the Banner Management screen — land directly on the
    // Banner tab instead of the default first (Product) tab.
    if (widget.openedFromBanner) {
      final bannerIndex = _formStepKeys.indexOf('banner');
      if (bannerIndex != -1) _formStep = bannerIndex;
    }
  }

  void _initControllers() {
    _nameCtrl = TextEditingController();
    _displayNameCtrl = TextEditingController();
    _tamilNameCtrl = TextEditingController();
    _aliasNameCtrl = TextEditingController();
    _descriptionCtrl = TextEditingController();
    _qtyCtrl = TextEditingController();
    _qsQtyCtrl = TextEditingController();

    _marketPriceCtrl = TextEditingController(text: _marketPrice);
    _pmnPriceCtrl = TextEditingController(text: _pmnPrice);
    _nativerPriceCtrl = TextEditingController(text: _nativerPrice);
    _offerPriceCtrl = TextEditingController(text: _offerPriceVal);
    _mrpPriceCtrl = TextEditingController(text: _mrpPrice);
    _discountPriceCtrl = TextEditingController(text: _discountPrice);
    _discountPercentageCtrl = TextEditingController(text: _discountPercentage);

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
  }

  void _initAnimations() {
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
  }

  void _initDates() {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final nextYear = DateTime.now().add(const Duration(days: 365));
    _spuFromDate = today;
    _spuToDate = DateFormat('yyyy-MM-dd').format(nextYear);
    _startDate = today;
    _endDate = DateFormat('yyyy-MM-dd').format(nextYear);
  }

  void _prefillFromQSProduct(QSProduct product) {
    _nameCtrl.text = '';
    _displayNameCtrl.text = '';
    _tamilNameCtrl.text = '';
    _aliasNameCtrl.text = '';
    _descriptionCtrl.text = '';

    _categoryId = product.categoryId.isNotEmpty ? product.categoryId : null;
    _categoryName = product.categoryId.isNotEmpty ? product.categoryName : null;

    final unit = widget.units.firstWhere(
      (u) => u.id == product.unitId,
      orElse: () => Unit(id: '', name: ''),
    );
    _unitId = unit.id.isNotEmpty ? unit.id : null;
    _unitName = unit.id.isNotEmpty ? unit.name : null;

    _areaId = null;
    _areaName = null;
    _qtyCtrl.text = '';
    _qsQtyCtrl.text = '';
  }

  void _loadExistingProduct(ExistingProduct p) {
    _editingOriginal = p;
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

    _categoryId =
        p.categoryId.isNotEmpty ? p.categoryId : _qsProduct?.categoryId;
    _categoryName =
        p.categoryName.isNotEmpty ? p.categoryName : _qsProduct?.categoryName;

    final unit = widget.units.firstWhere(
      (u) => u.id == p.unitId,
      orElse: () => Unit(id: p.unitId, name: p.unit),
    );
    _unitId = unit.id.isNotEmpty ? unit.id : null;
    _unitName =
        unit.id.isNotEmpty ? unit.name : (p.unit.isNotEmpty ? p.unit : null);

    _areaId = p.areaId.isNotEmpty ? p.areaId : null;
    _areaName = p.area.isNotEmpty ? p.area : null;
    _type = p.type.isNotEmpty ? p.type : 'Regular';
    _preorder = p.preorder;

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

    _marketPriceCtrl.text = _marketPrice;
    _pmnPriceCtrl.text = _pmnPrice;
    _nativerPriceCtrl.text = _nativerPrice;
    _offerPriceCtrl.text = _offerPriceVal;
    _mrpPriceCtrl.text = _mrpPrice;
    _discountPriceCtrl.text = _discountPrice;
    _discountPercentageCtrl.text = _discountPercentage;

    _iconBytes = null;
    _iconFileName = null;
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

  String _stepSubtitle(String key) {
    switch (key) {
      case 'product':
        return 'Fill in product details';
      case 'pricing':
        return 'Set the price';
      case 'banner':
        return 'Manage the banner image';
      default:
        return '';
    }
  }

  IconData _stepIcon(String key) {
    switch (key) {
      case 'product':
        return Icons.inventory_2_outlined;
      case 'pricing':
        return Icons.payments_outlined;
      case 'banner':
        return Icons.image_outlined;
      default:
        return Icons.circle_outlined;
    }
  }

  // ─── Unit Conversion ─────────────────────────────────────────────────────────
  void _calculateQsQty() {
    final productQty = double.tryParse(_qtyCtrl.text.trim()) ?? 0;
    if (_unitId == null || _qsProduct == null || productQty <= 0) {
      setState(() => _qsQtyCtrl.text = '');
      return;
    }

    final compatible =
        _unitConversions[_qsProduct!.unitId]?.contains(_unitId!) ?? false;
    if (!compatible) {
      setState(() => _qsQtyCtrl.text = '⚠️ Incompatible units');
      return;
    }

    double qsQty = 0;
    final productUnitId = _unitId!;
    final qsUnitId = _qsProduct!.unitId;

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

  // ─── Diff helpers for edit mode ──────────────────────────────────────────────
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
    return false;
  }

  bool _priceFieldsChanged() {
    final o = _editingOriginal;
    if (o == null) return true;
    if (_type != o.type) return true;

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

  // ─── Icon picker ──────────────────────────────────────────────────────────────
  Future<void> _pickIcon() async {
    if (_isReadOnly) return;
    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _iconBytes = bytes;
      _iconFileName = file.name.isNotEmpty ? file.name : 'icon.jpg';
    });
  }

  void _clearPickedIcon() {
    if (_isReadOnly) return;
    setState(() {
      _iconBytes = null;
      _iconFileName = null;
    });
  }

  Future<bool> _safeUploadIcon(String productId) async {
    if (_iconBytes == null) return true;
    try {
      await _api.uploadProductIcon(
        productId,
        _iconBytes!,
        _iconFileName ?? 'icon.jpg',
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  // ─── Submit ──────────────────────────────────────────────────────────────────
  Future<void> _submit() async {
    if (_isReadOnly) return;
    if (!_formKey.currentState!.validate()) return;
    if (_categoryId == null) {
      setState(() => _formError = 'Please select a category');
      return;
    }
    if (_unitId == null) {
      setState(() => _formError = 'Please select a unit');
      return;
    }
    if (_areaId == null) {
      setState(() => _formError = 'Please select an area');
      return;
    }
    if (_descriptionCtrl.text.trim().isEmpty) {
      setState(() => _formError = 'Please enter a description');
      return;
    }
    if (_qsProduct == null) {
      setState(() => _formError = 'No QS product selected');
      return;
    }

    final qty = double.tryParse(_qtyCtrl.text.trim()) ?? 0;
    if (qty <= 0) {
      setState(() => _formError = 'Please enter a valid quantity');
      return;
    }

    final qsQty = double.tryParse(_qsQtyCtrl.text.trim()) ?? 0;
    if (qsQty <= 0) {
      setState(() => _formError = 'Please calculate QS quantity');
      return;
    }

    // Non-admins never see the Pricing tab, so they shouldn't be blocked
    // by price-field validation — only admins need to fill/validate pricing.
    if (widget.isAdmin) {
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
          setState(
            () =>
                _formError =
                    'Offer end date/time must be after the start date/time',
          );
          return;
        }
      }
    }

    setState(() {
      _submitting = true;
      _formError = null;
    });

    try {
      // Non-admins never touch the Pricing tab, so no price fields should be
      // sent at all — just mark source_type as 'No', matching what the
      // backend expects when there's no price update.
      final priceParams = <String, dynamic>{
        'source_type': widget.isAdmin ? _priceUpdateType : 'No',
        'type': _type,
      };

      if (widget.isAdmin) {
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
      }

      final productParams = <String, dynamic>{
        'product_name': _nameCtrl.text.trim(),
        'display_name': _displayNameCtrl.text.trim(),
        'tamil_name': _tamilNameCtrl.text.trim(),
        'alias_name': _aliasNameCtrl.text.trim(),
        'description': _descriptionCtrl.text.trim(),
        'category_id': _categoryId,
        'category_name': _categoryName ?? '',
        'unit_id': _unitId,
        'unit': _unitName ?? '',
        'product_qty': qty,
        'area_id': _areaId,
        'area': _areaName ?? '',
        'qs_product_id': _qsProduct!.id,
        'qs_product_name': _qsProduct!.name,
        'qs_unit': _qsProduct!.unit,
        'qs_qty': qsQty.toStringAsFixed(3),
        'preorder': _preorder ? 1 : 0,
      };

      final Map<String, dynamic> params;
      String? updateType;

      if (_isEditing) {
        updateType = _computeUpdateType();
        if (updateType == 'price') {
          params = {
            'product_id': _editingOriginal!.id,
            'update_type': 'price',
            ...priceParams,
          };
        } else if (updateType == 'both') {
          params = {
            'product_id': _editingOriginal!.id,
            'update_type': 'both',
            ...productParams,
            ...priceParams,
          };
        } else {
          params = {'product_id': _editingOriginal!.id, ...productParams};
        }
      } else {
        params = {...productParams, ...priceParams};
      }

      Map<String, dynamic> data;
      bool? iconUploadOk;

      if (_isEditing) {
        final futures = <Future>[
          _api.callApi(requestTag: 'update_product_with_price', vcon: params),
        ];
        if (_iconBytes != null) {
          futures.add(_safeUploadIcon(_editingOriginal!.id));
        }
        final results = await Future.wait(futures);
        data = results[0] as Map<String, dynamic>;
        if (_iconBytes != null) iconUploadOk = results[1] as bool;
      } else {
        data = await _api.callApi(
          requestTag: 'create_product_with_price',
          vcon: params,
        );

        if (data['content'] != null &&
            data['content']['error'] != true &&
            _iconBytes != null) {
          final newProductId =
              data['content']?['product']?['product_id']?.toString();
          if (newProductId != null && newProductId.isNotEmpty) {
            iconUploadOk = await _safeUploadIcon(newProductId);
          }
        }
      }

      if (data['content'] != null && data['content']['error'] != true) {
        if (mounted) {
          final String successMsg =
              _isEditing
                  ? 'Product updated successfully!'
                  : 'Product created successfully!';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                iconUploadOk == false
                    ? '$successMsg (icon upload failed — you can retry it from the products list)'
                    : successMsg,
              ),
              backgroundColor: iconUploadOk == false ? _aWarning : _aSuccess,
              behavior: SnackBarBehavior.floating,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
            ),
          );
        }
        widget.onSuccess();
      } else {
        setState(() {
          _formError =
              data['content']?['message']?.toString() ??
              (_isEditing
                  ? 'Failed to update product'
                  : 'Failed to create product');
        });
      }
    } catch (e) {
      setState(() => _formError = 'An error occurred: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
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

  // ─── Picker Helpers ──────────────────────────────────────────────────────────
  Future<void> _showPicker({
    required String title,
    required List<MapEntry<String, String>> items,
    required String? selectedId,
    required void Function(String id, String name) onSelect,
  }) async {
    if (_isReadOnly) return;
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

  void _pickUnit() {
    if (_isReadOnly) return;
    _showPicker(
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
  }

  void _pickArea() {
    if (_isReadOnly) return;
    _showPicker(
      title: 'Select Area',
      items: widget.areas.map((a) => MapEntry(a.id, a.name)).toList(),
      selectedId: _areaId,
      onSelect:
          (id, name) => setState(() {
            _areaId = id;
            _areaName = name;
          }),
    );
  }

  // ─── Date/Time Pickers ──────────────────────────────────────────────────────
  Future<void> _pickDate(
    String current,
    void Function(String) onChanged,
  ) async {
    if (_isReadOnly) return;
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
    if (_isReadOnly) return;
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

  // ─── BUILD ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    // Determine if we're in fullscreen mode
    final bool isFullscreen = widget.mode == 'fullscreen';

    // In the build method, when isFullscreen is true:
    if (isFullscreen) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 1,
          shadowColor: _aBorder,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _aInk),
            onPressed: widget.onCancel,
          ),
          title: Text(
            _isEditing ? 'Edit Product' : 'Add New Product',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _aInk,
              letterSpacing: -0.4,
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(height: 1, color: _aBorder),
          ),
        ),
        body: Column(
          children: [
            // ── Add some spacing below the AppBar ──────────────────
            const SizedBox(height: 8),
            Expanded(child: _buildFormContent()),
          ],
        ),
      );
    }

    // Bottom sheet mode - return the container with handle
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFF8F9FC),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // ── Handle ──────────────────────────────────────────────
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
            // ── Header ──────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 20, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isEditing ? 'Edit Product' : 'Add New Product',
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
                          '${_stepSubtitle(_formStepKeys[_formStep])}',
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
                    onTap: widget.onCancel,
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
            // ── Body ──────────────────────────────────────────────
            Expanded(child: _buildFormContent()),
          ],
        ),
      ),
    );
  }

  // ─── Shared Form Content ──────────────────────────────────────────────────
  Widget _buildFormContent() {
    final bool isFullscreen = widget.mode == 'fullscreen';

    return Form(
      key: _formKey,
      child: Column(
        children: [
          // ── Live Preview ──────────────────────────────────────
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 24,
              vertical: isFullscreen ? 16 : 0,
            ),
            child: _buildPreviewCard(),
          ),
          const SizedBox(height: 14),
          // ── Step tabs ────────────────────────────────────────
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
                                _stepIcon(_formStepKeys[i]),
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
          // ── Body ──────────────────────────────────────────────
          Expanded(
            child: FadeTransition(
              opacity: _fade,
              child: SlideTransition(
                position: _slide,
                child: SingleChildScrollView(
                  controller: _scrollCtrl,
                  padding: EdgeInsets.fromLTRB(
                    16,
                    isFullscreen ? 16 : 0,
                    16,
                    24,
                  ),
                  child: _buildStepBody(_formStepKeys[_formStep]),
                ),
              ),
            ),
          ),
          // ── Error ─────────────────────────────────────────────
          if (_formError != null)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
          // ── Bottom bar ────────────────────────────────────────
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
                      onTap: widget.onCancel,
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
                          : (widget.openedFromBanner
                              ? _PBtn(
                                label: 'Close',
                                icon: Icons.check_rounded,
                                isLoading: false,
                                onTap: widget.onCancel,
                              )
                              : _PBtn(
                                label:
                                    _isEditing
                                        ? 'Update Product'
                                        : 'Save Product',
                                icon: Icons.check_rounded,
                                isLoading: _submitting,
                                onTap: _submitting ? null : _submit,
                              )),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepBody(String key) {
    switch (key) {
      case 'product':
        return _buildProductStep();
      case 'pricing':
        return _buildPricingStep();
      case 'banner':
        return _buildBannerStep();
      default:
        return const SizedBox.shrink();
    }
  }

  // ─── Preview Card ────────────────────────────────────────────────────────────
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
          Container(
            width: 44,
            height: 44,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _aPrimary.withOpacity(0.16)),
            ),
            child:
                _iconBytes != null
                    ? Image.memory(_iconBytes!, fit: BoxFit.cover)
                    : (_isEditing && _editingOriginal != null
                        ? ProductIcon(
                          productId: _editingOriginal!.id,
                          width: 44,
                          height: 44,
                          fit: BoxFit.cover,
                        )
                        : Icon(
                          Icons.image_outlined,
                          color: _aSub.withOpacity(0.6),
                          size: 20,
                        )),
          ),
          const SizedBox(width: 10),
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

  // ─── Step 0: Product Info ──────────────────────────────────────────────────
  Widget _buildProductStep() {
    if (!_isReadOnly) return _buildProductStepContent();

    // Opened from the Banner Management screen — Product tab is view-only.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BannerInfoBox(
          label: 'View only',
          text: 'Product details can be edited from the Products screen only.',
          color: _aWarning,
          bgColor: _aWarning.withOpacity(0.08),
        ),
        const SizedBox(height: 14),
        AbsorbPointer(
          absorbing: true,
          child: Opacity(opacity: 0.6, child: _buildProductStepContent()),
        ),
      ],
    );
  }

  Widget _buildProductStepContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fCard(
          children: [
            _sField(
              ctrl: _nameCtrl,
              label: 'Product Name',
              required: true,
              icon: Icons.inventory_2_outlined,
              hintText: 'Enter product name',
              validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
            ),
            _fDiv(),
            _sField(
              ctrl: _displayNameCtrl,
              label: 'Display Name',
              required: true,
              icon: Icons.label_outline_rounded,
              hintText: 'Enter display name',
              validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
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
                    onChanged: (_) => _calculateQsQty(),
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
                    ctrl: TextEditingController(text: _qsProduct?.unit ?? ''),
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

        _fCard(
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
                  hintText: 'Add a description…',
                  hintStyle: TextStyle(
                    fontSize: 14,
                    color: _aSub.withOpacity(0.6),
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.all(16),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Description is required';
                  }
                  return null;
                },
              ),
            ),
            _fDiv(),
            _toggleCard(
              icon: Icons.timer_outlined,
              title: 'Pre-order',
              value: _preorder,
              onChanged: (v) => setState(() => _preorder = v),
            ),
          ],
        ),
        const SizedBox(height: 14),

        _sField(
          ctrl: _tamilNameCtrl,
          label: 'Tamil Name',
          icon: Icons.translate_rounded,
          hintText: 'Enter Tamil name (optional)',
        ),
        const SizedBox(height: 12),
        _sField(
          ctrl: _aliasNameCtrl,
          label: 'Alias Name',
          icon: Icons.short_text_rounded,
          hintText: 'Enter alias name (optional)',
        ),
        const SizedBox(height: 14),
        _buildIconPicker(),
      ],
    );
  }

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
        GestureDetector(
          onTap: _pickIcon,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
            ),
            child: Row(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F6FA),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _aBorder),
                  ),
                  child:
                      _iconBytes != null
                          ? Image.memory(_iconBytes!, fit: BoxFit.cover)
                          : (_isEditing && _editingOriginal != null
                              ? ProductIcon(
                                productId: _editingOriginal!.id,
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                              )
                              : Icon(
                                Icons.image_outlined,
                                color: _aSub,
                                size: 26,
                              )),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _iconBytes != null
                            ? 'New icon selected'
                            : (_isEditing
                                ? 'Tap to change icon'
                                : 'Tap to add an icon'),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: _aInk,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _iconBytes != null
                            ? (_isEditing
                                ? 'Will be updated when you save changes'
                                : 'Will be uploaded once the product is added')
                            : 'PNG or JPG, square image works best',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: _aSub.withOpacity(0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_iconBytes != null)
                  IconButton(
                    onPressed: _clearPickedIcon,
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: _aSub,
                    ),
                    tooltip: 'Remove selected icon',
                  )
                else
                  Icon(
                    Icons.chevron_right_rounded,
                    color: _aSub.withOpacity(0.6),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ─── Step 1: Pricing ────────────────────────────────────────────────────────
  Widget _buildPricingStep() {
    final priceReadOnly = _isPriceReadOnly;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (priceReadOnly) ...[
          _BannerInfoBox(
            label: 'View only',
            text:
                widget.openedFromBanner
                    ? 'Pricing can be edited from the Products screen only.'
                    : 'Pricing can be edited by an admin only.',
            color: _aWarning,
            bgColor: _aWarning.withOpacity(0.08),
          ),
          const SizedBox(height: 14),
        ],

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
          disabled: priceReadOnly,
        ),
        const SizedBox(height: 16),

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
          onChanged: (v) => setState(() => _priceUpdateType = v),
          disabled: priceReadOnly,
        ),
        const SizedBox(height: 16),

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
                      emphasize: true,
                      readOnly: priceReadOnly,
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
                      label: 'MRP (Strike out price)',
                      required: true,
                      icon: Icons.trending_up_rounded,
                      readOnly: priceReadOnly,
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
                      readOnly: priceReadOnly,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _dateField(
                      _spuToDate,
                      (v) => _spuToDate = v,
                      'Valid To',
                      readOnly: priceReadOnly,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],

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
                      emphasize: true,
                      readOnly: priceReadOnly,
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
                      label: 'MRP (Strike put price)',
                      required: true,
                      icon: Icons.receipt_long_outlined,
                      readOnly: priceReadOnly,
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
                      readOnly: priceReadOnly,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _dateField(
                      _startDate,
                      (v) => setState(() => _startDate = v),
                      'Offer Start Date',
                      accentColor: _aSuccess,
                      readOnly: priceReadOnly,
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
                      readOnly: priceReadOnly,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _dateField(
                      _endDate,
                      (v) => setState(() => _endDate = v),
                      'Offer End Date',
                      accentColor: _aDanger,
                      readOnly: priceReadOnly,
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

  // ─── Step 2: Banner ────────────────────────────────────────────────────────
  Widget _buildBannerStep() {
    final p = _editingOriginal;
    if (p == null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _aSub.withOpacity(0.06),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Center(
          child: Text(
            'Save the product first to manage its banner.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: _aSub,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }
    return _BannerManageTab(product: p, onUploaded: () {});
  }

  // ─── Form Helpers ────────────────────────────────────────────────────────────
  Widget _fCard({required List<Widget> children}) => Column(children: children);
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
    void Function(String)? onChanged,
    bool emphasize = false,
    String? hintText,
  }) {
    final Color typedColor =
        emphasize
            ? Colors.black
            : (readOnly ? _aSub : (required ? _aInk : _aGray));
    final FontWeight typedWeight =
        emphasize
            ? FontWeight.w700
            : (required ? FontWeight.w600 : FontWeight.w500);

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
                  color: emphasize ? _aPrimary : _aInk,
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
          onChanged: onChanged,
          style: TextStyle(
            fontSize: 15,
            color: typedColor,
            fontWeight: typedWeight,
          ),
          validator: validator,
          decoration: InputDecoration(
            hintText: hintText ?? label,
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
              borderSide: BorderSide(
                color: emphasize ? _aPrimary : const Color(0xFFE3E7EF),
                width: emphasize ? 1.4 : 1.2,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: emphasize ? _aPrimary : const Color(0xFFE3E7EF),
                width: emphasize ? 1.4 : 1.2,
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

  Widget _radioGroupCard({
    required String title,
    required List<MapEntry<String, String>> options,
    required String groupValue,
    required void Function(String) onChanged,
    Map<String, Color>? colors,
    bool disabled = false,
  }) {
    return Opacity(
      opacity: disabled ? 0.55 : 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: disabled ? const Color(0xFFF5F6FA) : Colors.white,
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
                        disabled: disabled,
                      ),
                    ),
                  )
                  .toList(),
        ),
      ),
    );
  }

  Widget _radioOption({
    required String value,
    required String label,
    required String groupValue,
    required void Function(String) onChanged,
    Color activeColor = _aPrimary,
    bool disabled = false,
  }) {
    final selected = value == groupValue;
    return GestureDetector(
      onTap: disabled ? null : () => onChanged(value),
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
                onChanged:
                    disabled
                        ? null
                        : (String? newValue) {
                          if (newValue != null) {
                            onChanged(newValue);
                          }
                        },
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

  Widget _radioGroupLabel(String title) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 7),
    child: Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: _aInk,
            letterSpacing: -0.1,
          ),
        ),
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
    ),
  );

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

  Widget _dateField(
    String value,
    void Function(String) onChanged,
    String label, {
    Color accentColor = _aPrimary,
    bool readOnly = false,
  }) {
    return GestureDetector(
      onTap: readOnly ? null : () => _pickDate(value, onChanged),
      child: AbsorbPointer(
        child: _sField(
          ctrl: TextEditingController(text: _displayDate(value)),
          label: label,
          required: true,
          icon: Icons.calendar_today_outlined,
          suffix: Icon(
            Icons.calendar_month_rounded,
            size: 18,
            color: readOnly ? _aSub : accentColor,
          ),
          keyboardType: TextInputType.datetime,
          readOnly: readOnly,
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
    bool readOnly = false,
  }) {
    return GestureDetector(
      onTap: readOnly ? null : () => _pickTime(value, onChanged),
      child: AbsorbPointer(
        child: _sField(
          ctrl: TextEditingController(text: value),
          label: label,
          required: required,
          icon: Icons.access_time_rounded,
          suffix: Icon(
            Icons.access_time_rounded,
            size: 18,
            color: readOnly ? _aSub : accentColor,
          ),
          keyboardType: TextInputType.datetime,
          readOnly: readOnly,
        ),
      ),
    );
  }
}

// ─── Button helpers ───────────────────────────────────────────────────────────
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

// ─── BANNER MANAGEMENT ─────────────────────────────────────────────────────
class _BannerManageTab extends StatefulWidget {
  final ExistingProduct product;
  final VoidCallback onUploaded;

  const _BannerManageTab({required this.product, required this.onUploaded});

  @override
  State<_BannerManageTab> createState() => _BannerManageTabState();
}

class _BannerManageTabState extends State<_BannerManageTab> {
  late String _bannerType;
  bool _slideForward = true;
  XFile? _pickedFile;
  Uint8List? _pickedBytes;
  String? _pickedName;
  String? _pickedSize;
  String? _pickedDims;
  bool _uploading = false;
  String? _feedbackError;
  String? _feedbackSuccess;
  // null = checking, true = an existing banner was found, false = none yet.
  bool? _hasExistingBanner;
  int _bannerRefreshTick = 0;

  @override
  void initState() {
    super.initState();
    final hasSpu =
        widget.product.spuPrice != null &&
        widget.product.spuPrice!.spuId.isNotEmpty;
    _bannerType = hasSpu ? 'spu' : 'offer';
    _checkExistingBanner();
  }

  bool get _hasSpu =>
      widget.product.spuPrice != null &&
      widget.product.spuPrice!.spuId.isNotEmpty;
  bool get _hasOffer =>
      widget.product.offerPrice != null &&
      widget.product.offerPrice!.offerId.isNotEmpty;

  String get _activeId {
    if (_bannerType == 'spu') return widget.product.spuPrice?.spuId ?? '';
    return widget.product.offerPrice?.offerId ?? '';
  }

  String _fmt(String d) {
    if (d.length < 10) return d;
    return '${d.substring(8, 10)}/${d.substring(5, 7)}/${d.substring(0, 4)}';
  }

  void _switchBannerType(String newType) {
    if (newType == _bannerType) return;
    setState(() {
      _slideForward = newType == 'offer';
      _bannerType = newType;
      _pickedFile = null;
      _pickedBytes = null;
      _pickedName = null;
      _pickedSize = null;
      _pickedDims = null;
    });
    _checkExistingBanner();
  }

  Future<void> _pickImage() async {
    setState(() {
      _feedbackError = null;
      _feedbackSuccess = null;
    });

    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );
    if (file == null) return;

    final bytes = await file.readAsBytes();
    final kb = bytes.length / 1024;
    final size =
        kb > 1024
            ? '${(kb / 1024).toStringAsFixed(2)} MB'
            : '${kb.toStringAsFixed(1)} KB';

    String dims = '';
    try {
      final codec = await instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      dims = '${frame.image.width} × ${frame.image.height} px';
    } catch (_) {}

    setState(() {
      _pickedFile = file;
      _pickedBytes = bytes;
      _pickedName =
          file.name.length > 26
              ? '${file.name.substring(0, 23)}...'
              : file.name;
      _pickedSize = size;
      _pickedDims = dims;
    });
  }

  void _clearPick() {
    setState(() {
      _pickedFile = null;
      _pickedBytes = null;
      _pickedName = null;
      _pickedSize = null;
      _pickedDims = null;
    });
  }

  Future<void> _checkExistingBanner() async {
    final id = _activeId;
    if (id.isEmpty) {
      if (mounted) setState(() => _hasExistingBanner = false);
      return;
    }
    if (mounted) setState(() => _hasExistingBanner = null);
    try {
      final result = await ApiService().getBannerById(
        type: _bannerType,
        id: id,
      );
      final fn = (result?['filename'] as String? ?? '').trim();
      if (mounted) setState(() => _hasExistingBanner = fn.isNotEmpty);
    } catch (_) {
      if (mounted) setState(() => _hasExistingBanner = false);
    }
  }

  Future<void> _upload() async {
    if (_pickedFile == null || _pickedBytes == null) {
      setState(() => _feedbackError = 'Please select an image to upload');
      return;
    }
    if (_activeId.isEmpty) {
      setState(
        () =>
            _feedbackError =
                'No active ${_bannerType.toUpperCase()} available for this product',
      );
      return;
    }

    setState(() {
      _uploading = true;
      _feedbackError = null;
      _feedbackSuccess = null;
    });

    try {
      final fileName =
          _pickedFile!.name.isNotEmpty ? _pickedFile!.name : 'banner.jpg';

      await ApiService().uploadProductBanner(
        productId: widget.product.id,
        type: _bannerType,
        id: _activeId,
        imageBytes: _pickedBytes!,
        fileName: fileName,
      );

      setState(() {
        _feedbackSuccess = 'Banner uploaded successfully!';
        _pickedFile = null;
        _pickedBytes = null;
        _pickedName = null;
        _pickedSize = null;
        _pickedDims = null;
        _hasExistingBanner = true;
        _bannerRefreshTick++;
      });
      widget.onUploaded();
    } catch (e) {
      setState(
        () => _feedbackError = e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Select Banner Type',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _aInk,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _TypeRadio(
              label: 'Regular',
              icon: Icons.local_offer_outlined,
              iconColor: _aPrimary,
              value: 'spu',
              groupValue: _bannerType,
              enabled: _hasSpu,
              onChanged: _uploading ? null : (v) => _switchBannerType(v),
            ),
            const SizedBox(width: 10),
            _TypeRadio(
              label: 'Offer',
              icon: Icons.local_fire_department_outlined,
              iconColor: _aDanger,
              value: 'offer',
              groupValue: _bannerType,
              enabled: _hasOffer,
              onChanged: _uploading ? null : (v) => _switchBannerType(v),
            ),
          ],
        ),
        const SizedBox(height: 12),

        ClipRect(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              final offsetAnim = Tween<Offset>(
                begin: Offset(_slideForward ? 1.0 : -1.0, 0),
                end: Offset.zero,
              ).animate(animation);
              return ClipRect(
                child: SlideTransition(position: offsetAnim, child: child),
              );
            },
            layoutBuilder:
                (currentChild, previousChildren) => Stack(
                  alignment: Alignment.topLeft,
                  children: [
                    ...previousChildren,
                    if (currentChild != null) currentChild,
                  ],
                ),
            child: Column(
              key: ValueKey('$_bannerType-$_bannerRefreshTick-$_pickedName'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ActivePriceInfo(
                  type: _bannerType,
                  spu: widget.product.spuPrice,
                  offer: widget.product.offerPrice,
                  fmt: _fmt,
                ),
                const SizedBox(height: 14),

                if (_pickedBytes != null) ...[
                  const Text(
                    'Choose Banner Image',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _aInk,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F6FA),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _aBorder),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Padding(
                              padding: EdgeInsets.fromLTRB(10, 8, 0, 0),
                              child: Text(
                                'Preview',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _aSub,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: _uploading ? null : _clearPick,
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: _aSub,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                            ),
                          ],
                        ),
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(12),
                          ),
                          child: Image.memory(
                            _pickedBytes!,
                            height: 150,
                            width: double.infinity,
                            fit: BoxFit.contain,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _pickedName ?? '',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _aInk,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                _pickedSize ?? '',
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: _aSub,
                                ),
                              ),
                              if (_pickedDims != null &&
                                  _pickedDims!.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Text(
                                  _pickedDims!,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: _aSub,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (_hasExistingBanner == null) ...[
                  const SizedBox(
                    height: 100,
                    child: Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _aPrimary,
                      ),
                    ),
                  ),
                ] else if (_hasExistingBanner == true) ...[
                  const Text(
                    'Current Banner',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _aInk,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: _BannerPage(
                      key: ValueKey('$_bannerType-$_bannerRefreshTick'),
                      type: _bannerType,
                      rawId: _activeId,
                    ),
                  ),
                ] else ...[
                  const Text(
                    'Choose Banner Image',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _aInk,
                    ),
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: _uploading ? null : _pickImage,
                    child: Container(
                      height: 100,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F6FA),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _aBorder,
                          style: BorderStyle.solid,
                        ),
                      ),
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 32,
                            color: _aSub,
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Tap to select image',
                            style: TextStyle(
                              fontSize: 12,
                              color: _aSub,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        if (_feedbackError != null)
          _BannerFeedbackBanner(message: _feedbackError!, isError: true),
        if (_feedbackSuccess != null)
          _BannerFeedbackBanner(message: _feedbackSuccess!, isError: false),
        if (_feedbackError != null || _feedbackSuccess != null)
          const SizedBox(height: 10),

        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton.icon(
            onPressed:
                _uploading
                    ? null
                    : (_hasExistingBanner == true && _pickedBytes == null)
                    ? _pickImage
                    : _upload,
            style: ElevatedButton.styleFrom(
              backgroundColor: _aPrimary,
              disabledBackgroundColor: _aPrimary.withOpacity(0.4),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 0,
            ),
            icon:
                _uploading
                    ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                    : Icon(
                      (_hasExistingBanner == true && _pickedBytes == null)
                          ? Icons.image_outlined
                          : Icons.upload_rounded,
                      size: 18,
                    ),
            label: Text(
              _uploading
                  ? 'Uploading…'
                  : (_hasExistingBanner == true && _pickedBytes == null)
                  ? 'Change Banner'
                  : 'Upload Banner',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}

class _TypeRadio extends StatelessWidget {
  final String label, value, groupValue;
  final IconData icon;
  final Color iconColor;
  final bool enabled;
  final void Function(String)? onChanged;

  const _TypeRadio({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.groupValue,
    required this.enabled,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final selected = value == groupValue;
    final active = enabled && onChanged != null;
    return Expanded(
      child: GestureDetector(
        onTap: active ? () => onChanged!(value) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color:
                !enabled
                    ? const Color(0xFFF5F6FA)
                    : selected
                    ? _aPrimary.withOpacity(0.08)
                    : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color:
                  !enabled
                      ? _aBorder
                      : selected
                      ? _aPrimary
                      : _aBorder,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 14, color: !enabled ? _aSub : iconColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: !enabled ? _aSub : _aInk,
                  ),
                ),
              ),
              if (!enabled)
                const Text('N/A', style: TextStyle(fontSize: 10, color: _aSub)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActivePriceInfo extends StatelessWidget {
  final String type;
  final SpuPrice? spu;
  final OfferPrice? offer;
  final String Function(String) fmt;

  const _ActivePriceInfo({
    required this.type,
    required this.spu,
    required this.offer,
    required this.fmt,
  });

  @override
  Widget build(BuildContext context) {
    final hasSpu = spu != null && spu!.spuId.isNotEmpty;
    final hasOffer = offer != null && offer!.offerId.isNotEmpty;

    if (type == 'spu') {
      if (!hasSpu) {
        return _BannerInfoBox(
          label: 'SPU',
          text: 'No active SPU',
          color: _aSub,
          bgColor: const Color(0xFFF5F6FA),
        );
      }
      return _BannerInfoBox(
        label: 'SPU',
        text:
            '${fmt(spu!.fromDate)} → ${fmt(spu!.toDate)}  ·  ₹${spu!.nativerPrice.toStringAsFixed(2)}  (ID: ${spu!.spuId})',
        color: _aPrimary,
        bgColor: _aPrimary.withOpacity(0.06),
      );
    } else {
      if (!hasOffer) {
        return _BannerInfoBox(
          label: 'Offer',
          text: 'No active Offer',
          color: _aSub,
          bgColor: const Color(0xFFF5F6FA),
        );
      }
      return _BannerInfoBox(
        label: 'Offer',
        text:
            '${fmt(offer!.fromDate)} → ${fmt(offer!.toDate)}  ·  ₹${offer!.offerPrice.toStringAsFixed(2)}  (ID: ${offer!.offerId})',
        color: _aSuccess,
        bgColor: _aSuccess.withOpacity(0.06),
      );
    }
  }
}

class _BannerInfoBox extends StatelessWidget {
  final String label, text;
  final Color color, bgColor;
  const _BannerInfoBox({
    required this.label,
    required this.text,
    required this.color,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: bgColor,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color.withOpacity(0.25)),
    ),
    child: RichText(
      text: TextSpan(
        children: [
          TextSpan(
            text: '$label  ',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          TextSpan(text: text, style: TextStyle(fontSize: 11, color: color)),
        ],
      ),
    ),
  );
}

class _BannerFeedbackBanner extends StatelessWidget {
  final String message;
  final bool isError;
  const _BannerFeedbackBanner({required this.message, required this.isError});

  @override
  Widget build(BuildContext context) {
    final color = isError ? _aDanger : _aSuccess;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(color: color, fontSize: 11.5),
      ),
    );
  }
}

class _BannerPage extends StatefulWidget {
  final String type;
  final String rawId;

  const _BannerPage({
    required this.type,
    required this.rawId,
    required ValueKey<String> key,
  }) : super(key: key);

  @override
  State<_BannerPage> createState() => _BannerPageState();
}

class _BannerPageState extends State<_BannerPage> {
  bool? _found;
  String? _errorMsg;
  String? _filename;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (widget.rawId.isEmpty) {
      if (mounted) setState(() => _found = false);
      return;
    }
    try {
      final result = await ApiService().getBannerById(
        type: widget.type,
        id: widget.rawId,
      );
      if (mounted) {
        final fn = (result?['filename'] as String? ?? '').trim();
        setState(() {
          _found = fn.isNotEmpty;
          _filename = fn.isNotEmpty ? fn : null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _found = false;
          _errorMsg = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.type == 'spu' ? 'Regular' : 'Offer';

    if (_found == null) {
      return const SizedBox(
        height: 220,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(strokeWidth: 2, color: _aPrimary),
              SizedBox(height: 12),
              Text(
                'Loading banner…',
                style: TextStyle(fontSize: 12, color: _aSub),
              ),
            ],
          ),
        ),
      );
    }

    if (_found == false) {
      return Container(
        height: 220,
        width: double.infinity,
        decoration: BoxDecoration(
          color: _aBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _aBorder),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.image_not_supported_outlined,
              size: 36,
              color: _aSub.withOpacity(0.5),
            ),
            const SizedBox(height: 8),
            Text(
              widget.rawId.isEmpty
                  ? 'No active $label banner for this product'
                  : (_errorMsg ?? 'No $label banner uploaded yet'),
              style: const TextStyle(fontSize: 12, color: _aSub),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: _BannerImage(
        filename: _filename!,
        height: 220,
        fit: BoxFit.contain,
      ),
    );
  }
}

class _BannerImage extends StatefulWidget {
  final String filename;
  final double? width;
  final double? height;
  final BoxFit fit;

  const _BannerImage({
    required this.filename,
    this.width,
    this.height = 180,
    this.fit = BoxFit.contain,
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
    _url = ApiService.bannerImageProxyUrl(widget.filename);
  }

  @override
  void didUpdateWidget(_BannerImage old) {
    super.didUpdateWidget(old);
    if (old.filename != widget.filename) {
      _failed = false;
      _url = ApiService.bannerImageProxyUrl(widget.filename);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return _placeholder('Failed to load banner');

    return Image.network(
      _url,
      key: ValueKey(_url),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _failed = true);
        });
        return _placeholder('Failed to load banner');
      },
      loadingBuilder: (_, child, event) {
        if (event == null) return child;
        return SizedBox(
          width: widget.width,
          height: widget.height,
          child: const Center(
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: _aPrimary,
            ),
          ),
        );
      },
    );
  }

  Widget _placeholder(String msg) => Container(
    width: widget.width,
    height: widget.height,
    decoration: BoxDecoration(
      color: _aBg,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: _aBorder),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.image_not_supported_outlined, size: 32, color: _aSub),
        const SizedBox(height: 6),
        Text(msg, style: const TextStyle(fontSize: 12, color: _aSub)),
      ],
    ),
  );
}
