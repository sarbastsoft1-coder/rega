/// Representation of a vendor item matching the exact design in the screenshot
class VendorItem {
  final int id;
  final int categoryId;
  final String name;
  final String subtitle;
  final String cuisine;
  final String city;
  final String address;
  final String phone;
  final int todayOrders;
  final String status; // 'active' (چالاک) | 'under_review' (پێداچوونەوە)
  final String imageUrl;
  final int deliveryFee;
  final double rating;
  final double lat;
  final double lng;
  final int? serviceCityId;
  final int? neighborhoodId;

  VendorItem({
    required this.id,
    this.categoryId = 0,
    required this.name,
    this.subtitle = '',
    required this.cuisine,
    required this.city,
    this.address = '',
    required this.phone,
    required this.todayOrders,
    required this.status,
    required this.imageUrl,
    this.deliveryFee = 1500,
    this.rating = 9.6,
    this.lat = 34.6836,
    this.lng = 45.3189,
    this.serviceCityId,
    this.neighborhoodId,
  });

  VendorItem copyWith({
    int? id,
    int? categoryId,
    String? name,
    String? subtitle,
    String? cuisine,
    String? city,
    String? address,
    String? phone,
    int? todayOrders,
    String? status,
    String? imageUrl,
    int? deliveryFee,
    double? rating,
    double? lat,
    double? lng,
    int? serviceCityId,
    int? neighborhoodId,
  }) {
    return VendorItem(
      id: id ?? this.id,
      categoryId: categoryId ?? this.categoryId,
      name: name ?? this.name,
      subtitle: subtitle ?? this.subtitle,
      cuisine: cuisine ?? this.cuisine,
      city: city ?? this.city,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      todayOrders: todayOrders ?? this.todayOrders,
      status: status ?? this.status,
      imageUrl: imageUrl ?? this.imageUrl,
      deliveryFee: deliveryFee ?? this.deliveryFee,
      rating: rating ?? this.rating,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      serviceCityId: serviceCityId ?? this.serviceCityId,
      neighborhoodId: neighborhoodId ?? this.neighborhoodId,
    );
  }
}
