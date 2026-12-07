import 'package:flutter/material.dart';

import '../../controllers/gyj_controller.dart';
import '../../models/api_exception.dart';

class WorkflowRequestsPage extends StatefulWidget {
  const WorkflowRequestsPage({super.key, required this.store});
  final GyjController store;

  @override
  State<WorkflowRequestsPage> createState() => _WorkflowRequestsPageState();
}

class _WorkflowRequestsPageState extends State<WorkflowRequestsPage> {
  GyjController get store => widget.store;
  bool _working = false;

  String _requestTypeLabel(Map<String, dynamic> row) {
    if (row['request_kind'] == 'administrative') {
      return switch (row['request_type']) {
        'create' => 'Crear registro',
        'modify' => 'Modificar registro',
        'delete' => 'Eliminar registro',
        _ => 'Otro requerimiento',
      };
    }
    return switch (row['request_type']) {
      'additional' => 'Máquina adicional',
      'replacement' => 'Cambio de máquina',
      _ => 'Devolución de máquina',
    };
  }

  String _statusLabel(Object? status) => switch (status) {
    'pending' => 'Pendiente',
    'approved' => 'Aprobada',
    'checked_out' => 'En uso',
    'legacy_allocated' => 'Asignación anterior',
    'rejected' => 'Rechazada',
    'fulfilled' => 'Devuelta / atendida',
    _ => status?.toString() ?? 'Sin estado',
  };

  Color _statusColor(BuildContext context, Object? status) {
    final scheme = Theme.of(context).colorScheme;
    return switch (status) {
      'approved' || 'fulfilled' => scheme.primary,
      'rejected' => scheme.error,
      _ => scheme.tertiary,
    };
  }

  Future<void> _create() async {
    final operator = store.isOperator;
    final formKey = GlobalKey<FormState>();
    final subject = TextEditingController();
    final justification = TextEditingController();
    DateTime bookingDate = _nextBusinessDate(DateTime.now());
    TimeOfDay startTime = const TimeOfDay(hour: 7, minute: 0);
    TimeOfDay endTime = const TimeOfDay(hour: 12, minute: 0);
    String shiftName = 'mañana';
    final response = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) {
        String requestType = operator ? 'additional' : 'create';
        String? workId;
        String? currentMachineId;
        String? requestedMachineId;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final works = store.rows('works')
                .where((work) => store.isAssignableWork(work))
                .toList();
            final selectedWorkMachines = store.rows('machines')
                .where((machine) => machine['workId']?.toString() == workId)
                .toList();
            final busyMachineIds = store.rows('workflowRequests')
                .where((request) => ['pending', 'approved', 'checked_out'].contains(request['status']))
                .map((request) => request['requested_machine_id']?.toString())
                .whereType<String>()
                .toSet();
            final freeMachines = store.rows('machines')
                .where((machine) => machine['status'] == 'Operativa' &&
                    !busyMachineIds.contains(machine['id'].toString()))
                .toList();
            return AlertDialog(
              title: Text(operator ? 'Solicitar maquinaria' : 'Solicitud al administrador'),
              content: SizedBox(
                width: 440,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DropdownButtonFormField<String>(
                          value: requestType,
                          decoration: const InputDecoration(labelText: 'Tipo de solicitud'),
                          items: (operator
                              ? const [
                                  DropdownMenuItem(value: 'additional', child: Text('Máquina adicional')),
                                  DropdownMenuItem(value: 'replacement', child: Text('Cambio de máquina')),
                                  DropdownMenuItem(value: 'return', child: Text('Devolución / retiro')),
                                ]
                              : const [
                                  DropdownMenuItem(value: 'create', child: Text('Crear algo')),
                                  DropdownMenuItem(value: 'modify', child: Text('Modificar información')),
                                  DropdownMenuItem(value: 'delete', child: Text('Eliminar un registro')),
                                  DropdownMenuItem(value: 'other', child: Text('Otro requerimiento')),
                                ]),
                          onChanged: (value) => setDialogState(() {
                            requestType = value!;
                            currentMachineId = null;
                            requestedMachineId = null;
                          }),
                        ),
                        if (operator) ...[
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            value: workId,
                            decoration: const InputDecoration(labelText: 'Obra asignada'),
                            items: works.map((work) => DropdownMenuItem(
                              value: work['id'].toString(),
                              child: Text('${work['code']} · ${work['name']}', overflow: TextOverflow.ellipsis),
                            )).toList(),
                            onChanged: (value) => setDialogState(() {
                              workId = value;
                              currentMachineId = null;
                            }),
                            validator: (value) => value == null ? 'Selecciona la obra.' : null,
                          ),
                          const SizedBox(height: 4),
                          const Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Se enviará al ingeniero responsable de la obra y estará visible para los administradores.',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          if (requestType != 'additional') ...[
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              value: currentMachineId,
                              decoration: const InputDecoration(labelText: 'Máquina actual'),
                              items: selectedWorkMachines.map((machine) => DropdownMenuItem(
                                value: machine['id'].toString(),
                                child: Text('${machine['code']} · ${machine['name']}'),
                              )).toList(),
                              onChanged: (value) => setDialogState(() => currentMachineId = value),
                              validator: (value) => value == null ? 'Selecciona la máquina actual.' : null,
                            ),
                          ],
                          if (requestType != 'return') ...[
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              value: requestedMachineId,
                              decoration: const InputDecoration(labelText: 'Máquina solicitada'),
                              items: freeMachines.map((machine) => DropdownMenuItem(
                                value: machine['id'].toString(),
                                child: Text('${machine['code']} · ${machine['name']}'),
                              )).toList(),
                              onChanged: (value) => setDialogState(() => requestedMachineId = value),
                              validator: (value) => value == null ? 'Selecciona una máquina disponible.' : null,
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              value: shiftName,
                              decoration: const InputDecoration(labelText: 'Turno'),
                              items: const [
                                DropdownMenuItem(value: 'mañana', child: Text('Mañana')),
                                DropdownMenuItem(value: 'tarde', child: Text('Tarde')),

                              ],
                              onChanged: (value) => setDialogState(() {
                                shiftName = value!;
                                startTime = shiftName == 'mañana'
                                    ? const TimeOfDay(hour: 7, minute: 0)
                                    : const TimeOfDay(hour: 12, minute: 0);
                                endTime = shiftName == 'mañana'
                                    ? const TimeOfDay(hour: 12, minute: 0)
                                    : const TimeOfDay(hour: 17, minute: 0);
                              }),
                            ),
                            const SizedBox(height: 8),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Fecha de uso'),
                              subtitle: Text(_dateLabel(bookingDate)),
                              trailing: const Icon(Icons.calendar_month_outlined),
                              onTap: () async {
                                final date = await showDatePicker(
                                  context: context,
                                  initialDate: bookingDate,
                                  firstDate: DateTime.now(),
                                  lastDate: DateTime.now().add(const Duration(days: 180)),
                                  selectableDayPredicate: (date) => date.weekday != DateTime.sunday,
                                );
                                if (date != null) setDialogState(() => bookingDate = date);
                              },
                            ),
                            Row(
                              children: [
                                Expanded(child: ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('Hora de inicio'),
                                  subtitle: Text(_timeLabel(startTime)),
                                  onTap: () async {
                                    final time = await showTimePicker(context: context, initialTime: startTime);
                                    if (time != null) setDialogState(() => startTime = time);
                                  },
                                )),
                                Expanded(child: ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('Hora de fin'),
                                  subtitle: Text(_timeLabel(endTime)),
                                  onTap: () async {
                                    final time = await showTimePicker(context: context, initialTime: endTime);
                                    if (time != null) setDialogState(() => endTime = time);
                                  },
                                )),
                              ],
                            ),
                          ],
                        ] else ...[
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: subject,
                            maxLength: 140,
                            decoration: const InputDecoration(
                              labelText: '¿Qué necesitas?',
                              hintText: 'Ej. Crear una nueva máquina en el inventario',
                            ),
                            validator: (value) => (value?.trim().length ?? 0) < 4
                                ? 'Describe brevemente lo que necesitas.' : null,
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: justification,
                          minLines: 3,
                          maxLines: 5,
                          maxLength: 1000,
                          decoration: InputDecoration(
                            labelText: 'Justificación obligatoria',
                            hintText: operator
                                ? 'Explica por qué necesitas esta máquina o el cambio.'
                                : 'Explica por qué se necesita realizar esta acción.',
                            alignLabelWithHint: true,
                          ),
                          validator: (value) => (value?.trim().length ?? 0) < 12
                              ? 'Escribe una justificación de al menos 12 caracteres.' : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!formKey.currentState!.validate()) return;
                    DateTime? scheduledStart;
                    DateTime? scheduledEnd;
                    if (operator && requestType != 'return') {
                      scheduledStart = DateTime(bookingDate.year, bookingDate.month, bookingDate.day,
                          startTime.hour, startTime.minute);
                      scheduledEnd = DateTime(bookingDate.year, bookingDate.month, bookingDate.day,
                          endTime.hour, endTime.minute);
                      final startMinute = startTime.hour * 60 + startTime.minute;
                      final endMinute = endTime.hour * 60 + endTime.minute;
                      final shiftStart = shiftName == 'mañana' ? 7 * 60 : 12 * 60;
                      final shiftEnd = shiftName == 'mañana' ? 12 * 60 : 17 * 60;
                      if (bookingDate.weekday == DateTime.sunday ||
                          startMinute < shiftStart || endMinute > shiftEnd ||
                          !scheduledEnd.isAfter(scheduledStart) ||
                          scheduledStart.isBefore(DateTime.now())) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(
                            shiftName == 'mañana'
                                ? 'El turno mañana es de lunes a sábado, entre 07:00 y 12:00.'
                                : 'El turno tarde es de lunes a sábado, entre 12:00 y 17:00.',
                          )),
                        );
                        return;
                      }
                      if (scheduledEnd.difference(scheduledStart) > const Duration(hours: 24) ||
                          scheduledEnd.isBefore(DateTime.now())) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Elige un horario futuro de hasta 24 horas.')),
                        );
                        return;
                      }
                    }
                    Navigator.pop(dialogContext, {
                      if (operator) ...{
                        'requestKind': 'machine',
                        'requestType': requestType,
                        'workId': workId,
                        'currentMachineId': currentMachineId,
                        'requestedMachineId': requestedMachineId,
                        if (requestType != 'return') ...{
                          'shiftName': shiftName,
                          'scheduledStart': scheduledStart!.toUtc().toIso8601String(),
                          'scheduledEnd': scheduledEnd!.toUtc().toIso8601String(),
                        },
                      } else ...{
                        'requestKind': 'administrative',
                        'requestType': requestType,
                        'subject': subject.text.trim(),
                      },
                      'justification': justification.text.trim(),
                    });
                  },
                  child: const Text('Enviar solicitud'),
                ),
              ],
            );
          },
        );
      },
    );
    subject.dispose();
    justification.dispose();
    if (response == null || !mounted) return;
    await _run(() => store.createWorkflowRequest(response), 'Solicitud enviada correctamente.');
  }

  Future<void> _resolve(Map<String, dynamic> row, String status) async {
    final controller = TextEditingController();
    final label = status == 'approved' ? 'Aprobar solicitud'
        : status == 'fulfilled' ? 'Marcar como atendida' : 'Rechazar solicitud';
    final answer = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(label),
        content: TextField(
          controller: controller,
          minLines: 2,
          maxLines: 4,
          maxLength: 1000,
          decoration: const InputDecoration(
            labelText: 'Respuesta obligatoria',
            hintText: 'Indica la decisión y las acciones realizadas.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (controller.text.trim().length < 3) return;
              Navigator.pop(dialogContext, controller.text.trim());
            },
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (answer == null || !mounted) return;
    await _run(
      () => store.reviewWorkflowRequest(
        row['id'].toString(),
        status: status,
        response: answer,
      ),
      status == 'approved' ? 'Solicitud aprobada.' :
          status == 'fulfilled' ? 'Solicitud marcada como atendida.' : 'Solicitud rechazada.',
    );
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar definitivamente'),
        content: const Text('Esta acción elimina la solicitud y su historial. ¿Deseas continuar?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() => store.deleteWorkflowRequest(row['id'].toString()), 'Solicitud eliminada.');
  }

  Future<void> _checkout(Map<String, dynamic> row) async {
    await _run(
      () => store.checkoutWorkflowRequest(row['id'].toString()),
      'Retiro registrado. La máquina queda bloqueada hasta su devolución.',
    );
  }

  Future<void> _returnMachine(Map<String, dynamic> row) async {
    await _run(
      () => store.returnWorkflowRequest(row['id'].toString()),
      'Devolución registrada. La máquina ya está disponible para otra reserva.',
    );
  }
  DateTime _nextBusinessDate(DateTime date) {
    var candidate = DateTime(date.year, date.month, date.day).add(const Duration(days: 1));
    while (candidate.weekday == DateTime.sunday) {
      candidate = candidate.add(const Duration(days: 1));
    }
    return candidate;
  }

  String _dateLabel(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

  String _timeLabel(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  String _dateTimeLabel(Object? value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (parsed == null) return 'Horario sin definir';
    return '${_dateLabel(parsed)} ${_timeLabel(TimeOfDay.fromDateTime(parsed))}';
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    setState(() => _working = true);
    try {
      await action();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(success)));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatApiError(error))),
      );
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final rows = store.rows('workflowRequests');
      final admin = store.canManageUsers;
      final engineer = store.role == 'Ingeniero';
      final pending = rows.where((row) => row['status'] == 'pending').length;
      final overdue = rows.where((row) => row['status'] == 'checked_out' &&
          DateTime.tryParse(row['scheduled_end']?.toString() ?? '')?.isBefore(DateTime.now()) == true).length;
      return Scaffold(
        appBar: AppBar(
          title: const Text('Solicitudes'),
          actions: [
            IconButton(
              tooltip: 'Actualizar solicitudes',
              onPressed: _working ? null : () => _run(store.refresh, 'Solicitudes actualizadas.'),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        floatingActionButton: (store.isOperator || engineer)
            ? FloatingActionButton.extended(
                onPressed: _working ? null : _create,
                icon: const Icon(Icons.add),
                label: const Text('Nueva solicitud'),
              )
            : null,
        body: _working
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: store.refresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                  children: [
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.notifications_active_outlined),
                        title: Text('$pending solicitudes pendientes'),
                        subtitle: Text(overdue > 0
                            ? '$overdue máquinas tienen devolución vencida y siguen bloqueadas.'
                            : store.isOperator
                                ? 'Aquí puedes seguir tus solicitudes y devolver las máquinas al terminar el turno.'
                                : engineer
                                    ? 'Revisa las solicitudes de tus obras y las devoluciones pendientes.'
                                    : 'Bandeja global de solicitudes y devoluciones pendientes.'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (rows.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 48),
                        child: Center(child: Text('Todavía no hay solicitudes registradas.')),
                      ),
                    for (final row in rows) _requestCard(context, row, admin, engineer),
                  ],
                ),
              ),
      );
    },
  );

  Widget _requestCard(
    BuildContext context,
    Map<String, dynamic> row,
    bool admin,
    bool engineer,
  ) {
    final kind = row['request_kind'];
    final machineRequest = kind == 'machine';
    final status = row['status'];
    final canReview = status == 'pending' &&
        (admin || (engineer && machineRequest));
    final canFulfill = admin && kind == 'administrative' && status == 'approved';
    final requester = row['requester_name'] ?? 'Usuario';
    final work = [row['work_code'], row['work_name']]
        .where((value) => value != null && value.toString().isNotEmpty)
        .join(' · ');
    final machineCurrent = [row['current_machine_code'], row['current_machine_name']]
        .where((value) => value != null && value.toString().isNotEmpty)
        .join(' · ');
    final machineRequested = [row['requested_machine_code'], row['requested_machine_name']]
        .where((value) => value != null && value.toString().isNotEmpty)
        .join(' · ');
    final ownRequest = store.isOperator &&
        row['requester_id']?.toString() == store.currentUser?['id']?.toString();
    final scheduledStart = DateTime.tryParse(row['scheduled_start']?.toString() ?? '')?.toLocal();
    final scheduledEnd = DateTime.tryParse(row['scheduled_end']?.toString() ?? '')?.toLocal();
    final canCheckoutNow = status == 'approved' && ownRequest && scheduledStart != null &&
        scheduledEnd != null && DateTime.now().isAfter(scheduledStart.subtract(const Duration(minutes: 30))) &&
        DateTime.now().isBefore(scheduledEnd);
    final overdueReturn = status == 'checked_out' && scheduledEnd != null &&
        DateTime.now().isAfter(scheduledEnd);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _requestTypeLabel(row),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ),
                Chip(
                  label: Text(_statusLabel(status)),
                  backgroundColor: _statusColor(context, status).withValues(alpha: .12),
                  side: BorderSide.none,
                  labelStyle: TextStyle(
                    color: _statusColor(context, status),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            Text('$requester · ${row['requester_role'] ?? ''}'),
            if (row['created_at'] != null)
              Text(
                row['created_at'].toString().replaceFirst('T', ' ').split('.').first,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (work.isNotEmpty) _detailLine('Obra', work),
            if (machineCurrent.isNotEmpty) _detailLine('Máquina actual', machineCurrent),
            if (machineRequested.isNotEmpty) _detailLine('Máquina solicitada', machineRequested),
            if (row['shift_name'] != null) ...[
              _detailLine('Turno', '${row['shift_name']} · ${_dateTimeLabel(row['scheduled_start'])}–${_dateTimeLabel(row['scheduled_end'])}'),
              if (row['checked_out_at'] != null)
                _detailLine('Retiro registrado', _dateTimeLabel(row['checked_out_at'])),
              if (row['returned_at'] != null)
                _detailLine('Devolución registrada', _dateTimeLabel(row['returned_at'])),
            ],
            if (overdueReturn)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Devolución pendiente: la máquina sigue bloqueada hasta que se registre su entrega.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w700),
                ),
              ),
            if ((row['subject']?.toString() ?? '').isNotEmpty)
              _detailLine('Requerimiento', row['subject'].toString()),
            const SizedBox(height: 8),
            const Text('Justificación', style: TextStyle(fontWeight: FontWeight.w700)),
            Text(row['justification']?.toString() ?? ''),
            if ((row['response']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text('Respuesta', style: TextStyle(fontWeight: FontWeight.w700)),
              Text(row['response'].toString()),
            ],
            if (row['reviewer_name'] != null)
              Text('Atendido por: ${row['reviewer_name']}', style: Theme.of(context).textTheme.bodySmall),
            if (canReview || canFulfill || admin || (ownRequest && (status == 'approved' || status == 'checked_out'))) ...[
              const Divider(height: 24),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (canReview) ...[
                    FilledButton.tonalIcon(
                      onPressed: () => _resolve(row, 'approved'),
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Aprobar'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _resolve(row, 'rejected'),
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text('Rechazar'),
                    ),
                  ],
                  if (canFulfill)
                    FilledButton.icon(
                      onPressed: () => _resolve(row, 'fulfilled'),
                      icon: const Icon(Icons.task_alt),
                      label: const Text('Marcar atendida'),
                    ),
                  if (ownRequest && status == 'approved')
                    FilledButton.tonalIcon(
                      onPressed: canCheckoutNow ? () => _checkout(row) : null,
                      icon: const Icon(Icons.output_outlined),
                      label: const Text('Registrar retiro'),
                    ),
                  if (ownRequest && status == 'checked_out')
                    FilledButton.icon(
                      onPressed: () => _returnMachine(row),
                      icon: const Icon(Icons.assignment_return_outlined),
                      label: const Text('Registrar devolución'),
                    ),
                  if (admin)
                    TextButton.icon(
                      onPressed: () => _delete(row),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Eliminar definitivamente'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _detailLine(String label, String value) => Padding(
    padding: const EdgeInsets.only(top: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 125, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
        Expanded(child: Text(value)),
      ],
    ),
  );
}
