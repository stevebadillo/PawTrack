import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../models/models.dart';
import 'espoch_cas_service.dart';

// ============================================================================
// SERVICIO DE AUTENTICACIÓN (AuthService)
// En PawTrack solo se entra con la cuenta de la ESPOCH (la misma de Yankay),
// usando el "Sistema de Autenticación ESPOCH" (CAS). Ver espoch_cas_service.dart.
//
// Después de que la ESPOCH confirma quién es la persona, se inicia sesión en
// Firebase con su correo @espoch.edu.ec y una clave interna que la app calcula
// sola (la persona nunca la ve ni la escribe). La primera vez se crea la
// cuenta y el perfil automáticamente con el rol 'estudiante'.
// ============================================================================
class AuthService {
  static final _auth = FirebaseAuth.instance;
  static final _db = FirebaseFirestore.instance;

  // Dominio del correo institucional permitido.
  static const espochDomain = '@espoch.edu.ec';

  // Texto secreto para calcular la clave interna de Firebase.
  // CÁMBIALO por cualquier frase larga tuya ANTES de que se registre gente
  // (si lo cambias después, las cuentas ya creadas ya no podrán entrar).
  static const _secret = 'PawTrack-ESPOCH-cambia-esta-frase-2026';

  static bool isEspochEmail(String? email) =>
      email != null && email.toLowerCase().trim().endsWith(espochDomain);

  // --------------------------------------------------------------------------
  // INICIO DE SESIÓN (Y REGISTRO) CON EL TICKET DE LA ESPOCH
  // --------------------------------------------------------------------------
  static Future<void> loginWithEspochTicket(String ticket) async {
    // 1. La ESPOCH confirma el ticket y nos dice quién es.
    final espoch = await EspochCasService.validateTicket(ticket);
    final email = espoch.espochEmail;
    if (!isEspochEmail(email)) throw const NotEspochAccountException();

    // 2. Entramos a Firebase (o creamos la cuenta si es la primera vez).
    final password = _internalPassword(email);
    UserCredential credential;
    try {
      credential = await _auth.signInWithEmailAndPassword(
          email: email, password: password);
    } on FirebaseAuthException catch (e) {
      if (e.code != 'user-not-found' && e.code != 'invalid-credential') {
        rethrow;
      }
      credential = await _auth.createUserWithEmailAndPassword(
          email: email, password: password);
    }

    // 3. Creamos su perfil en 'usuarios' si es la primera vez y guardamos
    //    los datos de la ESPOCH (usuario y cédula).
    final extra = {
      'espochUser': espoch.user,
      if (espoch.cedula != null) 'cedula': espoch.cedula,
    };
    await _createProfileIfMissing(credential.user!,
        name: espoch.displayName, extra: extra);
    await _db
        .collection('usuarios')
        .doc(credential.user!.uid)
        .set(extra, SetOptions(merge: true));
  }

  // --------------------------------------------------------------------------
  // CREA EL PERFIL EN 'usuarios' SI TODAVÍA NO EXISTE (rol 'estudiante')
  // --------------------------------------------------------------------------
  static Future<void> _createProfileIfMissing(User user,
      {String? name, Map<String, dynamic> extra = const {}}) async {
    final ref = _db.collection('usuarios').doc(user.uid);
    final snapshot = await ref.get();
    if (snapshot.exists) return;
    final email = user.email ?? '';
    await ref.set({
      'name': name ?? EspochUser(user: email).displayName,
      'email': email,
      'role': 'estudiante',
      ...extra,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // Clave interna de Firebase: se calcula a partir del correo y el secreto.
  static String _internalPassword(String email) {
    final digest =
        Hmac(sha256, utf8.encode(_secret)).convert(utf8.encode(email));
    return digest.toString();
  }

  // --------------------------------------------------------------------------
  // CIERRE DE SESIÓN
  // --------------------------------------------------------------------------
  // También borra las cookies de la página de la ESPOCH (y de Microsoft, si
  // usó el botón Institucional), para que la próxima vez pida la cuenta.
  static Future<void> logout() async {
    try {
      await WebViewCookieManager().clearCookies();
    } catch (_) {
      // En la versión web no hay WebView: no pasa nada.
    }
    await _auth.signOut();
  }

  // --------------------------------------------------------------------------
  // FLUJO EN TIEMPO REAL DEL USUARIO ACTUAL
  // Sesiones viejas (Google o correos que no son ESPOCH) se cierran para que
  // la persona entre otra vez con su cuenta ESPOCH.
  // --------------------------------------------------------------------------
  static Stream<AppUser> currentUser() async* {
    final user = _auth.currentUser;
    if (user == null) throw const UserProfileMissingException();
    if (!isEspochEmail(user.email)) {
      await logout();
      throw const NotEspochAccountException();
    }

    // La app abre el inicio apenas Firebase confirma la sesión, a veces antes
    // de que el login termine de guardar el perfil (con el nombre correcto).
    // Esperamos hasta 10 segundos; si aún no aparece, lo creamos aquí.
    final ref = _db.collection('usuarios').doc(user.uid);
    for (var i = 0; i < 20; i++) {
      if ((await ref.get()).exists) break;
      await Future.delayed(const Duration(milliseconds: 500));
    }
    await _createProfileIfMissing(user);
    await for (final snapshot
        in _db.collection('usuarios').doc(user.uid).snapshots()) {
      if (!snapshot.exists) continue;
      yield AppUser.fromDoc(snapshot);
    }
  }
}

// ============================================================================
// EXCEPCIÓN: LA CUENTA NO ES DE LA ESPOCH
// ============================================================================
class NotEspochAccountException implements Exception {
  const NotEspochAccountException();

  @override
  String toString() =>
      'Solo se puede ingresar con una cuenta institucional de la ESPOCH.';
}

// ============================================================================
// EXCEPCIÓN DE PERFIL FALTANTE EN FIRESTORE
// Se lanza cuando una cuenta existe en Auth pero fue borrada de Firestore.
// ============================================================================
class UserProfileMissingException implements Exception {
  const UserProfileMissingException();

  @override
  String toString() =>
      'Esta cuenta existe en Firebase Authentication, pero no tiene un perfil en Firestore. Se bloqueó el acceso a PawTrack. Si eliminaste el perfil por error, un administrador debe restaurarlo en usuarios.';
}
