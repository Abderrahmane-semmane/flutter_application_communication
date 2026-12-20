import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart' as pc;

String encodeRsaInteger(BigInt value) {
  final hex = value.toRadixString(16);
  final padded = hex.length.isOdd ? '0$hex' : hex;

  final bytes = Uint8List(padded.length ~/ 2);

  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = int.parse(padded.substring(i * 2, i * 2 + 2), radix: 16);
  }

  return base64Url.encode(bytes);
}

Map<String, String> generateRsaKeyPair(Object? _) {
  final random = Random.secure();

  final seed = Uint8List.fromList(
    List<int>.generate(32, (_) => random.nextInt(256)),
  );

  final secureRandom = pc.SecureRandom('Fortuna')..seed(pc.KeyParameter(seed));

  final generator = pc.RSAKeyGenerator()
    ..init(
      pc.ParametersWithRandom(
        pc.RSAKeyGeneratorParameters(BigInt.parse('65537'), 2048, 64),
        secureRandom,
      ),
    );

  final pair = generator.generateKeyPair();

  final publicKey = pair.publicKey as pc.RSAPublicKey;
  final privateKey = pair.privateKey as pc.RSAPrivateKey;

  return {
    'n': encodeRsaInteger(publicKey.modulus!),
    'e': encodeRsaInteger(publicKey.publicExponent!),
    'd': encodeRsaInteger(privateKey.privateExponent!),
    'p': encodeRsaInteger(privateKey.p!),
    'q': encodeRsaInteger(privateKey.q!),
  };
}
