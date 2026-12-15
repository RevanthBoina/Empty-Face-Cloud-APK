import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/security/secret_store.dart';
import '../data/database/app_database.dart';
import '../data/repositories/conversation_repository.dart';
import '../data/repositories/provider_configuration_repository.dart';
import '../data/repositories/task_repository.dart';
import '../features/chat/chat_service.dart';
import '../features/providers/chat_provider_adapter.dart';
import 'settings/app_settings.dart';

class AppDependencies {
  const AppDependencies({
    required this.database,
    required this.conversations,
    required this.settings,
    required this.secrets,
    required this.providerConfigurations,
    required this.tasks,
    required this.chat,
  });

  final AppDatabase database;
  final ConversationRepository conversations;
  final AppSettings settings;
  final SecretStore secrets;
  final ProviderConfigurationRepository providerConfigurations;
  final TaskRepository tasks;
  final ChatService chat;
}

abstract final class AppBootstrap {
  static Future<AppDependencies> create() async {
    final database = AppDatabase();
    await database.open();
    final preferences = await SharedPreferences.getInstance();

    final secrets = SecretStore(const FlutterSecureStorage());
    final conversations = ConversationRepository(database);
    final providerConfigurations =
        ProviderConfigurationRepository(database, secrets);
    final tasks = TaskRepository(database);
    final registry = ProviderRegistry([OpenAiCompatibleChatAdapter()]);

    return AppDependencies(
      database: database,
      conversations: conversations,
      settings: AppSettings(preferences),
      secrets: secrets,
      providerConfigurations: providerConfigurations,
      tasks: tasks,
      chat: ChatService(
        conversations: conversations,
        providers: providerConfigurations,
        registry: registry,
      ),
    );
  }
}
