import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uct_map/core/auth/jwt_claims.dart';
import 'package:uct_map/core/config/env_config.dart';
import 'package:uct_map/core/config/oauth_config.dart';
import 'package:uct_map/core/network/api_endpoints.dart';
import 'package:uct_map/data/storage/pending_object_storage.dart';
import 'package:uct_map/data/storage/token_storage.dart';
import 'package:uct_map/domain/entities/user_role.dart';
import 'package:uct_map/domain/repositories/auth_repository.dart';

String _encodeJwt(Map<String, dynamic> payload) {
  final header = base64Url.encode(utf8.encode(jsonEncode({'alg': 'HS256'})));
  final body = base64Url.encode(utf8.encode(jsonEncode(payload)));
  return '$header.$body.sig';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('OAuthConfig', () {
    test('retorna null cuando todos los valores están vacíos', () {
      expect(
        OAuthConfig.fromValues(
          provider: '  ',
          clientId: '',
          authorizationEndpoint: '',
          tokenEndpoint: '',
          redirectUri: '',
        ),
        isNull,
      );
      expect(OAuthConfig.fromEnvironment(), isNull);
    });

    test('lanza FormatException si falta algún campo obligatorio', () {
      expect(
        () => OAuthConfig.fromValues(
          provider: 'google',
          clientId: '',
          authorizationEndpoint: 'https://accounts.google.com/o/oauth2/v2/auth',
          tokenEndpoint: 'https://oauth2.googleapis.com/token',
          redirectUri: 'cl.uct.map://callback',
        ),
        throwsFormatException,
      );
    });

    test('construye OAuthConfig válido con scopes y redirect custom/https/localhost', () {
      final config = OAuthConfig.fromValues(
        provider: 'uct-sso',
        clientId: 'uct-mobile',
        authorizationEndpoint: 'https://auth.uct.cl/authorize',
        tokenEndpoint: 'http://localhost:8080/token',
        redirectUri: 'cl.uct.map://oauth/callback',
        scopes: 'openid profile  email',
      );

      expect(config, isNotNull);
      expect(config!.provider, 'uct-sso');
      expect(config.clientId, 'uct-mobile');
      expect(config.authorizationEndpoint.host, 'auth.uct.cl');
      expect(config.tokenEndpoint.host, 'localhost');
      expect(config.redirectUri.scheme, 'cl.uct.map');
      expect(config.scopes, ['openid', 'profile', 'email']);

      final webLocal = OAuthConfig.fromValues(
        provider: 'uct-sso',
        clientId: 'uct-mobile',
        authorizationEndpoint: 'http://127.0.0.1:8080/auth',
        tokenEndpoint: 'https://auth.uct.cl/token',
        redirectUri: 'https://app.uct.cl/callback',
      );
      expect(webLocal!.scopes, isEmpty);
    });

    test(
      'rechaza URIs inválidas, inseguras, con userInfo, fragment o espacios',
      () {
        // HTTP no localhost en endpoint
        expect(
          () => OAuthConfig.fromValues(
            provider: 'p',
            clientId: 'c',
            authorizationEndpoint: 'http://insecure.uct.cl/auth',
            tokenEndpoint: 'https://auth.uct.cl/token',
            redirectUri: 'cl.uct.map://cb',
          ),
          throwsFormatException,
        );
        // HTTP no localhost en redirect
        expect(
          () => OAuthConfig.fromValues(
            provider: 'p',
            clientId: 'c',
            authorizationEndpoint: 'https://auth.uct.cl/auth',
            tokenEndpoint: 'https://auth.uct.cl/token',
            redirectUri: 'http://insecure.uct.cl/cb',
          ),
          throwsFormatException,
        );
        // Redirect custom sin punto en scheme
        expect(
          () => OAuthConfig.fromValues(
            provider: 'p',
            clientId: 'c',
            authorizationEndpoint: 'https://auth.uct.cl/auth',
            tokenEndpoint: 'https://auth.uct.cl/token',
            redirectUri: 'myapp://cb',
          ),
          throwsFormatException,
        );
        // Endpoint con userInfo o fragment o espacios
        expect(
          () => OAuthConfig.fromValues(
            provider: 'p',
            clientId: 'c',
            authorizationEndpoint: 'https://user@auth.uct.cl/auth',
            tokenEndpoint: 'https://auth.uct.cl/token',
            redirectUri: 'cl.uct.map://cb',
          ),
          throwsFormatException,
        );
        expect(
          () => OAuthConfig.fromValues(
            provider: 'p',
            clientId: 'c',
            authorizationEndpoint: 'https://auth.uct.cl/auth#frag',
            tokenEndpoint: 'https://auth.uct.cl/token',
            redirectUri: 'cl.uct.map://cb',
          ),
          throwsFormatException,
        );
        expect(
          () => OAuthConfig.fromValues(
            provider: 'p',
            clientId: 'c',
            authorizationEndpoint: 'https://auth.uct.cl/auth path',
            tokenEndpoint: 'https://auth.uct.cl/token',
            redirectUri: 'cl.uct.map://cb',
          ),
          throwsFormatException,
        );
      },
    );
  });

  group('EnvConfig extra getters & init', () {
    tearDown(EnvConfig.reset);

    test('init con archivo inexistente usa defaults sin lanzar', () async {
      EnvConfig.reset();
      await EnvConfig.init(fileName: '.env.nonexistent');
      await EnvConfig.init(fileName: '.env.nonexistent'); // idempotente
      expect(EnvConfig.jwtIssuer, 'https://identity-api');
      expect(EnvConfig.jwtAudience, 'api-gateway');
    });

    test('lee URLs de microservicios y maneja timeout inválido', () {
      EnvConfig.testInit({
        'JWT_ISSUER': 'https://custom-issuer',
        'JWT_AUDIENCE': 'custom-aud',
        'CAMPUS_SERVICE_URL': 'http://localhost:5001',
        'SCHEDULE_SERVICE_URL': 'http://localhost:5002',
        'INCIDENT_SERVICE_URL': 'http://localhost:5003',
        'API_TIMEOUT_SECONDS': '-5',
      });
      expect(EnvConfig.jwtIssuer, 'https://custom-issuer');
      expect(EnvConfig.jwtAudience, 'custom-aud');
      expect(EnvConfig.campusServiceUrl, 'http://localhost:5001');
      expect(EnvConfig.scheduleServiceUrl, 'http://localhost:5002');
      expect(EnvConfig.incidentServiceUrl, 'http://localhost:5003');
      expect(EnvConfig.apiTimeoutSeconds, 15);
    });
  });

  group('ApiEndpoints', () {
    test('resuelve todas las rutas dinámicas y constantes', () {
      expect(ApiEndpoints.identityLogin, '/api/identity/login');
      expect(ApiEndpoints.identityMe, '/api/identity/me');
      expect(ApiEndpoints.campusDetail('c1'), '/api/campus/campuses/c1');
      expect(ApiEndpoints.campusBuildingsList, '/api/campus/buildings');
      expect(ApiEndpoints.buildingDetail('b1'), '/api/campus/buildings/b1');
      expect(
        ApiEndpoints.buildingRooms('b1'),
        '/api/campus/buildings/b1/rooms',
      );
      expect(
        ApiEndpoints.buildingLocations('c1'),
        '/api/campus/buildings/locations?campusId=c1',
      );
      expect(ApiEndpoints.campusRooms, '/api/campus/rooms');
      expect(ApiEndpoints.roomDetail('r1'), '/api/campus/rooms/r1');
      expect(
        ApiEndpoints.roomSearch('sala a'),
        '/api/campus/rooms/search?term=sala+a',
      );
      expect(ApiEndpoints.campusStructuresList, '/api/campus/structures');
      expect(
        ApiEndpoints.campusStructures('c1'),
        '/api/campus/structures?campusId=c1',
      );
      expect(ApiEndpoints.structureDetail('s1'), '/api/campus/structures/s1');
      expect(
        ApiEndpoints.structureLocations('c1'),
        '/api/campus/structures/locations?campusId=c1',
      );
      expect(ApiEndpoints.campusCategories, '/api/campus/categories');
      expect(
        ApiEndpoints.categoryDetail('cat1'),
        '/api/campus/categories/cat1',
      );
      expect(
        ApiEndpoints.professorOfficeHours('t1'),
        '/api/schedule/professors/t1/office-hours',
      );
      expect(ApiEndpoints.scheduleMeetings, '/api/schedule/meetings');
      expect(
        ApiEndpoints.meetingStatus('m1'),
        '/api/schedule/meetings/m1/status',
      );
      expect(ApiEndpoints.incidentLostObjects, '/api/incident/lost-objects');
      expect(
        ApiEndpoints.incidentLostObjectStatus('lo1'),
        '/api/incident/lost-objects/lo1/lost/status',
      );
      expect(
        ApiEndpoints.incidentLostItemDetail('li1'),
        '/api/incident/lost-items/li1',
      );
      expect(
        ApiEndpoints.incidentReportDetail('r1'),
        '/api/incident/reports/r1',
      );
      expect(
        ApiEndpoints.incidentReportStatus('r1'),
        '/api/incident/reports/r1/report/status',
      );
      expect(
        ApiEndpoints.incidentTicketStatus('t1'),
        '/api/incident/tickets/t1/status',
      );
    });
  });

  group('parseJwt', () {
    test(
      'parsea claims con lista de roles, claim Microsoft y audiencia en lista',
      () {
        final token = _encodeJwt({
          'sub': 'u-1',
          'email': 'test@uct.cl',
          'exp': 2000000000,
          'http://schemas.microsoft.com/ws/2008/06/identity/claims/role': [
            'Admin',
            'Teacher',
          ],
          'iss': 'https://identity-api',
          'aud': ['api-gateway', 'mobile'],
        });

        final claims = parseJwt(
          token,
          expectedIssuer: 'https://identity-api',
          expectedAudience: 'api-gateway',
        );

        expect(claims.subject, 'u-1');
        expect(claims.email, 'test@uct.cl');
        expect(claims.roles, [UserRole.administrador, UserRole.profesor]);
        expect(claims.audience, 'api-gateway mobile');
      },
    );

    test('lanza AuthFailure para tokens malformados o issuer/audience inválidos', () {
      expect(() => parseJwt('bad.token'), throwsA(isA<AuthFailure>()));

      final notAMap =
          '${base64Url.encode(utf8.encode('h'))}.${base64Url.encode(utf8.encode('[1,2]'))}.s';
      expect(() => parseJwt(notAMap), throwsA(isA<AuthFailure>()));

      expect(
        () => parseJwt(_encodeJwt({'email': 'a@b.c', 'exp': 1})),
        throwsA(isA<AuthFailure>()),
      );
      expect(
        () => parseJwt(_encodeJwt({'sub': '1', 'exp': 1})),
        throwsA(isA<AuthFailure>()),
      );
      expect(
        () => parseJwt(_encodeJwt({'sub': '1', 'email': 'a@b.c'})),
        throwsA(isA<AuthFailure>()),
      );

      final valid = _encodeJwt({
        'sub': '1',
        'email': 'a@b.c',
        'exp': 2000000000,
        'iss': 'wrong',
        'aud': 'api-gateway',
      });
      expect(
        () => parseJwt(valid, expectedIssuer: 'https://identity-api'),
        throwsA(isA<AuthFailure>()),
      );
      expect(
        () => parseJwt(valid, expectedAudience: 'other'),
        throwsA(isA<AuthFailure>()),
      );
    });
  });

  group('TokenStorage & PendingObjectStorage', () {
    test('SecureTokenStorage y SecurePendingObjectStorage leen, escriben y limpian en FlutterSecureStorage mockeado', () async {
      const channel = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      final backing = <String, String>{};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            final args =
                (call.arguments as Map?)?.cast<String, dynamic>() ?? {};
            switch (call.method) {
              case 'write':
                backing[args['key'] as String] = args['value'] as String;
                return null;
              case 'read':
                return backing[args['key'] as String];
              case 'delete':
                backing.remove(args['key'] as String);
                return null;
              default:
                return null;
            }
          });

      final storage = SecureTokenStorage(storage: const FlutterSecureStorage());
      await storage.save('sec-tok');
      expect(await storage.read(), 'sec-tok');
      await storage.clear();
      expect(await storage.read(), isNull);

      const pendingStorage = SecurePendingObjectStorage();
      expect(await pendingStorage.read('user-1'), isNull);
      await pendingStorage.save(
        'user-1',
        const PendingObject(title: 'Llaves', structureId: 's-1', id: 'p-1'),
      );
      final pending = await pendingStorage.read('user-1');
      expect(pending?.title, 'Llaves');
      expect(pending?.structureId, 's-1');
      expect(pending?.id, 'p-1');
      await pendingStorage.clear('user-1');
      expect(await pendingStorage.read('user-1'), isNull);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
  });
}
