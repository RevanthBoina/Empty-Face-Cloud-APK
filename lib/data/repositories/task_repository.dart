import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';

enum TaskResourceClass { gpu, tpu, cpu }

enum LocalTaskStatus {
  queued,
  submitting,
  submitted,
  running,
  succeeded,
  failed,
  cancelRequested,
  cancelled,
  interrupted,
  quotaExhausted,
  providerUnavailable,
  outputAvailable,
  downloading,
  saved,
}

class TaskRecord {
  const TaskRecord({
    required this.id,
    required this.conversationId,
    required this.mode,
    required this.resourceClass,
    required this.status,
    required this.promptOriginal,
    required this.createdAt,
    required this.updatedAt,
    this.providerId,
    this.computeProfile,
    this.providerTaskId,
    this.errorSummary,
  });

  final String id;
  final String conversationId;
  final String mode;
  final TaskResourceClass resourceClass;
  final LocalTaskStatus status;
  final String promptOriginal;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? providerId;
  final String? computeProfile;
  final String? providerTaskId;
  final String? errorSummary;

  factory TaskRecord.fromRow(Map<String, Object?> row) => TaskRecord(
        id: row['id']! as String,
        conversationId: row['conversation_id']! as String,
        mode: row['mode']! as String,
        resourceClass: TaskResourceClass.values.byName(
          row['resource_class']! as String,
        ),
        status: _statusFromStorage(row['status']! as String),
        promptOriginal: row['prompt_original']! as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
        providerId: row['provider_id'] as String?,
        computeProfile: row['compute_profile'] as String?,
        providerTaskId: row['provider_task_id'] as String?,
        errorSummary: row['error_summary'] as String?,
      );
}

LocalTaskStatus _statusFromStorage(String value) => switch (value) {
      'queued' => LocalTaskStatus.queued,
      'submitting' => LocalTaskStatus.submitting,
      'submitted' => LocalTaskStatus.submitted,
      'running' => LocalTaskStatus.running,
      'succeeded' => LocalTaskStatus.succeeded,
      'failed' => LocalTaskStatus.failed,
      'cancel_requested' => LocalTaskStatus.cancelRequested,
      'cancelled' => LocalTaskStatus.cancelled,
      'interrupted' => LocalTaskStatus.interrupted,
      'quota_exhausted' => LocalTaskStatus.quotaExhausted,
      'provider_unavailable' => LocalTaskStatus.providerUnavailable,
      'output_available' => LocalTaskStatus.outputAvailable,
      'downloading' => LocalTaskStatus.downloading,
      'saved' => LocalTaskStatus.saved,
      _ => throw FormatException('Unknown task status: $value'),
    };

String _statusToStorage(LocalTaskStatus status) => switch (status) {
      LocalTaskStatus.cancelRequested => 'cancel_requested',
      LocalTaskStatus.quotaExhausted => 'quota_exhausted',
      LocalTaskStatus.providerUnavailable => 'provider_unavailable',
      _ => status.name,
    };

class TaskRepository {
  TaskRepository(this._database);

  final AppDatabase _database;
  Database get _db => _database.instance;

  /// Persists the task and its queue entry before a provider is contacted.
  Future<TaskRecord> enqueue({
    required String conversationId,
    required String mode,
    required TaskResourceClass resourceClass,
    required String prompt,
    String? providerId,
    String? computeProfile,
  }) async {
    final trimmedPrompt = prompt.trim();
    if (trimmedPrompt.isEmpty) throw ArgumentError.value(prompt, 'prompt');
    if (!{'image', 'video', 'training', 'notebook'}.contains(mode)) {
      throw ArgumentError.value(mode, 'mode');
    }

    final now = DateTime.now();
    final taskId = _newId();
    final row = <String, Object?>{
      'id': taskId,
      'conversation_id': conversationId,
      'mode': mode,
      'provider_id': providerId,
      'compute_profile': computeProfile,
      'status': 'queued',
      'created_at': now.millisecondsSinceEpoch,
      'updated_at': now.millisecondsSinceEpoch,
      'prompt_original': trimmedPrompt,
    };

    await _db.transaction((txn) async {
      final conversation = await txn.query(
        'conversations',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [conversationId],
        limit: 1,
      );
      if (conversation.isEmpty) {
        throw StateError('Conversation no longer exists.');
      }
      final nextOrder = Sqflite.firstIntValue(await txn.rawQuery(
            'SELECT COALESCE(MAX(priority_order), -1) + 1 FROM queue_entries',
          )) ??
          0;
      await txn.insert('tasks', row, conflictAlgorithm: ConflictAlgorithm.abort);
      await txn.insert('queue_entries', {
        'id': _newId(),
        'task_id': taskId,
        'resource_class': resourceClass.name,
        'priority_order': nextOrder,
        'created_at': now.millisecondsSinceEpoch,
        'state': 'queued',
      }, conflictAlgorithm: ConflictAlgorithm.abort);
      await txn.update(
        'conversations',
        {'updated_at': now.millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [conversationId],
      );
    });
    return TaskRecord.fromRow({
      ...row,
      'resource_class': resourceClass.name,
    });
  }

  Future<List<TaskRecord>> queued() async {
    final rows = await _db.rawQuery('''
      SELECT t.*, q.resource_class
      FROM tasks t
      JOIN queue_entries q ON q.task_id = t.id
      WHERE q.state = 'queued' AND t.status = 'queued'
      ORDER BY q.priority_order ASC, q.created_at ASC
    ''');
    return rows.map(TaskRecord.fromRow).toList(growable: false);
  }

  /// Local admission ceiling only; the provider may impose a lower limit.
  int capacityFor(TaskResourceClass resourceClass) => switch (resourceClass) {
        TaskResourceClass.gpu => 2,
        TaskResourceClass.tpu => 1,
        TaskResourceClass.cpu => 5,
      };

  Future<int> activeCount(TaskResourceClass resourceClass) async {
    final rows = await _db.rawQuery('''
      SELECT COUNT(*) AS active_count
      FROM queue_entries
      WHERE resource_class = ? AND state = 'active'
    ''', [resourceClass.name]);
    return Sqflite.firstIntValue(rows) ?? 0;
  }

  Future<bool> hasCapacity(TaskResourceClass resourceClass) async =>
      await activeCount(resourceClass) < capacityFor(resourceClass);

  /// Moves a queued item ahead of other queued work without changing its state.
  Future<void> runNext(String taskId) async {
    await _db.transaction((txn) async {
      final rows = await txn.query(
        'queue_entries',
        columns: ['id', 'state'],
        where: 'task_id = ?',
        whereArgs: [taskId],
        limit: 1,
      );
      if (rows.isEmpty || rows.first['state'] != 'queued') {
        throw StateError('Only queued tasks can be moved to the front.');
      }
      final minOrder = Sqflite.firstIntValue(await txn.rawQuery(
            "SELECT COALESCE(MIN(priority_order), 0) - 1 FROM queue_entries WHERE state = 'queued'",
          )) ??
          -1;
      await txn.update(
        'queue_entries',
        {'priority_order': minOrder},
        where: 'task_id = ? AND state = ?',
        whereArgs: [taskId, 'queued'],
      );
    });
  }

  /// Removes a queued task only; active work is never reported as cancelled.
  Future<void> removeQueued(String taskId) async {
    await _db.transaction((txn) async {
      final rows = await txn.query(
        'queue_entries',
        columns: ['state'],
        where: 'task_id = ?',
        whereArgs: [taskId],
        limit: 1,
      );
      if (rows.isEmpty || rows.first['state'] != 'queued') {
        throw StateError('Only queued tasks can be removed.');
      }
      await txn.delete('tasks', where: 'id = ?', whereArgs: [taskId]);
    });
  }

  Future<void> updateStatus(
    String taskId,
    LocalTaskStatus status, {
    String? providerTaskId,
    String? errorSummary,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      final values = <String, Object?>{
        'status': _statusToStorage(status),
        'updated_at': now,
        if (providerTaskId != null) 'provider_task_id': providerTaskId,
        if (errorSummary != null) 'error_summary': errorSummary,
        if (status == LocalTaskStatus.submitted) 'submitted_at': now,
        if (status == LocalTaskStatus.running) 'started_at': now,
        if ({
          LocalTaskStatus.succeeded,
          LocalTaskStatus.failed,
          LocalTaskStatus.cancelled,
          LocalTaskStatus.interrupted,
          LocalTaskStatus.quotaExhausted,
          LocalTaskStatus.providerUnavailable,
        }.contains(status))
          'finished_at': now,
      };
      final updated = await txn.update(
        'tasks',
        values,
        where: 'id = ?',
        whereArgs: [taskId],
      );
      if (updated == 0) throw StateError('Task no longer exists.');
      await txn.update(
        'queue_entries',
        {'state': _queueStateFor(status)},
        where: 'task_id = ?',
        whereArgs: [taskId],
      );
    });
  }

  String _queueStateFor(LocalTaskStatus status) => switch (status) {
        LocalTaskStatus.queued => 'queued',
        LocalTaskStatus.submitting ||
        LocalTaskStatus.submitted ||
        LocalTaskStatus.running ||
        LocalTaskStatus.cancelRequested => 'active',
        _ => 'finished',
      };

  static int _idCounter = 0;
  String _newId() => '${DateTime.now().microsecondsSinceEpoch}-${_idCounter++}';
}
