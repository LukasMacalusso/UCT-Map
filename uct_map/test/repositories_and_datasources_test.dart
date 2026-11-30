import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:uct_map/core/config/oauth_config.dart';
import 'package:uct_map/core/network/api_client.dart';
import 'package:uct_map/core/network/api_config.dart';
import 'package:uct_map/data/datasources/auth_remote_ds.dart';
import 'package:uct_map/data/datasources/campus_remote_ds.dart';
import 'package:uct_map/data/repositories/identity_repository_impl.dart';
import 'package:uct_map/data/repositories/oauth_pkce_repository.dart';
import 'package:uct_map/domain/repositories/auth_repository.dart';

void main() {
  group('AuthRemoteDataSource', () {
    final config = ApiConfig(
      baseUrl: 'http://localhost:5000',
      timeout: const Duration(milliseconds: 50),
    );

    test('login exitoso retorna AuthLoginResult', () async {
      final client = MockClient((req) async {
        expect(req.url.path, '/api/identity/login');
        return http.Response(
          jsonEncode({
            'userId': 'u-1',
            'email': 'test@uct.cl',
            'token': 'jwt-token',
          }),
          200,
        );
      });
      final ds = AuthRemoteDataSource(client: client, config: config);
      final res = await ds.login(email: ' test@uct.cl ', password: 'secret');
      expect(res.userId, 'u-1');
      expect(res.email, 'test@uct.cl');
      expect(res.token, 'jwt-token');
    });

    test('maneja errores 400, 401, 500 y JSON inválido', () async {
      for (final entry in {
        400: 'Faltan el correo o la contraseña.',
        401: 'Correo o contraseña inválidos.',
        500: 'Error del servidor (500). Intenta de nuevo.',
      }.entries) {
        final ds = AuthRemoteDataSource(
          client: MockClient((_) async => http.Response('', entry.key)),
          config: config,
        );
        await expectLater(
          ds.login(email: 'a@uct.cl', password: 'p'),
          throwsA(
            isA<AuthFailure>().having((e) => e.message, 'msg', entry.value),
          ),
        );
      }

      final invalidJsonDs = AuthRemoteDataSource(
        client: MockClient((_) async => http.Response('not-json', 200)),
        config: config,
      );
      await expectLater(
        invalidJsonDs.login(email: 'a@uct.cl', password: 'p'),
        throwsA(isA<AuthFailure>()),
      );

      final missingFieldsDs = AuthRemoteDataSource(
        client: MockClient((_) async => http.Response('{"userId": ""}', 200)),
        config: config,
      );
      await expectLater(
        missingFieldsDs.login(email: 'a@uct.cl', password: 'p'),
        throwsA(isA<AuthFailure>()),
      );
    });

    test(
      'maneja TimeoutException, ClientException y FormatException',
      () async {
        final timeoutDs = AuthRemoteDataSource(
          client: MockClient((_) async {
            await Future.delayed(const Duration(milliseconds: 200));
            return http.Response('{}', 200);
          }),
          config: config,
        );
        await expectLater(
          timeoutDs.login(email: 'a@uct.cl', password: 'p'),
          throwsA(isA<AuthFailure>()),
        );

        final netErrDs = AuthRemoteDataSource(
          client: MockClient((_) async => throw http.ClientException('down')),
          config: config,
        );
        await expectLater(
          netErrDs.login(email: 'a@uct.cl', password: 'p'),
          throwsA(isA<AuthFailure>()),
        );

        final fmtErrDs = AuthRemoteDataSource(
          client: MockClient((_) async => throw const FormatException('bad')),
          config: config,
        );
        await expectLater(
          fmtErrDs.login(email: 'a@uct.cl', password: 'p'),
          throwsA(isA<AuthFailure>()),
        );
      },
    );
  });

  group('IdentityRepositoryImpl', () {
    test('getUsers, getUserById, replaceRole y setSuspended', () async {
      final requests = <String>[];
      final mock = MockClient((req) async {
        requests.add('${req.method} ${req.url.path}');
        if (req.method == 'GET' && req.url.path == '/api/identity') {
          return http.Response(
            jsonEncode([
              {
                'userId': 'u-1',
                'name': 'Ana',
                'email': 'ana@uct.cl',
                'role': 'Estudiante',
                'isSuspended': false,
              },
            ]),
            200,
          );
        }
        if (req.method == 'GET' && req.url.path == '/api/identity/u-1') {
          return http.Response(
            jsonEncode({
              'userId': 'u-1',
              'name': 'Ana',
              'email': 'ana@uct.cl',
              'role': 'Estudiante',
              'isSuspended': false,
            }),
            200,
          );
        }
        if (req.method == 'GET' && req.url.path == '/api/identity/u-mismatch') {
          return http.Response(
            jsonEncode({
              'userId': 'other',
              'name': 'X',
              'email': 'x@uct.cl',
              'role': 'Estudiante',
              'isSuspended': false,
            }),
            200,
          );
        }
        return http.Response('', 204);
      });

      final repo = IdentityRepositoryImpl(
        client: ApiClient(
          client: mock,
          config: ApiConfig(baseUrl: 'http://localhost:5000'),
        ),
      );

      final users = await repo.getUsers();
      expect(users.length, 1);

      final user = await repo.getUserById('u-1');
      expect(user.email, 'ana@uct.cl');

      await expectLater(repo.getUserById(''), throwsArgumentError);
      await expectLater(repo.getUserById('u-mismatch'), throwsFormatException);

      await repo.replaceRole('u-1', 'Profesor');
      await repo.setSuspended('u-1', true);
      await repo.setSuspended('u-1', false);

      expect(requests, contains('PUT /api/identity/u-1/roles'));
      expect(requests, contains('POST /api/identity/u-1/suspension'));
      expect(requests, contains('DELETE /api/identity/u-1/suspension'));
    });
  });

  group('CampusRemoteDataSource', () {
    test('consume todos los endpoints de campus, edificios, salas, estructuras y categorías', () async {
      final mock = MockClient((req) async {
        final p = req.url.path;
        if (p == '/api/campus/campuses') {
          return http.Response(
            jsonEncode([
              {
                'id': 'c1',
                'name': 'San Francisco',
                'address': 'Av. Alemania',
                'latitude': -38.7,
                'longitude': -72.6,
              },
            ]),
            200,
          );
        }
        if (p == '/api/campus/campuses/c1') {
          return http.Response(
            jsonEncode({
              'id': 'c1',
              'name': 'San Francisco',
              'address': 'Av. Alemania',
              'latitude': -38.7,
              'longitude': -72.6,
            }),
            200,
          );
        }
        if (p == '/api/campus/buildings') {
          return http.Response(
            jsonEncode([
              {
                'id': 'b1',
                'campusId': 'c1',
                'name': 'Edificio A',
                'floorsCount': 3,
                'latitude': -38.7,
                'longitude': -72.6,
              },
            ]),
            200,
          );
        }
        if (p == '/api/campus/buildings/b1') {
          return http.Response(
            jsonEncode({
              'id': 'b1',
              'campusId': 'c1',
              'name': 'Edificio A',
              'floorsCount': 3,
              'latitude': -38.7,
              'longitude': -72.6,
            }),
            200,
          );
        }
        if (p == '/api/campus/buildings/locations') {
          return http.Response(
            jsonEncode([
              {
                'id': 'b1',
                'name': 'Edificio A',
                'location': {'latitude': -38.7, 'longitude': -72.6},
                'metadata': {'campusId': 'c1', 'floorsCount': 3},
              },
            ]),
            200,
          );
        }
        if (p == '/api/campus/buildings/b1/rooms' ||
            p == '/api/campus/rooms' ||
            p == '/api/campus/rooms/search') {
          return http.Response(
            jsonEncode([
              {
                'id': 'r1',
                'buildingId': 'b1',
                'categoryId': 'cat1',
                'name': 'Sala 101',
                'floor': 1,
              },
            ]),
            200,
          );
        }
        if (p == '/api/campus/rooms/r1') {
          return http.Response(
            jsonEncode({
              'id': 'r1',
              'buildingId': 'b1',
              'categoryId': 'cat1',
              'name': 'Sala 101',
              'floor': 1,
            }),
            200,
          );
        }
        if (p == '/api/campus/structures') {
          return http.Response(
            jsonEncode([
              {
                'id': 's1',
                'campusId': 'c1',
                'categoryId': 'cat1',
                'name': 'Tótem',
                'latitude': -38.7,
                'longitude': -72.6,
              },
            ]),
            200,
          );
        }
        if (p == '/api/campus/structures/s1') {
          return http.Response(
            jsonEncode({
              'id': 's1',
              'campusId': 'c1',
              'categoryId': 'cat1',
              'name': 'Tótem',
              'latitude': -38.7,
              'longitude': -72.6,
            }),
            200,
          );
        }
        if (p == '/api/campus/structures/locations') {
          return http.Response(
            jsonEncode([
              {
                'id': 's1',
                'name': 'Tótem',
                'location': {'latitude': -38.7, 'longitude': -72.6},
                'metadata': {'campusId': 'c1', 'categoryId': 'cat1'},
              },
            ]),
            200,
          );
        }
        if (p == '/api/campus/categories') {
          return http.Response(
            jsonEncode([
              {
                'id': 'cat1',
                'name': 'Salas',
                'icon': 'room',
                'description': 'Desc',
              },
            ]),
            200,
          );
        }
        if (p == '/api/campus/categories/cat1') {
          return http.Response(
            jsonEncode({
              'id': 'cat1',
              'name': 'Salas',
              'icon': 'room',
              'description': 'Desc',
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final ds = CampusRemoteDataSource(
        client: mock,
        config: ApiConfig(baseUrl: 'http://localhost:5000'),
      );

      expect((await ds.getCampuses()).single.id, 'c1');
      expect((await ds.getCampusById('c1')).name, 'San Francisco');
      expect((await ds.getBuildings('c1')).single.id, 'b1');
      expect((await ds.getBuildingById('b1')).name, 'Edificio A');
      expect((await ds.getBuildingLocations(campusId: 'c1')).single.id, 'b1');
      expect((await ds.getRooms('b1')).single.id, 'r1');
      expect((await ds.getRoomById('r1')).name, 'Sala 101');
      expect((await ds.searchRooms('101')).single.id, 'r1');
      expect(
        (await ds.getRoomsFiltered(
          buildingId: 'b1',
          categoryId: 'cat1',
        )).single.id,
        'r1',
      );
      expect((await ds.getStructures('c1')).single.id, 's1');
      expect(
        (await ds.getStructuresFiltered(
          campusId: 'c1',
          categoryId: 'cat1',
        )).single.id,
        's1',
      );
      expect((await ds.getStructureById('s1')).name, 'Tótem');
      expect((await ds.getStructureLocations(campusId: 'c1')).single.id, 's1');
      expect((await ds.getCategories()).single.id, 'cat1');
      expect((await ds.getCategoryById('cat1')).name, 'Salas');
    });
  });

  group('OAuthPkceRepository & OAuthPkceClient', () {
    final oauthConfig = OAuthConfig.fromValues(
      provider: 'uct-sso',
      clientId: 'uct-client',
      authorizationEndpoint: 'https://auth.uct.cl/authorize',
      tokenEndpoint: 'https://auth.uct.cl/token',
      redirectUri: 'cl.uct.map://callback',
      scopes: 'openid email',
    )!;

    test(
      'signIn exitoso intercambia código por credenciales y sesión',
      () async {
        final client = OAuthPkceClient(
          config: oauthConfig,
          browser: (authUrl, redirect) async {
            final state = authUrl.queryParameters['state']!;
            return redirect.replace(
              queryParameters: {'code': 'auth-code-123', 'state': state},
            );
          },
          httpClientFactory: () => MockClient((req) async {
            return http.Response(
              jsonEncode({
                'access_token': 'oauth-access-token',
                'token_type': 'Bearer',
                'expires_in': 3600,
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        );

        final repo = OAuthPkceRepository(
          client: client,
          exchangeSession: (creds) async => AuthLoginResult(
            userId: 'u-oauth',
            email: 'oauth@uct.cl',
            token: creds.accessToken,
          ),
        );

        final result = await repo.signIn();
        expect(result?.userId, 'u-oauth');
        expect(result?.token, 'oauth-access-token');
      },
    );

    test('retorna null cuando el usuario cancela o access_denied', () async {
      final cancelClient = OAuthPkceClient(
        config: oauthConfig,
        browser: (_, _) async => null,
      );
      expect(await cancelClient.authorize(), isNull);

      final deniedClient = OAuthPkceClient(
        config: oauthConfig,
        browser: (authUrl, redirect) async {
          final state = authUrl.queryParameters['state']!;
          return redirect.replace(
            queryParameters: {'error': 'access_denied', 'state': state},
          );
        },
        httpClientFactory: () =>
            MockClient((_) async => http.Response('', 400)),
      );
      expect(await deniedClient.authorize(), isNull);
    });

    test(
      'lanza AuthFailure si el state no coincide o hay error de red',
      () async {
        final badStateClient = OAuthPkceClient(
          config: oauthConfig,
          browser: (_, redirect) async => redirect.replace(
            queryParameters: {'code': 'abc', 'state': 'wrong-state'},
          ),
        );
        await expectLater(
          badStateClient.authorize(),
          throwsA(isA<AuthFailure>()),
        );

        final netErrClient = OAuthPkceClient(
          config: oauthConfig,
          browser: (authUrl, redirect) async {
            final state = authUrl.queryParameters['state']!;
            return redirect.replace(
              queryParameters: {'code': 'abc', 'state': state},
            );
          },
          httpClientFactory: () =>
              MockClient((_) async => throw http.ClientException('offline')),
        );
        await expectLater(
          netErrClient.authorize(),
          throwsA(isA<AuthFailure>()),
        );
      },
    );
  });
}
