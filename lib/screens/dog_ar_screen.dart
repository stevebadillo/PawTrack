import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

class DogArScreen extends StatelessWidget {
  final String dogName;

  const DogArScreen({super.key, required this.dogName});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text('$dogName en 3D'),
        backgroundColor: const Color(0xFFF8FAFC),
      ),
      body: Column(
        children: [
          Expanded(
            child: ModelViewer(
              src: 'assets/models/kurt.glb',
              alt: 'Modelo caricaturesco animado de $dogName',
              ar: true,
              arModes: const ['scene-viewer', 'quick-look', 'webxr'],
              autoRotate: true,
              cameraControls: true,
              autoPlay: true,
              animationName: 'Trot',
              backgroundColor: const Color(0xFFF8FAFC),
              scale: '0.5 0.5 0.5',
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Text(
              'Gira o acerca el modelo. En un dispositivo compatible, usa el '
              'botón AR del visor para colocarlo en tu espacio.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF64748B)),
            ),
          ),
        ],
      ),
    );
  }
}
