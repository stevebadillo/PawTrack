import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/models.dart';
import '../services/community_chat_service.dart';

class CommunityScreen extends StatefulWidget {
  final AppUser user;
  const CommunityScreen({super.key, required this.user});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  final _composer = TextEditingController();
  final _focusNode = FocusNode();
  late final Stream<List<CommunityMessage>> _messages =
      CommunityChatService.watchMessages();
  CommunityMessage? _replyTo;
  bool _sending = false;
  static const _navy = Color(0xFF0D2C50);
  static const _teal = Color(0xFF2BBFA3);

  @override
  void dispose() {
    _composer.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _prepareMessage(String text) {
    setState(() {
      _composer.text = text;
      _composer.selection = TextSelection.collapsed(offset: text.length);
    });
    _focusNode.requestFocus();
  }

  Future<void> _send() async {
    final text = _composer.text.trim();
    if (text.isEmpty || _sending) return;
    if (text.length > 500) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('El mensaje puede tener hasta 500 caracteres.')),
      );
      return;
    }

    setState(() => _sending = true);
    try {
      await CommunityChatService.sendMessage(
        sender: widget.user,
        text: text,
        replyTo: _replyTo,
      );
      if (!mounted) return;
      setState(() {
        _composer.clear();
        _replyTo = null;
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo enviar el mensaje: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _deleteMessage(CommunityMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon:
            const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC4B5D)),
        title: const Text('Eliminar mensaje'),
        content: const Text('Este mensaje dejará de aparecer en La Manada.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC4B5D)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await CommunityChatService.deleteMessage(
        message: message,
        sender: widget.user,
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo eliminar: $error')),
        );
      }
    }
  }

  void _showCommunityGuidelines() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (context) => const Padding(
        padding: EdgeInsets.fromLTRB(22, 8, 22, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Un espacio para ayudarnos',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
            SizedBox(height: 10),
            Text(
              'Comparte información útil, cuida los datos personales y trata a cada integrante con respeto. No publiques teléfonos, direcciones ni información privada de terceros.',
              style: TextStyle(height: 1.45, color: Color(0xFF53657A)),
            ),
            SizedBox(height: 12),
            Text(
              'Los mensajes son visibles para estudiantes con cuenta en PawTrack. Puedes mantener pulsado uno de tus mensajes para eliminarlo.',
              style: TextStyle(height: 1.45, color: Color(0xFF53657A)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.user.isStaff) {
      return Scaffold(
        appBar: AppBar(title: const Text('La Manada')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(28),
            child: Text(
              'La Manada es un espacio de conversación para estudiantes.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF3F7FB),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF3F7FB),
        titleSpacing: 4,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF32C8A8), Color(0xFF1988A6)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(Icons.forum_rounded,
                  color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('La Manada',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                Text('Comunidad estudiantil',
                    style: TextStyle(fontSize: 10.5, color: Color(0xFF64748B))),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Acuerdos de la comunidad',
            onPressed: _showCommunityGuidelines,
            icon: const Icon(Icons.info_outline_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          _CommunityWelcome(userName: widget.user.name),
          _QuickPrompts(onChoose: _prepareMessage),
          Expanded(
            child: StreamBuilder<List<CommunityMessage>>(
              stream: _messages,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const _ChatEmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: 'No pudimos abrir la sala',
                    description:
                        'Comprueba tu conexión. Si el problema continúa, las reglas de la comunidad deben estar desplegadas en Firestore.',
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(color: _teal),
                  );
                }
                final messages = snapshot.data!;
                if (messages.isEmpty) {
                  return const _ChatEmptyState(
                    icon: Icons.waving_hand_rounded,
                    title: 'Abre la conversación',
                    description:
                        'Saluda a la comunidad o comparte una pregunta. Tu mensaje iniciará la sala.',
                  );
                }
                return ListView.separated(
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(15, 4, 15, 15),
                  itemCount: messages.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 11),
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    final groupedWithOlder = index + 1 < messages.length &&
                        messages[index + 1].senderId == message.senderId;
                    final isOwn = message.senderId == widget.user.uid;
                    return _ChatMessageTile(
                      message: message,
                      isOwn: isOwn,
                      showSender: !groupedWithOlder,
                      onReply: () => setState(() => _replyTo = message),
                      onDelete: isOwn ? () => _deleteMessage(message) : null,
                    );
                  },
                );
              },
            ),
          ),
          _MessageComposer(
            controller: _composer,
            focusNode: _focusNode,
            replyTo: _replyTo,
            sending: _sending,
            onCancelReply: () => setState(() => _replyTo = null),
            onSend: _send,
          ),
        ],
      ),
    );
  }
}

class _CommunityWelcome extends StatelessWidget {
  final String userName;
  const _CommunityWelcome({required this.userName});

  @override
  Widget build(BuildContext context) {
    final firstName = userName.trim().split(' ').first;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xFF0D2C50), Color(0xFF135C78)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0D2C50).withValues(alpha: .14),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'UNIVERSIDAD · ESPOCH',
                  style: TextStyle(
                    color: Color(0xFF8FE9D6),
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.25,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '¡Qué gusto verte, $firstName!',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -.25,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Un punto de encuentro para quienes cuidan.',
                  style: TextStyle(
                    color: Color(0xFFD0E0EE),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 9),
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .1),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: .18)),
            ),
            child: const Icon(Icons.pets_rounded,
                color: Color(0xFF8FE9D6), size: 24),
          ),
        ],
      ),
    );
  }
}

class _QuickPrompts extends StatelessWidget {
  final ValueChanged<String> onChoose;
  const _QuickPrompts({required this.onChoose});

  static const _prompts = [
    ('👋 Saludar', '¡Hola, La Manada! 🐾'),
    ('🤝 Pedir una mano', '¿Alguien me puede ayudar con '),
    ('💡 Compartir consejo', 'Quiero compartir un consejo: '),
  ];

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 43,
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          scrollDirection: Axis.horizontal,
          itemCount: _prompts.length,
          separatorBuilder: (_, __) => const SizedBox(width: 7),
          itemBuilder: (context, index) {
            final (label, text) = _prompts[index];
            return ActionChip(
              onPressed: () => onChoose(text),
              label: Text(label),
              labelStyle: const TextStyle(
                color: Color(0xFF24445E),
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
              side: const BorderSide(color: Color(0xFFDCE7EF)),
              backgroundColor: Colors.white,
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            );
          },
        ),
      );
}

class _ChatMessageTile extends StatelessWidget {
  final CommunityMessage message;
  final bool isOwn;
  final bool showSender;
  final VoidCallback onReply;
  final VoidCallback? onDelete;

  const _ChatMessageTile({
    required this.message,
    required this.isOwn,
    required this.showSender,
    required this.onReply,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.sizeOf(context).width * .78;
    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
      decoration: BoxDecoration(
        color: isOwn ? const Color(0xFF0D3B73) : Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(17),
          topRight: const Radius.circular(17),
          bottomLeft: Radius.circular(isOwn ? 17 : 5),
          bottomRight: Radius.circular(isOwn ? 5 : 17),
        ),
        border: isOwn ? null : Border.all(color: const Color(0xFFE3EBF2)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0D2C50).withValues(alpha: .045),
            blurRadius: 7,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (message.replyToText != null) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 7),
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              decoration: BoxDecoration(
                color: isOwn
                    ? Colors.white.withValues(alpha: .11)
                    : const Color(0xFFF0F5F8),
                borderRadius: BorderRadius.circular(8),
                border: Border(
                  left: BorderSide(
                    color: isOwn
                        ? const Color(0xFF8FE9D6)
                        : const Color(0xFF29A991),
                    width: 2.5,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message.replyToName ?? 'Respuesta',
                    style: TextStyle(
                      color: isOwn
                          ? const Color(0xFF8FE9D6)
                          : const Color(0xFF238D7C),
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    message.replyToText!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isOwn ? Colors.white70 : const Color(0xFF617286),
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (showSender && !isOwn)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                message.senderName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF238D7C),
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          Text(
            message.text,
            style: TextStyle(
              color: isOwn ? Colors.white : const Color(0xFF20354A),
              fontSize: 13.5,
              height: 1.32,
            ),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.bottomRight,
            child: Text(
              DateFormat('HH:mm').format(message.createdAt),
              style: TextStyle(
                color: isOwn ? Colors.white60 : const Color(0xFF8A9BAC),
                fontSize: 9,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    return GestureDetector(
      onTap: onReply,
      onLongPress: onDelete,
      child: Row(
        mainAxisAlignment:
            isOwn ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isOwn && showSender) ...[
            _InitialAvatar(name: message.senderName),
            const SizedBox(width: 7),
          ] else if (!isOwn) ...[
            const SizedBox(width: 34),
            const SizedBox(width: 7),
          ],
          Flexible(child: bubble),
          if (isOwn && showSender) ...[
            const SizedBox(width: 7),
            _InitialAvatar(name: message.senderName),
          ],
        ],
      ),
    );
  }
}

class _InitialAvatar extends StatelessWidget {
  final String name;
  const _InitialAvatar({required this.name});

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '•' : name.trim()[0].toUpperCase();
    return Container(
      width: 27,
      height: 27,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFD9F4EE),
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFB9E5DA)),
      ),
      child: Text(
        initial,
        style: const TextStyle(
          color: Color(0xFF197B70),
          fontSize: 11,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _MessageComposer extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final CommunityMessage? replyTo;
  final bool sending;
  final VoidCallback onCancelReply;
  final VoidCallback onSend;

  const _MessageComposer({
    required this.controller,
    required this.focusNode,
    required this.replyTo,
    required this.sending,
    required this.onCancelReply,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        12,
        8,
        12,
        8,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: Color(0xFFE1EAF1))),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0D2C50).withValues(alpha: .05),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (replyTo != null)
            Container(
              margin: const EdgeInsets.only(bottom: 7),
              padding: const EdgeInsets.fromLTRB(10, 7, 5, 7),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F6F8),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Row(
                children: [
                  const Icon(Icons.reply_rounded,
                      color: Color(0xFF238D7C), size: 17),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Respondiendo a ${replyTo!.senderName}: ${replyTo!.text}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF4F6578),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: onCancelReply,
                    icon: const Icon(Icons.close_rounded, size: 17),
                  ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  onSubmitted: (_) => onSend(),
                  decoration: InputDecoration(
                    hintText: 'Escribe a La Manada…',
                    counterText: '',
                    filled: true,
                    fillColor: const Color(0xFFF1F5F8),
                    contentPadding: const EdgeInsets.fromLTRB(15, 11, 12, 11),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: const BorderSide(color: Color(0xFF8BCFC2)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 43,
                height: 43,
                child: FilledButton(
                  onPressed: sending ? null : onSend,
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    backgroundColor: const Color(0xFF118878),
                    shape: const CircleBorder(),
                  ),
                  child: sending
                      ? const SizedBox.square(
                          dimension: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.arrow_upward_rounded, size: 21),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChatEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;

  const _ChatEmptyState({
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: const BoxDecoration(
                  color: Color(0xFFDFF4EF),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: _CommunityScreenState._teal, size: 28),
              ),
              const SizedBox(height: 13),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: _CommunityScreenState._navy,
                      fontWeight: FontWeight.w900,
                      fontSize: 16)),
              const SizedBox(height: 6),
              Text(
                description,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Color(0xFF6A7D90), height: 1.4, fontSize: 12),
              ),
            ],
          ),
        ),
      );
}
