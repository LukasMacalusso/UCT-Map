import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/network/api_client_provider.dart';
import '../../core/network/api_config.dart';
import '../../core/network/api_endpoints.dart';
import '../../domain/repositories/auth_repository.dart';

class AuthRemoteDataSource implements AuthRepository, RegistrationRepository {
  AuthRemoteDataSource({http.Client? client, ApiConfig? config})
    : _client = client ?? ApiClientProvider.defaultClient,
      _config = config ?? ApiConfig();

  final http.Client _client;
  final ApiConfig _config;

  @override
  Future<AuthLoginResult> login({
    required String email,
    required String password,
  }) async {
    final res = await _post(_config.loginUri, {
      'email': email.trim(),
      'password': password,
    });
    return _parse(res.statusCode, res.body);
  }

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final res = await _post(_config.uri(ApiEndpoints.identityRegister), {
      'name': name.trim(),
      'email': email.trim(),
      'password': password,
    });
    if (res.statusCode == 201) return;
    if (res.statusCode == 400 || res.statusCode == 409) {
      throw const AuthFailure(
        'Identity rechazó el registro. Revisa los datos. Si ya tienes cuenta, inicia sesión.',
      );
    }
    throw const AuthFailure('No se pudo crear la cuenta. Intenta de nuevo.');
  }

  Future<http.Response> _post(Uri uri, Map<String, String> fields) async {
    try {
      return await _client
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(fields),
          )
          .timeout(_config.timeout);
    } on TimeoutException {
      throw const AuthFailure(
        'El servidor no responde. Revisa tu conexión e intenta de nuevo.',
      );
    } on http.ClientException {
      throw const AuthFailure(
        'Sin conexión con el servidor. Revisa tu conexión e intenta de nuevo.',
      );
    } on FormatException {
      throw const AuthFailure(
        'Respuesta inesperada del servidor. Intenta de nuevo.',
      );
    }
  }

  AuthLoginResult _parse(int status, String body) {
    if (status == 200) {
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) {
          // Casing real del backend (camelCase, verificado contra Identity).
          final userId = decoded['userId'];
          final mail = decoded['email'];
          final token = decoded['token'];
          if (userId is String &&
              userId.isNotEmpty &&
              mail is String &&
              mail.isNotEmpty &&
              token is String &&
              token.isNotEmpty) {
            return AuthLoginResult(userId: userId, email: mail, token: token);
          }
        }
      } on FormatException {
        // Respuesta con JSON inválido: se reporta abajo como inesperada.
      }
      throw const AuthFailure(
        'Respuesta inesperada del servidor. Intenta de nuevo.',
      );
    }
    if (status == 400) {
      throw const AuthFailure('Faltan el correo o la contraseña.');
    }
    if (status == 401) {
      throw const AuthFailure('Correo o contraseña inválidos.');
    }
    throw AuthFailure('Error del servidor ($status). Intenta de nuevo.');
  }
}
