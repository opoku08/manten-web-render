import 'package:flutter/material.dart';

import '../../controllers/gyj_controller.dart';
import '../widgets/common_widgets.dart';

class MachineHistoryPage extends StatelessWidget {
  const MachineHistoryPage({
    super.key,
    required this.store,
    required this.machineId,
  });

  final GyjController store;
  final String machineId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Historial de máquina')),
    body: AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final machine = store.machineById(machineId);
        if (machine == null) {
          return const EmptyState(text: 'La máquina ya no está disponible.');
        }

        Iterable<Map<String, dynamic>> records(String table) => store.rows(table)
            .where((row) => row['machineId']?.toString() == machineId);

        final events = [
          for (final row in records('hours'))
            _Event(row['date'], Icons.schedule,
              'Horas de uso · ${preciseHours(row['value'])} h',
              "${row['recordedBy'] ?? 'Autor no registrado'}\nObra: ${store.hoursWorkName(row)}"),
          for (final row in records('downtimes')) ...[
            _Event(row['start'], Icons.pause_circle_outline, 'Inicio de parada',
              row['reason']?.toString() ?? ''),
            if (row['end'] != null)
              _Event(row['end'], Icons.play_circle_outline, 'Fin de parada',
                durationText(row['start'], row['end'])),
          ],
          if (store.canOpenModule('maintenance'))
            for (final row in records('maintenance'))
              _Event(row['completedDate'] ?? row['date'], Icons.build_outlined,
                'Mantenimiento · ${row['type']}',
                '${row['status']} · ${row['responsible']}'),
          if (store.canOpenModule('parts')) ...[
            for (final row in records('requests')) ...[
              _Event(row['date'], Icons.shopping_cart_outlined,
                'Solicitud · ${row['part']}',
                'Cantidad: ${row['quantity']}'),
              if (row['purchaseDate'] != null)
                _Event(row['purchaseDate'], Icons.shopping_cart_checkout,
                  'Compra · ${row['part']}', 'Cantidad: ${row['quantity']}'),
            ],
            for (final row in records('partUses'))
              _Event(row['date'], Icons.build_circle_outlined,
                'Repuesto utilizado · ${row['part']}',
                'Cantidad: ${row['quantity']}'),
          ],
        ]..sort((a, b) => b.timestamp.compareTo(a.timestamp));

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SectionHeading(
              title: store.machineName(machineId),
              subtitle: store.workName(machine['workId']?.toString()),
            ),
            const SizedBox(height: 8),
            Text('Estado: ${machine['status']}'),
            Text('Horas acumuladas: ${numberText(machine['hours'])} h'),
            const SizedBox(height: 16),
            const SectionHeading(title: 'Movimientos'),
            if (events.isEmpty)
              const EmptyState(text: 'Todavía no hay movimientos registrados.'),
            for (final event in events)
              ListTile(
                leading: Icon(event.icon),
                title: Text(event.title),
                subtitle: Text([
                  event.displayDate,
                  if (event.detail.isNotEmpty) event.detail,
                ].join(' · ')),
              ),
          ],
        );
      },
    ),
  );
}

class _Event {
  const _Event(this.date, this.icon, this.title, this.detail);

  final Object? date;
  final IconData icon;
  final String title;
  final String detail;

  int get timestamp =>
      DateTime.tryParse(date?.toString() ?? '')?.millisecondsSinceEpoch ?? 0;

  String get displayDate {
    final value = date?.toString() ?? '';
    if (value.isEmpty) return 'Fecha no registrada';
    return value.contains('T') ? formatDateTime(date) : value;
  }
}
