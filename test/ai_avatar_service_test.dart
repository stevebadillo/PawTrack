import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pawtrack/models/models.dart';
import 'package:pawtrack/services/ai_avatar_service.dart';

Dog _dog({String photoUrl = ''}) => Dog(
      id: 'abc123',
      name: 'Firulais',
      sex: 'Hembra',
      color: 'Café',
      description: '',
      photoUrl: photoUrl,
      hasRedCollar: true,
      createdAt: DateTime(2026),
      breedAnalysis: const [
        BreedPrediction(id: 'b', name: 'Labrador', score: .8)
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const photoUrl = 'https://example.com/foto.png';
  final photo = File('assets/images/logo.png').readAsBytesSync();
  Future<String?> token() async => 'token-de-prueba';

  test('identifica y exige una foto de referencia', () async {
    expect(AiAvatarService.usesPhoto(_dog(photoUrl: photoUrl)), isTrue);
    expect(AiAvatarService.usesPhoto(_dog()), isFalse);
    await expectLater(
        AiAvatarService.generate(_dog()),
        throwsA(isA<AiAvatarException>()
            .having((e) => e.message, 'mensaje', contains('foto'))));
  });

  test('descarga la foto y devuelve la imagen del generador autenticado',
      () async {
    final client = MockClient((request) async {
      if (request.method == 'GET') return http.Response.bytes(photo, 200);
      expect(request.method, 'POST');
      expect(request.headers['Authorization'], 'Bearer token-de-prueba');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['action'], 'dogAvatar');
      expect(base64Decode(body['imageBase64'] as String), isNotEmpty);
      return http.Response.bytes([1, 2, 3], 200,
          headers: {'content-type': 'image/png'});
    });
    final bytes = await AiAvatarService.generate(_dog(photoUrl: photoUrl),
        client: client, tokenProvider: token);
    expect(bytes, [1, 2, 3]);
  });

  test('informa el error HTTP del generador', () async {
    final client = MockClient((request) async => request.method == 'GET'
        ? http.Response.bytes(photo, 200)
        : http.Response('slow down', 429));
    await expectLater(
        AiAvatarService.generate(_dog(photoUrl: photoUrl),
            client: client, tokenProvider: token),
        throwsA(isA<AiAvatarException>()
            .having((e) => e.message, 'mensaje', contains('429'))));
  });

  test('rechaza una respuesta del generador que no es imagen', () async {
    final client = MockClient((request) async => request.method == 'GET'
        ? http.Response.bytes(photo, 200)
        : http.Response('{}', 200,
            headers: {'content-type': 'application/json'}));
    await expectLater(
        AiAvatarService.generate(_dog(photoUrl: photoUrl),
            client: client, tokenProvider: token),
        throwsA(isA<AiAvatarException>()
            .having((e) => e.message, 'mensaje', contains('HTTP 200'))));
  });
}
