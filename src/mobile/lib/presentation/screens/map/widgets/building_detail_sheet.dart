import '../../../widgets/report_location_actions.dart';

import 'package:flutter/material.dart';

import '../../../../core/network/api_client_provider.dart';
import '../../../../application/campus/campus_building_photos.dart';
import '../../../../domain/entities/building.dart';

void showBuildingDetailSheet(
  BuildContext context,
  int? number,
  Building building, {
  String? campusId,
  VoidCallback? onDirections,
  ValueChanged<Map<String, dynamic>>? onRoomDirections,
  void Function(Map<String, dynamic>? room)? onShowMap,
}) {
  Future<List<dynamic>> loadRooms() => ApiClientProvider.apiClient
      .getJson<List<dynamic>>('/api/campus/buildings/${building.id}/rooms');
  var roomsFuture = loadRooms();

  const blue = Color(0xFF003865);
  const yellow = Color(0xFFEAA221);
  const surface = Color(0xFFF4F6F8);

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (context, setSheetState) => Container(
          height: MediaQuery.of(sheetContext).size.height * 0.83,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: SafeArea(
            top: false,
            child: FutureBuilder<List<dynamic>>(
              future: roomsFuture,
              builder: (context, snapshot) {
                final rooms = (snapshot.data ?? [])
                    .whereType<Map<String, dynamic>>()
                    .toList();

                final roomsByFloor = <int, List<Map<String, dynamic>>>{};

                for (final room in rooms) {
                  final floor = int.tryParse('${room['floor']}') ?? 0;
                  roomsByFloor.putIfAbsent(floor, () => []);
                  roomsByFloor[floor]!.add(room);
                }

                for (final floorRooms in roomsByFloor.values) {
                  floorRooms.sort(
                    (a, b) => '${a['name']}'.compareTo('${b['name']}'),
                  );
                }

                final floorNumbers = roomsByFloor.keys.toList()..sort();
                final officialPhoto =
                    CampusBuildingPhotos.officialAssetForBuilding(
                      building,
                      displayNumber: number,
                      campusId: campusId,
                    );
                final photoUrl = CampusBuildingPhotos.forBuilding(
                  building,
                  displayNumber: number,
                  campusId: campusId,
                );

                return Column(
                  children: [
                    // Barra superior para arrastrar
                    const SizedBox(height: 10),
                    Container(
                      width: 38,
                      height: 5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD9D9D9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),

                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                        children: [
                          _BuildingPhoto(
                            name: building.name,
                            photoUrl: photoUrl,
                            fallbackAsset: officialPhoto,
                          ),
                          const SizedBox(height: 18),
                          // Encabezado
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      number == null
                                          ? 'Edificio'
                                          : 'Edificio $number',
                                      style: const TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800,
                                        color: blue,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      building.name,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: Colors.black54,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () => Navigator.pop(sheetContext),
                                icon: const Icon(Icons.close),
                                style: IconButton.styleFrom(
                                  backgroundColor: surface,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 18),

                          if (building.categoryName?.trim().isNotEmpty == true)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Chip(label: Text(building.categoryName!)),
                            ),
                          // Horario
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: surface,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                const CircleAvatar(
                                  backgroundColor: blue,
                                  child: Icon(
                                    Icons.access_time,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Horario de apertura',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        building.displaySchedule.isEmpty
                                            ? 'Horario no disponible'
                                            : building.displaySchedule,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.black54,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 10),

                          if (building.services.isNotEmpty) ...[
                            const Text(
                              'Servicios disponibles',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: blue,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (final service in building.services)
                                  Chip(
                                    label: Text(service),
                                    visualDensity: VisualDensity.compact,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                          ],

                          // Resumen del edificio
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: surface,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                const CircleAvatar(
                                  backgroundColor: yellow,
                                  child: Icon(
                                    Icons.layers_outlined,
                                    color: blue,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Distribución del edificio',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${building.floorsCount} pisos',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.black54,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (snapshot.hasData)
                                  Text(
                                    '${rooms.length} salas',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: blue,
                                    ),
                                  ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 24),

                          const Text(
                            'SALAS DEL EDIFICIO',
                            style: TextStyle(
                              fontSize: 16,
                              color: blue,
                              fontWeight: FontWeight.w800,
                            ),
                          ),

                          const SizedBox(height: 5),

                          const Text(
                            'Selecciona un piso para ver sus salas',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),

                          const SizedBox(height: 14),

                          if (snapshot.connectionState ==
                              ConnectionState.waiting)
                            const Padding(
                              padding: EdgeInsets.all(24),
                              child: Center(
                                child: CircularProgressIndicator(color: blue),
                              ),
                            )
                          else if (snapshot.hasError)
                            Padding(
                              padding: EdgeInsets.all(16),
                              child: Column(
                                children: [
                                  const Text(
                                    'No fue posible cargar las salas. Revisa tu sesión y conexión.',
                                    style: TextStyle(color: Colors.red),
                                  ),
                                  TextButton(
                                    onPressed: () => setSheetState(() {
                                      roomsFuture = loadRooms();
                                    }),
                                    child: const Text('Reintentar'),
                                  ),
                                ],
                              ),
                            )
                          else if (rooms.isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(16),
                              child: Text(
                                'Este edificio aún no tiene salas registradas.',
                              ),
                            )
                          else
                            ...floorNumbers.map((floor) {
                              final floorRooms = roomsByFloor[floor]!;

                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                decoration: BoxDecoration(
                                  color: surface,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Material(
                                  color: surface,
                                  borderRadius: BorderRadius.circular(14),
                                  clipBehavior: Clip.antiAlias,
                                  child: Theme(
                                    data: Theme.of(context).copyWith(
                                      dividerColor: Colors.transparent,
                                    ),
                                    child: ExpansionTile(
                                      initiallyExpanded:
                                          floor == floorNumbers.first,
                                      leading: const Icon(
                                        Icons.layers_outlined,
                                        color: blue,
                                      ),
                                      title: Text(
                                        'Piso $floor',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: blue,
                                        ),
                                      ),
                                      subtitle: Text(
                                        '${floorRooms.length} salas',
                                      ),
                                      iconColor: blue,
                                      collapsedIconColor: blue,
                                      children: floorRooms.map((room) {
                                        return ListTile(
                                          onTap: () => showRoomDetail(
                                            sheetContext,
                                            building,
                                            room,
                                            onRoomDirections == null
                                                ? onDirections
                                                : () => onRoomDirections(room),
                                            closeBuildingSheet: true,
                                            campusId: campusId,
                                            onShowMap: onShowMap == null
                                                ? null
                                                : () => onShowMap(room),
                                          ),
                                          leading: const Icon(
                                            Icons.meeting_room_outlined,
                                            color: blue,
                                          ),
                                          title: Text(
                                            '${room['name']}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 14,
                                            ),
                                          ),
                                          subtitle: Text(
                                            'Sala ${room['number'] ?? ''}',
                                          ),
                                          trailing: const Icon(
                                            Icons.chevron_right,
                                            color: yellow,
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ),
                              );
                            }),

                          const SizedBox(height: 12),

                          // Información adicional
                          Center(
                            child: Text(
                              'UCT MAP · Campus y edificios',
                              style: TextStyle(
                                color: Colors.grey.shade500,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: ReportLocationActions(
                        locationId: building.id,
                        campusId: building.campusId,
                      ),
                    ),
                    if (onDirections != null || onShowMap != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: blue,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            onPressed: () {
                              if (onShowMap != null) {
                                onShowMap(null);
                              } else {
                                Navigator.pop(sheetContext);
                                onDirections?.call();
                              }
                            },
                            icon: Icon(
                              onShowMap != null
                                  ? Icons.map_outlined
                                  : Icons.directions_walk,
                            ),
                            label: Text(
                              onShowMap != null ? 'Ver en mapa' : 'CÓMO LLEGAR',
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      );
    },
  );
}

class _BuildingPhoto extends StatelessWidget {
  const _BuildingPhoto({
    required this.name,
    required this.photoUrl,
    required this.fallbackAsset,
  });

  final String name;
  final String? photoUrl;
  final String? fallbackAsset;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(photoUrl?.trim() ?? '');
    final validUrl =
        uri != null &&
        uri.hasAuthority &&
        (uri.scheme == 'http' || uri.scheme == 'https');

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 180,
        width: double.infinity,
        child: photoUrl?.startsWith('assets/images/') == true
            ? Image.asset(
                photoUrl!,
                fit: BoxFit.cover,
                semanticLabel: 'Fotografía de $name',
                errorBuilder: (context, error, stackTrace) => _placeholder(),
              )
            : validUrl
            ? Image.network(
                uri.toString(),
                fit: BoxFit.cover,
                semanticLabel: 'Fotografía de $name',
                loadingBuilder: (context, child, progress) =>
                    progress == null ? child : _fallback(),
                errorBuilder: (context, error, stackTrace) => _fallback(),
              )
            : _fallback(),
      ),
    );
  }

  Widget _fallback() => fallbackAsset == null
      ? _placeholder()
      : Image.asset(
          fallbackAsset!,
          fit: BoxFit.cover,
          semanticLabel: 'Fotografía de $name',
          errorBuilder: (context, error, stackTrace) => _placeholder(),
        );

  Widget _placeholder() => ColoredBox(
    color: const Color(0xFFDCE6EF),
    child: const Center(
      child: Icon(Icons.apartment_rounded, size: 76, color: Color(0xFF003865)),
    ),
  );
}

void showRoomDetail(
  BuildContext buildingContext,
  Building building,
  Map<String, dynamic> room,
  VoidCallback? onDirections, {
  VoidCallback? onShowMap,
  bool closeBuildingSheet = false,
  String? campusId,
}) {
  const blue = Color(0xFF003865);
  final name = (room['name'] ?? room['Name'] ?? room['number'] ?? 'Sala')
      .toString();
  final floor = room['floor'] ?? room['Floor'];
  final classroomPhoto = CampusBuildingPhotos.classroomAssetForCampus(
    campusId ?? building.campusId,
  );
  showModalBottomSheet<void>(
    context: buildingContext,
    isScrollControlled: true,
    builder: (roomContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 150,
                width: double.infinity,
                child: classroomPhoto == null
                    ? const ColoredBox(
                        color: Color(0xFFDCE6EF),
                        child: Icon(
                          Icons.meeting_room_outlined,
                          size: 64,
                          color: blue,
                        ),
                      )
                    : Image.asset(
                        classroomPhoto,
                        fit: BoxFit.cover,
                        semanticLabel: 'Sala de clases de ${building.name}',
                      ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              name,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                Chip(
                  avatar: const Icon(Icons.apartment, size: 18),
                  label: Text(building.name),
                ),
                if (floor != null)
                  Chip(
                    avatar: const Icon(Icons.layers_outlined, size: 18),
                    label: Text('Piso $floor'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Se muestra la ubicación del edificio. La navegación interior hasta la sala no está disponible.',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 20),
            if (onDirections != null || onShowMap != null)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: blue),
                  onPressed: () {
                    if (onShowMap != null) {
                      onShowMap();
                    } else {
                      Navigator.pop(roomContext);
                      if (closeBuildingSheet) Navigator.pop(buildingContext);
                      onDirections?.call();
                    }
                  },
                  icon: Icon(
                    onShowMap != null
                        ? Icons.map_outlined
                        : Icons.directions_walk,
                  ),
                  label: Text(
                    onShowMap != null ? 'Ver en mapa' : 'Cómo llegar',
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
