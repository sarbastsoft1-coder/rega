import 'package:latlong2/latlong.dart';

class DriverDocItem {
  final int? id;
  final String docType;
  final String documentNumber;
  final String? fileUrl;
  final String status;

  const DriverDocItem({
    this.id,
    required this.docType,
    this.documentNumber = '',
    this.fileUrl,
    this.status = 'pending',
  });

  DriverDocItem copyWith({
    int? id,
    String? docType,
    String? documentNumber,
    String? fileUrl,
    String? status,
    bool clearFileUrl = false,
  }) {
    return DriverDocItem(
      id: id ?? this.id,
      docType: docType ?? this.docType,
      documentNumber: documentNumber ?? this.documentNumber,
      fileUrl: clearFileUrl ? null : (fileUrl ?? this.fileUrl),
      status: status ?? this.status,
    );
  }
}
/// Representation of a courier matching the exact design in the screenshot
class CourierItem {
  final int id;
  final String name;
  final String phone;
  final String city;
  final String status; // 'active' (چالاک), 'on_the_way' (لە دلیڤەری), 'offline' (ناچالاک)
  final int todayOrders;
  final String avatarUrl;
  final String motorType;
  final String plateNumber;
  final LatLng location;
  final bool isVerified;
  final bool isVehicleVerified;
  final String motorColor;
  final String modelYear;
  final String bloodType;
  final String homePhone;
  final String infoCardNumber;
  final num cashCollected;
  final num walletBalance;
  final String language;
  final bool isAccountActive;
  final List<DriverDocItem> documents;

  CourierItem({
    required this.id,
    required this.name,
    required this.phone,
    required this.city,
    required this.status,
    required this.todayOrders,
    required this.avatarUrl,
    required this.motorType,
    required this.plateNumber,
    required this.location,
    this.isVerified = true,
    this.isVehicleVerified = true,
    this.motorColor = 'ڕەش و سەوز',
    this.modelYear = '2024',
    this.bloodType = '',
    this.homePhone = '',
    this.infoCardNumber = '',
    this.cashCollected = 0,
    this.walletBalance = 0,
    this.language = 'ku',
    this.isAccountActive = true,
    this.documents = const [],
  });

  CourierItem copyWith({
    int? id,
    String? name,
    String? phone,
    String? city,
    String? status,
    int? todayOrders,
    String? avatarUrl,
    String? motorType,
    String? plateNumber,
    LatLng? location,
    bool? isVerified,
    bool? isVehicleVerified,
    String? motorColor,
    String? modelYear,
    String? bloodType,
    String? homePhone,
    String? infoCardNumber,
    num? cashCollected,
    num? walletBalance,
    String? language,
    bool? isAccountActive,
    List<DriverDocItem>? documents,
  }) {
    return CourierItem(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      city: city ?? this.city,
      status: status ?? this.status,
      todayOrders: todayOrders ?? this.todayOrders,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      motorType: motorType ?? this.motorType,
      plateNumber: plateNumber ?? this.plateNumber,
      location: location ?? this.location,
      isVerified: isVerified ?? this.isVerified,
      isVehicleVerified: isVehicleVerified ?? this.isVehicleVerified,
      motorColor: motorColor ?? this.motorColor,
      modelYear: modelYear ?? this.modelYear,
      bloodType: bloodType ?? this.bloodType,
      homePhone: homePhone ?? this.homePhone,
      infoCardNumber: infoCardNumber ?? this.infoCardNumber,
      cashCollected: cashCollected ?? this.cashCollected,
      walletBalance: walletBalance ?? this.walletBalance,
      language: language ?? this.language,
      isAccountActive: isAccountActive ?? this.isAccountActive,
      documents: documents ?? this.documents,
    );
  }
}
