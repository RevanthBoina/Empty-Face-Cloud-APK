import 'package:sqflite/sqflite.dart';

import '../../core/security/secret_store.dart';
import '../../features/providers/provider_configuration.dart';
import '../database/app_database.dart';

class ProviderConfigurationRepository {
  ProviderConfigurationRepository(this._database, this._secrets);

  final AppDatabase _database;
  final SecretStore _secrets;
  Database get _db => _database.instance;

  Future<ProviderConfiguration?> active() async {
    final rows = await _db.query(
      'provider_configurations',
      where: 'is_active = 1 AND capability_state = ?',
      whereArgs: ['verified'],
      limit: 1,
    );
    return rows.isEmpty ? null : ProviderConfiguration.fromRow(rows.first);
  }

  Future<String?> secretFor(ProviderConfiguration configuration) =>
      _secrets.read(configuration.secretReference);

  Future<void> saveVerified({
    required String providerId,
    required String displayName,
    required String baseUrl,
    required String modelId,
    required String apiKey,
  }) async {
    final priorRows = await _db.query(
      'provider_configurations',
      where: 'provider_id = ?',
      whereArgs: [providerId],
    );
    final oldReferences = priorRows
        .map((row) => row['secret_reference'])
        .whereType<String>()
        .toSet();
    final testedAt = DateTime.now();
    final secretReference = '$providerId.${testedAt.microsecondsSinceEpoch}';
    await _secrets.write(secretReference, apiKey);

    try {
      await _db.transaction((txn) async {
        await txn.update('provider_configurations', {'is_active': 0});
        await txn.insert(
          'provider_configurations',
          {
            'provider_id': providerId,
            'display_name': displayName,
            'base_url': baseUrl,
            'model_id': modelId,
            'is_active': 1,
            'capability_state': 'verified',
            'capability_tested_at': testedAt.millisecondsSinceEpoch,
            'secret_reference': secretReference,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      });
    } catch (_) {
      await _secrets.delete(secretReference);
      rethrow;
    }

    for (final reference in oldReferences) {
      if (reference != secretReference) await _secrets.delete(reference);
    }
  }

  Future<void> disconnect() async {
    final rows = await _db.query('provider_configurations');
    await _db.delete('provider_configurations');
    for (final row in rows) {
      final reference = row['secret_reference'];
      if (reference is String) await _secrets.delete(reference);
    }
  }
}
