import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:empty_face/app/bootstrap.dart';
import 'package:empty_face/app/settings/app_settings.dart';
import 'package:empty_face/app/theme/app_theme.dart';
import 'package:empty_face/core/security/secret_store.dart';
import 'package:empty_face/data/database/app_database.dart';
import 'package:empty_face/data/repositories/conversation_repository.dart';
import 'package:empty_face/data/repositories/provider_configuration_repository.dart';
import 'package:empty_face/data/repositories/task_repository.dart';
import 'package:empty_face/features/chat/chat_service.dart';
import 'package:empty_face/features/library/library_screen.dart';
import 'package:empty_face/features/onboarding/introduction_screen.dart';
import 'package:empty_face/features/profile/profile_screen.dart';
import 'package:empty_face/features/providers/chat_provider_adapter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AppSettings persists theme mode and introduction completion', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(prefs);

    expect(settings.themeMode, ThemeMode.light);
    expect(settings.hasCompletedIntroduction, isFalse);

    await settings.setThemeMode(ThemeMode.dark);
    await settings.completeIntroduction();

    expect(settings.themeMode, ThemeMode.dark);
    expect(settings.hasCompletedIntroduction, isTrue);

    final reloaded = AppSettings(prefs);
    expect(reloaded.themeMode, ThemeMode.dark);
    expect(reloaded.hasCompletedIntroduction, isTrue);
  });

  test('OpenAiCompatibleChatAdapter validates HTTPS base URLs', () {
    final valid = OpenAiCompatibleChatAdapter.validateBaseUrl(
      'https://api.example.com/v1',
    );
    expect(valid.host, 'api.example.com');

    expect(
      () => OpenAiCompatibleChatAdapter.validateBaseUrl('http://api.example.com/v1'),
      throwsA(isA<ChatProviderException>()),
    );
    expect(
      () => OpenAiCompatibleChatAdapter.validateBaseUrl('https://api.example.com/v1?x=1'),
      throwsA(isA<ChatProviderException>()),
    );
  });

  testWidgets('IntroductionScreen marks onboarding complete on Continue', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(prefs);
    final db = AppDatabase();
    const secrets = SecretStore(FlutterSecureStorage());
    final conversations = ConversationRepository(db);
    final providers = ProviderConfigurationRepository(db, secrets);
    final deps = AppDependencies(
      database: db,
      conversations: conversations,
      settings: settings,
      secrets: secrets,
      providerConfigurations: providers,
      tasks: TaskRepository(db),
      chat: ChatService(
        conversations: conversations,
        providers: providers,
        registry: ProviderRegistry([OpenAiCompatibleChatAdapter()]),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: IntroductionScreen(dependencies: deps),
      ),
    );

    expect(find.text('Your AI workspace'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(settings.hasCompletedIntroduction, isTrue);
  });

  testWidgets('ProfileScreen updates ThemeMode and LibraryScreen renders', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(prefs);
    final db = AppDatabase();
    final providers = ProviderConfigurationRepository(
      db,
      const SecretStore(FlutterSecureStorage()),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ProfileScreen(settings: settings, providers: providers),
      ),
    );

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(settings.themeMode, ThemeMode.dark);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const LibraryScreen(),
      ),
    );

    expect(
      find.text('Your Library is empty. Download a result to save it here.'),
      findsOneWidget,
    );
  });
}
