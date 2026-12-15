import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  Database? _database;

  Database get instance {
    final value = _database;
    if (value == null) throw StateError('Database has not been opened.');
    return value;
  }

  Future<void> open() async {
    if (_database != null) return;
    final root = await getDatabasesPath();
    _database = await openDatabase(
      p.join(root, 'empty_face.db'),
      version: 3,
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await _createV1(db);
        await _createV2(db);
        await _createV3(db);
      },
      onUpgrade: (db, oldVersion, newVersion) =>
          _runMigrations(db, oldVersion, newVersion),
    );
  }

  Future<void> _runMigrations(Database db, int oldVersion, int newVersion) async {
    for (var version = oldVersion + 1; version <= newVersion; version++) {
      switch (version) {
        case 1:
          await _createV1(db);
        case 2:
          await _createV2(db);
        case 3:
          await _createV3(db);
      }
    }
  }

  Future<void> _createV1(Database db) async {
    final batch = db.batch();
    batch.execute('''CREATE TABLE conversations (
          id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          is_archived INTEGER NOT NULL DEFAULT 0
        )''');
    batch.execute('''CREATE TABLE messages (
          id TEXT PRIMARY KEY,
          conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
          role TEXT NOT NULL CHECK(role IN ('user','assistant','system')),
          content TEXT NOT NULL,
          created_at INTEGER NOT NULL,
          attachments_json TEXT NOT NULL DEFAULT '[]',
          completion_state TEXT NOT NULL DEFAULT 'complete',
          task_id TEXT REFERENCES tasks(id) ON DELETE SET NULL
        )''');
    batch.execute('''CREATE INDEX messages_by_conversation
          ON messages(conversation_id, created_at)''');
    batch.execute('''CREATE TABLE tasks (
          id TEXT PRIMARY KEY,
          conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
          source_message_id TEXT REFERENCES messages(id) ON DELETE SET NULL,
          mode TEXT NOT NULL,
          provider_id TEXT,
          model_preset_id TEXT,
          compute_profile TEXT,
          status TEXT NOT NULL,
          provider_task_id TEXT,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          submitted_at INTEGER,
          started_at INTEGER,
          finished_at INTEGER,
          cancel_requested_at INTEGER,
          prompt_original TEXT NOT NULL,
          prompt_enhanced TEXT,
          output_references TEXT,
          error_summary TEXT
        )''');
    batch.execute('''CREATE TABLE queue_entries (
          id TEXT PRIMARY KEY,
          task_id TEXT NOT NULL UNIQUE REFERENCES tasks(id) ON DELETE CASCADE,
          resource_class TEXT NOT NULL,
          priority_order INTEGER NOT NULL,
          created_at INTEGER NOT NULL,
          state TEXT NOT NULL
        )''');
    batch.execute('''CREATE TABLE library_items (
          id TEXT PRIMARY KEY,
          task_id TEXT REFERENCES tasks(id) ON DELETE SET NULL,
          conversation_id TEXT REFERENCES conversations(id) ON DELETE SET NULL,
          local_path TEXT NOT NULL,
          mime_type TEXT NOT NULL,
          file_size INTEGER,
          checksum TEXT,
          created_at INTEGER NOT NULL,
          preview_path TEXT
        )''');
    batch.execute('''CREATE TABLE provider_configurations (
          provider_id TEXT PRIMARY KEY,
          display_name TEXT NOT NULL,
          base_url TEXT,
          account_id TEXT,
          is_active INTEGER NOT NULL DEFAULT 0,
          capability_state TEXT NOT NULL DEFAULT 'untested',
          capability_tested_at INTEGER,
          fallback_order INTEGER,
          secret_reference TEXT
        )''');
    await batch.commit(noResult: true);
  }

  Future<void> _createV2(Database db) async {
    await db.execute('''CREATE UNIQUE INDEX one_active_provider
      ON provider_configurations(is_active) WHERE is_active = 1''');
  }

  Future<void> _createV3(Database db) => db.execute(
        "ALTER TABLE provider_configurations ADD COLUMN model_id TEXT NOT NULL DEFAULT ''",
      );

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }
}
