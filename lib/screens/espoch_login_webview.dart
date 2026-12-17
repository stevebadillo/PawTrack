import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../services/espoch_cas_service.dart';

// ============================================================================
// PANTALLA CON LA PÁGINA DE LOGIN DE LA ESPOCH
// Muestra dentro de la app la página "Sistema de Autenticación ESPOCH".
// Cuando la persona termina, la ESPOCH redirige con un ticket; aquí lo
// atrapamos y cerramos la pantalla devolviendo ese ticket.
// ============================================================================
class EspochLoginWebView extends StatefulWidget {
  const EspochLoginWebView({super.key});

  @override
  State<EspochLoginWebView> createState() => _EspochLoginWebViewState();
}

class _EspochLoginWebViewState extends State<EspochLoginWebView> {
  late final WebViewController _controller;
  bool _loading = true;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) => setState(() => _loading = true),
          onPageFinished: (_) => setState(() => _loading = false),
          onNavigationRequest: (request) {
            final ticket = EspochCasService.ticketFrom(request.url);
            if (ticket != null) {
              // ¡Login correcto! Devolvemos el ticket y no abrimos la página.
              if (!_done) {
                _done = true;
                Navigator.pop(context, ticket);
              }
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(EspochCasService.loginUri());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cuenta ESPOCH'),
        bottom: _loading
            ? const PreferredSize(
                preferredSize: Size.fromHeight(3),
                child: LinearProgressIndicator(minHeight: 3),
              )
            : null,
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}
