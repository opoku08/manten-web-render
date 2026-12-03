import 'package:flutter/material.dart';

import '../../controllers/gyj_controller.dart';
import '../../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'machine_history_page.dart';

class MachinesPage extends StatefulWidget {
  const MachinesPage({
    super.key,
    required this.store,
    this.embedded = false,
    this.workId,
  });
  final GyjController store;
  final bool embedded;
  final String? workId;

  @override
  State<MachinesPage> createState() => _MachinesPageState();
}

class _MachinesPageState extends State<MachinesPage> {
  GyjController get store => widget.store;
  String query = '';

  Map<String, String> _workOptions(Object? current) => {
    '': 'Sin obra asignada',
    for (final work in store.rows('works'))
      if (store.isAssignableWork(work) || work['id'] == current)
        work['id'].toString(): '${work['code']} · ${work['name']}',
  };

  Future<void> _edit(BuildContext context, {Map<String, dynamic>? row}) async {
    final values = await showRecordDialog(
      context,
      title: row == null ? 'Registrar máquina' : 'Modificar máquina',
      initial: row,
      fields: [
        FormFieldSpec(
          'code',
          'Código de máquina',
          required: true,
          readOnly: row != null,
          maxLength: row == null ? 12 : null,
          validator: row == null ? machineCodeError : null,
          initial:
              'MA-${(store.rows('machines').length + 1).toString().padLeft(2, '0')}',
        ),
        const FormFieldSpec(
          'name',
          'Nombre de máquina',
          required: true,
          maxLength: 50,
          validator: catalogNameError,
        ),
        const FormFieldSpec(
          'type',
          'Tipo de máquina',
          required: true,
          maxLength: 30,
          validator: technicalLabelError,
        ),
        const FormFieldSpec(
          'brand',
          'Marca',
          required: true,
          maxLength: 30,
          validator: technicalLabelError,
        ),
        const FormFieldSpec(
          'model',
          'Modelo',
          required: true,
          maxLength: 30,
          validator: technicalLabelError,
        ),
        const FormFieldSpec('description', 'Descripción', maxLength: 150),
        if (widget.workId == null)
          FormFieldSpec(
            'workId',
            'Obra asignada',
            type: FieldType.dropdown,
            options: _workOptions(row?['workId']),
            required: false,
          ),
      ],
    );
    if (values == null || !context.mounted) return;
    if (row == null && widget.workId != null) values['workId'] = widget.workId;
    if (values['workId'] == '') values['workId'] = null;
    if (row != null && values['workId'] == row['workId']) {
      values.remove('workId');
    }
    await executeStoreAction(context, () async {
      if (row == null) {
        await store.add('machines', values);
      } else {
        await store.update('machines', row['id'].toString(), values);
      }
    });
  }

  Future<void> _assignMachine(BuildContext context, String workId) async {
    final choices = {
      for (final machine in store.rows('machines'))
        if (machine['status'] == 'Operativa' && machine['workId'] == null)
          machine['id'].toString(): '${machine['code']} · ${machine['name']}',
    };
    if (choices.isEmpty) {
      await showInfo(context, 'No hay máquinas operativas sin obra asignada.');
      return;
    }
    final values = await showRecordDialog(
      context,
      title: 'Asignar máquina existente',
      fields: [
        FormFieldSpec(
          'machineId',
          'Máquina',
          type: FieldType.dropdown,
          required: true,
          options: choices,
        ),
      ],
    );
    if (values == null || !context.mounted) return;
    await executeStoreAction(
      context,
      () => store.update('machines', values['machineId'].toString(), {
        'workId': workId,
      }),
    );
  }

  Future<void> _assignOperator(
    BuildContext context,
    String workId,
    List<Map<String, dynamic>> assignments,
  ) async {
    final assigned = assignments.map((row) => row['userId']).toSet();
    final available = {
      for (final user in store.rows('operators'))
        if (!assigned.contains(user['id']))
          user['id'].toString(): user['name'].toString(),
    };
    if (available.isEmpty) {
      await showInfo(
        context,
        'No hay operarios activos disponibles para asignar.',
      );
      return;
    }
    final values = await showRecordDialog(
      context,
      title: 'Asignar operario',
      fields: [
        FormFieldSpec(
          'userId',
          'Operario',
          type: FieldType.dropdown,
          required: true,
          options: available,
        ),
      ],
    );
    if (values == null || !context.mounted) return;
    await executeStoreAction(
      context,
      () => store.add('assignments', {...values, 'workId': workId}),
    );
  }

  Future<void> _removeOperator(
    BuildContext context,
    Map<String, dynamic> assignment,
  ) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Retirar operario'),
        content: Text(
          '¿Retirar a ${store.operatorName(assignment['userId'])} de esta obra?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Retirar'),
          ),
        ],
      ),
    );
    if (remove != true || !context.mounted) return;
    await executeStoreAction(
      context,
      () => store.remove('assignments', assignment['id'].toString()),
    );
  }

  Future<void> _releaseMachine(BuildContext context, Map<String, dynamic> machine) async {
    final release = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Liberar máquina'),
        content: Text('¿Desvincular ${machine['code']} de esta obra?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Liberar')),
        ],
      ),
    );
    if (release != true || !context.mounted) return;
    await executeStoreAction(
      context,
      () => store.update('machines', machine['id'].toString(), {'workId': null}),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) => _buildPage(context),
  );

  Widget _buildPage(BuildContext context) => Scaffold(
    appBar: widget.embedded
        ? null
        : AppBar(
            title: Text(
              widget.workId == null
                  ? 'Máquinas'
                  : store.workName(widget.workId),
            ),
          ),
    floatingActionButton:
        store.canEditCatalog &&
            (widget.workId == null || store.canAssignWork(store.workById(widget.workId)))
        ? FloatingActionButton.extended(
            onPressed: () => _edit(context),
            icon: const Icon(Icons.add),
            label: const Text('Nueva máquina'),
          )
        : null,
    body: Builder(
      builder: (context) {
        final workId = widget.workId;
        final work = store.workById(workId);
        final canManageOperators = work != null && store.canManageWork(work);
        final canAssign = store.canAssignWork(work);
        final finalized = work?['status'] == 'Finalizada';
        final workHours = finalized
            ? (store.rows('hours').where((row) => row['workId']?.toString() == workId).toList()
                  ..sort((a, b) => compareRecentDates(a['date'], b['date'])))
            : const <Map<String, dynamic>>[];
        final assignments = store
            .rows('assignments')
            .where((entry) => entry['workId'] == workId)
            .toList();
        final all = store
            .rows('machines')
            .where(
              (machine) =>
                  widget.workId == null
                      ? !store.isOperator || machine['workId'] != null
                      : machine['workId']?.toString() == widget.workId,
            );
        final machines = all.where(
          (row) => ['code', 'name', 'brand', 'model', 'description'].any(
            (field) =>
                (row[field]?.toString() ?? '').toLowerCase().contains(query),
          ),
        );
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
          children: [
            if (work != null) ...[
              SectionHeading(
                title: 'Detalle de obra',
                subtitle: 'Ingeniero responsable: ${work['engineer']}',
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: StatusPill(text: work['status'].toString()),
              ),
              const SizedBox(height: 16),
            ],
            if (finalized) ...[
              SectionHeading(
                title: 'Historial de horas de la obra',
                subtitle: '${preciseHours(workHours.fold<double>(0, (total, row) => total + toDouble(row['value'])))} h registradas',
              ),
              if (workHours.isEmpty)
                const EmptyState(text: 'No hay registros con esta obra identificada.'),
              for (final row in workHours)
                ListTile(
                  leading: const Icon(Icons.history),
                  title: Text(store.hoursMachineName(row)),
                  subtitle: Text('${row['date']} · ${row['recordedBy'] ?? 'Autor no registrado'}'),
                  trailing: Text('${preciseHours(row['value'])} h'),
                ),
            ] else ...[
            if (canAssign)
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: () => _assignMachine(context, workId!),
                  icon: const Icon(Icons.add_link),
                  label: const Text('Asignar existente'),
                ),
              ),
            if (canManageOperators) ...[
              const SectionHeading(title: 'Operarios asignados'),
              if (assignments.isEmpty)
                const EmptyState(
                  text: 'Esta obra aún no tiene operarios asignados.',
                ),
              for (final assignment in assignments)
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(store.operatorName(assignment['userId'])),
                  trailing: IconButton(
                    tooltip: 'Retirar operario',
                    icon: const Icon(Icons.person_remove_outlined),
                    onPressed: () => _removeOperator(context, assignment),
                  ),
                ),
              if (canAssign)
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.tonalIcon(
                  onPressed: () =>
                      _assignOperator(context, workId!, assignments),
                  icon: const Icon(Icons.person_add_outlined),
                  label: const Text('Asignar operario'),
                ),
              ),
              const SizedBox(height: 20),
            ],
            const SectionHeading(
              title: 'Inventario de máquinas',
              subtitle: 'Ficha, ubicación y estado actual',
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Buscar máquina',
                hintText: 'Código, nombre o marca',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) =>
                  setState(() => query = value.trim().toLowerCase()),
            ),
            const SizedBox(height: 14),
            if (machines.isEmpty)
              EmptyState(
                text: all.isEmpty
                    ? 'Todavía no hay máquinas registradas.'
                    : 'No encontramos máquinas con esa búsqueda.',
              ),
            for (final machine in machines)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(13),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const CircleAvatar(
                              backgroundColor: Color(0xFFDDEFE4),
                              child: Icon(
                                Icons.precision_manufacturing_outlined,
                                color: primaryBlue,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${machine['code']} · ${machine['name']}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${machine['brand']} ${machine['model']} · ${machine['type']}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Ver historial de máquina',
                              icon: const Icon(Icons.history),
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => MachineHistoryPage(
                                    store: store,
                                    machineId: machine['id'].toString(),
                                  ),
                                ),
                              ),
                            ),
                            if (store.canEditCatalog && machine['status'] == 'Operativa')
                              IconButton(
                                onPressed: () => _edit(context, row: machine),
                                icon: const Icon(Icons.edit_outlined),
                                tooltip: 'Editar máquina',
                              ),
                          ],
                        ),
                        if (machine['description']
                                ?.toString()
                                .trim()
                                .isNotEmpty ??
                            false)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                machine['description'].toString(),
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        const Divider(height: 22),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                store.workName(machine['workId']?.toString()),
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            StatusPill(text: machine['status'].toString()),
                            if (store.needsMaintenance(machine))
                              const StatusPill(text: 'Revisar mantenimiento'),
                          ],
                        ),
                        if (canAssign && machine['status'] == 'Operativa')
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => _releaseMachine(context, machine),
                              icon: const Icon(Icons.link_off),
                              label: const Text('Liberar máquina'),
                            ),
                          ),
                        const SizedBox(height: 7),
                        Row(
                          children: [
                            const Icon(Icons.schedule, size: 15),
                            const SizedBox(width: 5),
                            Text(
                              'Horas acumuladas: ${numberText(machine['hours'])} h',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}
