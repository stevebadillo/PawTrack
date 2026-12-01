import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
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
// Consulta de manera controlada los datos reales de Paw Track (validando
// autenticación y rol del usuario) y responde de forma directa, natural y
// precisa únicamente a lo que el usuario pregunta.
// ============================================================================
class PawBotService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final DateFormat _dateFmt = DateFormat('dd/MM/yyyy');
  static final DateFormat _dateTimeFmt = DateFormat('dd/MM/yyyy HH:mm');

  // Clave opcional de Gemini inyectada por entorno (--dart-define=GEMINI_API_KEY=...)
  // Cumple la restricción de seguridad de NO exponer claves privadas en el código fuente.
  static const String _geminiEnvKey =
      String.fromEnvironment('GEMINI_API_KEY', defaultValue: '');

  // Endpoint REST gratuito de IA generativa (sin clave privada en cliente)
  static const String _freeAiEndpoint = 'https://text.pollinations.ai/openai';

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

    // Verificación obligatoria de identidad en Firebase Auth
    final currentUser = _auth.currentUser;
    if (currentUser == null || currentUser.uid != user.uid) {
      return PawBotMessage(
        text:
            'Tu sesión no está activa o no pudo verificarse. Por favor vuelve a iniciar sesión para realizar consultas.',
        isUser: false,
        isError: true,
      );
    }

    final qLower = _normalize(cleanQuestion);

    // Verificar si la pregunta está fuera del alcance de PawTrack / cuidado canino
    if (_isOutOfScope(qLower)) {
      return PawBotMessage(
        text:
            'Soy **PawBot**, el asistente de **Paw Track ESPOCH** 🐾. '
            'Solo puedo responder preguntas sobre los caninos del campus, sus vacunas, historial médico, reportes de incidencias, cuidado animal y el uso de la aplicación.',
        isUser: false,
      );
    }

    try {
      final intent = _detectIntent(qLower);

      if (intent == _PawBotIntent.firestoreDogs ||
          intent == _PawBotIntent.firestoreVaccines ||
          intent == _PawBotIntent.firestoreMedical ||
          intent == _PawBotIntent.firestoreReports ||
          intent == _PawBotIntent.firestoreContacts) {
        final firestoreResponse = await _executeFirestoreFunction(
          intent: intent,
          qLower: qLower,
          originalQuestion: cleanQuestion,
          user: user,
        );
        return PawBotMessage(
          text: firestoreResponse,
          isUser: false,
        );
      }

      // Si el usuario menciona el nombre de algún perro registrado (por texto o voz),
      // respondemos directamente sobre ese canino según lo que pregunte.
      final matchedDog = await _findDogMentionedInQuestion(qLower);
      if (matchedDog != null) {
        if (_containsAny(qLower, ['vacuna', 'vacunas', 'vacunacion', 'dosis', 'refuerzo'])) {
          return PawBotMessage(
            text: await _consultarVacunasFirestore(qLower, preMatchedDog: matchedDog),
            isUser: false,
          );
        }
        if (_containsAny(qLower, ['medico', 'historial', 'tratamiento', 'diagnostico', 'cita'])) {
          return PawBotMessage(
            text: await _consultarHistorialMedicoFirestore(qLower, preMatchedDog: matchedDog),
            isUser: false,
          );
        }
        final specificAnswer = _answerSpecificDogAttribute(matchedDog, qLower);
        if (specificAnswer != null) {
          return PawBotMessage(text: specificAnswer, isUser: false);
        }
        final dogSummary = await _buildCompleteDogFicha(matchedDog);
        return PawBotMessage(
          text: dogSummary,
          isUser: false,
        );
      }

      // Consulta de orientación sobre cuidado canino o ayuda de PawTrack
      final answer = await _answerGeneralOrAppQuestion(
        cleanQuestion: cleanQuestion,
        qLower: qLower,
        user: user,
        history: history,
      );

      return PawBotMessage(
        text: answer,
        isUser: false,
      );
    } catch (_) {
      return PawBotMessage(
        text:
            'Ocurrió un inconveniente al consultar la información. Verifica tu conexión a internet e inténtalo nuevamente.',
        isUser: false,
        isError: true,
      );
    }
  }

  // --------------------------------------------------------------------------
  // DETECCIÓN DE INTENCIÓN (FUNCTION CALLING ROUTER)
  // --------------------------------------------------------------------------
  static _PawBotIntent _detectIntent(String q) {
    // 0. Pregunta sobre el SIGNIFICADO del collar rojo (no consulta de lista de perros)
    if (q.contains('collar rojo') &&
        _containsAny(q, ['significa', 'que es', 'para que sirve', 'para que es', 'que indica', 'que tiene el collar']) &&
        !_containsAny(q, ['cuales', 'quienes', 'que perros', 'que caninos', 'cuantos'])) {
      return _PawBotIntent.generalCare;
    }

    // 1. Consultas sobre vacunas
    if (_containsAny(q, [
      'vacuna',
      'vacunas',
      'vacunacion',
      'vacunarse',
      'dosis',
      'refuerzo',
      'rabia',
      'parvovirus',
      'moquillo',
      'sextuple',
      'polivalente',
      'desparasitacion',
      'carnet',
    ])) {
      if (_containsAny(q, ['como registro', 'como registrar', 'donde registro', 'pasos para'])) {
        return _PawBotIntent.appHelp;
      }
      if (_containsAny(q, ['que vacunas necesita un cachorro', 'calendario general', 'cada cuanto se vacuna un perro']) &&
          !_containsAny(q, ['registrad', 'campus', 'tiene', 'perros de', 'pendiente', 'proxim'])) {
        return _PawBotIntent.generalCare;
      }
      return _PawBotIntent.firestoreVaccines;
    }

    // 2. Consultas sobre historial médico y citas
    if (_containsAny(q, [
      'historial medico',
      'registro medico',
      'registros medicos',
      'consulta medica',
      'atencion veterinaria',
      'atenciones',
      'diagnostico',
      'tratamiento',
      'proxima cita',
      'proxima visita',
      'cita medica',
      'ultimo registro medico',
      'ultima atencion',
      'ficha medica',
      'operado',
      'cirugia',
    ])) {
      if (_containsAny(q, ['como registrar', 'como consulto', 'donde veo'])) {
        return _PawBotIntent.appHelp;
      }
      return _PawBotIntent.firestoreMedical;
    }

    // 3. Consultas sobre incidencias / reportes
    if (_containsAny(q, [
      'incidencia',
      'incidencias',
      'reporte',
      'reportes',
      'pendiente',
      'pendientes',
      'en revision',
      'resuelto',
      'resueltos',
      'reportado',
      'reportados',
      'ultimos reportes',
      'reportes de hoy',
    ])) {
      if (_containsAny(q, [
        'como puedo reportar',
        'como reportar',
        'como hago un reporte',
        'como crear un reporte',
        'como envio un reporte',
        'pasos para reportar',
      ])) {
        return _PawBotIntent.appHelp;
      }
      return _PawBotIntent.firestoreReports;
    }

    // 4. Consultas sobre contactos de emergencia
    if (_containsAny(q, [
      'contacto',
      'contactos',
      'telefono',
      'llamar',
      'emergencia',
      'seguridad universitaria',
      'clinica veterinaria',
      'bienestar estudiantil',
      'numero de',
    ])) {
      return _PawBotIntent.firestoreContacts;
    }

    // 5. Consultas sobre los caninos registrados en el campus
    final mentionsDogs = _containsAny(q, [
      'canino',
      'caninos',
      'perro',
      'perros',
      'perrito',
      'perritos',
      'can',
      'canes',
    ]);
    final asksCatalogOrCount = _containsAny(q, [
      'cuanto',
      'cuantos',
      'registrad',
      'lista',
      'cuales',
      'que perros',
      'que caninos',
      'hay en',
      'campus',
      'espoch',
      'catalogo',
      'todos los',
      'mostrar',
      'dime los',
      'ver los',
      'collar rojo',
      'esterilizad',
      'alergia',
      'edad',
      'nombres',
      'informacion',
    ]);
    if ((mentionsDogs && asksCatalogOrCount) ||
        _containsAny(q, [
          'cuantos caninos',
          'cuantos perros',
          'caninos registrados',
          'perros registrados',
          'collar rojo',
        ])) {
      return _PawBotIntent.firestoreDogs;
    }

    // 6. Ayuda sobre el funcionamiento de la app Paw Track
    if (_containsAny(q, [
      'como funciona paw',
      'como usar',
      'como puedo',
      'donde puedo',
      'para que sirve paw',
      'que es pawtrack',
      'que es paw track',
      'navegar',
      'menu',
      'pestana',
      'registrar un canino',
      'registrar un perro',
      'notificaciones',
      'mapa',
    ])) {
      return _PawBotIntent.appHelp;
    }

    return _PawBotIntent.generalCare;
  }

  // --------------------------------------------------------------------------
  // EJECUCIÓN DE FUNCIONES CONTROLADAS SOBRE FIRESTORE
  // --------------------------------------------------------------------------
  static Future<String> _executeFirestoreFunction({
    required _PawBotIntent intent,
    required String qLower,
    required String originalQuestion,
    required AppUser user,
  }) async {
    switch (intent) {
      case _PawBotIntent.firestoreDogs:
        return _consultarCaninosFirestore(qLower);
      case _PawBotIntent.firestoreVaccines:
        return _consultarVacunasFirestore(qLower);
      case _PawBotIntent.firestoreMedical:
        return _consultarHistorialMedicoFirestore(qLower);
      case _PawBotIntent.firestoreReports:
        return _consultarIncidenciasFirestore(qLower, user: user);
      case _PawBotIntent.firestoreContacts:
        return _consultarContactosFirestore();
      default:
        return _consultarCaninosFirestore(qLower);
    }
  }

  // --------------------------------------------------------------------------
  // FUNCIÓN A: CONSULTA DE INFORMACIÓN DE LOS CANINOS ('canes')
  // Responde de forma directa exactamente a lo que el usuario preguntó.
  // --------------------------------------------------------------------------
  static Future<String> _consultarCaninosFirestore(String qLower) async {
    final snap =
        await _db.collection(DataService.dogCollection).orderBy('name').get();
    if (snap.docs.isEmpty) {
      return 'Actualmente no hay caninos registrados en Paw Track.';
    }

    final dogs = snap.docs.map(Dog.fromDoc).toList();

    // 1. Si pregunta por un canino específico
    for (final d in dogs) {
      if (_matchesDogName(qLower, d.name)) {
        final specific = _answerSpecificDogAttribute(d, qLower);
        return specific ?? _formatSingleDogInfo(d);
      }
    }

    // 2. Si pregunta qué caninos tienen collar rojo
    if (qLower.contains('collar rojo')) {
      final redCollarDogs = dogs.where((d) => d.hasRedCollar).toList();
      if (redCollarDogs.isEmpty) {
        return 'Por el momento ninguno de los **${dogs.length}** caninos registrados tiene collar rojo asignado.';
      }
      if (redCollarDogs.length == 1) {
        final d = redCollarDogs.first;
        return 'El único canino registrado con collar rojo es **${d.name}** (${d.sex}, ${d.color}, ${d.age} años).';
      }
      final list = redCollarDogs
          .map((d) => '• **${d.name}** (${d.sex}, ${d.color}, ${d.age} años)')
          .join('\n');
      return 'Los caninos que tienen collar rojo son **${redCollarDogs.length}**:\n\n$list';
    }

    // 3. Si pregunta qué caninos están esterilizados
    if (qLower.contains('esterilizad')) {
      final sterilized = dogs.where((d) => d.isSterilized).toList();
      if (sterilized.isEmpty) {
        return 'Actualmente ninguno de los caninos registrados figura como esterilizado.';
      }
      final names = sterilized.map((d) => '**${d.name}**').join(', ');
      return 'Hay **${sterilized.length} de ${dogs.length}** canino(s) esterilizados: $names.';
    }

    // 4. Si pregunta únicamente cuántos caninos están registrados
    final asksCountOnly = _containsAny(qLower, ['cuantos', 'cuanto', 'cantidad', 'numero de']) &&
        !_containsAny(qLower, ['lista', 'caracteristicas', 'detalle', 'rasgos', 'informacion']);
    if (asksCountOnly) {
      final names = dogs.map((d) => '**${d.name}**').join(', ');
      final label = dogs.length == 1 ? 'canino registrado' : 'caninos registrados';
      return 'Actualmente hay **${dogs.length} $label**: $names.';
    }

    // 5. Listado general de caninos registrados
    final buffer = StringBuffer();
    final label = dogs.length == 1 ? 'canino registrado' : 'caninos registrados';
    buffer.writeln('Actualmente hay **${dogs.length} $label** en el campus:\n');

    for (final d in dogs) {
      final collar = d.hasRedCollar ? ' · Con collar rojo' : '';
      final esteril = d.isSterilized ? 'Esterilizado/a' : 'No esterilizado/a';
      buffer.writeln(
          '• **${d.name}** — ${d.sex}, ${d.color}, ${d.age} año(s) ($esteril$collar)');
      if (d.description.isNotEmpty) {
        buffer.writeln('  *${d.description}*');
      }
    }

    return buffer.toString().trim();
  }

  static String? _answerSpecificDogAttribute(Dog d, String qLower) {
    if (_containsAny(qLower, ['edad', 'anos tiene', 'cuantos anos'])) {
      return '**${d.name}** tiene aproximadamente **${d.age} año(s)**.';
    }
    if (_containsAny(qLower, ['alergia', 'alergias'])) {
      return 'Alergias registradas de **${d.name}**: **${d.allergies}**.';
    }
    if (_containsAny(qLower, ['esterilizad'])) {
      return d.isSterilized
          ? 'Sí, **${d.name}** está registrado/a como **esterilizado/a**.'
          : 'No, **${d.name}** figura como **no esterilizado/a**.';
    }
    if (_containsAny(qLower, ['color', 'pelaje'])) {
      return '**${d.name}** es de color **${d.color.isNotEmpty ? d.color : "no especificado"}**.';
    }
    if (_containsAny(qLower, ['collar rojo'])) {
      return d.hasRedCollar
          ? 'Sí, **${d.name}** cuenta con **collar rojo identificativo**.'
          : 'No, **${d.name}** no tiene collar rojo registrado.';
    }
    return null;
  }

  static String _formatSingleDogInfo(Dog d) {
    final collar = d.hasRedCollar ? 'Sí' : 'No';
    final esteril = d.isSterilized ? 'Sí' : 'No';
    return '🐾 **${d.name}**\n\n'
        '• **Sexo:** ${d.sex}\n'
        '• **Edad aproximada:** ${d.age} año(s)\n'
        '• **Color:** ${d.color}\n'
        '• **Collar rojo:** $collar\n'
        '• **Esterilizado/a:** $esteril\n'
        '• **Alergias:** ${d.allergies}'
        '${d.description.isNotEmpty ? '\n• **Descripción:** ${d.description}' : ''}';
  }

  // --------------------------------------------------------------------------
  // FUNCIÓN B: CONSULTA DE VACUNACIÓN ('canes/{dogId}/vacunas')
  // Si preguntan quién está próximo a vacunación, responde directo con el
  // nombre del canino, la vacuna y la fecha más cercana.
  // --------------------------------------------------------------------------
  static Future<String> _consultarVacunasFirestore(
    String qLower, {
    Dog? preMatchedDog,
  }) async {
    final dogsSnap =
        await _db.collection(DataService.dogCollection).orderBy('name').get();
    if (dogsSnap.docs.isEmpty) {
      return 'No hay caninos registrados para consultar información de vacunación.';
    }

    final dogs = dogsSnap.docs.map(Dog.fromDoc).toList();
    Dog? targetDog = preMatchedDog;
    if (targetDog == null) {
      for (final d in dogs) {
        if (_matchesDogName(qLower, d.name)) {
          targetDog = d;
          break;
        }
      }
    }

    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);

    final bool asksNextOrUpcoming = _containsAny(qLower, [
      'proxim',
      'pronto',
      'siguiente',
      'toca',
      'cuando le toca',
      'cual canino esta',
      'que canino esta',
      'que perro esta',
      'quien esta',
      'quien sigue',
      'pendiente',
      'pendientes',
      'vencid',
    ]);

    // 1. Consulta sobre un canino específico
    if (targetDog != null) {
      final vacSnap = await _db
          .collection(
              '${DataService.dogCollection}/${targetDog.id}/${DataService.vaccineCollection}')
          .orderBy('appliedAt', descending: true)
          .get();

      if (vacSnap.docs.isEmpty) {
        return '**${targetDog.name}** aún no tiene vacunas registradas.';
      }

      final vaccines = vacSnap.docs.map(Vaccine.fromDoc).toList();

      // Si pregunta específicamente por la próxima vacuna de ese perro
      if (asksNextOrUpcoming) {
        final upcoming = vaccines
            .where((v) => v.nextDate != null && !v.nextDate!.isBefore(startOfToday))
            .toList()
          ..sort((a, b) => a.nextDate!.compareTo(b.nextDate!));

        if (upcoming.isNotEmpty) {
          final next = upcoming.first;
          final buffer = StringBuffer(
            'La próxima vacunación de **${targetDog.name}** es de **${next.name}** el **${_dateFmt.format(next.nextDate!)}**.',
          );
          if (upcoming.length > 1) {
            buffer.writeln('\n\nOtras dosis programadas:');
            for (final v in upcoming.skip(1)) {
              buffer.writeln('• **${v.name}** el **${_dateFmt.format(v.nextDate!)}**');
            }
          }
          return buffer.toString().trim();
        }

        final overdue = vaccines
            .where((v) => v.nextDate != null && v.nextDate!.isBefore(startOfToday))
            .toList()
          ..sort((a, b) => a.nextDate!.compareTo(b.nextDate!));
        if (overdue.isNotEmpty) {
          final v = overdue.first;
          return '**${targetDog.name}** tiene pendiente su refuerzo de **${v.name}** desde el **${_dateFmt.format(v.nextDate!)}**.';
        }

        return '**${targetDog.name}** no tiene ninguna próxima fecha de vacunación programada.';
      }

      // Historial de vacunas de ese canino
      final buffer = StringBuffer();
      buffer.writeln('💉 **Vacunas de ${targetDog.name}:**\n');
      for (final v in vaccines) {
        final appliedStr = _dateFmt.format(v.appliedAt);
        final nextStr = v.nextDate != null
            ? ' · Próxima dosis: **${_dateFmt.format(v.nextDate!)}**'
            : '';
        buffer.writeln('• **${v.name}** — Aplicada el $appliedStr$nextStr');
        if (v.notes.isNotEmpty) {
          buffer.writeln('  *${v.notes}*');
        }
      }
      return buffer.toString().trim();
    }

    // 2. Consulta general de TODOS los caninos
    final List<({String dogName, Vaccine vaccine})> upcomingList = [];
    final List<({String dogName, Vaccine vaccine})> overdueList = [];
    final List<String> allVaccinesLines = [];

    for (final d in dogs) {
      final vacSnap = await _db
          .collection(
              '${DataService.dogCollection}/${d.id}/${DataService.vaccineCollection}')
          .orderBy('appliedAt', descending: true)
          .get();
      if (vacSnap.docs.isEmpty) continue;

      final vacs = vacSnap.docs.map(Vaccine.fromDoc).toList();
      final resumen = vacs.map((v) {
        final next = v.nextDate != null
            ? ' (próxima: ${_dateFmt.format(v.nextDate!)})'
            : '';
        return '${v.name} — ${_dateFmt.format(v.appliedAt)}$next';
      }).join(', ');
      allVaccinesLines.add('• **${d.name}:** $resumen');

      for (final v in vacs) {
        if (v.nextDate != null) {
          if (v.nextDate!.isBefore(startOfToday)) {
            overdueList.add((dogName: d.name, vaccine: v));
          } else {
            upcomingList.add((dogName: d.name, vaccine: v));
          }
        }
      }
    }

    upcomingList.sort((a, b) => a.vaccine.nextDate!.compareTo(b.vaccine.nextDate!));
    overdueList.sort((a, b) => a.vaccine.nextDate!.compareTo(b.vaccine.nextDate!));

    // Si pregunta específicamente: "¿Cuál canino está próximo a vacunación?"
    if (asksNextOrUpcoming) {
      if (upcomingList.isNotEmpty) {
        final next = upcomingList.first;
        final daysLeft = next.vaccine.nextDate!.difference(startOfToday).inDays;
        final whenText = daysLeft == 0
            ? ' (**hoy**)'
            : (daysLeft == 1 ? ' (**mañana**)' : '');

        final buffer = StringBuffer(
          '💉 El próximo canino en vacunarse es **${next.dogName}** con la vacuna de **${next.vaccine.name}** el **${_dateFmt.format(next.vaccine.nextDate!)}**$whenText.',
        );

        if (upcomingList.length > 1) {
          buffer.writeln('\n\nLas siguientes vacunaciones programadas son:');
          for (final item in upcomingList.skip(1).take(5)) {
            buffer.writeln(
                '• **${item.dogName}** — ${item.vaccine.name} el **${_dateFmt.format(item.vaccine.nextDate!)}**');
          }
        }

        if (overdueList.isNotEmpty && _containsAny(qLower, ['pendiente', 'pendientes', 'vencid'])) {
          buffer.writeln('\nAdemás, tienen refuerzos vencidos:');
          for (final item in overdueList.take(5)) {
            buffer.writeln(
                '• **${item.dogName}** — ${item.vaccine.name} (desde el ${_dateFmt.format(item.vaccine.nextDate!)})');
          }
        }

        return buffer.toString().trim();
      }

      if (overdueList.isNotEmpty) {
        final first = overdueList.first;
        final buffer = StringBuffer(
          'No hay vacunaciones programadas a futuro, pero **${first.dogName}** tiene pendiente su refuerzo de **${first.vaccine.name}** desde el **${_dateFmt.format(first.vaccine.nextDate!)}**.',
        );
        if (overdueList.length > 1) {
          buffer.writeln('\n\nOtros refuerzos pendientes:');
          for (final item in overdueList.skip(1).take(5)) {
            buffer.writeln(
                '• **${item.dogName}** — ${item.vaccine.name} (desde el ${_dateFmt.format(item.vaccine.nextDate!)})');
          }
        }
        return buffer.toString().trim();
      }

      return 'Actualmente no hay ningún canino con una próxima fecha de vacunación programada.';
    }

    // Si pregunta en general qué vacunas están registradas
    if (allVaccinesLines.isEmpty) {
      return 'Todavía no hay vacunas registradas para los caninos del campus.';
    }

    return '💉 **Vacunas registradas:**\n\n${allVaccinesLines.join('\n')}';
  }

  // --------------------------------------------------------------------------
  // FUNCIÓN C: CONSULTA DEL HISTORIAL MÉDICO ('canes/{dogId}/registros_medicos')
  // --------------------------------------------------------------------------
  static Future<String> _consultarHistorialMedicoFirestore(
    String qLower, {
    Dog? preMatchedDog,
  }) async {
    final dogsSnap =
        await _db.collection(DataService.dogCollection).orderBy('name').get();
    if (dogsSnap.docs.isEmpty) {
      return 'No hay caninos registrados para consultar su historial médico.';
    }

    final dogs = dogsSnap.docs.map(Dog.fromDoc).toList();
    Dog? targetDog = preMatchedDog;
    if (targetDog == null) {
      for (final d in dogs) {
        if (_matchesDogName(qLower, d.name)) {
          targetDog = d;
          break;
        }
      }
    }

    final bool asksNextVisit = _containsAny(qLower, ['proxima cita', 'proxima visita', 'cita medica']);

    if (targetDog != null) {
      final medSnap = await _db
          .collection(
              '${DataService.dogCollection}/${targetDog.id}/${DataService.medicalCollection}')
          .orderBy('date', descending: true)
          .get();

      if (medSnap.docs.isEmpty) {
        return '**${targetDog.name}** no tiene registros médicos todavía.';
      }

      final entries = medSnap.docs.map(MedicalEntry.fromDoc).toList();

      if (asksNextVisit) {
        final now = DateTime.now();
        final nextVisits = entries
            .where((e) => e.nextVisit != null && !e.nextVisit!.isBefore(now))
            .toList()
          ..sort((a, b) => a.nextVisit!.compareTo(b.nextVisit!));
        if (nextVisits.isEmpty) {
          return '**${targetDog.name}** no tiene una próxima cita médica programada.';
        }
        final next = nextVisits.first;
        return 'La próxima cita médica de **${targetDog.name}** es el **${_dateTimeFmt.format(next.nextVisit!)}** (*${next.title}*).';
      }

      final buffer = StringBuffer();
      buffer.writeln('🩺 **Historial médico de ${targetDog.name}:**\n');
      for (final e in entries) {
        buffer.writeln('• **${e.title}** (${_dateFmt.format(e.date)})');
        if (e.vetOrClinic != null && e.vetOrClinic!.isNotEmpty) {
          buffer.writeln('  Veterinario/Clínica: ${e.vetOrClinic}');
        }
        if (e.diagnosis != null && e.diagnosis!.isNotEmpty) {
          buffer.writeln('  Diagnóstico: ${e.diagnosis}');
        }
        if (e.treatment != null && e.treatment!.isNotEmpty) {
          buffer.writeln('  Tratamiento: ${e.treatment}');
        }
        if (e.description.isNotEmpty) {
          buffer.writeln('  Observaciones: *${e.description}*');
        }
        if (e.nextVisit != null) {
          buffer.writeln('  Próxima cita: **${_dateTimeFmt.format(e.nextVisit!)}**');
        }
      }
      return buffer.toString().trim();
    }

    // Consulta general sobre todos los caninos
    final List<({String dogName, MedicalEntry entry})> upcomingVisits = [];
    final List<String> lines = [];

    for (final d in dogs) {
      final medSnap = await _db
          .collection(
              '${DataService.dogCollection}/${d.id}/${DataService.medicalCollection}')
          .orderBy('date', descending: true)
          .get();
      if (medSnap.docs.isEmpty) continue;

      final entries = medSnap.docs.map(MedicalEntry.fromDoc).toList();
      final latest = entries.first;
      final diag = (latest.diagnosis != null && latest.diagnosis!.isNotEmpty)
          ? ' · Diagnóstico: ${latest.diagnosis}'
          : '';
      final treat = (latest.treatment != null && latest.treatment!.isNotEmpty)
          ? ' · Tratamiento: ${latest.treatment}'
          : '';
      lines.add(
          '• **${d.name}** — Última atención: *${latest.title}* el ${_dateFmt.format(latest.date)}$diag$treat');

      final now = DateTime.now();
      for (final e in entries) {
        if (e.nextVisit != null && !e.nextVisit!.isBefore(now)) {
          upcomingVisits.add((dogName: d.name, entry: e));
        }
      }
    }

    if (asksNextVisit) {
      if (upcomingVisits.isEmpty) {
        return 'No hay próximas citas médicas programadas por el momento.';
      }
      upcomingVisits.sort((a, b) => a.entry.nextVisit!.compareTo(b.entry.nextVisit!));
      final first = upcomingVisits.first;
      final buffer = StringBuffer(
        '🩺 La próxima cita médica es para **${first.dogName}** (*${first.entry.title}*) el **${_dateTimeFmt.format(first.entry.nextVisit!)}**.',
      );
      if (upcomingVisits.length > 1) {
        buffer.writeln('\n\nOtras citas próximas:');
        for (final item in upcomingVisits.skip(1).take(4)) {
          buffer.writeln(
              '• **${item.dogName}** — ${item.entry.title} el **${_dateTimeFmt.format(item.entry.nextVisit!)}**');
        }
      }
      return buffer.toString().trim();
    }

    if (lines.isEmpty) {
      return 'Todavía no existen registros médicos almacenados para los caninos.';
    }

    return '🩺 **Últimos registros médicos:**\n\n${lines.join('\n')}';
  }

  // --------------------------------------------------------------------------
  // FUNCIÓN D: CONSULTA DE INCIDENCIAS ('reportes') CON CONTROL DE PERMISOS
  // --------------------------------------------------------------------------
  static Future<String> _consultarIncidenciasFirestore(
    String qLower, {
    required AppUser user,
  }) async {
    Query query = _db.collection(DataService.reportCollection);
    if (!user.isStaff) {
      query = query.where('reporterId', isEqualTo: user.uid);
    }

    final snap = await query.get();
    if (snap.docs.isEmpty) {
      return user.isStaff
          ? 'Actualmente no hay incidencias registradas en el campus.'
          : 'No tienes reportes de incidencias registrados todavía.';
    }

    final reports = snap.docs.map(Report.fromDoc).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final bool onlyPending =
        qLower.contains('pendiente') || qLower.contains('sin atender');
    final bool onlyInReview =
        qLower.contains('en revision') || qLower.contains('en atencion');
    final bool onlyResolved =
        qLower.contains('resuelto') || qLower.contains('atendido');

    List<Report> filtered = reports;
    String heading = user.isStaff
        ? 'Incidencias registradas'
        : 'Tus reportes de incidencias';

    if (onlyPending) {
      filtered = reports.where((r) => r.status == 'pendiente').toList();
      heading = user.isStaff
          ? 'Incidencias pendientes'
          : 'Tus incidencias pendientes';
    } else if (onlyInReview) {
      filtered = reports
          .where((r) => r.status == 'en_revision' || r.status == 'en_atencion')
          .toList();
      heading = 'Incidencias en revisión';
    } else if (onlyResolved) {
      filtered = reports.where((r) => r.status == 'resuelto').toList();
      heading = 'Incidencias resueltas';
    }

    if (qLower.contains('hoy')) {
      final now = DateTime.now();
      final startOfToday = DateTime(now.year, now.month, now.day);
      filtered =
          filtered.where((r) => !r.createdAt.isBefore(startOfToday)).toList();
      heading = '$heading de hoy';
    }

    if (filtered.isEmpty) {
      if (onlyPending) {
        return user.isStaff
            ? 'No hay incidencias pendientes de atención en este momento.'
            : 'No tienes incidencias pendientes en este momento.';
      }
      if (onlyInReview) {
        return 'No hay incidencias en revisión actualmente.';
      }
      if (onlyResolved) {
        return 'No hay incidencias resueltas registradas.';
      }
      return 'No se encontraron incidencias para esa consulta.';
    }

    final buffer = StringBuffer();
    buffer.writeln('**$heading (${filtered.length}):**\n');

    for (final r in filtered.take(6)) {
      final dogLabel = r.unidentified
          ? 'Canino sin identificar'
          : (r.dogName ?? 'Canino');
      final statusReadable = switch (r.status) {
        'en_revision' || 'en_atencion' => '🟠 En revisión',
        'resuelto' => '🟢 Resuelto',
        _ => '🔴 Pendiente',
      };
      buffer.writeln(
          '• **$dogLabel** — $statusReadable (${_dateTimeFmt.format(r.createdAt)})\n'
          '  "${r.description}"');
      if (r.staffNote.isNotEmpty) {
        buffer.writeln('  Nota: *${r.staffNote}*');
      }
    }

    if (filtered.length > 6) {
      buffer.writeln('\n*(Mostrando las 6 más recientes de ${filtered.length}).*');
    }

    return buffer.toString().trim();
  }

  // --------------------------------------------------------------------------
  // FUNCIÓN E: CONSULTA DE CONTACTOS DE EMERGENCIA ('contactos')
  // --------------------------------------------------------------------------
  static Future<String> _consultarContactosFirestore() async {
    final contacts = await DataService.contacts().first;
    final buffer = StringBuffer();
    buffer.writeln('📞 **Contactos de emergencia ESPOCH:**\n');
    for (final c in contacts) {
      buffer.writeln('• **${c.name}** — `${c.phone}`'
          '${c.email.isNotEmpty ? ' · ${c.email}' : ''}\n'
          '  *${c.description}*');
    }
    return buffer.toString().trim();
  }

  // --------------------------------------------------------------------------
  // BÚSQUEDA DE UN CANINO ESPECÍFICO MENCIONADO EN LA PREGUNTA (TEXTO O VOZ)
  // --------------------------------------------------------------------------
  static Future<Dog?> _findDogMentionedInQuestion(String qLower) async {
    final snap = await _db.collection(DataService.dogCollection).get();
    for (final doc in snap.docs) {
      final d = Dog.fromDoc(doc);
      if (_matchesDogName(qLower, d.name)) {
        return d;
      }
    }
    return null;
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

  static Future<String> _buildCompleteDogFicha(Dog d) async {
    final buffer = StringBuffer();
    buffer.writeln(_formatSingleDogInfo(d));

    final vacSnap = await _db
        .collection(
            '${DataService.dogCollection}/${d.id}/${DataService.vaccineCollection}')
        .orderBy('appliedAt', descending: true)
        .get();
    if (vacSnap.docs.isEmpty) {
      buffer.writeln('\n💉 **Vacunas:** Sin vacunas registradas.');
    } else {
      final vacs = vacSnap.docs.map(Vaccine.fromDoc).toList();
      buffer.writeln('\n💉 **Vacunas:**');
      for (final v in vacs) {
        final next = v.nextDate != null
            ? ' · Próxima: **${_dateFmt.format(v.nextDate!)}**'
            : '';
        buffer.writeln('• ${v.name} (${_dateFmt.format(v.appliedAt)}$next)');
      }
    }

    final medSnap = await _db
        .collection(
            '${DataService.dogCollection}/${d.id}/${DataService.medicalCollection}')
        .orderBy('date', descending: true)
        .get();
    if (medSnap.docs.isEmpty) {
      buffer.writeln('\n🩺 **Historial médico:** Sin atenciones registradas.');
    } else {
      final entries = medSnap.docs.map(MedicalEntry.fromDoc).toList();
      buffer.writeln('\n🩺 **Historial médico:**');
      for (final m in entries.take(3)) {
        buffer.writeln('• ${m.title} (${_dateFmt.format(m.date)}): ${m.description}');
      }
    }

    return buffer.toString().trim();
  }

  // --------------------------------------------------------------------------
  // RESPUESTAS DE ORIENTACIÓN GENERAL (CUIDADO CANINO) Y AYUDA DE PAW TRACK
  // --------------------------------------------------------------------------
  static Future<String> _answerGeneralOrAppQuestion({
    required String cleanQuestion,
    required String qLower,
    required AppUser user,
    required List<PawBotMessage> history,
  }) async {
    // 1. Pregunta sobre el significado del collar rojo -> respuesta directa sin datos extra
    if (qLower.contains('collar rojo')) {
      return '🔴 El **collar rojo** es un **identificativo** que llevan los caninos del campus y contiene:\n'
          '• **El nombre del perro**\n'
          '• **El nombre de la universidad (ESPOCH)**\n'
          '• **Un número de emergencia**';
    }

    // 2. Verificar si es una pregunta sobre el uso de Paw Track
    final appHelp = _getAppHelpAnswer(qLower, user: user);
    if (appHelp != null) return appHelp;

    // 3. Preparar contexto resumido de caninos para la IA
    String campusContext = '';
    try {
      final dogsSnap = await _db.collection(DataService.dogCollection).get();
      final dogNames = dogsSnap.docs
          .map((d) => d.data()['name'] ?? '')
          .where((n) => n.toString().isNotEmpty)
          .toList();
      campusContext =
          'Caninos registrados en la ESPOCH (${dogNames.length}): ${dogNames.join(", ")}.';
    } catch (_) {}

    final systemInstruction =
        'Eres PawBot, el asistente virtual de Paw Track ESPOCH. '
        'Responde únicamente lo que el usuario pregunta, de forma directa, natural, breve (máximo 90 palabras) y en español. '
        'No menciones bases de datos, Firestore ni términos técnicos. '
        'No inventes datos. $campusContext '
        'El collar rojo es un identificativo con el nombre del perro, el nombre de la ESPOCH y un número de emergencia. '
        'Ante síntomas o emergencias recomienda acudir a un veterinario o a la Clínica Veterinaria Docente de la ESPOCH.';

    // 4. Intentar con Gemini Developer API si existe clave en variables de entorno
    if (_geminiEnvKey.isNotEmpty) {
      final geminiReply = await _callGeminiRestApi(
        systemInstruction: systemInstruction,
        question: cleanQuestion,
      );
      if (geminiReply != null) return geminiReply;
    }

    // 5. Intentar con el endpoint REST gratuito de IA generativa
    final freeAiReply = await _callFreeAiRestApi(
      systemInstruction: systemInstruction,
      question: cleanQuestion,
    );
    if (freeAiReply != null) return freeAiReply;

    // 6. Respaldo local especializado
    return _getVeterinaryKnowledgeFallback(qLower);
  }

  static Future<String?> _callGeminiRestApi({
    required String systemInstruction,
    required String question,
  }) async {
    try {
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
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': question}
                  ]
                }
              ],
              'generationConfig': {
                'temperature': 0.3,
                'maxOutputTokens': 300,
              },
            }),
          )
          .timeout(const Duration(seconds: 7));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final text =
            data['candidates']?[0]?['content']?['parts']?[0]?['text']?.toString();
        if (text != null && text.trim().isNotEmpty) {
          return text.trim();
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> _callFreeAiRestApi({
    required String systemInstruction,
    required String question,
  }) async {
    try {
      final uri = Uri.parse(_freeAiEndpoint);
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'model': 'openai',
              'messages': [
                {'role': 'system', 'content': systemInstruction},
                {'role': 'user', 'content': question},
              ],
              'temperature': 0.3,
            }),
          )
          .timeout(const Duration(seconds: 7));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final content =
            data['choices']?[0]?['message']?['content']?.toString();
        if (content != null && content.trim().isNotEmpty) {
          return content.trim();
        }
      }
    } catch (_) {}
    return null;
  }

  // --------------------------------------------------------------------------
  // GUÍA DE FUNCIONAMIENTO DE PAW TRACK
  // --------------------------------------------------------------------------
  static String? _getAppHelpAnswer(String q, {required AppUser user}) {
    if (_containsAny(q, [
      'como puedo reportar',
      'como reportar',
      'como hago un reporte',
      'como crear un reporte',
      'reportar una incidencia',
    ])) {
      return '📱 **Para reportar una incidencia:**\n\n'
          '1. En **Inicio**, toca **"Crear reporte"**.\n'
          '2. Adjunta una foto clara del canino.\n'
          '3. Selecciona el canino (o *Sin identificar*), su estado y el tipo de incidencia.\n'
          '4. Verifica la ubicación en el mapa, agrega una breve descripción y presiona **"Enviar reporte"**.';
    }

    if (_containsAny(q, [
      'registrar un canino',
      'registrar un perro',
      'agregar un perro',
      'como registro un perro',
    ])) {
      return '🐕 **Para registrar un canino (solo Personal):**\n\n'
          '1. Entra a la sección **Perros** desde el menú lateral.\n'
          '2. Toca **"Agregar perro"** y completa su nombre, sexo, edad, color, alergias y foto.\n'
          '3. Presiona **"Guardar"** para añadirlo al catálogo.';
    }

    if (_containsAny(q, [
      'como registro una vacuna',
      'como registrar vacuna',
      'donde registro vacuna',
    ])) {
      return '💉 **Para registrar una vacuna (solo Personal):**\n\n'
          '1. Entra a **Perros** y abre la ficha del canino.\n'
          '2. Toca **"Añadir vacuna"**, elige el tipo de vacuna, la fecha aplicada y la próxima dosis.\n'
          '3. Guarda el registro.';
    }

    if (_containsAny(q, ['que es pawtrack', 'que es paw track', 'como funciona paw'])) {
      return '🐾 **Paw Track ESPOCH** permite consultar el catálogo de caninos del campus, revisar sus vacunas e historial médico, reportar incidencias con ubicación en el mapa y recibir notificaciones.';
    }

    return null;
  }

  // --------------------------------------------------------------------------
  // BASE DE CONOCIMIENTO EDUCATIVO CANINO (RESPALDO LOCAL)
  // --------------------------------------------------------------------------
  static String _getVeterinaryKnowledgeFallback(String q) {
    if (_containsAny(q, ['cachorro', 'cachorros', 'bebe'])) {
      return '🐶 **Cuidados básicos para un cachorro:**\n\n'
          '• **Alimentación:** Balanceado para cachorros (3 a 4 veces al día) y agua fresca siempre.\n'
          '• **Vacunas y desparasitación:** Empezar entre las 6 y 8 semanas según indicación veterinaria.\n'
          '• **Descanso e higiene:** Un lugar limpio, cálido y seguro.\n\n'
          '🩺 *Recuerda acudir a un veterinario para definir su esquema de vacunas.*';
    }

    if (_containsAny(q, ['alimentacion', 'comida', 'comer', 'toxico', 'chocolate', 'hueso'])) {
      return '🥣 **Alimentación canina:**\n\n'
          '• Ofréceles balanceado adecuado a su edad y agua limpia.\n'
          '• Evita chocolate, cebolla, ajo, uvas, aguacate, restos muy condimentados y **huesos cocidos**.\n\n'
          '🩺 *Si un canino ingirió algo tóxico, acude de inmediato a un veterinario.*';
    }

    if (_containsAny(q, ['higiene', 'bano', 'banar', 'limpieza', 'pulgas', 'garrapatas'])) {
      return '🧼 **Higiene canina:**\n\n'
          '• Baña cada 3 a 4 semanas con champú especial para perros y cepilla su pelaje con regularidad.\n'
          '• Mantén al día el control de pulgas y garrapatas con asesoría veterinaria.';
    }

    if (_containsAny(q, ['herido', 'emergencia', 'atropellado', 'sangre', 'sintoma', 'vomito'])) {
      return '🚑 **Ante un canino herido o con síntomas:**\n\n'
          '1. Acércate con calma y sin movimientos bruscos.\n'
          '2. No le des medicamentos humanos.\n'
          '3. Crea un reporte con foto y ubicación en Paw Track.\n'
          '4. Comunícate con la **Clínica Veterinaria Docente ESPOCH** (`0991234567`) o **Seguridad Universitaria** (`032998200`).';
    }

    return '🐾 Puedo ayudarte con consultas sobre los caninos registrados, próximas fechas de vacunación, historial médico, incidencias, cuidado animal o uso de Paw Track. ¿Qué deseas saber?';
  }

  // --------------------------------------------------------------------------
  // UTILIDADES DE NORMALIZACIÓN Y VALIDACIÓN DE ALCANCE
  // --------------------------------------------------------------------------
  static String _normalize(String input) {
    return input
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ñ', 'n');
  }

  static bool _containsAny(String text, List<String> keywords) {
    for (final k in keywords) {
      if (text.contains(k)) return true;
    }
    return false;
  }

  static bool _isOutOfScope(String q) {
    return _containsAny(q, [
      'capital de',
      'presidente de',
      'futbol',
      'partido de',
      'receta de cocina',
      'pelicula',
      'horoscopo',
      'criptomoneda',
      'bitcoin',
      'ecuacion matematica',
      'programa en java',
      'programa en python',
      'quien gano el mundial',
    ]);
  }
}

enum _PawBotIntent {
  firestoreDogs,
  firestoreVaccines,
  firestoreMedical,
  firestoreReports,
  firestoreContacts,
  appHelp,
  generalCare,
}
