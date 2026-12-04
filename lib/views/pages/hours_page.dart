import 'package:flutter/material.dart';

import '../../controllers/gyj_controller.dart';
import '../../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

const _dailyLimit = 900;

int _hundredths(Object? value) =>
    ((double.tryParse(value.toString()) ?? 0) * 100).round();

String _hoursText(num hundredths) =>
    (hundredths / 100).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

class HoursPage extends StatelessWidget {
  const HoursPage({super.key, required this.store, this.embedded = false});
  final GyjController store;
  final bool embedded;

  Future<void> _edit(BuildContext context, {Map<String, dynamic>? row}) async {
    final machineOptions = {
      for (final machine in store.rows('machines'))
        if (machine['status'] == 'Operativa')
          machine['id'].toString(): '${machine['code']} · ${machine['name']}',
    };
    if (row == null && machineOptions.isEmpty) {
      showInfo(
        context,
        'No hay máquinas operativas disponibles para registrar horas.',
      );
      return;
    }
    final values = await showRecordDialog(
      context,
      title: row == null ? 'Registrar horas de uso' : 'Editar horas de uso',
      initial: row,
      canSave: row == null
          ? (values) => values['machineId'] != null &&
                store.isAssignableWork(
                  store.workById(values['workId']?.toString()),
                )
          : null,
      leadingFields: row == null
          ? (setValue) => _HourWorkFields(
                store: store,
                machines: machineOptions,
                setValue: setValue,
              )
          : (_) => Text(
                '${store.hoursMachineName(row)}\nObra: ${store.hoursWorkName(row)}',
              ),
      fields: [
        FormFieldSpec(
          'date',
          'Fecha (AAAA-MM-DD)',
          required: true,
          noFutureDate: true,
          initial: limaTodayText(),
        ),
        const FormFieldSpec(
          'value',
          'Horas trabajadas',
          type: FieldType.number,
          required: true,
        ),
        const FormFieldSpec('notes', 'Observaciones', required: false),
      ],
    );
    if (values == null || !context.mounted) return;
    final date = values['date'].toString();
    final parsed = DateTime.tryParse(date);
    if (parsed == null ||
        parsed.year < 2000 ||
        parsed.toIso8601String().split('T').first != date ||
        date.compareTo(limaTodayText()) > 0) {
      showInfo(context, 'Ingresa una fecha válida que no sea futura.');
      return;
    }
    final hours = double.tryParse(
      values['value'].toString().replaceAll(',', '.'),
    );
    if (hours == null ||
        !hours.isFinite ||
        hours <= 0 ||
        hours > 9 ||
        _hundredths(hours) == 0) {
      showInfo(context, 'Ingresa entre 0,01 y 9 horas.');
      return;
    }
    final machineId = values['machineId'] ?? row?['machineId'];
    final alreadyUsed = store
        .rows('hours')
        .where(
          (entry) =>
              entry['machineId'] == machineId &&
              entry['date'] == date &&
              entry['id'] != row?['id'],
        )
        .fold(0, (sum, entry) => sum + _hundredths(entry['value']));
    final remaining = (_dailyLimit - alreadyUsed).clamp(0, _dailyLimit);
    if (_hundredths(hours) > remaining) {
      showInfo(
        context,
        'Quedan ${_hoursText(remaining)} h disponibles para esta máquina en esa fecha.',
      );
      return;
    }
    values['value'] = _hundredths(hours) / 100;
    await executeStoreAction(
      context,
      () => row == null
          ? store.add('hours', values)
          : store.update('hours', row['id'].toString(), values),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: embedded ? null : AppBar(title: const Text('Horas de uso')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _edit(context),
      icon: const Icon(Icons.add),
      label: const Text('Registrar horas'),
    ),
    body: AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final machines = store.rows('machines');
        final logs = store.rows('hours')
          ..sort((a, b) => compareRecentDates(a['date'], b['date']));
        final days = <(String, String), List<Map<String, dynamic>>>{};
        for (final log in logs) {
          final key = (log['date'].toString(), log['machineId'].toString());
          (days[key] ??= []).add(log);
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            const SectionHeading(
              title: 'Horas acumuladas',
              subtitle: 'Registro por máquina y fecha',
            ),
            const SizedBox(height: 12),
            for (final machine in machines)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFFDDEFE4),
                      child: Icon(Icons.av_timer, color: primaryBlue),
                    ),
                    title: Text(
                      '${machine['code']} · ${machine['name']}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    trailing: Text(
                      '${_hoursText(_hundredths(machine['hours']))} h',
                      style: const TextStyle(
                        color: primaryBlue,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      store.workName(machine['workId']?.toString()),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 14),
            const SectionHeading(title: 'Historial de registros'),
            const SizedBox(height: 8),
            if (logs.isEmpty)
              const EmptyState(text: 'Todavía no hay registros de horas.'),
            for (final day in days.entries)
              _dayCard(context, day.key, day.value),
          ],
        );
      },
    ),
  );

  Widget _dayCard(
    BuildContext context,
    (String, String) key,
    List<Map<String, dynamic>> logs,
  ) {
    final (date, _) = key;
    final total = logs.fold(0, (sum, log) => sum + _hundredths(log['value']));
    final remaining = (_dailyLimit - total).clamp(0, _dailyLimit);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.history, color: primaryBlue),
              title: Text(
                store.hoursMachineName(logs.first),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '$date · ${_hoursText(total)} de 9 h registradas · ${_hoursText(remaining)} h disponibles',
              ),
            ),
            const Divider(height: 1),
            for (final log in logs)
              ListTile(
                title: Text(
                  log['recordedBy']?.toString() ?? 'Autor no registrado',
                ),
                subtitle: Text([
                  'Obra: ${store.hoursWorkName(log)}',
                  if (log['notes']?.toString().trim().isNotEmpty ?? false)
                    log['notes'].toString(),
                ].join('\n')),
                trailing: Text(
                  '+ ${_hoursText(_hundredths(log['value']))} h',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                onTap: store.canEditCatalog
                    ? () => _edit(context, row: log)
                    : null,
              ),
          ],
        ),
      ),
    );
  }
}

class _HourWorkFields extends StatefulWidget {
  const _HourWorkFields({
    required this.store,
    required this.machines,
    required this.setValue,
  });
  final GyjController store;
  final Map<String, String> machines;
  final void Function(String, Object?) setValue;

  @override
  State<_HourWorkFields> createState() => _HourWorkFieldsState();
}

class _HourWorkFieldsState extends State<_HourWorkFields> {
  String? machineId;

  @override
  Widget build(BuildContext context) {
    final assigned = widget.store.machineById(machineId)?['workId']?.toString();
    final works =
        widget.store.rows('works').where(widget.store.isAssignableWork);
    return Column(
      children: [
        DropdownButtonFormField<String>(
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Máquina'),
          items: [
            for (final machine in widget.machines.entries)
              DropdownMenuItem(value: machine.key, child: Text(machine.value, overflow: TextOverflow.ellipsis)),
          ],
          validator: (value) => value == null ? 'Selecciona una máquina' : null,
          onChanged: (value) {
            setState(() => machineId = value);
            widget.setValue('machineId', value);
            widget.setValue('workId', widget.store.machineById(value)?['workId']);
          },
        ),
        const SizedBox(height: 10),
        if (assigned != null || machineId == null)
          InputDecorator(
            decoration: InputDecoration(
              labelText: 'Obra',
              helperText: assigned != null &&
                      !widget.store.isAssignableWork(
                        widget.store.workById(assigned),
                      )
                  ? 'La obra asignada no admite registros de horas.'
                  : null,
              helperMaxLines: 2,
            ),
            child: Text(
              assigned == null
                  ? 'Selecciona una máquina'
                  : widget.store.workName(assigned),
            ),
          )
        else
          DropdownButtonFormField<String>(
            key: ValueKey(machineId),
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Obra',
              helperText: works.isEmpty
                  ? 'No hay obras disponibles para registrar horas.'
                  : 'Selecciona la obra donde se utilizó la máquina.',
              helperMaxLines: 2,
            ),
            items: [
              for (final work in works)
                DropdownMenuItem(
                  value: work['id'].toString(),
                  child: Text(widget.store.workName(work['id'].toString()), overflow: TextOverflow.ellipsis),
                ),
            ],
            validator: (value) => value == null ? 'Selecciona una obra activa' : null,
            onChanged: works.isEmpty
                ? null
                : (value) => widget.setValue('workId', value),
          ),
      ],
    );
  }
}
