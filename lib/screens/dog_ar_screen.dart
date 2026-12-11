import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

class DogArScreen extends StatefulWidget {
  final String dogName;

  const DogArScreen({super.key, required this.dogName});

  static String? modelAssetForDog(String name) {
    final normalized = name.trim().toLowerCase();
    if (normalized == 'arenita') return 'assets/models/arenita.glb';
    if (normalized == 'tuco') return 'assets/models/tuco.glb';
    if (normalized == 'oso') return 'assets/models/oso.glb';
    if (normalized == 'lobo') return 'assets/models/lobo.glb';
    if (normalized == 'batman') return 'assets/models/batman.glb';
    if (normalized == 'tigre') return 'assets/models/tigre.glb';
    return null;
  }

  static String? modelLabelForDog(String name) {
    final normalized = name.trim().toLowerCase();
    if (normalized == 'arenita') return 'Modelo 2 · Arenita';
    if (normalized == 'tuco') return 'Modelo 1 · Tuco';
    if (normalized == 'oso') return 'Modelo 3 · Oso';
    if (normalized == 'lobo') return 'Modelo 4 · Lobo';
    if (normalized == 'batman') return 'Modelo 5 · Batman';
    if (normalized == 'tigre') return 'Modelo 6 · Tigre';
    return null;
  }

  static String animationNameForDog(String name) =>
      name.trim().toLowerCase() == 'tigre' ? 'Walk' : 'Trot';

  static String movementNameForDog(String name) =>
      name.trim().toLowerCase() == 'tigre' ? 'caminata' : 'trote';

  @override
  State<DogArScreen> createState() => _DogArScreenState();
}

class _DogArScreenState extends State<DogArScreen> {
  String? get _modelPath => DogArScreen.modelAssetForDog(widget.dogName);
  String? get _modelLabel => DogArScreen.modelLabelForDog(widget.dogName);
  String get _animationName =>
      DogArScreen.animationNameForDog(widget.dogName);
  String get _movementName =>
      DogArScreen.movementNameForDog(widget.dogName);

  bool _playing = true;

  List<String> get _arModes => switch (defaultTargetPlatform) {
        TargetPlatform.android => const ['scene-viewer'],
        TargetPlatform.iOS => const ['quick-look'],
        _ => const ['webxr'],
      };

  @override
  Widget build(BuildContext context) {
    final modelPath = _modelPath;
    final modelLabel = _modelLabel;
    if (modelPath == null || modelLabel == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Vista 3D')),
        body: const Center(
          child: Text('Este can todavía no tiene un modelo 3D asignado.'),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text('$modelLabel en 3D'),
        backgroundColor: const Color(0xFFF8FAFC),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Chip(
                avatar: const Icon(Icons.pets, size: 18),
                label: Text(modelLabel),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
          Expanded(
            child: ModelViewer(
              key: ValueKey('${widget.dogName}-$_playing'),
              src: modelPath,
              alt: '$modelLabel en 3D',
              ar: true,
              arModes: _arModes,
              autoRotate: true,
              cameraControls: true,
              autoPlay: _playing,
              animationName: _playing ? _animationName : null,
              backgroundColor: const Color(0xFFF8FAFC),
              scale: '0.5 0.5 0.5',
              loading: Loading.eager,
              reveal: Reveal.auto,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              children: [
                OutlinedButton.icon(
                  onPressed: () => setState(() => _playing = !_playing),
                  icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                  label: Text(
                    _playing
                        ? 'Pausar $_movementName'
                        : 'Reproducir $_movementName',
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'El modelo incluye una animación de $_movementName. En Android, '
                  'pulsa el icono AR del visor; Scene Viewer necesita la app '
                  'de Google y Servicios de Google Play para RA (ARCore).',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
