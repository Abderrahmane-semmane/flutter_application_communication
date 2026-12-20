import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_communication/services/chat_service.dart';
import 'package:flutter_application_communication/services/crypto_demo.dart';
import 'package:flutter_application_communication/services/crypto_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('La démonstration valide les cinq scénarios cryptographiques', () async {
    const plaintext = 'Salut Bob, ceci est une démo !';
    final report = await runCryptoDemo(plaintext);
    final packet = jsonDecode(report.packet) as Map<String, dynamic>;

    expect(report.checks, hasLength(5));
    for (final check in report.checks) {
      expect(check.passed, isTrue, reason: check.title);
    }
    expect(report.checks.first.detail, contains(plaintext));
    expect(report.packet, isNot(contains(plaintext)));
    expect(
      base64.decode(packet['encrypted_session_key'] as String),
      hasLength(256),
    );
    expect(
      base64.decode(packet['data'] as String),
      hasLength(12 + ChatMessage.text(plaintext).encode().length + 16),
    );
  });

  test('Deux clients échangent du texte et une photo chiffrés', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final alice = CryptoService('alice');
    final bob = CryptoService('bob');
    await alice.generateKeyPair();
    await bob.generateKeyPair();
    final publicKey = alice.decodePublicKey(bob.encodePublicKey());
    final context = utf8.encode('["alice","bob","1"]');

    final text = ChatMessage.text('Salut Bob 👋');
    final encrypted = await alice.encryptMessage(
      text.encode(),
      publicKey,
      context,
    );
    final clear = await bob.decryptMessage(
      encrypted.key,
      encrypted.data,
      context,
    );
    expect(ChatMessage.decode(clear).text, text.text);
    await expectLater(
      bob.decryptMessage(
        encrypted.key,
        encrypted.data,
        utf8.encode('autre contexte'),
      ),
      throwsA(anything),
    );

    final bytes = base64.decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAEElEQVR4nGP4z8AARAwQCgAf7gP9i18U1AAAAABJRU5ErkJggg==',
    );
    final photo = await alice.encryptMessage(
      ChatMessage.photo(bytes).encode(),
      publicKey,
      context,
    );
    final decoded = await bob.decryptMessage(photo.key, photo.data, context);
    final received = ChatMessage.decode(decoded).photo!;
    expect(received, orderedEquals(bytes));
    expect(received.buffer.asUint8List(), orderedEquals(bytes));
    final codec = await ui.instantiateImageCodec(received);
    final frame = await codec.getNextFrame();
    expect(frame.image.width, 2);
    expect(frame.image.height, 2);
    frame.image.dispose();
    codec.dispose();
    expect(photo.key, isNot(encrypted.key));
  });
}
