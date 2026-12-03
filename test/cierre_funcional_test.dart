import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gyj_jardines_grupo5/controllers/gyj_controller.dart';
import 'package:gyj_jardines_grupo5/views/pages/dashboard_page.dart';
import 'package:gyj_jardines_grupo5/views/pages/downtime_page.dart';
import 'package:gyj_jardines_grupo5/views/pages/machine_history_page.dart';
import 'package:gyj_jardines_grupo5/views/pages/maintenance_page.dart';
import 'package:gyj_jardines_grupo5/views/pages/parts_page.dart';

class Fixture extends GyjController {
  Fixture(String role) {
    currentUser = {'id': 'owner', 'role': role, 'name': 'Prueba'};
  }

  final request = <String, dynamic>{
    'id': 'r1', 'machineId': 'm1', 'part': 'Rodamiento',
    'quantity': 2, 'requester': 'Prueba', 'date': '2026-11-02',
    'status': 'Pendiente',
  };

  @override
  List<Map<String, dynamic>> rows(String table) => switch (table) {
    'machines' => [
      {'id': 'm1', 'name': 'Cortacésped', 'code': 'MA-01', 'status': 'Detenida', 'hours': 251},
      {'id': 'm2', 'name': 'Motobomba', 'code': 'MA-02', 'status': 'Operativa', 'hours': 10},
    ],
    'hours' => [
      {'machineId': 'm1', 'date': '2026-10-31', 'recordedBy': 'Ana', 'value': 5},
      {'machineId': 'm2', 'date': '2026-10-31', 'recordedBy': 'Luis', 'value': 7},
    ],
    'maintenance' => [
      {'id': 'p1', 'machineId': 'm1', 'type': 'Inspección', 'date': '2026-11-02',
        'status': 'Programado', 'responsible': 'Ada'},
      {'id': 'p2', 'machineId': 'm1', 'type': 'Preventivo', 'date': '2026-11-01',
        'completedDate': '2026-11-02', 'status': 'Realizado', 'responsible': 'Ada'},
      {'id': 'p3', 'machineId': 'm2', 'type': 'Correctivo', 'date': '2026-11-01',
        'completedDate': '2026-11-02', 'status': 'Realizado', 'responsible': 'Ada'},
    ],
    'downtimes' => [
      {'id': 'd1', 'machineId': 'm1', 'start': '2026-11-02T11:00:00Z',
        'reason': 'Falla activa'},
      {'id': 'd2', 'machineId': 'm2', 'start': '2026-11-01T11:00:00Z',
        'end': '2026-11-01T12:00:00Z', 'reason': 'Falla resuelta'},
    ],
    'requests' => [request],
    _ => [],
  };

  @override
  Future<void> update(String table, String id, Map<String, dynamic> changes) async {
    if (table != 'requests' || id != request['id']) {
      throw StateError('Acción inesperada');
    }
    request.addAll(changes);
    notifyListeners();
  }
}

void main() {
  testWidgets('RF020 limita el historial a una máquina y su rol', (tester) async {
    final engineer = Fixture('Ingeniero');
    final operator = Fixture('Operador');
    addTearDown(engineer.dispose);
    addTearDown(operator.dispose);
    await tester.pumpWidget(MaterialApp(home: MachineHistoryPage(store: engineer, machineId: 'm1')));
    expect(find.text('Horas de uso · 5 h'), findsOneWidget);
    expect(find.text('Horas de uso · 7 h'), findsNothing);
    expect(find.text('Mantenimiento · Inspección'), findsOneWidget);
    await tester.pumpWidget(MaterialApp(home: MachineHistoryPage(store: operator, machineId: 'm1')));
    expect(find.text('Horas de uso · 5 h'), findsOneWidget);
    expect(find.text('Mantenimiento · Inspección'), findsNothing);
    expect(find.text('Solicitud · Rodamiento'), findsNothing);
  });

  testWidgets('RF034 y RF035 filtran mantenimientos realizados por equipo', (tester) async {
    final store = Fixture('Ingeniero');
    addTearDown(store.dispose);
    await tester.pumpWidget(MaterialApp(home: MaintenancePage(store: store, initialMachineId: 'm1')));
    expect(find.textContaining('Inspección ·'), findsOneWidget);
    expect(find.textContaining('Correctivo ·'), findsNothing);
    await tester.tap(find.text('Solo realizados'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Inspección ·'), findsNothing);
    expect(find.textContaining('Preventivo ·'), findsOneWidget);
    expect(find.text('Realizado: 2026-11-02'), findsOneWidget);
  });

  testWidgets('RF042 filtra paradas activas', (tester) async {
    final store = Fixture('Ingeniero');
    addTearDown(store.dispose);
    await tester.pumpWidget(MaterialApp(home: DowntimePage(store: store)));
    expect(find.text('Motivo: Falla activa'), findsOneWidget);
    expect(find.text('Motivo: Falla resuelta'), findsNothing);
    await tester.tap(find.text('Finalizadas'));
    await tester.pumpAndSettle();
    expect(find.text('Motivo: Falla resuelta'), findsOneWidget);
    expect(find.text('Motivo: Falla activa'), findsNothing);
  });

  testWidgets('RF049 y RF050 conservan la solicitud al comprar', (tester) async {
    final store = Fixture('Administrador');
    addTearDown(store.dispose);
    await tester.pumpWidget(MaterialApp(home: PartsPage(store: store)));
    await tester.tap(find.text('Marcar comprado'));
    await tester.pumpAndSettle();
    expect(store.request['status'], 'Comprado');
    expect(find.text('Rodamiento'), findsOneWidget);
    expect(find.textContaining('Compra registrada:'), findsOneWidget);
    await tester.tap(find.text('Pendientes'));
    await tester.pumpAndSettle();
    expect(find.text('Rodamiento'), findsNothing);
    await tester.tap(find.text('Compradas'));
    await tester.pumpAndSettle();
    expect(find.text('Rodamiento'), findsOneWidget);
  });

  testWidgets('RF053 identifica un equipo sobre el umbral y abre su plan', (tester) async {
    final store = Fixture('Ingeniero');
    addTearDown(store.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: DashboardPage(
      store: store, userName: 'Prueba', userRole: 'Ingeniero', onOpen: (_) {},
    ))));
    await tester.tap(find.text('Avisos de mantenimiento (1)'));
    await tester.pumpAndSettle();
    expect(find.text('MA-01 · Cortacésped'), findsOneWidget);
    expect(find.text('MA-02 · Motobomba'), findsNothing);
    await tester.tap(find.text('MA-01 · Cortacésped'));
    await tester.pumpAndSettle();
    expect(find.text('Plan de mantenimiento'), findsOneWidget);
    expect(find.textContaining('Correctivo ·'), findsNothing);
  });
}
