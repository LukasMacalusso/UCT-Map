import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/application/session/session_controller.dart';
import 'package:uct_map/core/network/api_client_provider.dart';
import 'package:uct_map/data/models/campus_location_dto.dart';
import 'package:uct_map/data/storage/token_storage.dart';
import 'package:uct_map/domain/entities/building.dart';
import 'package:uct_map/domain/entities/campus.dart';
import 'package:uct_map/domain/entities/lost_item.dart';
import 'package:uct_map/domain/entities/report.dart';
import 'package:uct_map/domain/repositories/auth_repository.dart';
import 'package:uct_map/domain/repositories/incident_repository.dart';
import 'package:uct_map/presentation/screens/lost_found/lost_found_screen.dart';
import 'package:uct_map/presentation/screens/map/campuses/campus_area_registry.dart';
import 'package:uct_map/presentation/screens/map/widgets/campus_result_detail.dart';
import 'package:uct_map/presentation/screens/map/widgets/campus_search_sheet.dart';
import 'package:uct_map/presentation/screens/reports/reports_screen.dart';

class _MemTokenStorage implements TokenStorage {
  String? _tok;
  @override
  Future<void> clear() async => _tok = null;
  @override
  Future<String?> read() async => _tok;
  @override
  Future<void> save(String token) async => _tok = token;
}

Future<void> _withSignedInUser({
  required WidgetTester tester,
  required String userId,
  required String role,
  required Future<void> Function() body,
}) async {
  final session = SessionController(storage: _MemTokenStorage());
  ApiClientProvider.reset(session: session);
  await session.ready;
  final payload = {
    'sub': userId,
    'email': '$userId@uct.cl',
    'role': role,
    'exp':
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
        1000,
    'iss': 'https://identity-api',
    'aud': 'api-gateway',
  };
  final h = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
  final c = base64Url.encode(utf8.encode(jsonEncode(payload)));
  await session.signInReal(
    AuthLoginResult(
      userId: userId,
      email: '$userId@uct.cl',
      token: '$h.$c.sig',
    ),
  );
  try {
    await body();
  } finally {
    await ApiClientProvider.session.signOut();
    await tester.pump();
  }
}

class _FakeIncidentRepo implements IncidentRepository {
  List<LostItem> items = [];
  List<Report> reports = [];

  @override
  Future<List<LostItem>> getLostItems({
    String? campus,
    String? category,
  }) async => items;

  @override
  Future<List<Report>> getReports({String? campus}) async => reports;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  tearDown(() => ApiClientProvider.reset());

  group('LostFoundScreen & ReportsScreen', () {
    testWidgets('LostFoundScreen lista objetos y filtra por texto', (
      tester,
    ) async {
      await _withSignedInUser(
        tester: tester,
        userId: 's1',
        role: 'Student',
        body: () async {
          final repo = _FakeIncidentRepo()
            ..items = [
              LostItem(
                id: 'li-1',
                ticketNumber: 'T-001',
                title: 'Termo rojo',
                description: 'Olvidado en biblioteca',
                category: 'Objetos',
                campus: 'San Francisco',
                building: 'Biblioteca',
                reportedBy: 'u1',
                reportedAt: DateTime(2026, 11, 10),
                currentStatus: LostItemStatus.publicado,
                statusHistory: const [],
              ),
              LostItem(
                id: 'li-2',
                ticketNumber: 'T-002',
                title: 'Cuaderno azul',
                description: 'En hall central',
                category: 'Documentos',
                campus: 'San Juan Pablo II',
                building: 'Hall',
                reportedBy: 'u2',
                reportedAt: DateTime(2026, 11, 11),
                currentStatus: LostItemStatus.enCustodia,
                statusHistory: const [],
              ),
            ];

          await tester.pumpWidget(
            MaterialApp(
              home: LostFoundScreen(showAppBar: true, incidentRepository: repo),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Termo rojo'), findsOneWidget);
          expect(find.text('Cuaderno azul'), findsOneWidget);

          await tester.enterText(find.byType(TextField), 'Termo');
          await tester.pumpAndSettle();

          expect(find.text('Termo rojo'), findsOneWidget);
          expect(find.text('Cuaderno azul'), findsNothing);
        },
      );
    });

    testWidgets('ReportsScreen lista reportes y activa mapa de calor', (
      tester,
    ) async {
      await _withSignedInUser(
        tester: tester,
        userId: 's1',
        role: 'Student',
        body: () async {
          final repo = _FakeIncidentRepo()
            ..reports = [
              Report(
                id: 'r-1',
                title: 'Escalera sin luz',
                description: 'Piso 2 edificio B',
                location: 'Edificio B',
                campus: 'San Francisco',
                reportedBy: 'u1',
                reportedAt: DateTime(2026, 11, 10),
                currentStatus: ReportStatus.reportado,
                statusHistory: const [],
              ),
            ];

          await tester.pumpWidget(
            MaterialApp(
              home: ReportsScreen(showAppBar: true, incidentRepository: repo),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Escalera sin luz'), findsOneWidget);
          await tester.tap(find.byType(Switch).first);
          await tester.pumpAndSettle();
        },
      );
    });
  });

  group('CampusResultDetail & CampusAreaRegistry', () {
    testWidgets('showCampusResultDetail muestra estructura y sala', (
      tester,
    ) async {
      const strResult = CampusSearchResult(
        structure: StructureLocationDto(
          id: 's1',
          name: 'Kiosco Central',
          location: CampusCoordinateDto(latitude: -38.7, longitude: -72.6),
          campusId: 'c1',
          categoryId: 'cat1',
          categoryName: 'Servicios',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          routes: {
            '/map-location': (_) =>
                const Scaffold(body: Text('MapLocationPage')),
          },
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showCampusResultDetail(context, strResult),
                child: const Text('Mostrar'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Mostrar'));
      await tester.pumpAndSettle();
      expect(find.text('Kiosco Central'), findsOneWidget);
      expect(find.text('Servicios'), findsOneWidget);
      expect(find.text('Ver en mapa'), findsOneWidget);

      await tester.tap(find.text('Ver en mapa'));
      await tester.pumpAndSettle();
      expect(find.text('MapLocationPage'), findsOneWidget);

      const roomResult = CampusSearchResult(
        building: Building(
          id: 'b1',
          campusId: 'c1',
          name: 'Edificio B',
          floorsCount: 2,
          latitude: -38.7,
          longitude: -72.6,
        ),
        roomId: 'r1',
        roomCode: 'Sala B-101',
        roomFloor: 1,
      );

      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showCampusResultDetail(context, roomResult),
                child: const Text('MostrarSala'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('MostrarSala'));
      await tester.pumpAndSettle();
      expect(find.text('Sala B-101'), findsOneWidget);
    });

    test('areaForCampus resuelve todos los campus y el fallback', () {
      for (final name in [
        'Campus San Juan Pablo II',
        'Campus San Francisco',
        'Campus Luis Rivas del Canto',
        'Campus Menchaca Lira',
        'Campus Monseñor Sergio Contreras',
        'Campus Desconocido',
      ]) {
        final area = areaForCampus(
          Campus(
            id: 'id-$name',
            name: name,
            address: 'Dir',
            latitude: -38.7,
            longitude: -72.6,
          ),
        );
        expect(area.latitudeSpan, greaterThan(0));
        expect(area.longitudeSpan, greaterThan(0));
      }
    });
  });
}
