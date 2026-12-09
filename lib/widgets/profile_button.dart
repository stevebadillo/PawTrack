import 'package:flutter/material.dart';

import '../models/models.dart';
import '../screens/settings_screen.dart';
import 'profile_avatar.dart';

// Botón redondo con la foto/avatar del usuario (arriba a la derecha).
// Es el mismo que se ve en Inicio. Al tocarlo abre el perfil (Configuraciones).
class ProfileButton extends StatelessWidget {
  final AppUser user;
  final double size;

  const ProfileButton({super.key, required this.user, this.size = 40});

  void _openProfile(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: const Color(0xFFF4F7FF),
          appBar: AppBar(
            title: const Text('Mi perfil'),
            backgroundColor: const Color(0xFFF4F7FF),
          ),
          body: SettingsScreen(user: user),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openProfile(context),
      child: Tooltip(
        message: 'Mi perfil',
        child: ProfileAvatar(uid: user.uid, fallbackName: user.name, size: size),
      ),
    );
  }
}
