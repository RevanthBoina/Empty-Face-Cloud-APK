import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/bootstrap.dart';
import '../../data/repositories/conversation_repository.dart';
import '../library/library_screen.dart';
import '../providers/chat_provider_adapter.dart';
import '../providers/provider_configuration.dart';
import '../providers/provider_setup_screen.dart';
import '../profile/profile_screen.dart';

enum CreateMode { chat, image, video }

class CreateScreen extends StatefulWidget {
  const CreateScreen({super.key, required this.dependencies});
  final AppDependencies dependencies;

  @override
  State<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends State<CreateScreen> {
  late Future<void> _ready;
  List<ConversationRecord> _conversations = [];
  List<MessageRecord> _messages = [];
  ConversationRecord? _active;
  ProviderConfiguration? _activeProvider;
  CreateMode _mode = CreateMode.chat;
  final TextEditingController _composerController = TextEditingController();
  var _sending = false;
  String? _sendError;

  @override
  void initState() {
    super.initState();
    _ready = _load();
  }

  Future<void> _load() async {
    _conversations = await widget.dependencies.conversations.list();
    if (_conversations.isEmpty) {
      _active = await widget.dependencies.conversations.create();
      _conversations = [_active!];
    } else {
      _active = _conversations.first;
    }
    _messages = await widget.dependencies.conversations.messages(_active!.id);
    _activeProvider = await widget.dependencies.providerConfigurations.active();
  }

  @override
  void dispose() {
    _composerController.dispose();
    super.dispose();
  }

  Future<void> _newConversation() async {
    final conversation = await widget.dependencies.conversations.create();
    if (!mounted) return;
    setState(() {
      _active = conversation;
      _conversations = [conversation, ..._conversations];
      _messages = [];
      _mode = CreateMode.chat;
    });
    Navigator.pop(context);
  }

  void _showLibrary() {
    Navigator.pop(context);
    Navigator.push(context, MaterialPageRoute<void>(
      builder: (_) => const LibraryScreen(),
    ));
  }

  Future<void> _showProfile() async {
    Navigator.pop(context);
    await Navigator.push<void>(context, MaterialPageRoute<void>(
      builder: (_) => ProfileScreen(
        settings: widget.dependencies.settings,
        providers: widget.dependencies.providerConfigurations,
      ),
    ));
    if (!mounted) return;
    final provider = await widget.dependencies.providerConfigurations.active();
    if (mounted) setState(() => _activeProvider = provider);
  }

  Future<void> _openProviderSetup() async {
    await Navigator.push<bool>(context, MaterialPageRoute<bool>(
      builder: (_) => ProviderSetupScreen(
        providers: widget.dependencies.providerConfigurations,
      ),
    ));
    if (!mounted) return;
    final provider = await widget.dependencies.providerConfigurations.active();
    if (mounted) setState(() => _activeProvider = provider);
  }

  void _updateMessage(MessageRecord message) {
    if (!mounted) return;
    if (_active?.id != message.conversationId) {
      if (message.role == 'user') unawaited(_refreshConversations());
      return;
    }
    setState(() {
      final index = _messages.indexWhere((item) => item.id == message.id);
      if (index == -1) {
        _messages = [..._messages, message];
      } else {
        _messages = [..._messages]..[index] = message;
      }
    });
    if (message.role == 'user' && _composerController.text.trim() == message.content) {
      _composerController.clear();
    }
    if (message.role == 'user') unawaited(_refreshConversations());
  }

  Future<void> _refreshConversations() async {
    final conversations = await widget.dependencies.conversations.list();
    if (!mounted) return;
    setState(() => _conversations = conversations);
  }

  Future<void> _submitPrompt() async {
    final conversation = _active;
    final prompt = _composerController.text.trim();
    if (_sending || conversation == null || prompt.isEmpty || _activeProvider == null) return;
    setState(() {
      _sending = true;
      _sendError = null;
    });
    try {
      await widget.dependencies.chat.send(
        conversationId: conversation.id,
        prompt: prompt,
        onMessageUpdate: _updateMessage,
      );
    } on ChatProviderException catch (error) {
      if (mounted) setState(() => _sendError = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _sendError = 'The reply could not be completed. Your prompt and any partial reply are saved.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _retryResponse(String failedMessageId) async {
    final conversation = _active;
    if (_sending || conversation == null) return;
    setState(() {
      _sending = true;
      _sendError = null;
    });
    try {
      await widget.dependencies.chat.retry(
        conversationId: conversation.id,
        failedAssistantMessageId: failedMessageId,
        onMessageUpdate: _updateMessage,
      );
    } on ChatProviderException catch (error) {
      if (mounted) setState(() => _sendError = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _sendError = 'The reply could not be completed. Your prompt and any partial reply are saved.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _selectConversation(ConversationRecord conversation) async {
    setState(() {
      _active = conversation;
      _messages = [];
    });
    Navigator.pop(context);
    final messages = await widget.dependencies.conversations
        .messages(conversation.id);
    if (!mounted || _active?.id != conversation.id) return;
    setState(() => _messages = messages);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
        future: _ready,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Scaffold(body: Center(child: Text('Could not open local history: ${snapshot.error}')));
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return Scaffold(
            appBar: AppBar(
              leading: Builder(builder: (context) => IconButton(
                tooltip: 'Open navigation drawer',
                icon: const Icon(Icons.menu),
                onPressed: () => Scaffold.of(context).openDrawer(),
              )),
              title: const Text('EmptyFace'),
            ),
            drawer: _navigationDrawer(context),
            body: SafeArea(
              child: Column(
                children: [
                  Expanded(child: _conversationBody(context)),
                  _composer(context),
                ],
              ),
            ),
          );
        },
      );

  Widget _navigationDrawer(BuildContext context) => Drawer(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 16),
                child: Text('EmptyFace', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              ),
              ListTile(
                leading: const Icon(Icons.add),
                title: const Text('New Chat'),
                onTap: _newConversation,
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Library'),
                onTap: _showLibrary,
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Text('Previous Chats'),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: _conversations.length,
                  itemBuilder: (context, index) {
                    final conversation = _conversations[index];
                    return ListTile(
                      dense: true,
                      selected: conversation.id == _active?.id,
                      leading: const Icon(Icons.chat_bubble_outline, size: 19),
                      title: Text(conversation.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      onTap: () => _selectConversation(conversation),
                    );
                  },
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('Profile'),
                onTap: _showProfile,
              ),
            ],
          ),
        ),
      );

  Widget _conversationBody(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_messages.isEmpty) ...[
                Icon(Icons.chat_bubble_outline, size: 34, color: theme.colorScheme.primary),
                const SizedBox(height: 16),
                Text('Start with a prompt', style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(
                  _activeProvider == null
                      ? 'Your conversations are stored on this device. Connect a chat provider to send prompts.'
                      : 'Your conversations are stored on this device. Send a prompt to begin.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ] else ...[
                for (final message in _messages)
                  _messageBubble(
                    theme,
                    message,
                    onRetry: message.id == _messages.last.id &&
                            message.role == 'assistant' &&
                            message.completionState == 'failed'
                        ? () => _retryResponse(message.id)
                        : null,
                  ),
                if (_sendError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_sendError!, style: TextStyle(color: theme.colorScheme.error)),
                          TextButton.icon(
                            onPressed: _openProviderSetup,
                            icon: const Icon(Icons.settings_outlined),
                            label: const Text('Provider settings'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _composer(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_activeProvider == null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OutlinedButton.icon(
                    onPressed: _openProviderSetup,
                    icon: const Icon(Icons.link),
                    label: const Text('Connect a chat provider'),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${_activeProvider!.displayName} · ${_activeProvider!.modelId}',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                ),
              Wrap(
                spacing: 8,
                children: [
                  for (final mode in CreateMode.values)
                    ChoiceChip(
                      label: Text(mode.name[0].toUpperCase() + mode.name.substring(1)),
                      selected: _mode == mode,
                      onSelected: mode == CreateMode.chat
                          ? (_) => setState(() => _mode = mode)
                          : null,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _composerController,
                enabled: _activeProvider != null && !_sending && _mode == CreateMode.chat,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _submitPrompt(),
                decoration: InputDecoration(
                  hintText: _activeProvider == null
                      ? 'Connect a provider to start chatting'
                      : 'Message your model',
                  suffixIcon: IconButton(
                    tooltip: _sending ? 'Waiting for response' : 'Send message',
                    onPressed: _activeProvider == null || _sending || _composerController.text.trim().isEmpty
                        ? null
                        : _submitPrompt,
                    icon: _sending
                        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.arrow_upward),
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
      );

  Widget _messageBubble(
    ThemeData theme,
    MessageRecord message, {
    VoidCallback? onRetry,
  }) {
    final isUser = message.role == 'user';
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(maxWidth: 520),
        decoration: BoxDecoration(
          color: isUser ? theme.colorScheme.primaryContainer : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: isUser ? null : Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.content.isNotEmpty) SelectableText(message.content),
            if (!isUser && message.completionState == 'streaming') ...[
              if (message.content.isNotEmpty) const SizedBox(height: 6),
              const Text('Generating response…'),
            ],
            if (!isUser && message.completionState == 'failed')
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Response incomplete', style: TextStyle(color: theme.colorScheme.error)),
                  if (onRetry != null)
                    TextButton.icon(
                      onPressed: _sending ? null : onRetry,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
