import 'package:flutter_test/flutter_test.dart';
import 'package:pawtrack/models/models.dart';
import 'package:pawtrack/services/ai_avatar_service.dart';

// El avatar con IA ahora se genera en el Worker de Cloudflare.
// Aquí solo probamos las reglas simples que no necesitan internet ni Firebase.
Dog _dog({String photoUrl = ''}) => Dog(
      id: 'abc123',
      name: 'Firulais',
      sex: 'Hembra',
      color: 'Café',
      description: '',
      photoUrl: photoUrl,
      hasRedCollar: true,
      createdAt: DateTime(2026),
    );

void main() {
  test('usesPhoto es verdadero solo si el can tiene foto', () {
    expect(AiAvatarService.usesPhoto(_dog()), isFalse);
    expect(AiAvatarService.usesPhoto(_dog(photoUrl: 'https://x/foto.jpg')), isTrue);
  });

  test('sin foto avisa con un mensaje claro', () {
    expect(AiAvatarService.generate(_dog()), throwsA(isA<AiAvatarException>()));
  });
}
