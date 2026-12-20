/// Service de cryptographie — RSA-2048 + AES-256-GCM.
///
/// Flux de sécurité :
/// 1. Chaque client possède une paire RSA-2048.
/// 2. Chaque message utilise une nouvelle clé AES protégée par RSA-OAEP-SHA256.
/// 3. Les messages utilisent AES-256-GCM.
/// 4. Le serveur ne reçoit que des données chiffrées.

library;

import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pointycastle/export.dart' as pc;

import 'rsa_background_stub.dart'
    if (dart.library.js_interop) 'rsa_background_web.dart'
    as background;
import 'rsa_key_pair.dart';

class CryptoService {
  CryptoService(String account)
    : _storageKey = 'clipsync_rsa_v3_${base64Url.encode(utf8.encode(account))}';

  CryptoService.ephemeral() : _storageKey = null;

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static final AesGcm _aes = AesGcm.with256bits();
  static Future<Map<String, String>?>? _preparedKey;

  static void warmUpWebKey() {
    if (kIsWeb) _preparedKey ??= background.prepareRsaKey();
  }

  final String? _storageKey;
  pc.RSAPublicKey? _publicKey;
  pc.RSAPrivateKey? _privateKey;

  Future<bool> loadKeyPair() async {
    final storageKey = _storageKey;
    if (storageKey == null) return false;
    try {
      final stored = await _storage.read(key: storageKey);
      if (stored == null) return false;
      _install(
        (jsonDecode(stored) as Map<String, dynamic>).cast<String, String>(),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> generateKeyPair() async {
    final storageKey = _storageKey;
    final prepared = storageKey == null ? null : _preparedKey;
    if (storageKey != null) _preparedKey = null;
    final fromBrowser = await (prepared ?? background.prepareRsaKey());
    final data =
        fromBrowser ??
        await compute<Object?, Map<String, String>>(generateRsaKeyPair, null);
    _install(data);
    if (storageKey == null) return;
    try {
      await _storage.write(key: storageKey, value: jsonEncode(data));
    } catch (_) {
      // The current session can use the in-memory key pair.
    }
  }

  void _install(Map<String, String> data) {
    final modulus = _b64ToBigInt(data['n']!);
    _privateKey = pc.RSAPrivateKey(
      modulus,
      _b64ToBigInt(data['d']!),
      _b64ToBigInt(data['p']!),
      _b64ToBigInt(data['q']!),
    );
    _publicKey = pc.RSAPublicKey(modulus, _b64ToBigInt(data['e']!));
  }

  /// Encode la clé publique au format JSON {n, e}.
  String encodePublicKey() {
    final key = _publicKey;
    if (key == null) {
      throw StateError('La clé publique RSA n’est pas initialisée.');
    }

    return jsonEncode({
      'n': encodeRsaInteger(key.modulus!),
      'e': encodeRsaInteger(key.publicExponent!),
    });
  }

  /// Décode une clé publique reçue d'un autre client.
  pc.RSAPublicKey decodePublicKey(String jsonStr) {
    final data = jsonDecode(jsonStr) as Map<String, dynamic>;

    return pc.RSAPublicKey(
      _b64ToBigInt(data['n'] as String),
      _b64ToBigInt(data['e'] as String),
    );
  }

  Future<({String key, String data})> encryptMessage(
    Uint8List plaintext,
    pc.RSAPublicKey recipient,
    List<int> context,
  ) async {
    final secret = await _aes.newSecretKey();
    final box = await _aes.encrypt(plaintext, secretKey: secret, aad: context);
    final rsa = pc.OAEPEncoding.withSHA256(pc.RSAEngine())
      ..init(true, pc.PublicKeyParameter<pc.RSAPublicKey>(recipient));
    final key = rsa.process(Uint8List.fromList(await secret.extractBytes()));
    return (key: base64.encode(key), data: base64.encode(box.concatenation()));
  }

  Future<Uint8List> decryptMessage(
    String encryptedKey,
    String ciphertext,
    List<int> context,
  ) async {
    final privateKey = _privateKey;
    if (privateKey == null) throw StateError('Clé privée indisponible.');
    final rsa = pc.OAEPEncoding.withSHA256(pc.RSAEngine())
      ..init(false, pc.PrivateKeyParameter<pc.RSAPrivateKey>(privateKey));
    final key = rsa.process(base64.decode(encryptedKey));
    if (key.length != 32) {
      throw const FormatException('Clé AES de taille invalide.');
    }
    final box = SecretBox.fromConcatenation(
      base64.decode(ciphertext),
      nonceLength: 12,
      macLength: 16,
    );
    final clear = await _aes.decrypt(
      box,
      secretKey: SecretKey(key),
      aad: context,
    );
    return Uint8List.fromList(clear);
  }

  static BigInt _b64ToBigInt(String value) {
    final padded = value.padRight(((value.length + 3) ~/ 4) * 4, '=');

    final bytes = base64Url.decode(padded);
    if (bytes.isEmpty) return BigInt.zero;

    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

    return BigInt.parse(hex, radix: 16);
  }
}
