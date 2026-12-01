import '../../domain/entities/building.dart';

class BuildingModel extends Building {
  const BuildingModel({
    required super.id,
    required super.campusId,
    required super.name,
    required super.floorsCount,
    required super.latitude,
    required super.longitude,
    super.rooms,
    super.schedule,
    super.services,
    super.categoryId,
    super.categoryName,
    super.categoryIcon,
    super.openTime,
    super.closeTime,
    super.photoUrl,
  });

  factory BuildingModel.fromJson(Map<String, dynamic> json) {
    final rawServices = json['services'] ?? json['Services'];
    return BuildingModel(
      id: (json['id'] ?? json['Id'] ?? '').toString(),
      campusId: (json['campusId'] ?? json['CampusId'] ?? '').toString(),
      name: (json['name'] ?? json['Name'] ?? '').toString(),
      floorsCount: (json['floorsCount'] ?? json['FloorsCount'] ?? 1) as int,
      latitude: (json['latitude'] ?? json['Latitude'] ?? 0.0).toDouble(),
      longitude: (json['longitude'] ?? json['Longitude'] ?? 0.0).toDouble(),
      categoryId: (json['categoryId'] ?? json['CategoryId']) as String?,
      categoryName: (json['categoryName'] ?? json['CategoryName']) as String?,
      categoryIcon: (json['categoryIcon'] ?? json['CategoryIcon']) as String?,
      openTime: (json['openTime'] ?? json['OpenTime']) as String?,
      closeTime: (json['closeTime'] ?? json['CloseTime']) as String?,
      photoUrl: (json['photoUrl'] ?? json['PhotoUrl']) as String?,
      schedule: (json['schedule'] ?? json['Schedule'] ?? '').toString(),
      services: rawServices is List
          ? rawServices.map((e) => e.toString()).toList()
          : rawServices is String && rawServices.trim().isNotEmpty
          ? rawServices
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList()
          : const [],
    );
  }
}
