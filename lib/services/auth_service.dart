/// Service d'authentification — login / register via HTTP, stockage du JWT.
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  static const defaultPort = 8000;

  String _wsUrl;
  String? _token;
  String? _username;

  AuthService({required String wsUrl}) : _wsUrl = wsUrl;

  // ── Getters ───────────────────────────────────────────────────────────────

  String? get token => _token;
  String? get username => _username;
  bool get isLoggedIn => _token != null;
  String get wsUrl => _wsUrl;

  // ── URL helpers ───────────────────────────────────────────────────────────

  void updateWsUrl(String wsUrl) => _wsUrl = wsUrl;

  static Uri? serverUri(String input) {
    final address = input.trim();
    final shorthand = !address.contains('://');
    final uri = Uri.tryParse(shorthand ? '//$address' : address);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (!shorthand && !['ws', 'wss'].contains(uri.scheme)) ||
        !['', '/', '/ws'].contains(uri.path) ||
        (uri.hasPort && (uri.port < 1 || uri.port > 65535))) {
      return null;
    }
    if (!shorthand) return uri.replace(path: '/ws');
    return uri.replace(
      scheme: 'ws',
      port: uri.hasPort ? uri.port : defaultPort,
      path: '/ws',
    );
  }

  String get _unreachable {
    final server = _httpEndpoint('');
    return 'Serveur inaccessible à $server. Vérifie que le serveur de messagerie est démarré sur le PC.';
  }

  Uri _httpEndpoint(String path) {
    final ws = Uri.parse(_wsUrl);
    return ws.replace(
      scheme: ws.scheme == 'wss' ? 'https' : 'http',
      path: path,
    );
  }

  // ── Persistence ───────────────────────────────────────────────────────────

  /// Charge le token et le username depuis les préférences partagées.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('auth_token');
    _username = prefs.getString('username');
  }

  // ── API calls ─────────────────────────────────────────────────────────────

  /// Inscrit un nouvel utilisateur.
  /// Retourne null si succès, le message d'erreur sinon.
  Future<String?> register(String username, String password) async {
    return _authenticate(username, password, register: true);
  }

  /// Connecte un utilisateur et stocke le JWT.
  /// Retourne null si succès, le message d'erreur sinon.
  Future<String?> login(String username, String password) async {
    return _authenticate(username, password, register: false);
  }

  Future<String?> _authenticate(
    String username,
    String password, {
    required bool register,
  }) async {
    final client = http.Client();
    final credentials = {'username': username, 'password': password};
    try {
      final request = register
          ? client.post(
              _httpEndpoint('/register'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(credentials),
            )
          : client.post(_httpEndpoint('/login'), body: credentials);
      final resp = await request.timeout(const Duration(seconds: 6));
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      if (resp.statusCode == 200) {
        final token = data['access_token'];
        if (token is String && token.isNotEmpty) {
          _token = token;
          _username = username;
          try {
            final prefs = await SharedPreferences.getInstance();
            await Future.wait([
              prefs.setString('auth_token', token),
              prefs.setString('username', username),
            ]);
          } catch (_) {
            // Le compte reste disponible dans cette fenêtre.
          }
          return null;
        }
        // Les anciens serveurs demandent une connexion après l’inscription.
        if (register) return null;
      }
      return data['detail'] is String
          ? data['detail'] as String
          : 'Le serveur n’a pas validé la connexion.';
    } on TimeoutException {
      return _unreachable;
    } on http.ClientException {
      return _unreachable;
    } on FormatException {
      return 'L’adresse indiquée ne répond pas comme un serveur de messagerie.';
    } on TypeError {
      return 'La réponse du serveur est incorrecte.';
    } finally {
      client.close();
    }
  }

  /// Déconnecte et supprime les données locales.
  Future<void> logout() async {
    _token = null;
    _username = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    await prefs.remove('username');
  }
}
