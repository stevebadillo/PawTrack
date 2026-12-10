import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/models.dart';

class CommunityChatService {
  static final _messages =
      FirebaseFirestore.instance.collection('comunidad_mensajes');

  static Stream<List<CommunityMessage>> watchMessages() => _messages
      .orderBy('createdAt', descending: true)
      .limit(80)
      .snapshots()
      .map((snapshot) =>
          snapshot.docs.map(CommunityMessage.fromDoc).toList(growable: false));

  static Future<void> sendMessage({
    required AppUser sender,
    required String text,
    CommunityMessage? replyTo,
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) return;
    if (cleanText.length > 500) {
      throw ArgumentError('El mensaje no puede superar los 500 caracteres.');
    }

    final data = <String, dynamic>{
      'senderId': sender.uid,
      'senderName':
          sender.name.trim().isEmpty ? 'Estudiante' : sender.name.trim(),
      'text': cleanText,
      'createdAt': FieldValue.serverTimestamp(),
    };
    if (replyTo != null) {
      data.addAll({
        'replyToId': replyTo.id,
        'replyToName': replyTo.senderName,
        'replyToText': replyTo.text.length > 100
            ? '${replyTo.text.substring(0, 97)}…'
            : replyTo.text,
      });
    }
    await _messages.add(data);
  }

  static Future<void> deleteMessage({
    required CommunityMessage message,
    required AppUser sender,
  }) async {
    if (message.senderId != sender.uid) {
      throw StateError('Solo puedes eliminar tus propios mensajes.');
    }
    await _messages.doc(message.id).delete();
  }
}
