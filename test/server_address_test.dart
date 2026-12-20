import 'package:flutter_application_communication/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Une adresse sans port utilise le port local de la messagerie', () {
    expect(
      AuthService.serverUri('127.0.0.1').toString(),
      'ws://127.0.0.1:8000/ws',
    );
    expect(
      AuthService.serverUri('localhost').toString(),
      'ws://localhost:8000/ws',
    );
  });

  test('Un port explicite et une URL sécurisée sont conservés', () {
    expect(
      AuthService.serverUri('127.0.0.1:80').toString(),
      'ws://127.0.0.1:80/ws',
    );
    expect(
      AuthService.serverUri('wss://localhost/ws').toString(),
      'wss://localhost/ws',
    );
    expect(AuthService.serverUri('127.0.0.1:99999'), isNull);
  });
}
