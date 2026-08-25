// lib/models/catalog_models.dart
class Category {
  final String id;
  final String name;

  Category({required this.id, required this.name});

  factory Category.fromJson(Map<String, dynamic> json) => Category(
    id: json['category_id']?.toString() ?? '',
    name: json['category_name'] ?? '',
  );
}

class Product {
  final String spuId;
  final String productId;
  final String name;
  final String? unit;
  final String? price;
  final String? categoryId;

  Product({
    required this.spuId,
    required this.productId,
    required this.name,
    this.unit,
    this.price,
    this.categoryId,
  });

  factory Product.fromJson(Map<String, dynamic> json) => Product(
    spuId: json['spu_id']?.toString() ?? '',
    productId: json['product_id']?.toString() ?? '',
    name: json['product_name'] ?? '',
    unit: json['unit']?.toString(),
    price: json['pmn_price']?.toString(),
    categoryId: json['category_id']?.toString(),
  );
}

class OfferProduct {
  final String offerId;
  final String productId;
  final String name;
  final String? unit;
  final String? offerPrice;
  final String? mrpPrice;
  final String? discountPrice;
  final String? discountPercentage;
  final String? categoryId;

  OfferProduct({
    required this.offerId,
    required this.productId,
    required this.name,
    this.unit,
    this.offerPrice,
    this.mrpPrice,
    this.discountPrice,
    this.discountPercentage,
    this.categoryId,
  });

  factory OfferProduct.fromJson(Map<String, dynamic> json) => OfferProduct(
    offerId: json['offer_id']?.toString() ?? '',
    productId: json['product_id']?.toString() ?? '',
    name:
        json['display_name']?.toString() ??
        json['product_name']?.toString() ??
        '',
    unit: json['unit']?.toString(),
    offerPrice: json['offer_price']?.toString(),
    mrpPrice: json['mrp_price']?.toString(),
    discountPrice: json['discount_price']?.toString(),
    discountPercentage: json['discount_percentage']?.toString(),
    categoryId: json['category_id']?.toString(),
  );
}

class Team {
  final String id;
  final String name;

  Team({required this.id, required this.name});

  factory Team.fromJson(Map<String, dynamic> json) => Team(
    id: json['team_id']?.toString() ?? '',
    name: json['team_name'] ?? '',
  );
}

class Cluster {
  final String id;
  final String name;

  Cluster({required this.id, required this.name});

  factory Cluster.fromJson(Map<String, dynamic> json) =>
      Cluster(id: json['id']?.toString() ?? '', name: json['name'] ?? '');
}
