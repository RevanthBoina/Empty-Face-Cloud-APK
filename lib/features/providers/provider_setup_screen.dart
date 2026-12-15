import 'package:flutter/material.dart';

import '../../data/repositories/provider_configuration_repository.dart';
import 'chat_provider_adapter.dart';

class ProviderSetupScreen extends StatefulWidget {
  const ProviderSetupScreen({
    super.key,
    required this.providers,
  });

  final ProviderConfigurationRepository providers;

  @override
  State<ProviderSetupScreen> createState() => _ProviderSetupScreenState();
}

class _ProviderSetupScreenState extends State<ProviderSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _baseUrl = TextEditingController(text: 'https://');
  final _modelId = TextEditingController();
  final _apiKey = TextEditingController();
  final _adapter = OpenAiCompatibleChatAdapter();
  var _busy = true;
  var _saving = false;
  String? _existingModel;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final existing = await widget.providers.active();
    if (!mounted) return;
    if (existing != null) {
      _baseUrl.text = existing.baseUrl;
      _modelId.text = existing.modelId;
      _existingModel = existing.modelId;
    }
    setState(() => _busy = false);
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _modelId.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  Future<void> _verifyAndSave() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final endpoint = OpenAiCompatibleChatAdapter.validateBaseUrl(_baseUrl.text);
      final baseUrl = endpoint.replace(path: endpoint.path.replaceFirst(RegExp(r'/+$'), '')).toString();
      await _adapter.verify(
        baseUrl: baseUrl,
        modelId: _modelId.text.trim(),
        apiKey: _apiKey.text.trim(),
      );
      await widget.providers.saveVerified(
        providerId: OpenAiCompatibleChatAdapter.providerId,
        displayName: _adapter.definition.displayName,
        baseUrl: baseUrl,
        modelId: _modelId.text.trim(),
        apiKey: _apiKey.text.trim(),
      );
      _apiKey.clear();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ChatProviderException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save the provider configuration.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _disconnect() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Disconnect provider?'),
        content: const Text('The saved API key will be removed from this device. Conversation history will remain.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep connected')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Disconnect')),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await widget.providers.disconnect();
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not disconnect the provider.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Chat provider')),
        body: _busy
            ? const Center(child: CircularProgressIndicator())
            : SafeArea(
                child: Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Text('OpenAI-compatible API', style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      const Text(
                        'Use a compatible service endpoint and the model ID provided by that service. This build verifies text chat and streamed text responses.',
                      ),
                      const SizedBox(height: 18),
                      TextFormField(
                        controller: _baseUrl,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'API base URL',
                          hintText: 'https://host.example/v1',
                        ),
                        validator: (value) {
                          try {
                            OpenAiCompatibleChatAdapter.validateBaseUrl(value ?? '');
                            return null;
                          } on ChatProviderException catch (error) {
                            return error.message;
                          }
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _modelId,
                        autocorrect: false,
                        decoration: const InputDecoration(labelText: 'Model ID'),
                        validator: (value) => value == null || value.trim().isEmpty
                            ? 'Enter the model ID from your service.'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _apiKey,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: InputDecoration(
                          labelText: _existingModel == null ? 'API key' : 'API key (re-enter to replace)',
                        ),
                        validator: (value) => value == null || value.trim().isEmpty
                            ? 'Enter the API key. It will be stored in encrypted platform storage.'
                            : null,
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'Verify sends a short synthetic prompt to this endpoint and may use the provider account’s quota. When you chat, your prompts and conversation context are sent to this endpoint. Only connect a service you trust.',
                        ),
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: _saving ? null : _verifyAndSave,
                        icon: _saving
                            ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.verified_outlined),
                        label: Text(_saving ? 'Verifying…' : 'Verify & activate'),
                      ),
                      if (_existingModel != null) ...[
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: _saving ? null : _disconnect,
                          child: const Text('Disconnect provider'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
      );
}
