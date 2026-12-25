import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import '../../services/image_processor.dart';

// ─── Design Tokens ─────────────────────────────────────────────────────────
const Color _kBg = Color(0xFFF5F6FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kCard = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF2563EB); // Blue-600
const Color _kPrimaryLight = Color(0xFF60A5FA);
const Color _kPrimaryDark = Color(0xFF1D4ED8);
const Color _kSuccess = Color(0xFF10B981);
const Color _kDanger = Color(0xFFEF4444);
const Color _kWarning = Color(0xFFF59E0B);
const Color _kInfo = Color(0xFF3B82F6);
const Color _kGray = Color(0xFF6B7280);
const Color _kGrayLight = Color(0xFFE5E7EB);

const double _kRadius = 12.0;
const double _kCardRadius = 16.0;
const int _perPage = 20;

// ─── Business Types ────────────────────────────────────────────────────────
class _BusinessTypeOption {
  final String value; // sent to / received from the API
  final String label;
  final String asset; // logo shown in avatars
  final Color color;
  const _BusinessTypeOption({
    required this.value,
    required this.label,
    required this.asset,
    required this.color,
  });
}

const List<_BusinessTypeOption> _kBusinessTypes = [
  _BusinessTypeOption(
    value: 'hyviun',
    label: 'Hyviun',
    asset: 'assets/hyviun.png',
    color: Color(0xFF2563EB),
  ),
  _BusinessTypeOption(
    value: 'velon',
    label: 'Velon',
    asset: 'assets/velon.jpeg',
    color: Color(0xFF7C3AED),
  ),
];

_BusinessTypeOption? _businessOption(String? value) {
  final v = (value ?? '').trim().toLowerCase();
  for (final o in _kBusinessTypes) {
    if (o.value == v) return o;
  }
  return null;
}

/// Round logo avatar for a business type (hyviun.png / velon.jpeg).
/// Falls back to a store icon when the type is empty or unknown.
class _BusinessAvatar extends StatelessWidget {
  final String? businessType;
  final double size;
  const _BusinessAvatar({required this.businessType, this.size = 38});

  @override
  Widget build(BuildContext context) {
    final opt = _businessOption(businessType);
    final fallback = Container(
      color: _kBg,
      alignment: Alignment.center,
      child: Icon(
        Icons.storefront_outlined,
        size: size * 0.5,
        color: _kSubtext,
      ),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _kWhite,
        border: Border.all(
          color: (opt?.color ?? _kBorder).withOpacity(0.35),
          width: 1.2,
        ),
      ),
      child: ClipOval(
        child:
            opt == null
                ? fallback
                : Image.asset(
                  opt.asset,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => fallback,
                ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

class _Category {
  final String id;
  final String name;
  _Category({required this.id, required this.name});
  factory _Category.fromJson(Map<String, dynamic> j) => _Category(
    id: j['category_id'].toString(),
    name: j['category_name'] ?? '',
  );
}

class _Unit {
  final String id;
  final String name;
  _Unit({required this.id, required this.name});
  factory _Unit.fromJson(Map<String, dynamic> j) =>
      _Unit(id: j['unit_id'].toString(), name: j['unit_name'] ?? '');
}

class _Slot {
  final String id;
  final String name;
  final String startTime;
  final String endTime;
  final String? startTimeFormatted;
  final String? endTimeFormatted;
  _Slot({
    required this.id,
    required this.name,
    required this.startTime,
    required this.endTime,
    this.startTimeFormatted,
    this.endTimeFormatted,
  });
  factory _Slot.fromJson(Map<String, dynamic> j) => _Slot(
    id: j['slot_id'].toString(),
    name: j['slot_name'] ?? '',
    startTime: j['start_time'] ?? '',
    endTime: j['end_time'] ?? '',
    startTimeFormatted: j['start_time_formatted']?.toString(),
    endTimeFormatted: j['end_time_formatted']?.toString(),
  );

  String get displayTime {
    final start = startTimeFormatted ?? startTime;
    final end = endTimeFormatted ?? endTime;
    return '${_formatTimeSimple(start)} - ${_formatTimeSimple(end)}';
  }

  String _formatTimeSimple(String timeStr) {
    if (timeStr.isEmpty) return '';
    // Handle format like "05:00:00 AM"
    final match = RegExp(
      r'^(\d{2}):\d{2}:\d{2}\s+(AM|PM)$',
    ).firstMatch(timeStr);
    if (match != null) {
      int hour = int.parse(match.group(1)!);
      final ampm = match.group(2)!.toLowerCase();
      if (hour > 12)
        hour -= 12;
      else if (hour == 0)
        hour = 12;
      return '$hour $ampm';
    }
    return timeStr;
  }
}

class _Product {
  final String productId;
  final String productName;
  final String displayName;
  final String? tamilName;
  final String? aliasName;
  final String categoryId;
  final String categoryName;
  final String unitId;
  final String unit;
  final double tolerancePercentage;
  final String? description;
  final int shelfLife;
  final String? availableDays;
  final String businessType;
  final bool hasVelonDetails;
  final List<Map<String, dynamic>> velonDetails;
  final List<_Slot> slots;
  final bool isActive;
  final double currentStock;
  final String? stockStatus;
  final int? remainingShelfLife;
  final String? shelfLifeEndDate;
  final String? shelfLifeBand;
  final bool isWastageRisk;
  final double? lastMonthSales;
  final String? latestPurchaseDate;
  final String? createdAt;
  final String? updatedAt;

  _Product({
    required this.productId,
    required this.productName,
    required this.displayName,
    this.tamilName,
    this.aliasName,
    required this.categoryId,
    required this.categoryName,
    required this.unitId,
    required this.unit,
    required this.tolerancePercentage,
    this.description,
    required this.shelfLife,
    this.availableDays,
    this.businessType = '',
    this.hasVelonDetails = false,
    this.velonDetails = const [],
    this.slots = const [],
    required this.isActive,
    required this.currentStock,
    this.stockStatus,
    this.remainingShelfLife,
    this.shelfLifeEndDate,
    this.shelfLifeBand,
    required this.isWastageRisk,
    this.lastMonthSales,
    this.latestPurchaseDate,
    this.createdAt,
    this.updatedAt,
  });

  factory _Product.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    int i(dynamic v) => int.tryParse(v?.toString() ?? '0') ?? 0;

    List<_Slot> parseSlots(dynamic slotsData) {
      if (slotsData == null) return [];
      if (slotsData is List) {
        return slotsData.map((s) => _Slot.fromJson(s)).toList();
      }
      return [];
    }

    List<Map<String, dynamic>> parseVelon(dynamic v) {
      if (v is! List) return [];
      return v
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }

    final velonDetails = parseVelon(j['velon_details']);
    final hasVelon = b(j['has_velon_details']) || velonDetails.isNotEmpty;
    final rawType = (j['business_type']?.toString() ?? '').trim().toLowerCase();
    // The list can return business_type = null for products that already have
    // Velon details; those are Velon products.
    final businessType =
        (rawType.isNotEmpty && rawType != 'null')
            ? rawType
            : (hasVelon ? 'velon' : '');

    return _Product(
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name'] ?? '',
      displayName: j['display_name'] ?? '',
      tamilName: j['tamil_name']?.toString(),
      aliasName: j['alias_name']?.toString(),
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name'] ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      unit: j['unit'] ?? '',
      tolerancePercentage: d(j['tolerance_percentage']),
      description: j['description']?.toString(),
      shelfLife: i(j['shelf_life']),
      availableDays: j['available_days']?.toString(),
      businessType: businessType,
      hasVelonDetails: hasVelon,
      velonDetails: velonDetails,
      slots: parseSlots(j['slots']),
      isActive: b(j['active']),
      currentStock: d(j['current_stock']),
      stockStatus: j['stock_status']?.toString(),
      remainingShelfLife:
          j['remaining_shelf_life'] != null
              ? int.tryParse(j['remaining_shelf_life'].toString())
              : null,
      shelfLifeEndDate: j['shelf_life_end_date']?.toString(),
      shelfLifeBand: j['shelf_life_band']?.toString(),
      isWastageRisk: b(j['is_wastage_risk']),
      lastMonthSales:
          j['last_month_sales'] != null
              ? double.tryParse(j['last_month_sales'].toString())
              : null,
      latestPurchaseDate: j['latest_purchase_date']?.toString(),
      createdAt: j['created_at']?.toString(),
      updatedAt: j['updated_at']?.toString(),
    );
  }

  bool get isEditDisabled {
    // Products can be edited if they are active or admin
    return false; // Always editable in admin screen
  }

  String get shelfLifeDisplay {
    if (remainingShelfLife == null) return '-';
    final days = remainingShelfLife!;
    if (days < 0) return 'Expired ${days.abs()} days ago';
    if (days == 0) return 'Expires today';
    return '$days days left';
  }

  Color get shelfLifeColor {
    if (remainingShelfLife == null) return _kSubtext;
    final days = remainingShelfLife!;
    if (days < 0) return _kDanger;
    if (days == 0) return _kDanger;
    if (days <= 7) return _kWarning;
    return _kSuccess;
  }

  String get shelfLifeBandDisplay {
    final band = shelfLifeBand?.toLowerCase() ?? '';
    switch (band) {
      case 'fresh':
        return 'Fresh';
      case 'good':
        return 'Good';
      case 'expiring_soon':
      case 'shelf_life_warning':
        return 'Warning';
      case 'expiring_critical':
      case 'shelf_life_urgency':
        return 'Urgency';
      case 'expired':
      case 'shelf_life_lapsed':
        return 'Lapsed';
      default:
        return band.isNotEmpty ? band : 'Healthy';
    }
  }

  Color get shelfLifeBandColor {
    final band = shelfLifeBand?.toLowerCase() ?? '';
    switch (band) {
      case 'fresh':
      case 'good':
      case 'healthy':
        return _kSuccess;
      case 'expiring_soon':
      case 'shelf_life_warning':
        return _kWarning;
      case 'expiring_critical':
      case 'shelf_life_urgency':
      case 'needs_attention':
        return _kDanger;
      case 'expired':
      case 'shelf_life_lapsed':
        return _kGray;
      default:
        return _kSubtext;
    }
  }

  String get stockStatusDisplay {
    final status = (stockStatus ?? '').toLowerCase().trim().replaceAll(
      ' ',
      '_',
    );
    switch (status) {
      case 'in_stock':
        return 'In Stock';
      case 'good_stock':
        return 'Good Stock';
      case 'low_stock':
        return 'Low Stock';
      case 'out_of_stock':
        return 'Out of Stock';
      case 'wastage_risk':
        return 'Wastage Risk';
      default:
        return stockStatus ?? 'Unknown';
    }
  }

  Color get stockStatusColor {
    final status = (stockStatus ?? '').toLowerCase().trim().replaceAll(
      ' ',
      '_',
    );
    switch (status) {
      case 'in_stock':
      case 'good_stock':
        return _kSuccess;
      case 'low_stock':
        return _kWarning;
      case 'out_of_stock':
        return _kDanger;
      case 'wastage_risk':
        return _kDanger;
      default:
        return _kSubtext;
    }
  }
}

class _PaginationData {
  final int currentPage;
  final int totalPages;
  final int totalItems;
  _PaginationData({
    required this.currentPage,
    required this.totalPages,
    required this.totalItems,
  });
  factory _PaginationData.fromJson(Map<String, dynamic> j) => _PaginationData(
    currentPage: int.tryParse(j['current_page']?.toString() ?? '1') ?? 1,
    totalPages: int.tryParse(j['total_pages']?.toString() ?? '1') ?? 1,
    totalItems: int.tryParse(j['total_items']?.toString() ?? '0') ?? 0,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class _VelonIssue {
  final int step; // sheet tab that holds the offending field
  final String message;
  const _VelonIssue(this.step, this.message);
}

// ─── Velon Product Details (extra fields when business_type == 'velon') ────
/// Holds every Velon-only field. Lives in the screen state, is handed to the
/// form sheet, and maps 1:1 to create_velon_product_details /
/// update_velon_product_details / get_velon_product_details.
class _VelonFormData {
  String velonDetailId = '';
  String productType = '';
  bool codAvailable = false;
  bool fatImprovement = false;
  bool digestionSupport = false;
  bool immunitySupport = false;
  bool labTested = false;
  bool technicalGuidance = false;

  static const List<String> productTypes = [
    'Feed',
    'Supplement',
    'Medicine',
    'Equipment',
  ];

  static const List<String> _numericKeys = [
    'purchase_price',
    'gst_percentage',
    'weight',
  ];

  static const List<String> _textKeys = [
    'brand_name',
    'product_sub_category',
    'product_code',
    'full_description',
    'short_description',
    'discount_percentage', // text: "10%", "On Request" ...
    'delivery_charges', // text: "50", "Free" ...
    'dispatch_time',
    'estimated_delivery_time',
    'pack_size',
    'suitable_age_group',
    'suitable_milk_yield_range',
    'breed_recommendation',
    'usage_purpose',
    'feeding_quantity_per_day',
    'feeding_time',
    'transition_method',
    'usage_duration',
    'water_requirement',
    'storage_instructions',
    'important_notes',
    'expected_result_time',
    'milk_increase_expectation',
    'protein_percentage',
    'calcium_percentage',
    'fiber_percentage',
    'vitamins_included',
    'minerals_included',
    'manufacturing_date', // yyyy-MM-dd
    'expiry_date', // yyyy-MM-dd
    'shelf_life', // text: "24 months"
    'batch_number',
    'fssai_number',
    'iso_gmp_certified',
    'support_contact_number',
    'whatsapp_number',
    'support_timing',
  ];

  final Map<String, TextEditingController> t = {
    for (final k in [..._numericKeys, ..._textKeys]) k: TextEditingController(),
  };

  final List<TextEditingController> variants = [TextEditingController()];
  final List<TextEditingController> animals = [TextEditingController()];
  final List<TextEditingController> benefits = [TextEditingController()];
  final List<TextEditingController> ingredients = [TextEditingController()];

  TextEditingController c(String key) => t[key]!;

  String _txt(String key) => t[key]!.text.trim();
  String? _nullable(String key) {
    final v = _txt(key);
    return v.isEmpty ? null : v;
  }

  double? _num(String key) => double.tryParse(_txt(key));

  List<String> _clean(List<TextEditingController> l) =>
      l.map((e) => e.text.trim()).where((e) => e.isNotEmpty).toList();

  void removeRow(List<TextEditingController> list, int index) {
    if (list.length <= 1) return;
    final removed = list.removeAt(index);
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  /// Body for create_velon_product_details / update_velon_product_details.
  Map<String, dynamic> toJson({
    required String qsProductId,
    required String qsProductName,
  }) {
    return {
      'qs_product_id': qsProductId,
      'qs_product_name': qsProductName,
      'brand_name': _nullable('brand_name'),
      'product_sub_category': _nullable('product_sub_category'),
      'product_code': _nullable('product_code'),
      'product_type': productType.isEmpty ? null : productType,
      'full_description': _nullable('full_description'),
      'short_description': _nullable('short_description'),
      'purchase_price': _num('purchase_price'),
      'gst_percentage': _num('gst_percentage'),
      'discount_percentage': _nullable('discount_percentage'),
      'dispatch_time': _nullable('dispatch_time'),
      'estimated_delivery_time': _nullable('estimated_delivery_time'),
      'delivery_charges': _nullable('delivery_charges'),
      'cod_available': codAvailable ? 1 : 0,
      'weight': _num('weight'),
      'pack_size': _nullable('pack_size'),
      'variants_available': _clean(variants), // always a list, never null
      'suitable_animals': _clean(animals),
      'suitable_age_group': _nullable('suitable_age_group'),
      'suitable_milk_yield_range': _nullable('suitable_milk_yield_range'),
      'breed_recommendation': _nullable('breed_recommendation'),
      'usage_purpose': _nullable('usage_purpose'),
      'feeding_quantity_per_day': _nullable('feeding_quantity_per_day'),
      'feeding_time': _nullable('feeding_time'),
      'transition_method': _nullable('transition_method'),
      'usage_duration': _nullable('usage_duration'),
      'water_requirement': _nullable('water_requirement'),
      'storage_instructions': _nullable('storage_instructions'),
      'important_notes': _nullable('important_notes'),
      'main_benefits': _clean(benefits),
      'expected_result_time': _nullable('expected_result_time'),
      'milk_increase_expectation': _nullable('milk_increase_expectation'),
      'fat_improvement': fatImprovement ? 'Yes' : null,
      'digestion_support': digestionSupport ? 'Yes' : null,
      'immunity_support': immunitySupport ? 'Yes' : null,
      'protein_percentage': _nullable('protein_percentage'),
      'calcium_percentage': _nullable('calcium_percentage'),
      'fiber_percentage': _nullable('fiber_percentage'),
      'vitamins_included': _nullable('vitamins_included'),
      'minerals_included': _nullable('minerals_included'),
      'main_ingredients': _clean(ingredients),
      'manufacturing_date': _toIsoDate(_txt('manufacturing_date')),
      'expiry_date': _toIsoDate(_txt('expiry_date')),
      'shelf_life': _nullable('shelf_life'),
      'batch_number': _nullable('batch_number'),
      'fssai_number': _nullable('fssai_number'),
      'iso_gmp_certified': _nullable('iso_gmp_certified'),
      'lab_tested': labTested ? 1 : 0,
      'support_contact_number': _nullable('support_contact_number'),
      'whatsapp_number': _nullable('whatsapp_number'),
      'support_timing': _nullable('support_timing'),
      'technical_guidance_available': technicalGuidance ? 1 : 0,
    };
  }

  // ── Validation ────────────────────────────────────────────────────────────
  // Tab index (in the sheet) of each validated field, in tab order.
  static const Map<String, int> _fieldStep = {
    'brand_name': 2,
    'product_code': 2,
    'short_description': 2,
    'weight': 2,
    'purchase_price': 2,
    'gst_percentage': 2,
    'discount_percentage': 2,
    'delivery_charges': 2,
    'protein_percentage': 4,
    'calcium_percentage': 4,
    'fiber_percentage': 4,
    'manufacturing_date': 4,
    'expiry_date': 4,
    'shelf_life': 4,
    'batch_number': 4,
    'fssai_number': 4,
    'support_contact_number': 4,
    'whatsapp_number': 4,
  };

  static const Map<String, String> _fieldLabel = {
    'brand_name': 'Brand name',
    'product_code': 'Product code',
    'short_description': 'Short description',
    'weight': 'Weight',
    'purchase_price': 'Purchase price',
    'gst_percentage': 'GST',
    'discount_percentage': 'Discount',
    'delivery_charges': 'Delivery charges',
    'protein_percentage': 'Protein %',
    'calcium_percentage': 'Calcium %',
    'fiber_percentage': 'Fiber %',
    'manufacturing_date': 'Manufacturing date',
    'expiry_date': 'Expiry date',
    'shelf_life': 'Shelf life',
    'batch_number': 'Batch number',
    'fssai_number': 'FSSAI number',
    'support_contact_number': 'Support contact',
    'whatsapp_number': 'WhatsApp number',
  };

  static final RegExp _mobile = RegExp(r'^[6-9]\d{9}$');
  static final RegExp _plainNumber = RegExp(r'^\d{1,3}(\.\d{1,2})?\s*%?$');

  /// Error for one field (null = valid / empty optional field).
  String? fieldError(String key) {
    final v = _txt(key);
    if (v.isEmpty) return null;
    switch (key) {
      case 'brand_name':
        return v.length > 100 ? 'Max 100 characters' : null;
      case 'product_code':
        return RegExp(r'^[A-Za-z0-9][A-Za-z0-9\-_/. ]{0,49}$').hasMatch(v)
            ? null
            : 'Letters, numbers, - _ / . only (max 50)';
      case 'short_description':
        return v.length > 255 ? 'Max 255 characters' : null;
      case 'weight':
        final w = double.tryParse(v);
        if (w == null) return 'Enter a valid number';
        if (w <= 0) return 'Must be greater than 0';
        if (w > 100000) return 'Value is too large';
        return null;
      case 'purchase_price':
        final p = double.tryParse(v);
        if (p == null) return 'Enter a valid amount';
        if (p < 0) return 'Cannot be negative';
        if (p > 10000000) return 'Value is too large';
        return null;
      case 'gst_percentage':
        final g = double.tryParse(v);
        if (g == null) return 'Enter a valid number';
        if (g < 0 || g > 100) return 'Must be between 0 and 100';
        return null;
      case 'discount_percentage':
        // Free text is allowed ("On Request"), but a plain number must be a
        // valid percentage.
        if (RegExp(r'^\d+(\.\d+)?\s*%?$').hasMatch(v)) {
          final d = double.tryParse(v.replaceAll('%', '').trim());
          if (d == null || d > 100) return 'Cannot exceed 100%';
        }
        return v.length > 100 ? 'Max 100 characters' : null;
      case 'delivery_charges':
        if (RegExp(r'^\d+(\.\d+)?$').hasMatch(v) && double.parse(v) < 0) {
          return 'Cannot be negative';
        }
        return v.length > 100 ? 'Max 100 characters' : null;
      case 'protein_percentage':
      case 'calcium_percentage':
      case 'fiber_percentage':
        if (!_plainNumber.hasMatch(v)) return 'Enter a number from 0 to 100';
        final n = double.tryParse(v.replaceAll('%', '').trim());
        if (n == null || n > 100) return 'Enter a number from 0 to 100';
        return null;
      case 'manufacturing_date':
        final m = _parseDmy(v);
        if (m == null) return 'Invalid date (use DD-MM-YYYY)';
        if (m.isAfter(DateTime.now())) return 'Cannot be in the future';
        return null;
      case 'expiry_date':
        final e = _parseDmy(v);
        if (e == null) return 'Invalid date (use DD-MM-YYYY)';
        final mfg = _parseDmy(_txt('manufacturing_date'));
        if (mfg != null && e.isBefore(mfg)) {
          return 'Must be after the manufacturing date';
        }
        return null;
      case 'shelf_life':
      case 'batch_number':
        return v.length > 100 ? 'Max 100 characters' : null;
      case 'fssai_number':
        // Free text such as "Not Applicable" is allowed; a pure number must
        // be a real 14-digit FSSAI licence number.
        if (RegExp(r'^\d+$').hasMatch(v) && v.length != 14) {
          return 'FSSAI number must be 14 digits';
        }
        return v.length > 100 ? 'Max 100 characters' : null;
      case 'support_contact_number':
      case 'whatsapp_number':
        return _mobile.hasMatch(v)
            ? null
            : 'Enter a valid 10-digit mobile number';
    }
    return null;
  }

  /// First problem across ALL Velon tabs (tab order), or null when valid.
  _VelonIssue? firstIssue() {
    final keys =
        _fieldStep.keys.toList()
          ..sort((a, b) => _fieldStep[a]!.compareTo(_fieldStep[b]!));
    for (final k in keys) {
      final e = fieldError(k);
      if (e != null)
        return _VelonIssue(_fieldStep[k]!, '${_fieldLabel[k]}: $e');
    }
    return null;
  }

  static String _normalizePhone(String raw) {
    var d = raw.replaceAll(RegExp(r'\D'), '');
    if (d.length == 12 && d.startsWith('91')) d = d.substring(2);
    if (d.length == 11 && d.startsWith('0')) d = d.substring(1);
    return d;
  }

  void _resetList(List<TextEditingController> target, [List<String>? values]) {
    target.clear();
    if (values == null || values.isEmpty) {
      target.add(TextEditingController());
    } else {
      target.addAll(values.map((v) => TextEditingController(text: v)));
    }
  }

  void reset() {
    velonDetailId = '';
    productType = '';
    codAvailable = false;
    fatImprovement = false;
    digestionSupport = false;
    immunitySupport = false;
    labTested = false;
    technicalGuidance = false;
    for (final c in t.values) {
      c.clear();
    }
    _resetList(variants);
    _resetList(animals);
    _resetList(benefits);
    _resetList(ingredients);
  }

  /// Fills the form from a product in get_velon_product_details.
  void loadFrom(Map<String, dynamic> p) {
    reset();

    String str(dynamic v) {
      if (v == null) return '';
      final x = v.toString();
      return x == 'null' ? '' : x;
    }

    bool flag(dynamic v) =>
        v == true || v == 1 || v == '1' || v.toString().toLowerCase() == 'true';
    bool yes(dynamic v) => v?.toString().trim().toLowerCase() == 'yes';

    List<String> list(dynamic v) {
      dynamic x = v;
      if (x is String && x.trim().isNotEmpty) {
        try {
          x = jsonDecode(x);
        } catch (_) {
          x = [x];
        }
      }
      if (x is! List) return [];
      return x
          .map((e) {
            if (e is Map) {
              final n = str(e['ingredient'] ?? e['name']);
              final val = str(e['value']);
              return val.isEmpty ? n : '$n ($val)';
            }
            return str(e);
          })
          .where((e) => e.trim().isNotEmpty)
          .toList();
    }

    // Update vs create is decided by this id: present -> update_velon_product_details,
    // empty -> create_velon_product_details. Accept the likely key spellings.
    velonDetailId = str(
      p['velon_detail_id'] ?? p['velon_details_id'] ?? p['detail_id'],
    );
    if (velonDetailId.isEmpty) {
      // If an EXISTING product lands here, the API sent the id under another key.
      debugPrint('Velon detail id missing. Keys in velon_details: ${p.keys}');
    }

    for (final k in [..._numericKeys, ..._textKeys]) {
      var v = str(p[k]);
      if ((k == 'manufacturing_date' || k == 'expiry_date') && v.length >= 10) {
        v = _toDmy(v.substring(0, 10));
      }
      if (k == 'support_contact_number' || k == 'whatsapp_number') {
        v = _normalizePhone(v);
      }
      t[k]!.text = v;
    }

    productType = str(p['product_type']);
    codAvailable = flag(p['cod_available']);
    fatImprovement = yes(p['fat_improvement']);
    digestionSupport = yes(p['digestion_support']);
    immunitySupport = yes(p['immunity_support']);
    labTested = flag(p['lab_tested']);
    technicalGuidance = flag(p['technical_guidance_available']);

    _resetList(variants, list(p['variants_available']));
    _resetList(animals, list(p['suitable_animals']));
    _resetList(benefits, list(p['main_benefits']));
    _resetList(ingredients, list(p['main_ingredients']));
  }

  void dispose() {
    for (final c in t.values) {
      c.dispose();
    }
    for (final l in [variants, animals, benefits, ingredients]) {
      for (final c in l) {
        c.dispose();
      }
    }
  }
}

class UniversalProductCreationScreen extends StatefulWidget {
  const UniversalProductCreationScreen({super.key});

  @override
  State<UniversalProductCreationScreen> createState() =>
      _UniversalProductCreationScreenState();
}

class _UniversalProductCreationScreenState
    extends State<UniversalProductCreationScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Admin';

  @override
  String getAnalyticsPageName() => 'UniversalProductCreation';
  final _api = ApiService();

  // ── Filter State ──────────────────────────────────────────────────────────
  final _searchController = TextEditingController();
  String _statusFilter = 'active';
  final List<String> _shelfLifeFilters = [];
  final List<String> _stockFilters = [];
  // Hyviun / Velon toggle in the search row (one at a time, default Hyviun)
  final List<String> _businessTypeFilters = ['hyviun'];
  String _categoryFilter = '';
  String _categoryFilterName = '';
  String _stockSortOrder = 'default'; // 'default' | 'asc' | 'desc'

  // ── Category Filter Data (passed into the filter sheet) ──────────────────
  final TextEditingController _categoryFilterController =
      TextEditingController();
  List<_Category> _allCategories = [];

  // ── Modal Data ────────────────────────────────────────────────────────────
  List<_Category> _modalCategories = [];
  List<_Unit> _modalUnits = [];
  List<_Slot> _modalSlots = [];
  final Map<String, bool> _selectedDays = {};
  final Map<String, bool> _selectedSlots = {};

  // ── Product List ──────────────────────────────────────────────────────────
  List<_Product> _products = [];
  bool _loading = true;
  bool _refreshing = false;
  String? _loadError;

  // ── Pagination ────────────────────────────────────────────────────────────
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalItems = 0;

  // ── Summary ──────────────────────────────────────────────────────────────
  int get _totalProducts => _totalItems;
  int _activeProducts = 0;
  int _expiringSoon = 0;
  int _lowStock = 0;
  int _outOfStock = 0;
  int _categoriesCount = 0;

  // ── Employee ──────────────────────────────────────────────────────────────
  String _employeeId = '';
  String _employeeName = '';
  bool _isAdmin = false;

  // ── Modal Form State ──────────────────────────────────────────────────────
  final _formKey = GlobalKey<FormState>();
  final _productNameController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _tamilNameController = TextEditingController();
  final _aliasNameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _toleranceController = TextEditingController();
  final _shelfLifeController = TextEditingController();
  String _selectedCategoryId = '';
  String _selectedCategoryName = '';
  String _selectedUnitId = '';
  String _selectedUnitName = '';
  String _selectedBusinessType = '';
  String _editingProductId = '';
  // Velon-only extras (shown as extra tabs when business type == velon)
  final _VelonFormData _velon = _VelonFormData();
  // True once the Quick Store product was created/updated from the sheet, so
  // the list refreshes even if the sheet is closed before the final save.
  bool _qsDirty = false;
  // The product form lives in a bottom sheet (a separate route), so a plain
  // setState() on this screen never rebuilds it. These notifiers push error /
  // loading state straight into the sheet.
  final ValueNotifier<bool> _isSubmitting = ValueNotifier<bool>(false);
  final ValueNotifier<String?> _formError = ValueNotifier<String?>(null);

  @override
  void initState() {
    super.initState();
    _loadInitialData();
    _loadEmployeeProfile();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _categoryFilterController.dispose();
    _productNameController.dispose();
    _displayNameController.dispose();
    _tamilNameController.dispose();
    _aliasNameController.dispose();
    _descriptionController.dispose();
    _toleranceController.dispose();
    _shelfLifeController.dispose();
    _velon.dispose();
    _isSubmitting.dispose();
    _formError.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ERROR HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  /// Pulls the server's message out of an API response.
  /// Handles: {content:{error:true,message:'...'}}, {message:'...'}, etc.
  String _apiErrorMessage(
    dynamic data, {
    String fallback = 'Something went wrong',
  }) {
    try {
      if (data is Map) {
        final content = data['content'];
        if (content is Map) {
          final m = content['message'] ?? content['error_message'];
          if (m is String && m.trim().isNotEmpty) return m.trim();
        } else if (content is String && content.trim().isNotEmpty) {
          return content.trim();
        }
        final m = data['message'];
        if (m is String && m.trim().isNotEmpty) return m.trim();
      }
    } catch (_) {}
    return fallback;
  }

  /// True when the response is a failure (error flag set, or no content).
  bool _isApiError(dynamic data) {
    if (data is! Map) return true;
    final content = data['content'];
    if (content == null) return true;
    if (content is Map && content['error'] == true) return true;
    return false;
  }

  /// Converts any thrown exception into a short, user-friendly message.
  String _friendlyError(Object e) {
    final text = e.toString().toLowerCase();
    if (text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('xmlhttprequest error') ||
        text.contains('connection refused') ||
        text.contains('network is unreachable')) {
      return 'No internet connection. Please check your network and try again.';
    }
    if (e is TimeoutException) {
      return 'The request timed out. Please try again.';
    }
    if (e is FormatException) {
      return 'Received an unexpected response from the server.';
    }
    return 'Something went wrong. Please try again.';
  }

  void _showSnack(String message, {bool isError = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? _kDanger : _kSuccess,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // INITIAL DATA LOADING
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _loadEmployeeProfile() async {
    try {
      final profile = await _api.getEmployeeProfile();
      print('📊 Profile data: $profile'); // ← ADD THIS
      print('📊 is_super_admin: ${profile['is_super_admin']}'); // ← ADD THIS
      print('📊 is_admin: ${profile['is_admin']}'); // ← ADD THIS

      if (mounted) {
        setState(() {
          _employeeId = profile['employee_id']?.toString() ?? '';
          _employeeName = profile['name']?.toString() ?? '';
          // CHANGE THIS LINE - check both super_admin AND admin
          _isAdmin =
              (profile['is_super_admin'] == true) ||
              (profile['is_admin'] == true);
          print('📊 _isAdmin set to: $_isAdmin'); // ← ADD THIS
        });
      }
    } catch (e) {
      print('❌ Error loading employee profile: $e'); // ← ADD THIS
    }
  }

  Future<void> _loadInitialData() async {
    await _fetchCategories();
    await _fetchUnits();
    await _fetchSlots();
    await _loadProducts();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: FETCH CATEGORIES
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _fetchCategories() async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_product_category_list',
        vcon: {},
      );
      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['product_category'] as List? ?? [];
        final categories = list.map((e) => _Category.fromJson(e)).toList();
        if (mounted) {
          setState(() {
            _allCategories = categories;
            _modalCategories = categories;
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching categories: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: FETCH UNITS
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _fetchUnits() async {
    try {
      final data = await _api.callApi(requestTag: 'get_units_list', vcon: {});
      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['units'] as List? ?? [];
        if (mounted) {
          setState(() {
            _modalUnits = list.map((e) => _Unit.fromJson(e)).toList();
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching units: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: FETCH SLOTS
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _fetchSlots() async {
    try {
      final data = await _api.callApi(requestTag: 'get_slots', vcon: {});
      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['data'] as List? ?? [];
        if (mounted) {
          setState(() {
            _modalSlots = list.map((e) => _Slot.fromJson(e)).toList();
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching slots: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: LOAD PRODUCTS (with filters and pagination)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _loadProducts({bool silent = false}) async {
    if (!mounted) return;
    setState(() {
      if (silent) {
        _refreshing = true;
      } else {
        _loading = true;
      }
      _loadError = null;
    });

    try {
      final requestData = {
        'page': _currentPage,
        'per_page': _perPage,
        'search_term': _searchController.text.trim(),
        'status_filter': _statusFilter, // all | active | inactive
        'shelf_life_filter':
            _shelfLifeFilters.isNotEmpty ? _shelfLifeFilters : null,
        'stock_filter': _stockFilters.isNotEmpty ? _stockFilters : null,
        'category_id': _categoryFilter.isNotEmpty ? _categoryFilter : null,
        'business_type':
            _businessTypeFilters.isNotEmpty ? _businessTypeFilters : null,
        'sort_filter':
            _stockSortOrder == 'default'
                ? 'default'
                : _stockSortOrder == 'asc'
                ? 'stock_asc'
                : 'stock_desc',
      };

      // Remove null values
      final cleanData = Map<String, dynamic>.from(requestData)..removeWhere(
        (key, value) => value == null || (value is List && value.isEmpty),
      );

      final data = await _api.callApi(
        requestTag: 'get_quick_store_product_list_pagination',
        vcon: cleanData,
      );

      if (data['content'] != null && data['content']['error'] != true) {
        final content = data['content'];
        final pagination = content['pagination'];
        if (pagination != null) {
          final p = _PaginationData.fromJson(pagination);
          _currentPage = p.currentPage;
          _totalPages = p.totalPages;
          _totalItems = p.totalItems;
        }

        final products = content['products'] as List? ?? [];
        final productList = products.map((e) => _Product.fromJson(e)).toList();

        // Calculate summary stats
        int active = 0, expiring = 0, lowStock = 0, outOfStock = 0;
        final categories = <String>{};

        for (final p in productList) {
          if (p.isActive) active++;
          if (p.remainingShelfLife != null &&
              p.remainingShelfLife! > 0 &&
              p.remainingShelfLife! <= 7) {
            expiring++;
          }
          if (p.currentStock == 0) {
            outOfStock++;
          } else if (p.currentStock < 10) {
            lowStock++;
          }
          categories.add(p.categoryName);
        }

        if (mounted) {
          setState(() {
            _products = productList;
            _activeProducts = active;
            _expiringSoon = expiring;
            _lowStock = lowStock;
            _outOfStock = outOfStock;
            _categoriesCount = categories.length;
            _loading = false;
            _refreshing = false;
          });
        }
      } else {
        throw Exception(
          data['content']?['message'] ?? 'Failed to load products',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadError = e.toString();
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: ADD/UPDATE PRODUCT
  // ─────────────────────────────────────────────────────────────────────────

  /// Validates + creates/updates the Quick Store product (the ORIGINAL
  /// add_quick_store_product / update_quick_store_product APIs, unchanged).
  /// On a fresh create the returned product_id is stored in
  /// [_editingProductId], so any later call becomes an update (never a
  /// duplicate) and Velon details can be attached to it.
  /// Returns true on success; on failure the message is in [_formError].
  Future<bool> _persistQsProduct() async {
    // Validate days
    final selectedDays = _getSelectedDays();
    if (selectedDays.isEmpty) {
      _formError.value = 'Please select at least one available day';
      return false;
    }

    if (_selectedBusinessType.isEmpty) {
      _formError.value = 'Please select a business type';
      return false;
    }

    // Validate slots
    final selectedSlots = _getSelectedSlots();
    if (selectedSlots.isEmpty) {
      _formError.value = 'Please select at least one slot';
      return false;
    }

    _formError.value = null;

    try {
      final isEdit = _editingProductId.isNotEmpty;
      final requestTag =
          isEdit ? 'update_quick_store_product' : 'add_quick_store_product';

      final params = {
        'product_name': _productNameController.text.trim(),
        'display_name': _displayNameController.text.trim(),
        'tamil_name': _tamilNameController.text.trim(),
        'alias_name': _aliasNameController.text.trim(),
        'category_id': _selectedCategoryId,
        'category_name': _selectedCategoryName,
        'unit_id': _selectedUnitId,
        'unit': _selectedUnitName,
        'tolerance_percentage':
            double.tryParse(_toleranceController.text.trim()) ?? 0.0,
        'description': _descriptionController.text.trim(),
        'shelf_life': int.tryParse(_shelfLifeController.text.trim()) ?? 1,
        'available_days': selectedDays.join(','),
        'slots':
            selectedSlots
                .map((s) => {'slot_id': s.id, 'slot_name': s.name})
                .toList(),
        'business_type': _selectedBusinessType,
      };

      if (isEdit) {
        params['product_id'] = _editingProductId;
      }

      final data = await _api
          .callApi(requestTag: requestTag, vcon: params)
          .timeout(const Duration(seconds: 30));

      if (_isApiError(data)) {
        // e.g. "Quick Store Product Already Exist!" -> shown inside the sheet
        _formError.value = _apiErrorMessage(
          data,
          fallback: 'Failed to save product',
        );
        return false;
      }

      if (!isEdit) {
        // Response: content.product.product_id  (e.g. "QPID_01574")
        String newId = '';
        final content = data['content'];
        if (content is Map && content['product'] is Map) {
          newId = (content['product']['product_id'] ?? '').toString();
        }
        _qsDirty = true;
        if (newId.isEmpty) {
          _formError.value =
              'Product was created but its ID was not returned. '
              'Please close this form and check the product list.';
          return false;
        }
        _editingProductId = newId;
      }
      _qsDirty = true;
      return true;
    } catch (e) {
      debugPrint('Save product error: $e');
      _formError.value = _friendlyError(e);
      return false;
    }
  }

  /// Hyviun (and final step of the basic flow): save the QS product and close.
  Future<void> _saveProduct() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isSubmitting.value) return; // prevent double taps
    _isSubmitting.value = true;
    _formError.value = null;

    try {
      final wasEdit = _editingProductId.isNotEmpty;
      final ok = await _persistQsProduct();
      if (ok && mounted) {
        _qsDirty = false;
        Navigator.pop(context); // Close modal
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              wasEdit
                  ? 'Product updated successfully!'
                  : 'Product created successfully!',
            ),
            backgroundColor: _kSuccess,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
        _loadProducts();
      }
    } finally {
      _isSubmitting.value = false;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // VELON: continue (save QS product) → load details → save details
  // ─────────────────────────────────────────────────────────────────────────

  /// Called by "Save & Continue" on the Details tab when business type is
  /// Velon. Creates/updates the Quick Store product first (the Velon fields
  /// for an existing product were already filled from the list response when
  /// the sheet opened). Returns true when the sheet may move on to the Velon tabs.
  Future<bool> _continueVelon() async {
    if (_isSubmitting.value) return false;
    _isSubmitting.value = true;
    _formError.value = null;
    try {
      return await _persistQsProduct();
    } finally {
      _isSubmitting.value = false;
    }
  }

  /// Final Save on the last Velon tab:
  /// create_velon_product_details (new) or update_velon_product_details
  /// (when a velon_detail_id exists). Uses the QS product id from the
  /// add/update_quick_store_product step.
  Future<void> _saveVelonDetails() async {
    if (_isSubmitting.value) return;
    final issue = _velon.firstIssue();
    if (issue != null) {
      _formError.value = issue.message;
      return;
    }

    _isSubmitting.value = true;
    _formError.value = null;
    try {
      // Save the Quick Store product too, so any Basics/Details change is kept
      // even when the user jumped straight to a Velon tab (edit mode).
      if (!await _persistQsProduct()) return;

      final isUpdate = _velon.velonDetailId.isNotEmpty;
      debugPrint(
        'Velon save -> ${isUpdate ? 'UPDATE' : 'CREATE'} '
        '(product=$_editingProductId, velon_detail_id="${_velon.velonDetailId}")',
      );
      final params = _velon.toJson(
        qsProductId: _editingProductId,
        qsProductName: _productNameController.text.trim(),
      );
      if (isUpdate) params['velon_detail_id'] = _velon.velonDetailId;

      final data = await _api
          .callApi(
            requestTag:
                isUpdate
                    ? 'update_velon_product_details'
                    : 'create_velon_product_details',
            vcon: params,
          )
          .timeout(const Duration(seconds: 30));

      if (!_isApiError(data)) {
        if (mounted) {
          _qsDirty = false;
          Navigator.pop(context); // Close modal
          _showSnack(
            _apiErrorMessage(
              data,
              fallback:
                  isUpdate
                      ? 'Velon product updated successfully!'
                      : 'Velon product created successfully!',
            ),
            isError: false,
          );
          _loadProducts();
        }
      } else {
        _formError.value = _apiErrorMessage(
          data,
          fallback: 'Failed to save Velon details',
        );
      }
    } catch (e) {
      debugPrint('Save velon details error: $e');
      _formError.value = _friendlyError(e);
    } finally {
      _isSubmitting.value = false;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: APPROVE PRODUCT (Admin only)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _approveProduct(String productId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Text('Approve Product?'),
            content: const Text('Do you want to approve this product?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kSuccess,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Approve'),
              ),
            ],
          ),
    );

    if (confirm != true) return;

    try {
      final data = await _api
          .callApi(
            requestTag: 'approve_quick_store_product',
            vcon: {'product_id': productId},
          )
          .timeout(const Duration(seconds: 30));

      if (!_isApiError(data)) {
        _showSnack(
          _apiErrorMessage(data, fallback: 'Product approved successfully!'),
          isError: false,
        );
        _loadProducts();
      } else {
        _showSnack(
          _apiErrorMessage(data, fallback: 'Failed to approve product'),
        );
      }
    } catch (e) {
      debugPrint('Approve product error: $e');
      _showSnack(_friendlyError(e));
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: PURCHASE HISTORY
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _showPurchaseHistory(
    String productId,
    String productName,
  ) async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _PurchaseHistorySheet(
            productId: productId,
            productName: productName,
            api: _api,
            employeeId: _employeeId,
            sessionId: '', // Will be fetched from ApiService
          ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // MODAL OPERATIONS
  // ─────────────────────────────────────────────────────────────────────────

  final GlobalKey _addFabKey = GlobalKey();

  /// Small popup attached to the floating add button: pick Hyviun or Velon,
  /// then the add form opens for that business type.
  Future<void> _showAddTypeMenu() async {
    final fabBox = _addFabKey.currentContext?.findRenderObject() as RenderBox?;
    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox;

    const menuHeight = 2 * 56.0 + 1 + 16;
    RelativeRect position;
    if (fabBox != null) {
      final topLeft = fabBox.localToGlobal(Offset.zero, ancestor: overlayBox);
      // Anchor the menu just above the button, right-aligned with it.
      final top = topLeft.dy - menuHeight - 8;
      position = RelativeRect.fromLTRB(
        overlayBox.size.width,
        top,
        overlayBox.size.width - (topLeft.dx + fabBox.size.width),
        overlayBox.size.height - top,
      );
    } else {
      position = RelativeRect.fromLTRB(
        overlayBox.size.width,
        overlayBox.size.height - 200,
        16,
        0,
      );
    }

    final chosen = await showMenu<String>(
      context: context,
      position: position,
      color: _kWhite,
      elevation: 8,
      shadowColor: Colors.black26,
      constraints: const BoxConstraints(minWidth: 180),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: _kBorder),
      ),
      items: [
        for (int i = 0; i < _kBusinessTypes.length; i++) ...[
          if (i > 0) const PopupMenuDivider(height: 1),
          PopupMenuItem<String>(
            value: _kBusinessTypes[i].value,
            height: 56,
            child: Row(
              children: [
                _BusinessAvatar(
                  businessType: _kBusinessTypes[i].value,
                  size: 32,
                ),
                const SizedBox(width: 12),
                Text(
                  '${_kBusinessTypes[i].label} Product',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: _kBusinessTypes[i].color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
    if (chosen != null && mounted) _openAddModal(chosen);
  }

  void _openAddModal(String businessType) {
    _editingProductId = '';
    _productNameController.clear();
    _displayNameController.clear();
    _tamilNameController.clear();
    _aliasNameController.clear();
    _descriptionController.clear();
    _toleranceController.text = '0.00';
    _shelfLifeController.clear();
    _selectedCategoryId = '';
    _selectedCategoryName = '';
    _selectedUnitId = '';
    _selectedUnitName = '';
    _selectedBusinessType = businessType;
    _velon.reset();
    _qsDirty = false;
    _formError.value = null;
    _selectedDays.clear();
    _selectedSlots.clear();

    // Initialize days
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    for (final day in days) {
      _selectedDays[day] = false;
    }

    _showProductModal(title: 'Add Primary Product');
  }

  void _openEditModal(_Product product) {
    _editingProductId = product.productId;
    _productNameController.text = product.productName;
    _displayNameController.text = product.displayName;
    _tamilNameController.text = product.tamilName ?? '';
    _aliasNameController.text = product.aliasName ?? '';
    _descriptionController.text = product.description ?? '';
    _toleranceController.text = product.tolerancePercentage.toStringAsFixed(2);
    _shelfLifeController.text = product.shelfLife.toString();
    _selectedCategoryId = product.categoryId;
    _selectedCategoryName = product.categoryName;
    _selectedUnitId = product.unitId;
    _selectedUnitName = product.unit;
    _selectedBusinessType = product.businessType;
    // Velon details come embedded in the list response (velon_details[]),
    // so the Velon tabs are filled straight away — no extra API call.
    _velon.reset();
    if (product.velonDetails.isNotEmpty) {
      _velon.loadFrom(product.velonDetails.first);
    }
    _qsDirty = false;
    _formError.value = null;

    // Initialize days
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    for (final day in days) {
      _selectedDays[day] = false;
    }
    if (product.availableDays != null) {
      final available = product.availableDays!.split(',');
      for (final day in available) {
        _selectedDays[day.trim()] = true;
      }
    }

    // Initialize slots
    _selectedSlots.clear();
    for (final slot in product.slots) {
      _selectedSlots[slot.id] = true;
    }

    _showProductModal(title: 'Edit Primary Product');
  }

  Future<void> _showProductModal({required String title}) async {
    // Dropdown data may still be loading (or a first call failed) - retry
    // before opening so Category / Unit are never empty in the modal.
    if (_modalCategories.isEmpty) await _fetchCategories();
    if (_modalUnits.isEmpty) await _fetchUnits();
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (context) => _ProductFormSheet(
            title: title,
            formKey: _formKey,
            productNameController: _productNameController,
            displayNameController: _displayNameController,
            tamilNameController: _tamilNameController,
            aliasNameController: _aliasNameController,
            descriptionController: _descriptionController,
            toleranceController: _toleranceController,
            shelfLifeController: _shelfLifeController,
            categories: _modalCategories,
            units: _modalUnits,
            slots: _modalSlots,
            selectedCategoryId: _selectedCategoryId,
            selectedUnitId: _selectedUnitId,
            selectedBusinessType: _selectedBusinessType,
            selectedDays: _selectedDays,
            selectedSlots: _selectedSlots,
            formError: _formError,
            isSubmitting: _isSubmitting,
            onCategorySelected: (id, name) {
              setState(() {
                _selectedCategoryId = id;
                _selectedCategoryName = name;
              });
            },
            onUnitSelected: (id, name) {
              setState(() {
                _selectedUnitId = id;
                _selectedUnitName = name;
              });
            },
            onBusinessTypeSelected: (value) {
              setState(() => _selectedBusinessType = value);
            },
            isEditing: _editingProductId.isNotEmpty,
            velon: _velon,
            onContinueVelon: _continueVelon,
            onSaveVelon: _saveVelonDetails,
            onSave: _saveProduct,
            onCancel: () => Navigator.pop(context),
          ),
    ).whenComplete(() {
      // Sheet closed (dismissed / cancelled). If the Quick Store product was
      // already created or updated along the way, refresh the list.
      if (_qsDirty) {
        _qsDirty = false;
        if (mounted) _loadProducts(silent: true);
      }
    });
  }

  List<String> _getSelectedDays() {
    final selected = <String>[];
    _selectedDays.forEach((day, isSelected) {
      if (isSelected) selected.add(day);
    });
    return selected;
  }

  List<_Slot> _getSelectedSlots() {
    final selected = <_Slot>[];
    _selectedSlots.forEach((slotId, isSelected) {
      if (isSelected) {
        final slot = _modalSlots.firstWhere((s) => s.id == slotId);
        selected.add(slot);
      }
    });
    return selected;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // VIEW PRODUCT DETAILS
  // ─────────────────────────────────────────────────────────────────────────

  void _showProductDetails(_Product product) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ProductDetailSheet(product: product),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // FILTER HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  void _openFilterSheet() {
    showModalBottomSheet<_FilterResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _FilterSheet(
            statusFilter: _statusFilter,
            categoryFilter: _categoryFilter,
            categoryFilterName: _categoryFilterName,
            shelfLifeFilters: List<String>.from(_shelfLifeFilters),
            stockFilters: List<String>.from(_stockFilters),
            businessTypeFilters: List<String>.from(_businessTypeFilters),
            stockSortOrder: _stockSortOrder,
            categories: _allCategories,
          ),
    ).then((result) {
      if (result == null) return;
      setState(() {
        _statusFilter = result.statusFilter;
        _categoryFilter = result.categoryFilter;
        _categoryFilterName = result.categoryFilterName;
        _categoryFilterController.text = result.categoryFilterName;
        _shelfLifeFilters
          ..clear()
          ..addAll(result.shelfLifeFilters);
        _stockFilters
          ..clear()
          ..addAll(result.stockFilters);
        _businessTypeFilters
          ..clear()
          ..addAll(result.businessTypeFilters);
        _stockSortOrder = result.stockSortOrder;
      });
      _currentPage = 1;
      _loadProducts();
    });
  }

  void _clearAllFilters() {
    _categoryFilterController.clear();
    _categoryFilter = '';
    _categoryFilterName = '';
    _statusFilter = 'active';
    _shelfLifeFilters.clear();
    _stockFilters.clear();
    _businessTypeFilters
      ..clear()
      ..add('hyviun');
    _stockSortOrder = 'default';
    _currentPage = 1;
    _loadProducts();
    setState(() {});
  }

  // Business type is controlled by the toggle in the search row, so the
  // default (Hyviun only) does not count as an "active" filter.
  bool get _hasActiveFilters =>
      _categoryFilter.isNotEmpty ||
      _statusFilter != 'active' ||
      _shelfLifeFilters.isNotEmpty ||
      _stockFilters.isNotEmpty ||
      !(_businessTypeFilters.length == 1 &&
          _businessTypeFilters.contains('hyviun')) ||
      _stockSortOrder != 'default';

  // ── Hyviun / Velon logo toggle (same as AllProductScreen) ───────────────
  bool _isBusinessOn(String v) => _businessTypeFilters.contains(v);

  void _toggleBusiness(String v) {
    // Switch between Hyviun / Velon (one at a time).
    if (_businessTypeFilters.length == 1 && _businessTypeFilters.first == v) {
      return;
    }
    setState(() {
      _businessTypeFilters
        ..clear()
        ..add(v);
      _currentPage = 1;
    });
    _loadProducts();
  }

  Widget _buildBusinessToggle() {
    return Container(
      height: 42,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F3F9),
        borderRadius: BorderRadius.circular(_kRadius),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: [
          for (final o in _kBusinessTypes)
            Expanded(
              child: GestureDetector(
                onTap: () => _toggleBusiness(o.value),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color:
                        _isBusinessOn(o.value)
                            ? Colors.white
                            : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color:
                          _isBusinessOn(o.value)
                              ? o.color.withOpacity(0.55)
                              : Colors.transparent,
                      width: 1.2,
                    ),
                    boxShadow:
                        _isBusinessOn(o.value)
                            ? [
                              BoxShadow(
                                color: o.color.withOpacity(0.15),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ]
                            : null,
                  ),
                  child: Opacity(
                    opacity: _isBusinessOn(o.value) ? 1.0 : 0.55,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(color: o.color.withOpacity(0.35)),
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          o.asset,
                          fit: BoxFit.cover,
                          errorBuilder:
                              (_, __, ___) => Icon(
                                Icons.storefront_outlined,
                                size: 14,
                                color: o.color,
                              ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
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
      floatingActionButton: FloatingActionButton(
        key: _addFabKey,
        onPressed: _showAddTypeMenu,
        backgroundColor: _kPrimary,
        foregroundColor: Colors.white,
        elevation: 4,
        tooltip: 'Add product',
        child: const Icon(Icons.add_rounded, size: 28),
      ),
      body: Column(
        children: [
          _buildSearchBar(),
          _buildSummaryBar(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  // ── AppBar ─────────────────────────────────────────────────────────────────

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
    title: const Text(
      'Primary Product',
      style: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        color: _kInk,
        letterSpacing: -0.3,
      ),
    ),
    actions: [
      if (_totalPages > 1) ...[
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32),
          icon: Icon(
            Icons.chevron_left_rounded,
            size: 30,
            color: _currentPage > 1 ? _kPrimary : _kSubtext,
          ),
          onPressed:
              _currentPage > 1 && !_loading
                  ? () {
                    setState(() => _currentPage--);
                    _loadProducts();
                  }
                  : null,
        ),
        Text(
          '$_currentPage/$_totalPages',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _kInk,
          ),
        ),
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32),
          icon: Icon(
            Icons.chevron_right_rounded,
            size: 30,
            color: _currentPage < _totalPages ? _kPrimary : _kSubtext,
          ),
          onPressed:
              _currentPage < _totalPages && !_loading
                  ? () {
                    setState(() => _currentPage++);
                    _loadProducts();
                  }
                  : null,
        ),
        const SizedBox(width: 4),
      ],
      const SizedBox(width: 6),
    ],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _kBorder),
    ),
  );

  // ── Search Bar ─────────────────────────────────────────────────────────────

  Widget _buildSearchBar() => Container(
    color: _kWhite,
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    child: Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 42,
            child: TextField(
              controller: _searchController,
              style: const TextStyle(fontSize: 14, color: _kInk),
              decoration: InputDecoration(
                hintText: 'Search by name, ID...',
                hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: _kSubtext,
                ),
                suffixIcon:
                    _searchController.text.isNotEmpty
                        ? IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: _kSubtext,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            _currentPage = 1;
                            _loadProducts();
                            setState(() {});
                          },
                        )
                        : null,
                filled: true,
                fillColor: _kBg,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kRadius),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kRadius),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kRadius),
                  borderSide: const BorderSide(color: _kPrimary, width: 1.5),
                ),
              ),
              onSubmitted: (_) {
                _currentPage = 1;
                _loadProducts();
              },
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: _openFilterSheet,
          child: Container(
            height: 42,
            width: 42,
            decoration: BoxDecoration(
              color: _hasActiveFilters ? _kPrimary : _kBg,
              borderRadius: BorderRadius.circular(_kRadius),
              border: Border.all(
                color: _hasActiveFilters ? _kPrimary : _kBorder,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 20,
                  color: _hasActiveFilters ? _kWhite : _kSubtext,
                ),
                if (_hasActiveFilters)
                  Positioned(
                    top: 7,
                    right: 7,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: _kDanger,
                        shape: BoxShape.circle,
                        border: Border.all(color: _kWhite, width: 1),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(width: 84, child: _buildBusinessToggle()),
      ],
    ),
  );

  // ── Summary Bar ────────────────────────────────────────────────────────────

  Widget _buildSummaryBar() => Container(
    color: _kWhite,
    padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
    child: Row(
      children: [
        _SummaryTile('Total', _totalProducts, _kPrimary),
        _divider(),
        _SummaryTile('Active', _activeProducts, _kSuccess),
        _divider(),
        _SummaryTile('Expiring', _expiringSoon, _kWarning),
        _divider(),
        _SummaryTile('Low Stock', _lowStock, _kWarning),
        _divider(),
        _SummaryTile('Out of Stock', _outOfStock, _kDanger),
        _divider(),
        _SummaryTile('Categories', _categoriesCount, _kInfo),
      ],
    ),
  );

  Widget _divider() => Container(width: 1, height: 28, color: _kBorder);

  // ── Body ──────────────────────────────────────────────────────────────────

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _kDanger.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wifi_off_rounded,
                  color: _kDanger,
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _kSubtext, fontSize: 13),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _loadProducts,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text(
                  'Retry',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kPrimary,
                  foregroundColor: _kWhite,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (_products.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _kBorder,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.search_off_rounded,
                color: _kSubtext,
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'No products found',
              style: TextStyle(
                color: _kSubtext,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: _hasActiveFilters ? _clearAllFilters : null,
              child: Text(
                _hasActiveFilters
                    ? 'Try adjusting your filters'
                    : 'Add a new product',
                style: TextStyle(
                  color: _hasActiveFilters ? _kPrimary : _kSubtext,
                  fontSize: 12,
                  fontWeight:
                      _hasActiveFilters ? FontWeight.w600 : FontWeight.w400,
                  decoration:
                      _hasActiveFilters
                          ? TextDecoration.underline
                          : TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Stack(
      children: [
        ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 80),
          itemCount: _products.length,
          itemBuilder:
              (_, i) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _ProductCard(
                  product: _products[i],
                  isAdmin: _isAdmin,
                  onEdit: () => _openEditModal(_products[i]),
                  onShowDetails: () => _showProductDetails(_products[i]),
                  onApprove:
                      _isAdmin
                          ? () => _approveProduct(_products[i].productId)
                          : null,
                  onPurchaseHistory:
                      () => _showPurchaseHistory(
                        _products[i].productId,
                        _products[i].productName,
                      ),
                ),
              ),
        ),
        if (_refreshing)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: _kPrimary.withOpacity(0.1),
              valueColor: const AlwaysStoppedAnimation<Color>(_kPrimary),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT CARD
// ─────────────────────────────────────────────────────────────────────────────

Color _categoryAccent(String categoryName) {
  final name = categoryName.toLowerCase();
  if (name.contains('veget')) return const Color(0xFF16A34A);
  if (name.contains('fruit')) return const Color(0xFFF97316);
  if (name.contains('rice') || name.contains('millet')) {
    return const Color(0xFFCA8A04);
  }
  if (name.contains('dry fruit') || name.contains('nut')) {
    return const Color(0xFF92400E);
  }
  if (name.contains('feed')) return const Color(0xFF0EA5E9);
  if (name.contains('homemade')) return const Color(0xFFDB2777);
  if (name.contains('packaged') || name.contains('essential')) {
    return const Color(0xFF6366F1);
  }
  if (name.contains('dairy') || name.contains('milk')) {
    return const Color(0xFF2563EB);
  }
  if (name.contains('spice') || name.contains('masala')) {
    return const Color(0xFFDC2626);
  }
  return _kPrimary;
}

class _ProductCard extends StatelessWidget {
  final _Product product;
  final bool isAdmin;
  final VoidCallback onEdit;
  final VoidCallback onShowDetails;
  final VoidCallback? onApprove;
  final VoidCallback onPurchaseHistory;

  const _ProductCard({
    required this.product,
    required this.isAdmin,
    required this.onEdit,
    required this.onShowDetails,
    this.onApprove,
    required this.onPurchaseHistory,
  });

  @override
  Widget build(BuildContext context) {
    final accent = _categoryAccent(product.categoryName);
    final bandLower = (product.shelfLifeBand ?? '').toLowerCase();
    final showRiskBanner =
        product.isWastageRisk || bandLower.contains('lapsed');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(_kCardRadius),
        child: Container(
          decoration: BoxDecoration(
            color: _kCard,
            borderRadius: BorderRadius.circular(_kCardRadius),
            border: Border.all(
              color: product.isActive ? _kSuccess.withOpacity(0.22) : _kBorder,
              width: product.isActive ? 1.4 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: _kInk.withOpacity(0.05),
                blurRadius: 20,
                offset: const Offset(0, 8),
                spreadRadius: -10,
              ),
              BoxShadow(
                color: _kInk.withOpacity(0.04),
                blurRadius: 6,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(_kCardRadius),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header: name, category, status ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _BusinessAvatar(
                            businessType: product.businessType,
                            size: 38,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  product.productName,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: _kInk,
                                    height: 1.2,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if ((product.tamilName ?? '')
                                    .trim()
                                    .isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    product.tamilName!.trim(),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: _kSubtext,
                                      fontStyle: FontStyle.italic,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _StatusPill(isActive: product.isActive),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                product.categoryName,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: accent,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: product.stockStatusColor.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              product.stockStatusDisplay,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: product.stockStatusColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (product.hasVelonDetails ||
                              product.businessType == 'velon') ...[
                            const SizedBox(width: 6),
                            Tooltip(
                              message:
                                  product.hasVelonDetails
                                      ? 'Velon details filled'
                                      : 'Velon details pending',
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: (product.hasVelonDetails
                                          ? const Color(0xFF7C3AED)
                                          : _kWarning)
                                      .withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  product.hasVelonDetails
                                      ? Icons.fact_check_rounded
                                      : Icons.pending_actions_rounded,
                                  size: 14,
                                  color:
                                      product.hasVelonDetails
                                          ? const Color(0xFF7C3AED)
                                          : _kWarning,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

                // ── Risk banner ──
                if (showRiskBanner)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: _kDanger.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _kDanger.withOpacity(0.2)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 14,
                          color: _kDanger,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            product.isWastageRisk
                                ? 'Wastage risk — stock on hand past shelf life'
                                : 'Shelf life has lapsed',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: _kDanger,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),

                // ── Stat strip: stock / shelf life / last month sales ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _StatPod(
                          icon: Icons.inventory_2_rounded,
                          label: 'Stock',
                          value: _formatQty(product.currentStock),
                          valueColor:
                              product.currentStock == 0 ? _kDanger : _kInk,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 38,
                        color: _kBorder,
                        margin: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      Expanded(
                        child: _StatPod(
                          icon: Icons.schedule_rounded,
                          label: 'Shelf life',
                          value: product.shelfLifeDisplay,
                          valueColor: product.shelfLifeColor,
                          valueFontSize: 11.5,
                        ),
                      ),
                      if (product.lastMonthSales != null) ...[
                        Container(
                          width: 1,
                          height: 38,
                          color: _kBorder,
                          margin: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        Expanded(
                          child: _StatPod(
                            icon: Icons.trending_up_rounded,
                            label: 'Last month',
                            value:
                                '${_formatQty(product.lastMonthSales!)} ${product.unit}',
                            valueColor: _kInk,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // ── Footer: purchase history + actions ──
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                  decoration: BoxDecoration(
                    // business-type shade instead of plain grey
                    color: _typeFooterFill(product.businessType),
                    border: Border(
                      top: BorderSide(
                        color: _typeFooterBorder(product.businessType),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      if (product.latestPurchaseDate != null)
                        Expanded(
                          child: GestureDetector(
                            onTap: onPurchaseHistory,
                            behavior: HitTestBehavior.opaque,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.history_rounded,
                                  size: 13,
                                  color: _kPrimary,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'Last bought ${_formatDate(product.latestPurchaseDate!)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: _kPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        const Expanded(
                          child: Text(
                            'No purchase recorded yet',
                            style: TextStyle(
                              fontSize: 11,
                              color: _kSubtext,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      _IconAction(
                        icon: Icons.edit_rounded,
                        color: _typeActionColors(product.businessType)[0],
                        tooltip: 'Edit product',
                        onTap: onEdit,
                      ),
                      const SizedBox(width: 8),
                      _IconAction(
                        icon: Icons.visibility_rounded,
                        color: _typeActionColors(product.businessType)[1],
                        tooltip: 'View details',
                        onTap: onShowDetails,
                      ),
                      if (isAdmin &&
                          !product.isActive &&
                          onApprove != null) ...[
                        const SizedBox(width: 8),
                        _IconAction(
                          icon: Icons.check_rounded,
                          color: _kSuccess,
                          tooltip: 'Approve product',
                          onTap: onApprove!,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatQty(double v) =>
      v.toStringAsFixed(v == v.truncateToDouble() ? 0 : 2);

  String _formatDate(String dateString) {
    try {
      final date = DateTime.parse(dateString);
      return DateFormat('d MMM').format(date);
    } catch (_) {
      return dateString;
    }
  }
}

class _StatusPill extends StatelessWidget {
  final bool isActive;
  const _StatusPill({required this.isActive});

  @override
  Widget build(BuildContext context) {
    final color = isActive ? _kSuccess : _kGray;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            isActive ? 'Active' : 'Inactive',
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatPod extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color valueColor;
  final String? chipLabel;
  final Color? chipColor;
  final double valueFontSize;

  const _StatPod({
    required this.icon,
    required this.label,
    required this.value,
    required this.valueColor,
    this.chipLabel,
    this.chipColor,
    this.valueFontSize = 13,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 12, color: _kSubtext),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10,
                color: _kSubtext,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: valueFontSize,
            fontWeight: FontWeight.w700,
            color: valueColor,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        if (chipLabel != null && chipColor != null) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: chipColor!.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              chipLabel!,
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
                color: chipColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    );
  }
}

/// Footer-row shade by business type — same brand colours and tint idea as
/// the Stock Approval card (Hyviun = blue, Velon = amber).
/// Unknown / empty type falls back to the old grey [_kBg].
const Color _kHyviunShade = Color(0xFF2563EB);
const Color _kVelonShade = Color(0xFFD97706);

Color? _typeBaseColor(String? businessType) {
  switch ((businessType ?? '').trim().toLowerCase()) {
    case 'hyviun':
      return _kHyviunShade;
    case 'velon':
      return _kVelonShade;
    default:
      return null;
  }
}

/// Background fill of the card's last (footer) row.
/// ~10% brand colour over white (raise/lower 0.10 to tune the shade).
Color _typeFooterFill(String? businessType) {
  final base = _typeBaseColor(businessType);
  return base == null
      ? _kBg
      : Color.alphaBlend(base.withOpacity(0.10), Colors.white);
}

/// Divider line above the footer row, in the same brand colour (~25%).
Color _typeFooterBorder(String? businessType) {
  final base = _typeBaseColor(businessType);
  return base == null ? _kBorder : base.withOpacity(0.25);
}

/// Edit / view icon colours by business type (matches the home bottom nav):
/// Hyviun → slate blue, Velon → amber. Unknown types keep the old blues.
List<Color> _typeActionColors(String? businessType) {
  switch ((businessType ?? '').trim().toLowerCase()) {
    case 'velon':
      return const [Color(0xFFE08A1E), Color(0xFFF2A93B)];
    case 'hyviun':
      return const [Color(0xFF3F63D8), Color(0xFF5C80F0)];
    default:
      return const [_kPrimary, _kInfo];
  }
}

class _IconAction extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  const _IconAction({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Icon(icon, size: 15, color: color),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FILTER SHEET
// ─────────────────────────────────────────────────────────────────────────────

class _FilterResult {
  final String statusFilter;
  final String categoryFilter;
  final String categoryFilterName;
  final List<String> shelfLifeFilters;
  final List<String> stockFilters;
  final List<String> businessTypeFilters;
  final String stockSortOrder;

  _FilterResult({
    required this.statusFilter,
    required this.categoryFilter,
    required this.categoryFilterName,
    required this.shelfLifeFilters,
    required this.stockFilters,
    required this.businessTypeFilters,
    required this.stockSortOrder,
  });
}

class _FilterSheet extends StatefulWidget {
  final String statusFilter;
  final String categoryFilter;
  final String categoryFilterName;
  final List<String> shelfLifeFilters;
  final List<String> stockFilters;
  final List<String> businessTypeFilters;
  final String stockSortOrder;
  final List<_Category> categories;

  const _FilterSheet({
    required this.statusFilter,
    required this.categoryFilter,
    required this.categoryFilterName,
    required this.shelfLifeFilters,
    required this.stockFilters,
    required this.businessTypeFilters,
    required this.stockSortOrder,
    required this.categories,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  // ── Staged (draft) filter state — only applied on "Apply" ────────────────
  late String _statusFilter;
  late String _categoryFilter;
  late String _categoryFilterName;
  late List<String> _shelfLifeFilters;
  late List<String> _stockFilters;
  late List<String> _businessTypeFilters;
  late String _stockSortOrder;

  final TextEditingController _categoryController = TextEditingController();
  final GlobalKey _categoryKey = GlobalKey();
  OverlayEntry? _categoryOverlay;
  List<_Category> _filteredCategories = [];

  @override
  void initState() {
    super.initState();
    _statusFilter = widget.statusFilter;
    _categoryFilter = widget.categoryFilter;
    _categoryFilterName = widget.categoryFilterName;
    _shelfLifeFilters = List<String>.from(widget.shelfLifeFilters);
    _stockFilters = List<String>.from(widget.stockFilters);
    _businessTypeFilters = List<String>.from(widget.businessTypeFilters);
    _stockSortOrder = widget.stockSortOrder;
    _categoryController.text = widget.categoryFilterName;
  }

  @override
  void dispose() {
    _categoryController.dispose();
    _removeCategoryOverlay();
    super.dispose();
  }

  bool get _hasStagedFilters =>
      _categoryFilter.isNotEmpty ||
      _statusFilter != 'active' ||
      _shelfLifeFilters.isNotEmpty ||
      _stockFilters.isNotEmpty ||
      _stockSortOrder != 'default';

  void _onCategoryInput(String value) {
    if (value.isEmpty) {
      setState(() {
        _categoryFilter = '';
        _categoryFilterName = '';
      });
      _removeCategoryOverlay();
      return;
    }
    _filteredCategories =
        widget.categories
            .where((c) => c.name.toLowerCase().contains(value.toLowerCase()))
            .toList();
    if (_filteredCategories.isEmpty) {
      _removeCategoryOverlay();
      return;
    }
    _showCategoryOverlay();
  }

  void _showCategoryOverlay() {
    _removeCategoryOverlay();
    final rb = _categoryKey.currentContext?.findRenderObject() as RenderBox?;
    if (rb == null) return;
    final offset = rb.localToGlobal(Offset.zero);
    final fieldWidth = rb.size.width;
    final fieldHeight = rb.size.height;

    _categoryOverlay = OverlayEntry(
      builder:
          (_) => Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: _removeCategoryOverlay,
                  behavior: HitTestBehavior.translucent,
                ),
              ),
              Positioned(
                left: offset.dx,
                top: offset.dy + fieldHeight + 4,
                width: fieldWidth,
                child: Material(
                  elevation: 8,
                  shadowColor: Colors.black26,
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: _CategoryDropdownList(
                      categories: _filteredCategories,
                      onSelect: (cat) {
                        _categoryController.text = cat.name;
                        setState(() {
                          _categoryFilter = cat.id;
                          _categoryFilterName = cat.name;
                        });
                        _removeCategoryOverlay();
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
    );
    Overlay.of(context).insert(_categoryOverlay!);
  }

  void _removeCategoryOverlay() {
    _categoryOverlay?.remove();
    _categoryOverlay = null;
  }

  void _toggleStockFilter(String value) {
    setState(() {
      if (_stockFilters.contains(value)) {
        _stockFilters.remove(value);
      } else {
        _stockFilters.add(value);
      }
    });
  }

  void _toggleShelfLifeFilter(String value) {
    setState(() {
      if (_shelfLifeFilters.contains(value)) {
        _shelfLifeFilters.remove(value);
      } else {
        _shelfLifeFilters.add(value);
      }
    });
  }

  void _clearAll() {
    _removeCategoryOverlay();
    _categoryController.clear();
    setState(() {
      _categoryFilter = '';
      _categoryFilterName = '';
      _statusFilter = 'active';
      _shelfLifeFilters.clear();
      _stockFilters.clear();
      _stockSortOrder = 'default';
    });
  }

  void _apply() {
    _removeCategoryOverlay();
    Navigator.pop(
      context,
      _FilterResult(
        statusFilter: _statusFilter,
        categoryFilter: _categoryFilter,
        categoryFilterName: _categoryFilterName,
        shelfLifeFilters: _shelfLifeFilters,
        stockFilters: _stockFilters,
        businessTypeFilters: _businessTypeFilters,
        stockSortOrder: _stockSortOrder,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return GestureDetector(
          onTap: _removeCategoryOverlay,
          child: Container(
            decoration: const BoxDecoration(
              color: _kWhite,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _kBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 6),

                // ── Header: title + close button ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 12, 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(
                        child: Text(
                          'Filter Products',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: _kInk,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _DetailCloseButton(
                        onTap: () {
                          _removeCategoryOverlay();
                          Navigator.pop(context);
                        },
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: _kBorder),

                // ── Scrollable body ──
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottomInset),
                    children: [
                      // Status + Category
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildStatusDropdown(),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SizedBox(
                              key: _categoryKey,
                              height: 38,
                              child: TextField(
                                controller: _categoryController,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: _kInk,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Category...',
                                  hintStyle: const TextStyle(
                                    fontSize: 12,
                                    color: _kSubtext,
                                  ),
                                  prefixIcon: const Icon(
                                    Icons.category_outlined,
                                    size: 15,
                                    color: _kSubtext,
                                  ),
                                  suffixIcon:
                                      _categoryController.text.isNotEmpty
                                          ? GestureDetector(
                                            onTap: () {
                                              _categoryController.clear();
                                              setState(() {
                                                _categoryFilter = '';
                                                _categoryFilterName = '';
                                              });
                                              _removeCategoryOverlay();
                                            },
                                            child: const Icon(
                                              Icons.close_rounded,
                                              size: 14,
                                              color: _kSubtext,
                                            ),
                                          )
                                          : null,
                                  filled: true,
                                  fillColor: _kBg,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(
                                      color: _kBorder,
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(
                                      color: _kBorder,
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(
                                      color: _kPrimary,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                                onChanged: _onCategoryInput,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Stock Status
                      _buildFilterGroupLabel(
                        'Stock Status',
                        Icons.circle_outlined,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _buildFilterChip(
                            'In Stock',
                            'in_stock',
                            _stockFilters.contains('in_stock'),
                            _kSuccess,
                            _toggleStockFilter,
                          ),
                          _buildFilterChip(
                            'Low Stock',
                            'low_stock',
                            _stockFilters.contains('low_stock'),
                            _kWarning,
                            _toggleStockFilter,
                          ),
                          _buildFilterChip(
                            'Out of Stock',
                            'out_of_stock',
                            _stockFilters.contains('out_of_stock'),
                            _kDanger,
                            _toggleStockFilter,
                          ),
                          _buildFilterChip(
                            'Wastage Risk',
                            'wastage_risk',
                            _stockFilters.contains('wastage_risk'),
                            _kDanger,
                            _toggleStockFilter,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Shelf Life
                      _buildFilterGroupLabel(
                        'Shelf Life',
                        Icons.hourglass_bottom_rounded,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _buildFilterChip(
                            'Fresh',
                            'fresh',
                            _shelfLifeFilters.contains('fresh'),
                            _kSuccess,
                            _toggleShelfLifeFilter,
                          ),
                          _buildFilterChip(
                            'Warning',
                            'shelf_life_warning',
                            _shelfLifeFilters.contains('shelf_life_warning'),
                            _kWarning,
                            _toggleShelfLifeFilter,
                          ),
                          _buildFilterChip(
                            'Urgency',
                            'shelf_life_urgency',
                            _shelfLifeFilters.contains('shelf_life_urgency'),
                            _kDanger,
                            _toggleShelfLifeFilter,
                          ),
                          _buildFilterChip(
                            'Lapsed',
                            'shelf_life_lapsed',
                            _shelfLifeFilters.contains('shelf_life_lapsed'),
                            _kGray,
                            _toggleShelfLifeFilter,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Stock Sort
                      _buildFilterGroupLabel('Stock Sort', Icons.sort_rounded),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _buildSortChip(
                            'Default',
                            'default',
                            Icons.sort_rounded,
                          ),
                          const SizedBox(width: 6),
                          _buildSortChip(
                            'Low → High',
                            'asc',
                            Icons.arrow_upward_rounded,
                          ),
                          const SizedBox(width: 6),
                          _buildSortChip(
                            'High → Low',
                            'desc',
                            Icons.arrow_downward_rounded,
                          ),
                        ],
                      ),

                      if (_categoryFilterName.isNotEmpty ||
                          _statusFilter != 'active') ...[
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (_categoryFilterName.isNotEmpty)
                              _ActiveChip(
                                label: _categoryFilterName,
                                onRemove: () {
                                  _categoryController.clear();
                                  setState(() {
                                    _categoryFilter = '';
                                    _categoryFilterName = '';
                                  });
                                  _removeCategoryOverlay();
                                },
                              ),
                            if (_statusFilter != 'active')
                              _ActiveChip(
                                label:
                                    _statusFilter == 'inactive'
                                        ? 'Inactive'
                                        : 'All status',
                                onRemove:
                                    () => setState(
                                      () => _statusFilter = 'active',
                                    ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                // ── Footer: Clear all + Apply ──
                Container(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + bottomInset),
                  decoration: const BoxDecoration(
                    color: _kWhite,
                    border: Border(top: BorderSide(color: _kBorder)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _OutlineBtn(
                          label: 'Clear all',
                          icon: Icons.refresh_rounded,
                          onTap: _hasStagedFilters ? _clearAll : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: _PrimaryBtn(
                          label: 'Apply Filters',
                          icon: Icons.check_rounded,
                          isLoading: false,
                          onTap: _apply,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilterGroupLabel(String label, IconData icon) => Row(
    children: [
      Icon(icon, size: 13, color: _kSubtext),
      const SizedBox(width: 5),
      Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          color: _kSubtext,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    ],
  );

  Widget _buildFilterChip(
    String label,
    String value,
    bool selected,
    Color color,
    void Function(String) onToggle,
  ) {
    return GestureDetector(
      onTap: () => onToggle(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.12) : _kBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? color : _kBorder,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Icon(Icons.check_rounded, size: 12, color: color),
              ),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? color : _kSubtext,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSortChip(String label, String value, IconData icon) {
    final selected = _stockSortOrder == value;
    return GestureDetector(
      onTap: () => setState(() => _stockSortOrder = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? _kPrimary.withOpacity(0.12) : _kBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? _kPrimary : _kBorder,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: selected ? _kPrimary : _kSubtext),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? _kPrimary : _kSubtext,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusDropdown() => SizedBox(
    height: 38,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: _kBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kBorder),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _statusFilter,
          isExpanded: false,
          isDense: true,
          style: const TextStyle(fontSize: 12, color: _kInk),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 16,
            color: _kSubtext,
          ),
          items: const [
            DropdownMenuItem(value: 'all', child: Text('All Status')),
            DropdownMenuItem(value: 'active', child: Text('Active')),
            DropdownMenuItem(value: 'inactive', child: Text('Inactive')),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _statusFilter = v);
          },
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT INFO CARD  (tabbed + card based)
// Tabs: Overview · Stock · (Velon only) Pricing · Usage · Nutrition · Quality
// ─────────────────────────────────────────────────────────────────────────────
class _DetailTabDef {
  final String label;
  final IconData icon;
  final List<Widget> Function() build;
  const _DetailTabDef(this.label, this.icon, this.build);
}

class _ProductDetailSheet extends StatefulWidget {
  final _Product product;

  const _ProductDetailSheet({required this.product});

  @override
  State<_ProductDetailSheet> createState() => _ProductDetailSheetState();
}

class _ProductDetailSheetState extends State<_ProductDetailSheet> {
  int _tab = 0;

  _Product get product => widget.product;

  // ── Velon data helpers ────────────────────────────────────────────────────
  bool get _isVelon =>
      product.businessType == 'velon' || product.hasVelonDetails;

  Map<String, dynamic>? get _vd =>
      product.velonDetails.isNotEmpty ? product.velonDetails.first : null;

  String _vs(String key) {
    final v = _vd?[key];
    return v == null ? '' : v.toString().trim();
  }

  List<String> _vl(String key) {
    final v = _vd?[key];
    if (v is List) {
      return v
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    if (v is String && v.trim().isNotEmpty) {
      return v
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return const [];
  }

  bool? _vb(String key) {
    final r = _vs(key).toLowerCase();
    if (r.isEmpty) return null;
    return r == '1' || r == 'true' || r == 'yes';
  }

  String _fmtV(
    String key, {
    String prefix = '',
    String suffix = '',
    bool date = false,
  }) {
    final v = _vs(key);
    if (v.isEmpty) return '';
    return '$prefix${date ? _toDmy(v) : v}$suffix';
  }

  /// Tile that is skipped (empty list) when the value is empty.
  List<Widget> _vt(
    IconData icon,
    String label,
    String key,
    Color color, {
    String prefix = '',
    String suffix = '',
    bool date = false,
  }) {
    final v = _fmtV(key, prefix: prefix, suffix: suffix, date: date);
    if (v.isEmpty) return const [];
    return [_tile(icon, label, v, color)];
  }

  List<Widget> _vk(
    String label,
    String key, {
    String prefix = '',
    String suffix = '',
    bool date = false,
  }) {
    final v = _fmtV(key, prefix: prefix, suffix: suffix, date: date);
    if (v.isEmpty) return const [];
    return [_kv(label, v)];
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  List<_DetailTabDef> _tabs() => [
    _DetailTabDef('Overview', Icons.info_outline_rounded, _overviewTab),
    _DetailTabDef('Stock', Icons.inventory_2_rounded, _stockTab),
    if (_isVelon && _vd == null)
      _DetailTabDef('Velon', Icons.storefront_rounded, _velonPendingTab),
    if (_vd != null) ...[
      _DetailTabDef('Pricing', Icons.sell_rounded, _pricingTab),
      _DetailTabDef('Usage', Icons.pets_rounded, _usageTab),
      _DetailTabDef('Nutrition', Icons.science_rounded, _nutritionTab),
      _DetailTabDef('Quality', Icons.verified_rounded, _qualityTab),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final accent = _categoryAccent(product.categoryName);
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final tabs = _tabs();
    if (_tab >= tabs.length) _tab = 0;

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: _kWhite,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _kBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 6),

              // ── Header ──
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.productName,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: _kInk,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _StatusPill(isActive: product.isActive),
                              _pill(product.categoryName, accent),
                              if (_isVelon) _pill('Velon', _kPrimary),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: _kBg,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: _kBorder),
                                ),
                                child: Text(
                                  '#${product.productId.replaceAll('QPID_', '')}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: _kSubtext,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _DetailCloseButton(onTap: () => Navigator.pop(context)),
                  ],
                ),
              ),

              // ── Tab pills ──
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: tabs.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final sel = i == _tab;
                    return GestureDetector(
                      onTap: () {
                        if (i == _tab) return;
                        setState(() => _tab = i);
                        if (scrollController.hasClients) {
                          scrollController.jumpTo(0);
                        }
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: sel ? _kPrimary : _kBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: sel ? _kPrimary : _kBorder),
                          boxShadow:
                              sel
                                  ? [
                                    BoxShadow(
                                      color: _kPrimary.withOpacity(0.25),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ]
                                  : null,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              tabs[i].icon,
                              size: 14,
                              color: sel ? Colors.white : _kSubtext,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              tabs[i].label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: sel ? Colors.white : _kSubtext,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              const Divider(height: 1, color: _kBorder),

              // ── Tab content ──
              Expanded(
                child: Container(
                  color: _kBg,
                  child: ListView(
                    controller: scrollController,
                    padding: EdgeInsets.fromLTRB(16, 16, 16, 24 + bottomInset),
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: Column(
                          key: ValueKey(_tab),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: tabs[_tab].build(),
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

  // ═══════════════════════════════════════════════════════════════════════════
  // TABS
  // ═══════════════════════════════════════════════════════════════════════════

  // ── Overview ──────────────────────────────────────────────────────────────
  List<Widget> _overviewTab() {
    final showRisk =
        product.isWastageRisk ||
        (product.shelfLifeBand ?? '').toLowerCase().contains('lapsed');
    final tamil = (product.tamilName ?? '').trim();
    final alias = (product.aliasName ?? '').trim();
    final desc = (product.description ?? '').trim();
    final accent = _categoryAccent(product.categoryName);

    return [
      if (showRisk) ...[_riskBanner(), const SizedBox(height: 12)],

      _card(Icons.badge_rounded, 'Basic Info', [
        _kvList([
          _kv('Product Name', product.productName),
          _kv('Display Name', product.displayName),
          if (tamil.isNotEmpty) _kv('Tamil Name', tamil),
          if (alias.isNotEmpty) _kv('Alias Name', alias),
          if (desc.isNotEmpty) _kv('Description', desc),
        ]),
      ]),
      const SizedBox(height: 12),

      _grid([
        _tile(Icons.category_rounded, 'Category', product.categoryName, accent),
        _tile(Icons.straighten_rounded, 'Unit', product.unit, _kInfo),
        _tile(
          Icons.tune_rounded,
          'Tolerance',
          '${product.tolerancePercentage.toStringAsFixed(2)}%',
          _kWarning,
        ),
        _tile(
          Icons.hourglass_bottom_rounded,
          'Shelf Life',
          '${product.shelfLife} days',
          _kSuccess,
        ),
      ]),
      const SizedBox(height: 12),

      if ((product.availableDays ?? '').trim().isNotEmpty ||
          product.slots.isNotEmpty) ...[
        _availabilityCard(),
        const SizedBox(height: 12),
      ],

      _grid([
        if (product.createdAt != null)
          _tile(
            Icons.add_circle_outline_rounded,
            'Created',
            product.createdAt!,
            _kGray,
          ),
        if (product.updatedAt != null)
          _tile(
            Icons.update_rounded,
            'Last Updated',
            product.updatedAt!,
            _kGray,
          ),
      ]),
    ];
  }

  // ── Stock ─────────────────────────────────────────────────────────────────
  List<Widget> _stockTab() {
    final rem = product.remainingShelfLife;
    final double? progress =
        (rem != null && product.shelfLife > 0)
            ? (1 - rem / product.shelfLife).clamp(0.0, 1.0).toDouble()
            : null;
    final showRisk =
        product.isWastageRisk ||
        (product.shelfLifeBand ?? '').toLowerCase().contains('lapsed');
    final stockColor =
        product.currentStock == 0 ? _kDanger : product.stockStatusColor;

    return [
      if (showRisk) ...[_riskBanner(), const SizedBox(height: 12)],

      // stock hero
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              stockColor.withOpacity(0.14),
              stockColor.withOpacity(0.04),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(_kCardRadius),
          border: Border.all(color: stockColor.withOpacity(0.2)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: stockColor.withOpacity(0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.inventory_2_rounded, color: stockColor),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Current Stock',
                    style: TextStyle(
                      fontSize: 11,
                      color: _kSubtext,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${_formatQty(product.currentStock)} ${product.unit}',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: stockColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _pill(product.stockStatusDisplay, stockColor),
          ],
        ),
      ),
      const SizedBox(height: 12),

      // shelf-life progress
      _card(Icons.hourglass_bottom_rounded, 'Shelf Life', [
        if (progress == null)
          const Text(
            'No shelf-life tracking yet — stock has not been purchased.',
            style: TextStyle(fontSize: 12, color: _kSubtext, height: 1.4),
          )
        else ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                product.shelfLifeDisplay,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: product.shelfLifeColor,
                ),
              ),
              _pill(product.shelfLifeBandDisplay, product.shelfLifeBandColor),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress),
              duration: const Duration(milliseconds: 700),
              builder:
                  (_, v, __) => LinearProgressIndicator(
                    value: v,
                    minHeight: 10,
                    backgroundColor: _kGrayLight,
                    valueColor: AlwaysStoppedAnimation(product.shelfLifeColor),
                  ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${(progress * 100).round()}% consumed',
                style: const TextStyle(fontSize: 10.5, color: _kSubtext),
              ),
              Text(
                '${product.shelfLife} days total',
                style: const TextStyle(fontSize: 10.5, color: _kSubtext),
              ),
            ],
          ),
        ],
      ]),
      const SizedBox(height: 12),

      _grid([
        _tile(
          Icons.warning_amber_rounded,
          'Wastage Risk',
          product.isWastageRisk ? 'Yes' : 'No',
          product.isWastageRisk ? _kDanger : _kSuccess,
        ),
        if (product.lastMonthSales != null)
          _tile(
            Icons.trending_up_rounded,
            'Last Month Sales',
            '${_formatQty(product.lastMonthSales!)} ${product.unit}',
            _kInfo,
          ),
        if (product.latestPurchaseDate != null)
          _tile(
            Icons.shopping_cart_rounded,
            'Latest Purchase',
            _formatDate(product.latestPurchaseDate!),
            _kPrimary,
          ),
        if (product.shelfLifeEndDate != null)
          _tile(
            Icons.event_busy_rounded,
            'Shelf Life Ends',
            _formatDate(product.shelfLifeEndDate!),
            _kWarning,
          ),
      ]),
    ];
  }

  // ── Velon pending ─────────────────────────────────────────────────────────
  List<Widget> _velonPendingTab() => [
    Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: _cardDeco(),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _kWarning.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.hourglass_empty_rounded,
              color: _kWarning,
              size: 28,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Velon details pending',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _kInk,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Edit this product and fill the Velon tabs to see pricing, usage, nutrition and quality info here.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: _kSubtext, height: 1.4),
          ),
        ],
      ),
    ),
  ];

  // ── Velon · Pricing ───────────────────────────────────────────────────────
  List<Widget> _pricingTab() {
    final brand = _vs('brand_name');
    final type = _vs('product_type');
    final sub = _vs('product_sub_category');
    final price = _fmtV('purchase_price', prefix: '₹');
    final gst = _fmtV('gst_percentage', suffix: '%');
    final disc = _fmtV('discount_percentage', suffix: '%');
    final cod = _vb('cod_available');

    Widget glass(String t) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        t,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );

    return [
      // price hero
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [_kPrimary, _kPrimaryDark],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: _kPrimary.withOpacity(0.3),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.storefront_rounded,
                  size: 14,
                  color: Colors.white70,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    [brand, sub].where((e) => e.isNotEmpty).join(' · '),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.white70,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Purchase Price',
              style: TextStyle(fontSize: 11, color: Colors.white70),
            ),
            Text(
              price.isEmpty ? '—' : price,
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (gst.isNotEmpty) glass('GST $gst'),
                if (disc.isNotEmpty) glass('Discount $disc'),
                if (type.isNotEmpty) glass(type),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),

      _card(Icons.local_shipping_rounded, 'Delivery', [
        _kvList([
          ..._vk('Dispatch Time', 'dispatch_time'),
          ..._vk('Estimated Delivery', 'estimated_delivery_time'),
          ..._vk('Delivery Charges', 'delivery_charges', prefix: '₹'),
          if (cod != null)
            _kv(
              'Cash on Delivery',
              cod ? 'Available' : 'Not available',
              color: cod ? _kSuccess : _kSubtext,
            ),
        ]),
      ]),
      const SizedBox(height: 12),

      _card(Icons.inventory_rounded, 'Pack & Variants', [
        _grid([
          ..._vt(
            Icons.scale_rounded,
            'Weight',
            'weight',
            _kPrimary,
            suffix: ' kg',
          ),
          ..._vt(Icons.all_inbox_rounded, 'Pack Size', 'pack_size', _kInfo),
        ]),
        if (_vl('variants_available').isNotEmpty) ...[
          const SizedBox(height: 12),
          _label('Variants Available'),
          const SizedBox(height: 8),
          _chips(_vl('variants_available'), _kPrimary),
        ],
      ]),
      const SizedBox(height: 12),

      _card(Icons.description_rounded, 'Description', [
        _kvList([
          ..._vk('Product Code', 'product_code'),
          ..._vk('Short Description', 'short_description'),
          ..._vk('Full Description', 'full_description'),
        ]),
      ]),
    ];
  }

  // ── Velon · Usage ─────────────────────────────────────────────────────────
  List<Widget> _usageTab() {
    final animals = _vl('suitable_animals');
    return [
      _card(Icons.pets_rounded, 'Suitable For', [
        if (animals.isNotEmpty) ...[
          _chips(animals, _kSuccess),
          const SizedBox(height: 8),
        ],
        _kvList([
          ..._vk('Age Group', 'suitable_age_group'),
          ..._vk('Milk Yield Range', 'suitable_milk_yield_range'),
          ..._vk('Breed Recommendation', 'breed_recommendation'),
        ]),
      ]),
      const SizedBox(height: 12),

      _card(Icons.restaurant_rounded, 'Feeding Plan', [
        _kvList([
          ..._vk('Quantity / Day', 'feeding_quantity_per_day'),
          ..._vk('Feeding Time', 'feeding_time'),
          ..._vk('Usage Duration', 'usage_duration'),
          ..._vk('Water Requirement', 'water_requirement'),
          ..._vk('Transition Method', 'transition_method'),
        ]),
      ]),
      const SizedBox(height: 12),

      _card(Icons.menu_book_rounded, 'Instructions', [
        _kvList([
          ..._vk('Usage Purpose', 'usage_purpose'),
          ..._vk('Storage Instructions', 'storage_instructions'),
          ..._vk('Important Notes', 'important_notes'),
        ]),
      ]),
    ];
  }

  // ── Velon · Nutrition ─────────────────────────────────────────────────────
  List<Widget> _nutritionTab() {
    final rings = <Widget>[
      if (_vs('protein_percentage').isNotEmpty)
        _ring('Protein', _vs('protein_percentage'), _kPrimary),
      if (_vs('calcium_percentage').isNotEmpty)
        _ring('Calcium', _vs('calcium_percentage'), _kSuccess),
      if (_vs('fiber_percentage').isNotEmpty)
        _ring('Fiber', _vs('fiber_percentage'), _kWarning),
    ];
    final fat = _vb('fat_improvement');
    final dig = _vb('digestion_support');
    final imm = _vb('immunity_support');

    return [
      if (rings.isNotEmpty) ...[
        _card(Icons.pie_chart_rounded, 'Nutrition', [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: rings,
          ),
        ]),
        const SizedBox(height: 12),
      ],

      _card(Icons.favorite_rounded, 'Benefits', [
        if (_vl('main_benefits').isNotEmpty) ...[
          _chips(_vl('main_benefits'), _kSuccess),
          const SizedBox(height: 12),
        ],
        if (fat != null || dig != null || imm != null)
          Row(
            children: [
              if (fat != null)
                Expanded(child: _feature('Fat', fat, Icons.opacity_rounded)),
              if (fat != null && (dig != null || imm != null))
                const SizedBox(width: 8),
              if (dig != null)
                Expanded(child: _feature('Digestion', dig, Icons.spa_rounded)),
              if (dig != null && imm != null) const SizedBox(width: 8),
              if (imm != null)
                Expanded(
                  child: _feature('Immunity', imm, Icons.shield_rounded),
                ),
            ],
          ),
        if (_vs('expected_result_time').isNotEmpty ||
            _vs('milk_increase_expectation').isNotEmpty) ...[
          const SizedBox(height: 12),
          _grid([
            ..._vt(
              Icons.timelapse_rounded,
              'Result Time',
              'expected_result_time',
              _kInfo,
            ),
            ..._vt(
              Icons.trending_up_rounded,
              'Milk Increase',
              'milk_increase_expectation',
              _kSuccess,
            ),
          ]),
        ],
      ]),
      const SizedBox(height: 12),

      _card(Icons.biotech_rounded, 'Composition', [
        _grid([
          ..._vt(
            Icons.medication_liquid_rounded,
            'Vitamins',
            'vitamins_included',
            _kWarning,
          ),
          ..._vt(
            Icons.diamond_rounded,
            'Minerals',
            'minerals_included',
            _kInfo,
          ),
        ]),
        if (_vl('main_ingredients').isNotEmpty) ...[
          const SizedBox(height: 12),
          _label('Main Ingredients'),
          const SizedBox(height: 8),
          _chips(_vl('main_ingredients'), _kWarning),
        ],
      ]),
    ];
  }

  // ── Velon · Quality & Support ─────────────────────────────────────────────
  List<Widget> _qualityTab() {
    final lab = _vb('lab_tested');
    final tech = _vb('technical_guidance_available');

    return [
      _card(Icons.factory_rounded, 'Batch & Dates', [
        _kvList([
          ..._vk('Batch Number', 'batch_number'),
          ..._vk('Manufacturing Date', 'manufacturing_date', date: true),
          ..._vk('Expiry Date', 'expiry_date', date: true),
          ..._vk('Shelf Life', 'shelf_life', suffix: ' days'),
        ]),
      ]),
      const SizedBox(height: 12),

      _card(Icons.workspace_premium_rounded, 'Certifications', [
        _kvList([
          ..._vk('FSSAI Number', 'fssai_number'),
          ..._vk('ISO / GMP Certified', 'iso_gmp_certified'),
          if (lab != null)
            _kv(
              'Lab Tested',
              lab ? 'Yes' : 'No',
              color: lab ? _kSuccess : _kSubtext,
            ),
          if (tech != null)
            _kv(
              'Technical Guidance',
              tech ? 'Available' : 'Not available',
              color: tech ? _kSuccess : _kSubtext,
            ),
        ]),
      ]),
      const SizedBox(height: 12),

      _card(Icons.support_agent_rounded, 'Support', [
        _kvList([
          ..._vk('Contact Number', 'support_contact_number'),
          ..._vk('WhatsApp Number', 'whatsapp_number'),
          ..._vk('Support Timing', 'support_timing'),
        ]),
      ]),
    ];
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // SMALL UI PIECES
  // ═══════════════════════════════════════════════════════════════════════════
  BoxDecoration _cardDeco() => BoxDecoration(
    color: _kWhite,
    borderRadius: BorderRadius.circular(_kCardRadius),
    border: Border.all(color: _kBorder),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withOpacity(0.04),
        blurRadius: 10,
        offset: const Offset(0, 3),
      ),
    ],
  );

  /// White rounded card with an icon + title header.
  Widget _card(IconData icon, String title, List<Widget> children) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: _kPrimary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 15, color: _kPrimary),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: _kInk,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _label(String t) => Text(
    t,
    style: const TextStyle(
      fontSize: 11,
      color: _kSubtext,
      fontWeight: FontWeight.w600,
    ),
  );

  Widget _pill(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    ),
  );

  /// Label : value row (used inside cards).
  Widget _kv(String label, String value, {Color? color}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 4,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: _kSubtext,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 6,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: color ?? _kInk,
              height: 1.35,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _kvList(List<Widget> rows) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        for (int i = 0; i < rows.length; i++) ...[
          rows[i],
          if (i != rows.length - 1) const Divider(height: 1, color: _kBorder),
        ],
      ],
    );
  }

  /// Small tinted tile: icon + label on top, value below.
  Widget _tile(IconData icon, String label, String value, Color color) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withOpacity(0.07),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.16)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 12, color: color),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: _kSubtext,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _kInk,
                height: 1.25,
              ),
            ),
          ],
        ),
      );

  /// Two tiles per row, equal height.
  Widget _grid(List<Widget> tiles) {
    if (tiles.isEmpty) return const SizedBox.shrink();
    final rows = <Widget>[];
    for (int i = 0; i < tiles.length; i += 2) {
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: tiles[i]),
              const SizedBox(width: 8),
              Expanded(
                child:
                    i + 1 < tiles.length
                        ? tiles[i + 1]
                        : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
      if (i + 2 < tiles.length) rows.add(const SizedBox(height: 8));
    }
    return Column(children: rows);
  }

  Widget _chips(List<String> items, Color color) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children:
        items
            .map(
              (t) => Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.09),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: color.withOpacity(0.22)),
                ),
                child: Text(
                  t,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            )
            .toList(),
  );

  /// Text block with a coloured left accent bar.
  Widget _note(IconData icon, String title, String text, Color color) =>
      ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          color: color.withOpacity(0.07),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 4, color: color),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(icon, size: 14, color: color),
                            const SizedBox(width: 6),
                            Text(
                              title,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: color,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          text,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: _kInk,
                            height: 1.4,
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
      );

  /// Animated circular meter for a percentage.
  Widget _ring(String label, String raw, Color color) {
    final pct = double.tryParse(raw) ?? 0;
    final frac = (pct / 100).clamp(0.0, 1.0).toDouble();
    return Column(
      children: [
        SizedBox(
          width: 64,
          height: 64,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: frac),
            duration: const Duration(milliseconds: 800),
            builder:
                (_, v, __) => Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 64,
                      height: 64,
                      child: CircularProgressIndicator(
                        value: v,
                        strokeWidth: 7,
                        backgroundColor: color.withOpacity(0.12),
                        valueColor: AlwaysStoppedAnimation(color),
                      ),
                    ),
                    Text(
                      '${_formatQty(pct)}%',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                  ],
                ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: _kSubtext,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  /// Yes / No badge (check or cross).
  Widget _feature(String label, bool yes, IconData icon) {
    final c = yes ? _kSuccess : _kGray;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: c.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.withOpacity(0.2)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: c),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
          ),
          const SizedBox(height: 2),
          Icon(
            yes ? Icons.check_circle_rounded : Icons.cancel_rounded,
            size: 14,
            color: c,
          ),
        ],
      ),
    );
  }

  Widget _riskBanner() => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: _kDanger.withOpacity(0.08),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _kDanger.withOpacity(0.2)),
    ),
    child: Row(
      children: [
        const Icon(Icons.warning_amber_rounded, size: 16, color: _kDanger),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            product.isWastageRisk
                ? 'Wastage risk — stock on hand past shelf life'
                : 'Shelf life has lapsed for this product',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: _kDanger,
            ),
          ),
        ),
      ],
    ),
  );

  // ── Availability (days + slots) ───────────────────────────────────────────
  Widget _availabilityCard() {
    const weekOrder = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    final days =
        (product.availableDays ?? '')
            .split(',')
            .map((d) => d.trim())
            .where((d) => d.isNotEmpty)
            .toList()
          ..sort(
            (a, b) => weekOrder.indexOf(a).compareTo(weekOrder.indexOf(b)),
          );

    return _card(Icons.event_available_rounded, 'Availability', [
      if (days.isNotEmpty) ...[
        _label('Available Days'),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: days.map(_dayChip).toList()),
      ],
      if (days.isNotEmpty && product.slots.isNotEmpty)
        const SizedBox(height: 14),
      if (product.slots.isNotEmpty) ...[
        _label('Delivery Slots'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: product.slots.map(_slotChip).toList(),
        ),
      ],
    ]);
  }

  Widget _dayChip(String day) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: _kPrimary.withOpacity(0.08),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: _kPrimary.withOpacity(0.2)),
    ),
    child: Text(
      day.length > 3 ? day.substring(0, 3) : day,
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: _kPrimary,
      ),
    ),
  );

  Widget _slotChip(_Slot slot) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: _kInfo.withOpacity(0.08),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: _kInfo.withOpacity(0.2)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.access_time_rounded, size: 11, color: _kInfo),
        const SizedBox(width: 4),
        Text(
          slot.name,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: _kInfo,
          ),
        ),
      ],
    ),
  );

  String _formatQty(double v) =>
      v.toStringAsFixed(v == v.truncateToDouble() ? 0 : 2);

  String _formatDate(String dateString) {
    try {
      final date = DateTime.parse(dateString);
      return DateFormat('d MMM yyyy').format(date);
    } catch (_) {
      return dateString;
    }
  }
}

class _DetailCloseButton extends StatelessWidget {
  final VoidCallback onTap;
  const _DetailCloseButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _kBg,
            shape: BoxShape.circle,
            border: Border.all(color: _kBorder),
          ),
          child: const Icon(Icons.close_rounded, size: 18, color: _kInk),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PURCHASE HISTORY SHEET
// ─────────────────────────────────────────────────────────────────────────────

class _PurchaseHistorySheet extends StatefulWidget {
  final String productId;
  final String productName;
  final ApiService api;
  final String employeeId;
  final String sessionId;

  const _PurchaseHistorySheet({
    required this.productId,
    required this.productName,
    required this.api,
    required this.employeeId,
    required this.sessionId,
  });

  @override
  State<_PurchaseHistorySheet> createState() => _PurchaseHistorySheetState();
}

class _PurchaseHistorySheetState extends State<_PurchaseHistorySheet> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _records = [];
  int _totalQty = 0;
  double _totalAmount = 0;
  double _avgUnitPrice = 0;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final data = await widget.api.callApi(
        requestTag: 'get_qs_purchase_price',
        vcon: {'qs_product_id': widget.productId, 'limit': 10},
      );

      if (data['content'] != null && data['content']['error'] != true) {
        final records = data['content']['records'] as List? ?? [];
        setState(() {
          _records = records.map((e) => Map<String, dynamic>.from(e)).toList();
          _loading = false;

          // Calculate summary
          _totalQty = 0;
          _totalAmount = 0;
          _avgUnitPrice = 0;
          for (final r in _records) {
            _totalQty += (r['bill_qty'] as num?)?.toInt() ?? 0;
            _totalAmount += (r['bill_price'] as num?)?.toDouble() ?? 0;
          }
          if (_records.isNotEmpty) {
            _avgUnitPrice =
                _records.fold<double>(
                  0,
                  (sum, r) =>
                      sum + ((r['unit_price'] as num?)?.toDouble() ?? 0),
                ) /
                _records.length;
          }
        });
      } else {
        setState(() {
          _error =
              data['content']?['message'] ?? 'Failed to load purchase history';
          _loading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = 'An error occurred: $e';
        _loading = false;
      });
    }
  }

  String _formatDate(String dateString) {
    try {
      final date = DateTime.parse(dateString);
      return DateFormat('d MMM yyyy').format(date);
    } catch (_) {
      return dateString;
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: _kWhite,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              // Handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _kBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 12, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Purchase History',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: _kInk,
                            ),
                          ),
                          Text(
                            widget.productName,
                            style: const TextStyle(
                              fontSize: 13,
                              color: _kSubtext,
                            ),
                          ),
                          if (!_loading && _records.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              '${_records.length} records',
                              style: const TextStyle(
                                fontSize: 12,
                                color: _kSubtext,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _DetailCloseButton(onTap: () => Navigator.pop(context)),
                  ],
                ),
              ),

              // Summary cards
              if (!_loading && _records.isNotEmpty) ...[
                Container(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _kBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      _summaryItem('Total Qty', _totalQty.toString()),
                      _divider(),
                      _summaryItem(
                        'Total Amount',
                        '₹${_totalAmount.toStringAsFixed(2)}',
                      ),
                      _divider(),
                      _summaryItem(
                        'Avg Price',
                        '₹${_avgUnitPrice.toStringAsFixed(2)}',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],

              // Records list
              Expanded(
                child:
                    _loading
                        ? const Center(
                          child: CircularProgressIndicator(color: _kPrimary),
                        )
                        : _error != null
                        ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _error!,
                              style: const TextStyle(
                                color: _kDanger,
                                fontSize: 13,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                        : _records.isEmpty
                        ? const Center(
                          child: Text(
                            'No purchase records found',
                            style: TextStyle(color: _kSubtext, fontSize: 13),
                          ),
                        )
                        : ListView.builder(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          itemCount: _records.length,
                          itemBuilder: (_, i) {
                            final r = _records[i];
                            final isFirst = i == 0;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    isFirst
                                        ? _kPrimary.withOpacity(0.04)
                                        : _kBg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color:
                                      isFirst
                                          ? _kPrimary.withOpacity(0.2)
                                          : _kBorder,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    '${i + 1}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: _kSubtext,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    flex: 2,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          r['bill_id'] ?? '-',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight:
                                                isFirst
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                            color: isFirst ? _kPrimary : _kInk,
                                          ),
                                        ),
                                        if (isFirst)
                                          const Text(
                                            'Latest',
                                            style: TextStyle(
                                              fontSize: 9,
                                              color: _kPrimary,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      _formatDate(r['bill_date'] ?? ''),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: _kSubtext,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      (r['bill_qty'] as num?)?.toStringAsFixed(
                                            2,
                                          ) ??
                                          '0',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      textAlign: TextAlign.end,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '₹${(r['bill_price'] as num?)?.toStringAsFixed(2) ?? '0'}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: isFirst ? _kPrimary : _kInk,
                                      ),
                                      textAlign: TextAlign.end,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
              ),

              SizedBox(height: 12 + MediaQuery.of(context).padding.bottom),
            ],
          ),
        );
      },
    );
  }

  Widget _summaryItem(String label, String value) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: _kInk,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            color: _kSubtext,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );

  Widget _divider() => Container(width: 1, height: 30, color: _kBorder);
}

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT FORM SHEET  (Enhanced UI)
// ─────────────────────────────────────────────────────────────────────────────

// Extended design tokens for form sheet
const Color _kFormBg = Color(0xFFF8F9FC);
const Color _kFieldBg = Color(0xFFFFFFFF);
const Color _kSectionLabel = Color(0xFF9CA3AF);
const Color _kDivider = Color(0xFFF0F2F7);
const Color _kFocusRing = Color(0xFF2563EB);

class _ProductFormSheet extends StatefulWidget {
  final String title;
  final GlobalKey<FormState> formKey;
  final TextEditingController productNameController;
  final TextEditingController displayNameController;
  final TextEditingController tamilNameController;
  final TextEditingController aliasNameController;
  final TextEditingController descriptionController;
  final TextEditingController toleranceController;
  final TextEditingController shelfLifeController;
  final List<_Category> categories;
  final List<_Unit> units;
  final List<_Slot> slots;
  final String selectedCategoryId;
  final String selectedUnitId;
  final String selectedBusinessType;
  final Map<String, bool> selectedDays;
  final Map<String, bool> selectedSlots;
  final ValueListenable<String?> formError;
  final ValueListenable<bool> isSubmitting;
  final Function(String, String) onCategorySelected;
  final Function(String, String) onUnitSelected;
  final ValueChanged<String> onBusinessTypeSelected;
  // True when an existing product is opened (its id is already known).
  final bool isEditing;
  final _VelonFormData velon;
  final Future<bool> Function() onContinueVelon;
  final Future<void> Function() onSaveVelon;
  final VoidCallback onSave;
  final VoidCallback onCancel;

  const _ProductFormSheet({
    required this.title,
    required this.formKey,
    required this.productNameController,
    required this.displayNameController,
    required this.tamilNameController,
    required this.aliasNameController,
    required this.descriptionController,
    required this.toleranceController,
    required this.shelfLifeController,
    required this.categories,
    required this.units,
    required this.slots,
    required this.selectedCategoryId,
    required this.selectedUnitId,
    required this.selectedBusinessType,
    required this.selectedDays,
    required this.selectedSlots,
    required this.formError,
    required this.isSubmitting,
    required this.onCategorySelected,
    required this.onUnitSelected,
    required this.onBusinessTypeSelected,
    required this.isEditing,
    required this.velon,
    required this.onContinueVelon,
    required this.onSaveVelon,
    required this.onSave,
    required this.onCancel,
  });

  @override
  State<_ProductFormSheet> createState() => _ProductFormSheetState();
}

class _ProductFormSheetState extends State<_ProductFormSheet>
    with TickerProviderStateMixin {
  final TextEditingController _categoryController = TextEditingController();
  final TextEditingController _unitController = TextEditingController();
  final GlobalKey _categoryKey = GlobalKey();
  final GlobalKey _unitKey = GlobalKey();
  late String _businessType;
  late final bool _showTypePicker;

  // Step / section animation
  late final AnimationController _stepAnim;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;
  int _currentStep = 0; // 0 = Basics, 1 = Details, 2.. = Velon tabs
  // Hyviun = 2 tabs. Velon = same 2 + grouped Velon detail tabs.
  static const _hyviunSteps = ['Basics', 'Details'];
  static const _velonSteps = [
    'Basics',
    'Details',
    'Product & Price',
    'Animals & Use',
    'Nutrition & Mfg',
  ];
  bool get _isVelon => _businessType == 'velon';
  List<String> get _steps => _isVelon ? _velonSteps : _hyviunSteps;
  // Velon tabs need a Quick Store product id: already known when editing,
  // otherwise they unlock after "Save & Continue" creates the product.
  late bool _velonUnlocked;
  late String _selCategoryId;
  late String _selUnitId;
  final List<GlobalKey> _tabKeys = List.generate(8, (_) => GlobalKey());
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();

    // Step animation
    _stepAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _fadeAnim = CurvedAnimation(parent: _stepAnim, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0.04, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _stepAnim, curve: Curves.easeOutCubic));
    _stepAnim.forward();

    // Set initial values
    _businessType = widget.selectedBusinessType;
    // The type is chosen up-front (add popup) or already known (edit), so the
    // picker is hidden. It only shows for an old product with no type saved,
    // otherwise that product could never pass the "business type" check.
    _showTypePicker = widget.selectedBusinessType.isEmpty;
    _velonUnlocked = widget.isEditing;
    _selCategoryId = widget.selectedCategoryId;
    _selUnitId = widget.selectedUnitId;
    final cat = widget.categories.firstWhere(
      (c) => c.id == widget.selectedCategoryId,
      orElse: () => _Category(id: '', name: ''),
    );
    _categoryController.text = cat.name;

    final unit = widget.units.firstWhere(
      (u) => u.id == widget.selectedUnitId,
      orElse: () => _Unit(id: '', name: ''),
    );
    _unitController.text = unit.name;
  }

  @override
  void dispose() {
    _categoryController.dispose();
    _unitController.dispose();
    _stepAnim.dispose();
    _scrollController.dispose();
    _closeDropdown(notify: false, revert: false);
    _dropQuery.dispose();
    super.dispose();
  }

  void _goToStep(int step) {
    if (step == _currentStep) return;
    _stepAnim.reset();
    setState(() => _currentStep = step);
    _stepAnim.forward();
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
    // Keep the active tab visible in the scrollable (Velon) tab bar.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (step >= _tabKeys.length) return;
      final ctx = _tabKeys[step].currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _setFormError(String? msg) {
    final n = widget.formError;
    if (n is ValueNotifier<String?>) n.value = msg;
  }

  void _onTapTab(int i) {
    if (i >= 2 && !_velonUnlocked) {
      _setFormError(
        'Fill the Basics & Details tabs, then tap "Save & Continue" '
        'to create the product and unlock the Velon tabs.',
      );
      return;
    }
    _goToStep(i);
  }

  /// Checks the Basics tab values directly (those fields are not mounted while
  /// another tab is open). On failure jumps to Basics and shows the errors.
  bool _validateBasics() {
    final tol = double.tryParse(widget.toleranceController.text.trim());
    final shelf = int.tryParse(widget.shelfLifeController.text.trim());
    final ok =
        _businessType.isNotEmpty &&
        widget.productNameController.text.trim().isNotEmpty &&
        widget.displayNameController.text.trim().isNotEmpty &&
        _selCategoryId.isNotEmpty &&
        _selUnitId.isNotEmpty &&
        tol != null &&
        tol >= 0 &&
        tol <= 5 &&
        shelf != null &&
        shelf >= 1;
    if (ok) return true;
    _goToStep(0);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.formKey.currentState?.validate(),
    );
    return false;
  }

  Future<void> _onContinuePressed() async {
    // Velon, Details tab → create/update the Quick Store product, then unlock.
    if (!_validateBasics()) return;
    final ok = await widget.onContinueVelon();
    if (!mounted) return;
    if (ok) {
      setState(() => _velonUnlocked = true);
      _goToStep(_currentStep + 1);
    }
  }

  Future<void> _onSavePressed() async {
    if (!_validateBasics()) return;
    if (_isVelon) {
      // Check every Velon tab (only the open tab's fields are mounted), jump
      // to the first tab with a problem and highlight it.
      final issue = widget.velon.firstIssue();
      if (issue != null) {
        _goToStep(issue.step);
        _setFormError(issue.message);
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => widget.formKey.currentState?.validate(),
        );
        return;
      }
      await widget.onSaveVelon();
    } else {
      widget.onSave();
    }
  }

  Widget _buildPrimaryAction() {
    final last = _currentStep == _steps.length - 1;
    final isQsStep = _isVelon && _currentStep == 1;
    if (!last && !isQsStep) {
      // Add flow only: Velon tabs from the 3rd onwards are optional, so show
      // "Skip" (fields can still be filled in). Edit keeps "Continue".
      final isSkippable = _isVelon && _currentStep >= 2 && !widget.isEditing;
      return _PrimaryBtn(
        label: isSkippable ? 'Skip' : 'Continue',
        icon:
            isSkippable ? Icons.skip_next_rounded : Icons.arrow_forward_rounded,
        isLoading: false,
        onTap: () => _goToStep(_currentStep + 1),
      );
    }
    return ValueListenableBuilder<bool>(
      valueListenable: widget.isSubmitting,
      builder:
          (context, submitting, _) => _PrimaryBtn(
            label:
                last
                    ? (_isVelon ? 'Save Details' : 'Save Product')
                    : 'Continue',
            icon: last ? Icons.check_rounded : Icons.arrow_forward_rounded,
            isLoading: submitting,
            onTap:
                submitting
                    ? null
                    : (last ? _onSavePressed : _onContinuePressed),
          ),
    );
  }

  // ── Inline dropdowns (Category / Unit) ─────────────────────────────────
  // The field itself is the search box: tap it to open the list right under
  // it, type in the field to filter. Picking an item fills the field.
  OverlayEntry? _dropOverlay;
  GlobalKey? _dropFor; // field whose dropdown is open
  final ValueNotifier<String> _dropQuery = ValueNotifier<String>('');
  bool _tapInsideDropdown = false;

  // Closes the dropdown. If nothing was picked, the field goes back to the
  // last selected value (or empty) so it never shows unselected text.
  void _closeDropdown({bool notify = true, bool revert = true}) {
    _dropOverlay?.remove();
    _dropOverlay = null;
    final was = _dropFor;
    _dropFor = null;
    if (was == null) return;
    if (revert) {
      if (was == _categoryKey) {
        final cur = widget.categories.where((c) => c.id == _selCategoryId);
        _categoryController.text = cur.isEmpty ? '' : cur.first.name;
      } else if (was == _unitKey) {
        final cur = widget.units.where((u) => u.id == _selUnitId);
        _unitController.text = cur.isEmpty ? '' : cur.first.name;
      }
    }
    if (notify && mounted) setState(() {});
  }

  // Keeps the key/field wrapper (the field draws its own focus ring).
  Widget _ringBox({required GlobalKey k, required Widget child}) =>
      Container(key: k, child: child);

  void _openDropdown<T>({
    required GlobalKey anchorKey,
    required TextEditingController controller,
    required List<T> items,
    required String Function(T) labelOf,
    required String Function(T) idOf,
    required String selectedId,
    required void Function(T) onSelected,
  }) {
    _closeDropdown(revert: false);
    if (anchorKey.currentContext == null) return;
    _dropFor = anchorKey;
    _dropQuery.value = '';
    // Select the current text so typing replaces it straight away.
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: controller.text.length,
    );

    _dropOverlay = OverlayEntry(
      builder: (ctx) {
        final rb = anchorKey.currentContext?.findRenderObject() as RenderBox?;
        final ob = Overlay.of(ctx).context.findRenderObject() as RenderBox?;
        if (rb == null || !rb.attached || ob == null || !ob.attached) {
          return const SizedBox.shrink();
        }
        final mq = MediaQuery.of(ctx);
        // Position relative to the overlay itself (not the screen).
        final offset = rb.localToGlobal(Offset.zero, ancestor: ob);
        final fieldH = rb.size.height;
        final fieldW = rb.size.width;
        final overlayH = ob.size.height;
        final fieldRect = Rect.fromLTWH(offset.dx, offset.dy, fieldW, fieldH);
        final bottomLimit = overlayH - mq.viewInsets.bottom - 8;
        final spaceBelow = bottomLimit - (offset.dy + fieldH);
        final spaceAbove = offset.dy - 8;
        final openUp = spaceBelow < 240 && spaceAbove > spaceBelow;
        final maxH = (openUp ? spaceAbove : spaceBelow).clamp(120.0, 360.0);

        return Stack(
          children: [
            // Tap outside the field / list closes it. Translucent, so taps
            // on the field itself still reach the field.
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (e) {
                  final inside = _tapInsideDropdown;
                  _tapInsideDropdown = false;
                  if (inside) return;
                  final local = ob.globalToLocal(e.position);
                  if (fieldRect.contains(local)) return;
                  FocusScope.of(context).unfocus();
                  _closeDropdown();
                },
              ),
            ),
            Positioned(
              left: offset.dx,
              width: fieldW,
              top: openUp ? null : offset.dy + fieldH + 4,
              bottom: openUp ? (overlayH - offset.dy + 4) : null,
              child: Listener(
                onPointerDown: (_) => _tapInsideDropdown = true,
                child: _SearchDropdown<T>(
                  query: _dropQuery,
                  items: items,
                  labelOf: labelOf,
                  idOf: idOf,
                  selectedId: selectedId,
                  maxHeight: maxH.toDouble(),
                  onSelected: (v) {
                    _closeDropdown(revert: false);
                    FocusScope.of(context).unfocus();
                    onSelected(v);
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
    Overlay.of(context).insert(_dropOverlay!);
  }

  void _pickCategory() {
    if (widget.categories.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Categories not loaded yet. Close and reopen.'),
        ),
      );
      return;
    }
    _openDropdown<_Category>(
      anchorKey: _categoryKey,
      controller: _categoryController,
      items: widget.categories,
      labelOf: (c) => c.name,
      idOf: (c) => c.id,
      selectedId: _selCategoryId,
      onSelected: (c) {
        if (!mounted) return;
        setState(() {
          _categoryController.text = c.name;
          _selCategoryId = c.id;
        });
        widget.onCategorySelected(c.id, c.name);
      },
    );
  }

  void _pickUnit() {
    if (widget.units.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Units not loaded yet. Close and reopen.'),
        ),
      );
      return;
    }
    _openDropdown<_Unit>(
      anchorKey: _unitKey,
      controller: _unitController,
      items: widget.units,
      labelOf: (u) => u.name,
      idOf: (u) => u.id,
      selectedId: _selUnitId,
      onSelected: (u) {
        if (!mounted) return;
        setState(() {
          _unitController.text = u.name;
          _selUnitId = u.id;
        });
        widget.onUnitSelected(u.id, u.name);
      },
    );
  }

  // Typing in the field filters the open list (and re-opens it if closed).
  void _onCategoryInput(String v) {
    _selCategoryId = ''; // typed text is not a selection until picked
    if (_dropFor != _categoryKey) {
      _pickCategory();
      _categoryController.selection = TextSelection.collapsed(
        offset: _categoryController.text.length,
      );
    }
    _dropQuery.value = v;
  }

  void _onUnitInput(String v) {
    _selUnitId = '';
    if (_dropFor != _unitKey) {
      _pickUnit();
      _unitController.selection = TextSelection.collapsed(
        offset: _unitController.text.length,
      );
    }
    _dropQuery.value = v;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    // Height currently covered by the on-screen keyboard.
    final keyboardInset = mq.viewInsets.bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      // Shrinks the whole sheet upward as the keyboard rises, instead of
      // letting the keyboard cover the bottom of the sheet.
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: Container(
        margin: EdgeInsets.only(left: 0, right: 0, top: mq.size.height * 0.06),
        decoration: const BoxDecoration(
          color: _kFormBg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          child: Form(
            key: widget.formKey,
            child: Column(
              children: [
                // ── Drag Handle ──────────────────────────────────────────────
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

                // ── Header ──────────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 20, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: _kInk,
                                letterSpacing: -0.5,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _isVelon
                                  ? 'Step ${_currentStep + 1} of ${_steps.length} · ${_steps[_currentStep]}'
                                  : 'Fill in all required fields to continue',
                              style: TextStyle(
                                fontSize: 12,
                                color: _kSubtext,
                                fontWeight: FontWeight.w400,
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
                            color: _kSubtext,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // ── Step Tabs ────────────────────────────────────────────────
                _buildStepTabs(),

                const SizedBox(height: 14),

                // ── Step Progress Dots ────────────────────────────────────────
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(_steps.length, (i) {
                    final active = _currentStep == i;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: active ? 20 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: active ? _kPrimary : const Color(0xFFDDE1EA),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    );
                  }),
                ),

                const SizedBox(height: 14),

                // ── Scrollable Form Body ──────────────────────────────────────
                Expanded(
                  child: FadeTransition(
                    opacity: _fadeAnim,
                    child: SlideTransition(
                      position: _slideAnim,
                      child: SingleChildScrollView(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        child: _buildCurrentStep(),
                      ),
                    ),
                  ),
                ),

                // ── Error Banner ─────────────────────────────────────────────
                ValueListenableBuilder<String?>(
                  valueListenable: widget.formError,
                  builder: (context, error, _) {
                    if (error == null || error.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    return Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: _kDanger.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _kDanger.withOpacity(0.25)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.error_outline_rounded,
                              color: _kDanger,
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              error,
                              style: const TextStyle(
                                color: _kDanger,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              final n = widget.formError;
                              if (n is ValueNotifier<String?>) n.value = null;
                            },
                            child: const Icon(
                              Icons.close_rounded,
                              color: _kDanger,
                              size: 16,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),

                // ── Bottom Action Bar ─────────────────────────────────────────
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  decoration: const BoxDecoration(
                    color: _kFormBg,
                    border: Border(
                      top: BorderSide(color: Color(0xFFEBEDF4), width: 1),
                    ),
                  ),
                  child: Row(
                    children: [
                      // Back / Cancel
                      if (_currentStep > 0)
                        Expanded(
                          child: _OutlineBtn(
                            label: 'Back',
                            icon: Icons.arrow_back_rounded,
                            onTap: () => _goToStep(_currentStep - 1),
                          ),
                        )
                      else
                        Expanded(
                          child: _OutlineBtn(
                            label: 'Cancel',
                            icon: Icons.close_rounded,
                            onTap: widget.onCancel,
                          ),
                        ),
                      const SizedBox(width: 12),
                      // Next / Save
                      Expanded(flex: 2, child: _buildPrimaryAction()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Step Content Router ────────────────────────────────────────────────────
  Widget _buildCurrentStep() {
    switch (_currentStep) {
      case 0:
        return _buildBasicsStep();
      case 1:
        return _buildDetailsStep();
      default:
        return _isVelon
            ? _buildVelonStep(_currentStep)
            : const SizedBox.shrink();
    }
  }

  // ── STEP 0: Basics ─────────────────────────────────────────────────────────
  Widget _buildBasicsStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_showTypePicker) ...[
          _sectionLabel('Business Type'),
          _buildBusinessTypePicker(),
          const SizedBox(height: 12),
        ],
        _sectionLabel(
          _isVelon
              ? 'Velon Product'
              : (_businessType == 'hyviun'
                  ? 'Hyviun Product'
                  : 'Product Identity'),
        ),
        _fieldCard(
          children: [
            _styledField(
              controller: widget.productNameController,
              label: 'Product Name',
              hint: 'Enter internal product name',
              required: true,
              icon: Icons.inventory_2_outlined,
              validator:
                  (v) =>
                      v?.trim().isEmpty == true
                          ? 'Product name is required'
                          : null,
            ),
            _fieldDivider(),
            _styledField(
              controller: widget.displayNameController,
              label: 'Display Name',
              hint: 'Name shown to customers',
              required: true,
              icon: Icons.label_outline_rounded,
              validator:
                  (v) =>
                      v?.trim().isEmpty == true
                          ? 'Display name is required'
                          : null,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Classification'),
        _fieldCard(
          children: [
            _ringBox(
              k: _categoryKey,
              child: _styledField(
                controller: _categoryController,
                label: 'Category',
                hint: 'Search and select a category',
                required: true,
                icon: Icons.category_outlined,
                suffix: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: _kSubtext,
                ),
                onChanged: _onCategoryInput,
                onTap: _pickCategory,
                validator: (v) {
                  if (v?.trim().isEmpty == true) return 'Required';
                  if (_selCategoryId.isEmpty) return 'Select from list';
                  return null;
                },
              ),
            ),
            _fieldDivider(),
            _ringBox(
              k: _unitKey,
              child: _styledField(
                controller: _unitController,
                label: 'Unit of Measure',
                hint: 'Search and select a unit',
                required: true,
                icon: Icons.straighten_rounded,
                suffix: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: _kSubtext,
                ),
                onChanged: _onUnitInput,
                onTap: _pickUnit,
                validator: (v) {
                  if (v?.trim().isEmpty == true) return 'Required';
                  if (_selUnitId.isEmpty) return 'Select from list';
                  return null;
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Quality & Storage'),
        _fieldCard(
          children: [
            _styledField(
              controller: widget.toleranceController,
              label: 'Tolerance Percentage',
              hint: 'Between 0.00 – 5.00',
              required: true,
              icon: Icons.tune_rounded,
              suffix: const Text(
                '%',
                style: TextStyle(
                  fontSize: 14,
                  color: _kSubtext,
                  fontWeight: FontWeight.w600,
                ),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
              ],
              validator: (v) {
                final val = double.tryParse(v?.trim() ?? '');
                if (val == null) return 'Enter a valid number';
                if (val < 0 || val > 5) return 'Must be between 0.00 – 5.00';
                return null;
              },
            ),
            _fieldDivider(),
            _styledField(
              controller: widget.shelfLifeController,
              label: 'Shelf Life',
              hint: 'Number of days',
              required: true,
              icon: Icons.timer_outlined,
              suffix: const Text(
                'days',
                style: TextStyle(
                  fontSize: 13,
                  color: _kSubtext,
                  fontWeight: FontWeight.w500,
                ),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (v) {
                final val = int.tryParse(v?.trim() ?? '');
                if (val == null || val < 1)
                  return 'Minimum shelf life is 1 day';
                return null;
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBusinessTypePicker() {
    return FormField<String>(
      initialValue: _businessType,
      validator: (_) => _businessType.isEmpty ? 'Select a business type' : null,
      builder: (field) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (int i = 0; i < _kBusinessTypes.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: _businessTypeTile(_kBusinessTypes[i], field)),
                ],
              ],
            ),
            if (field.hasError)
              Padding(
                padding: const EdgeInsets.only(left: 6, top: 6),
                child: Text(
                  field.errorText!,
                  style: const TextStyle(fontSize: 11, color: _kDanger),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _businessTypeTile(
    _BusinessTypeOption opt,
    FormFieldState<String> field,
  ) {
    final selected = _businessType == opt.value;
    return GestureDetector(
      onTap: () {
        setState(() => _businessType = opt.value);
        field.didChange(opt.value);
        widget.onBusinessTypeSelected(opt.value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? opt.color.withOpacity(0.08) : _kFieldBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? opt.color : const Color(0xFFE8ECF4),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            _BusinessAvatar(businessType: opt.value, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                opt.label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? opt.color : _kInk,
                ),
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, size: 18, color: opt.color),
          ],
        ),
      ),
    );
  }

  // ── STEP 1: Details (availability, description, additional names) ─────────
  Widget _buildDetailsStep() {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const dayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('Available Days'),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _kFieldBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE8ECF4)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(days.length, (i) {
              return StatefulBuilder(
                builder: (ctx, ssb) {
                  final selected = widget.selectedDays[days[i]] ?? false;
                  return GestureDetector(
                    onTap:
                        () => ssb(() {
                          widget.selectedDays[days[i]] = !selected;
                        }),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 40,
                      height: 44,
                      decoration: BoxDecoration(
                        color: selected ? _kPrimary : const Color(0xFFF1F3F8),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow:
                            selected
                                ? [
                                  BoxShadow(
                                    color: _kPrimary.withOpacity(0.3),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                                : [],
                      ),
                      child: Center(
                        child: Text(
                          dayShort[i],
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : _kSubtext,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
            }),
          ),
        ),

        const SizedBox(height: 16),

        if (widget.slots.isNotEmpty) ...[
          _sectionLabel('Delivery Slots'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children:
                widget.slots.map((slot) {
                  return StatefulBuilder(
                    builder: (ctx, ssb) {
                      final isSelected = widget.selectedSlots[slot.id] ?? false;
                      return GestureDetector(
                        onTap:
                            () => ssb(
                              () => widget.selectedSlots[slot.id] = !isSelected,
                            ),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected ? _kPrimary : _kFieldBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color:
                                  isSelected
                                      ? _kPrimary
                                      : const Color(0xFFE8ECF4),
                              width: isSelected ? 1.5 : 1,
                            ),
                            boxShadow:
                                isSelected
                                    ? [
                                      BoxShadow(
                                        color: _kPrimary.withOpacity(0.25),
                                        blurRadius: 8,
                                        offset: const Offset(0, 3),
                                      ),
                                    ]
                                    : [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.03),
                                        blurRadius: 4,
                                        offset: const Offset(0, 1),
                                      ),
                                    ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isSelected
                                    ? Icons.check_circle_rounded
                                    : Icons.access_time_rounded,
                                size: 15,
                                color: isSelected ? Colors.white : _kSubtext,
                              ),
                              const SizedBox(width: 6),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    slot.name,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: isSelected ? Colors.white : _kInk,
                                    ),
                                  ),
                                  Text(
                                    slot.displayTime,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color:
                                          isSelected
                                              ? Colors.white.withOpacity(0.75)
                                              : _kSubtext,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                }).toList(),
          ),
          const SizedBox(height: 16),
        ],

        _sectionLabel('Description'),
        Container(
          decoration: BoxDecoration(
            color: _kFieldBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE8ECF4)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: TextFormField(
            controller: widget.descriptionController,
            maxLines: 4,
            style: const TextStyle(fontSize: 14, color: _kInk, height: 1.5),
            decoration: InputDecoration(
              hintText: 'Add notes, storage instructions, or details…',
              hintStyle: TextStyle(
                fontSize: 13,
                color: _kSubtext.withOpacity(0.7),
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(16),
            ),
          ),
        ),

        const SizedBox(height: 12),
        _sectionLabel('Additional Names'),
        _fieldCard(
          children: [
            _styledField(
              controller: widget.aliasNameController,
              label: 'Alias / Short Name',
              hint: 'Optional alternate name',
              icon: Icons.short_text_rounded,
            ),
            _fieldDivider(),
            _styledField(
              controller: widget.tamilNameController,
              label: 'Tamil Name',
              hint: 'தமிழ் பெயர்',
              icon: Icons.translate_rounded,
            ),
          ],
        ),
      ],
    );
  }

  // ── Step tab bar (2 tabs for Hyviun, scrollable pills for Velon) ──────────
  Widget _buildStepTabs() {
    if (_steps.length <= 2) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Container(
          height: 42,
          decoration: BoxDecoration(
            color: const Color(0xFFEEF0F6),
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.all(4),
          child: Row(
            children: List.generate(_steps.length, (i) {
              final active = _currentStep == i;
              return Expanded(
                child: GestureDetector(
                  onTap: () => _onTapTab(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    decoration: BoxDecoration(
                      color: active ? _kWhite : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      boxShadow:
                          active
                              ? [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.07),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                              : [],
                    ),
                    child: Center(
                      child: Text(
                        _steps[i],
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              active ? FontWeight.w700 : FontWeight.w500,
                          color: active ? _kInk : _kSubtext,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      );
    }
    return SizedBox(
      height: 40,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Row(
          children: List.generate(_steps.length, (i) {
            final active = _currentStep == i;
            final locked = i >= 2 && !_velonUnlocked;
            return Padding(
              key: _tabKeys[i],
              padding: EdgeInsets.only(right: i == _steps.length - 1 ? 0 : 8),
              child: GestureDetector(
                onTap: () => _onTapTab(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: active ? _kPrimary : const Color(0xFFEEF0F6),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow:
                        active
                            ? [
                              BoxShadow(
                                color: _kPrimary.withOpacity(0.25),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ]
                            : [],
                  ),
                  child: Row(
                    children: [
                      if (locked) ...[
                        const Icon(
                          Icons.lock_outline_rounded,
                          size: 12,
                          color: _kSubtext,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        _steps[i],
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              active ? FontWeight.w700 : FontWeight.w500,
                          color:
                              active
                                  ? Colors.white
                                  : (locked
                                      ? _kSubtext.withOpacity(0.7)
                                      : _kInk),
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  // ── VELON TABS ─────────────────────────────────────────────────────────────
  Widget _buildVelonStep(int step) {
    switch (step) {
      case 2:
        return _velonProductPriceTab();
      case 3:
        return _velonAnimalsUsageTab();
      case 4:
        return _velonNutritionMfgTab();
      default:
        return const SizedBox.shrink();
    }
  }

  TextEditingController _vc(String key) => widget.velon.c(key);

  List<TextInputFormatter> get _phoneFormatters => [
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(10),
  ];

  List<TextInputFormatter> get _decimalOnly => [
    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
  ];

  Widget _vText(
    String key,
    String label,
    String hint,
    IconData icon, {
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    Widget? suffix,
    int maxLines = 1,
    int? maxLength,
  }) => _styledField(
    controller: _vc(key),
    label: label,
    hint: hint,
    icon: icon,
    keyboardType: keyboardType,
    inputFormatters: inputFormatters,
    suffix: suffix,
    maxLines: maxLines,
    maxLength: maxLength,
    validator: (_) => widget.velon.fieldError(key),
    autovalidateMode: AutovalidateMode.onUserInteraction,
  );

  Widget _unitSuffix(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 13,
      color: _kSubtext,
      fontWeight: FontWeight.w600,
    ),
  );

  // ── Compact Velon tabs (fields paired two per row) ────────────────────────

  // Tab 2 — Product & Price
  Widget _velonProductPriceTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('Basic Information'),
        _fieldCard(
          children: [
            // Brand name: its own highlighted row
            Container(
              margin: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: _kPrimary.withOpacity(0.07),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _kPrimary.withOpacity(0.45),
                  width: 1.4,
                ),
              ),
              child: _vText(
                'brand_name',
                'Brand Name',
                'e.g. NaturaVet',
                Icons.business_outlined,
              ),
            ),
            _fieldDivider(),
            _fieldRow(
              _vText(
                'product_sub_category',
                'Sub Category',
                'e.g. Feed',
                Icons.account_tree_outlined,
              ),
              _vText(
                'product_code',
                'Product Code',
                'e.g. AML40-01',
                Icons.qr_code_2_rounded,
              ),
            ),
            _fieldDivider(),
            _productTypeDropdown(),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Description'),
        _fieldCard(
          children: [
            _vText(
              'full_description',
              'Full Description',
              'Detailed product description…',
              Icons.description_outlined,
              maxLines: 3,
            ),
            _fieldDivider(),
            _vText(
              'short_description',
              'Short Description',
              'Short summary (max 255 characters)',
              Icons.notes_rounded,
              maxLines: 2,
              maxLength: 255,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Product Details'),
        _fieldCard(
          children: [
            _fieldRow(
              _vText(
                'weight',
                'Weight',
                'e.g. 0.5',
                Icons.scale_outlined,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: _decimalOnly,
                suffix: _unitSuffix('kg'),
              ),
              _vText(
                'pack_size',
                'Pack Size',
                'e.g. 5 Litre',
                Icons.inventory_2_outlined,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _fieldCard(
          children: [
            _CommaListField(
              items: widget.velon.variants,
              label: 'Variants (comma separated)',
              hint: 'e.g. 500 ML, 1 Litre, 5 Litre',
              icon: Icons.style_outlined,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Pricing'),
        _fieldCard(
          children: [
            _fieldRow(
              _vText(
                'purchase_price',
                'Purchase Price',
                'e.g. 450',
                Icons.currency_rupee_rounded,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: _decimalOnly,
              ),
              _vText(
                'gst_percentage',
                'GST',
                'e.g. 18',
                Icons.percent_rounded,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: _decimalOnly,
                suffix: _unitSuffix('%'),
              ),
            ),
            _fieldDivider(),
            _fieldRow(
              _vText(
                'discount_percentage',
                'Discount',
                'e.g. 10%, On Request',
                Icons.local_offer_outlined,
              ),
              _vText(
                'delivery_charges',
                'Delivery Charges',
                'e.g. 50, Free',
                Icons.local_shipping_outlined,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Logistics'),
        _fieldCard(
          children: [
            _fieldRow(
              _vText(
                'dispatch_time',
                'Dispatch Time',
                'e.g. 1–3 Days',
                Icons.schedule_rounded,
              ),
              _vText(
                'estimated_delivery_time',
                'Est. Delivery',
                'e.g. 3–7 Days',
                Icons.timer_outlined,
              ),
            ),
            _fieldDivider(),
            _toggleRow(
              label: 'Cash on Delivery available',
              icon: Icons.payments_outlined,
              value: widget.velon.codAvailable,
              onChanged: (v) => widget.velon.codAvailable = v,
            ),
          ],
        ),
      ],
    );
  }

  // Tab 3 — Animals & Use (animals, usage, benefits, support features)
  Widget _velonAnimalsUsageTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('Suitable Animals'),
        _fieldCard(
          children: [
            _CommaListField(
              items: widget.velon.animals,
              label: 'Animals (comma separated)',
              hint: 'e.g. Cow, Buffalo, Goat',
              icon: Icons.pets_outlined,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Animal Details'),
        _fieldCard(
          children: [
            _fieldRow(
              _vText(
                'suitable_age_group',
                'Age Group',
                'e.g. All',
                Icons.cake_outlined,
              ),
              _vText(
                'suitable_milk_yield_range',
                'Milk Yield',
                'e.g. All',
                Icons.water_drop_outlined,
              ),
            ),
            _fieldDivider(),
            _vText(
              'breed_recommendation',
              'Breed Recommendation',
              'e.g. All Breeds',
              Icons.pets_outlined,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Usage Information'),
        _fieldCard(
          children: [
            _vText(
              'usage_purpose',
              'Usage Purpose',
              'e.g. Supports liver health',
              Icons.flag_outlined,
            ),
            _fieldDivider(),
            _fieldRow(
              _vText(
                'feeding_quantity_per_day',
                'Feeding Qty / Day',
                'e.g. 50–100 ml',
                Icons.restaurant_outlined,
              ),
              _vText(
                'feeding_time',
                'Feeding Time',
                'e.g. Morning',
                Icons.access_time_rounded,
              ),
            ),
            _fieldDivider(),
            _fieldRow(
              _vText(
                'usage_duration',
                'Usage Duration',
                'e.g. 5–15 Days',
                Icons.date_range_outlined,
              ),
              _vText(
                'water_requirement',
                'Water Need',
                'e.g. Clean water',
                Icons.water_drop_outlined,
              ),
            ),
            _fieldDivider(),
            _vText(
              'transition_method',
              'Transition Method',
              'e.g. Introduce gradually for 2–3 days',
              Icons.swap_horiz_rounded,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Storage & Notes'),
        _fieldCard(
          children: [
            _vText(
              'storage_instructions',
              'Storage Instructions',
              'e.g. Store in cool, dry place',
              Icons.warehouse_outlined,
              maxLines: 2,
            ),
            _fieldDivider(),
            _vText(
              'important_notes',
              'Important Notes',
              'e.g. Shake well before use',
              Icons.warning_amber_rounded,
              maxLines: 2,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Main Benefits'),
        _fieldCard(
          children: [
            _CommaListField(
              items: widget.velon.benefits,
              label: 'Benefits (comma separated)',
              hint: 'e.g. Improves digestion, Boosts immunity',
              icon: Icons.star_outline_rounded,
              maxLines: 5,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Results'),
        _fieldCard(
          children: [
            _fieldRow(
              _vText(
                'expected_result_time',
                'Result Time',
                'e.g. 5–10 Days',
                Icons.hourglass_bottom_rounded,
              ),
              _vText(
                'milk_increase_expectation',
                'Milk Increase',
                'e.g. Improved yield',
                Icons.trending_up_rounded,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Support Features'),
        _fieldCard(
          children: [
            _fieldRow(
              _toggleCell(
                label: 'Fat Improvement',
                icon: Icons.opacity_rounded,
                value: widget.velon.fatImprovement,
                onChanged: (v) => widget.velon.fatImprovement = v,
              ),
              _toggleCell(
                label: 'Digestion Support',
                icon: Icons.restaurant_outlined,
                value: widget.velon.digestionSupport,
                onChanged: (v) => widget.velon.digestionSupport = v,
              ),
            ),
            _fieldDivider(),
            _fieldRow(
              _toggleCell(
                label: 'Immunity Support',
                icon: Icons.shield_outlined,
                value: widget.velon.immunitySupport,
                onChanged: (v) => widget.velon.immunitySupport = v,
              ),
              _toggleCell(
                label: 'Lab Tested',
                icon: Icons.science_outlined,
                value: widget.velon.labTested,
                onChanged: (v) => widget.velon.labTested = v,
              ),
            ),
            _fieldDivider(),
            _toggleRow(
              label: 'Technical Guidance Available',
              icon: Icons.support_agent_rounded,
              value: widget.velon.technicalGuidance,
              onChanged: (v) => widget.velon.technicalGuidance = v,
            ),
          ],
        ),
      ],
    );
  }

  // Tab 4 — Nutrition & Mfg (nutrition, ingredients, manufacturing, support)
  Widget _velonNutritionMfgTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('Nutritional Information'),
        _fieldCard(
          children: [
            _fieldRow(
              _vText(
                'protein_percentage',
                'Protein %',
                'e.g. 18',
                Icons.fitness_center_rounded,
                suffix: _unitSuffix('%'),
              ),
              _vText(
                'calcium_percentage',
                'Calcium %',
                'e.g. 1.2',
                Icons.grain_rounded,
                suffix: _unitSuffix('%'),
              ),
            ),
            _fieldDivider(),
            _fieldRow(
              _vText(
                'fiber_percentage',
                'Fiber %',
                'e.g. 8',
                Icons.grass_rounded,
                suffix: _unitSuffix('%'),
              ),
              _vText(
                'vitamins_included',
                'Vitamins',
                'e.g. Vitamin B',
                Icons.medication_outlined,
              ),
            ),
            _fieldDivider(),
            _vText(
              'minerals_included',
              'Minerals Included',
              'e.g. Trace Mineral Support',
              Icons.diamond_outlined,
            ),
          ],
        ),
        const SizedBox(height: 8),
        _fieldCard(
          children: [
            _CommaListField(
              items: widget.velon.ingredients,
              label: 'Main Ingredients (comma separated)',
              hint: 'e.g. Amino Acids, Vitamin E, Zinc',
              icon: Icons.eco_outlined,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Manufacturing Details'),
        _fieldCard(
          children: [
            _fieldRow(
              _dateField('manufacturing_date', 'Mfg Date', allowFuture: false),
              _dateField('expiry_date', 'Expiry Date', allowFuture: true),
            ),
            _fieldDivider(),
            _fieldRow(
              _vText(
                'shelf_life',
                'Shelf Life',
                'e.g. 24 months',
                Icons.timer_outlined,
              ),
              _vText(
                'batch_number',
                'Batch Number',
                'e.g. On pack',
                Icons.numbers_rounded,
              ),
            ),
            _fieldDivider(),
            _fieldRow(
              _vText(
                'fssai_number',
                'FSSAI Number',
                '14 digits / N.A.',
                Icons.verified_outlined,
              ),
              _vText(
                'iso_gmp_certified',
                'ISO / GMP',
                'e.g. ISO 9001',
                Icons.workspace_premium_outlined,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Support Information'),
        _fieldCard(
          children: [
            _fieldRow(
              _vText(
                'support_contact_number',
                'Support Contact',
                '10-digit mobile',
                Icons.phone_outlined,
                keyboardType: TextInputType.phone,
                inputFormatters: _phoneFormatters,
              ),
              _vText(
                'whatsapp_number',
                'WhatsApp',
                '10-digit mobile',
                Icons.chat_outlined,
                keyboardType: TextInputType.phone,
                inputFormatters: _phoneFormatters,
              ),
            ),
            _fieldDivider(),
            _timeRangeField(
              'support_timing',
              'Support Timing',
              'Tap to select time',
            ),
          ],
        ),
      ],
    );
  }

  // ── Velon widgets ──────────────────────────────────────────────────────────

  Widget _productTypeDropdown() {
    final v = widget.velon.productType;
    final items = <String>[
      ..._VelonFormData.productTypes,
      if (v.isNotEmpty && !_VelonFormData.productTypes.contains(v)) v,
    ];
    return DropdownButtonFormField<String>(
      key: ValueKey('ptype_$v'),
      value: v.isEmpty ? null : v,
      isExpanded: true,
      icon: const Icon(
        Icons.keyboard_arrow_down_rounded,
        size: 18,
        color: _kSubtext,
      ),
      style: const TextStyle(
        fontSize: 14,
        color: _kInk,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        labelText: 'Product Type',
        labelStyle: const TextStyle(
          fontSize: 13,
          color: _kSubtext,
          fontWeight: FontWeight.w500,
        ),
        prefixIcon: const Icon(
          Icons.category_outlined,
          size: 18,
          color: _kSubtext,
        ),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      ),
      items:
          items
              .map((e) => DropdownMenuItem<String>(value: e, child: Text(e)))
              .toList(),
      onChanged: (x) => setState(() => widget.velon.productType = x ?? ''),
    );
  }

  /// Full-width label + switch. Uses the same layout, padding, text size and
  /// switch size as [_toggleCell] so every toggle looks identical.
  Widget _toggleRow({
    required String label,
    required IconData icon,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) =>
      _toggleCell(label: label, icon: icon, value: value, onChanged: onChanged);

  /// Typing is disabled: tap -> pick start time, then end time.
  /// Saved/sent as "12:00 PM - 01:15 PM".
  Widget _timeRangeField(String key, String label, String hint) {
    final c = _vc(key);
    return _styledField(
      controller: c,
      label: label,
      hint: hint,
      icon: Icons.access_time_rounded,
      readOnly: true,
      validator: (_) => widget.velon.fieldError(key),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      suffix:
          c.text.isEmpty
              ? const Icon(Icons.schedule_rounded, size: 16, color: _kSubtext)
              : GestureDetector(
                onTap: () => setState(() => c.clear()),
                child: const Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: _kSubtext,
                ),
              ),
      onTap: () async {
        final current = _parseTimeRange(c.text);
        final start = await _pickTime(
          current?[0] ?? const TimeOfDay(hour: 9, minute: 0),
          'START TIME',
        );
        if (start == null || !mounted) return;
        final end = await _pickTime(
          current?[1] ?? const TimeOfDay(hour: 18, minute: 0),
          'END TIME',
        );
        if (end == null || !mounted) return;
        setState(() => c.text = '${_fmtTime(start)} - ${_fmtTime(end)}');
      },
    );
  }

  Future<TimeOfDay?> _pickTime(TimeOfDay initial, String help) {
    return showTimePicker(
      context: context,
      initialTime: initial,
      helpText: help,
      builder:
          (ctx, child) => MediaQuery(
            // always 12-hour AM/PM picker
            data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: false),
            child: child!,
          ),
    );
  }

  /// 12:00 PM / 01:15 PM style (always two-digit hour, AM/PM).
  String _fmtTime(TimeOfDay t) =>
      DateFormat('hh:mm a').format(DateTime(2000, 1, 1, t.hour, t.minute));

  /// Reads back "hh:mm AM - hh:mm PM"; null when the text is empty or in an
  /// older free-text format.
  List<TimeOfDay>? _parseTimeRange(String text) {
    final m = RegExp(
      r'^\s*(\d{1,2}):(\d{2})\s*(AM|PM)\s*-\s*(\d{1,2}):(\d{2})\s*(AM|PM)\s*$',
      caseSensitive: false,
    ).firstMatch(text);
    if (m == null) return null;
    TimeOfDay conv(String h, String mi, String ap) {
      var hh = int.parse(h) % 12;
      if (ap.toUpperCase() == 'PM') hh += 12;
      return TimeOfDay(hour: hh, minute: int.parse(mi));
    }

    return [
      conv(m.group(1)!, m.group(2)!, m.group(3)!),
      conv(m.group(4)!, m.group(5)!, m.group(6)!),
    ];
  }

  Widget _dateField(String key, String label, {required bool allowFuture}) {
    final c = _vc(key);
    return _styledField(
      controller: c,
      label: label,
      hint: 'DD-MM-YYYY',
      icon: Icons.event_outlined,
      readOnly: true,
      validator: (_) => widget.velon.fieldError(key),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      suffix:
          c.text.isEmpty
              ? const Icon(
                Icons.calendar_today_outlined,
                size: 16,
                color: _kSubtext,
              )
              : GestureDetector(
                onTap: () => setState(() => c.clear()),
                child: const Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: _kSubtext,
                ),
              ),
      onTap: () async {
        final now = DateTime.now();
        final last = allowFuture ? DateTime(2100) : now;
        var initial = _parseDmy(c.text) ?? now;
        if (initial.isAfter(last)) initial = last;
        if (initial.isBefore(DateTime(2000))) initial = DateTime(2000);
        final picked = await showDatePicker(
          context: context,
          initialDate: initial,
          firstDate: DateTime(2000),
          lastDate: last,
        );
        if (picked != null) {
          setState(() => c.text = DateFormat('dd-MM-yyyy').format(picked));
        }
      },
    );
  }

  /// Dynamic list of text rows (variants / animals / benefits / ingredients).
  Widget _listEditor({
    required List<TextEditingController> items,
    required String itemLabel,
    required String hint,
    required IconData icon,
    required String addLabel,
    int maxLines = 1,
  }) {
    return _fieldCard(
      children: [
        for (int i = 0; i < items.length; i++) ...[
          if (i > 0) _fieldDivider(),
          KeyedSubtree(
            key: ObjectKey(items[i]),
            child: Row(
              children: [
                Expanded(
                  child: _styledField(
                    controller: items[i],
                    label: '$itemLabel ${i + 1}',
                    hint: hint,
                    icon: icon,
                    minLines: maxLines > 1 ? 1 : null,
                    maxLines: maxLines,
                  ),
                ),
                if (items.length > 1)
                  IconButton(
                    tooltip: 'Remove',
                    icon: const Icon(
                      Icons.remove_circle_outline_rounded,
                      size: 20,
                      color: _kDanger,
                    ),
                    onPressed:
                        () => setState(() => widget.velon.removeRow(items, i)),
                  ),
              ],
            ),
          ),
        ],
        _fieldDivider(),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => items.add(TextEditingController())),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(addLabel),
            style: TextButton.styleFrom(
              foregroundColor: _kPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
        ),
      ],
    );
  }

  // ── Field Helpers ──────────────────────────────────────────────────────────

  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: _kSectionLabel,
        letterSpacing: 0.8,
      ),
    ),
  );

  Widget _fieldCard({required List<Widget> children}) => Container(
    decoration: BoxDecoration(
      color: _kFieldBg,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE8ECF4)),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.03),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: Column(children: children),
  );

  /// Two fields side by side inside a field card, split by a thin line.
  Widget _fieldRow(Widget left, Widget right) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: left),
        Container(width: 1, color: const Color(0xFFF0F2F7)),
        Expanded(child: right),
      ],
    ),
  );

  /// Label + switch used for EVERY toggle (two per row via [_fieldRow], or
  /// full width via [_toggleRow]). One layout = one consistent switch size.
  /// Tune spacing here: padding (row height) and the gaps between items.
  Widget _toggleCell({
    required String label,
    required IconData icon,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
    child: Row(
      children: [
        Icon(icon, size: 17, color: _kSubtext),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              height: 1.25,
              color: _kInk,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 8),
        // fixed box so the switch is the same size in every row
        SizedBox(
          width: 46,
          height: 30,
          child: FittedBox(
            fit: BoxFit.contain,
            child: Switch(
              value: value,
              activeColor: _kPrimary,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: (v) => setState(() => onChanged(v)),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _fieldDivider() => Container(
    height: 1,
    margin: const EdgeInsets.only(left: 48),
    color: const Color(0xFFF0F2F7),
  );

  Widget _styledField({
    required TextEditingController controller,
    required String label,
    required String hint,
    bool required = false,
    required IconData icon,
    Widget? suffix,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
    void Function(String)? onChanged,
    int maxLines = 1,
    int? minLines,
    int? maxLength,
    bool readOnly = false,
    VoidCallback? onTap,
    AutovalidateMode? autovalidateMode,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType:
          keyboardType ?? (maxLines > 1 ? TextInputType.multiline : null),
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      maxLines: maxLines,
      minLines: minLines,
      maxLength: maxLength,
      readOnly: readOnly,
      onTap: onTap,
      autovalidateMode: autovalidateMode,
      style: const TextStyle(
        fontSize: 14,
        color: _kInk,
        fontWeight: FontWeight.w500,
      ),
      validator: validator,
      decoration: InputDecoration(
        labelText: required ? '$label *' : label,
        labelStyle: const TextStyle(
          fontSize: 13,
          color: _kSubtext,
          fontWeight: FontWeight.w500,
        ),
        hintText: hint,
        hintStyle: TextStyle(fontSize: 13, color: _kSubtext.withOpacity(0.5)),
        prefixIcon: Icon(icon, size: 18, color: _kSubtext),
        suffixIcon:
            suffix != null
                ? Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: suffix,
                )
                : null,
        suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _kFocusRing, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _kDanger, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _kDanger, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        filled: false,
        errorStyle: const TextStyle(fontSize: 11, height: 0.9),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// HELPER WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

/// Dates are shown as dd-MM-yyyy and sent to the API as yyyy-MM-dd.
DateTime? _parseDmy(String v) {
  final t = v.trim();
  final m = RegExp(r'^(\d{1,2})-(\d{1,2})-(\d{4})$').firstMatch(t);
  if (m != null) {
    final d = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final y = int.parse(m.group(3)!);
    final dt = DateTime(y, mo, d);
    if (dt.year == y && dt.month == mo && dt.day == d) return dt;
    return null;
  }
  return DateTime.tryParse(t);
}

String _toDmy(String v) {
  final dt = DateTime.tryParse(v.trim());
  return dt == null ? v : DateFormat('dd-MM-yyyy').format(dt);
}

String? _toIsoDate(String v) {
  final dt = _parseDmy(v);
  return dt == null
      ? (v.trim().isEmpty ? null : v.trim())
      : DateFormat('yyyy-MM-dd').format(dt);
}

/// One compact field for a list of items, shown comma separated.
/// Keeps [items] (the list of controllers used when saving) in sync.
class _CommaListField extends StatefulWidget {
  final List<TextEditingController> items;
  final String label;
  final String hint;
  final IconData icon;
  final int maxLines;

  const _CommaListField({
    required this.items,
    required this.label,
    required this.hint,
    required this.icon,
    this.maxLines = 3,
  });

  @override
  State<_CommaListField> createState() => _CommaListFieldState();
}

class _CommaListFieldState extends State<_CommaListField> {
  late final TextEditingController _c = TextEditingController(
    text: widget.items
        .map((e) => e.text.trim())
        .where((e) => e.isNotEmpty)
        .join(', '),
  );

  void _sync(String text) {
    final parts = text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);
    final old = List<TextEditingController>.of(widget.items);
    widget.items
      ..clear()
      ..addAll(parts.map((v) => TextEditingController(text: v)));
    if (widget.items.isEmpty) widget.items.add(TextEditingController());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final c in old) {
        c.dispose();
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: _c,
      onChanged: _sync,
      minLines: 1,
      maxLines: widget.maxLines,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      style: const TextStyle(
        fontSize: 14,
        color: _kInk,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        isDense: true,
        labelText: widget.label,
        labelStyle: const TextStyle(
          fontSize: 13,
          color: _kSubtext,
          fontWeight: FontWeight.w500,
        ),
        hintText: widget.hint,
        hintStyle: TextStyle(fontSize: 13, color: _kSubtext.withOpacity(0.5)),
        prefixIcon: Icon(widget.icon, size: 18, color: _kSubtext),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _kFocusRing, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 10,
        ),
      ),
    );
  }
}

class _OutlineBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  const _OutlineBtn({required this.label, required this.icon, this.onTap});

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
          Icon(icon, size: 16, color: _kSubtext),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _kInk,
            ),
          ),
        ],
      ),
    ),
  );
}

class _PrimaryBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isLoading;
  final VoidCallback? onTap;

  const _PrimaryBtn({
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
        color: onTap == null ? _kGrayLight : null,
        borderRadius: BorderRadius.circular(14),
        boxShadow:
            onTap == null
                ? []
                : [
                  BoxShadow(
                    color: _kPrimary.withOpacity(0.35),
                    blurRadius: 12,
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
                      color: onTap == null ? _kSubtext : Colors.white,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    icon,
                    size: 16,
                    color: onTap == null ? _kSubtext : Colors.white,
                  ),
                ],
              ),
    ),
  );
}

class _ActiveChip extends StatelessWidget {
  final String label;
  final VoidCallback onRemove;

  const _ActiveChip({required this.label, required this.onRemove});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
    decoration: BoxDecoration(
      color: _kPrimary.withOpacity(0.1),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _kPrimary.withOpacity(0.3)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: _kPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 4),
        GestureDetector(
          onTap: onRemove,
          child: const Icon(Icons.close_rounded, size: 14, color: _kPrimary),
        ),
      ],
    ),
  );
}

class _SummaryTile extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _SummaryTile(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          '$value',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            fontSize: 9,
            color: _kSubtext,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}

class _CategoryDropdownList extends StatelessWidget {
  final List<_Category> categories;
  final void Function(_Category) onSelect;

  const _CategoryDropdownList({
    required this.categories,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ListView.builder(
        padding: EdgeInsets.zero,
        itemCount: categories.length,
        itemBuilder:
            (_, i) => ListTile(
              title: Text(categories[i].name),
              onTap: () => onSelect(categories[i]),
            ),
      ),
    );
  }
}

// Dropdown list for Category / Unit. Filtered by [query], which is driven by
// what the person types in the field itself.
class _SearchDropdown<T> extends StatelessWidget {
  final ValueListenable<String> query;
  final List<T> items;
  final String Function(T) labelOf;
  final String Function(T) idOf;
  final String selectedId;
  final double maxHeight;
  final void Function(T) onSelected;

  const _SearchDropdown({
    required this.query,
    required this.items,
    required this.labelOf,
    required this.idOf,
    required this.selectedId,
    required this.maxHeight,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 8,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: ValueListenableBuilder<String>(
          valueListenable: query,
          builder: (_, q, __) {
            final list =
                items
                    .where(
                      (e) => labelOf(e).toLowerCase().contains(q.toLowerCase()),
                    )
                    .toList();
            if (list.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'No results found',
                  style: TextStyle(fontSize: 13, color: _kSubtext),
                ),
              );
            }
            return ListView.separated(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              itemCount: list.length,
              separatorBuilder:
                  (_, __) => const Divider(height: 1, color: _kBorder),
              itemBuilder: (_, i) {
                final e = list[i];
                final sel = idOf(e) == selectedId;
                return InkWell(
                  onTap: () => onSelected(e),
                  child: Container(
                    height: 48,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    color:
                        sel ? _kPrimary.withOpacity(0.06) : Colors.transparent,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            labelOf(e),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              color: sel ? _kPrimary : _kInk,
                              fontWeight:
                                  sel ? FontWeight.w600 : FontWeight.w500,
                            ),
                          ),
                        ),
                        if (sel)
                          const Icon(
                            Icons.check_rounded,
                            color: _kPrimary,
                            size: 18,
                          ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
