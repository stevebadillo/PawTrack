import 'package:http/http.dart' as http;

// ============================================================================
// SERVICIO CAS DE LA ESPOCH (EspochCasService)
// La ESPOCH usa un servidor CAS (https://seguridad.espoch.edu.ec/cas) para
// iniciar sesión en Yankay y sus otros sistemas. Funciona así:
//   1. Abrimos la página de login de la ESPOCH con "?service=<URL>".
//   2. La persona escribe su usuario y contraseña ESPOCH (o usa el botón
//      "Institucional"). La app NUNCA ve la contraseña.
//   3. La ESPOCH redirige a <URL>?ticket=ST-xxxx.
//   4. Preguntamos a la ESPOCH si ese ticket es válido (serviceValidate) y
//      nos responde quién es la persona.
// ============================================================================
class EspochCasService {
  // Servidor CAS oficial de la ESPOCH.
  static const casUrl = 'https://seguridad.espoch.edu.ec/cas';

  // A dónde "vuelve" la ESPOCH después del login. La app intercepta esta
  // dirección antes de abrirla, así que no hace falta que exista una página.
  static const serviceUrl = 'https://pawtrack-espoch.firebaseapp.com/cas';

  // Página de login de la ESPOCH (la misma de Yankay).
  // "renew=true" obliga a escribir usuario y contraseña cada vez, así se puede
  // entrar con otra cuenta después de cerrar sesión.
  static Uri loginUri() => Uri.parse(
      '$casUrl/login?service=${Uri.encodeComponent(serviceUrl)}&renew=true');

  // Saca el ticket de la URL a la que redirigió la ESPOCH (o null).
  static String? ticketFrom(String url) {
    if (!url.startsWith(serviceUrl)) return null;
    return Uri.parse(url).queryParameters['ticket'];
  }

  // --------------------------------------------------------------------------
  // VALIDAR EL TICKET CON LA ESPOCH
  // Devuelve los datos de la persona o lanza una excepción si no es válido.
  // --------------------------------------------------------------------------
  static Future<EspochUser> validateTicket(String ticket) async {
    final uri = Uri.parse('$casUrl/p3/serviceValidate').replace(
      queryParameters: {'service': serviceUrl, 'ticket': ticket},
    );
    final response = await http.get(uri);
    final xml = response.body;

    if (!xml.contains('<cas:authenticationSuccess>')) {
      throw const CasLoginException(
          'La ESPOCH no aceptó el inicio de sesión. Inténtalo otra vez.');
    }
    final user = _tag(xml, 'user');
    if (user == null || user.isEmpty) {
      throw const CasLoginException(
          'La ESPOCH no devolvió el usuario. Inténtalo otra vez.');
    }
    return EspochUser(
      user: user,
      email: _tag(xml, 'mail') ?? _tag(xml, 'email') ?? _tag(xml, 'correo'),
      name: _tag(xml, 'displayName') ??
          _tag(xml, 'nombreCompleto') ??
          _joinNames(_tag(xml, 'nombres'), _tag(xml, 'apellidos')),
      cedula: _tag(xml, 'cedula'),
    );
  }

  // Lee el texto de <cas:nombre>...</cas:nombre> en la respuesta XML.
  static String? _tag(String xml, String name) {
    final match =
        RegExp('<cas:$name>([^<]*)</cas:$name>').firstMatch(xml);
    final value = match?.group(1)?.trim();
    return (value == null || value.isEmpty) ? null : value;
  }

  static String? _joinNames(String? nombres, String? apellidos) {
    final full = [nombres, apellidos].whereType<String>().join(' ').trim();
    return full.isEmpty ? null : full;
  }
}

// ============================================================================
// DATOS DE LA PERSONA QUE ENTREGA LA ESPOCH
// ============================================================================
class EspochUser {
  final String user; // usuario CAS (puede ser el correo o un código)
  final String? email; // correo, si la ESPOCH lo envía
  final String? name; // nombre, si la ESPOCH lo envía
  final String? cedula; // cédula, si la ESPOCH la envía

  const EspochUser({
    required this.user,
    this.email,
    this.name,
    this.cedula,
  });

  // Correo institucional de la persona (siempre @espoch.edu.ec).
  String get espochEmail {
    if (email != null && email!.contains('@')) return email!.toLowerCase();
    if (user.contains('@')) return user.toLowerCase();
    return '${user.toLowerCase()}@espoch.edu.ec';
  }

  // Nombre para mostrar. Si la ESPOCH no envía el nombre, se arma con el
  // usuario del correo: "dayanna.quezada" -> "Dayanna Quezada".
  String get displayName {
    if (name != null) return name!;
    return espochEmail
        .split('@')
        .first
        .split(RegExp(r'[._-]+'))
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase() + part.substring(1))
        .join(' ');
  }
}

// ============================================================================
// EXCEPCIÓN DE LOGIN CAS
// ============================================================================
class CasLoginException implements Exception {
  final String message;
  const CasLoginException(this.message);

  @override
  String toString() => message;
}
