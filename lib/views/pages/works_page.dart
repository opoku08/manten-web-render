import 'package:flutter/material.dart';

import '../../controllers/gyj_controller.dart';
import '../../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'machines_page.dart';

enum _WorkList {
  active('Activas'),
  stopped('Detenidas'),
  finished('Finalizadas');

  const _WorkList(this.label);
  final String label;

  static _WorkList forStatus(Object? status) => switch (status) {
    'Detenida' => stopped,
    'Finalizada' => finished,
    _ => active,
  };
}

class WorksPage extends StatefulWidget {
  const WorksPage({super.key, required this.store, this.embedded = false});
  final GyjController store;
  final bool embedded;

  @override
  State<WorksPage> createState() => _WorksPageState();
}

class _WorksPageState extends State<WorksPage> {
  GyjController get store => widget.store;
  _WorkList _list = _WorkList.active;

  Future<void> _edit(BuildContext context, {Map<String, dynamic>? row}) async {
    final engineers = {
      for (final account in store.rows('engineers'))
        account['id'].toString(): account['name'].toString(),
    };
    final chooseEngineer = row == null || store.canManageUsers;
    if (chooseEngineer && engineers.isEmpty && row == null) {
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
        if (chooseEngineer && engineers.isNotEmpty)
          FormFieldSpec(
            'engineerId',
            'Ingeniero responsable',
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
              'Detenida': 'Detenida',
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
        'Las máquinas se liberarán y las horas registradas seguirán disponibles en el historial de la obra.',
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

  void _openDetail(BuildContext context, Map<String, dynamic> work) {
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: '/works/machines'),
        builder: (_) => MachinesPage(
          store: store,
          workId: work['id'].toString(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.embedded ? null : AppBar(title: const Text('Obras')),
    floatingActionButton: store.canEditCatalog && _list == _WorkList.active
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
            .where((work) => _WorkList.forStatus(work['status']) == _list)
            .toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final list in _WorkList.values)
                  ChoiceChip(
                    label: Text(list.label),
                    selected: _list == list,
                    onSelected: (_) => setState(() => _list = list),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SectionHeading(title: 'Obras ${_list.label.toLowerCase()}'),
            const SizedBox(height: 12),
            if (works.isEmpty)
              EmptyState(text: 'No hay obras ${_list.label.toLowerCase()}.'),
            for (final work in works)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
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
                        onTap: () => _openDetail(context, work),
                        trailing: store.canDeleteWork(work)
                            ? IconButton(
                                tooltip: 'Eliminar obra',
                                onPressed: () => _delete(context, work),
                                icon: const Icon(Icons.delete_outline),
                              )
                            : null,
                      ),
                      if (store.canManageWork(work))
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                          child: Wrap(
                            spacing: 8,
                            children: [
                              TextButton(
                                onPressed: () => _edit(context, row: work),
                                child: const Text('Editar obra'),
                              ),
                              if (store.canAssignWork(work))
                                TextButton(
                                  onPressed: () => _openDetail(context, work),
                                  child: const Text('Gestionar operarios'),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
