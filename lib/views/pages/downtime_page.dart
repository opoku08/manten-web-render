import 'package:flutter/material.dart';

import '../../controllers/gyj_controller.dart';
import '../../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class DowntimePage extends StatefulWidget {
  const DowntimePage({super.key, required this.store});
  final GyjController store;

  @override
  State<DowntimePage> createState() => _DowntimePageState();
}

class _DowntimePageState extends State<DowntimePage> {
  GyjController get store => widget.store;
  bool _activeOnly = false;

  Future<void> _start(BuildContext context) async {
    final stopped = store
        .rows('downtimes')
        .where((entry) {
          if (entry['end'] == null) return true;
          final start = DateTime.tryParse(entry['start'].toString());
          final limaDate = start
              ?.toUtc()
              .subtract(const Duration(hours: 5))
              .toIso8601String()
              .split('T')
              .first;
          return limaDate == limaTodayText();
        })
        .map((entry) => entry['machineId'].toString())
        .toSet();
    final machineOptions = {
      for (final machine in store.rows('machines'))
        if (!stopped.contains(machine['id'].toString()) &&
            machine['status'] == 'Operativa')
          machine['id'].toString(): '${machine['code']} · ${machine['name']}',
    };
    if (machineOptions.isEmpty) {
      showInfo(context, 'No hay máquinas disponibles para iniciar una parada.');
      return;
    }
    final values = await showRecordDialog(
      context,
      title: 'Registrar inicio de parada',
      fields: [
        FormFieldSpec(
          'machineId',
          'Máquina',
          type: FieldType.dropdown,
          options: machineOptions,
          required: true,
        ),
        const FormFieldSpec(
          'reason',
          'Motivo de la parada',
          required: true,
          maxLength: 100,
        ),
      ],
    );
    if (values == null || !context.mounted) return;
    await executeStoreAction(context, () => store.add('downtimes', values));
  }

  Future<void> _finish(
    BuildContext context,
    Map<String, dynamic> record,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Finalizar parada'),
        content: Text(
          '¿Registrar el fin de la parada de ${store.machineName(record['machineId']?.toString())}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Finalizar'),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    await executeStoreAction(
      context,
      () => store.update('downtimes', record['id'].toString(), {
        'end': DateTime.now().toUtc().toIso8601String(),
      }),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Paradas de máquina')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _start(context),
      icon: const Icon(Icons.pause_circle_outline),
      label: const Text('Iniciar parada'),
    ),
    body: AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final entries = store.rows('downtimes')
            .where((entry) => !_activeOnly || entry['end'] == null)
            .toList()
          ..sort((a, b) => compareRecentDates(a['start'], b['start']));
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            const SectionHeading(
              title: 'Control de paradas',
              subtitle: 'Registra inicio, motivo y fin',
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: const Text('Solo máquinas detenidas'),
                selected: _activeOnly,
                onSelected: (value) => setState(() => _activeOnly = value),
              ),
            ),
            if (entries.isEmpty)
              EmptyState(text: _activeOnly
                  ? 'No hay paradas activas.'
                  : 'No hay paradas registradas.'),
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
                          children: [
                            const Icon(
                              Icons.pause_circle_outline,
                              color: primaryBlue,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                store.machineName(
                                  entry['machineId']?.toString(),
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            StatusPill(
                              text: entry['end'] == null
                                  ? 'Detenida'
                                  : 'Finalizada',
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Inicio: ${formatDateTime(entry['start'])}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        Text(
                          'Fin: ${entry['end'] == null ? 'Pendiente' : formatDateTime(entry['end'])}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        Text(
                          'Motivo: ${entry['reason']}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        if (entry['end'] != null)
                          Text(
                            'Duración: ${durationText(entry['start'], entry['end'])}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        if (entry['end'] == null &&
                            entry['maintenanceGenerated'] != true)
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.tonalIcon(
                              onPressed: () => _finish(context, entry),
                              icon: const Icon(Icons.stop_circle_outlined),
                              label: const Text('Registrar fin'),
                            ),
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
