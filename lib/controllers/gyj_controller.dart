import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/api_exception.dart';
import '../models/app_configuration.dart';
import '../services/gyj_api.dart';

class GyjController extends ChangeNotifier {
  GyjController({String? apiUrl}) : _api = GyjApi(apiUrl ?? configuredApiUrl);

  static const _modules = [
    'works',
    'machines',
    'hours',
    'maintenance',
    'downtimes',
    'partUses',
    'requests',
    'workflowRequests',
    'settings',
  ];
  final GyjApi _api;
  final Map<String, List<Map<String, dynamic>>> _tables = {
    for (final name in [
      ..._modules,
      'users',
      'assignments',
      'engineers',
      'operators',
    ])
      name: [],
  };

  Map<String, dynamic>? currentUser;
  String? connectionError;
  String? get role => currentUser?['role']?.toString();
  bool get canManageUsers => role == 'Administrador';
  bool get canEditCatalog => canManageUsers || role == 'Ingeniero';
  bool canManageWork(Map<String, dynamic> work) =>
      canEditCatalog && work['status'] != 'Finalizada';

  bool canDeleteWork(Map<String, dynamic> work) =>
      canManageWork(work) && (canManageUsers ||
        (work['engineerId'] != null &&
          work['engineerId'].toString() == currentUser?['id']?.toString()));

  bool isAssignableWork(Map<String, dynamic>? work) =>
      work?['status'] == 'En ejecución' || work?['status'] == 'Programada';

  bool canAssignWork(Map<String, dynamic>? work) =>
      canEditCatalog && isAssignableWork(work);

  bool get isOperator => role == 'Operador';

  bool canOpenModule(String module) => switch (module) {
    'works' || 'machines' || 'hours' || 'downtimes' => currentUser != null,
    'maintenance' || 'parts' => canEditCatalog,
    'admin' => canManageUsers,
    'workflowRequests' => currentUser != null,
    _ => false,
  };

  bool get canApprovePurchases => canEditCatalog;

  int get maintenanceThreshold =>
      int.tryParse(
        rows('settings').firstOrNull?['maintenanceThreshold'].toString() ?? '',
      ) ??
      250;

  bool needsMaintenance(Map<String, dynamic> machine) =>
      (num.tryParse(machine['hours'].toString()) ?? 0) >= maintenanceThreshold;

  List<Map<String, dynamic>> rows(String table) =>
      List.of(_tables[table] ?? const []);

  Future<void> initialize() async {
    final preferences = SharedPreferencesAsync();
    final token = await preferences.getString('gyj_jardines_access_token');
    if (token == null || token.isEmpty) {
      await _api.request('GET', '/health', authenticated: false);
      return;
    }
    _api.token = token;
    await refresh();
  }

  Future<void> signIn(String username, String password) async {
    final response = await _api.request(
      'POST',
      '/auth/login',
      authenticated: false,
      body: {'username': username.trim(), 'password': password},
    );
    await _acceptSession(response);
    await SharedPreferencesAsync().setString(
      'gyj_jardines_access_token',
      _api.token!,
    );
    connectionError = null;
    notifyListeners();
  }

  Future<void> _acceptSession(Map<String, dynamic> response) async {
    final token = response['token'];
    if (token is! String || token.isEmpty) {
      throw const GyjApiException('El servidor no devolvió una sesión válida.');
    }
    _api.token = token;
    final user = Map<String, dynamic>.from(response['user'] as Map);
    try {
      await _refreshAll(user['role']?.toString());
      currentUser = user;
    } catch (_) {
      if (_api.token == token) {
        try {
          await _api.request('POST', '/auth/logout');
        } on GyjApiException {
          // Si la red se interrumpe, la sesión tiene vencimiento en el servidor.
        }
        await _forgetSession();
      }
      rethrow;
    }
  }

  Future<void> signOut() async {
    if (_api.token != null) {
      try {
        await _request('POST', '/auth/logout');
      } on GyjApiException catch (error) {
        if (error.statusCode != 401) rethrow;
      }
    }
    await _forgetSession();
  }

  Future<void> _forgetSession() async {
    _machineRefresh++;
    _api.token = null;
    currentUser = null;
    for (final list in _tables.values) {
      list.clear();
    }
    notifyListeners();
    await SharedPreferencesAsync().remove('gyj_jardines_access_token');
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    try {
      return await _api.request(method, path, body: body);
    } on GyjApiException catch (error) {
      if (error.statusCode == 401) await _forgetSession();
      rethrow;
    }
  }

  Future<void> _refreshAll(String? role) async {
    final includeUsers = role == 'Administrador';
    final includeEngineers = includeUsers || role == 'Ingeniero';
    final tables = [
      ..._modules.where(
        (table) =>
            includeEngineers ||
            !['maintenance', 'partUses', 'requests'].contains(table),
      ),
      if (includeUsers) 'users',
      if (includeEngineers) ...['engineers', 'assignments', 'operators'],
    ];
    final data = await Future.wait(tables.map(_loadTable));
    for (var i = 0; i < tables.length; i++) {
      _tables[tables[i]] = data[i];
    }
    if (!includeEngineers) {
      for (final table in ['engineers', 'assignments', 'operators']) {
        _tables[table] = [];
      }
    }
    if (!includeUsers) _tables['users'] = [];
  }

  Future<List<Map<String, dynamic>>> _loadTable(String table) async {
    final response = await _request('GET', '/$table');
    return (response['data'] as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  Future<void> createWorkflowRequest(Map<String, dynamic> body) async {
    await _request('POST', '/workflowRequests', body: body);
    _tables['workflowRequests'] = await _loadTable('workflowRequests');
    notifyListeners();
  }

  Future<void> reviewWorkflowRequest(
    String id, {
    required String status,
    required String response,
  }) async {
    await _request(
      'PATCH',
      '/workflowRequests/${Uri.encodeComponent(id)}',
      body: {'status': status, 'response': response},
    );
    _tables['workflowRequests'] = await _loadTable('workflowRequests');
    _tables['machines'] = await _loadTable('machines');
    notifyListeners();
  }

  Future<void> checkoutWorkflowRequest(String id) async {
    await _request(
      'POST',
      '/workflowRequests/${Uri.encodeComponent(id)}/checkout',
      body: const {},
    );
    _tables['workflowRequests'] = await _loadTable('workflowRequests');
    notifyListeners();
  }

  Future<void> returnWorkflowRequest(String id) async {
    await _request(
      'POST',
      '/workflowRequests/${Uri.encodeComponent(id)}/return',
      body: const {},
    );
    _tables['workflowRequests'] = await _loadTable('workflowRequests');
    notifyListeners();
  }

  Future<void> deleteWorkflowRequest(String id) async {
    await _request('DELETE', '/workflowRequests/${Uri.encodeComponent(id)}');
    _tables['workflowRequests'] = await _loadTable('workflowRequests');
    notifyListeners();
  }

  int get pendingWorkflowRequests => rows('workflowRequests')
      .where((row) => row['status'] == 'pending')
      .length;

  Future<List<Map<String, dynamic>>> loadAudit() => _loadTable('audit');

  Future<void> refresh() async {
    final response = await _request('GET', '/auth/me');
    final user = Map<String, dynamic>.from(response['user'] as Map);
    await _refreshAll(user['role']?.toString());
    currentUser = user;
    notifyListeners();
  }

  Future<void> add(String table, Map<String, dynamic> row) async {
    final response = await _request('POST', '/$table', body: row);
    _tables[table]!.insert(
      0,
      Map<String, dynamic>.from(response['data'] as Map),
    );
    await _refreshMachinesAfter(table);
    if (table == 'users') await _refreshAssignableUsers();
    notifyListeners();
  }

  Future<void> update(
    String table,
    String id,
    Map<String, dynamic> changes,
  ) async {
    final response = await _request(
      'PATCH',
      '/$table/${Uri.encodeComponent(id)}',
      body: changes,
    );
    final updated = Map<String, dynamic>.from(response['data'] as Map);
    final records = _tables[table]!;
    final index = records.indexWhere((row) => row['id'] == id);
    if (index >= 0) {
      records[index] = updated;
    } else {
      records.insert(0, updated);
    }
    if (table == 'users' && id == currentUser?['id']) currentUser = updated;
    await _refreshMachinesAfter(table);
    if (table == 'users' && canEditCatalog) await _refreshAssignableUsers();
    if (table == 'requests' && updated['status'] == 'Comprado') {
      _tables['partUses'] = await _loadTable('partUses');
    }
    notifyListeners();
  }

  Future<void> remove(String table, String id) async {
    await _request('DELETE', '/$table/${Uri.encodeComponent(id)}');
    _tables[table]!.removeWhere((row) => row['id'] == id);
    if (table == 'works') {
      _tables['assignments']!.removeWhere(
        (row) => row['workId']?.toString() == id,
      );
    }
    await _refreshMachinesAfter(table);
    notifyListeners();
  }

  Future<void> _refreshAssignableUsers() async {
    final people = await Future.wait([
      _loadTable('engineers'),
      _loadTable('operators'),
    ]);
    _tables['engineers'] = people[0];
    _tables['operators'] = people[1];
  }

  String operatorName(Object? id) =>
      (_findById('operators', id?.toString()) ??
              _findById('users', id?.toString()))?['name']
          ?.toString() ??
      'Operario inactivo';

  int _machineRefresh = 0;

  Future<void> _refreshMachinesAfter(String table) async {
    if (!['hours', 'downtimes', 'maintenance', 'works'].contains(table)) return;
    notifyListeners();
    final request = ++_machineRefresh;
    try {
      final affected = ['machines', if (table == 'works' || table == 'maintenance') 'downtimes'];
      final records = await Future.wait(affected.map(_loadTable));
      if (request != _machineRefresh) return;
      for (var i = 0; i < affected.length; i++) {
        _tables[affected[i]] = records[i];
      }
      connectionError = null;
    } on GyjApiException catch (error) {
      // La operación ya se guardó. La próxima actualización vuelve a consultar las máquinas.
      connectionError = error.message;
    }
  }

  Map<String, dynamic>? machineById(String? id) => _findById('machines', id);
  Map<String, dynamic>? workById(String? id) => _findById('works', id);

  Map<String, dynamic>? _findById(String table, String? id) {
    if (id == null) return null;
    for (final record in rows(table)) {
      if (record['id'] == id) return record;
    }
    return null;
  }

  String machineName(String? id) {
    final machine = machineById(id);
    return machine == null
        ? 'Máquina sin asignar'
        : '${machine['code']} · ${machine['name']}';
  }

  String hoursWorkName(Map<String, dynamic> entry) =>
      entry['workAtRegistration']?.toString() ??
      (workById(entry['workId']?.toString()) != null
          ? workName(entry['workId'].toString())
          : 'Obra sin información histórica');

  String hoursMachineName(Map<String, dynamic> entry) =>
      entry['machineLabel']?.toString() ??
      machineName(entry['machineId']?.toString());

  String workName(String? id) {
    final work = workById(id);
    return work == null
        ? 'Sin obra asignada'
        : '${work['code']} · ${work['name']}';
  }

  @override
  void dispose() {
    _api.dispose();
    super.dispose();
  }
}
