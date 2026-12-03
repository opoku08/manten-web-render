import 'package:flutter/material.dart';

import '../../controllers/gyj_controller.dart';
import '../../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'maintenance_page.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({
    super.key,
    required this.store,
    required this.userName,
    required this.userRole,
    required this.onOpen,
  });
  final GyjController store;
  final String userName;
  final String userRole;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final machines = store.rows('machines');
      final works = store.rows('works');
      final due = machines.where(store.needsMaintenance).toList();
      final upcoming = store
          .rows('maintenance')
          .where((r) => r['status'] == 'Programado')
          .length;
      final stopped = machines
          .where(
            (r) =>
                r['status'] == 'Detenida' || r['status'] == 'En mantenimiento',
          )
          .length;
      final pendingRequests = store
          .rows('requests')
          .where((r) => r['status'] == 'Pendiente')
          .length;
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [navy, primaryBlue],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.park_outlined,
                    color: Color(0xFFCBF2D4),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Hola, $userName',
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 6),
                Text(
                  switch (userRole) {
                    'Operador' => 'Mi jornada',
                    'Ingeniero' => 'Supervisión de obras',
                    _ => 'Panel de administración',
                  },
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 26,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${works.length} obras · ${machines.length} máquinas registradas',
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (store.canOpenModule('maintenance') && due.isNotEmpty)
            Card(
              child: ExpansionTile(
                leading: const Icon(Icons.warning_amber_rounded),
                title: Text('Avisos de mantenimiento (${due.length})'),
                subtitle: Text('Umbral: ${store.maintenanceThreshold} horas de uso.'),
                children: [
                  for (final machine in due)
                    ListTile(
                      title: Text(store.machineName(machine['id'].toString())),
                      subtitle: Text('${numberText(machine['hours'])} h acumuladas'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => MaintenancePage(
                            store: store,
                            initialMachineId: machine['id'].toString(),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const SectionHeading(title: 'Resumen'),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            mainAxisExtent: 132,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              MetricCard(
                label: 'Máquinas',
                value: '${machines.length}',
                icon: Icons.precision_manufacturing,
                onTap: () => onOpen('machines'),
                color: primaryBlue,
              ),
              MetricCard(
                label: 'En parada / mant.',
                value: '$stopped',
                icon: Icons.pause_circle_outline,
                onTap: () => onOpen('downtimes'),
                color: const Color(0xFFB45E12),
              ),
              if (store.canOpenModule('maintenance'))
                MetricCard(
                  label: 'Mantenimientos',
                  value: '$upcoming',
                  icon: Icons.event_note,
                  onTap: () => onOpen('maintenance'),
                  color: const Color(0xFF7758B7),
                ),
              if (store.canOpenModule('parts'))
                MetricCard(
                  label: 'Repuestos pendientes',
                  value: '$pendingRequests',
                  icon: Icons.build_circle_outlined,
                  onTap: () => onOpen('parts'),
                  color: const Color(0xFF1C8565),
                ),
            ],
          ),
          const SizedBox(height: 22),
          const SectionHeading(title: 'Accesos rápidos'),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            mainAxisExtent: 135,
            children: [
              QuickAction(
                title: store.isOperator ? 'Mis obras' : 'Obras',
                description: store.isOperator
                    ? 'Obras asignadas'
                    : 'Proyectos y responsables',
                icon: Icons.work_outline,
                onTap: () => onOpen('works'),
              ),
              QuickAction(
                title: 'Máquinas',
                description: 'Datos y estado actual',
                icon: Icons.precision_manufacturing,
                onTap: () => onOpen('machines'),
              ),
              QuickAction(
                title: 'Horas de uso',
                description: 'Registrar jornadas',
                icon: Icons.timer_outlined,
                onTap: () => onOpen('hours'),
              ),
              if (store.canOpenModule('maintenance'))
                QuickAction(
                  title: 'Mantenimiento',
                  description: 'Programar y registrar',
                  icon: Icons.build_outlined,
                  onTap: () => onOpen('maintenance'),
                ),
              QuickAction(
                title: 'Paradas',
                description: 'Inicio, fin y duración',
                icon: Icons.pause_circle_outline,
                onTap: () => onOpen('downtimes'),
              ),
              if (store.canOpenModule('parts'))
                QuickAction(
                  title: 'Repuestos',
                  description: 'Uso y solicitudes',
                  icon: Icons.settings_suggest_outlined,
                  onTap: () => onOpen('parts'),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFDDEFE4),
                child: Icon(Icons.verified_user_outlined, color: primaryBlue),
              ),
              title: const Text(
                'Sesión activa',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('Rol: $userRole · Supabase'),
              trailing: store.canManageUsers
                  ? const Icon(Icons.chevron_right)
                  : null,
              onTap: store.canManageUsers ? () => onOpen('admin') : null,
            ),
          ),
        ],
      );
    },
  );
}
