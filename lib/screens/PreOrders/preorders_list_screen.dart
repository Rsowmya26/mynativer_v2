// lib/screens/PreOrders/preorders_list_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../mixins/page_analytics_mixin.dart';
import 'preorder_customer_detail_screen.dart';
import '../RequirementAnalysis/requirement_analysis_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────
// ─────────────────────────────────────────────────────────────────────────────
// STOCK / PRICE / QUICK-STORE MODELS
// (mirror the per-item keys merged into get_preorder.php from get_preorder_crm.php)
// ─────────────────────────────────────────────────────────────────────────────
class PreOrderSlot {
  final String slotId;
  final String slotName;
  final String startTime;
  final String endTime;
  final String startTime12hr;
  final String endTime12hr;

  const PreOrderSlot({
    required this.slotId,
    required this.slotName,
    required this.startTime,
    required this.endTime,
    required this.startTime12hr,
    required this.endTime12hr,
  });

  factory PreOrderSlot.fromJson(Map<String, dynamic> j) => PreOrderSlot(
    slotId: j['slot_id']?.toString() ?? '',
    slotName: j['slot_name']?.toString() ?? '',
    startTime: j['start_time']?.toString() ?? '',
    endTime: j['end_time']?.toString() ?? '',
    startTime12hr: j['start_time_12hr']?.toString() ?? '',
    endTime12hr: j['end_time_12hr']?.toString() ?? '',
  );
}

class PreOrderQuickStoreDetails {
  final String availableDays;
  final List<PreOrderSlot> slots;

  const PreOrderQuickStoreDetails({
    required this.availableDays,
    required this.slots,
  });

  static const empty = PreOrderQuickStoreDetails(availableDays: '', slots: []);

  /// "Monday, Wednesday, Friday" -> ['Monday', 'Wednesday', 'Friday']
  List<String> get availableDaysList =>
      availableDays
          .split(',')
          .map((d) => d.trim())
          .where((d) => d.isNotEmpty)
          .toList();

  factory PreOrderQuickStoreDetails.fromJson(Map<String, dynamic>? j) {
    if (j == null) return empty;
    final rawSlots = (j['slots'] as List?) ?? [];
    return PreOrderQuickStoreDetails(
      availableDays: j['available_days']?.toString() ?? '',
      slots:
          rawSlots
              .whereType<Map>()
              .map((e) => PreOrderSlot.fromJson(Map<String, dynamic>.from(e)))
              .toList(),
    );
  }
}

class PreOrderStockDetails {
  final bool hasStock;
  final String currentStock;

  const PreOrderStockDetails({
    required this.hasStock,
    required this.currentStock,
  });

  static const empty = PreOrderStockDetails(
    hasStock: false,
    currentStock: '0.00',
  );

  factory PreOrderStockDetails.fromJson(Map<String, dynamic>? j) {
    if (j == null) return empty;
    return PreOrderStockDetails(
      hasStock: j['has_stock'] == true || j['has_stock'] == 1,
      currentStock: j['current_stock']?.toString() ?? '0.00',
    );
  }
}

class PreOrderPriceDetails {
  final bool hasActivePrice;
  final String? spuId;
  final String? nativerPrice;
  final String? marketPrice;
  final String? pmnPrice;
  final String? qsQty;
  final String? qsUnit;

  const PreOrderPriceDetails({
    required this.hasActivePrice,
    this.spuId,
    this.nativerPrice,
    this.marketPrice,
    this.pmnPrice,
    this.qsQty,
    this.qsUnit,
  });

  static const empty = PreOrderPriceDetails(hasActivePrice: false);

  factory PreOrderPriceDetails.fromJson(Map<String, dynamic>? j) {
    if (j == null) return empty;
    return PreOrderPriceDetails(
      hasActivePrice:
          j['has_active_price'] == true || j['has_active_price'] == 1,
      spuId: j['spu_id']?.toString(),
      nativerPrice: j['nativer_price']?.toString(),
      marketPrice: j['market_price']?.toString(),
      pmnPrice: j['pmn_price']?.toString(),
      qsQty: j['qs_qty']?.toString(),
      qsUnit: j['qs_unit']?.toString(),
    );
  }
}

class PreOrderValidation {
  final bool hasStock;
  final bool hasActivePrice;
  final bool isFulfillable;
  final String validationMessage;

  const PreOrderValidation({
    required this.hasStock,
    required this.hasActivePrice,
    required this.isFulfillable,
    required this.validationMessage,
  });

  static const empty = PreOrderValidation(
    hasStock: false,
    hasActivePrice: false,
    isFulfillable: false,
    validationMessage: '',
  );

  factory PreOrderValidation.fromJson(Map<String, dynamic>? j) {
    if (j == null) return empty;
    return PreOrderValidation(
      hasStock: j['has_stock'] == true || j['has_stock'] == 1,
      hasActivePrice:
          j['has_active_price'] == true || j['has_active_price'] == 1,
      isFulfillable: j['is_fulfillable'] == true || j['is_fulfillable'] == 1,
      validationMessage: j['validation_message']?.toString() ?? '',
    );
  }
}

/// One approved sales price the staff can pick from when raising a preorder for
/// Super Admin approval (item['prices'] from get_preorder_details.php).
class PreOrderPriceOption {
  final String spuId;
  final double nativerPrice;
  final double marketPrice; // market_price
  final String spuFromDate; // spu_from_date  (YYYY-MM-DD)
  final String spuToDate; // spu_to_date    (YYYY-MM-DD)
  // Optional extras (shown in the price card when the API sends them)
  final bool isAppListing;
  final bool isInternalListing;
  final String status; // approved | pending | rejected | ''
  final String rejectionReason;
  final String staffName; // who submitted the price
  final String createdAt;
  final String approvedByName; // who approved / rejected it
  final String approvedAt;

  const PreOrderPriceOption({
    required this.spuId,
    required this.nativerPrice,
    this.marketPrice = 0,
    this.spuFromDate = '',
    this.spuToDate = '',
    this.isAppListing = false,
    this.isInternalListing = false,
    this.status = '',
    this.rejectionReason = '',
    this.staffName = '',
    this.createdAt = '',
    this.approvedByName = '',
    this.approvedAt = '',
  });

  factory PreOrderPriceOption.fromJson(Map<String, dynamic> j) {
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = j[k]?.toString().trim() ?? '';
        if (v.isNotEmpty && v != 'null') return v;
      }
      return '';
    }

    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';

    return PreOrderPriceOption(
      spuId: j['spu_id']?.toString() ?? '',
      nativerPrice: double.tryParse(j['nativer_price']?.toString() ?? '') ?? 0,
      marketPrice: double.tryParse(j['market_price']?.toString() ?? '') ?? 0,
      spuFromDate: j['spu_from_date']?.toString() ?? '',
      spuToDate: j['spu_to_date']?.toString() ?? '',
      isAppListing: b(j['is_app_listing']),
      isInternalListing: b(j['is_internal_listing']),
      status: pick(['status']).toLowerCase(),
      rejectionReason: pick(['rejection_reason']),
      staffName: pick(['staff_name', 'added_staff_name', 'created_by_name']),
      createdAt: pick(['created_at']),
      approvedByName: pick(['approved_by_name', 'reviewed_by_name']),
      approvedAt: pick(['approved_at', 'reviewed_at']),
    );
  }
}

class PreOrderItem {
  final int id;
  final String preorderId;
  final String userId;
  final String userName;
  final String productCategoryId;
  final String productCategoryName;
  final String productId;
  final String productName;
  final String unitId;
  final String unitName;
  final String qsProductId;
  final String qsProductName;
  final double requestedQty;
  final String noon;
  final String type;
  final String maxDeliveryDate;
  final String orderPlacedDate;
  final String addedStaffId;
  final String addedStaffName;
  final String createdAt;
  final bool isApproved;
  final String? approvedById;
  final String? approvedByName;
  final String? approvedAt;
  final String status; // 'Pending' | 'Approved'
  final bool isOrderCompleted;
  final String createdAtFormatted;
  final String orderPlacedDateFormatted;
  final String maxDeliveryDateFormatted;
  final String statusLabel;
  final int daysUntilDelivery;
  final PreOrderQuickStoreDetails quickStoreDetails;
  final PreOrderStockDetails stockDetails;
  final PreOrderPriceDetails priceDetails;
  final PreOrderValidation validation;

  // ── step 1: reject (is_approved: 0 = no action, 1 = Approved, 2 = Rejected)
  final bool isRejected;
  final String orderRejectionReason;
  final String rejectedByName;
  // ── step 2: raised for Super Admin approval
  final bool isRaised;
  final String raiseReason;
  final String raisedDate; // YYYY-MM-DD
  final String raisedSlotId;
  final String raisedSlotName;
  final double? finalPrice;
  final String finalReferralId;
  final String raisedByName;
  // ── step 3: Super Admin decision: 'Not Raised' | 'Pending' | 'Approved' | 'Rejected'
  final String superAdminStatus;
  final String superAdminRejectionReason;
  final String superAdminActionByName;
  // all approved sales prices valid today (the "Choose price" list)
  final List<PreOrderPriceOption> prices;

  const PreOrderItem({
    required this.id,
    required this.preorderId,
    required this.userId,
    required this.userName,
    required this.productCategoryId,
    required this.productCategoryName,
    required this.productId,
    required this.productName,
    required this.unitId,
    required this.unitName,
    required this.qsProductId,
    required this.qsProductName,
    required this.requestedQty,
    required this.noon,
    required this.type,
    required this.maxDeliveryDate,
    required this.orderPlacedDate,
    required this.addedStaffId,
    required this.addedStaffName,
    required this.createdAt,
    required this.isApproved,
    this.approvedById,
    this.approvedByName,
    this.approvedAt,
    required this.status,
    required this.isOrderCompleted,
    required this.createdAtFormatted,
    required this.orderPlacedDateFormatted,
    required this.maxDeliveryDateFormatted,
    required this.statusLabel,
    required this.daysUntilDelivery,
    this.quickStoreDetails = PreOrderQuickStoreDetails.empty,
    this.stockDetails = PreOrderStockDetails.empty,
    this.priceDetails = PreOrderPriceDetails.empty,
    this.validation = PreOrderValidation.empty,
    this.isRejected = false,
    this.orderRejectionReason = '',
    this.rejectedByName = '',
    this.isRaised = false,
    this.raiseReason = '',
    this.raisedDate = '',
    this.raisedSlotId = '',
    this.raisedSlotName = '',
    this.finalPrice,
    this.finalReferralId = '',
    this.raisedByName = '',
    this.superAdminStatus = 'Not Raised',
    this.superAdminRejectionReason = '',
    this.superAdminActionByName = '',
    this.prices = const [],
  });

  PreOrderItem copyWith({
    bool? isApproved,
    String? status,
    String? statusLabel,
    String? approvedByName,
    bool? isOrderCompleted,
    bool? isRejected,
    String? orderRejectionReason,
    String? rejectedByName,
    bool? isRaised,
    String? raiseReason,
    String? raisedDate,
    String? raisedSlotId,
    String? raisedSlotName,
    double? finalPrice,
    String? finalReferralId,
    String? raisedByName,
    String? superAdminStatus,
    String? superAdminRejectionReason,
    String? superAdminActionByName,
  }) {
    return PreOrderItem(
      id: id,
      preorderId: preorderId,
      userId: userId,
      userName: userName,
      productCategoryId: productCategoryId,
      productCategoryName: productCategoryName,
      productId: productId,
      productName: productName,
      unitId: unitId,
      unitName: unitName,
      qsProductId: qsProductId,
      qsProductName: qsProductName,
      requestedQty: requestedQty,
      noon: noon,
      type: type,
      maxDeliveryDate: maxDeliveryDate,
      orderPlacedDate: orderPlacedDate,
      addedStaffId: addedStaffId,
      addedStaffName: addedStaffName,
      createdAt: createdAt,
      isApproved: isApproved ?? this.isApproved,
      approvedById: approvedById,
      approvedByName: approvedByName ?? this.approvedByName,
      approvedAt: approvedAt,
      status: status ?? this.status,
      isOrderCompleted: isOrderCompleted ?? this.isOrderCompleted,
      createdAtFormatted: createdAtFormatted,
      orderPlacedDateFormatted: orderPlacedDateFormatted,
      maxDeliveryDateFormatted: maxDeliveryDateFormatted,
      statusLabel: statusLabel ?? this.statusLabel,
      daysUntilDelivery: daysUntilDelivery,
      quickStoreDetails: quickStoreDetails,
      stockDetails: stockDetails,
      priceDetails: priceDetails,
      validation: validation,
      isRejected: isRejected ?? this.isRejected,
      orderRejectionReason: orderRejectionReason ?? this.orderRejectionReason,
      rejectedByName: rejectedByName ?? this.rejectedByName,
      isRaised: isRaised ?? this.isRaised,
      raiseReason: raiseReason ?? this.raiseReason,
      raisedDate: raisedDate ?? this.raisedDate,
      raisedSlotId: raisedSlotId ?? this.raisedSlotId,
      raisedSlotName: raisedSlotName ?? this.raisedSlotName,
      finalPrice: finalPrice ?? this.finalPrice,
      finalReferralId: finalReferralId ?? this.finalReferralId,
      raisedByName: raisedByName ?? this.raisedByName,
      superAdminStatus: superAdminStatus ?? this.superAdminStatus,
      superAdminRejectionReason:
          superAdminRejectionReason ?? this.superAdminRejectionReason,
      superAdminActionByName:
          superAdminActionByName ?? this.superAdminActionByName,
      prices: prices,
    );
  }

  factory PreOrderItem.fromJson(Map<String, dynamic> j) {
    // Grouped blocks returned per item by get_preorder_details.php
    final approval =
        (j['approval'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final raise =
        (j['super_admin_raise'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final decision =
        (j['super_admin_decision'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final prices =
        ((j['prices'] as List?) ?? const [])
            .whereType<Map>()
            .map(
              (e) => PreOrderPriceOption.fromJson(Map<String, dynamic>.from(e)),
            )
            .toList();
    final validation = PreOrderValidation.fromJson(
      j['validation'] as Map<String, dynamic>?,
    );
    final isApprovedCode =
        '${j['is_approved']}'; // 0 = no action, 1 = Approved, 2 = Rejected

    return PreOrderItem(
      id: (j['id'] as num?)?.toInt() ?? 0,
      preorderId: j['preorder_id']?.toString() ?? '',
      userId: j['user_id']?.toString() ?? '',
      userName: j['user_name']?.toString() ?? '',
      productCategoryId: j['product_category_id']?.toString() ?? '',
      productCategoryName: j['product_category_name']?.toString() ?? '',
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      unitName: j['unit_name']?.toString() ?? '',
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      requestedQty: double.tryParse(j['requested_qty']?.toString() ?? '') ?? 0,
      noon: j['noon']?.toString() ?? '',
      type: j['type']?.toString() ?? '',
      maxDeliveryDate: j['max_delivery_date']?.toString() ?? '',
      orderPlacedDate: j['order_placed_date']?.toString() ?? '',
      addedStaffId: j['added_staff_id']?.toString() ?? '',
      addedStaffName: j['added_staff_name']?.toString() ?? '',
      createdAt: j['created_at']?.toString() ?? '',
      isApproved: (isApprovedCode == '1' || j['is_approved'] == true),
      approvedById: j['approved_by_id']?.toString(),
      approvedByName: j['approved_by_name']?.toString(),
      approvedAt: j['approved_at']?.toString(),
      status: j['status']?.toString() ?? 'Pending',
      isOrderCompleted:
          (j['is_order_completed'] == 1 || j['is_order_completed'] == true),
      createdAtFormatted: j['created_at_formatted']?.toString() ?? '',
      orderPlacedDateFormatted:
          j['order_placed_date_formatted']?.toString() ?? '',
      maxDeliveryDateFormatted:
          j['max_delivery_date_formatted']?.toString() ?? '',
      statusLabel: j['status_label']?.toString() ?? '',
      daysUntilDelivery: (j['days_until_delivery'] as num?)?.toInt() ?? 0,
      quickStoreDetails: PreOrderQuickStoreDetails.fromJson(
        j['quick_store_details'] as Map<String, dynamic>?,
      ),
      stockDetails:
          j['stock_details'] is Map
              ? PreOrderStockDetails.fromJson(
                j['stock_details'] as Map<String, dynamic>?,
              )
              : PreOrderStockDetails(
                hasStock: validation.hasStock,
                currentStock: j['current_stock']?.toString() ?? '0.00',
              ),
      priceDetails:
          j['price_details'] is Map
              ? PreOrderPriceDetails.fromJson(
                j['price_details'] as Map<String, dynamic>?,
              )
              : (prices.isNotEmpty
                  ? PreOrderPriceDetails(
                    hasActivePrice: true,
                    spuId: prices.first.spuId,
                    nativerPrice: prices.first.nativerPrice.toString(),
                  )
                  : PreOrderPriceDetails.empty),
      validation: validation,
      isRejected: isApprovedCode == '2',
      orderRejectionReason:
          (approval['order_rejection_reason'] ?? j['order_rejection_reason'])
              ?.toString() ??
          '',
      rejectedByName:
          (approval['rejected_by_name'] ?? j['rejected_by_name'])?.toString() ??
          '',
      isRaised: raise['is_raised'] == true,
      raiseReason: raise['reason']?.toString() ?? '',
      raisedDate: raise['date']?.toString() ?? '',
      raisedSlotId: raise['slot_id']?.toString() ?? '',
      raisedSlotName: raise['slot_name']?.toString() ?? '',
      finalPrice: double.tryParse(raise['final_price']?.toString() ?? ''),
      finalReferralId: raise['final_referral_id']?.toString() ?? '',
      raisedByName: raise['raised_by_name']?.toString() ?? '',
      superAdminStatus: decision['status']?.toString() ?? 'Not Raised',
      superAdminRejectionReason: decision['rejection_reason']?.toString() ?? '',
      superAdminActionByName: decision['action_by_name']?.toString() ?? '',
      prices: prices,
    );
  }
}

class PreOrderCustomerGroup {
  final String userId;
  final String userName;
  final String mobileNumber;
  final String alterMobileNumber;
  final String address;
  final String area;
  final String city;
  final String pincode;
  final String clusterName;
  final String latLong;
  final int itemsCount;
  final double totalQty;
  final String lastActivity;
  final int
  readyCount; // NEW: fulfillable-item count for this user, computed server-side
  final List<PreOrderItem> items;
  // get_preorder.php (customer list) no longer returns items; it returns counts.
  final int approvedItemsCount;
  // super_admin_approval_pending_items: items raised and awaiting Super Admin.
  final int superAdminPendingCount;

  const PreOrderCustomerGroup({
    required this.userId,
    required this.userName,
    required this.mobileNumber,
    required this.alterMobileNumber,
    required this.address,
    required this.area,
    required this.city,
    required this.pincode,
    required this.clusterName,
    required this.latLong,
    required this.itemsCount,
    required this.totalQty,
    required this.lastActivity,
    required this.readyCount,
    required this.items,
    this.approvedItemsCount = 0,
    this.superAdminPendingCount = 0,
  });

  // Uses the loaded items when present, otherwise the counts from the list API.
  int get pendingCount =>
      items.isNotEmpty
          ? items
              .where(
                (i) => !i.isApproved && !i.isRejected && !i.isOrderCompleted,
              )
              .length
          : (itemsCount - approvedItemsCount).clamp(0, itemsCount).toInt();
  int get approvedCount =>
      items.isNotEmpty
          ? items.where((i) => i.isApproved && !i.isOrderCompleted).length
          : approvedItemsCount;
  int get completedCount => items.where((i) => i.isOrderCompleted).length;

  /// True when the backend has flagged at least one item for this customer as
  /// ready (has stock + an active price, not yet completed). Sourced directly
  /// from `ready_count` in the API response — not recomputed on the client.
  bool get hasReadyItems => readyCount > 0;

  /// Items are returned by the API ordered by (user_id, created_at DESC), so
  /// the LAST item for this user is the earliest one created — i.e. their
  /// first placed order.
  String get firstOrderPlacedDate {
    if (items.isNotEmpty) {
      final f = items.last.orderPlacedDateFormatted;
      if (f.isNotEmpty) return f;
      if (items.last.orderPlacedDate.isNotEmpty)
        return items.last.orderPlacedDate.split(' ').first;
    }
    return lastActivity.isNotEmpty ? lastActivity.split(' ').first : '';
  }

  /// Combined display address: "address, area, city" (skipping empty parts)
  String get fullAddress =>
      [address, area, city].where((s) => s.trim().isNotEmpty).join(', ');

  factory PreOrderCustomerGroup.fromJson(Map<String, dynamic> j) {
    final rawItems = (j['items'] as List?) ?? [];
    return PreOrderCustomerGroup(
      userId: j['user_id']?.toString() ?? '',
      userName: j['user_name']?.toString() ?? '',
      mobileNumber: j['mobile_number']?.toString() ?? '',
      alterMobileNumber: j['alter_mobile_number']?.toString() ?? '',
      address: j['address']?.toString() ?? '',
      area: j['area']?.toString() ?? '',
      city: j['city']?.toString() ?? '',
      pincode: j['pincode']?.toString() ?? '',
      clusterName: j['cluster_name']?.toString() ?? '',
      latLong: j['lat_long']?.toString() ?? '',
      itemsCount:
          ((j['items_count'] ?? j['total_items']) as num?)?.toInt() ??
          rawItems.length,
      approvedItemsCount: (j['approved_items'] as num?)?.toInt() ?? 0,
      superAdminPendingCount:
          (j['super_admin_approval_pending_items'] as num?)?.toInt() ?? 0,
      totalQty: (j['total_qty'] as num?)?.toDouble() ?? 0,
      lastActivity:
          (j['last_activity'] ?? j['first_order_placed_date'])?.toString() ??
          '',
      readyCount:
          ((j['ready_count'] ?? j['ready_items']) as num?)?.toInt() ?? 0,
      items:
          rawItems
              .whereType<Map>()
              .map((e) => PreOrderItem.fromJson(Map<String, dynamic>.from(e)))
              .toList(),
    );
  }
}

/// Product-wise view of the SAME get_preorder.php data: instead of grouping
/// by customer (one user, many products), this groups by product (one
/// product, many customers). Reuses PreOrderCustomerGroup for each customer's
/// slice (contact info + the item(s) they've asked for on this product) since
/// get_preorder.php already scopes `items` down to the requested product_id.
class PreOrderProductGroup {
  final String productId;
  final String productName;
  final String productCategoryName;
  final List<PreOrderCustomerGroup> customers;

  const PreOrderProductGroup({
    required this.productId,
    required this.productName,
    required this.productCategoryName,
    required this.customers,
  });

  List<PreOrderItem> get allItems => customers.expand((c) => c.items).toList();

  int get customersCount => customers.length;
  int get itemsCount => allItems.length;
  int get pendingCount =>
      allItems
          .where((i) => !i.isApproved && !i.isRejected && !i.isOrderCompleted)
          .length;
  int get approvedCount =>
      allItems.where((i) => i.isApproved && !i.isOrderCompleted).length;
  int get completedCount => allItems.where((i) => i.isOrderCompleted).length;
  double get totalQty => allItems.fold(0.0, (s, i) => s + i.requestedQty);

  bool get hasReadyItems =>
      allItems.any((i) => i.validation.isFulfillable && !i.isOrderCompleted);

  /// Builds a product-wise group from the same `users` list get_preorder.php
  /// returns when called with a `product_id` filter -- drops any customer
  /// whose items came back empty for this product.
  factory PreOrderProductGroup.fromUserGroups({
    required String productId,
    required String productName,
    required String productCategoryName,
    required List<PreOrderCustomerGroup> customers,
  }) {
    return PreOrderProductGroup(
      productId: productId,
      productName: productName,
      productCategoryName: productCategoryName,
      customers: customers.where((c) => c.items.isNotEmpty).toList(),
    );
  }
}

/// Overall summary block (across ALL matching rows, not just the current page).
/// Mirrors the `summary` object returned by get_preorder.php.
class PreOrderSummary {
  final int totalUsers;
  final int totalItems;
  final double totalQty;
  final int pendingCount;
  final int approvedCount;
  final int completedCount;
  final int
  readyCount; // NEW: server-computed count of customers with a fulfillable item
  final int otherCount;
  final int superAdminPendingCount; // super_admin_approval_pending_count

  const PreOrderSummary({
    required this.totalUsers,
    required this.totalItems,
    required this.totalQty,
    required this.pendingCount,
    required this.approvedCount,
    required this.completedCount,
    required this.readyCount,
    required this.otherCount,
    this.superAdminPendingCount = 0,
  });

  factory PreOrderSummary.fromJson(Map<String, dynamic> j) => PreOrderSummary(
    totalUsers: (j['total_users'] as num?)?.toInt() ?? 0,
    totalItems: (j['total_items'] as num?)?.toInt() ?? 0,
    totalQty: (j['total_qty'] as num?)?.toDouble() ?? 0,
    pendingCount: (j['pending_count'] as num?)?.toInt() ?? 0,
    approvedCount: (j['approved_count'] as num?)?.toInt() ?? 0,
    completedCount: (j['completed_count'] as num?)?.toInt() ?? 0,
    readyCount: (j['ready_count'] as num?)?.toInt() ?? 0,
    otherCount: (j['other_count'] as num?)?.toInt() ?? 0,
    superAdminPendingCount:
        (j['super_admin_approval_pending_count'] as num?)?.toInt() ?? 0,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN — "Preorders & Requirements"
// Tabbed shell: Requirement Analysis | PreOrders. The AppBar, colors, and
// refresh action are shared; each tab keeps its own filters/state.
// ─────────────────────────────────────────────────────────────────────────────
class PreOrdersListScreen extends StatefulWidget {
  final Map<String, dynamic>?
  employee; // used to stamp approved_by on approve calls

  const PreOrdersListScreen({super.key, this.employee});

  @override
  State<PreOrdersListScreen> createState() => _PreOrdersListScreenState();
}

class _PreOrdersListScreenState extends State<PreOrdersListScreen>
    with SingleTickerProviderStateMixin, PageAnalyticsMixin {
  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Operations';

  @override
  String getAnalyticsPageName() => 'Requirement Analysis & Preorders';

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);

  late final TabController _tabController;

  // Handed up by each tab body in initState so the shared refresh button
  // can reload whichever tab is currently active.
  VoidCallback? _requirementRefresh;
  VoidCallback? _preOrdersRefresh;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _onRefreshTap() {
    HapticFeedback.lightImpact();
    if (_tabController.index == 0) {
      _requirementRefresh?.call();
    } else {
      _preOrdersRefresh?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            Container(
              color: _white,
              child: TabBar(
                controller: _tabController,
                labelColor: _accent,
                unselectedLabelColor: _inkLight,
                indicatorColor: _accent,
                indicatorWeight: 2.5,
                labelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                tabs: const [
                  Tab(text: 'Requirement Analysis'),
                  Tab(text: 'PreOrders'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  RequirementAnalysisScreen(
                    embedded: true,
                    onRefreshReady: (fn) => _requirementRefresh = fn,
                    employee: widget.employee,
                  ),
                  _PreOrdersTabBody(
                    employee: widget.employee,
                    onRefreshReady: (fn) => _preOrdersRefresh = fn,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Shared AppBar ────────────────────────────────────────────────────────
  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_accent, _accentDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.event_note_rounded,
              color: _white,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Requirements & PreOrders',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _onRefreshTap,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.refresh_rounded,
                color: _accent,
                size: 17,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PREORDERS TAB BODY (formerly the standalone PreOrdersListScreen) —
// now hosted as the "PreOrders" tab inside PreOrdersListScreen above.
// ─────────────────────────────────────────────────────────────────────────────
class _PreOrdersTabBody extends StatefulWidget {
  final Map<String, dynamic>?
  employee; // used to stamp approved_by on approve calls
  final ValueChanged<VoidCallback>? onRefreshReady;

  const _PreOrdersTabBody({this.employee, this.onRefreshReady});

  @override
  State<_PreOrdersTabBody> createState() => _PreOrdersTabBodyState();
}

class _PreOrdersTabBodyState extends State<_PreOrdersTabBody> {
  final ApiService _apiService = ApiService();
  final TextEditingController _searchCtrl = TextEditingController();

  // ── Design tokens (matches Live Orders / dept shell) ───────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _ready = Color(0xFF22C55E);
  static const Color _readyDeep = Color(0xFF16A34A);
  static const Color _warningDeep = Color(0xFFD97706);

  // ── State ──────────────────────────────────────────────────────────────────
  List<PreOrderCustomerGroup> _groups = [];
  PreOrderSummary? _summary;
  bool _isLoading = true;
  String _errorMessage = '';

  // Default: last 7 days (today - 6 days .. today)
  DateTime _fromDate = DateTime.now().subtract(const Duration(days: 6));
  DateTime _toDate = DateTime.now();
  String _search = '';
  int _page = 1;
  final int _perPage = 20;
  int _totalUsers = 0;
  bool _hasNextPage = false;

  // Quick status filter — mirrors get_preorder.php's is_approved / is_order_completed
  // 'all' | 'pending' | 'approved' | 'completed' | 'super_admin' (raised, awaiting Super Admin approval)
  String _filterStatus = 'all';

  // Advanced modal filters (category / product / customer) — mirrors live_orders_list_screen.dart
  String _filterCategory = ''; // comma-separated product_category_ids
  String _filterProduct = ''; // comma-separated product_ids
  String _filterCustomer =
      ''; // comma-separated user_ids (only the first is sent — get_preorder.php takes a single exact user_id)

  // Dynamic filter lists (loaded when filter sheet opens)
  List<Map<String, dynamic>> _categoryList = [];
  List<Map<String, dynamic>> _productList = [];
  List<Map<String, dynamic>> _customerList = [];
  bool _filterDataLoading = false;

  String _fmtApi(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _fmtDisplay(DateTime d) {
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${d.day.toString().padLeft(2, '0')} ${m[d.month - 1]} ${d.year}';
  }

  int get _activeFilterCount {
    var n = 0;
    if (_search.isNotEmpty) n++;
    if (_filterStatus != 'all') n++;
    if (_filterCategory.isNotEmpty) n++;
    if (_filterProduct.isNotEmpty) n++;
    if (_filterCustomer.isNotEmpty) n++;
    return n;
  }

  // Customers with at least one fulfillable (stock + active price), not-yet-
  // completed item — i.e. "Ready to Order". Server-computed; comes straight
  // from summary.ready_count in the get_preorder.php response.

  // True when the logged-in employee is a Super Admin. The employee map comes
  // from login; we check the common role keys and compare case-insensitively
  // ("Super Admin", "super_admin", "superadmin", ...).
  bool get _isSuperAdmin {
    final e = widget.employee;
    if (e == null) return false;
    for (final k in const [
      'role',
      'role_name',
      'user_role',
      'designation',
      'employee_role',
      'user_type',
    ]) {
      final v = e[k]?.toString().toLowerCase().replaceAll(
        RegExp(r'[\s_-]'),
        '',
      );
      if (v != null && v.contains('superadmin')) return true;
    }
    final flag = e['is_super_admin'] ?? e['super_admin'];
    return flag == true || flag == 1 || flag == '1' || flag == 'true';
  }

  @override
  void initState() {
    super.initState();
    // Super Admin lands on the "Super Admin Pending" list with the last
    // summary card selected.
    if (_isSuperAdmin) _filterStatus = 'super_admin';
    _loadPreorders();
    widget.onRefreshReady?.call(() => _loadPreorders());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── API: load grouped preorders (redir.request = get_preorder) ────────────
  Future<void> _loadPreorders({bool resetPage = true}) async {
    if (!mounted) return;
    if (resetPage) _page = 1;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final vcon = <String, dynamic>{
        'page': _page,
        'per_page': _perPage,
        'date_from': _fmtApi(_fromDate),
        'date_to': _fmtApi(_toDate),
      };
      if (_search.isNotEmpty) vcon['search'] = _search;

      // Quick status filter → is_approved / is_order_completed (both are exact
      // filters supported directly by get_preorder.php)
      switch (_filterStatus) {
        case 'pending':
          vcon['is_approved'] = 0;
          break;
        case 'approved':
          vcon['is_approved'] = 1;
          vcon['is_order_completed'] = 0;
          break;
        case 'completed':
          vcon['is_order_completed'] = 1;
          break;
        case 'super_admin':
          // Items raised for approval that the Super Admin hasn't decided yet
          vcon['super_admin_pending'] = 1;
          break;
        case 'ready':
          // Fulfillability (stock + active price) is computed by
          // get_preorder.php per item; is_ready=1 asks the API to keep only
          // customers with at least one ready item, server-side.
          vcon['is_ready'] = 1;
          break;
      }

      if (_filterCategory.isNotEmpty) {
        final cats =
            _filterCategory.split(',').where((s) => s.isNotEmpty).toList();
        vcon['category_id'] = cats.length == 1 ? cats[0] : cats;
      }
      if (_filterProduct.isNotEmpty) {
        final prods =
            _filterProduct.split(',').where((s) => s.isNotEmpty).toList();
        vcon['product_id'] = prods.length == 1 ? prods[0] : prods;
      }
      if (_filterCustomer.isNotEmpty) {
        final custs =
            _filterCustomer.split(',').where((s) => s.isNotEmpty).toList();
        // get_preorder.php takes a single exact user_id -- same constraint
        // live_orders_list_screen.dart works around by only sending the first.
        if (custs.isNotEmpty) vcon['user_id'] = custs[0];
      }

      final res = await _apiService.callApi(
        requestTag: 'get_preorder',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        setState(() {
          _errorMessage = content['message']?.toString() ?? 'Failed to load';
          _isLoading = false;
        });
        return;
      }

      final rawUsers = content['users'] as List? ?? [];
      final rawSummary = content['summary'] as Map<String, dynamic>? ?? {};
      final pagination = content['pagination'] as Map<String, dynamic>? ?? {};

      var parsed =
          rawUsers
              .whereType<Map>()
              .map(
                (e) => PreOrderCustomerGroup.fromJson(
                  Map<String, dynamic>.from(e),
                ),
              )
              .toList();

      setState(() {
        _groups = resetPage ? parsed : [..._groups, ...parsed];
        _summary =
            rawSummary.isNotEmpty
                ? PreOrderSummary.fromJson(rawSummary)
                : _summary;
        _totalUsers =
            (pagination['total_users'] as num?)?.toInt() ?? _groups.length;
        _hasNextPage = pagination['has_next'] == true;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  // ── API: load dynamic filter data (category / product) ────────────────────
  // Mirrors live_orders_list_screen.dart's _loadFilterData for consistency.
  Future<void> _loadFilterData({VoidCallback? onUpdate}) async {
    if (_filterDataLoading) return;
    if (mounted) setState(() => _filterDataLoading = true);
    onUpdate?.call();

    await Future.wait([
      // ── Customers ──────────────────────────────────────────────────────────
      () async {
        try {
          final res = await _apiService.callApi(
            requestTag: 'user_dropdown_list',
            vcon: {'per_page': 200, 'is_active': 1},
            requireAuth: true,
          );
          final content = res['content'] as Map<String, dynamic>? ?? {};
          final raw =
              content['users'] ?? content['user_list'] ?? content['data'] ?? [];
          if (raw is List && mounted) {
            setState(() {
              _customerList =
                  raw
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList();
            });
            onUpdate?.call();
          }
        } catch (_) {}
      }(),

      // ── Product Categories ────────────────────────────────────────────────
      () async {
        try {
          final res = await _apiService.callApi(
            requestTag: 'get_product_category_list',
            vcon: {},
            requireAuth: true,
          );
          final content = res['content'] as Map<String, dynamic>? ?? {};
          final raw =
              content['product_category'] ??
              content['categories'] ??
              content['category_list'] ??
              content['data'] ??
              [];
          if (raw is List && mounted) {
            setState(() {
              _categoryList =
                  raw
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList();
            });
            onUpdate?.call();
          }
        } catch (_) {}
      }(),

      // ── Products ───────────────────────────────────────────────────────────
      () async {
        try {
          final catIds =
              _filterCategory.split(',').where((s) => s.isNotEmpty).toList();
          final vcon = <String, dynamic>{'per_page': 200};
          if (catIds.isNotEmpty) {
            vcon['product_category_id'] =
                catIds.length == 1 ? catIds[0] : catIds;
          }
          final res = await _apiService.callApi(
            requestTag: 'get_product_category',
            vcon: vcon,
            requireAuth: true,
          );
          final content = res['content'] as Map<String, dynamic>? ?? {};
          final raw =
              content['products'] ??
              content['product_list'] ??
              content['data'] ??
              [];
          if (raw is List && mounted) {
            setState(() {
              _productList =
                  raw
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList();
            });
            onUpdate?.call();
          }
        } catch (_) {}
      }(),
    ]);

    if (mounted) setState(() => _filterDataLoading = false);
    onUpdate?.call();
  }

  // Filters forwarded to get_preorder_details.php (same meaning as in the list).
  Map<String, dynamic> _detailFilters() {
    final f = <String, dynamic>{
      'date_from': _fmtApi(_fromDate),
      'date_to': _fmtApi(_toDate),
    };
    switch (_filterStatus) {
      case 'pending':
        f['is_approved'] = 0;
        break;
      case 'approved':
        f['is_approved'] = 1;
        f['is_order_completed'] = 0;
        break;
      case 'completed':
        f['is_order_completed'] = 1;
        break;
      case 'super_admin':
        f['super_admin_pending'] = 1;
        break;
    }
    return f;
  }

  void _openCustomer(PreOrderCustomerGroup group) {
    HapticFeedback.selectionClick();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => PreOrderCustomerDetailScreen(
              group: group,
              employee: widget.employee,
              // Same date range / status the list was opened with, so the item counts match
              detailFilters: _detailFilters(),
            ),
      ),
    ).then((_) => _loadPreorders());
  }

  // ── Date picker (calendar) ─────────────────────────────────────────────────
  Future<void> _pickDate(bool isFrom) async {
    HapticFeedback.lightImpact();
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _fromDate : _toDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(
                primary: _accent,
                onPrimary: _white,
                surface: _white,
                onSurface: _ink,
              ),
              dialogBackgroundColor: _white,
            ),
            child: child!,
          ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _fromDate = picked;
        if (_toDate.isBefore(_fromDate)) _toDate = _fromDate;
      } else {
        _toDate = picked;
        if (_fromDate.isAfter(_toDate)) _fromDate = _toDate;
      }
    });
    _loadPreorders();
  }

  // ── Date stepper (prev/next day arrows) ────────────────────────────────────
  void _stepDate(bool isFrom, bool forward) {
    HapticFeedback.selectionClick();
    setState(() {
      if (isFrom) {
        _fromDate =
            forward
                ? _fromDate.add(const Duration(days: 1))
                : _fromDate.subtract(const Duration(days: 1));
        if (_toDate.isBefore(_fromDate)) _toDate = _fromDate;
      } else {
        _toDate =
            forward
                ? _toDate.add(const Duration(days: 1))
                : _toDate.subtract(const Duration(days: 1));
        if (_fromDate.isAfter(_toDate)) _fromDate = _toDate;
      }
    });
    _loadPreorders();
  }

  // ── Quick filter from a summary card tap ───────────────────────────────────
  void _applyQuickStatusFilter(String status) {
    HapticFeedback.selectionClick();
    setState(() => _filterStatus = _filterStatus == status ? 'all' : status);
    _loadPreorders();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ADVANCED FILTER SHEET — CRM-style left categories + right options,
  // mirrors live_orders_list_screen.dart's _showAdvancedFilter.
  // ─────────────────────────────────────────────────────────────────────────
  void _showAdvancedFilter() {
    HapticFeedback.lightImpact();

    String tmpStatus = _filterStatus;
    Set<String> tmpCategory = Set.from(
      _filterCategory.split(',').where((s) => s.isNotEmpty),
    );
    Set<String> tmpProduct = Set.from(
      _filterProduct.split(',').where((s) => s.isNotEmpty),
    );
    Set<String> tmpCustomer = Set.from(
      _filterCustomer.split(',').where((s) => s.isNotEmpty),
    );
    String activeCategory = 'status';
    String searchQuery = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              if (!_filterDataLoading &&
                  _categoryList.isEmpty &&
                  _customerList.isEmpty) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _loadFilterData(
                    onUpdate: () {
                      if (ctx.mounted) setModal(() {});
                    },
                  );
                });
              }

              Widget radioListTile(
                String label,
                String val,
                String current,
                ValueChanged<String> onSelect,
              ) {
                final active = current == val;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelect(val);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: active ? const Color(0xFFEFF6FF) : _white,
                      border: Border(
                        bottom: const BorderSide(color: Color(0xFFF3F4F6)),
                        left: BorderSide(
                          color: active ? _accent : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  active ? FontWeight.w600 : FontWeight.w400,
                              color: active ? _accent : _ink,
                            ),
                          ),
                        ),
                        if (active)
                          Container(
                            width: 18,
                            height: 18,
                            decoration: const BoxDecoration(
                              color: _accent,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              color: _white,
                              size: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              Widget checkListTile(
                String label,
                String id,
                Set<String> selected,
                ValueChanged<Set<String>> onChanged,
              ) {
                final active = selected.contains(id);
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    final next = Set<String>.from(selected);
                    if (active)
                      next.remove(id);
                    else
                      next.add(id);
                    onChanged(next);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: active ? const Color(0xFFEFF6FF) : _white,
                      border: Border(
                        bottom: const BorderSide(color: Color(0xFFF3F4F6)),
                        left: BorderSide(
                          color: active ? _accent : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  active ? FontWeight.w600 : FontWeight.w400,
                              color: active ? _accent : _ink,
                            ),
                          ),
                        ),
                        if (active)
                          Container(
                            width: 18,
                            height: 18,
                            decoration: const BoxDecoration(
                              color: _accent,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              color: _white,
                              size: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              Widget searchBar(ValueChanged<String> onChanged) => Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: TextField(
                  onChanged: onChanged,
                  style: const TextStyle(fontSize: 13, color: _ink),
                  decoration: InputDecoration(
                    hintText: 'Search…',
                    hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: _inkLight,
                      size: 16,
                    ),
                    filled: true,
                    fillColor: _surface,
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _accent, width: 1.5),
                    ),
                  ),
                ),
              );

              Widget emptyFilterState(String msg) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    msg,
                    style: const TextStyle(fontSize: 13, color: _inkLight),
                  ),
                ),
              );

              int catCount(String cat) {
                switch (cat) {
                  case 'status':
                    return tmpStatus != 'all' ? 1 : 0;
                  case 'category':
                    return tmpCategory.length;
                  case 'product':
                    return tmpProduct.length;
                  case 'customer':
                    return tmpCustomer.length;
                  default:
                    return 0;
                }
              }

              Widget catButton(String cat, String label) {
                final isActive = activeCategory == cat;
                final count = catCount(cat);
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setModal(() {
                      activeCategory = cat;
                      searchQuery = '';
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: isActive ? _accent : Colors.transparent,
                      border: const Border(
                        bottom: BorderSide(color: Color(0xFFF3F4F6)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  isActive ? FontWeight.w700 : FontWeight.w500,
                              color: isActive ? _white : _ink,
                            ),
                          ),
                        ),
                        if (count > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isActive ? _white : _accent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: isActive ? _accent : _white,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              Widget buildRightPanel() {
                switch (activeCategory) {
                  case 'status':
                    return ListView(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: [
                        radioListTile(
                          'All',
                          'all',
                          tmpStatus,
                          (v) => setModal(() => tmpStatus = v),
                        ),
                        radioListTile(
                          'Pending',
                          'pending',
                          tmpStatus,
                          (v) => setModal(() => tmpStatus = v),
                        ),
                        radioListTile(
                          'Approved',
                          'approved',
                          tmpStatus,
                          (v) => setModal(() => tmpStatus = v),
                        ),
                        radioListTile(
                          'Completed',
                          'completed',
                          tmpStatus,
                          (v) => setModal(() => tmpStatus = v),
                        ),
                        radioListTile(
                          'Pending Super Admin Approval',
                          'super_admin',
                          tmpStatus,
                          (v) => setModal(() => tmpStatus = v),
                        ),
                      ],
                    );

                  case 'customer':
                    final filteredCusts =
                        _customerList
                            .where(
                              (c) =>
                                  searchQuery.isEmpty ||
                                  (c['first_name'] ?? c['user_name'] ?? '')
                                      .toString()
                                      .toLowerCase()
                                      .contains(searchQuery.toLowerCase()) ||
                                  (c['mobile_number'] ?? '')
                                      .toString()
                                      .contains(searchQuery),
                            )
                            .toList();
                    return Column(
                      children: [
                        searchBar((v) => setModal(() => searchQuery = v)),
                        Expanded(
                          child:
                              _filterDataLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(
                                      color: _accent,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : filteredCusts.isEmpty
                                  ? emptyFilterState('No customers found')
                                  : ListView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    children:
                                        filteredCusts.map((c) {
                                          final id =
                                              c['user_id']?.toString() ?? '';
                                          final name =
                                              c['first_name']?.toString() ??
                                              c['user_name']?.toString() ??
                                              '';
                                          return checkListTile(
                                            name,
                                            id,
                                            tmpCustomer,
                                            (next) => setModal(
                                              () => tmpCustomer = next,
                                            ),
                                          );
                                        }).toList(),
                                  ),
                        ),
                      ],
                    );

                  case 'category':
                    final filtered =
                        _categoryList
                            .where(
                              (c) =>
                                  searchQuery.isEmpty ||
                                  (c['category_name'] ?? c['name'] ?? '')
                                      .toString()
                                      .toLowerCase()
                                      .contains(searchQuery.toLowerCase()),
                            )
                            .toList();
                    return Column(
                      children: [
                        searchBar((v) => setModal(() => searchQuery = v)),
                        Expanded(
                          child:
                              _filterDataLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(
                                      color: _accent,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : filtered.isEmpty
                                  ? emptyFilterState('No categories found')
                                  : ListView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    children:
                                        filtered.map((c) {
                                          final id =
                                              (c['category_id'] ?? c['id'])
                                                  ?.toString() ??
                                              '';
                                          final name =
                                              (c['category_name'] ?? c['name'])
                                                  ?.toString() ??
                                              '';
                                          return checkListTile(
                                            name,
                                            id,
                                            tmpCategory,
                                            (next) => setModal(
                                              () => tmpCategory = next,
                                            ),
                                          );
                                        }).toList(),
                                  ),
                        ),
                      ],
                    );

                  case 'product':
                    final filtered =
                        _productList
                            .where(
                              (p) =>
                                  searchQuery.isEmpty ||
                                  (p['product_name'] ?? p['name'] ?? '')
                                      .toString()
                                      .toLowerCase()
                                      .contains(searchQuery.toLowerCase()),
                            )
                            .toList();
                    return Column(
                      children: [
                        searchBar((v) => setModal(() => searchQuery = v)),
                        Expanded(
                          child:
                              _filterDataLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(
                                      color: _accent,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : filtered.isEmpty
                                  ? emptyFilterState('No products found')
                                  : ListView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    children:
                                        filtered.map((p) {
                                          final id =
                                              (p['product_id'] ?? p['id'])
                                                  ?.toString() ??
                                              '';
                                          final name =
                                              (p['product_name'] ?? p['name'])
                                                  ?.toString() ??
                                              '';
                                          return checkListTile(
                                            name,
                                            id,
                                            tmpProduct,
                                            (next) => setModal(
                                              () => tmpProduct = next,
                                            ),
                                          );
                                        }).toList(),
                                  ),
                        ),
                      ],
                    );

                  default:
                    return const SizedBox.shrink();
                }
              }

              final totalActive =
                  (tmpStatus != 'all' ? 1 : 0) +
                  tmpCategory.length +
                  tmpProduct.length +
                  tmpCustomer.length;

              return DraggableScrollableSheet(
                initialChildSize: 0.75,
                minChildSize: 0.5,
                maxChildSize: 0.92,
                expand: false,
                builder:
                    (_, scrollCtrl) => Container(
                      decoration: const BoxDecoration(
                        color: _white,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(20),
                        ),
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                            child: Row(
                              children: [
                                const Text(
                                  'Filters',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                  ),
                                ),
                                const Spacer(),
                                GestureDetector(
                                  onTap: () => Navigator.pop(ctx),
                                  child: const Icon(
                                    Icons.close_rounded,
                                    color: _inkLight,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1, color: _border),
                          Expanded(
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 128,
                                  child: ListView(
                                    children: [
                                      catButton('status', 'Status'),
                                      catButton('customer', 'Customer'),
                                      catButton('category', 'Category'),
                                      catButton('product', 'Product'),
                                    ],
                                  ),
                                ),
                                Container(width: 1, color: _border),
                                Expanded(child: buildRightPanel()),
                              ],
                            ),
                          ),
                          Container(
                            padding: EdgeInsets.fromLTRB(
                              16,
                              12,
                              16,
                              MediaQuery.of(ctx).padding.bottom + 12,
                            ),
                            decoration: const BoxDecoration(
                              border: Border(top: BorderSide(color: _border)),
                            ),
                            child: Row(
                              children: [
                                TextButton(
                                  onPressed: () {
                                    setModal(() {
                                      tmpStatus = 'all';
                                      tmpCategory.clear();
                                      tmpProduct.clear();
                                      tmpCustomer.clear();
                                    });
                                  },
                                  child: const Text(
                                    'Clear all',
                                    style: TextStyle(
                                      color: _inkLight,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _filterStatus = tmpStatus;
                                      _filterCategory = tmpCategory.join(',');
                                      _filterProduct = tmpProduct.join(',');
                                      _filterCustomer = tmpCustomer.join(',');
                                    });
                                    Navigator.pop(ctx);
                                    _loadPreorders();
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 24,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [_accent, _accentDeep],
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.check_rounded,
                                          color: _white,
                                          size: 14,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          totalActive > 0
                                              ? 'Apply ($totalActive)'
                                              : 'Apply Filters',
                                          style: const TextStyle(
                                            color: _white,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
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
            },
          ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Container(
      color: _surface,
      child: Column(
        children: [
          _buildFilterBar(),
          Expanded(
            child:
                _isLoading
                    ? _buildShimmer()
                    : _errorMessage.isNotEmpty
                    ? _buildError()
                    : _groups.isEmpty
                    ? Column(
                      children: [
                        _buildStatsStrip(),
                        Expanded(child: _buildEmpty()),
                      ],
                    )
                    : _buildBody(),
          ),
        ],
      ),
    );
  }

  // ── Filter bar: date range + search + advanced filter (matches Requirement Analysis) ───
  Widget _buildFilterBar() {
    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _datePicker(
                  _fromDate,
                  () => _pickDate(true),
                  isFrom: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _datePicker(
                  _toDate,
                  () => _pickDate(false),
                  isFrom: false,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  style: const TextStyle(fontSize: 13, color: _ink),
                  decoration: InputDecoration(
                    hintText: 'Search by name, user ID, product…',
                    hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: _inkLight,
                      size: 18,
                    ),
                    suffixIcon:
                        _search.isNotEmpty
                            ? IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: _inkLight,
                              ),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _search = '');
                                _loadPreorders();
                              },
                            )
                            : null,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _accent),
                    ),
                    filled: true,
                    fillColor: _white,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  onChanged: (v) => setState(() => _search = v),
                  onSubmitted: (_) => _loadPreorders(),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _showAdvancedFilter,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _activeFilterCount > 0 ? _accent : _white,
                    border: Border.all(
                      color: _activeFilterCount > 0 ? _accent : _border,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        color: _activeFilterCount > 0 ? _white : _inkLight,
                        size: 18,
                      ),
                      if (_activeFilterCount > 0)
                        Positioned(
                          right: 4,
                          top: 4,
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: const BoxDecoration(
                              color: _white,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '$_activeFilterCount',
                                style: const TextStyle(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w800,
                                  color: _accent,
                                ),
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
        ],
      ),
    );
  }

  // Date picker chip — calendar icon + date value only, no "From"/"To" label.
  Widget _datePicker(
    DateTime date,
    VoidCallback onTap, {
    required bool isFrom,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () => _stepDate(isFrom, false),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              child: const Icon(
                Icons.chevron_left_rounded,
                size: 18,
                color: _accent,
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: onTap,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    size: 12,
                    color: _accent,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      _fmtDisplay(date),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: _ink,
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          GestureDetector(
            onTap: () => _stepDate(isFrom, true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              child: const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: _accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Summary / stats strip (Total Items, Pending, Approved, Ready, Super Admin Pending) ─────────
  // Tapping a card quick-filters the list by that status (tap again to clear).
  Widget _buildStatsStrip() {
    if (_summary == null) return const SizedBox.shrink();
    final s = _summary!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _summaryCard(
              'Total Items',
              s.totalItems,
              null,
              Icons.inventory_2_rounded,
            ),
            const SizedBox(width: 8),
            _summaryCard(
              'Pending',
              s.pendingCount,
              'pending',
              Icons.hourglass_top_rounded,
            ),
            const SizedBox(width: 8),
            _summaryCard(
              'Approved',
              s.approvedCount,
              'approved',
              Icons.thumb_up_rounded,
            ),
            const SizedBox(width: 8),
            // "Ready" card — server-computed count of customers with a
            // fulfillable item waiting to be placed (summary.ready_count).
            _summaryCard(
              'Ready',
              s.readyCount,
              'ready',
              Icons.bolt_rounded,
              gradientColors: const [_ready, _readyDeep],
            ),
            const SizedBox(width: 8),
            // 5th card — items raised and still awaiting Super Admin approval
            // (summary.super_admin_approval_pending_count).
            _summaryCard(
              'Super Admin Pending',
              s.superAdminPendingCount,
              'super_admin',
              Icons.admin_panel_settings_rounded,
              gradientColors: const [_warning, _warningDeep],
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryCard(
    String label,
    int count,
    String? statusKey,
    IconData icon, {
    List<Color>? gradientColors,
  }) {
    final active = statusKey != null && _filterStatus == statusKey;
    final colors = gradientColors ?? const [_accent, _accentDeep];
    return Expanded(
      child: GestureDetector(
        onTap:
            statusKey == null ? null : () => _applyQuickStatusFilter(statusKey),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: active ? colors.reversed.toList() : colors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(10),
            border: active ? Border.all(color: _white, width: 1.5) : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: _white),
              const SizedBox(height: 4),
              Text(
                '$count',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  color: _white,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Body ───────────────────────────────────────────────────────────────────
  Widget _buildBody() {
    return Column(
      children: [
        _buildStatsStrip(),
        Expanded(
          child: RefreshIndicator(
            color: _accent,
            onRefresh: _loadPreorders,
            child: ListView.separated(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              itemCount: _groups.length + (_hasNextPage ? 1 : 0),
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (ctx, i) {
                if (i == _groups.length) return _buildLoadMore();
                final group = _groups[i];
                return _PreOrderCustomerCard(
                  group: group,
                  onTap: () => _openCustomer(group),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoadMore() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: GestureDetector(
        onTap: () {
          setState(() => _page++);
          _loadPreorders(resetPage: false);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: _accentSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _accent.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.expand_more_rounded,
                color: _accentDeep,
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                'Load more (${_totalUsers - _groups.length} remaining)',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _accentDeep,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder:
          (_, __) => Container(
            height: 110,
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _border),
            ),
          ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _danger.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 36,
                color: _danger,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Could not load pre-orders',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: _loadPreorders,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_accent, _accentDeep],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, color: _white, size: 16),
                    SizedBox(width: 6),
                    Text(
                      'Retry',
                      style: TextStyle(
                        color: _white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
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
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: _accentSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.event_busy_rounded,
              color: _accentDeep,
              size: 36,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'No pre-orders found',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${_fmtDisplay(_fromDate)} – ${_fmtDisplay(_toDate)}',
            style: const TextStyle(fontSize: 13, color: _inkLight),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CUSTOMER CARD
// ─────────────────────────────────────────────────────────────────────────────
class _PreOrderCustomerCard extends StatelessWidget {
  final PreOrderCustomerGroup group;
  final VoidCallback onTap;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _ready = Color(0xFF22C55E);

  const _PreOrderCustomerCard({required this.group, required this.onTap});

  /// Last 8 characters of the user_id (e.g. "TFMU_00003228" → "00003228")
  static String _shortId(String id) =>
      id.length > 8 ? id.substring(id.length - 8) : id;

  /// "YYYY-MM-DD" or "YYYY-MM-DD HH:mm:ss" → "DD MMM YYYY" (e.g. "11 Jul 2026")
  static String _fmtDDMMYYYY(String raw) {
    if (raw.isEmpty) return raw;
    try {
      const months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      final datePart = raw.trim().split(' ').first;
      final parts = datePart.split('-');
      if (parts.length != 3) return raw;
      final month = int.tryParse(parts[1]);
      if (month == null || month < 1 || month > 12) return raw;
      return '${parts[2]} ${months[month - 1]} ${parts[0]}';
    } catch (_) {
      return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = group.pendingCount;
    // Items that have moved past "pending" (approved + completed) vs total items
    final doneCount = group.itemsCount - pending;
    final allDone = doneCount >= group.itemsCount && group.itemsCount > 0;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _border),
          boxShadow: [
            BoxShadow(
              color: _accent.withOpacity(0.06),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Row 1: avatar | user name (own row) + user_id (own row) | status badge ──
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _accent.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    group.userName.trim().isNotEmpty
                        ? group.userName.trim()[0].toUpperCase()
                        : '?',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _accent,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // user name — its own row
                      Text(
                        group.userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      // user_id — its own row (last 8 digits only)
                      Text(
                        _shortId(group.userId),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: _inkLight,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Super Admin approval pending count (sand clock + count only).
                        // Always shown; muted when there are 0 pending items.
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color:
                                group.superAdminPendingCount > 0
                                    ? _accentDeep.withOpacity(0.12)
                                    : _inkLight.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.hourglass_top_rounded,
                                size: 11,
                                color:
                                    group.superAdminPendingCount > 0
                                        ? _accentDeep
                                        : _inkLight,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${group.superAdminPendingCount}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color:
                                      group.superAdminPendingCount > 0
                                          ? _accentDeep
                                          : _inkLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color:
                                allDone
                                    ? _success.withOpacity(0.12)
                                    : _warning.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                size: 11,
                                color: allDone ? _success : _warning,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '$doneCount/${group.itemsCount}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: allDone ? _success : _warning,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    // "Ready" tag -- shown when at least one item has stock
                    // + an active price and is waiting to be placed.
                    if (group.hasReadyItems) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _ready.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.bolt_rounded, size: 11, color: _ready),
                            SizedBox(width: 3),
                            Text(
                              'Ready',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _ready,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),

            const SizedBox(height: 6),
            Container(height: 1, color: _border),
            const SizedBox(height: 6),

            // ── Row 2: mobile number (tap → call) | first order placed date ──
            if (group.mobileNumber.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () async {
                        final uri = Uri(
                          scheme: 'tel',
                          path: group.mobileNumber,
                        );
                        if (await canLaunchUrl(uri)) launchUrl(uri);
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.call_rounded,
                            size: 13,
                            color: _accent,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            group.mobileNumber,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    if (group.firstOrderPlacedDate.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.access_time_rounded,
                            size: 11,
                            color: _inkLight,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            _fmtDDMMYYYY(group.firstOrderPlacedDate),
                            style: const TextStyle(
                              fontSize: 11,
                              color: _inkLight,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),

            // ── Row 3: address (tap → navigate to map) ─────────────────────
            if (group.fullAddress.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: GestureDetector(
                  onTap:
                      group.latLong.isNotEmpty
                          ? () async {
                            final parts = group.latLong.split(',');
                            final lat = parts.isNotEmpty ? parts[0].trim() : '';
                            final lng = parts.length > 1 ? parts[1].trim() : '';
                            final nativeUri = Uri.parse(
                              'geo:$lat,$lng?q=$lat,$lng',
                            );
                            final webUri = Uri.parse(
                              'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
                            );
                            try {
                              await launchUrl(
                                nativeUri,
                                mode: LaunchMode.externalApplication,
                              );
                            } catch (_) {
                              await launchUrl(
                                webUri,
                                mode: LaunchMode.externalApplication,
                              );
                            }
                          }
                          : null,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.location_on_rounded,
                        size: 13,
                        color:
                            group.latLong.isNotEmpty
                                ? const Color(0xFF34A853)
                                : _inkLight,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          group.fullAddress,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: _inkLight,
                            fontWeight:
                                group.latLong.isNotEmpty
                                    ? FontWeight.w500
                                    : FontWeight.w400,
                          ),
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
  }
}
