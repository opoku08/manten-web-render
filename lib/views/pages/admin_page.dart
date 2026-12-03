import 'package:flutter/material.dart';

import '../../controllers/gyj_controller.dart';
import '../../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class AdminPage extends StatelessWidget {
  const AdminPage({super.key, required this.store, this.embedded = false});
  final GyjController store;
  final bool embedded;

  Future<void> _edit(BuildContext context, {Map<String, dynamic>? row}) async {
    final values = await showRecordDialog(
      context,
      title: row == null ? 'Agregar usuario' : 'Modificar usuario',
      initial: row,
      fields: [
        const FormFieldSpec(
          'name',
          'Nombre completo',
          required: true,
          validator: personNameError,
        ),
        FormFieldSpec(
          'username',
          'Nombre de usuario',
          required: true,
          readOnly: row != null,
        ),
        const FormFieldSpec(
          'role',
          'Rol',
          type: FieldType.dropdown,
          required: true,
          options: {
            'Administrador': 'Administrador',
            'Ingeniero': 'Ingeniero',
            'Operador': 'Operador',
          },
        ),
        const FormFieldSpec(
          'active',
          'Estado',
          type: FieldType.dropdown,
          required: true,
          options: {'true': 'Activo', 'false': 'Inactivo'},
          initial: 'true',
        ),
        FormFieldSpec(
          'password',
          row == null
              ? 'Contraseña inicial (mínimo 10 caracteres)'
              : 'Nueva contraseña (opcional)',
          required: row == null,
        ),
      ],
    );
    if (values == null || !context.mounted) return;
    values['active'] = values['active'] == 'true';
    if (row != null && (values['password']?.toString().isEmpty ?? true)) {
      values.remove('password');
    }
    await executeStoreAction(context, () async {
      if (row == null) {
        await store.add('users', values);
      } else {
        await store.update('users', row['id'].toString(), values);
      }
    });
  }

  Future<void> _editSettings(BuildContext context) async {
    final settings = store.rows('settings').firstOrNull;
    if (settings == null) return;
    final values = await showRecordDialog(
      context,
      title: 'Mantenimiento preventivo',
      initial: settings,
      fields: const [
        FormFieldSpec(
          'maintenanceThreshold',
          'Umbral de alerta en horas',
          type: FieldType.number,
          required: true,
        ),
      ],
    );
    if (values == null || !context.mounted) return;
    await executeStoreAction(
      context,
      () => store.update('settings', settings['id'].toString(), values),
    );
  }

  Future<void> _addAssignment(BuildContext context) async {
    final users = {
      for (final user
          in store
              .rows('users')
              .where((u) => u['role'] == 'Operador' && u['active'] == true))
        user['id'].toString(): user['name'].toString(),
    };
    final works = {
      for (final work in store.rows('works'))
        if (store.isAssignableWork(work))
          work['id'].toString(): store.workName(work['id'].toString()),
    };
    if (users.isEmpty || works.isEmpty) {
      await showInfo(
        context,
        'Registra primero un operador activo y una obra.',
      );
      return;
    }
    final values = await showRecordDialog(
      context,
      title: 'Asignar obra a un operador',
      fields: [
        FormFieldSpec(
          'userId',
          'Operador',
          type: FieldType.dropdown,
          options: users,
          required: true,
        ),
        FormFieldSpec(
          'workId',
          'Obra',
          type: FieldType.dropdown,
          options: works,
          required: true,
        ),
      ],
    );
    if (values == null || !context.mounted) return;
    await executeStoreAction(context, () => store.add('assignments', values));
  }

  Future<void> _audit(BuildContext context) async {
    await executeStoreAction(context, () async {
      final events = await store.loadAudit();
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Auditoría'),
          content: SizedBox(
            width: 420,
            child: events.isEmpty
                ? const Text('Todavía no hay cambios registrados.')
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: events.length,
                    itemBuilder: (context, index) {
                      final event = events[index];
                      final actions = {
                        'INSERT': 'Creó',
                        'UPDATE': 'Editó',
                        'DELETE': 'Eliminó',
                      };
                      final resources = {
                        'works': 'Obras',
                        'machines': 'Máquinas',
                        'hours': 'Horas',
                        'users': 'Usuarios',
                        'downtimes': 'Paradas',
                        'maintenance_records': 'Mantenimiento',
                        'spare_part_requests': 'Solicitudes de repuestos',
                        'part_uses': 'Uso de repuestos',
                        'work_assignments': 'Asignaciones',
                        'app_settings': 'Configuración',
                      };
                      return ListTile(
                        title: Text(
                          '${event['actor']} · ${actions[event['action']] ?? event['action'] ?? 'Acción'}',
                        ),
                        subtitle: Text(
                          '${resources[event['resource']] ?? event['resource'] ?? 'Registro'} · ${formatDateTime(event['createdAt'])}\nID: ${event['recordId'] ?? 'Sin ID'}',
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!store.canManageUsers) {
      return Scaffold(
        appBar: embedded ? null : AppBar(title: const Text('Usuarios y roles')),
        body: const Center(
          child: Text('Tu rol no tiene acceso a esta sección.'),
        ),
      );
    }
    return Scaffold(
      appBar: embedded ? null : AppBar(title: const Text('Usuarios y roles')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Agregar usuario'),
      ),
      body: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          const order = {'Administrador': 0, 'Ingeniero': 1, 'Operador': 2};
          final users = store.rows('users')
            ..sort((a, b) {
              final role = (order[a['role']] ?? 3).compareTo(
                order[b['role']] ?? 3,
              );
              if (role != 0) return role;
              final active = (a['active'] == true ? 0 : 1).compareTo(
                b['active'] == true ? 0 : 1,
              );
              if (active != 0) return active;
              return a['name'].toString().toLowerCase().compareTo(
                b['name'].toString().toLowerCase(),
              );
            });
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
            children: [
              Card(
                child: ListTile(
                  leading: const Icon(Icons.build_circle_outlined),
                  title: const Text('Umbral de mantenimiento'),
                  subtitle: Text('${store.maintenanceThreshold} horas'),
                  onTap: () => _editSettings(context),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.history),
                  title: const Text('Auditoría'),
                  subtitle: const Text('Últimos 100 cambios'),
                  onTap: () => _audit(context),
                ),
              ),
              const SizedBox(height: 12),
              const SectionHeading(title: 'Asignaciones de obra'),
              TextButton.icon(
                onPressed: () => _addAssignment(context),
                icon: const Icon(Icons.assignment_ind_outlined),
                label: const Text('Asignar obra'),
              ),
              for (final assignment in store.rows('assignments'))
                Card(
                  child: ListTile(
                    title: Text(
                      store.workName(assignment['workId'].toString()),
                    ),
                    subtitle: Text(
                      users
                              .where((u) => u['id'] == assignment['userId'])
                              .firstOrNull?['name']
                              .toString() ??
                          '',
                    ),
                    trailing: store.workById(assignment['workId']?.toString())?['status'] == 'Finalizada'
                        ? null
                        : IconButton(
                      tooltip: 'Quitar asignación',
                      icon: const Icon(Icons.person_remove_outlined),
                      onPressed: () => executeStoreAction(
                        context,
                        () => store.remove(
                          'assignments',
                          assignment['id'].toString(),
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              const SectionHeading(
                title: 'Usuarios',
                subtitle: 'Perfiles y estado de acceso',
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4DD),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Se permiten hasta 3 administradores activos. Debe quedar al menos uno.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF7B571A),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              for (final user in users)
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: const Color(0xFFDDEFE4),
                        child: Icon(
                          user['active'] == false
                              ? Icons.person_off_outlined
                              : Icons.person_outline,
                          color: primaryBlue,
                        ),
                      ),
                      title: Text(
                        user['name'].toString(),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        '@${user['username']} · ${user['role']}\nEstado: ${user['active'] == false ? 'Inactivo' : 'Activo'}',
                      ),
                      isThreeLine: true,
                      trailing: IconButton(
                        onPressed: () => _edit(context, row: user),
                        icon: const Icon(Icons.edit_outlined),
                        tooltip: 'Editar usuario',
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
