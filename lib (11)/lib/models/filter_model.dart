// lib/models/filter_model.dart
import 'dart:convert';

class FilterState {
  String userType;
  String teamId;
  String milkBuyerType;
  String categoryId;
  String productId;
  String clusterId;
  String customerGroup;
  String minTotalPurchase;
  String maxTotalPurchase;
  String minArpu;
  String maxArpu;
  String minAov;
  String maxAov;
  String minOrderCount;
  String maxOrderCount;
  String daysSincePurchase;
  String orderPattern;
  bool comboBuyers;
  bool appOrdersOnly;
  String categoryBought;
  String categoryNotBought;

  FilterState({
    this.userType = 'app_installed',
    this.teamId = '',
    this.milkBuyerType = '',
    this.categoryId = '',
    this.productId = '',
    this.clusterId = '',
    this.customerGroup = '',
    this.minTotalPurchase = '',
    this.maxTotalPurchase = '',
    this.minArpu = '',
    this.maxArpu = '',
    this.minAov = '',
    this.maxAov = '',
    this.minOrderCount = '',
    this.maxOrderCount = '',
    this.daysSincePurchase = '',
    this.orderPattern = '',
    this.comboBuyers = false,
    this.appOrdersOnly = false,
    this.categoryBought = '',
    this.categoryNotBought = '',
  });

  Map<String, dynamic> toJson() => {
    'user_type': userType != 'all' ? userType : null,
    'team_id': teamId.isEmpty ? null : teamId,
    'milk_buyer_type': milkBuyerType.isEmpty ? null : milkBuyerType,
    'category_id': categoryId.isEmpty ? null : categoryId,
    'product_id': productId.isEmpty ? null : productId,
    'cluster_id': clusterId.isEmpty ? null : clusterId,
    'customer_group': customerGroup.isEmpty ? null : customerGroup,
    'min_total_purchase': minTotalPurchase.isEmpty ? null : minTotalPurchase,
    'max_total_purchase': maxTotalPurchase.isEmpty ? null : maxTotalPurchase,
    'min_arpu': minArpu.isEmpty ? null : minArpu,
    'max_arpu': maxArpu.isEmpty ? null : maxArpu,
    'min_aov': minAov.isEmpty ? null : minAov,
    'max_aov': maxAov.isEmpty ? null : maxAov,
    'min_order_count': minOrderCount.isEmpty ? null : minOrderCount,
    'max_order_count': maxOrderCount.isEmpty ? null : maxOrderCount,
    'days_since_purchase': daysSincePurchase.isEmpty ? null : daysSincePurchase,
    'order_pattern': orderPattern.isEmpty ? null : orderPattern,
    'combo_buyers': comboBuyers ? 1 : null,
    'app_orders_only': appOrdersOnly ? 1 : null,
    'category_bought': categoryBought.isEmpty ? null : categoryBought,
    'category_not_bought': categoryNotBought.isEmpty ? null : categoryNotBought,
  };

  int get activeFilterCount {
    int count = 0;
    if (userType != 'all' && userType.isNotEmpty) count++;
    if (teamId.isNotEmpty) count++;
    if (milkBuyerType.isNotEmpty) count++;
    if (categoryId.isNotEmpty) count++;
    if (productId.isNotEmpty) count++;
    if (clusterId.isNotEmpty) count++;
    if (customerGroup.isNotEmpty) count++;
    if (minTotalPurchase.isNotEmpty || maxTotalPurchase.isNotEmpty) count++;
    if (minArpu.isNotEmpty || maxArpu.isNotEmpty) count++;
    if (minAov.isNotEmpty || maxAov.isNotEmpty) count++;
    if (minOrderCount.isNotEmpty || maxOrderCount.isNotEmpty) count++;
    if (daysSincePurchase.isNotEmpty) count++;
    if (orderPattern.isNotEmpty) count++;
    if (comboBuyers) count++;
    if (appOrdersOnly) count++;
    if (categoryBought.isNotEmpty) count++;
    if (categoryNotBought.isNotEmpty) count++;
    return count;
  }
}

class SavedFilter {
  final String id;
  final String name;
  final Map<String, dynamic> filterData;
  final String? createdAt;

  SavedFilter({
    required this.id,
    required this.name,
    required this.filterData,
    this.createdAt,
  });

  factory SavedFilter.fromJson(Map<String, dynamic> json) {
    dynamic filterData = json['filter_data'];
    if (filterData is String) {
      try {
        filterData = Map<String, dynamic>.from(jsonDecode(filterData));
      } catch (e) {
        filterData = {};
      }
    }

    return SavedFilter(
      id: json['id']?.toString() ?? '',
      name: json['filter_name'] ?? '',
      filterData:
          filterData is Map ? Map<String, dynamic>.from(filterData) : {},
      createdAt: json['created_at_formatted'],
    );
  }
}
