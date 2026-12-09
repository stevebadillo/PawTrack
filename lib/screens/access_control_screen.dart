import 'package:flutter/material.dart';
import '../models/models.dart';
import '../widgets/profile_button.dart';
import '../services/data_service.dart';

class AccessControlScreen extends StatefulWidget {
  final AppUser user;
  const AccessControlScreen({super.key, required this.user});

  @override
  State<AccessControlScreen> createState() => _AccessControlScreenState();
}

class _AccessControlScreenState extends State<AccessControlScreen> {
  String _filter = '';
  final Set<String> _updating = {};

  Future<void> _changeRole(AppUser target) async {
    if (!widget.user.isStaff || target.uid == widget.user.uid) return;
    final nextRole = target.isStaff ? 'estudiante' : 'personal';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cambiar acceso'),
        content: Text(
          '¿Cambiar a ${target.name} a ${nextRole == 'personal' ? 'personal' : 'estudiante'}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cambiar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _updating.add(target.uid));
    try {
      await DataService.setUserRole(target.uid, nextRole);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Rol de ${target.name} actualizado.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo cambiar el acceso: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _updating.remove(target.uid));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.user.isStaff) {
      return Scaffold(
        appBar: AppBar(title: const Text('Control de accesos')),
        body: const Center(
            child: Text('Solo el personal puede gestionar accesos.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Control de accesos'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: ProfileButton(user: widget.user, size: 36),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              onChanged: (value) =>
                  setState(() => _filter = value.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: 'Buscar por nombre o correo',
                prefixIcon: const Icon(Icons.search),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<AppUser>>(
              stream: DataService.users(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                      child: Text('No se pudieron cargar las cuentas.'));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final users = snapshot.data!.where((user) {
                  return user.name.toLowerCase().contains(_filter) ||
                      user.email.toLowerCase().contains(_filter);
                }).toList();
                if (users.isEmpty) {
                  return const Center(
                      child: Text('No hay cuentas para mostrar.'));
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: users.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final user = users[index];
                    final isSelf = user.uid == widget.user.uid;
                    final isUpdating = _updating.contains(user.uid);
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          child: Icon(user.isStaff
                              ? Icons.badge_outlined
                              : Icons.school_outlined),
                        ),
                        title:
                            Text(user.name.isEmpty ? 'Sin nombre' : user.name),
                        subtitle: Text(
                            '${user.email}\n${user.isStaff ? 'Personal' : 'Estudiante'}${isSelf ? ' · Tú' : ''}'),
                        isThreeLine: true,
                        trailing: isSelf
                            ? const Icon(Icons.lock_outline, color: Colors.grey)
                            : isUpdating
                                ? const SizedBox.square(
                                    dimension: 22,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : IconButton(
                                    tooltip: user.isStaff
                                        ? 'Cambiar a estudiante'
                                        : 'Hacer personal',
                                    onPressed: () => _changeRole(user),
                                    icon: Icon(user.isStaff
                                        ? Icons.school_outlined
                                        : Icons.badge_outlined),
                                  ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
