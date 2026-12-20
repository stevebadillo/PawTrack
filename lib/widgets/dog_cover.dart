import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/ai_avatar_service.dart';
import '../services/avatar_service.dart';
import '../services/data_service.dart';

/// Foto de portada del can (como en Facebook).
/// - La foto ocupa todo el ancho. El personal puede moverla hacia arriba
///   o abajo con "Mover foto" y guardar la posición.
/// - Abajo va el avatar con IA en un círculo pequeño, el nombre y el collar rojo.
/// - Al tocar el círculo se ve el avatar en grande y el personal puede regenerarlo.
class DogCover extends StatefulWidget {
  final Dog dog;
  final bool isStaff;

  const DogCover({super.key, required this.dog, required this.isStaff});

  @override
  State<DogCover> createState() => _DogCoverState();
}

class _DogCoverState extends State<DogCover> {
  static const double _height = 260;

  bool _moving = false; // true mientras se está acomodando la foto
  late double _alignY; // -1 = se ve la parte de arriba, 1 = la de abajo

  @override
  void initState() {
    super.initState();
    _alignY = widget.dog.coverAlignY;
  }

  @override
  void didUpdateWidget(DogCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Si llega un dato nuevo de Firestore y no estamos moviendo la foto, lo usamos.
    if (!_moving) _alignY = widget.dog.coverAlignY;
  }

  Future<void> _savePosition() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await DataService.updateDog(widget.dog.id, {'coverAlignY': _alignY});
      messenger.showSnackBar(
          const SnackBar(content: Text('Posición de la portada guardada.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('No se pudo guardar: $e')));
    }
    if (mounted) setState(() => _moving = false);
  }

  void _cancelMove() {
    setState(() {
      _moving = false;
      _alignY = widget.dog.coverAlignY;
    });
  }

  String get _avatarUrl => widget.dog.aiAvatarUrl.isNotEmpty
      ? widget.dog.aiAvatarUrl
      : AvatarService.dogAvatarUrl(widget.dog, size: 400);

  void _openAvatar() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _AvatarSheet(
        dog: widget.dog,
        imageUrl: _avatarUrl,
        canGenerate: widget.isStaff,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.dog;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: _height,
        width: double.infinity,
        child: GestureDetector(
          // Solo se puede arrastrar cuando está activado "Mover foto"
          onVerticalDragUpdate: _moving
              ? (details) => setState(() {
                    _alignY = (_alignY - details.delta.dy / _height * 2)
                        .clamp(-1.0, 1.0);
                  })
              : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Foto de fondo
              d.photoUrl.isNotEmpty
                  ? Image.network(
                      d.photoUrl,
                      fit: BoxFit.cover,
                      alignment: Alignment(0, _alignY),
                      errorBuilder: (_, __, ___) => _placeholder(),
                    )
                  : _placeholder(),
              // Sombra de abajo hacia arriba para que el texto se lea
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.center,
                      colors: [Color(0xCC0B2545), Color(0x000B2545)],
                    ),
                  ),
                ),
              ),

              // Botones para mover la foto (solo personal y si hay foto)
              if (widget.isStaff && d.photoUrl.isNotEmpty)
                Positioned(
                  top: 12,
                  right: 12,
                  child: _moving
                      ? Row(
                          children: [
                            _chipButton('Cancelar', Icons.close, _cancelMove),
                            const SizedBox(width: 8),
                            _chipButton('Guardar', Icons.check, _savePosition),
                          ],
                        )
                      : _chipButton('Mover foto', Icons.open_with,
                          () => setState(() => _moving = true)),
                ),
              if (_moving)
                const Center(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color(0x990B2545),
                        borderRadius: BorderRadius.all(Radius.circular(20)),
                      ),
                      child: Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        child: Text(
                          'Arrastra la foto hacia arriba o abajo',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ),

              // Avatar con IA + nombre + collar rojo
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: _openAvatar,
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFFEAF1FC),
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                        child: ClipOval(
                          child: Image.network(
                            _avatarUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(
                                Icons.pets,
                                color: Color(0xFF93C5FD)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            d.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                          if (d.hasRedCollar) ...[
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.circle,
                                      color: Color(0xFFDC2626), size: 8),
                                  SizedBox(width: 6),
                                  Text(
                                    'Collar rojo',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF0B2545),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chipButton(String label, IconData icon, VoidCallback onTap) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: const Color(0xFF0D3B73)),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0D3B73),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      color: const Color(0xFFF1F5FB),
      child: const Center(
        child: Icon(Icons.pets, size: 70, color: Color(0xFF93C5FD)),
      ),
    );
  }
}

/// Ventana que se abre al tocar el círculo: avatar grande y botón para regenerar.
class _AvatarSheet extends StatefulWidget {
  final Dog dog;
  final String imageUrl;
  final bool canGenerate;

  const _AvatarSheet({
    required this.dog,
    required this.imageUrl,
    required this.canGenerate,
  });

  @override
  State<_AvatarSheet> createState() => _AvatarSheetState();
}

class _AvatarSheetState extends State<_AvatarSheet> {
  bool _generating = false;

  Future<void> _generate() async {
    setState(() => _generating = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await AiAvatarService.generateAndSave(widget.dog);
      navigator.pop();
      messenger.showSnackBar(
          const SnackBar(content: Text('Avatar con IA guardado.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasAvatar = widget.dog.aiAvatarUrl.isNotEmpty;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Avatar con IA de ${widget.dog.name}',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0B2545),
              ),
            ),
            const SizedBox(height: 16),
            ClipOval(
              child: SizedBox(
                width: 200,
                height: 200,
                child: _generating
                    ? const ColoredBox(
                        color: Color(0xFFF1F5FB),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : Image.network(
                        widget.imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const ColoredBox(
                          color: Color(0xFFF1F5FB),
                          child: Icon(Icons.pets,
                              size: 60, color: Color(0xFF93C5FD)),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _generating
                  ? 'Generando… puede tardar hasta un minuto.'
                  : hasAvatar
                      ? 'Caricatura generada con Cloudflare AI'
                      : 'Todavía no tiene avatar con IA.',
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
            ),
            if (widget.canGenerate) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _generating ? null : _generate,
                icon: const Icon(Icons.auto_awesome, size: 18),
                label: Text(hasAvatar ? 'Regenerar avatar' : 'Generar avatar'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
