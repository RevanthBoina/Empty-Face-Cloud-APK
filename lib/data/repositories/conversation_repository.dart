import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';

class ConversationRecord {
  const ConversationRecord({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory ConversationRecord.fromRow(Map<String, Object?> row) =>
      ConversationRecord(
        id: row['id']! as String,
        title: row['title']! as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
      );
}

class MessageRecord {
  const MessageRecord({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    required this.createdAt,
    required this.completionState,
  });

  final String id;
  final String conversationId;
  final String role;
  final String content;
  final DateTime createdAt;
  final String completionState;

  factory MessageRecord.fromRow(Map<String, Object?> row) => MessageRecord(
        id: row['id']! as String,
        conversationId: row['conversation_id']! as String,
        role: row['role']! as String,
        content: row['content']! as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
        completionState: row['completion_state']! as String,
      );
}

class ConversationRepository {
  ConversationRepository(this._database);
  final AppDatabase _database;
  Database get _db => _database.instance;

  Future<List<ConversationRecord>> list() async {
    final rows = await _db.query(
      'conversations',
      where: 'is_archived = 0',
      orderBy: 'updated_at DESC',
    );
    return rows.map(ConversationRecord.fromRow).toList(growable: false);
  }

  Future<ConversationRecord> create({String title = 'New chat'}) async {
    final now = DateTime.now();
    final row = {
      'id': _newId(),
      'title': title,
      'created_at': now.millisecondsSinceEpoch,
      'updated_at': now.millisecondsSinceEpoch,
      'is_archived': 0,
    };
    await _db.insert('conversations', row, conflictAlgorithm: ConflictAlgorithm.abort);
    return ConversationRecord.fromRow(row);
  }

  Future<List<MessageRecord>> messages(String conversationId) async {
    final rows = await _db.query(
      'messages',
      where: 'conversation_id = ?',
      whereArgs: [conversationId],
      orderBy: 'created_at ASC',
    );
    return rows.map(MessageRecord.fromRow).toList(growable: false);
  }

  Future<MessageRecord> addUserMessage({
    required String conversationId,
    required String content,
  }) async {
    final now = DateTime.now();
    final id = _newId();
    await _db.transaction((txn) async {
      final conversation = await txn.query(
        'conversations', where: 'id = ?', whereArgs: [conversationId], limit: 1,
      );
      if (conversation.isEmpty) throw StateError('Conversation no longer exists.');
      final isFirstMessage = Sqflite.firstIntValue(await txn.rawQuery(
            'SELECT COUNT(*) FROM messages WHERE conversation_id = ?', [conversationId],
          )) == 0;
      await txn.insert('messages', {
        'id': id,
        'conversation_id': conversationId,
        'role': 'user',
        'content': content,
        'created_at': now.millisecondsSinceEpoch,
        'completion_state': 'complete',
      });
      await txn.update('conversations', {
        'title': isFirstMessage ? _titleFrom(content) : conversation.first['title'],
        'updated_at': now.millisecondsSinceEpoch,
      }, where: 'id = ?', whereArgs: [conversationId]);
    });
    return MessageRecord(
      id: id,
      conversationId: conversationId,
      role: 'user',
      content: content,
      createdAt: now,
      completionState: 'complete',
    );
  }

  Future<MessageRecord> createAssistantMessage(String conversationId) async {
    final now = DateTime.now();
    final row = {
      'id': _newId(),
      'conversation_id': conversationId,
      'role': 'assistant',
      'content': '',
      'created_at': now.millisecondsSinceEpoch,
      'completion_state': 'streaming',
    };
    await _db.insert('messages', row, conflictAlgorithm: ConflictAlgorithm.abort);
    await _db.update('conversations', {'updated_at': now.millisecondsSinceEpoch},
        where: 'id = ?', whereArgs: [conversationId]);
    return MessageRecord.fromRow(row);
  }

  Future<MessageRecord> updateAssistantMessage({
    required String messageId,
    required String content,
    required String completionState,
  }) async {
    final rows = await _db.query('messages',
        where: 'id = ? AND role = ?', whereArgs: [messageId, 'assistant'], limit: 1);
    if (rows.isEmpty) throw StateError('Assistant message no longer exists.');
    await _db.update(
      'messages',
      {'content': content, 'completion_state': completionState},
      where: 'id = ?',
      whereArgs: [messageId],
    );
    return MessageRecord.fromRow({...rows.first, 'content': content, 'completion_state': completionState});
  }

  String _titleFrom(String prompt) {
    final normalized = prompt.replaceAll(RegExp(r'\s+'), ' ').trim();
    return normalized.length <= 42 ? normalized : '${normalized.substring(0, 39)}…';
  }

  String _newId() => '${DateTime.now().microsecondsSinceEpoch}-${_counter++}';
  static int _counter = 0;
}
