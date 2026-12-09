import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../firebase_options.dart';
import '../models/models.dart';
import 'breed_name_localizer.dart';
import 'data_service.dart';

// ============================================================================
// MODELO DE MENSAJE DEL CHATBOT (PawBotMessage)
// ============================================================================
class PawBotMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final bool isError;

  PawBotMessage({
    required this.text,
    required this.isUser,
    DateTime? timestamp,
    this.isError = false,
  }) : timestamp = timestamp ?? DateTime.now();
}

// ============================================================================
// SERVICIO INTELIGENTE DE PAWBOT (PawBotService)
//
// Arquitectura híbrida sin fallos ni gasto excesivo de tokens:
// 1. Conecta con Firebase AI Logic (Gemini: gemini-3.5-flash-lite y
//    gemini-3.5-flash) optimizando el consumo de tokens y usando un contexto
//    compacto en tiempo real con acceso completo a razas estimadas
//    (breedAnalysis), vacunas, historial médico, reportes y contactos.
// 2. Si en algún momento la cuota gratuita por minuto de Gemini se agota o no
//    hay internet, responde automáticamente con datos reales de Firestore y un
//    motor conversacional canino amplio, evitando mostrar cuadros rojos de error.
// ============================================================================
class PawBotService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final DateFormat _dateFmt = DateFormat('dd/MM/yyyy');
  static final DateFormat _dateTimeFmt = DateFormat('dd/MM/yyyy HH:mm');

  static const String _geminiEnvKey =
      String.fromEnvironment('GEMINI_API_KEY', defaultValue: '');

  // Modelos activos verificados en Firebase AI Logic (plan gratuito)
  static const List<String> _geminiModels = [
    'gemini-3.5-flash-lite',
    'gemini-3.5-flash',
  ];

  static const List<String> _spanishMonths = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];

  /// Formato de fecha largo en español + ISO (ej. "4 de diciembre de 2026 (2026-12-04)")
  /// para evitar ambigüedades dd/MM vs MM/dd en el modelo de IA.
  static String _formatLongDateEs(DateTime d) {
    final month = _spanishMonths[d.month - 1];
    final iso =
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    return '${d.day} de $month de ${d.year} ($iso)';
  }

  // --------------------------------------------------------------------------
  // PUNTO DE ENTRADA PRINCIPAL
  // --------------------------------------------------------------------------
  static Future<PawBotMessage> ask({
    required String question,
    required AppUser user,
    List<PawBotMessage> history = const [],
  }) async {
    final cleanQuestion = question.trim();
    if (cleanQuestion.isEmpty) {
      return PawBotMessage(
        text: 'Por favor escribe una pregunta para poder ayudarte.',
        isUser: false,
      );
    }

    final currentUser = _auth.currentUser;
    if (currentUser == null || currentUser.uid != user.uid) {
      return PawBotMessage(
        text:
            'Tu sesión no está activa. Por favor vuelve a iniciar sesión para realizar consultas.',
        isUser: false,
        isError: true,
      );
    }

    // 1. Obtener el contexto real actualizado (caninos, razas, vacunas, médico, reportes)
    final campusContext = await _getAuthorizedCampusContext(user);
    final systemInstruction = _buildSystemInstruction(campusContext);

    // 2. Historial compacto (últimos 6 mensajes, sin bienvenida ni errores)
    final validHistory = history
        .where((m) => !m.isError && m.text.trim().isNotEmpty)
        .toList();
    final turnsWithoutWelcome =
        validHistory.length > 1 ? validHistory.sublist(1) : <PawBotMessage>[];
    final recentTurns = turnsWithoutWelcome.length > 6
        ? turnsWithoutWelcome.sublist(turnsWithoutWelcome.length - 6)
        : turnsWithoutWelcome;

    // 3. Intentar responder con Gemini mediante Firebase AI Logic
    final aiReply = await _callFirebaseAiLogic(
      systemInstruction: systemInstruction,
      history: recentTurns,
      question: cleanQuestion,
    );
    if (aiReply != null && aiReply.isNotEmpty) {
      return PawBotMessage(text: _cleanBotOutput(aiReply), isUser: false);
    }

    // 4. Si se configuró GEMINI_API_KEY por entorno, intentar endpoint directo
    if (_geminiEnvKey.isNotEmpty) {
      final directReply = await _callGeminiDirectRest(
        systemInstruction: systemInstruction,
        history: recentTurns,
        question: cleanQuestion,
      );
      if (directReply != null && directReply.isNotEmpty) {
        return PawBotMessage(text: _cleanBotOutput(directReply), isUser: false);
      }
    }

    // 5. Respaldo inteligente en tiempo real (Firestore + enciclopedia canina amplia):
    // Garantiza que NUNCA aparezca error rojo aunque se agoten los tokens por minuto.
    final smartFallback = await _answerWithLocalIntelligence(
      cleanQuestion: cleanQuestion,
      user: user,
    );
    return PawBotMessage(text: _cleanBotOutput(smartFallback), isUser: false);
  }

  // --------------------------------------------------------------------------
  // LLAMADA HTTP REST A FIREBASE AI LOGIC (OPTIMIZADA EN TOKENS)
  // Usa thinkingBudget: 0 para que Gemini 2.5 no gaste tokens pensando en
  // silencio y responda rápido dentro del límite gratuito.
  // --------------------------------------------------------------------------
  static Future<String?> _callFirebaseAiLogic({
    required String systemInstruction,
    required List<PawBotMessage> history,
    required String question,
  }) async {
    try {
      final app = Firebase.app();
      final projectId = app.options.projectId;
      // Usamos la API key web de FirebaseOptions para llamadas HTTP REST desde Dart
      // (evita bloqueos por cabeceras nativas SHA-1 de Android en http.post).
      final apiKey = DefaultFirebaseOptions.web.apiKey;

      final contents = <Map<String, dynamic>>[
        for (final msg in history)
          {
            'role': msg.isUser ? 'user' : 'model',
            'parts': [
              {'text': msg.text}
            ],
          },
        {
          'role': 'user',
          'parts': [
            {'text': question}
          ],
        },
      ];

      final headers = <String, String>{
        'x-goog-api-key': apiKey,
        'Content-Type': 'application/json; charset=utf-8',
      };

      for (final modelName in _geminiModels) {
        try {
          final uri = Uri.https(
            'firebasevertexai.googleapis.com',
            '/v1beta/projects/$projectId/models/$modelName:generateContent',
          );

          final generationConfig = <String, dynamic>{
            'temperature': 0.3,
            'maxOutputTokens': 800,
            if (!modelName.contains('lite'))
              'thinkingConfig': {'thinkingBudget': 0},
          };

          final body = {
            'model': 'models/$modelName',
            'systemInstruction': {
              'parts': [
                {'text': systemInstruction}
              ],
            },
            'contents': contents,
            'generationConfig': generationConfig,
          };

          final response = await http
              .post(uri, headers: headers, body: jsonEncode(body))
              .timeout(const Duration(seconds: 15));

          if (response.statusCode == 200) {
            final decoded = jsonDecode(utf8.decode(response.bodyBytes));
            final text = _extractCleanCandidateText(decoded);
            if (text != null && text.isNotEmpty) {
              return text;
            }
          } else {
            debugPrint(
              'PawBot FirebaseAI ($modelName) HTTP ${response.statusCode}: ${response.body}',
            );
            // Si App Check o permisos bloquean el proyecto (401/403), no repetir en otro modelo
            if (response.statusCode == 401 || response.statusCode == 403) break;
          }
        } catch (e) {
          debugPrint('PawBot FirebaseAI ($modelName) exception: $e');
        }
      }
    } catch (e) {
      debugPrint('PawBot FirebaseAI init error: $e');
    }
    return null;
  }

  static Future<String?> _callGeminiDirectRest({
    required String systemInstruction,
    required List<PawBotMessage> history,
    required String question,
  }) async {
    try {
      final contents = <Map<String, dynamic>>[
        for (final msg in history)
          {
            'role': msg.isUser ? 'user' : 'model',
            'parts': [
              {'text': msg.text}
            ],
          },
        {
          'role': 'user',
          'parts': [
            {'text': question}
          ],
        },
      ];

      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent?key=$_geminiEnvKey',
      );
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json; charset=utf-8'},
            body: jsonEncode({
              'system_instruction': {
                'parts': [
                  {'text': systemInstruction}
                ]
              },
              'contents': contents,
              'generationConfig': {
                'temperature': 0.3,
                'maxOutputTokens': 800,
              },
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        return _extractCleanCandidateText(decoded);
      }
    } catch (_) {}
    return null;
  }

  /// Extrae únicamente las partes de respuesta final (ignorando bloques 'thought: true').
  static String? _extractCleanCandidateText(dynamic decoded) {
    if (decoded is! Map) return null;
    final candidates = decoded['candidates'];
    if (candidates is! List || candidates.isEmpty) return null;
    final first = candidates.first;
    if (first is! Map) return null;
    final content = first['content'];
    if (content is! Map) return null;
    final parts = content['parts'];
    if (parts is! List) return null;

    final buffer = StringBuffer();
    for (final p in parts) {
      if (p is Map && p['thought'] != true && p['text'] is String) {
        buffer.write(p['text']);
      }
    }
    final result = buffer.toString().trim();
    return result.isEmpty ? null : result;
  }

  // --------------------------------------------------------------------------
  // CONTEXTO EN TIEMPO REAL DE FIRESTORE (SIEMPRE FRESCO, SIN CACHÉ)
  // --------------------------------------------------------------------------
  static Future<String> _getAuthorizedCampusContext(AppUser user) async {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    final buffer = StringBuffer();
    buffer.writeln(
        'HOY: ${_formatLongDateEs(now)} a las $timeStr | ROL: ${user.isStaff ? "Personal" : "Estudiante"}');

    final upcomingVaccines = <({String dog, Vaccine vac})>[];
    final overdueVaccines = <({String dog, Vaccine vac})>[];

    try {
      final dogsSnap =
          await _db.collection(DataService.dogCollection).orderBy('name').get();
      buffer.writeln('CANINOS (${dogsSnap.docs.length}):');
      for (final dogDoc in dogsSnap.docs) {
        final d = Dog.fromDoc(dogDoc);
        final breeds = _formatBreedPredictions(d.breedAnalysis);
        buffer.write(
            '- ${d.name}: ${d.sex}, ${d.age}a, ${d.color}, collarRojo:${d.hasRedCollar ? "Sí" : "No"}, esterilizado:${d.isSterilized ? "Sí" : "No"}, alergias:${d.allergies}, raza:$breeds');
        if (d.description.isNotEmpty) buffer.write(', desc:${d.description}');
        buffer.writeln();

        final vacSnap = await dogDoc.reference
            .collection(DataService.vaccineCollection)
            .orderBy('appliedAt', descending: true)
            .get();
        if (vacSnap.docs.isNotEmpty) {
          final vStr = vacSnap.docs.take(6).map((vDoc) {
            final v = Vaccine.fromDoc(vDoc);
            var nx = '';
            if (v.nextDate != null) {
              final nextDay = DateTime(
                  v.nextDate!.year, v.nextDate!.month, v.nextDate!.day);
              if (nextDay.isBefore(startOfToday)) {
                overdueVaccines.add((dog: d.name, vac: v));
                final daysAgo = startOfToday.difference(nextDay).inDays;
                nx =
                    '->VENCIDA el ${_formatLongDateEs(v.nextDate!)} (hace $daysAgo ${daysAgo == 1 ? "día" : "días"})';
              } else {
                upcomingVaccines.add((dog: d.name, vac: v));
                final daysLeft = nextDay.difference(startOfToday).inDays;
                final whenLabel = daysLeft == 0
                    ? 'HOY'
                    : 'en $daysLeft ${daysLeft == 1 ? "día" : "días"}';
                nx = '->PRÓXIMA el ${_formatLongDateEs(v.nextDate!)} ($whenLabel)';
              }
            }
            return '${v.name}(aplicada:${_formatLongDateEs(v.appliedAt)}$nx)';
          }).join(', ');
          buffer.writeln('  Vacunas: $vStr');
        }

        final medSnap = await dogDoc.reference
            .collection(DataService.medicalCollection)
            .orderBy('date', descending: true)
            .get();
        if (medSnap.docs.isNotEmpty) {
          final mStr = medSnap.docs.take(4).map((mDoc) {
            final m = MedicalEntry.fromDoc(mDoc);
            final nx = m.nextVisit != null
                ? ', cita:${_formatLongDateEs(m.nextVisit!)} ${m.nextVisit!.hour.toString().padLeft(2, '0')}:${m.nextVisit!.minute.toString().padLeft(2, '0')}'
                : '';
            final dg =
                (m.diagnosis ?? '').isNotEmpty ? ', diag:${m.diagnosis}' : '';
            final tr =
                (m.treatment ?? '').isNotEmpty ? ', trat:${m.treatment}' : '';
            return '${m.title}(${_formatLongDateEs(m.date)}$dg$tr$nx)';
          }).join('; ');
          buffer.writeln('  Médico: $mStr');
        }
      }
    } catch (_) {}

    upcomingVaccines.sort((a, b) => a.vac.nextDate!.compareTo(b.vac.nextDate!));
    overdueVaccines.sort((a, b) => a.vac.nextDate!.compareTo(b.vac.nextDate!));

    buffer.writeln('RESUMEN DE VACUNACIÓN CALCULADO:');
    if (upcomingVaccines.isNotEmpty) {
      final nearest = upcomingVaccines.first;
      buffer.writeln(
          '- Próxima vacunación futura más cercana: ${nearest.dog} (${nearest.vac.name}) el ${_formatLongDateEs(nearest.vac.nextDate!)}.');
      if (upcomingVaccines.length > 1) {
        final rest = upcomingVaccines
            .skip(1)
            .take(5)
            .map((e) =>
                '${e.dog} (${e.vac.name}) el ${_formatLongDateEs(e.vac.nextDate!)}')
            .join('; ');
        buffer.writeln('- Siguientes vacunaciones futuras: $rest.');
      }
    } else {
      buffer.writeln(
          '- Próxima vacunación futura más cercana: Ninguna programada a futuro.');
    }
    if (overdueVaccines.isNotEmpty) {
      final overdueStr = overdueVaccines
          .map((e) =>
              '${e.dog} (${e.vac.name}) venció el ${_formatLongDateEs(e.vac.nextDate!)}')
          .join('; ');
      buffer.writeln('- Vacunas ya vencidas/atrasadas: $overdueStr.');
    } else {
      buffer.writeln('- Vacunas ya vencidas/atrasadas: Ninguna.');
    }

    try {
      Query q = _db.collection(DataService.reportCollection);
      if (!user.isStaff) q = q.where('reporterId', isEqualTo: user.uid);
      final repSnap = await q.get();
      final reports = repSnap.docs.map(Report.fromDoc).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      buffer.writeln('REPORTES (${reports.length}):');
      for (final r in reports.take(12)) {
        final dogLabel = r.unidentified ? 'Sin identificar' : (r.dogName ?? 'Canino');
        final rBreeds = r.breedAnalysis.isNotEmpty
            ? ', raza:${_formatBreedPredictions(r.breedAnalysis)}'
            : '';
        buffer.writeln(
            '- ${_dateTimeFmt.format(r.createdAt)} | $dogLabel | ${r.status} | ${r.incidentType} | ${r.dogStatus} | "${r.description}"$rBreeds');
      }
    } catch (_) {}

    try {
      final contacts = await DataService.contacts().first;
      final contactsStr = contacts.map((c) {
        final extras = <String>[
          if (c.role.trim().isNotEmpty) c.role.trim(),
          if (c.phone.trim().isNotEmpty) 'tel:${c.phone.trim()}',
          if (c.email.trim().isNotEmpty) 'email:${c.email.trim()}',
          if (c.description.trim().isNotEmpty) c.description.trim(),
        ];
        return '${c.name} (${extras.join(", ")})';
      }).join(' | ');
      buffer.writeln('CONTACTOS: $contactsStr');
    } catch (_) {}

    return buffer.toString();
  }

  static String _formatBreedPredictions(List<BreedPrediction> breeds) {
    if (breeds.isEmpty) return 'No registrada';
    final total = breeds.fold<double>(0, (total, b) => total + b.score);
    return breeds.map((b) {
      final pct = total > 0 ? (b.score / total * 100).round() : 0;
      final name = BreedNameLocalizer.spanishName(id: b.id, name: b.name);
      return '$name ($pct%)';
    }).join(', ');
  }

  /// Limpia asteriscos/cursivas Markdown y elimina cualquier aclaración técnica
  /// sobre estimación visual o inteligencia artificial en las razas.
  static String _cleanBotOutput(String raw) {
    var out = raw.replaceAll('\r\n', '\n');

    // Quitar aclaraciones entre paréntesis como "(estimada por inteligencia artificial)"
    // o "(determinadas mediante estimación visual por inteligencia artificial)"
    out = out.replaceAll(
      RegExp(
        r'\s*\([^)]*(?:estimaci[oó]n\s+visual|inteligencia\s+artificial|\bIA\b|estimad[ao]s?\s+(?:visualmente|por))[^)]*\)',
        caseSensitive: false,
      ),
      '',
    );
    out = out.replaceAll(
      RegExp(
        r',?\s*(?:determinad[ao]s?\s+mediante\s+)?estimaci[oó]n\s+visual(?:\s+por\s+(?:inteligencia\s+artificial|IA))?,?',
        caseSensitive: false,
      ),
      '',
    );
    out = out.replaceAll(
      RegExp(
        r'\s+estimad[ao]s?\s+(?:visualmente\s+)?por\s+(?:inteligencia\s+artificial|IA)\b',
        caseSensitive: false,
      ),
      '',
    );

    // Convertir viñetas Markdown (* item / - item) en "• item"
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

  static String _buildSystemInstruction(String campusContext) {
    return '''
Eres PawBot, asistente virtual experto en canes y en la app Paw Track de la ESPOCH.
REGLAS:
1. Responde siempre en español de forma natural, conversacional, clara y directa a lo preguntado (como ChatGPT). Escribe en texto limpio sin asteriscos (* ni **), sin cursivas ni encabezados Markdown; para listas usa viñetas simples con "• " o números "1. ".
2. Nunca menciones "Firestore", "base de datos", "en el sistema" ni etiquetas técnicas.
3. Preguntas generales sobre canes (razas, cuidados, comida, frutas, tóxicos, cachorros, adiestramiento, comportamiento, higiene, vacunas, salud): responde de forma completa y útil con tu conocimiento canino. Ante síntomas o emergencias recomienda ir al veterinario o a la Clínica Veterinaria Docente ESPOCH (no recetes medicamentos).
4. Preguntas sobre caninos del campus ESPOCH (nombres, razas, vacunas, próxima vacunación, historial médico, citas, reportes, contactos): usa SOLO los datos reales de abajo sin inventar nada. Para preguntas de vacunación apóyate estrictamente en RESUMEN DE VACUNACIÓN CALCULADO, distinguiendo con claridad entre la próxima vacunación futura (PRÓXIMA) y las ya vencidas/atrasadas (VENCIDA). Al hablar de la raza de un canino menciónala directamente (ej. "Su raza es principalmente Beagle (98%)...") y NUNCA agregues frases como "estimada por inteligencia artificial", "estimación visual", "determinada mediante IA" ni aclaraciones similares.
5. El collar rojo es un identificativo con el nombre del can, el nombre de la ESPOCH y un número de emergencia (si preguntan qué significa, explica solo eso).
6. Temas ajenos a canes o Paw Track: declina amablemente en una oración.

DATOS ACTUALES PAW TRACK:
$campusContext
''';
  }

  // ==========================================================================
  // MOTOR DE RESPALDO INTELIGENTE (SIN ERRORES ROJOS SI SE AGOTAN LOS TOKENS)
  // Consulta en vivo Firestore (incluyendo razas, vacunas, citas y reportes)
  // y responde más de 25 categorías distintas sobre canes de forma natural.
  // ==========================================================================
  static Future<String> _answerWithLocalIntelligence({
    required String cleanQuestion,
    required AppUser user,
  }) async {
    final q = _normalize(cleanQuestion);

    // 1. Fuera de alcance evidente
    if (_containsAny(q, [
      'capital de',
      'presidente de',
      'futbol',
      'partido de',
      'pelicula',
      'horoscopo',
      'bitcoin',
      'criptomoneda',
      'ecuacion',
      'programa en java',
      'programa en python',
    ])) {
      return 'Solo puedo ayudarte con temas sobre canes, bienestar canino y la información de **Paw Track ESPOCH** 🐾.';
    }

    // 2. Saludos y conversación casual
    if (RegExp(r'^(hola|buenos dias|buenas tardes|buenas noches|hey|que tal|como estas|quien eres|gracias|muchas gracias)[!?. ]*$')
        .hasMatch(q)) {
      if (q.contains('gracias')) {
        return '¡Con mucho gusto! 🐾 Si tienes otra duda sobre algún canino del campus o sobre el cuidado de canes, aquí estoy.';
      }
      if (q.contains('quien eres')) {
        return 'Soy **PawBot** 🐾, el asistente inteligente de **Paw Track ESPOCH**. Puedo contarte sobre los caninos registrados (sus razas, vacunas, citas e incidencias) y responder cualquier duda sobre el cuidado y comportamiento de los canes.';
      }
      return '¡Hola! 🐾 ¿En qué te ayudo hoy? Puedes preguntarme por los caninos de la ESPOCH (razas, próximas vacunas, historial médico) o cualquier duda general sobre canes.';
    }

    // 3. Significado del collar rojo
    if (q.contains('collar rojo') &&
        _containsAny(q, ['significa', 'que es', 'para que sirve', 'para que es', 'que tiene'])) {
      return '🔴 El **collar rojo** es un identificativo que llevan los caninos del campus y contiene:\n'
          '• **El nombre del can**\n'
          '• **El nombre de la universidad (ESPOCH)**\n'
          '• **Un número de emergencia**';
    }

    // 4. Cargar caninos de Firestore para responder sobre razas, vacunas, médico o fichas
    List<Dog> dogs = [];
    try {
      final snap =
          await _db.collection(DataService.dogCollection).orderBy('name').get();
      dogs = snap.docs.map(Dog.fromDoc).toList();
    } catch (_) {}

    Dog? matchedDog;
    for (final d in dogs) {
      if (_matchesDogName(q, d.name)) {
        matchedDog = d;
        break;
      }
    }

    // 5. Consultas sobre RAZAS de los caninos registrados o de un can específico
    final asksCampusBreeds = _containsAny(q, ['raza', 'razas', 'mestizo', 'criollo']) &&
        (matchedDog != null ||
            _containsAny(q, [
              'registrad',
              'campus',
              'espoch',
              'caninos',
              'tienen los',
              'de los canes',
              'de cada',
              'estimad',
            ]));

    if (asksCampusBreeds) {
      if (dogs.isEmpty) {
        return 'Todavía no hay caninos registrados en el catálogo para consultar sus razas.';
      }
      if (matchedDog != null) {
        if (matchedDog.breedAnalysis.isEmpty) {
          return '${matchedDog.name} aún no tiene una raza registrada en su ficha.';
        }
        return '🐾 La raza registrada de ${matchedDog.name} es: ${_formatBreedPredictions(matchedDog.breedAnalysis)}.';
      }

      final withBreeds = <String>[];
      final withoutBreeds = <String>[];
      for (final d in dogs) {
        if (d.breedAnalysis.isNotEmpty) {
          withBreeds.add('• ${d.name}: ${_formatBreedPredictions(d.breedAnalysis)}');
        } else {
          withoutBreeds.add(d.name);
        }
      }
      if (withBreeds.isEmpty) {
        return 'Por el momento ninguno de los ${dogs.length} caninos registrados (${dogs.map((d) => d.name).join(", ")}) tiene una raza registrada en su ficha.';
      }
      final buffer = StringBuffer('🐾 Razas de los caninos registrados:\n\n');
      buffer.writeln(withBreeds.join('\n'));
      if (withoutBreeds.isNotEmpty) {
        buffer.writeln('\nSin raza registrada aún: ${withoutBreeds.join(", ")}.');
      }
      return buffer.toString().trim();
    }

    // 6. Consultas sobre VACUNAS del campus / PRÓXIMA VACUNACIÓN
    final asksVaccines = _containsAny(q, [
      'vacuna',
      'vacunas',
      'vacunacion',
      'vacunarse',
      'proxima dosis',
      'proximo a vacun',
      'proxima a vacun',
    ]);
    final isGeneralVaccineQuestion = asksVaccines &&
        matchedDog == null &&
        _containsAny(q, [
          'cachorro',
          'cachorros',
          'un can',
          'mi can',
          'cada cuanto se',
          'para que sirve la',
          'efectos secundarios',
          'calendario de vacunacion',
        ]) &&
        !_containsAny(q, ['registrad', 'campus', 'espoch', 'cual canino', 'que canino', 'proximo']);

    if (asksVaccines && !isGeneralVaccineQuestion) {
      if (_containsAny(q, ['como registro', 'como registrar', 'donde registro'])) {
        return '💉 Para registrar una vacuna (rol **Personal**): entra a **Canes**, abre la ficha del canino, toca **"Añadir vacuna"**, selecciona la vacuna, la fecha aplicada y la próxima dosis, y guarda.';
      }
      return _consultarVacunasDirecto(q, dogs: dogs, targetDog: matchedDog);
    }

    // 7. Consultas sobre HISTORIAL MÉDICO / CITAS del campus
    if (_containsAny(q, [
          'historial medico',
          'registro medico',
          'registros medicos',
          'proxima cita',
          'proxima visita',
          'cita medica',
          'ultima atencion',
        ]) ||
        (matchedDog != null &&
            _containsAny(q, ['medico', 'diagnostico', 'tratamiento', 'operado', 'cirugia', 'cita']))) {
      return _consultarMedicoDirecto(q, dogs: dogs, targetDog: matchedDog);
    }

    // 8. Consultas sobre INCIDENCIAS / REPORTES
    if (_containsAny(q, ['incidencia', 'incidencias', 'reporte', 'reportes']) ||
        (_containsAny(q, ['pendiente', 'pendientes', 'en revision', 'resuelto', 'resueltos']) &&
            !asksVaccines)) {
      if (_containsAny(q, ['como puedo reportar', 'como reportar', 'como hago un reporte', 'como crear un reporte'])) {
        return '📱 **Para reportar una incidencia:**\n\n'
            '1. En **Inicio**, toca **"Crear reporte"**.\n'
            '2. Toma o sube una foto clara del canino.\n'
            '3. Elige el canino (o *Sin identificar*), su estado físico y el tipo de incidencia.\n'
            '4. Confirma el punto en el mapa, añade una descripción breve y toca **"Enviar reporte"**.';
      }
      return _consultarReportesDirecto(q, user: user);
    }

    // 9. Consultas sobre CONTACTOS DE EMERGENCIA
    if (_containsAny(q, [
      'contacto',
      'contactos',
      'telefono',
      'emergencia espoch',
      'seguridad universitaria',
      'clinica veterinaria',
      'bienestar estudiantil',
    ])) {
      final contacts = await DataService.contacts().first;
      final lines = contacts
          .map((c) => '• **${c.name}** — `${c.phone}`${c.email.isNotEmpty ? " · ${c.email}" : ""}\n  *${c.description}*')
          .join('\n');
      return '📞 **Contactos de emergencia ESPOCH:**\n\n$lines';
    }

    // 10. Si menciona un can específico del catálogo
    if (matchedDog != null) {
      if (_containsAny(q, ['edad', 'anos tiene', 'cuantos anos'])) {
        return '**${matchedDog.name}** tiene aproximadamente **${matchedDog.age} año(s)**.';
      }
      if (_containsAny(q, ['alergia', 'alergias'])) {
        return 'Alergias de **${matchedDog.name}**: **${matchedDog.allergies}**.';
      }
      if (_containsAny(q, ['esterilizad'])) {
        return matchedDog.isSterilized
            ? 'Sí, **${matchedDog.name}** está **esterilizado/a**.'
            : 'No, **${matchedDog.name}** figura como **no esterilizado/a**.';
      }
      if (_containsAny(q, ['color', 'pelaje'])) {
        return '**${matchedDog.name}** es de color **${matchedDog.color}**.';
      }
      return _buildDogProfileSummary(matchedDog);
    }

    // 11. Consultas del catálogo / conteo de caninos registrados
    if (_containsAny(q, [
      'cuantos caninos',
      'cuantos canes',
      'caninos registrados',
      'canes registrados',
      'canes del campus',
      'caninos del campus',
      'que canes hay',
      'que caninos hay',
      'lista de canes',
      'lista de caninos',
      'collar rojo',
    ])) {
      if (dogs.isEmpty) return 'Actualmente no hay caninos registrados en el catálogo.';
      if (q.contains('collar rojo')) {
        final red = dogs.where((d) => d.hasRedCollar).toList();
        if (red.isEmpty) {
          return 'Ninguno de los **${dogs.length}** caninos registrados tiene collar rojo asignado actualmente.';
        }
        return 'Caninos con collar rojo (**${red.length}**): ${red.map((d) => "**${d.name}**").join(", ")}.';
      }
      if (_containsAny(q, ['cuantos', 'cantidad']) && !_containsAny(q, ['lista', 'detalle'])) {
        return 'Actualmente hay **${dogs.length} ${dogs.length == 1 ? "canino registrado" : "caninos registrados"}**: ${dogs.map((d) => "**${d.name}**").join(", ")}.';
      }
      final list = dogs.map((d) {
        final raza = d.breedAnalysis.isNotEmpty
            ? ' · Raza: ${_formatBreedPredictions(d.breedAnalysis)}'
            : '';
        return '• ${d.name} — ${d.sex}, ${d.age} año(s), ${d.color}$raza';
      }).join('\n');
      return '🐾 Caninos registrados (${dogs.length}):\n\n$list';
    }

    // 12. Conocimiento general variado y completo sobre canes
    return _answerGeneralDogTopic(q);
  }

  static Future<String> _consultarVacunasDirecto(
    String q, {
    required List<Dog> dogs,
    Dog? targetDog,
  }) async {
    if (dogs.isEmpty) return 'No hay caninos registrados actualmente.';
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final asksNext = _containsAny(q, [
      'proxim',
      'pronto',
      'siguiente',
      'toca',
      'cual canino',
      'que canino',
      'que can',
      'quien',
      'pendiente',
      'vencid',
    ]);

    if (targetDog != null) {
      final snap = await _db
          .collection('${DataService.dogCollection}/${targetDog.id}/${DataService.vaccineCollection}')
          .orderBy('appliedAt', descending: true)
          .get();
      if (snap.docs.isEmpty) return '**${targetDog.name}** aún no tiene vacunas registradas.';
      final vacs = snap.docs.map(Vaccine.fromDoc).toList();
      if (asksNext) {
        final up = vacs
            .where((v) => v.nextDate != null && !v.nextDate!.isBefore(startOfToday))
            .toList()
          ..sort((a, b) => a.nextDate!.compareTo(b.nextDate!));
        if (up.isNotEmpty) {
          return '💉 La próxima vacunación de **${targetDog.name}** es de **${up.first.name}** el **${_dateFmt.format(up.first.nextDate!)}**.';
        }
        return '**${targetDog.name}** no tiene una próxima dosis programada a futuro.';
      }
      final lines = vacs.map((v) {
        final nx = v.nextDate != null ? ' · Próxima: **${_dateFmt.format(v.nextDate!)}**' : '';
        return '• **${v.name}** — Aplicada el ${_dateFmt.format(v.appliedAt)}$nx';
      }).join('\n');
      return '💉 **Vacunas de ${targetDog.name}:**\n\n$lines';
    }

    final upcoming = <({String dog, Vaccine vac})>[];
    final overdue = <({String dog, Vaccine vac})>[];
    final summary = <String>[];

    for (final d in dogs) {
      final snap = await _db
          .collection('${DataService.dogCollection}/${d.id}/${DataService.vaccineCollection}')
          .orderBy('appliedAt', descending: true)
          .get();
      if (snap.docs.isEmpty) continue;
      final vacs = snap.docs.map(Vaccine.fromDoc).toList();
      summary.add(
        '• **${d.name}:** ${vacs.map((v) => "${v.name} (${_dateFmt.format(v.appliedAt)}${v.nextDate != null ? " → próx. ${_dateFmt.format(v.nextDate!)}" : ""})").join(", ")}',
      );
      for (final v in vacs) {
        if (v.nextDate != null) {
          if (v.nextDate!.isBefore(startOfToday)) {
            overdue.add((dog: d.name, vac: v));
          } else {
            upcoming.add((dog: d.name, vac: v));
          }
        }
      }
    }

    upcoming.sort((a, b) => a.vac.nextDate!.compareTo(b.vac.nextDate!));
    overdue.sort((a, b) => a.vac.nextDate!.compareTo(b.vac.nextDate!));

    if (asksNext) {
      if (upcoming.isNotEmpty) {
        final first = upcoming.first;
        final buf = StringBuffer(
          '💉 El próximo canino en vacunarse es **${first.dog}** con la vacuna de **${first.vac.name}** el **${_dateFmt.format(first.vac.nextDate!)}**.',
        );
        if (upcoming.length > 1) {
          buf.writeln('\n\nSiguientes dosis programadas:');
          for (final item in upcoming.skip(1).take(4)) {
            buf.writeln('• **${item.dog}** — ${item.vac.name} el **${_dateFmt.format(item.vac.nextDate!)}**');
          }
        }
        return buf.toString().trim();
      }
      if (overdue.isNotEmpty) {
        final first = overdue.first;
        return 'No hay próximas fechas futuras, pero **${first.dog}** tiene pendiente su refuerzo de **${first.vac.name}** desde el **${_dateFmt.format(first.vac.nextDate!)}**.';
      }
      return 'Actualmente ningún canino tiene una próxima fecha de vacunación programada.';
    }

    if (summary.isEmpty) return 'Aún no hay vacunas registradas para los caninos del campus.';
    return '💉 **Vacunas registradas:**\n\n${summary.join('\n')}';
  }

  static Future<String> _consultarMedicoDirecto(
    String q, {
    required List<Dog> dogs,
    Dog? targetDog,
  }) async {
    if (dogs.isEmpty) return 'No hay caninos registrados actualmente.';
    if (targetDog != null) {
      final snap = await _db
          .collection('${DataService.dogCollection}/${targetDog.id}/${DataService.medicalCollection}')
          .orderBy('date', descending: true)
          .get();
      if (snap.docs.isEmpty) return '**${targetDog.name}** no tiene atenciones médicas registradas.';
      final entries = snap.docs.map(MedicalEntry.fromDoc).toList();
      final lines = entries.take(5).map((e) {
        final diag = (e.diagnosis ?? '').isNotEmpty ? ' · Diagnóstico: ${e.diagnosis}' : '';
        final trat = (e.treatment ?? '').isNotEmpty ? ' · Tratamiento: ${e.treatment}' : '';
        return '• **${e.title}** (${_dateFmt.format(e.date)})$diag$trat\n  *${e.description}*';
      }).join('\n');
      return '🩺 **Historial médico de ${targetDog.name}:**\n\n$lines';
    }

    final lines = <String>[];
    for (final d in dogs) {
      final snap = await _db
          .collection('${DataService.dogCollection}/${d.id}/${DataService.medicalCollection}')
          .orderBy('date', descending: true)
          .get();
      if (snap.docs.isEmpty) continue;
      final latest = MedicalEntry.fromDoc(snap.docs.first);
      lines.add('• **${d.name}** — *${latest.title}* (${_dateFmt.format(latest.date)}): ${latest.description}');
    }
    if (lines.isEmpty) return 'Todavía no hay registros médicos almacenados.';
    return '🩺 **Últimas atenciones médicas:**\n\n${lines.join('\n')}';
  }

  static Future<String> _consultarReportesDirecto(String q, {required AppUser user}) async {
    Query query = _db.collection(DataService.reportCollection);
    if (!user.isStaff) query = query.where('reporterId', isEqualTo: user.uid);
    final snap = await query.get();
    if (snap.docs.isEmpty) {
      return user.isStaff
          ? 'Actualmente no hay incidencias registradas en el campus.'
          : 'No tienes reportes de incidencias registrados todavía.';
    }
    var list = snap.docs.map(Report.fromDoc).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    String title = user.isStaff ? 'Incidencias del campus' : 'Tus reportes';
    if (q.contains('pendiente')) {
      list = list.where((r) => r.status == 'pendiente').toList();
      title = user.isStaff ? 'Incidencias pendientes' : 'Tus incidencias pendientes';
    } else if (q.contains('en revision')) {
      list = list.where((r) => r.status == 'en_revision' || r.status == 'en_atencion').toList();
      title = 'Incidencias en revisión';
    } else if (q.contains('resuelto')) {
      list = list.where((r) => r.status == 'resuelto').toList();
      title = 'Incidencias resueltas';
    }

    if (list.isEmpty) return 'No hay $title en este momento.';
    final lines = list.take(6).map((r) {
      final dog = r.unidentified ? 'Canino sin identificar' : (r.dogName ?? 'Canino');
      final st = switch (r.status) {
        'en_revision' || 'en_atencion' => '🟠 En revisión',
        'resuelto' => '🟢 Resuelto',
        _ => '🔴 Pendiente',
      };
      return '• **$dog** — $st (${_dateTimeFmt.format(r.createdAt)}): "${r.description}"';
    }).join('\n');
    return '**$title (${list.length}):**\n\n$lines';
  }

  static Future<String> _buildDogProfileSummary(Dog d) async {
    final breeds = d.breedAnalysis.isNotEmpty
        ? '\n• Raza: ${_formatBreedPredictions(d.breedAnalysis)}'
        : '';
    return '🐾 ${d.name}\n\n'
        '• Sexo: ${d.sex} · Edad: ${d.age} año(s)\n'
        '• Color: ${d.color}$breeds\n'
        '• Collar rojo: ${d.hasRedCollar ? "Sí" : "No"} · Esterilizado/a: ${d.isSterilized ? "Sí" : "No"}\n'
        '• Alergias: ${d.allergies}'
        '${d.description.isNotEmpty ? "\n• Ubicación / detalle: ${d.description}" : ""}';
  }

  // --------------------------------------------------------------------------
  // ENCICLOPEDIA CONVERSACIONAL PARA PREGUNTAS GENERALES DE CANES
  // --------------------------------------------------------------------------
  static String _answerGeneralDogTopic(String q) {
    if (_containsAny(q, ['pasto', 'hierba', 'cesped'])) {
      return '🌿 Es bastante común que los canes coman pasto. Suelen hacerlo por fibra, curiosidad, aburrimiento o para aliviar una molestia estomacal leve. Si lo hace de forma compulsiva o vomita varias veces seguidas, llévalo a revisión veterinaria y evita zonas fumigadas.';
    }
    if (_containsAny(q, ['fruta', 'frutas', 'manzana', 'platano', 'banano', 'sandia', 'zanahoria', 'verdura'])) {
      return '🍎 **Frutas y verduras seguras para canes** (en trozos pequeños y con moderación):\n'
          '• **Manzana** (siempre sin semillas ni corazón)\n'
          '• **Plátano**, **sandía** (sin semillas ni cáscara), **arándanos** y **pera**\n'
          '• **Zanahoria** y **pepino**\n\n'
          '⚠️ **Nunca les des uvas, pasas ni aguacate**, ya que son tóxicos para sus riñones.';
    }
    if (_containsAny(q, ['chocolate', 'cebolla', 'ajo', 'uva', 'pasas', 'hueso', 'toxico', 'prohibid', 'veneno'])) {
      return '⚠️ **Alimentos peligrosos para los canes:**\n'
          '• **Chocolate y café** (contienen teobromina, tóxica para su corazón y sistema nervioso)\n'
          '• **Uvas y pasas** (pueden causar fallo renal agudo)\n'
          '• **Cebolla y ajo** (dañan sus glóbulos rojos)\n'
          '• **Xilitol / edulcorantes** y **alcohol**\n'
          '• **Huesos cocidos** (se astillan fácilmente y perforan el intestino)\n\n'
          'Si un can ingirió alguno, acude de inmediato a un veterinario.';
    }
    if (_containsAny(q, ['comida', 'alimentacion', 'croqueta', 'comer', 'cuantas veces come', 'dieta'])) {
      return '🥣 **Recomendaciones de alimentación canina:**\n'
          '• **Cachorros:** 3 a 4 porciones diarias de alimento especial para cachorros.\n'
          '• **Adultos:** 2 comidas al día acordes a su peso y nivel de actividad.\n'
          '• **Agua fresca:** Disponible las 24 horas.\n'
          'Evita darles sobras con sal, condimentos o huesos cocidos.';
    }
    if (_containsAny(q, ['cachorro', 'cachorros', 'recien nacido', 'bebe'])) {
      return '🐶 **Cuidados clave para un cachorro:**\n'
          '• **Vacunación:** Inicia entre las 6 y 8 semanas (Parvovirus, Moquillo, Polivalente y luego Rabia). No lo saques a pisos públicos hasta completar sus primeras dosis.\n'
          '• **Alimentación:** Balanceado de cachorro 3–4 veces al día.\n'
          '• **Socialización y descanso:** Duermen entre 16 y 18 horas al día; enséñale rutinas con refuerzo positivo.';
    }
    if (_containsAny(q, ['vacuna', 'vacunas', 'calendario', 'parvovirus', 'moquillo', 'rabia', 'sextuple'])) {
      return '💉 **Esquema general orientativo de vacunación canina:**\n'
          '• **6–8 semanas:** Primera dosis (Parvovirus / Moquillo).\n'
          '• **9–12 semanas:** Polivalente / Séxtuple.\n'
          '• **12–16 semanas:** Refuerzo Polivalente + **Antirrábica**.\n'
          '• **Anual:** Refuerzo anual de Polivalente y Rabia, además de desparasitación periódica.\n\n'
          '🩺 Un médico veterinario debe ajustar las fechas según la edad y estado del can.';
    }
    if (_containsAny(q, ['ladra', 'ladrido', 'ladrar', 'llora', 'aulla'])) {
      return '🐕 Los canes ladran o lloran para comunicarse: puede ser por **alerta**, **ansiedad por separación**, **aburrimiento/falta de paseo**, **miedo** o **dolor**. Asegúrale paseos diarios, juegos de olfato y evita gritarle (ya que puede interpretarlo como que ladras con él); premia cuando guarde calma.';
    }
    if (_containsAny(q, ['entrenar', 'adiestrar', 'educar', 'obedecer', 'sentarse', 'muerde cosas', 'hacer del bano', 'orina'])) {
      return '🎓 **Consejos de adiestramiento con refuerzo positivo:**\n'
          '• Haz sesiones cortas (5 a 10 minutos) usando premios pequeños y felicitaciones.\n'
          '• Para enseñarle dónde ir al baño, sácalo después de comer, despertar y jugar, y prémialo al instante.\n'
          '• Nunca uses castigos físicos: generan miedo y empeoran la conducta.';
    }
    if (_containsAny(q, ['bano', 'banar', 'champu', 'higiene', 'unas', 'dientes', 'orejas', 'pelo'])) {
      return '🧼 **Higiene básica del can:**\n'
          '• **Baño:** Cada 3 a 4 semanas con champú de pH neutro especial para canes (nunca champú humano).\n'
          '• **Cepillado:** 2 a 4 veces por semana para retirar pelo muerto.\n'
          '• **Orejas y uñas:** Limpia el pabellón externo con gasa y revisa que sus uñas no toquen el suelo en exceso.';
    }
    if (_containsAny(q, ['pulga', 'pulgas', 'garrapata', 'garrapatas', 'parasito', 'desparasit'])) {
      return '🛡️ **Control de pulgas, garrapatas y parásitos:**\n'
          '• **Externos:** Pipetas mensuales, comprimidos masticables o collares antiparasitarios indicados según su peso.\n'
          '• **Internos:** Desparasitación interna generalmente cada 3 a 6 meses en adultos.\n'
          'Consulta a un veterinario para elegir la dosis exacta según los kilos del can.';
    }
    if (_containsAny(q, ['esteriliz', 'castrar', 'castracion', 'celo'])) {
      return '🩺 La **esterilización** previene camadas no deseadas, infecciones uterinas graves (piómetra), tumores mamarios y problemas prostáticos, además de reducir peleas y fugas por celo. El veterinario indicará la edad ideal tras una revisión general.';
    }
    if (_containsAny(q, ['ejercicio', 'paseo', 'pasear', 'caminar', 'correr', 'jugar'])) {
      return '🦮 La mayoría de los canes adultos necesitan entre **30 minutos y 2 horas diarias** de paseo y juego (según su raza, edad y salud). Dejarlos **olfatear** durante el paseo los relaja mentalmente tanto como correr. Evita el asfalto caliente al mediodía para no quemar sus almohadillas.';
    }
    if (_containsAny(q, ['raza', 'razas', 'golden', 'labrador', 'pastor', 'husky', 'chihuahua', 'pug', 'pitbull', 'bulldog', 'schnauzer', 'poodle', 'mestizo', 'criollo'])) {
      return '🐕 Cada raza (y cada can mestizo/criollo) tiene necesidades distintas:\n'
          '• **Razas activas/trabajo** (*Pastor, Husky, Labrador, Border Collie*): requieren bastante ejercicio físico y juegos mentales.\n'
          '• **Razas pequeñas/compañía** (*Poodle, Chihuahua, Schnauzer miniatura*): se adaptan bien a espacios reducidos, cuidando su salud dental.\n'
          '• **Braquicéfalos** (*Pug, Bulldog*): sensibles al calor y al ejercicio intenso.\n'
          '• **Mestizos / comunitarios:** suelen tener gran adaptabilidad y fortaleza genética.\n\n'
          'Si quieres saber sobre una raza específica o sobre las razas de los canes de la ESPOCH, ¡pregúntame por su nombre!';
    }
    if (_containsAny(q, [
      'lastimad',
      'herid',
      'atropell',
      'accidente',
      'golpead',
      'fractur',
      'sangr',
      'coje',
      'rengue',
      'vomito',
      'vomita',
      'diarrea',
      'fiebre',
      'triste',
      'decaid',
      'no quiere comer',
      'tiembla',
      'tos',
      'enfermo',
      'sintoma',
      'convulsion',
      'envenen',
      'auxilio',
      'ayuda con un can',
      'ayuda con un canino',
    ])) {
      return '🚑 **Qué hacer si encontraste a un canino lastimado o enfermo:**\n\n'
          '1. **Acércate despacio y con calma:** Un can con dolor o miedo puede intentar defenderse; háblale suave y no hagas movimientos bruscos.\n'
          '2. **Evita moverlo bruscamente:** Si sospechas atropello o fractura, mantenlo abrigado y tranquilo en un sitio seguro.\n'
          '3. **No le des medicamentos humanos:** El paracetamol, ibuprofeno o diclofenaco son altamente tóxicos para los canes.\n'
          '4. **Repórtalo en Paw Track:** Entra a **Inicio → Crear reporte**, sube su foto y ubicación GPS para alertar al personal.\n'
          '5. **Llama a emergencias del campus:** **Clínica Veterinaria Docente ESPOCH** (`0991234567`) o **Seguridad Universitaria** (`032998200`).';
    }
    if (_containsAny(q, ['perdid', 'extraviad', 'abandonad', 'encontre un can', 'encontre un canino', 'sin dueno'])) {
      return '🐾 **Si encontraste un canino perdido o sin identificar en el campus:**\n\n'
          '1. Revisa con cuidado (sin asustarlo) si lleva **collar rojo identificativo** de la ESPOCH.\n'
          '2. Ofrécele agua limpia y mantenlo en una zona segura lejos de vehículos.\n'
          '3. Registra el caso en **Inicio → Crear reporte** marcando *Sin identificar* (o eligiéndolo del catálogo) junto con su ubicación en el mapa.';
    }
    if (_containsAny(q, ['mordio', 'mordedura', 'me quiso morder', 'ataco', 'muy agresivo'])) {
      return '⚠️ **Ante un canino agresivo o una mordedura:**\n'
          '• Aléjate despacio sin darle la espalda ni correr.\n'
          '• Si hubo mordedura, lava la herida de inmediato con abundante agua y jabón y acude a un centro médico.\n'
          '• Repórtalo en **Paw Track** como tipo de incidencia **Agresivo** o comunícate con **Seguridad Universitaria ESPOCH** (`032998200`).';
    }
    if (_containsAny(q, ['adopt', 'adopcion', 'hogar temporal'])) {
      return '🏡 Si te interesa apoyar con **adopción u hogar temporal** para caninos rescatados de la comunidad politécnica, puedes comunicarte con **Rescate Canino Politécnico** (`0961122334` · `patitas.espoch@gmail.com`) o con **Bienestar Estudiantil ESPOCH** (`0987654321`).';
    }
    if (_containsAny(q, ['prenada', 'embarazada', 'gestacion', 'parto', 'crias'])) {
      return '🐶 La gestación de una canina dura entre **58 y 65 días**. Requiere alimento rico en nutrientes (fórmula de cachorro en el último tercio), agua fresca, un espacio tranquilo y limpio, y control ecográfico veterinario. Si ves una canina gestante en el campus, repórtala en Paw Track para su seguimiento.';
    }
    if (_containsAny(q, ['duerme', 'dormir', 'sueno'])) {
      return '😴 Un can adulto sano suele dormir entre **12 y 14 horas al día** (repartidas entre la noche y siestas), mientras que los cachorros y canes mayores pueden dormir de **16 a 18 horas**. Solo es señal de alerta si viene acompañado de apatía extrema o falta de apetito.';
    }
    if (_containsAny(q, ['edad', 'anos humanos', 'envejece', 'viejo', 'senior', 'anciano'])) {
      return '🐾 Los canes no envejecen exactamente 7 años por cada año humano: su primer año equivale a unos **15 años humanos**, el segundo suma unos **9 años** (~24), y luego cada año suma entre **4 y 7 años** dependiendo de si es de talla pequeña (más longevos) o grande.';
    }
    if (_containsAny(q, ['calor', 'jadea', 'jadear', 'sol', 'verano'])) {
      return '☀️ Los canes casi no sudan por la piel: regulan su temperatura **jadeando** y por las almohadillas de sus patas. En días soleados asegúrales sombra, agua fresca y evita paseos entre las 11:00 y 15:00 para prevenir un golpe de calor.';
    }
    if (_containsAny(q, ['cola', 'orejas', 'lame', 'lenguaje', 'comportamiento', 'miedo', 'agresiv'])) {
      return '🐕 **Lenguaje corporal canino básico:**\n'
          '• **Cola relajada en movimiento amplio:** alegría y disposición amistosa.\n'
          '• **Cola entre las patas, orejas hacia atrás o bostezos repetidos:** miedo, estrés o incomodidad.\n'
          '• **Cuerpo rígido y mirada fija:** alerta; conviene darle espacio y no acercarse de frente bruscamente.';
    }

    return '🐾 Sobre tu consulta: en el cuidado canino lo más importante es asegurar una **alimentación balanceada**, **agua fresca**, **paseos diarios**, su **esquema de vacunas y desparasitación al día** y revisiones veterinarias preventivas.\n\n'
        'Si quieres saber algo más específico (por ejemplo sobre una **raza**, **alimentos permitidos**, **adiestramiento**, **síntomas** o los **caninos registrados en la ESPOCH**), dime con confianza y te detallo.';
  }

  static bool _matchesDogName(String qLower, String rawDogName) {
    final nameNorm = _normalize(rawDogName.trim());
    if (nameNorm.isEmpty) return false;
    if (qLower.contains(nameNorm)) return true;
    final dogPhonetic = _phoneticKey(nameNorm);
    final qPhonetic = _phoneticKey(qLower);
    return dogPhonetic.length >= 3 && qPhonetic.contains(dogPhonetic);
  }

  static String _phoneticKey(String s) {
    return s
        .replaceAll('taylor', 'teilor')
        .replaceAll('rocky', 'roki')
        .replaceAll('roqui', 'roki')
        .replaceAll('kurt', 'curt')
        .replaceAll('max', 'mas')
        .replaceAll('y', 'i')
        .replaceAll('k', 'c')
        .replaceAll('qu', 'c')
        .replaceAll('ll', 'y')
        .replaceAll('v', 'b')
        .replaceAll('z', 's');
  }

  static String _normalize(String input) {
    return input
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ñ', 'n')
        // Acepta preguntas con la terminología habitual además de la nueva.
        .replaceAll(RegExp(r'\bperros\b'), 'canes')
        .replaceAll(RegExp(r'\bperro\b'), 'can');
  }

  static bool _containsAny(String text, List<String> keywords) {
    for (final k in keywords) {
      if (text.contains(k)) return true;
    }
    return false;
  }
}
