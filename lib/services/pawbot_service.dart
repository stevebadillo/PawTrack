import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../models/models.dart';
import 'data_service.dart';

// ============================================================================
// MODELO DE MENSAJE DEL CHATBOT (PawBotMessage)
// Representa cada intervención en la conversación entre el usuario y PawBot.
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
// Integrado con Firebase AI Logic (Gemini Developer API - Plan gratuito Spark)
// sin claves privadas en el código fuente.
//
// Flujo de funcionamiento:
// 1. Verifica la sesión activa en Firebase Auth y el rol del usuario.
// 2. Recupera en tiempo real los datos autorizados de Firestore:
//    - Catálogo de caninos ('canes'), incluyendo sus RAZAS ESTIMADAS ('breedAnalysis')
//    - Vacunas y próximas dosis ('vacunas')
//    - Historial médico y próximas citas ('registros_medicos')
//    - Incidencias ('reportes', filtradas por rol)
//    - Contactos de emergencia ('contactos')
// 3. Envía la pregunta + el historial de conversación + el contexto real
//    al modelo Gemini (gemini-2.5-flash) mediante Firebase AI Logic para
//    responder de forma natural, inteligente y variada como un asistente IA.
// ============================================================================
class PawBotService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final DateFormat _dateFmt = DateFormat('dd/MM/yyyy');
  static final DateFormat _dateTimeFmt = DateFormat('dd/MM/yyyy HH:mm');

  // Clave opcional por variable de entorno (--dart-define=GEMINI_API_KEY=...)
  // solo como respaldo si se compila con clave externa (nunca fija en código).
  static const String _geminiEnvKey =
      String.fromEnvironment('GEMINI_API_KEY', defaultValue: '');

  // Modelos Gemini a probar en orden de prioridad en Firebase AI Logic
  static const List<String> _geminiModels = [
    'gemini-2.5-flash',
    'gemini-2.0-flash',
  ];

  // --------------------------------------------------------------------------
  // PUNTO DE ENTRADA PRINCIPAL PARA PROCESAR UNA PREGUNTA DEL USUARIO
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

    // 1. Verificación obligatoria de identidad en Firebase Auth
    final currentUser = _auth.currentUser;
    if (currentUser == null || currentUser.uid != user.uid) {
      return PawBotMessage(
        text:
            'Tu sesión no está activa o no pudo verificarse. Por favor vuelve a iniciar sesión.',
        isUser: false,
        isError: true,
      );
    }

    // 2. Cargar en tiempo real los datos autorizados de Firestore (incluyendo razas)
    final campusContext = await _buildAuthorizedCampusContext(user);

    // 3. Construir instrucciones del sistema para Gemini
    final systemInstruction = _buildSystemInstruction(
      user: user,
      campusContext: campusContext,
    );

    // 4. Preparar historial reciente (hasta 10 turnos) para memoria conversacional
    final conversationTurns = <Content>[];
    final validHistory = history
        .where((m) => !m.isError && m.text.trim().isNotEmpty)
        .toList();
    // Omitir el mensaje inicial de bienvenida para no sesgar las respuestas
    final turnsWithoutWelcome =
        validHistory.length > 1 ? validHistory.sublist(1) : <PawBotMessage>[];
    final recentTurns = turnsWithoutWelcome.length > 10
        ? turnsWithoutWelcome.sublist(turnsWithoutWelcome.length - 10)
        : turnsWithoutWelcome;

    for (final msg in recentTurns) {
      if (msg.isUser) {
        conversationTurns.add(Content.text(msg.text));
      } else {
        conversationTurns.add(Content.model([TextPart(msg.text)]));
      }
    }
    conversationTurns.add(Content.text(cleanQuestion));

    // 5. Llamar a Firebase AI Logic (Gemini Developer API - sin clave en código)
    String? lastError;
    for (final modelName in _geminiModels) {
      try {
        final model = FirebaseAI.googleAI(auth: _auth).generativeModel(
          model: modelName,
          systemInstruction: Content.system(systemInstruction),
          generationConfig: GenerationConfig(
            temperature: 0.65,
            maxOutputTokens: 700,
          ),
        );

        final response = await model
            .generateContent(conversationTurns)
            .timeout(const Duration(seconds: 25));

        final replyText = response.text?.trim();
        if (replyText != null && replyText.isNotEmpty) {
          return PawBotMessage(text: replyText, isUser: false);
        }
      } catch (e) {
        lastError = e.toString();
        debugPrint('PawBot FirebaseAI ($modelName) error: $e');
      }
    }

    // 6. Respaldo opcional si se inyectó GEMINI_API_KEY por --dart-define
    if (_geminiEnvKey.isNotEmpty) {
      final restReply = await _callGeminiDirectRest(
        systemInstruction: systemInstruction,
        history: recentTurns,
        question: cleanQuestion,
      );
      if (restReply != null) {
        return PawBotMessage(text: restReply, isUser: false);
      }
    }

    // 7. Si Firebase AI Logic devolvió error por falta de activación en la consola,
    // avisar con claridad en vez de dar respuestas repetitivas falsas.
    final errLower = (lastError ?? '').toLowerCase();
    if (errLower.contains('not been used') ||
        errLower.contains('disabled') ||
        errLower.contains('firebasevertexai') ||
        errLower.contains('api_key_service_blocked') ||
        errLower.contains('permission_denied') ||
        errLower.contains('403')) {
      return PawBotMessage(
        text:
            '⚠️ **Falta activar Firebase AI Logic en tu consola de Firebase:**\n\n'
            '1. Entra a **Firebase Console** → proyecto **PawTrack ESPOCH**.\n'
            '2. En el menú izquierdo toca **Servicios de IA** → **AI Logic**.\n'
            '3. Haz clic en **Comenzar** y selecciona **Gemini Developer API** (Plan gratuito Spark).\n\n'
            'En cuanto lo actives, PawBot responderá automáticamente con Gemini.',
        isUser: false,
        isError: true,
      );
    }

    if (errLower.contains('quota') || errLower.contains('429') || errLower.contains('resource_exhausted')) {
      return PawBotMessage(
        text:
            '⏳ Se alcanzó temporalmente el límite de consultas por minuto de Gemini. Espera unos segundos e inténtalo de nuevo.',
        isUser: false,
        isError: true,
      );
    }

    return PawBotMessage(
      text:
          'No pude conectarme con el servicio de inteligencia artificial en este momento. Verifica tu conexión a internet e inténtalo nuevamente.',
      isUser: false,
      isError: true,
    );
  }

  // --------------------------------------------------------------------------
  // CONSTRUCTOR DEL CONTEXTO REAL AUTORIZADO DESDE CLOUD FIRESTORE
  // Incluye caninos, RAZAS ESTIMADAS (breedAnalysis), vacunas, historial
  // médico, incidencias (filtradas por rol) y contactos de emergencia.
  // --------------------------------------------------------------------------
  static Future<String> _buildAuthorizedCampusContext(AppUser user) async {
    final now = DateTime.now();
    final buffer = StringBuffer();
    buffer.writeln('FECHA Y HORA ACTUAL: ${_dateTimeFmt.format(now)}');
    buffer.writeln(
        'ROL DEL USUARIO ACTUAL: ${user.isStaff ? "Personal autorizado del campus (puede ver todas las incidencias)" : "Estudiante (solo puede ver sus propios reportes de incidencias)"}');
    buffer.writeln();

    // 1. Caninos + razas estimadas + vacunas + historial médico
    try {
      final dogsSnap =
          await _db.collection(DataService.dogCollection).orderBy('name').get();
      buffer.writeln('=== CANINOS REGISTRADOS EN PAW TRACK (${dogsSnap.docs.length}) ===');

      if (dogsSnap.docs.isEmpty) {
        buffer.writeln('No hay caninos registrados actualmente.');
      } else {
        for (final dogDoc in dogsSnap.docs) {
          final d = Dog.fromDoc(dogDoc);
          final breedsText = _formatBreedPredictions(d.breedAnalysis);

          buffer.writeln('- Canino: ${d.name}');
          buffer.writeln(
              '  Sexo: ${d.sex} | Edad aprox.: ${d.age} año(s) | Color: ${d.color} | Collar rojo: ${d.hasRedCollar ? "Sí" : "No"} | Esterilizado: ${d.isSterilized ? "Sí" : "No"} | Alergias: ${d.allergies}');
          buffer.writeln('  Razas estimadas (IA): $breedsText');
          if (d.description.isNotEmpty) {
            buffer.writeln('  Descripción: ${d.description}');
          }

          // Vacunas del canino
          try {
            final vacSnap = await dogDoc.reference
                .collection(DataService.vaccineCollection)
                .orderBy('appliedAt', descending: true)
                .get();
            if (vacSnap.docs.isEmpty) {
              buffer.writeln('  Vacunas: Ninguna registrada.');
            } else {
              final vacList = vacSnap.docs.map((vDoc) {
                final v = Vaccine.fromDoc(vDoc);
                final next = v.nextDate != null
                    ? ', próxima dosis: ${_dateFmt.format(v.nextDate!)}'
                    : ', sin próxima dosis programada';
                final notes = v.notes.isNotEmpty ? ' (notas: ${v.notes})' : '';
                return '${v.name} (aplicada: ${_dateFmt.format(v.appliedAt)}$next)$notes';
              }).join(' ; ');
              buffer.writeln('  Vacunas: $vacList');
            }
          } catch (_) {}

          // Historial médico del canino
          try {
            final medSnap = await dogDoc.reference
                .collection(DataService.medicalCollection)
                .orderBy('date', descending: true)
                .get();
            if (medSnap.docs.isEmpty) {
              buffer.writeln('  Historial médico: Sin registros médicos.');
            } else {
              final medList = medSnap.docs.take(8).map((mDoc) {
                final m = MedicalEntry.fromDoc(mDoc);
                final details = <String>[
                  '${m.title} (${_dateFmt.format(m.date)})',
                  if (m.vetOrClinic != null && m.vetOrClinic!.isNotEmpty)
                    'vet: ${m.vetOrClinic}',
                  if (m.diagnosis != null && m.diagnosis!.isNotEmpty)
                    'diagnóstico: ${m.diagnosis}',
                  if (m.treatment != null && m.treatment!.isNotEmpty)
                    'tratamiento: ${m.treatment}',
                  if (m.description.isNotEmpty) 'obs: ${m.description}',
                  if (m.nextVisit != null)
                    'próxima cita: ${_dateTimeFmt.format(m.nextVisit!)}',
                ];
                return details.join(', ');
              }).join(' ; ');
              buffer.writeln('  Historial médico: $medList');
            }
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('PawBot error leyendo canes: $e');
    }

    buffer.writeln();

    // 2. Incidencias / Reportes (con control de permisos por rol)
    try {
      Query q = _db.collection(DataService.reportCollection);
      if (!user.isStaff) {
        q = q.where('reporterId', isEqualTo: user.uid);
      }
      final repSnap = await q.get();
      final reports = repSnap.docs.map(Report.fromDoc).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

      final scopeLabel = user.isStaff
          ? 'INCIDENCIAS DEL CAMPUS'
          : 'REPORTES PROPIOS DEL ESTUDIANTE ACTUAL';
      buffer.writeln('=== $scopeLabel (${reports.length}) ===');

      if (reports.isEmpty) {
        buffer.writeln('No hay incidencias registradas.');
      } else {
        for (final r in reports.take(25)) {
          final dogLabel =
              r.unidentified ? 'Canino sin identificar' : (r.dogName ?? 'Canino');
          final breedsText = r.breedAnalysis.isNotEmpty
              ? ' | Razas detectadas en reporte: ${_formatBreedPredictions(r.breedAnalysis)}'
              : '';
          final note =
              r.staffNote.isNotEmpty ? ' | Nota del personal: ${r.staffNote}' : '';
          buffer.writeln(
              '- Reporte (${_dateTimeFmt.format(r.createdAt)}): $dogLabel | Estado: ${r.status} | Tipo: ${r.incidentType} | Estado físico: ${r.dogStatus} | Descripción: "${r.description}"$breedsText$note');
        }
      }
    } catch (e) {
      debugPrint('PawBot error leyendo reportes: $e');
    }

    buffer.writeln();

    // 3. Contactos de emergencia ESPOCH
    try {
      final contacts = await DataService.contacts().first;
      buffer.writeln('=== CONTACTOS DE EMERGENCIA ESPOCH ===');
      for (final c in contacts) {
        buffer.writeln(
            '- ${c.name} (${c.role}) | Teléfono: ${c.phone} | Correo: ${c.email} | ${c.description}');
      }
    } catch (_) {}

    return buffer.toString();
  }

  /// Formatea la lista de razas estimadas (`breedAnalysis`) con los mismos
  /// porcentajes relativos que muestra BreedAnalysisCard.
  static String _formatBreedPredictions(List<BreedPrediction> breeds) {
    if (breeds.isEmpty) return 'Sin análisis de raza registrado';
    final total = breeds.fold<double>(0, (sum, b) => sum + b.score);
    return breeds.map((b) {
      final pct = total > 0 ? (b.score / total * 100).round() : 0;
      return '${b.name} ($pct%)';
    }).join(', ');
  }

  // --------------------------------------------------------------------------
  // INSTRUCCIONES DEL SISTEMA PARA GEMINI (PERSONALIDAD Y REGLAS DE PAWBOT)
  // --------------------------------------------------------------------------
  static String _buildSystemInstruction({
    required AppUser user,
    required String campusContext,
  }) {
    return '''
Eres **PawBot**, un asistente virtual inteligente y experto en perros, bienestar animal y en la aplicación móvil **Paw Track** de la Escuela Superior Politécnica de Chimborazo (ESPOCH).

ESTILO DE RESPUESTA:
- Responde de forma natural, conversacional, amigable y variada (como un asistente IA moderno), siempre en **español**.
- Responde **directamente a lo que el usuario pregunta**, sin repetir respuestas genéricas ni soltar bloques innecesarios de información que no pidió.
- NUNCA menciones palabras técnicas como "Cloud Firestore", "base de datos", "colección", "documento", "contexto" ni etiquetas internas.

CÓMO RESPONDER SEGÚN EL TIPO DE PREGUNTA:
1. **Preguntas generales sobre perros y mascotas** (razas de perros, características de cualquier raza, cuidados, alimentación, cachorros, comportamiento, adiestramiento, higiene, vacunas en general, prevención de enfermedades, curiosidades, primeros auxilios):
   - Responde libremente con todo tu conocimiento general sobre perros de forma clara, útil y completa, adaptándote a la pregunta exacta del usuario.
   - Si el usuario describe síntomas médicos, lesiones o emergencias, da orientación preventiva segura y recomienda acudir siempre a un médico veterinario (o a la Clínica Veterinaria Docente de la ESPOCH). No recetes medicamentos ni emitas diagnósticos definitivos.

2. **Preguntas sobre los caninos de Paw Track (ESPOCH)** (nombres, cuántos hay, **razas estimadas**, edades, alergias, vacunas, próximas fechas de vacunación, historial médico, citas, incidencias/reportes, contactos de emergencia):
   - Usa **EXCLUSIVAMENTE** los datos reales incluidos abajo en la sección de información del campus.
   - **NUNCA inventes** perros, razas, fechas, vacunas, tratamientos ni reportes. Si un canino no tiene razas estimadas, vacunas o registros médicos, indícalo con claridad.
   - Si preguntan por la **raza** de un canino del campus, indica sus razas estimadas con sus porcentajes y aclara brevemente que es una estimación visual por IA (no un examen genético).
   - Si preguntan **cuál canino está próximo a vacunación**, compara las fechas de próxima dosis con la FECHA Y HORA ACTUAL y responde directamente diciendo el nombre del canino, la vacuna y la fecha más cercana.
   - Si el usuario es Estudiante y pregunta por reportes de otros usuarios, indícale amablemente que solo puede consultar sus propios reportes.

3. **Collar rojo en la ESPOCH**:
   - El **collar rojo** es un identificativo que llevan los caninos del campus y contiene: **el nombre del perro**, **el nombre de la universidad (ESPOCH)** y **un número de emergencia**.
   - Si preguntan "¿Qué significa el collar rojo?", responde únicamente su significado (sin listar perros a menos que pregunten qué perros lo llevan).

4. **Ayuda sobre cómo usar Paw Track**:
   - Explica pasos claros según las pantallas de la app: Inicio (Crear reporte, Mapa, Contactos, Dato curioso), Perros (catálogo, ficha con razas estimadas, vacunas e historial médico), Reportes (envío con foto validada por IA y GPS, edición mientras esté pendiente), Notificaciones y PawBot.

5. **Temas fuera de alcance**:
   - Si la pregunta no tiene ninguna relación con perros, bienestar animal o Paw Track (por ejemplo, fútbol, política, matemáticas o programación), declina con amabilidad en 1 o 2 frases diciendo que solo puedes ayudar con temas caninos y Paw Track.

--- INFORMACIÓN ACTUAL DE PAW TRACK ESPOCH ---
$campusContext
''';
  }

  // --------------------------------------------------------------------------
  // RESPALDO DIRECTO POR REST SI SE COMPILÓ CON --dart-define=GEMINI_API_KEY
  // --------------------------------------------------------------------------
  static Future<String?> _callGeminiDirectRest({
    required String systemInstruction,
    required List<PawBotMessage> history,
    required String question,
  }) async {
    try {
      final contents = <Map<String, dynamic>>[];
      for (final msg in history) {
        contents.add({
          'role': msg.isUser ? 'user' : 'model',
          'parts': [
            {'text': msg.text}
          ],
        });
      }
      contents.add({
        'role': 'user',
        'parts': [
          {'text': question}
        ],
      });

      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$_geminiEnvKey',
      );
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'system_instruction': {
                'parts': [
                  {'text': systemInstruction}
                ]
              },
              'contents': contents,
              'generationConfig': {
                'temperature': 0.65,
                'maxOutputTokens': 700,
              },
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final text =
            data['candidates']?[0]?['content']?['parts']?[0]?['text']?.toString();
        if (text != null && text.trim().isNotEmpty) {
          return text.trim();
        }
      }
    } catch (e) {
      debugPrint('PawBot Direct REST error: $e');
    }
    return null;
  }
}
