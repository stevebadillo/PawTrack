import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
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
  final _scrollController = ScrollController();
  final _picker = ImagePicker();

  late Stream<List<CommunityMessage>> _messages =
      CommunityChatService.watchMessages();
  CommunityMessage? _replyTo;
  CommunityMessage? _editingMessage;
  Uint8List? _pendingImage;
  bool _sending = false;
  bool _showHeader = true;
  bool _showScrollToBottom = false;
  int _charCount = 0;

  static const _navy = Color(0xFF0D2C50);
  static const _teal = Color(0xFF2BBFA3);

  @override
  void initState() {
    super.initState();
    _composer.addListener(_onComposerChanged);
    _scrollController.addListener(_onScrollChanged);
  }

  void _onComposerChanged() {
    final len = _composer.text.length;
    if (len != _charCount && mounted) {
      setState(() => _charCount = len);
    }
  }

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    final shouldShow = _scrollController.offset > 220;
    if (shouldShow != _showScrollToBottom && mounted) {
      setState(() => _showScrollToBottom = shouldShow);
    }
  }

  @override
  void dispose() {
    _composer.removeListener(_onComposerChanged);
    _scrollController.removeListener(_onScrollChanged);
    _composer.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _retryStream() {
    setState(() {
      _messages = CommunityChatService.watchMessages();
    });
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _prepareMessage(String text) {
    setState(() {
      _editingMessage = null;
      _composer.text = text;
      _composer.selection = TextSelection.collapsed(offset: text.length);
    });
    _focusNode.requestFocus();
  }

  void _startReply(CommunityMessage message) {
    setState(() {
      _editingMessage = null;
      _replyTo = message;
    });
    _focusNode.requestFocus();
  }

  void _startEdit(CommunityMessage message) {
    setState(() {
      _replyTo = null;
      _pendingImage = null;
      _editingMessage = message;
      _composer.text = message.text;
      _composer.selection =
          TextSelection.collapsed(offset: message.text.length);
    });
    _focusNode.requestFocus();
  }

  void _cancelComposerMode() {
    setState(() {
      _replyTo = null;
      if (_editingMessage != null) {
        _editingMessage = null;
        _composer.clear();
      }
    });
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 75,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) return;
      if (bytes.length > 5 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('La imagen debe pesar menos de 5 MB.'),
            ),
          );
        }
        return;
      }
      if (mounted) {
        setState(() {
          _editingMessage = null;
          _pendingImage = bytes;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo seleccionar la imagen.')),
        );
      }
    }
  }

  void _showPhotoSourceSheet() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined, color: _navy),
              title: const Text('Elegir de galería'),
              onTap: () {
                Navigator.pop(sheetContext);
                _pickImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined, color: _navy),
              title: const Text('Tomar foto'),
              onTap: () {
                Navigator.pop(sheetContext);
                _pickImage(ImageSource.camera);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _send() async {
    final text = _composer.text.trim();
    final hasImage = _pendingImage != null && _pendingImage!.isNotEmpty;
    if (_sending) return;
    if (_editingMessage == null && text.isEmpty && !hasImage) return;
    if (text.length > 500) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El mensaje puede tener hasta 500 caracteres.'),
        ),
      );
      return;
    }

    setState(() => _sending = true);
    try {
      if (_editingMessage != null) {
        await CommunityChatService.editMessage(
          message: _editingMessage!,
          sender: widget.user,
          newText: text,
        );
        if (!mounted) return;
        setState(() {
          _composer.clear();
          _editingMessage = null;
        });
      } else {
        await CommunityChatService.sendMessage(
          sender: widget.user,
          text: text,
          imageBytes: _pendingImage,
          replyTo: _replyTo,
        );
        if (!mounted) return;
        setState(() {
          _composer.clear();
          _replyTo = null;
          _pendingImage = null;
          if (_showHeader) _showHeader = false;
        });
        _scrollToBottom();
      }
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

  Future<void> _toggleReaction(
    CommunityMessage message,
    String reactionKey,
  ) async {
    try {
      await CommunityChatService.toggleReaction(
        message: message,
        userId: widget.user.uid,
        reactionKey: reactionKey,
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo reaccionar: $error')),
        );
      }
    }
  }

  Future<void> _deleteMessage(CommunityMessage message) async {
    final isModeration = widget.user.isStaff && message.senderId != widget.user.uid;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon:
            const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC4B5D)),
        title: Text(isModeration ? 'Moderar mensaje' : 'Eliminar mensaje'),
        content: Text(
          isModeration
              ? 'Este mensaje de ${message.senderName} se eliminará de La Manada.'
              : 'Este mensaje dejará de aparecer en La Manada.',
        ),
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
      if (_editingMessage?.id == message.id && mounted) {
        _cancelComposerMode();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo eliminar: $error')),
        );
      }
    }
  }

  void _openMessageActions(CommunityMessage message) {
    final isOwn = message.senderId == widget.user.uid;
    final canDelete = isOwn || widget.user.isStaff;

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: CommunityChatService.reactionOptions.map((option) {
                final users =
                    message.reactions[option.key] ?? const <String>[];
                final selected = users.contains(widget.user.uid);
                return InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _toggleReaction(message, option.key);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFFD9F4EE)
                          : const Color(0xFFF3F7FB),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: selected
                            ? _teal
                            : const Color(0xFFE1EAF1),
                      ),
                    ),
                    child: Text(
                      option.emoji,
                      style: const TextStyle(fontSize: 22),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.reply_rounded, color: _navy),
              title: const Text('Responder'),
              onTap: () {
                Navigator.pop(sheetContext);
                _startReply(message);
              },
            ),
            if (message.text.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.copy_rounded, color: _navy),
                title: const Text('Copiar texto'),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  await Clipboard.setData(ClipboardData(text: message.text));
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Mensaje copiado al portapapeles.'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  }
                },
              ),
            if (isOwn)
              ListTile(
                leading: const Icon(Icons.edit_outlined, color: _navy),
                title: const Text('Editar mensaje'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _startEdit(message);
                },
              ),
            if (canDelete)
              ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  color: Color(0xFFDC4B5D),
                ),
                title: Text(
                  isOwn ? 'Eliminar mensaje' : 'Eliminar mensaje (Moderación)',
                  style: const TextStyle(color: Color(0xFFDC4B5D)),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _deleteMessage(message);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _openImageViewer(String url) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (dialogContext) => Stack(
        children: [
          Center(
            child: InteractiveViewer(
              minScale: 0.7,
              maxScale: 4,
              child: Image.network(url, fit: BoxFit.contain),
            ),
          ),
          Positioned(
            top: 16,
            right: 16,
            child: SafeArea(
              child: IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: Colors.black54),
                onPressed: () => Navigator.pop(dialogContext),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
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
              'Comparte información útil, fotos de apoyo o avisos rápidos, cuida los datos personales y trata a cada integrante con respeto.',
              style: TextStyle(height: 1.45, color: Color(0xFF53657A)),
            ),
            SizedBox(height: 12),
            Text(
              '• Desliza un mensaje a la derecha para responder.\n'
              '• Toca o mantén pulsado un mensaje para reaccionar, copiar, editar o eliminar.\n'
              '• El personal autorizado puede participar y moderar la sala.',
              style: TextStyle(height: 1.5, color: Color(0xFF53657A)),
            ),
          ],
        ),
      ),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static const _months = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];

  String _formatDateChip(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return 'Hoy';
    if (diff == 1) return 'Ayer';
    final month = _months[date.month - 1];
    if (date.year == now.year) {
      return '${date.day} $month';
    }
    return '${date.day} $month ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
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
                Text('Comunidad ESPOCH',
                    style: TextStyle(fontSize: 10.5, color: Color(0xFF64748B))),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _showHeader ? 'Ocultar bienvenida' : 'Mostrar bienvenida',
            onPressed: () => setState(() => _showHeader = !_showHeader),
            icon: Icon(
              _showHeader
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
            ),
          ),
          IconButton(
            tooltip: 'Acuerdos de la comunidad',
            onPressed: _showCommunityGuidelines,
            icon: const Icon(Icons.info_outline_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: _showHeader
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _CommunityWelcome(userName: widget.user.name),
                      _QuickPrompts(onChoose: _prepareMessage),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
          Expanded(
            child: Stack(
              children: [
                StreamBuilder<List<CommunityMessage>>(
                  stream: _messages,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return _ChatEmptyState(
                        icon: Icons.cloud_off_rounded,
                        title: 'No pudimos abrir la sala',
                        description:
                            'Comprueba tu conexión y asegúrate de que las reglas de Firestore estén desplegadas.',
                        actionLabel: 'Reintentar',
                        onAction: _retryStream,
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
                            'Saluda a la comunidad o comparte una foto o pregunta. Tu mensaje iniciará la sala.',
                      );
                    }
                    return ListView.separated(
                      controller: _scrollController,
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(15, 8, 15, 16),
                      itemCount: messages.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 11),
                      itemBuilder: (context, index) {
                        final message = messages[index];
                        final hasOlder = index + 1 < messages.length;
                        final sameDayAsOlder = hasOlder &&
                            _isSameDay(
                                message.createdAt, messages[index + 1].createdAt);
                        final showDateDivider = !sameDayAsOlder;
                        final groupedWithOlder = sameDayAsOlder &&
                            messages[index + 1].senderId == message.senderId;
                        final isOwn = message.senderId == widget.user.uid;

                        final tile = _ChatMessageTile(
                          message: message,
                          currentUserId: widget.user.uid,
                          isOwn: isOwn,
                          showSender: !groupedWithOlder,
                          onSwipeReply: () => _startReply(message),
                          onOpenMenu: () => _openMessageActions(message),
                          onToggleReaction: (key) =>
                              _toggleReaction(message, key),
                          onOpenImage: message.hasImage
                              ? () => _openImageViewer(message.imageUrl!)
                              : null,
                        );

                        if (!showDateDivider) return tile;
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _DateDivider(label: _formatDateChip(message.createdAt)),
                            const SizedBox(height: 10),
                            tile,
                          ],
                        );
                      },
                    );
                  },
                ),
                if (_showScrollToBottom)
                  Positioned(
                    right: 16,
                    bottom: 14,
                    child: FloatingActionButton.small(
                      heroTag: 'community_scroll_bottom',
                      backgroundColor: Colors.white,
                      foregroundColor: _navy,
                      elevation: 3,
                      onPressed: _scrollToBottom,
                      child: const Icon(Icons.keyboard_arrow_down_rounded),
                    ),
                  ),
              ],
            ),
          ),
          _MessageComposer(
            controller: _composer,
            focusNode: _focusNode,
            replyTo: _replyTo,
            editingMessage: _editingMessage,
            pendingImage: _pendingImage,
            charCount: _charCount,
            sending: _sending,
            onCancelMode: _cancelComposerMode,
            onPickImage: _showPhotoSourceSheet,
            onRemoveImage: () => setState(() => _pendingImage = null),
            onSend: _send,
          ),
        ],
      ),
    );
  }
}

class _DateDivider extends StatelessWidget {
  final String label;
  const _DateDivider({required this.label});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFE3ECF4),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Color(0xFF476078),
          ),
        ),
      ),
    );
  }
}

class _CommunityWelcome extends StatelessWidget {
  final String userName;
  const _CommunityWelcome({required this.userName});

  @override
  Widget build(BuildContext context) {
    final firstName = userName.trim().isEmpty
        ? 'amigo'
        : userName.trim().split(' ').first;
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
  final String currentUserId;
  final bool isOwn;
  final bool showSender;
  final VoidCallback onSwipeReply;
  final VoidCallback onOpenMenu;
  final ValueChanged<String> onToggleReaction;
  final VoidCallback? onOpenImage;

  const _ChatMessageTile({
    required this.message,
    required this.currentUserId,
    required this.isOwn,
    required this.showSender,
    required this.onSwipeReply,
    required this.onOpenMenu,
    required this.onToggleReaction,
    this.onOpenImage,
  });

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.sizeOf(context).width * .78;
    final activeReactions = CommunityChatService.reactionOptions
        .where((option) =>
            (message.reactions[option.key] ?? const <String>[]).isNotEmpty)
        .toList(growable: false);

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
              padding: const EdgeInsets.only(bottom: 4),
              child: Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    message.senderName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF238D7C),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if (message.isFromStaff)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0ECFF),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Personal',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0D3B73),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (message.hasImage) ...[
            GestureDetector(
              onTap: onOpenImage,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxHeight: 220,
                    minWidth: 160,
                  ),
                  child: Image.network(
                    message.imageUrl!,
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const SizedBox(
                        height: 140,
                        child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      );
                    },
                    errorBuilder: (_, __, ___) => Container(
                      height: 110,
                      color: Colors.black12,
                      alignment: Alignment.center,
                      child: const Icon(Icons.broken_image_outlined),
                    ),
                  ),
                ),
              ),
            ),
            if (message.text.isNotEmpty) const SizedBox(height: 7),
          ],
          if (message.text.isNotEmpty)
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
              message.isEdited
                  ? '${DateFormat('HH:mm').format(message.createdAt)} · editado'
                  : DateFormat('HH:mm').format(message.createdAt),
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

    final bubbleWithReactions = Column(
      crossAxisAlignment:
          isOwn ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        bubble,
        if (activeReactions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Wrap(
              spacing: 5,
              runSpacing: 4,
              children: activeReactions.map((option) {
                final users = message.reactions[option.key]!;
                final reactedByMe = users.contains(currentUserId);
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => onToggleReaction(option.key),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: reactedByMe
                          ? const Color(0xFFD9F4EE)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: reactedByMe
                            ? _CommunityScreenState._teal
                            : const Color(0xFFDCE7EF),
                      ),
                    ),
                    child: Text(
                      '${option.emoji} ${users.length}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: reactedByMe
                            ? const Color(0xFF0E6C5F)
                            : const Color(0xFF476078),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
      ],
    );

    return Dismissible(
      key: ValueKey('swipe_${message.id}'),
      direction: DismissDirection.startToEnd,
      dismissThresholds: const {DismissDirection.startToEnd: 0.18},
      confirmDismiss: (_) async {
        onSwipeReply();
        return false;
      },
      background: const Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: EdgeInsets.only(left: 16),
          child: Icon(
            Icons.reply_rounded,
            color: _CommunityScreenState._teal,
          ),
        ),
      ),
      child: GestureDetector(
        onTap: onOpenMenu,
        onLongPress: onOpenMenu,
        child: Row(
          mainAxisAlignment:
              isOwn ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isOwn && showSender) ...[
              _InitialAvatar(
                name: message.senderName,
                isStaff: message.isFromStaff,
              ),
              const SizedBox(width: 7),
            ] else if (!isOwn) ...[
              const SizedBox(width: 34),
            ],
            Flexible(child: bubbleWithReactions),
            if (isOwn && showSender) ...[
              const SizedBox(width: 7),
              _InitialAvatar(
                name: message.senderName,
                isStaff: message.isFromStaff,
              ),
            ] else if (isOwn) ...[
              const SizedBox(width: 34),
            ],
          ],
        ),
      ),
    );
  }
}

class _InitialAvatar extends StatelessWidget {
  final String name;
  final bool isStaff;
  const _InitialAvatar({required this.name, this.isStaff = false});

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '•' : name.trim()[0].toUpperCase();
    return Container(
      width: 27,
      height: 27,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isStaff ? const Color(0xFFE0ECFF) : const Color(0xFFD9F4EE),
        shape: BoxShape.circle,
        border: Border.all(
          color: isStaff ? const Color(0xFFB7D1FB) : const Color(0xFFB9E5DA),
        ),
      ),
      child: Text(
        initial,
        style: TextStyle(
          color: isStaff ? const Color(0xFF0D3B73) : const Color(0xFF197B70),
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
  final CommunityMessage? editingMessage;
  final Uint8List? pendingImage;
  final int charCount;
  final bool sending;
  final VoidCallback onCancelMode;
  final VoidCallback onPickImage;
  final VoidCallback onRemoveImage;
  final VoidCallback onSend;

  const _MessageComposer({
    required this.controller,
    required this.focusNode,
    required this.replyTo,
    required this.editingMessage,
    required this.pendingImage,
    required this.charCount,
    required this.sending,
    required this.onCancelMode,
    required this.onPickImage,
    required this.onRemoveImage,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    final hasBanner = replyTo != null || editingMessage != null;
    final showCounter = charCount >= 380;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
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
            if (hasBanner)
              Container(
                margin: const EdgeInsets.only(bottom: 7),
                padding: const EdgeInsets.fromLTRB(10, 7, 5, 7),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F6F8),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(
                  children: [
                    Icon(
                      editingMessage != null
                          ? Icons.edit_outlined
                          : Icons.reply_rounded,
                      color: const Color(0xFF238D7C),
                      size: 17,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        editingMessage != null
                            ? 'Editando mensaje: ${editingMessage!.text}'
                            : 'Respondiendo a ${replyTo!.senderName}: ${replyTo!.text.isEmpty && replyTo!.hasImage ? '📷 Foto' : replyTo!.text}',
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
                      onPressed: onCancelMode,
                      icon: const Icon(Icons.close_rounded, size: 17),
                    ),
                  ],
                ),
              ),
            if (pendingImage != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8, left: 4),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(
                          pendingImage!,
                          width: 78,
                          height: 78,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned(
                        top: -6,
                        right: -6,
                        child: GestureDetector(
                          onTap: sending ? null : onRemoveImage,
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: const BoxDecoration(
                              color: Color(0xFF0D2C50),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (editingMessage == null)
                  IconButton(
                    tooltip: 'Adjuntar foto',
                    onPressed: sending ? null : onPickImage,
                    icon: const Icon(
                      Icons.add_photo_alternate_outlined,
                      color: Color(0xFF197B70),
                    ),
                  ),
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
                      hintText: editingMessage != null
                          ? 'Edita tu mensaje…'
                          : 'Escribe a La Manada…',
                      counterText: showCounter ? '$charCount/500' : '',
                      counterStyle: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: charCount >= 475
                            ? const Color(0xFFDC4B5D)
                            : const Color(0xFF64748B),
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF1F5F8),
                      contentPadding:
                          const EdgeInsets.fromLTRB(15, 11, 12, 11),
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
                        borderSide:
                            const BorderSide(color: Color(0xFF8BCFC2)),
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
                        : Icon(
                            editingMessage != null
                                ? Icons.check_rounded
                                : Icons.arrow_upward_rounded,
                            size: 21,
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _ChatEmptyState({
    required this.icon,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onAction,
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
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: onAction,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      );
}
