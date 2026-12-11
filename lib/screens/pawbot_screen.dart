import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/models.dart';
import '../widgets/profile_button.dart';
import '../services/pawbot_service.dart';
import '../widgets/pawbot_mascot.dart';

// ============================================================================
// PANTALLA DEL ASISTENTE VIRTUAL INTELIGENTE (PawBotScreen)
// Permite a estudiantes y personal de la ESPOCH realizar consultas por texto
// o por voz (micrófono) sobre caninos registrados, vacunación, historial
// médico, incidencias, cuidado general canino y funcionamiento de Paw Track.
// ============================================================================
class PawBotScreen extends StatefulWidget {
  final AppUser user;
  const PawBotScreen({super.key, required this.user});

  @override
  State<PawBotScreen> createState() => _PawBotScreenState();
}

class _PawBotScreenState extends State<PawBotScreen> {
  static const MethodChannel _nativeChannel =
      MethodChannel('ec.edu.espoch.pawtrack/notifications');

  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<PawBotMessage> _messages = [];
  bool _isTyping = false;
  bool _isListeningVoice = false;
  bool _hasText = false;
  PawBotMessage? _streamingMessage;

  // Preguntas sugeridas para facilitar la interacción rápida
  static const List<String> _suggestedQuestions = [
    '¿Cuál canino está próximo a vacunación?',
    '¿Qué razas tienen los caninos registrados?',
    '¿Cuántos caninos están registrados?',
    '¿Qué incidencias están pendientes?',
    '¿Qué significa el collar rojo?',
    '¿Qué cuidados necesita un cachorro?',
    '¿Cómo puedo reportar una incidencia?',
    'Contactos de emergencia ESPOCH',
  ];

  @override
  void initState() {
    super.initState();
    _inputController.addListener(_onInputChanged);
    final firstName = widget.user.name.trim().isNotEmpty
        ? widget.user.name.trim().split(' ').first
        : 'usuario';

    // Mensaje inicial de bienvenida
    _messages.add(
      PawBotMessage(
        text:
            '¡Hola, $firstName! Soy PawBot 🐾, tu asistente virtual de Paw Track ESPOCH.\n\n'
            'Puedes preguntarme sobre los caninos del campus, próximas vacunaciones, historial médico, incidencias, cuidado canino o cómo usar la app.\n\n'
            'Escribe tu pregunta, toca una sugerencia o usa el micrófono.',
        isUser: false,
      ),
    );
  }

  void _onInputChanged() {
    final hasText = _inputController.text.trim().isNotEmpty;
    if (hasText != _hasText && mounted) {
      setState(() => _hasText = hasText);
    }
  }

  @override
  void dispose() {
    _inputController.removeListener(_onInputChanged);
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage([String? presetQuestion]) async {
    final text = (presetQuestion ?? _inputController.text).trim();
    if (text.isEmpty || _isTyping) return;

    _inputController.clear();

    final previousHistory = List<PawBotMessage>.from(_messages);

    setState(() {
      _messages.add(PawBotMessage(text: text, isUser: true));
      _isTyping = true;
    });
    _scrollToBottom();

    final reply = await PawBotService.ask(
      question: text,
      user: widget.user,
      history: previousHistory,
    );

    if (!mounted) return;
    setState(() {
      _messages.add(reply);
      _streamingMessage = reply;
      _isTyping = false;
    });
    _scrollToBottom();
  }

  /// Activa el reconocimiento de voz nativo de Android (Speech-to-Text) para
  /// que el usuario pueda hablar su consulta y recibir la respuesta de PawBot.
  Future<void> _startVoiceInput() async {
    if (_isTyping || _isListeningVoice) return;
    if (kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'El dictado por voz está disponible en la aplicación móvil Android.'),
        ),
      );
      return;
    }

    setState(() => _isListeningVoice = true);
    try {
      final spokenText =
          await _nativeChannel.invokeMethod<String>('startVoiceInput');
      if (!mounted) return;
      setState(() => _isListeningVoice = false);

      final cleanSpoken = (spokenText ?? '').trim();
      if (cleanSpoken.isNotEmpty) {
        _inputController.text = cleanSpoken;
        await _sendMessage(cleanSpoken);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isListeningVoice = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'No se pudo iniciar el micrófono. Verifica que tu dispositivo tenga entrada de voz de Google activa.'),
        ),
      );
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 140,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _clearChat() {
    setState(() {
      final welcome = _messages.first;
      _streamingMessage = null;
      _messages
        ..clear()
        ..add(welcome);
    });
  }

  PawBotMood get _headerMood {
    if (_isListeningVoice) return PawBotMood.listening;
    if (_isTyping) return PawBotMood.thinking;
    return PawBotMood.idle;
  }

  @override
  Widget build(BuildContext context) {
    final statusText = _isListeningVoice
        ? 'Escuchando tu voz…'
        : _isTyping
            ? 'Pensando respuesta…'
            : 'Asistente inteligente · En línea';
    final statusColor = _isListeningVoice
        ? const Color(0xFFDC2626)
        : _isTyping
            ? const Color(0xFF1E5BB0)
            : const Color(0xFF64748B);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FF),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(76),
        child: SafeArea(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                bottom: BorderSide(color: Color(0xFFE2E8F0)),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Botón para regresar a la pantalla principal
                InkWell(
                  onTap: () => Navigator.pop(context),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: const Icon(
                      Icons.chevron_left_rounded,
                      color: Color(0xFF0F2B48),
                      size: 24,
                    ),
                  ),
                ),
                const SizedBox(width: 10),

                // Mascota animada del asistente PawBot
                Hero(
                  tag: 'pawbot_mascot_hero',
                  child: PawBotMascot(
                    size: 44,
                    mood: _headerMood,
                    showStatusDot: true,
                  ),
                ),
                const SizedBox(width: 10),

                // Nombre del asistente y estado animado en vivo
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          const Flexible(
                            child: Text(
                              'PawBot',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF0B2545),
                                height: 1.15,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(8),
                              border:
                                  Border.all(color: const Color(0xFFBFDBFE)),
                            ),
                            child: Text(
                              widget.user.isStaff ? 'Personal' : 'Estudiante',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF1E5BB0),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: Text(
                          statusText,
                          key: ValueKey(statusText),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: statusColor,
                            fontWeight: FontWeight.w600,
                            height: 1.15,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Botón para limpiar conversación
                IconButton(
                  tooltip: 'Reiniciar conversación',
                  onPressed: _clearChat,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.refresh_rounded,
                    color: Color(0xFF64748B),
                  ),
                ),
                ProfileButton(user: widget.user, size: 40),
              ],
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          // Lista de mensajes de la conversación
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              itemCount: _messages.length + (_isTyping ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == _messages.length && _isTyping) {
                  return const _AnimatedMessageEntry(
                    key: ValueKey('typing_indicator'),
                    isUser: false,
                    child: _TypingIndicatorBubble(),
                  );
                }
                final msg = _messages[index];
                final animateText = identical(msg, _streamingMessage);
                return _AnimatedMessageEntry(
                  key: ValueKey('msg_${index}_${msg.timestamp.microsecondsSinceEpoch}'),
                  isUser: msg.isUser,
                  child: _ChatBubble(
                    message: msg,
                    streamText: animateText,
                    onStreamingTick: animateText ? _scrollToBottom : null,
                    onStreamingComplete: () {
                      if (mounted && identical(_streamingMessage, msg)) {
                        setState(() => _streamingMessage = null);
                      }
                    },
                  ),
                );
              },
            ),
          ),

          // Carrusel horizontal de preguntas sugeridas
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: _suggestedQuestions.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final q = _suggestedQuestions[index];
                return ActionChip(
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFFD0DBF5)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  avatar: const Icon(
                    Icons.auto_awesome_rounded,
                    size: 15,
                    color: Color(0xFF1E5BB0),
                  ),
                  label: Text(
                    q,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F2B48),
                    ),
                  ),
                  onPressed: _isTyping ? null : () => _sendMessage(q),
                );
              },
            ),
          ),

          // Barra inferior de entrada de texto, micrófono animado y botón de envío
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            decoration: BoxDecoration(
              color: Colors.white,
              border: const Border(
                top: BorderSide(color: Color(0xFFE2E8F0)),
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0B2545).withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, -3),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: _isListeningVoice
                            ? 'Escuchando…'
                            : 'Escribe o usa el micrófono...',
                        hintStyle: const TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 13.5,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide:
                              const BorderSide(color: Color(0xFFD0DBF5)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide:
                              const BorderSide(color: Color(0xFFD0DBF5)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: const BorderSide(
                              color: Color(0xFF1E5BB0), width: 1.5),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _AnimatedMicButton(
                    listening: _isListeningVoice,
                    disabled: _isTyping,
                    onTap: _startVoiceInput,
                  ),
                  const SizedBox(width: 8),
                  AnimatedScale(
                    scale: (_hasText && !_isTyping) ? 1.0 : 0.92,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutBack,
                    child: Material(
                      color: _isTyping
                          ? const Color(0xFF94A3B8)
                          : (_hasText
                              ? const Color(0xFF0D3B73)
                              : const Color(0xFF64748B)),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _isTyping ? null : () => _sendMessage(),
                        child: const SizedBox(
                          width: 46,
                          height: 46,
                          child: Icon(
                            Icons.send_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedMessageEntry extends StatefulWidget {
  final Widget child;
  final bool isUser;

  const _AnimatedMessageEntry({
    super.key,
    required this.child,
    required this.isUser,
  });

  @override
  State<_AnimatedMessageEntry> createState() => _AnimatedMessageEntryState();
}

class _AnimatedMessageEntryState extends State<_AnimatedMessageEntry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  )..forward();

  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  );

  late final Animation<Offset> _slide = Tween<Offset>(
    begin: Offset(widget.isUser ? 0.08 : -0.08, 0.14),
    end: Offset.zero,
  ).animate(CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  ));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: widget.child,
      ),
    );
  }
}

class _AnimatedMicButton extends StatefulWidget {
  final bool listening;
  final bool disabled;
  final VoidCallback onTap;

  const _AnimatedMicButton({
    required this.listening,
    required this.disabled,
    required this.onTap,
  });

  @override
  State<_AnimatedMicButton> createState() => _AnimatedMicButtonState();
}

class _AnimatedMicButtonState extends State<_AnimatedMicButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    if (widget.listening) _pulse.repeat();
  }

  @override
  void didUpdateWidget(covariant _AnimatedMicButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.listening && !_pulse.isAnimating) {
      _pulse.repeat();
    } else if (!widget.listening && _pulse.isAnimating) {
      _pulse.stop();
      _pulse.reset();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Hablar por micrófono',
      child: SizedBox(
        width: 48,
        height: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (widget.listening)
              AnimatedBuilder(
                animation: _pulse,
                builder: (context, _) {
                  final scale = 1.0 + _pulse.value * 0.45;
                  final opacity = (1.0 - _pulse.value).clamp(0.0, 1.0) * 0.45;
                  return Transform.scale(
                    scale: scale,
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFDC2626).withValues(alpha: opacity),
                      ),
                    ),
                  );
                },
              ),
            Material(
              color: widget.listening
                  ? const Color(0xFFDC2626)
                  : const Color(0xFFEFF6FF),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: widget.disabled ? null : widget.onTap,
                child: SizedBox(
                  width: 46,
                  height: 46,
                  child: Icon(
                    widget.listening
                        ? Icons.mic_rounded
                        : Icons.mic_none_rounded,
                    color: widget.listening
                        ? Colors.white
                        : const Color(0xFF1E5BB0),
                    size: 22,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// BURBUJA DE MENSAJE
// ============================================================================
class _ChatBubble extends StatelessWidget {
  final PawBotMessage message;
  final bool streamText;
  final VoidCallback? onStreamingTick;
  final VoidCallback? onStreamingComplete;

  const _ChatBubble({
    required this.message,
    this.streamText = false,
    this.onStreamingTick,
    this.onStreamingComplete,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    final timeStr = DateFormat('HH:mm').format(message.timestamp);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 10),
              child: PawBotMascot(
                size: 34,
                mood: message.isError
                    ? PawBotMood.error
                    : (streamText ? PawBotMood.thinking : PawBotMood.idle),
              ),
            ),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                color: isUser
                    ? const Color(0xFF0D3B73)
                    : (message.isError
                        ? const Color(0xFFFEF2F2)
                        : Colors.white),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isUser ? 18 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 18),
                ),
                border: isUser
                    ? null
                    : Border.all(
                        color: message.isError
                            ? const Color(0xFFFECACA)
                            : const Color(0xFFE2E8F0),
                      ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0B2545).withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _FormattedBotText(
                    text: message.text,
                    isUser: isUser,
                    isError: message.isError,
                    streamText: streamText,
                    onStreamingTick: onStreamingTick,
                    onStreamingComplete: onStreamingComplete,
                  ),
                  const SizedBox(height: 6),
                  if (!isUser && !message.isError)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () async {
                            await Clipboard.setData(
                              ClipboardData(
                                text: _FormattedBotText._normalizeDisplayText(
                                  message.text,
                                ),
                              ),
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Respuesta copiada.'),
                                  duration: Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                                horizontal: 4, vertical: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.copy_rounded,
                                  size: 12,
                                  color: Color(0xFF94A3B8),
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Copiar',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Color(0xFF94A3B8),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Text(
                          timeStr,
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF94A3B8),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    )
                  else
                    Text(
                      timeStr,
                      style: TextStyle(
                        fontSize: 10,
                        color: isUser
                            ? const Color(0xFFCBD5E1)
                            : const Color(0xFF94A3B8),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TypingIndicatorBubble extends StatefulWidget {
  const _TypingIndicatorBubble();

  @override
  State<_TypingIndicatorBubble> createState() => _TypingIndicatorBubbleState();
}

class _TypingIndicatorBubbleState extends State<_TypingIndicatorBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          const Padding(
            padding: EdgeInsets.only(right: 10),
            child: PawBotMascot(size: 34, mood: PawBotMood.thinking),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(4),
                bottomRight: Radius.circular(18),
              ),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0B2545).withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(3, (i) {
                        final phase = (_controller.value * 2 * math.pi) - i * 0.9;
                        final dy = math.sin(phase).clamp(0.0, 1.0) * -5.0;
                        final alpha =
                            0.45 + 0.55 * ((math.sin(phase) + 1) / 2);
                        return Transform.translate(
                          offset: Offset(0, dy),
                          child: Container(
                            width: 7,
                            height: 7,
                            margin: EdgeInsets.only(right: i < 2 ? 5 : 0),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E5BB0)
                                  .withValues(alpha: alpha),
                              shape: BoxShape.circle,
                            ),
                          ),
                        );
                      }),
                    );
                  },
                ),
                const SizedBox(width: 10),
                const Text(
                  'PawBot está pensando…',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF475569),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FormattedBotText extends StatefulWidget {
  final String text;
  final bool isUser;
  final bool isError;
  final bool streamText;
  final VoidCallback? onStreamingTick;
  final VoidCallback? onStreamingComplete;

  const _FormattedBotText({
    required this.text,
    required this.isUser,
    required this.isError,
    this.streamText = false,
    this.onStreamingTick,
    this.onStreamingComplete,
  });

  static String _normalizeDisplayText(String raw) {
    var out = raw.replaceAll('\r\n', '\n');
    out = out.replaceAllMapped(
      RegExp(r'^(\s*)[\*\-]\s+', multiLine: true),
      (m) => '${m.group(1)}• ',
    );
    out = out.replaceAll(RegExp(r'^\s*#{1,6}\s+', multiLine: true), '');
    out = out.replaceAll('**', '');
    out = out.replaceAll('*', '');
    out = out.replaceAll('`', '');
    out = out.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
    return out.trim();
  }

  @override
  State<_FormattedBotText> createState() => _FormattedBotTextState();
}

class _FormattedBotTextState extends State<_FormattedBotText> {
  Timer? _timer;
  late String _fullText;
  int _visibleChars = 0;

  @override
  void initState() {
    super.initState();
    _fullText = widget.isUser
        ? widget.text
        : _FormattedBotText._normalizeDisplayText(widget.text);
    if (widget.streamText && _fullText.isNotEmpty) {
      _visibleChars = 0;
      _startStreaming();
    } else {
      _visibleChars = _fullText.length;
    }
  }

  void _startStreaming() {
    // Escala el paso para que respuestas cortas se vean palabra a palabra
    // y respuestas largas terminen en ~1.3 segundos como máximo.
    final step = (_fullText.length / 65).ceil().clamp(2, 16);
    _timer = Timer.periodic(const Duration(milliseconds: 18), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = (_visibleChars + step).clamp(0, _fullText.length);
      setState(() => _visibleChars = next);
      widget.onStreamingTick?.call();
      if (next >= _fullText.length) {
        timer.cancel();
        widget.onStreamingComplete?.call();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseColor = widget.isUser
        ? Colors.white
        : (widget.isError ? const Color(0xFF991B1B) : const Color(0xFF1E293B));

    final isStreaming =
        widget.streamText && _visibleChars < _fullText.length;
    final shown = isStreaming
        ? '${_fullText.substring(0, _visibleChars)}▌'
        : _fullText;

    return GestureDetector(
      onTap: isStreaming
          ? () {
              _timer?.cancel();
              setState(() => _visibleChars = _fullText.length);
              widget.onStreamingComplete?.call();
            }
          : null,
      child: SelectableText(
        shown,
        style: TextStyle(
          fontSize: 13.5,
          height: 1.48,
          color: baseColor,
          fontWeight: FontWeight.w500,
          fontStyle: FontStyle.normal,
        ),
      ),
    );
  }
}
