import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:pointycastle/export.dart' as pc;

import 'chat_service.dart';
import 'crypto_service.dart';

typedef CryptoDemoCheck = ({
  String title,
  String expected,
  String detail,
  bool passed,
});
typedef CryptoDemoReport = ({String packet, List<CryptoDemoCheck> checks});

Future<CryptoDemoReport> runCryptoDemo(String text) async {
  final sender = CryptoService.ephemeral();
  final recipient = CryptoService.ephemeral();
  await Future.wait([sender.generateKeyPair(), recipient.generateKeyPair()]);
  final publicKey = sender.decodePublicKey(recipient.encodePublicKey());
  final message = ChatMessage.text(text).encode();
  final context = ChatService.messageContext('alice', 'bob', '1');
  final packet = await sender.encryptMessage(message, publicKey, context);
  final decoded = await recipient.decryptMessage(
    packet.key,
    packet.data,
    context,
  );
  final recovered = ChatMessage.decode(decoded).text;

  // The GCM payload is nonce (12 bytes), ciphertext, then tag (16 bytes).
  final changed = base64.decode(packet.data);
  changed[12] ^= 1;
  final changedData = base64.encode(changed);
  final changedContext = ChatService.messageContext('alice', 'bob', '2');
  final repeated = await sender.encryptMessage(message, publicKey, context);

  return (
    packet: const JsonEncoder.withIndent('  ').convert({
      'type': 'message',
      'from': 'alice',
      'id': '1',
      'encrypted_session_key': packet.key,
      'data': packet.data,
    }),
    checks: [
      (
        title: 'Paquet intact',
        expected: 'Texte récupéré',
        detail: 'Texte déchiffré par Bob → $recovered',
        passed: recovered == text,
      ),
      (
        title: 'Contenu altéré',
        expected: 'Altération détectée',
        detail:
            'Un bit du texte chiffré change. AES-GCM vérifie son intégrité.',
        passed: await _failsGcm(
          recipient.decryptMessage(packet.key, changedData, context),
        ),
      ),
      (
        title: 'Identifiant modifié',
        expected: 'Identifiant rejeté',
        detail:
            'L’identifiant passe de 1 à 2. AES-GCM vérifie aussi ce contexte.',
        passed: await _failsGcm(
          recipient.decryptMessage(packet.key, packet.data, changedContext),
        ),
      ),
      (
        title: 'Mauvaise clé privée',
        expected: 'Déchiffrement refusé',
        detail: 'Alice tente de déchiffrer le paquet destiné à Bob.',
        passed: await _failsRsa(
          sender.decryptMessage(packet.key, packet.data, context),
        ),
      ),
      (
        title: 'Même texte chiffré deux fois',
        expected: 'Données chiffrées différentes',
        detail: 'On compare les deux champs data. Ils doivent être différents.',
        passed: repeated.data != packet.data,
      ),
    ],
  );
}

Future<bool> _failsGcm(Future<List<int>> decryption) async {
  try {
    await decryption;
    return false;
  } on SecretBoxAuthenticationError {
    return true;
  }
}

Future<bool> _failsRsa(Future<List<int>> decryption) async {
  try {
    await decryption;
    return false;
  } on pc.InvalidCipherTextException {
    return true;
  } on ArgumentError {
    // PointyCastle can reject the RSA integer before running OAEP validation.
    return true;
  }
}
