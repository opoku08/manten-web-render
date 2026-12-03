import 'package:flutter/material.dart';

import '../../controllers/gyj_controller.dart';
import '../../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class MaintenancePage extends StatefulWidget {
  const MaintenancePage({super.key, required this.store, this.initialMachineId});

  final GyjController store;
  final String? initialMachineId;

  @override
  State<MaintenancePage> createState() => _MaintenancePageState();
}

class _MaintenancePageState extends State<MaintenancePage> {
  GyjController get store => widget.store;
  late String? _machineId = widget.initialMachineId;
  bool _completedOnly = false;

  Future<void> _edit(
    BuildContext context, {
    Map<String, dynamic>? record,
  }) async {
    final machineOptions = {
      for (final machine in store.rows('machines'))
        machine['id'].toString(): '${machine['code']} · ${machine['name']}',
    };
    if (machineOptions.isEmpty) {
      showInfo(context, 'Primero registra una máquina.');
      return;
    }
    final values = await showRecordDialog(
      context,
      title: record == null
          ? 'Registrar mantenimiento'
          : 'Editar mantenimiento',
      initial: record ?? (machineOptions.containsKey(_machineId)
          ? {'machineId': _machineId}
          : null),
      fields: [
        FormFieldSpec(
          'machineId',
          'Máquina',
          type: FieldType.dropdown,
          options: machineOptions,
          required: true,
        ),
        const FormFieldSpec(
          'type',
          'Tipo de mantenimiento',
          type: FieldType.dropdown,
          options: {
            'Preventivo': 'Preventivo',
            'Correctivo': 'Correctivo',
            'Inspección': 'Inspección',
          },
          required: true,
        ),
        FormFieldSpec(
          'date',
          'Fecha programada (AAAA-MM-DD)',
          required: true,
          initial: limaTodayText(),
        ),
        const FormFieldSpec(
          'responsible',
          'Responsable',
          required: true,
          initial: 'Ingeniero a cargo',
        ),
        const FormFieldSpec(
          'observations',
          'Observaciones',
          required: false,
          maxLength: 150,
        ),
        if (record == null)
          const FormFieldSpec(
            'status',
            'Estado',
            readOnly: true,
            initial: 'Programado',
          )
        else
          const FormFieldSpec(
            'status',
            'Estado',
            type: FieldType.dropdown,
            options: {
              'Programado': 'Programado',
              'Realizado': 'Realizado',
              'Cancelado': 'Cancelado',
            },
            required: true,
            initial: 'Programado',
          ),
        if (record != null)
          const FormFieldSpec(
            'completedDate',
            'Fecha de realización (AAAA-MM-DD)',
          ),
      ],
    );
    if (values == null || !context.mounted) return;
    if (values['status'] == 'Realizado' && values['completedDate'] == '') {
      await showInfo(context, 'Ingresa la fecha de realización.');
      return;
    }
    if (values['status'] != 'Realizado') values['completedDate'] = null;
    await executeStoreAction(
      context,
      () => record == null
          ? store.add('maintenance', values)
          : store.update('maintenance', record['id'].toString(), values),
    );
  }

  Future<void> _remove(
    BuildContext context,
    Map<String, dynamic> record,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar mantenimiento'),
        content: const Text(
          '¿Eliminar este registro del historial de mantenimiento?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await executeStoreAction(
      context,
      () => store.remove('maintenance', record['id'].toString()),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Mantenimiento')),
    floatingActionButton: store.canEditCatalog
        ? FloatingActionButton.extended(
            onPressed: () => _edit(context),
            icon: const Icon(Icons.add),
            label: const Text('Registrar'),
          )
        : null,
    body: AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final machines = store.rows('machines');
        final selectedMachine = machines.any(
          (machine) => machine['id']?.toString() == _machineId,
        ) ? _machineId : null;
        final entries = store.rows('maintenance').where(
          (row) =>
              (selectedMachine == null ||
                  row['machineId']?.toString() == selectedMachine) &&
              (!_completedOnly || row['status'] == 'Realizado'),
        ).toList()
          ..sort((a, b) => compareRecentDates(
            a['completedDate'] ?? a['date'],
            b['completedDate'] ?? b['date'],
          ));
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            const SectionHeading(
              title: 'Plan de mantenimiento',
              subtitle: 'Fechas, tipo y responsable',
            ),
            const SizedBox(height: 12),
            DropdownButton<String>(
              isExpanded: true,
              value: selectedMachine ?? '',
              items: [
                const DropdownMenuItem(value: '', child: Text('Todas las máquinas')),
                for (final machine in machines)
                  DropdownMenuItem(
                    value: machine['id'].toString(),
                    child: Text(store.machineName(machine['id'].toString())),
                  ),
              ],
              onChanged: (value) => setState(() => _machineId = value),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: const Text('Solo realizados'),
                selected: _completedOnly,
                onSelected: (value) => setState(() => _completedOnly = value),
              ),
            ),
            const SizedBox(height: 12),
            if (entries.isEmpty)
              const EmptyState(text: 'No hay mantenimientos para esta selección.'),
            for (final entry in entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const CircleAvatar(
                              backgroundColor: Color(0xFFDDEFE4),
                              child: Icon(
                                Icons.build_outlined,
                                color: primaryBlue,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    store.machineName(
                                      entry['machineId']?.toString(),
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${entry['type']} · ${entry['date']}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(text: entry['status'].toString()),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Responsable: ${entry['responsible']}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        if ((entry['observations'] ?? '')
                            .toString()
                            .isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            entry['observations'].toString(),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                        if (entry['completedDate'] != null)
                          Text(
                            'Realizado: ${entry['completedDate']}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            if (store.canEditCatalog)
                              OutlinedButton(
                                onPressed: () => _edit(context, record: entry),
                                child: const Text('Editar'),
                              ),
                            if (store.canEditCatalog &&
                                entry['status'] == 'Programado')
                              OutlinedButton(
                                onPressed: () => executeStoreAction(
                                  context,
                                  () => store.update(
                                    'maintenance',
                                    entry['id'].toString(),
                                    {
                                      'status': 'Realizado',
                                      'completedDate': todayText(),
                                    },
                                  ),
                                ),
                                child: const Text('Marcar realizado'),
                              ),
                            if (store.canEditCatalog)
                              TextButton(
                                onPressed: () => _remove(context, entry),
                                child: const Text('Eliminar'),
                              ),
                          ],
                        ),
                      ],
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
