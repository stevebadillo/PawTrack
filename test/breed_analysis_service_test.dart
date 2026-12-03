import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pawtrack/services/breed_analysis_service.dart';

void main() {
  test('termina con un error claro si el Worker no responde', () async {
    final pendingResponse = Completer<http.Response>();
    final client = MockClient((_) => pendingResponse.future);
    final image = await _imageBytes();

    await expectLater(
      BreedAnalysisService.analyze(
        image,
        client: client,
        tokenProvider: () async => 'test-token',
        requestTimeout: const Duration(milliseconds: 20),
      ),
      throwsA(
        isA<BreedAnalysisException>().having(
          (error) => error.message,
          'message',
          contains('tardó demasiado'),
        ),
      ),
    );
  });
}

Future<Uint8List> _imageBytes() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    const ui.Rect.fromLTWH(0, 0, 200, 200),
    ui.Paint()..color = const ui.Color(0xFFFFFFFF),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(200, 200);
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) {
      throw StateError('No se pudo crear la imagen de prueba.');
    }
    return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  } finally {
    image.dispose();
    picture.dispose();
  }
}
