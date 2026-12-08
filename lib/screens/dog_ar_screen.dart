import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

class DogArScreen extends StatefulWidget {
  final String dogName;

  const DogArScreen({super.key, required this.dogName});

  @override
  State<DogArScreen> createState() => _DogArScreenState();
}

class _DogArScreenState extends State<DogArScreen> {
  static const _models = <String, String>{
    'Kurt': 'assets/models/kurt.glb',
    'Golden retriever': 'assets/models/golden_retriever.glb',
  };

  late String _selectedModel =
      widget.dogName.toLowerCase().contains('golden')
          ? 'Golden retriever'
          : 'Kurt';
  bool _playing = true;

  List<String> get _arModes => switch (defaultTargetPlatform) {
        TargetPlatform.android => const ['scene-viewer'],
        TargetPlatform.iOS => const ['quick-look'],
        _ => const ['webxr'],
      };

  @override
  Widget build(BuildContext context) {
    final modelPath = _models[_selectedModel]!;
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text('$_selectedModel en 3D'),
        backgroundColor: const Color(0xFFF8FAFC),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                const Text('Modelo',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(width: 12),
                Expanded(
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'Kurt', label: Text('Kurt')),
                      ButtonSegment(
                        value: 'Golden retriever',
                        label: Text('Golden'),
                      ),
                    ],
                    selected: {_selectedModel},
                    onSelectionChanged: (selection) => setState(() {
                      _selectedModel = selection.first;
                      _playing = true;
                    }),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ModelViewer(
              key: ValueKey('$_selectedModel-$_playing'),
              src: modelPath,
              alt: 'Modelo 3D animado de $_selectedModel',
              ar: true,
              arModes: _arModes,
              autoRotate: true,
              cameraControls: true,
              autoPlay: _playing,
              animationName: _playing ? 'Trot' : null,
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
                  label: Text(_playing ? 'Pausar trote' : 'Reproducir trote'),
                ),
                const SizedBox(height: 6),
                const Text(
                  'El modelo incluye una animación de trote. En Android, '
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
