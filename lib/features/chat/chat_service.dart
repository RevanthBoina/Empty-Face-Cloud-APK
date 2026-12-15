import '../../data/repositories/conversation_repository.dart';
import '../../data/repositories/provider_configuration_repository.dart';
import '../providers/chat_provider_adapter.dart';
import '../providers/provider_configuration.dart';

typedef MessageUpdate = void Function(MessageRecord message);

class ChatService {
  const ChatService({
    required this.conversations,
    required this.providers,
    required this.registry,
  });

  final ConversationRepository conversations;
  final ProviderConfigurationRepository providers;
  final ProviderRegistry registry;

  Future<void> send({
    required String conversationId,
    required String prompt,
    required MessageUpdate onMessageUpdate,
  }) async {
    final configuration = await providers.active();
    if (configuration == null) {
      throw const ChatProviderException(
        ProviderFailure.unsupported,
        'Connect and verify a chat provider in Profile before sending.',
      );
    }
    final apiKey = await providers.secretFor(configuration);
    if (apiKey == null || apiKey.isEmpty) {
      throw const ChatProviderException(
        ProviderFailure.authentication,
        'The saved provider key is missing. Reconnect the provider in Profile.',
      );
    }
    final adapter = registry.adapterFor(configuration.id);

    final userMessage = await conversations.addUserMessage(
      conversationId: conversationId,
      content: prompt,
    );
    onMessageUpdate(userMessage);

    final history = await conversations.messages(conversationId);
    await _streamReply(
      conversationId: conversationId,
      adapter: adapter,
      configuration: configuration,
      apiKey: apiKey,
      history: history,
      onMessageUpdate: onMessageUpdate,
    );
  }

  Future<void> retry({
    required String conversationId,
    required String failedAssistantMessageId,
    required MessageUpdate onMessageUpdate,
  }) async {
    final configuration = await providers.active();
    if (configuration == null) {
      throw const ChatProviderException(
        ProviderFailure.unsupported,
        'Connect and verify a chat provider in Profile before retrying.',
      );
    }
    final apiKey = await providers.secretFor(configuration);
    if (apiKey == null || apiKey.isEmpty) {
      throw const ChatProviderException(
        ProviderFailure.authentication,
        'The saved provider key is missing. Reconnect the provider in Profile.',
      );
    }
    final adapter = registry.adapterFor(configuration.id);
    final history = await conversations.messages(conversationId);
    if (history.isEmpty ||
        history.last.id != failedAssistantMessageId ||
        history.last.role != 'assistant' ||
        history.last.completionState != 'failed') {
      throw const ChatProviderException(
        ProviderFailure.invalidInput,
        'This response is no longer the latest turn. Start a new message instead.',
      );
    }
    await _streamReply(
      conversationId: conversationId,
      adapter: adapter,
      configuration: configuration,
      apiKey: apiKey,
      history: history,
      onMessageUpdate: onMessageUpdate,
    );
  }

  Future<void> _streamReply({
    required String conversationId,
    required ChatProviderAdapter adapter,
    required ProviderConfiguration configuration,
    required String apiKey,
    required List<MessageRecord> history,
    required MessageUpdate onMessageUpdate,
  }) async {
    final assistantMessage =
        await conversations.createAssistantMessage(conversationId);
    onMessageUpdate(assistantMessage);
    final output = StringBuffer();

    try {
      await for (final chunk in adapter.streamChat(
        configuration: configuration,
        apiKey: apiKey,
        messages: history,
      )) {
        output.write(chunk);
        final update = await conversations.updateAssistantMessage(
          messageId: assistantMessage.id,
          content: output.toString(),
          completionState: 'streaming',
        );
        onMessageUpdate(update);
      }
      if (output.isEmpty) {
        throw const ChatProviderException(
          ProviderFailure.unsupported,
          'The provider completed without returning text.',
        );
      }
      final complete = await conversations.updateAssistantMessage(
        messageId: assistantMessage.id,
        content: output.toString(),
        completionState: 'complete',
      );
      onMessageUpdate(complete);
    } catch (error) {
      final failed = await conversations.updateAssistantMessage(
        messageId: assistantMessage.id,
        content: output.toString(),
        completionState: 'failed',
      );
      onMessageUpdate(failed);
      if (error is ChatProviderException) rethrow;
      throw const ChatProviderException(
        ProviderFailure.provider,
        'The provider response could not be completed. Your prompt and partial reply were saved.',
      );
    }
  }
}
