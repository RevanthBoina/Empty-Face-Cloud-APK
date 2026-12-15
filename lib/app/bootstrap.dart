import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/security/secret_store.dart';
import '../data/database/app_database.dart';
import '../data/repositories/conversation_repository.dart';
import 'settings/app_settings.dart';

class AppDependencies {
  const AppDependencies({
    required this.database,
    required this.conversations,
    required this.settings,
    required this.secrets,
  });

  final AppDatabase database;
  final ConversationRepository conversations;
  final AppSettings settings;
  final SecretStore secrets;
}

abstract final class AppBootstrap {
  static Future<AppDependencies> create() async {
    final database = AppDatabase();
    await database.open();
    final preferences = await SharedPreferences.getInstance();

    return AppDependencies(
      database: database,
      conversations: ConversationRepository(database),
      settings: AppSettings(preferences),
      secrets: SecretStore(const FlutterSecureStorage()),
    );
  }
}
