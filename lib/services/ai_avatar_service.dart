import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../models/models.dart';
import 'data_service.dart';

class AiAvatarException implements Exception {
  final String message;
  const AiAvatarException(this.message);
  @override
  String toString() => message;
}

class AiAvatarService {
  AiAvatarService._();

  static const _endpoint =
      'https://pawtrack-breed-api.steveajedrez5.workers.dev/';

  static bool usesPhoto(Dog dog) => dog.photoUrl.isNotEmpty;

  /// Solicita una caricatura del can a Workers AI usando su foto real.
  static Future<Uint8List> generate(Dog dog,
      {http.Client? client, Future<String?> Function()? tokenProvider}) async {
    if (dog.photoUrl.isEmpty) {
      throw const AiAvatarException('Este can todavía no tiene una foto.');
    }
    final ownedClient = client ?? http.Client();
    try {
      final photoResponse = await ownedClient
          .get(Uri.parse(dog.photoUrl))
          .timeout(const Duration(seconds: 30));
      if (photoResponse.statusCode != 200 || photoResponse.bodyBytes.isEmpty) {
        throw const AiAvatarException('No se pudo descargar la foto del can.');
      }
      final preparedPhoto =
          await _resizeReferencePhoto(photoResponse.bodyBytes);
      return await _requestAvatar(
        preparedPhoto,
        action: 'dogAvatar',
        client: ownedClient,
        tokenProvider: tokenProvider,
      );
    } finally {
      if (client == null) ownedClient.close();
    }
  }

  /// Convierte una foto de perfil en avatar manteniendo la especie de la imagen.
  static Future<Uint8List> avatarFromPhoto(
    Uint8List photo, {
    http.Client? client,
    Future<String> Function(Uint8List bytes)? upload,
  }) async {
    final preparedPhoto = await _resizeReferencePhoto(photo);
    return _requestAvatar(preparedPhoto,
        action: 'profileAvatar', client: client);
  }

  static Future<Uint8List> _requestAvatar(
    Uint8List photo, {
    required String action,
    http.Client? client,
    Future<String?> Function()? tokenProvider,
  }) async {
    final token = tokenProvider == null
        ? await FirebaseAuth.instance.currentUser?.getIdToken()
        : await tokenProvider();
    if (token == null) {
      throw const AiAvatarException('Inicia sesión para generar un avatar.');
    }
    final ownedClient = client ?? http.Client();
    try {
      final response = await ownedClient
          .post(
            Uri.parse(_endpoint),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'action': action,
              'imageBase64': base64Encode(photo),
            }),
          )
          .timeout(const Duration(seconds: 120));
      final contentType = response.headers['content-type'] ?? '';
      if (response.statusCode != 200 || !contentType.startsWith('image/')) {
        var message =
            'No se pudo generar el avatar (HTTP ${response.statusCode}).';
        try {
          final body = jsonDecode(response.body);
          if (body is Map<String, dynamic> && body['error'] is String) {
            message = body['error'] as String;
          }
        } catch (_) {
          // Keep the readable status message when the Worker has no JSON body.
        }
        throw AiAvatarException(message);
      }
      if (response.bodyBytes.isEmpty) {
        throw const AiAvatarException('Cloudflare no devolvió una imagen.');
      }
      return response.bodyBytes;
    } on TimeoutException {
      throw const AiAvatarException(
        'La generación tardó demasiado. Comprueba la conexión e inténtalo otra vez.',
      );
    } on AiAvatarException {
      rethrow;
    } catch (error) {
      throw AiAvatarException('No se pudo conectar con el generador: $error');
    } finally {
      if (client == null) ownedClient.close();
    }
  }

  /// Workers AI acepta imágenes de referencia menores de 512 × 512 píxeles.
  /// Se escala proporcionalmente para conservar al can completo.
  static Future<Uint8List> _resizeReferencePhoto(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      try {
        final image = frame.image;
        final largestSide =
            image.width > image.height ? image.width : image.height;
        final scale = largestSide >= 480 ? 480 / largestSide : 1.0;
        final width = (image.width * scale).round().clamp(1, 480).toInt();
        final height = (image.height * scale).round().clamp(1, 480).toInt();
        final pngCodec = await ui.instantiateImageCodec(
          bytes,
          targetWidth: width,
          targetHeight: height,
        );
        try {
          final resized = await pngCodec.getNextFrame();
          try {
            final data = await resized.image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            if (data == null) {
              throw const AiAvatarException('No se pudo preparar la foto.');
            }
            return data.buffer
                .asUint8List(data.offsetInBytes, data.lengthInBytes);
          } finally {
            resized.image.dispose();
          }
        } finally {
          pngCodec.dispose();
        }
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  /// Genera la imagen, la guarda en Cloudinary y actualiza la ficha del can.
  static Future<String> generateAndSave(Dog dog) async {
    final bytes = await generate(dog);
    final url = await DataService.uploadPhoto(
      bytes,
      'avatares_ia',
      filename: 'avatar_${dog.id}_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await DataService.updateDog(dog.id, {'aiAvatarUrl': url});
    return url;
  }
}
