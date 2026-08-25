// lib/models/customer_model.dart
class Customer {
  final String userId;
  final String username;
  final String mobileNumber;
  final bool isAppInstalled;
  final String? clusterName;
  final String? teamName;
  final int? customerGroup;
  final bool isActive;
  final int orderCount;
  final double totalSpend;
  final double avgOrderValue;
  final String? lastPurchaseDate;
  final int daysSinceLastPurchase;
  final double lastMonthSales;
  final double last90DaysSales;
  final int last90DaysCount;
  final double dailyUsage;
  final double closingBalance;
  final String? subscriptionType;
  final String? userType;
  bool selected;

  Customer({
    required this.userId,
    required this.username,
    required this.mobileNumber,
    required this.isAppInstalled,
    this.clusterName,
    this.teamName,
    this.customerGroup,
    required this.isActive,
    required this.orderCount,
    required this.totalSpend,
    required this.avgOrderValue,
    this.lastPurchaseDate,
    required this.daysSinceLastPurchase,
    required this.lastMonthSales,
    required this.last90DaysSales,
    required this.last90DaysCount,
    required this.dailyUsage,
    required this.closingBalance,
    this.subscriptionType,
    this.userType,
    this.selected = false,
  });

  factory Customer.fromJson(Map<String, dynamic> json) {
    return Customer(
      userId: json['user_id']?.toString() ?? '',
      username: json['username'] ?? '',
      mobileNumber: json['mobile_number'] ?? '',
      isAppInstalled:
          json['is_app_installed'] == 1 || json['is_app_installed'] == true,
      clusterName: json['cluster_name'],
      teamName: json['team_name'],
      customerGroup: json['customer_group'],
      isActive: json['is_active'] == 1 || json['is_active'] == true,
      orderCount: json['order_count'] ?? 0,
      totalSpend: (json['total_spend'] ?? 0).toDouble(),
      avgOrderValue: (json['avg_order_value'] ?? 0).toDouble(),
      lastPurchaseDate: json['last_purchase_date'],
      daysSinceLastPurchase: json['days_since_last_purchase'] ?? 0,
      lastMonthSales: (json['last_month_sales'] ?? 0).toDouble(),
      last90DaysSales: (json['last_90_days_sales'] ?? 0).toDouble(),
      last90DaysCount: json['last_90_days_count'] ?? 0,
      dailyUsage: (json['daily_usage'] ?? 0).toDouble(),
      closingBalance: (json['closing_balance'] ?? 0).toDouble(),
      subscriptionType: json['subscription_type'],
      userType: json['user_type'],
    );
  }

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'username': username,
    'mobile_number': mobileNumber,
    'is_app_installed': isAppInstalled,
    'cluster_name': clusterName,
    'team_name': teamName,
    'customer_group': customerGroup,
    'is_active': isActive,
    'order_count': orderCount,
    'total_spend': totalSpend,
    'avg_order_value': avgOrderValue,
    'last_purchase_date': lastPurchaseDate,
    'days_since_last_purchase': daysSinceLastPurchase,
    'last_month_sales': lastMonthSales,
    'last_90_days_sales': last90DaysSales,
    'last_90_days_count': last90DaysCount,
    'daily_usage': dailyUsage,
    'closing_balance': closingBalance,
    'subscription_type': subscriptionType,
    'user_type': userType,
  };
}

class CustomerResponse {
  final List<Customer> customers;
  final int currentPage;
  final int totalPages;
  final int totalRecords;

  CustomerResponse({
    required this.customers,
    required this.currentPage,
    required this.totalPages,
    required this.totalRecords,
  });

  factory CustomerResponse.fromJson(Map<String, dynamic> json) {
    final List<dynamic> data = json['data'] ?? [];
    final pagination = json['pagination'] ?? {};

    return CustomerResponse(
      customers: data.map((item) => Customer.fromJson(item)).toList(),
      currentPage: pagination['current_page'] ?? 1,
      totalPages: pagination['total_pages'] ?? 1,
      totalRecords: pagination['total_records'] ?? 0,
    );
  }
}
