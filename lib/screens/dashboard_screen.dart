import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../services/data_service.dart';
import '../services/dog_fact_service.dart';
import 'contacts_screen.dart';
import 'reports_screen.dart';
import 'calendar_screen.dart';

// ============================================================================
// PANTALLA DE INICIO / PANEL PRINCIPAL (DashboardScreen)
// Muestra el saludo personalizado, el resumen del personal o la tarjeta para
// crear un reporte (estudiantes), los accesos rápidos a Mapa y Contactos, y la
// lista de actividad reciente.
// ============================================================================
class DashboardScreen extends StatelessWidget {
  final AppUser user;
  final ValueChanged<int> onOpenTab;
  final VoidCallback onNewReport;

  const DashboardScreen({
    super.key,
    required this.user,
    required this.onOpenTab,
    required this.onNewReport,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Report>>(
      stream: DataService.reports(reporterId: user.isStaff ? null : user.uid),
      builder: (context, reportsSnapshot) {
        final reports = reportsSnapshot.data ?? const <Report>[];

        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
          children: [
            // Bloque 1: Saludo de bienvenida al usuario
            Text(
              'Hola, ${user.name.split(' ').first}',
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                color: Color(0xFF0B2545),
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Gracias por cuidar a la comunidad canina.',
              style: TextStyle(
                fontSize: 13.5,
                color: Color(0xFF5A6E85),
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 18),

            // Bloque 2: Resumen para el personal (reportes, caninos y estudiantes)
            // o tarjeta destacada "Reporta una incidencia" para los estudiantes
            if (user.isStaff)
              _StaffSummaryBanner(reportCount: reports.length)
            else
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0D3B73), Color(0xFF144788)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0D3B73).withValues(alpha: 0.25),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: CustomPaint(
                    painter: _HeroRipplePainter(),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Expanded(
                                child: Text(
                                  'Reporta una\nincidencia',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                    height: 1.15,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                              ),
                              // Insignia circular de huella con punto de alerta naranja
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.white.withValues(alpha: 0.22),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color:
                                            Colors.white.withValues(alpha: 0.3),
                                        width: 1,
                                      ),
                                    ),
                                    child: const Center(
                                      child: Icon(
                                        Icons.pets,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: -2,
                                    right: -2,
                                    child: Container(
                                      width: 13,
                                      height: 13,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF97316),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: const Color(0xFF0D3B73),
                                          width: 2,
                                        ),
                                      ),
                                      child: const Center(
                                        child: Text(
                                          '!',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 7.5,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          // Botón tipo píldora "Crear reporte"
                          Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(30),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(30),
                              onTap: onNewReport,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 11,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0D3B73),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(
                                        Icons.camera_alt_outlined,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    const Text(
                                      'Crear reporte',
                                      style: TextStyle(
                                        color: Color(0xFF0D3B73),
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                    const Spacer(),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      color: Color(0xFF0D3B73),
                                      size: 24,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 18),

            // Bloque 3: Dos tarjetas de acceso rápido (Mapa y Contactos)
            Row(
              children: [
                Expanded(
                  child: _QuickCard(
                    title: 'Mapa',
                    icon: Icons.map_outlined,
                    onTap: () => onOpenTab(3),
                    backgroundWidget: const _MapCardBackground(),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _QuickCard(
                    title: 'Contactos',
                    icon: Icons.groups_rounded,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => ContactsScreen(user: user)),
                    ),
                    backgroundWidget: const _ContactsCardBackground(),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),
            _CampusPulseCard(
              reports: reports,
              isStaff: user.isStaff,
              onTap: () => onOpenTab(2),
            ),

            // Tarjeta de Calendario (Exclusiva para el rol de Personal)
            if (user.isStaff) ...[
              const SizedBox(height: 14),
              _CalendarQuickCard(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => CalendarScreen(user: user)),
                ),
              ),
            ],

            const SizedBox(height: 24),

            // Bloque exclusivo para estudiantes: Curiosidades y Recomendaciones Educativas
            if (!user.isStaff) ...[
              const _StudentEducationSection(),
              const SizedBox(height: 24),
            ],

            // Bloque 4: Encabezado de la sección "Actividad reciente"
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Actividad reciente',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0B2545),
                  ),
                ),
                TextButton(
                  onPressed: () => onOpenTab(2),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: const Color(0xFF1E5BB0),
                  ),
                  child: const Text(
                    'Ver todo',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Bloque 5: Lista de los últimos reportes registrados
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: reports.isEmpty
                  ? const Padding(
                      padding:
                          EdgeInsets.symmetric(vertical: 36, horizontal: 20),
                      child: Center(
                        child: Text(
                          'No hay actividad reciente registrada.',
                          style:
                              TextStyle(color: Color(0xFF64748B), fontSize: 13),
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: reports.length > 5 ? 5 : reports.length,
                      separatorBuilder: (context, index) => const Divider(
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: Color(0xFFF1F5F9),
                      ),
                      itemBuilder: (context, index) {
                        final r = reports[index];
                        return _ReportRowItem(
                          report: r,
                          onTap: () => showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            backgroundColor:
                                Theme.of(context).colorScheme.surface,
                            builder: (_) => ReportSheet(report: r, user: user),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

// Resumen para el personal: total de reportes, caninos y estudiantes.
class _StaffSummaryBanner extends StatelessWidget {
  final int reportCount;

  const _StaffSummaryBanner({
    required this.reportCount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0D3B73),
            Color(0xFF144788),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0D3B73).withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: StreamBuilder<List<Dog>>(
        stream: DataService.dogs(),
        builder: (context, dogsSnapshot) {
          final dogCount = dogsSnapshot.hasData
              ? dogsSnapshot.data!.length.toString()
              : '--';

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('usuarios')
                .where('role', isEqualTo: 'estudiante')
                .snapshots(),
            builder: (context, studentsSnapshot) {
              final studentCount = studentsSnapshot.hasData
                  ? studentsSnapshot.data!.docs.length.toString()
                  : '--';

              return Row(
                children: [
                  Expanded(
                    child: _SummaryMetric(
                      icon: Icons.assignment_rounded,
                      count: reportCount.toString(),
                      label: 'Reportes',
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _SummaryMetric(
                      icon: Icons.pets_rounded,
                      count: dogCount,
                      label: 'Caninos',
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _SummaryMetric(
                      icon: Icons.school_rounded,
                      count: studentCount,
                      label: 'Estudiantes',
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

// Tarjeta individual de métrica (icono, cantidad y etiqueta).
class _SummaryMetric extends StatelessWidget {
  final IconData icon;
  final String count;
  final String label;

  const _SummaryMetric({
    required this.icon,
    required this.count,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 14,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                color: Colors.white,
                size: 24,
              ),
              const SizedBox(width: 12),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    count,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportRowItem extends StatelessWidget {
  final Report report;
  final VoidCallback onTap;

  const _ReportRowItem({required this.report, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final status = report.status;
    final isResolved = status == 'resuelto';
    final isInReview = status == 'en_revision' || status == 'en_atencion';

    final pillBg = isResolved
        ? const Color(0xFFEAF8F0)
        : (isInReview ? const Color(0xFFFEF5E7) : const Color(0xFFFEF2F2));
    final pillColor = isResolved
        ? const Color(0xFF15803D)
        : (isInReview ? const Color(0xFFB45309) : const Color(0xFFDC2626));
    final pillText =
        isResolved ? 'Resuelto' : (isInReview ? 'En revisión' : 'Pendiente');

    final title = report.unidentified
        ? 'Sin identificar'
        : (report.dogName?.isNotEmpty == true
            ? report.dogName!
            : 'Sin identificar');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            // Contenedor con ícono de huella del reporte
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Center(
                child: Icon(
                  Icons.pets,
                  color: Color(0xFF1E5BB0),
                  size: 18,
                ),
              ),
            ),
            const SizedBox(width: 14),
            // Nombre del can y fecha del reporte
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color: Color(0xFF0B2545),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    DateFormat('dd MMM · HH:mm').format(report.createdAt),
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            // Etiqueta de estado (Pendiente, En revisión, Resuelto)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: pillBg,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: pillColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    pillText,
                    style: TextStyle(
                      color: pillColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback onTap;
  final Widget backgroundWidget;

  const _QuickCard({
    required this.title,
    required this.icon,
    required this.onTap,
    required this.backgroundWidget,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 124,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                backgroundWidget,
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D3B73),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(icon, color: Colors.white, size: 20),
                      ),
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0B2545),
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

class _MapCardBackground extends StatelessWidget {
  const _MapCardBackground();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(double.infinity, double.infinity),
      painter: _MapBackgroundPainter(),
    );
  }
}

class _MapBackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Subtle map road illustration
    final roadPaint = Paint()
      ..color = const Color(0xFFEBF1FB)
      ..strokeWidth = 14
      ..style = PaintingStyle.stroke;

    final campusPaint = Paint()
      ..color = const Color(0xFFEDF8ED).withValues(alpha: 0.8)
      ..style = PaintingStyle.fill;

    // Green zone at the bottom-right
    final greenRect = Rect.fromLTWH(size.width * 0.55, size.height * 0.45,
        size.width * 0.45, size.height * 0.55);
    canvas.drawRRect(
        RRect.fromRectAndRadius(greenRect, const Radius.circular(8)),
        campusPaint);

    // Roads
    final roadPath = Path();
    roadPath.moveTo(size.width * 0.65, 0);
    roadPath.lineTo(size.width * 0.70, size.height);
    canvas.drawPath(roadPath, roadPaint);

    final roadPath2 = Path();
    roadPath2.moveTo(0, size.height * 0.48);
    roadPath2.lineTo(size.width, size.height * 0.45);
    canvas.drawPath(roadPath2, roadPaint);

    // Small blue location dot on the road
    final dotPaint = Paint()..color = const Color(0xFF1E5BB0);
    canvas.drawCircle(
        Offset(size.width * 0.46, size.height * 0.47), 3.5, dotPaint);

    // Orange location pin marker
    final pinX = size.width * 0.73;
    final pinY = size.height * 0.32;

    final pinPaint = Paint()..color = const Color(0xFFF97316);
    canvas.drawCircle(Offset(pinX, pinY - 4), 6, pinPaint);

    final pinPath = Path()
      ..moveTo(pinX - 5, pinY - 3)
      ..lineTo(pinX + 5, pinY - 3)
      ..lineTo(pinX, pinY + 6)
      ..close();
    canvas.drawPath(pinPath, pinPaint);

    final innerWhite = Paint()..color = Colors.white;
    canvas.drawCircle(Offset(pinX, pinY - 4), 2.2, innerWhite);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ============================================================================
// SECCIÓN EDUCATIVA PARA ESTUDIANTES
// Muestra datos curiosos sobre el mundo canino y recomendaciones prácticas
// para la convivencia y cuidado de los canes en el campus universitario.
// ============================================================================
class _StudentEducationSection extends StatefulWidget {
  const _StudentEducationSection();

  @override
  State<_StudentEducationSection> createState() =>
      _StudentEducationSectionState();
}

class _StudentEducationSectionState extends State<_StudentEducationSection> {
  String? _fact;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadFact();
  }

  Future<void> _loadFact() async {
    setState(() => _loading = true);
    final fact = await DogFactService.fetchFact();
    if (mounted) {
      setState(() {
        _fact = fact;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final recommendations = DogFactService.getRecommendations();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Tarjeta destacada "Dato curioso del día" con diseño moderno
        Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFEFF6FF), Color(0xFFFFFFFF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFFD6E4FF), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1E5BB0).withValues(alpha: 0.06),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Stack(
              children: [
                // Marca de agua decorativa sutil en la esquina inferior derecha
                Positioned(
                  right: -12,
                  bottom: -14,
                  child: Icon(
                    Icons.pets_rounded,
                    size: 92,
                    color: const Color(0xFF1E5BB0).withValues(alpha: 0.05),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 16, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF1E5BB0), Color(0xFF0D3B73)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF1E5BB0)
                                      .withValues(alpha: 0.22),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.lightbulb_rounded,
                              color: Color(0xFFFBBF24),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Dato curioso del día',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF0B2545),
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Aprende más sobre nuestros amigos caninos',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: _loading ? null : _loadFact,
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: const Color(0xFFD6E4FF)),
                                ),
                                child: Center(
                                  child: _loading
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2),
                                        )
                                      : const Icon(
                                          Icons.refresh_rounded,
                                          color: Color(0xFF1E5BB0),
                                          size: 19,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 13),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: AnimatedCrossFade(
                          firstChild: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 6),
                            child: Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ),
                          ),
                          secondChild: Text(
                            _fact ?? 'Cargando curiosidad canina...',
                            style: const TextStyle(
                              fontSize: 13.8,
                              height: 1.48,
                              color: Color(0xFF1E293B),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          crossFadeState: _loading
                              ? CrossFadeState.showFirst
                              : CrossFadeState.showSecond,
                          duration: const Duration(milliseconds: 250),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        // Subtítulo de recomendaciones
        const Text(
          'Recomendaciones y cuidado en el campus',
          style: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            color: Color(0xFF0B2545),
          ),
        ),
        const SizedBox(height: 12),

        // Carrusel horizontal de recomendaciones educativas
        SizedBox(
          height: 142,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: recommendations.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final item = recommendations[index];
              final (iconData, accentColor, bgTint) = switch (item['icon']) {
                'restaurant' => (
                    Icons.restaurant_rounded,
                    const Color(0xFFEA580C),
                    const Color(0xFFFFF7ED)
                  ),
                'hotel' => (
                    Icons.bedtime_rounded,
                    const Color(0xFF4F46E5),
                    const Color(0xFFEEF2FF)
                  ),
                'health_and_safety' => (
                    Icons.health_and_safety_rounded,
                    const Color(0xFFDC2626),
                    const Color(0xFFFEF2F2)
                  ),
                _ => (
                    Icons.pets_rounded,
                    const Color(0xFF0D3B73),
                    const Color(0xFFEFF6FF)
                  ),
              };

              return Container(
                width: 240,
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0B2545).withValues(alpha: 0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: bgTint,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            iconData,
                            size: 17,
                            color: accentColor,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            item['title']!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0B2545),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: Text(
                        item['desc']!,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.38,
                          color: Color(0xFF475569),
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ContactsCardBackground extends StatelessWidget {
  const _ContactsCardBackground();

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 14,
      right: 14,
      child: SizedBox(
        width: 60,
        height: 28,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              child: _avatarBubble(const Color(0xFFD3E0F3)),
            ),
            Positioned(
              left: 16,
              child: _avatarBubble(const Color(0xFFCBDDF7)),
            ),
            Positioned(
              left: 32,
              child: _avatarBubble(const Color(0xFFBFD4F4)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avatarBubble(Color color) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
    );
  }
}

class _HeroRipplePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final center = Offset(size.width * 0.85, size.height * 0.35);
    for (double r = 36; r < 240; r += 32) {
      canvas.drawCircle(center, r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Panel animado de actividad con cifras tomadas del flujo real de reportes.
class _CampusPulseCard extends StatefulWidget {
  final List<Report> reports;
  final bool isStaff;
  final VoidCallback onTap;

  const _CampusPulseCard({
    required this.reports,
    required this.isStaff,
    required this.onTap,
  });

  @override
  State<_CampusPulseCard> createState() => _CampusPulseCardState();
}

class _CampusPulseCardState extends State<_CampusPulseCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _radar = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  )..repeat();

  @override
  void dispose() {
    _radar.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pending =
        widget.reports.where((r) => r.status == 'pendiente').length;
    final inProgress = widget.reports
        .where((r) => r.status == 'en_revision' || r.status == 'en_atencion')
        .length;
    final resolved = widget.reports.where((r) => r.status == 'resuelto').length;
    final active = pending + inProgress;
    final progress =
        widget.reports.isEmpty ? 0.0 : resolved / widget.reports.length;
    final title = widget.isStaff ? 'Pulso del campus' : 'Tu seguimiento';
    final subtitle = active == 0
        ? 'Todo al día'
        : '$active ${active == 1 ? 'caso' : 'casos'} por atender';

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [Color(0xFF071D38), Color(0xFF0D3B73), Color(0xFF14558A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0D3B73).withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            child: Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _radar,
                      builder: (context, _) => CustomPaint(
                        painter: _PulseBackdropPainter(_radar.value),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 17),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.radar_rounded,
                              size: 17, color: Color(0xFF75F0D0)),
                          const SizedBox(width: 7),
                          Text(
                            title.toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 11,
                              letterSpacing: 1.15,
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF75F0D0)
                                  .withValues(alpha: 0.13),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0xFF75F0D0)
                                    .withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF75F0D0),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                const Text(
                                  'EN VIVO',
                                  style: TextStyle(
                                    color: Color(0xFFB7F8E9),
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.7,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 13),
                      Row(
                        children: [
                          SizedBox(
                            width: 116,
                            height: 116,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                CustomPaint(
                                  size: const Size.square(116),
                                  painter: _PulseRadarPainter(
                                    animation: _radar,
                                    progress: progress,
                                  ),
                                ),
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '$active',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 34,
                                        height: 1,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -1.4,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    const Text(
                                      'ABIERTOS',
                                      style: TextStyle(
                                        color: Color(0xFFB7C9DD),
                                        fontSize: 8,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.2,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 17),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  subtitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    height: 1.18,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                const SizedBox(height: 9),
                                Text(
                                  '$resolved de ${widget.reports.length} resueltos',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFFB7C9DD),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 7),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(9),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    minHeight: 5,
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.15),
                                    valueColor:
                                        const AlwaysStoppedAnimation<Color>(
                                      Color(0xFF75F0D0),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 9),
                                const Row(
                                  children: [
                                    Text(
                                      'Abrir reportes',
                                      style: TextStyle(
                                        color: Color(0xFF75F0D0),
                                        fontWeight: FontWeight.w800,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                    SizedBox(width: 4),
                                    Icon(Icons.arrow_forward_rounded,
                                        size: 14, color: Color(0xFF75F0D0)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _PulseStage(
                            label: 'Pendientes',
                            count: pending,
                            color: const Color(0xFFFFC875),
                          ),
                          _PulseStage(
                            label: 'En proceso',
                            count: inProgress,
                            color: const Color(0xFF83BFFF),
                          ),
                          _PulseStage(
                            label: 'Resueltos',
                            count: resolved,
                            color: const Color(0xFF75F0D0),
                          ),
                        ],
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

class _PulseRadarPainter extends CustomPainter {
  final Animation<double> animation;
  final double progress;

  _PulseRadarPainter({required this.animation, required this.progress})
      : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2 - 4;
    final bounds = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()..color = Colors.white.withValues(alpha: 0.045),
    );

    final sweepShader = SweepGradient(
      colors: [
        Colors.transparent,
        Colors.transparent,
        Color(0x5575F0D0),
        Colors.transparent,
      ],
      stops: [0, 0.67, 0.77, 1],
      transform: GradientRotation(animation.value * 6.28318),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()..shader = sweepShader.createShader(bounds),
    );

    final ringPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.17)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (final factor in [0.32, 0.58, 0.84]) {
      canvas.drawCircle(center, radius * factor, ringPaint);
    }

    final axisPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.11)
      ..strokeWidth = 0.7;
    canvas.drawLine(Offset(center.dx, center.dy - radius),
        Offset(center.dx, center.dy + radius), axisPaint);
    canvas.drawLine(Offset(center.dx - radius, center.dy),
        Offset(center.dx + radius, center.dy), axisPaint);

    final progressPaint = Paint()
      ..color = const Color(0xFF75F0D0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      bounds.deflate(1),
      -1.5708,
      6.28318 * progress.clamp(0.0, 1.0).toDouble(),
      false,
      progressPaint,
    );

    canvas.drawCircle(
      center,
      2.1,
      Paint()..color = const Color(0xFF75F0D0),
    );
  }

  @override
  bool shouldRepaint(covariant _PulseRadarPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _PulseStage extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _PulseStage({
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count',
                  style: TextStyle(
                    color: color,
                    fontSize: 14,
                    height: 1,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFB7C9DD),
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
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

class _PulseBackdropPainter extends CustomPainter {
  final double phase;
  const _PulseBackdropPainter(this.phase);

  @override
  void paint(Canvas canvas, Size size) {
    final glowCenter =
        Offset(size.width * (0.2 + phase * 0.6), size.height * 0.2);
    final glowRect =
        Rect.fromCircle(center: glowCenter, radius: size.height * 0.8);
    canvas.drawCircle(
      glowCenter,
      size.height * 0.8,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF75F0D0).withValues(alpha: 0.10),
            const Color(0xFF75F0D0).withValues(alpha: 0),
          ],
        ).createShader(glowRect),
    );
  }

  @override
  bool shouldRepaint(covariant _PulseBackdropPainter oldDelegate) =>
      oldDelegate.phase != phase;
}

// Tarjeta de acceso rápido al Calendario (Personal)
class _CalendarQuickCard extends StatelessWidget {
  final VoidCallback onTap;

  const _CalendarQuickCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 96,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                const Positioned(
                  top: -20,
                  right: -20,
                  child: Icon(
                    Icons.calendar_month_rounded,
                    size: 100,
                    color: Color(0xFFF1F5F9),
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D3B73),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.calendar_month_rounded,
                            color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 16),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'Calendario de Salud',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0B2545),
                              ),
                            ),
                            SizedBox(height: 2),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded,
                          color: Color(0xFF94A3B8)),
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
