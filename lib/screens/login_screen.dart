import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/espoch_cas_service.dart';
import 'espoch_login_webview.dart';

// ============================================================================
// PANTALLA DE INICIO DE SESIÓN
// Solo se entra con la cuenta institucional de la ESPOCH (@espoch.edu.ec).
// No hay registro aparte: la primera vez que alguien entra con su cuenta
// ESPOCH, la app le crea su perfil automáticamente.
// ============================================================================
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _loading = false;

  // --------------------------------------------------------------------------
  // INGRESAR CON LA CUENTA ESPOCH
  // Abre la página oficial "Sistema de Autenticación ESPOCH" (la de Yankay).
  // La contraseña se escribe allí, nunca dentro de PawTrack.
  // --------------------------------------------------------------------------
  Future<void> _loginWithEspoch() async {
    if (kIsWeb) {
      _showError('El ingreso con cuenta ESPOCH funciona en la app del celular.');
      return;
    }

    // 1. Mostrar la página de la ESPOCH y esperar el ticket.
    final ticket = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const EspochLoginWebView()),
    );
    if (ticket == null) return; // cerró la pantalla sin terminar

    // 2. Validar el ticket y entrar a PawTrack.
    setState(() => _loading = true);
    try {
      await AuthService.loginWithEspochTicket(ticket);
    } on CasLoginException catch (e) {
      _showError(e.toString());
    } on NotEspochAccountException catch (e) {
      _showError(e.toString());
    } on FirebaseAuthException catch (e) {
      _showError(_firebaseMessage(e));
    } catch (_) {
      _showError(
          'No se pudo conectar. Revisa tu conexión e inténtalo otra vez.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // --------------------------------------------------------------------------
  // MENSAJE EMERGENTE (SNACKBAR)
  // --------------------------------------------------------------------------
  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // --------------------------------------------------------------------------
  // ERRORES DE FIREBASE EN ESPAÑOL
  // --------------------------------------------------------------------------
  String _firebaseMessage(FirebaseAuthException e) => switch (e.code) {
        'email-already-in-use' =>
          'Ese correo ya tenía una cuenta antigua en PawTrack. Pide al administrador que la borre en Firebase → Authentication → Users y vuelve a intentar.',
        'operation-not-allowed' =>
          'Activa "Correo electrónico/contraseña" en Firebase → Authentication → Sign-in method.',
        'too-many-requests' =>
          'Demasiados intentos. Espera unos minutos e inténtalo otra vez.',
        'network-request-failed' => 'No hay conexión. Revisa tu internet.',
        _ => e.message ?? 'No se pudo completar el acceso. Inténtalo otra vez.',
      };

  // --------------------------------------------------------------------------
  // INTERFAZ
  // --------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFCFF),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Stack(
              children: [
                // Marca de agua decorativa de huella
                const Positioned(
                  top: -10,
                  right: -18,
                  child: IgnorePointer(child: _PawWatermark()),
                ),
                SingleChildScrollView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 40),

                      // Logo de PawTrack
                      Center(
                        child: Container(
                          width: 88,
                          height: 88,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF0A1E3C)
                                    .withValues(alpha: 0.22),
                                blurRadius: 20,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: Image.asset(
                              'assets/images/logo.png',
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),

                      const Text(
                        'Bienvenido(a)',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0B1E36),
                          height: 1.15,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const Text(
                        'PawTrack',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1D4F91),
                          height: 1.2,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Cuidemos juntos a los canes de la ESPOCH',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 40),

                      // Tarjeta con la explicación y el único botón de acceso
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Icon(Icons.school_rounded,
                                size: 34, color: Color(0xFF1D4F91)),
                            const SizedBox(height: 10),
                            const Text(
                              'Ingresa con tu cuenta institucional',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0B1E36),
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Usa el mismo usuario y contraseña de Yankay '
                              '(Sistema de Autenticación ESPOCH). Si es tu '
                              'primera vez, tu cuenta en PawTrack se crea sola.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF64748B),
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 18),
                            _PrimaryAuthButton(
                              label: 'Ingresar con cuenta ESPOCH',
                              icon: Icons.login_rounded,
                              loading: _loading,
                              onPressed: _loginWithEspoch,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Solo pueden ingresar cuentas de la ESPOCH.\n'
                        '¿Olvidaste tu contraseña? Usa "Recuperar la contraseña" en la página de la ESPOCH.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF94A3B8),
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// BOTÓN PRIMARIO DE AUTENTICACIÓN (_PrimaryAuthButton)
// Botón azul oscuro con sombra difuminada e ícono para las acciones principales:
// "Ingresar con cuenta ESPOCH".
// ============================================================================
class _PrimaryAuthButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool loading;
  final VoidCallback onPressed;

  const _PrimaryAuthButton({
    required this.label,
    required this.icon,
    required this.loading,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1B4D8E).withValues(alpha: 0.28),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF1B4D8E),
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFF1B4D8E).withValues(alpha: 0.6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        onPressed: loading ? null : onPressed,
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: Colors.white,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 19, color: Colors.white),
                  const SizedBox(width: 10),
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// ============================================================================
// MARCA DE AGUA DE HUELLA (_PawWatermark)
// Dibuja la silueta suave de una huella canina en el fondo superior derecho
// de la pantalla de inicio de sesión.
// ============================================================================
class _PawWatermark extends StatelessWidget {
  const _PawWatermark();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 210,
      height: 210,
      child: CustomPaint(
        painter: _PawWatermarkPainter(),
      ),
    );
  }
}

class _PawWatermarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFE9F0FA).withValues(alpha: 0.75)
      ..style = PaintingStyle.fill;

    // Almohadilla central grande de la huella
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.48, size.height * 0.66),
        width: 112,
        height: 82,
      ),
      paint,
    );

    // 4 dedos superiores de la huella
    canvas.drawCircle(Offset(size.width * 0.16, size.height * 0.34), 21, paint);
    canvas.drawCircle(Offset(size.width * 0.38, size.height * 0.16), 22, paint);
    canvas.drawCircle(Offset(size.width * 0.64, size.height * 0.16), 22, paint);
    canvas.drawCircle(Offset(size.width * 0.85, size.height * 0.34), 21, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
