import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/models.dart';
import 'data_service.dart';

class CommunityReactionOption {
  final String key;
  final String emoji;
  final String label;

  const CommunityReactionOption(this.key, this.emoji, this.label);
}

class CommunityChatService {
  static final _messages =
      FirebaseFirestore.instance.collection('comunidad_mensajes');

  static const List<CommunityReactionOption> reactionOptions = [
    CommunityReactionOption('paw', '🐾', 'Huella'),
    CommunityReactionOption('heart', '❤️', 'Me encanta'),
    CommunityReactionOption('like', '👍', 'De acuerdo'),
    CommunityReactionOption('laugh', '😂', 'Jaja'),
    CommunityReactionOption('care', '🙏', 'Apoyo'),
  ];

  static String emojiFor(String key) {
    for (final option in reactionOptions) {
      if (option.key == key) return option.emoji;
    }
    return key;
  }

  static Stream<List<CommunityMessage>> watchMessages() => _messages
      .orderBy('createdAt', descending: true)
      .limit(80)
      .snapshots()
      .map((snapshot) =>
          snapshot.docs.map(CommunityMessage.fromDoc).toList(growable: false));

  static Future<void> sendMessage({
    required AppUser sender,
    required String text,
    Uint8List? imageBytes,
    CommunityMessage? replyTo,
  }) async {
    final cleanText = text.trim();
    final hasImage = imageBytes != null && imageBytes.isNotEmpty;
    if (cleanText.isEmpty && !hasImage) return;
    if (cleanText.length > 500) {
      throw ArgumentError('El mensaje no puede superar los 500 caracteres.');
    }

    String? imageUrl;
    if (hasImage) {
      imageUrl = await DataService.uploadPhoto(
        imageBytes,
        'comunidad',
        filename:
            'comunidad_${sender.uid}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
    }

    final cleanName = sender.name.trim();
    final data = <String, dynamic>{
      'senderId': sender.uid,
      'senderName': cleanName.isEmpty
          ? (sender.isStaff ? 'Personal' : 'Estudiante')
          : cleanName,
      'senderRole': sender.role,
      'text': cleanText,
      if (imageUrl != null && imageUrl.isNotEmpty) 'imageUrl': imageUrl,
      'createdAt': FieldValue.serverTimestamp(),
    };
    if (replyTo != null) {
      final replyPreviewSource =
          replyTo.text.isEmpty && replyTo.hasImage ? '📷 Foto' : replyTo.text;
      data.addAll({
        'replyToId': replyTo.id,
        'replyToName': replyTo.senderName,
        'replyToText': replyPreviewSource.length > 100
            ? '${replyPreviewSource.substring(0, 97)}…'
            : replyPreviewSource,
      });
    }
    await _messages.add(data);
  }

  static Future<void> editMessage({
    required CommunityMessage message,
    required AppUser sender,
    required String newText,
  }) async {
    if (message.senderId != sender.uid) {
      throw StateError('Solo puedes editar tus propios mensajes.');
    }
    final cleanText = newText.trim();
    if (cleanText.isEmpty && !message.hasImage) {
      throw ArgumentError('El mensaje no puede quedar vacío.');
    }
    if (cleanText.length > 500) {
      throw ArgumentError('El mensaje no puede superar los 500 caracteres.');
    }
    await _messages.doc(message.id).update({
      'text': cleanText,
      'editedAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> toggleReaction({
    required CommunityMessage message,
    required String userId,
    required String reactionKey,
  }) async {
    final currentUsers = message.reactions[reactionKey] ?? const <String>[];
    final hasReacted = currentUsers.contains(userId);
    await _messages.doc(message.id).update({
      'reactions.$reactionKey': hasReacted
          ? FieldValue.arrayRemove([userId])
          : FieldValue.arrayUnion([userId]),
    });
  }

  static Future<void> deleteMessage({
    required CommunityMessage message,
    required AppUser sender,
  }) async {
    if (!sender.isStaff && message.senderId != sender.uid) {
      throw StateError('Solo puedes eliminar tus propios mensajes.');
    }
    await _messages.doc(message.id).delete();
  }
}
