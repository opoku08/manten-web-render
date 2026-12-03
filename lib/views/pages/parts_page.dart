import 'package:flutter/material.dart';

import '../../controllers/gyj_controller.dart';
import '../../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class PartsPage extends StatefulWidget {
  const PartsPage({super.key, required this.store});
  final GyjController store;
  @override
  State<PartsPage> createState() => _PartsPageState();
}

class _PartsPageState extends State<PartsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  GyjController get store => widget.store;
  String? _requestStatus;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Map<String, String> get _machineOptions => {
    for (final machine in store.rows('machines'))
      machine['id'].toString(): '${machine['code']} · ${machine['name']}',
  };

  static String? _validateRequestQuantity(String value) {
    final quantity = int.tryParse(value);
    return quantity == null || quantity < 1 || quantity > 100
        ? 'Ingresa un número entero entre 1 y 100'
        : null;
  }

  Future<void> _newRequest() async {
    if (_machineOptions.isEmpty) {
      showInfo(context, 'Primero registra una máquina.');
      return;
    }
    final values = await showRecordDialog(
      context,
      title: 'Solicitar repuesto',
      fields: [
        FormFieldSpec(
          'machineId',
          'Máquina',
          type: FieldType.dropdown,
          options: _machineOptions,
          required: true,
        ),
        const FormFieldSpec(
          'part',
          'Nombre del repuesto',
          required: true,
          maxLength: 100,
          validator: catalogNameError,
        ),
        const FormFieldSpec(
          'quantity',
          'Cantidad solicitada (máx. 100)',
          type: FieldType.number,
          required: true,
          initial: '1',
          validator: _validateRequestQuantity,
        ),
        FormFieldSpec(
          'requester',
          'Solicitado por',
          readOnly: true,
          initial: store.currentUser?['name']?.toString(),
        ),
        FormFieldSpec(
          'date',
          'Fecha de solicitud',
          required: true,
          noFutureDate: true,
          initial: limaTodayText(),
        ),
      ],
    );
    if (values == null || !mounted) return;
    values['status'] = 'Pendiente';
    await executeStoreAction(context, () => store.add('requests', values));
  }

  Future<void> _newUse() async {
    if (_machineOptions.isEmpty) {
      showInfo(context, 'Primero registra una máquina.');
      return;
    }
    final values = await showRecordDialog(
      context,
      title: 'Registrar repuesto utilizado',
      fields: [
        FormFieldSpec(
          'machineId',
          'Máquina',
          type: FieldType.dropdown,
          options: _machineOptions,
          required: true,
        ),
        const FormFieldSpec(
          'part',
          'Nombre del repuesto',
          required: true,
          maxLength: 100,
          validator: catalogNameError,
        ),
        const FormFieldSpec(
          'quantity',
          'Cantidad utilizada',
          type: FieldType.number,
          required: true,
          initial: '1',
        ),
        FormFieldSpec(
          'date',
          'Fecha',
          required: true,
          noFutureDate: true,
          initial: limaTodayText(),
        ),
        const FormFieldSpec('notes', 'Observaciones', required: false),
      ],
    );
    if (values == null || !mounted) return;
    final quantity = int.tryParse(values['quantity'].toString()) ?? 0;
    if (quantity < 1) {
      showInfo(context, 'La cantidad debe ser al menos 1.');
      return;
    }
    values['quantity'] = quantity;
    await executeStoreAction(context, () => store.add('partUses', values));
  }

  Future<void> _markPurchased(
    BuildContext context,
    Map<String, dynamic> request,
  ) async {
    await executeStoreAction(
      context,
      () => store.update('requests', request['id'].toString(), {
        'status': 'Comprado',
        'purchaseDate': limaTodayText(),
      }),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Repuestos'),
      bottom: TabBar(
        controller: _tabs,
        tabs: const [
          Tab(text: 'Solicitudes'),
          Tab(text: 'Uso de repuestos'),
        ],
        indicatorColor: Colors.white,
        labelColor: Colors.white,
        unselectedLabelColor: Colors.white70,
      ),
    ),
    floatingActionButton: store.canEditCatalog
        ? AnimatedBuilder(
            animation: _tabs,
            builder: (context, _) => FloatingActionButton.extended(
              onPressed: _tabs.index == 0 ? _newRequest : _newUse,
              icon: Icon(
                _tabs.index == 0 ? Icons.add_shopping_cart : Icons.add,
              ),
              label: Text(
                _tabs.index == 0 ? 'Solicitar repuesto' : 'Registrar uso',
              ),
            ),
          )
        : null,
    body: AnimatedBuilder(
      animation: store,
      builder: (context, _) =>
          TabBarView(controller: _tabs, children: [_requestsTab(), _usesTab()]),
    ),
  );

  Widget _requestsTab() {
    final entries = store.rows('requests')
        .where((row) => _requestStatus == null || row['status'] == _requestStatus)
        .toList()
      ..sort((a, b) => compareRecentDates(
        a['purchaseDate'] ?? a['date'],
        b['purchaseDate'] ?? b['date'],
      ));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      children: [
        const SectionHeading(
          title: 'Solicitudes de compra',
          subtitle: 'Seguimiento de repuestos por máquina',
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final status in [null, 'Pendiente', 'Comprado'])
              ChoiceChip(
                label: Text(switch (status) {
                  'Pendiente' => 'Pendientes',
                  'Comprado' => 'Compradas',
                  _ => 'Todas',
                }),
                selected: _requestStatus == status,
                onSelected: (_) => setState(() => _requestStatus = status),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (entries.isEmpty)
          const EmptyState(text: 'No hay solicitudes para este estado.'),
        for (final request in entries)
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
                          Icons.build_circle_outlined,
                          color: primaryBlue,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            request['part'].toString(),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        StatusPill(text: request['status'].toString()),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Máquina: ${store.machineName(request['machineId']?.toString())}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    Text(
                      'Cantidad: ${request['quantity']} · Fecha: ${request['date']}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    Text(
                      'Solicitante: ${request['requester']}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    if (store.canApprovePurchases &&
                        request['status'] == 'Pendiente')
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          onPressed: () => _markPurchased(context, request),
                          icon: const Icon(Icons.shopping_cart_checkout),
                          label: const Text('Marcar comprado'),
                        ),
                      ),
                    if (request['status'] == 'Comprado' &&
                        request['purchaseDate'] != null)
                      Text(
                        'Compra registrada: ${request['purchaseDate']}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.green,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _usesTab() {
    final entries = store.rows('partUses')
      ..sort((a, b) => compareRecentDates(a['date'], b['date']));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      children: [
        const SectionHeading(
          title: 'Repuestos utilizados',
          subtitle: 'Historial asociado a cada máquina',
        ),
        const SizedBox(height: 12),
        if (entries.isEmpty)
          const EmptyState(
            text: 'Todavía no hay repuestos registrados como utilizados.',
          ),
        for (final entry in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFDDEFE4),
                  child: Icon(Icons.build_outlined, color: primaryBlue),
                ),
                title: Text(
                  entry['part'].toString(),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  '${store.machineName(entry['machineId']?.toString())}\n${entry['date']} · ${entry['notes'] ?? 'Sin observaciones'}',
                ),
                isThreeLine: true,
                trailing: Text(
                  '×${entry['quantity']}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: primaryBlue,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
