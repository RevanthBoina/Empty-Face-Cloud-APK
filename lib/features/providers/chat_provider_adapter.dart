import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../data/repositories/conversation_repository.dart';
import 'provider_configuration.dart';

enum ProviderCapabilityState { verified, experimental, unavailable, untested }
enum ProviderAuthenticationType { apiKey }
enum ProviderOperation { chat }

class ProviderDefinition {
  const ProviderDefinition({
    required this.id,
    required this.displayName,
    required this.authenticationType,
    required this.operations,
    required this.capabilityState,
    required this.supportsText,
    required this.supportsStreaming,
  });

  final String id;
  final String displayName;
  final ProviderAuthenticationType authenticationType;
  final Set<ProviderOperation> operations;
  final ProviderCapabilityState capabilityState;
  final bool supportsText;
  final bool supportsStreaming;
}

abstract interface class ChatProviderAdapter {
  ProviderDefinition get definition;

  Stream<String> streamChat({
    required ProviderConfiguration configuration,
    required String apiKey,
    required List<MessageRecord> messages,
  });

  Future<void> verify({
    required String baseUrl,
    required String modelId,
    required String apiKey,
  });
}

class ProviderRegistry {
  ProviderRegistry(List<ChatProviderAdapter> adapters)
      : _adapters = {for (final adapter in adapters) adapter.definition.id: adapter};

  final Map<String, ChatProviderAdapter> _adapters;

  ChatProviderAdapter adapterFor(String providerId) {
    final adapter = _adapters[providerId];
    if (adapter == null) {
      throw const ChatProviderException(
        ProviderFailure.unsupported,
        'This provider type is not available in this build.',
      );
    }
    return adapter;
  }
}

enum ProviderFailure {
  authentication,
  permission,
  quota,
  rateLimit,
  network,
  provider,
  invalidInput,
  unsupported,
}

class ChatProviderException implements Exception {
  const ChatProviderException(this.failure, this.message, {this.statusCode});

  final ProviderFailure failure;
  final String message;
  final int? statusCode;

  @override
  String toString() => message;

  factory ChatProviderException.forStatus(int statusCode) {
    final (failure, message) = switch (statusCode) {
      401 => (ProviderFailure.authentication, 'The API key was rejected.'),
      403 => (ProviderFailure.permission, 'This key does not have permission for the selected model.'),
      408 || 504 => (ProviderFailure.network, 'The provider did not respond in time.'),
      413 || 422 => (ProviderFailure.invalidInput, 'The provider rejected this request.'),
      429 => (ProviderFailure.rateLimit, 'The provider rate limit was reached. Try again later.'),
      402 => (ProviderFailure.quota, 'The provider account has no available quota.'),
      >= 500 => (ProviderFailure.provider, 'The provider is temporarily unavailable.'),
      _ => (ProviderFailure.provider, 'The provider returned HTTP $statusCode.'),
    };
    return ChatProviderException(failure, message, statusCode: statusCode);
  }
}

class OpenAiCompatibleChatAdapter implements ChatProviderAdapter {
  static const providerId = 'openai_compatible_chat_completions';

  @override
  final definition = const ProviderDefinition(
    id: providerId,
    displayName: 'OpenAI-compatible API',
    authenticationType: ProviderAuthenticationType.apiKey,
    operations: {ProviderOperation.chat},
    capabilityState: ProviderCapabilityState.untested,
    supportsText: true,
    supportsStreaming: true,
  );

  static Uri validateBaseUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null || !uri.hasAuthority || uri.host.isEmpty) {
      throw const ChatProviderException(
        ProviderFailure.invalidInput,
        'Enter a valid API base URL, for example https://host.example/v1.',
      );
    }
    if (uri.scheme != 'https') {
      throw const ChatProviderException(
        ProviderFailure.invalidInput,
        'Use HTTPS to protect the API key and prompt data in transit.',
      );
    }
    if (uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) {
      throw const ChatProviderException(
        ProviderFailure.invalidInput,
        'The base URL cannot contain credentials, a query, or a fragment.',
      );
    }
    return uri;
  }

  Uri _completionUri(String baseUrl) {
    final base = validateBaseUrl(baseUrl);
    final path = base.path.replaceFirst(RegExp(r'/+$'), '');
    return base.replace(path: '$path/chat/completions');
  }

  @override
  Future<void> verify({
    required String baseUrl,
    required String modelId,
    required String apiKey,
  }) async {
    if (modelId.trim().isEmpty || apiKey.trim().isEmpty) {
      throw const ChatProviderException(
        ProviderFailure.invalidInput,
        'Enter both a model ID and an API key.',
      );
    }
    var receivedText = false;
    await for (final chunk in _stream(
      baseUrl: baseUrl,
      modelId: modelId.trim(),
      apiKey: apiKey,
      messages: const [
        {'role': 'user', 'content': 'Reply with exactly: OK.'},
      ],
    )) {
      if (chunk.trim().isNotEmpty) receivedText = true;
    }
    if (!receivedText) {
      throw const ChatProviderException(
        ProviderFailure.unsupported,
        'The endpoint did not return a text response for this model.',
      );
    }
  }

  @override
  Stream<String> streamChat({
    required ProviderConfiguration configuration,
    required String apiKey,
    required List<MessageRecord> messages,
  }) => _stream(
        baseUrl: configuration.baseUrl,
        modelId: configuration.modelId,
        apiKey: apiKey,
        messages: [
          for (final message in messages)
            if ((message.role == 'user' || message.role == 'assistant') &&
                message.content.isNotEmpty &&
                (message.role == 'user' || message.completionState == 'complete'))
              {'role': message.role, 'content': message.content},
        ],
      );

  Stream<String> _stream({
    required String baseUrl,
    required String modelId,
    required String apiKey,
    required List<Map<String, String>> messages,
  }) async* {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.postUrl(_completionUri(baseUrl)).timeout(
        const Duration(seconds: 30),
      );
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $apiKey')
        ..set(HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8')
        ..set(HttpHeaders.acceptHeader, 'text/event-stream');
      request.add(utf8.encode(jsonEncode({
        'model': modelId,
        'messages': messages,
        'stream': true,
        'store': false,
      })));

      final response = await request.close().timeout(const Duration(seconds: 60));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        throw ChatProviderException.forStatus(response.statusCode);
      }

      var receivedDone = false;
      await for (final line in response
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(const Duration(seconds: 60))) {
        if (!line.startsWith('data:')) continue;
        final data = line.substring(5).trimLeft();
        if (data == '[DONE]') {
          receivedDone = true;
          break;
        }
        try {
          final event = jsonDecode(data) as Map<String, dynamic>;
          final choices = event['choices'] as List<dynamic>? ?? const [];
          if (choices.isEmpty) continue;
          final choice = choices.first as Map<String, dynamic>;
          final delta = choice['delta'] as Map<String, dynamic>?;
          final content = delta?['content'];
          if (content is String && content.isNotEmpty) yield content;
        } on FormatException {
          throw const ChatProviderException(
            ProviderFailure.provider,
            'The provider sent an invalid streaming response.',
          );
        } on TypeError {
          throw const ChatProviderException(
            ProviderFailure.provider,
            'The provider sent an unsupported streaming response.',
          );
        }
      }
      if (!receivedDone) {
        throw const ChatProviderException(
          ProviderFailure.network,
          'The response stream ended before the provider confirmed completion.',
        );
      }
    } on ChatProviderException {
      rethrow;
    } on SocketException {
      throw const ChatProviderException(
        ProviderFailure.network,
        'Could not reach the provider. Check the URL and network connection.',
      );
    } on HandshakeException {
      throw const ChatProviderException(
        ProviderFailure.network,
        'A secure connection to the provider could not be established.',
      );
    } on TimeoutException {
      throw const ChatProviderException(
        ProviderFailure.network,
        'The provider request timed out.',
      );
    } on HttpException {
      throw const ChatProviderException(
        ProviderFailure.network,
        'The provider connection ended unexpectedly.',
      );
    } finally {
      client.close(force: true);
    }
  }
}
