import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/avatar_service.dart';

class ProfileAvatar extends StatelessWidget {
  final String uid;
  final String fallbackName;
  final double size;

  const ProfileAvatar({
    super.key,
    required this.uid,
    required this.fallbackName,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('usuarios')
          .doc(uid)
          .snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() ?? const <String, dynamic>{};
        final savedBase64 = data['avatarBase64'] as String?;
        if (savedBase64 != null && savedBase64.isNotEmpty) {
          try {
            final bytes = base64Decode(savedBase64);
            return _image(
              Image.memory(
                bytes,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _fallback(),
              ),
            );
          } on FormatException {
            return _fallback();
          }
        }

        final savedUrl = data['avatarUrl'] as String?;
        if (savedUrl != null && savedUrl.isNotEmpty) {
          return _image(
            Image.network(
              savedUrl,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _fallback(),
            ),
          );
        }

        final style = data['avatarStyle'] as String?;
        final seed = data['avatarSeed'] as String?;
        return _image(
          Image.network(
            AvatarService.userAvatarUrl(
              seed: seed?.isNotEmpty == true ? seed! : uid,
              style: style,
              size: size.round() * 2,
            ),
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _fallback(),
          ),
        );
      },
    );
  }

  Widget _image(Widget image) => ClipOval(child: image);

  Widget _fallback() => ClipOval(
        child: Container(
          width: size,
          height: size,
          color: const Color(0xFFEAF1FC),
          alignment: Alignment.center,
          child: Text(
            fallbackName.isNotEmpty ? fallbackName[0].toUpperCase() : 'U',
            style: const TextStyle(
              color: Color(0xFF0D3B73),
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
}
