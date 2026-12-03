import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gyj_jardines_grupo5/controllers/gyj_controller.dart';
import 'package:gyj_jardines_grupo5/views/home_shell.dart';
import 'package:gyj_jardines_grupo5/views/pages/hours_page.dart';
import 'package:gyj_jardines_grupo5/views/pages/machines_page.dart';

class Fixture extends GyjController {
  Fixture(String role) {
    currentUser = {'id': 'owner', 'role': role, 'name': 'Prueba'};
  }

  @override
  List<Map<String, dynamic>> rows(String table) => switch (table) {
    'works' => [
      {'id': 'w1', 'name': 'Parque Central', 'code': 'OB-011', 'engineerId': 'owner', 'status': 'En ejecución'},
      {'id': 'w2', 'name': 'Vivero', 'code': 'OB-012', 'engineerId': 'other', 'status': 'Programada'},
      {'id': 'w3', 'name': 'Obra cerrada', 'code': 'OB-013', 'status': 'Finalizada'},
    ],
    'machines' => [
      {'id': 'm1', 'name': 'Cortacésped', 'code': 'MQ-N001', 'workId': 'w1', 'status': 'Operativa', 'hours': 13.99},
    ],
    'hours' => [
      {'id': 'h1', 'workId': 'w3', 'workAtRegistration': 'OB-013 · Obra cerrada', 'machineId': 'm1', 'date': '2026-11-30', 'recordedBy': 'Rosa', 'value': 3.99},
      {'id': 'h2', 'machineId': 'm1', 'date': '2026-11-30', 'recordedBy': 'Luis', 'value': 5},
      {'id': 'h3', 'machineId': 'm1', 'date': '2026-11-29', 'recordedBy': 'Luis', 'value': 5},
    ],
    _ => [],
  };
}

void main() {
  testWidgets('Historial por día conserva autores y centésimas', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = Fixture('Operador');
    await tester.pumpWidget(MaterialApp(home: HoursPage(store: store)));
    expect(find.textContaining('8.99 de 9 h registradas'), findsOneWidget);
    expect(find.textContaining('0.01 h disponibles'), findsOneWidget);
    expect(find.text('Rosa'), findsOneWidget);
    expect(find.text('Obra: OB-013 · Obra cerrada'), findsOneWidget);
    expect(find.text('Luis'), findsNWidgets(2));
  });

  testWidgets('El ingeniero gestiona obras activas aunque pertenezcan a otro responsable', (tester) async {
    final store = Fixture('Ingeniero');
    await tester.pumpWidget(MaterialApp(home: MachinesPage(store: store, workId: 'w1')));
    expect(find.text('Asignar operario'), findsOneWidget);
    await tester.pumpWidget(MaterialApp(home: MachinesPage(store: store, workId: 'w2')));
    expect(find.text('Asignar operario'), findsOneWidget);
    await tester.pumpWidget(MaterialApp(home: MachinesPage(store: store, workId: 'w3')));
    expect(find.text('Asignar operario'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Asignar existente'), findsNothing);
    expect(find.text('Nueva máquina'), findsNothing);
    expect(find.text('Historial de horas de la obra'), findsOneWidget);
    expect(find.text('3.99 h registradas'), findsOneWidget);
  });

  testWidgets('El operario ve su jornada y el menú de horas', (tester) async {
    final store = Fixture('Operador');
    await tester.pumpWidget(MaterialApp(home: HomeShell(
      store: store, userName: 'Prueba', userRole: 'Operador',
      onLogout: () async {}, onThemeChanged: () {},
    )));
    expect(find.text('Mi jornada'), findsOneWidget);
    expect(find.text('Horas'), findsOneWidget);
    expect(find.text('Gestión'), findsNothing);
    await tester.tap(find.text('Más'));
    await tester.pumpAndSettle();
    expect(find.text('Mantenimiento'), findsNothing);
    expect(find.text('Repuestos'), findsNothing);
    expect(find.text('Paradas de máquina'), findsOneWidget);
  });
}
