import 'package:flutter/material.dart';

import '../../controllers/gyj_controller.dart';
import '../../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class MorePage extends StatelessWidget {
  const MorePage({super.key, required this.store, required this.onOpen});
  final GyjController store;
  final ValueChanged<String> onOpen;
  bool get _canManageUsers => store.canManageUsers;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const SectionHeading(
        title: 'Operaciones',
        subtitle: 'Herramientas de seguimiento',
      ),
      const SizedBox(height: 12),
      MenuTile(
        icon: Icons.notifications_active_outlined,
        title: 'Solicitudes',
        subtitle: store.pendingWorkflowRequests > 0
            ? '${store.pendingWorkflowRequests} pendientes · revisar y dar seguimiento'
            : 'Crear solicitudes y consultar su estado',
        onTap: () => onOpen('workflowRequests'),
      ),
      MenuTile(
        icon: Icons.timer_outlined,
        title: 'Horas de uso',
        subtitle: 'Registros y acumulados',
        onTap: () => onOpen('hours'),
      ),
      if (store.canOpenModule('maintenance'))
        MenuTile(
          icon: Icons.build_outlined,
          title: 'Mantenimiento',
          subtitle: 'Programaciones e historial',
          onTap: () => onOpen('maintenance'),
        ),
      MenuTile(
        icon: Icons.pause_circle_outline,
        title: 'Paradas de máquina',
        subtitle: 'Fechas, motivo y duración',
        onTap: () => onOpen('downtimes'),
      ),
      if (store.canOpenModule('parts'))
        MenuTile(
          icon: Icons.settings_suggest_outlined,
          title: 'Repuestos',
          subtitle: 'Repuestos usados y compras',
          onTap: () => onOpen('parts'),
        ),
      if (store.isOperator)
        MenuTile(
          icon: Icons.precision_manufacturing_outlined,
          title: 'Mis máquinas',
          subtitle: 'Estado de las máquinas asignadas',
          onTap: () => onOpen('machines'),
        ),
      if (_canManageUsers) ...[
        const SizedBox(height: 18),
        const SectionHeading(
          title: 'Configuración',
          subtitle: 'Acceso administrativo',
        ),
        const SizedBox(height: 12),
        MenuTile(
          icon: Icons.manage_accounts_outlined,
          title: 'Usuarios y roles',
          subtitle: 'Administrar personas y perfiles',
          onTap: () => onOpen('admin'),
        ),
        const SizedBox(height: 18),
      ],
      Card(
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline, color: primaryBlue),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Los registros se comparten entre dispositivos mediante Supabase.',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  ),
  );
}
