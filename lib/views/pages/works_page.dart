import 'package:flutter/material.dart';

import '../../controllers/gyj_controller.dart';
import '../../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'machines_page.dart';

class WorksPage extends StatefulWidget {
  const WorksPage({super.key, required this.store, this.embedded = false});
  final GyjController store;
  final bool embedded;

  @override
  State<WorksPage> createState() => _WorksPageState();
}

class _WorksPageState extends State<WorksPage> {
  GyjController get store => widget.store;
  bool _finished = false;

  Future<void> _edit(BuildContext context, {Map<String, dynamic>? row}) async {
    final engineers = {
      for (final account in store.rows('engineers'))
        account['id'].toString(): account['name'].toString(),
    };
    if (engineers.isEmpty) {
      await showInfo(
        context,
        'Pide al administrador que registre un ingeniero activo.',
      );
      return;
    }
    final assigned = row?['engineerId']?.toString();
    final userId = store.currentUser?['id']?.toString();
    final currentEngineer = engineers.containsKey(assigned)
        ? assigned
        : row == null
        ? (store.role == 'Ingeniero' ? userId : null)
        : null;
    final values = await showRecordDialog(
      context,
      title: row == null ? 'Registrar obra' : 'Modificar obra',
      initial: row,
      fields: [
        FormFieldSpec(
          'code',
          'Código de obra',
          readOnly: true,
          initial: 'Se genera al guardar',
        ),
        const FormFieldSpec(
          'name',
          'Nombre de la obra',
          required: true,
          maxLength: 50,
          validator: catalogNameError,
        ),
        if (row == null || store.canManageUsers)
          FormFieldSpec(
            'engineerId',
            'Ingeniero a cargo',
            type: FieldType.dropdown,
            options: engineers,
            required: true,
            initial: currentEngineer,
          ),
        if (row == null)
          const FormFieldSpec(
            'status',
            'Estado de la obra',
            readOnly: true,
            initial: 'Programada',
          )
        else
          const FormFieldSpec(
            'status',
            'Estado de la obra',
            type: FieldType.dropdown,
            required: true,
            options: {
              'En ejecución': 'En ejecución',
              'Programada': 'Programada',
              'Finalizada': 'Finalizada',
            },
          ),
      ],
    );
    if (values == null || !context.mounted) return;
    if (values['engineerId'] == '' ||
        values['engineerId'] == null ||
        values['engineerId'] == assigned) {
      values.remove('engineerId');
    }
    if (row != null &&
        row['status'] != 'Finalizada' &&
        values['status'] == 'Finalizada' &&
        _machineCount(row) > 0) {
      final proceed = await _confirm(
        context,
        'Finalizar obra',
        'Esta obra aún tiene máquinas asignadas. Seguirán vinculadas hasta que las reasignes.',
        'Finalizar',
      );
      if (!proceed || !context.mounted) return;
    }
    await executeStoreAction(context, () async {
      if (row == null) {
        await store.add('works', values);
      } else {
        await store.update('works', row['id'].toString(), values);
      }
    });
  }

  int _machineCount(Map<String, dynamic> work) => store
      .rows('machines')
      .where(
        (machine) => machine['workId']?.toString() == work['id'].toString(),
      )
      .length;

  Future<bool> _confirm(
    BuildContext context,
    String title,
    String message,
    String action,
  ) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(action),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _delete(BuildContext context, Map<String, dynamic> work) async {
    if (_machineCount(work) > 0) {
      await showInfo(
        context,
        'Reasigna las máquinas de esta obra antes de eliminarla.',
      );
      return;
    }
    final confirmed = await _confirm(
      context,
      'Eliminar obra',
      '¿Eliminar ${work['code']} · ${work['name']} y sus asignaciones de operadores?',
      'Eliminar',
    );
    if (!confirmed || !context.mounted) return;
    await executeStoreAction(
      context,
      () => store.remove('works', work['id'].toString()),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.embedded ? null : AppBar(title: const Text('Obras')),
    floatingActionButton: store.canEditCatalog && !_finished
        ? FloatingActionButton.extended(
            onPressed: () => _edit(context),
            icon: const Icon(Icons.add),
            label: const Text('Nueva obra'),
          )
        : null,
    body: AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final works = store
            .rows('works')
            .where((work) => (work['status'] == 'Finalizada') == _finished)
            .toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Activas')),
                ButtonSegment(value: true, label: Text('Terminadas')),
              ],
              selected: {_finished},
              onSelectionChanged: (selection) =>
                  setState(() => _finished = selection.single),
            ),
            const SizedBox(height: 16),
            SectionHeading(
              title: _finished ? 'Obras terminadas' : 'Obras activas',
            ),
            const SizedBox(height: 12),
            if (works.isEmpty)
              EmptyState(
                text: _finished
                    ? 'Todavía no hay obras terminadas.'
                    : 'Todavía no hay obras activas.',
              ),
            for (final work in works)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(13),
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFFDDEFE4),
                      child: Icon(Icons.work_outline, color: primaryBlue),
                    ),
                    title: Text(
                      '${work['code']} · ${work['name']}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        'Ingeniero: ${work['engineer']}\nEstado: ${work['status']}\nMáquinas asignadas: ${_machineCount(work)}',
                      ),
                    ),
                    isThreeLine: true,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        settings: const RouteSettings(name: '/works/machines'),
                        builder: (_) => MachinesPage(
                          store: store,
                          workId: work['id'].toString(),
                        ),
                      ),
                    ),
                    trailing: store.canManageWork(work)
                        ? PopupMenuButton<String>(
                            tooltip: 'Acciones de la obra',
                            onSelected: (action) {
                              if (action == 'edit') {
                                _edit(context, row: work);
                              } else {
                                _delete(context, work);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'edit',
                                child: Text('Editar obra'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Eliminar obra'),
                              ),
                            ],
                          )
                        : null,
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
