// lib/models/notification_model.dart
import 'customer_model.dart';

class NotificationData {
  final String title;
  final String content;
  final String? imageName;
  final List<Customer> customers;
  final String? spuId;
  final String? productId;
  final String? productName;
  final String? unit;
  final String? price;
  final String? shelfLife;
  final String? availableDays;
  final String? totalSlots;
  final String? spuDate;
  final String? offerId;
  final String? offerMrpPrice;
  final String? discountPrice;
  final String? discountPercentage;
  final String? offerDate;

  NotificationData({
    required this.title,
    required this.content,
    this.imageName,
    required this.customers,
    this.spuId,
    this.productId,
    this.productName,
    this.unit,
    this.price,
    this.shelfLife,
    this.availableDays,
    this.totalSlots,
    this.spuDate,
    this.offerId,
    this.offerMrpPrice,
    this.discountPrice,
    this.discountPercentage,
    this.offerDate,
  });

  Map<String, dynamic> toJson() => {
    'date': DateTime.now().toIso8601String().split('T')[0],
    'category_type': 'all',
    'frequency_type': 'all',
    'user_id': customers.map((c) => c.userId).toList(),
    'user_name': customers.map((c) => c.username).toList(),
    'title': title,
    'content': content,
    'image': imageName,
    'spu_id': spuId ?? '',
    'product_id': productId ?? '',
    'product_name': productName ?? '',
    'unit': unit ?? '',
    'price': price ?? '',
    'shelf_life': shelfLife ?? '',
    'available_days': availableDays ?? '',
    'total_slots': totalSlots ?? '',
    'spu_date': spuDate ?? '',
    'offer_id': offerId ?? '',
    'offer_mrp_price': offerMrpPrice ?? '',
    'discount_price': discountPrice ?? '',
    'discount_percentage': discountPercentage ?? '',
    'offer_date': offerDate ?? '',
  };
}
