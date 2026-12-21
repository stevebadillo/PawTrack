import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../widgets/profile_button.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

class DogArScreen extends StatefulWidget {
  final String dogName;

  final AppUser? user; // Para mostrar el botón de perfil
  const DogArScreen({super.key, required this.dogName, this.user});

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
    if (normalized == 'arenita') return 'Arenita';
    if (normalized == 'tuco') return 'Tuco';
    if (normalized == 'oso') return 'Oso';
    if (normalized == 'lobo') return 'Lobo';
    if (normalized == 'batman') return 'Batman';
    if (normalized == 'tigre') return 'Tigre';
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

  // Control del visor 3D. Lo usamos para pausar o reanudar la animación
  // sin volver a cargar el modelo (antes se recargaba todo y daba lag).
  WebViewController? _visor;

  void _cambiarAnimacion() {
    final reproducir = !_playing;
    setState(() => _playing = reproducir);
    _visor?.runJavaScript(
      "document.querySelector('model-viewer').${reproducir ? 'play()' : 'pause()'}",
    );
  }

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
        actions: [
          if (widget.user != null)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: ProfileButton(user: widget.user!, size: 36),
            ),
        ],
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
              key: ValueKey(widget.dogName),
              onWebViewCreated: (controller) => _visor = controller,
              src: modelPath,
              alt: '$modelLabel en 3D',
              ar: true,
              arModes: _arModes,
              autoRotate: true,
              cameraControls: true,
              autoPlay: true,
              animationName: _animationName,
              backgroundColor: const Color(0xFFF8FAFC),
              // El perro se coloca apoyado en el suelo al usar AR.
              arPlacement: ArPlacement.floor,
              loading: Loading.eager,
              reveal: Reveal.auto,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              children: [
                OutlinedButton.icon(
                  onPressed: _cambiarAnimacion,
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
