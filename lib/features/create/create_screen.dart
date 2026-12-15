import 'package:flutter/material.dart';

import '../../app/bootstrap.dart';
import '../../data/repositories/conversation_repository.dart';
import '../library/library_screen.dart';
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
  CreateMode _mode = CreateMode.chat;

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

  void _showProfile() {
    Navigator.pop(context);
    Navigator.push(context, MaterialPageRoute<void>(
      builder: (_) => ProfileScreen(settings: widget.dependencies.settings),
    ));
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
                  'Your conversations are stored on this device. Provider setup is not available in this build.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ] else ...[
                for (final message in _messages)
                  Align(
                    alignment: message.role == 'user'
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      padding: const EdgeInsets.all(12),
                      constraints: const BoxConstraints(maxWidth: 420),
                      decoration: BoxDecoration(
                        color: message.role == 'user'
                            ? theme.colorScheme.primaryContainer
                            : theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: SelectableText(message.content),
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
                enabled: false,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText: 'Provider setup is not available yet',
                  suffixIcon: IconButton(
                    tooltip: 'Send prompt unavailable until a provider is connected',
                    onPressed: null,
                    icon: const Icon(Icons.arrow_upward),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}
