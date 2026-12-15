import 'package:flutter/material.dart';

import '../../app/settings/app_settings.dart';
import '../../data/repositories/provider_configuration_repository.dart';
import '../providers/provider_configuration.dart';
import '../providers/provider_setup_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.settings,
    required this.providers,
  });

  final AppSettings settings;
  final ProviderConfigurationRepository providers;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<ProviderConfiguration?> _activeProvider;

  @override
  void initState() {
    super.initState();
    _activeProvider = widget.providers.active();
  }

  Future<void> _openProviderSetup() async {
    await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
      builder: (_) => ProviderSetupScreen(providers: widget.providers),
    ));
    if (!mounted) return;
    setState(() => _activeProvider = widget.providers.active());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: ListView(
          children: [
            const ListTile(title: Text('Account and providers')),
            FutureBuilder<ProviderConfiguration?>(
              future: _activeProvider,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const ListTile(
                    leading: SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    title: Text('Chat provider'),
                    subtitle: Text('Checking local connection settings…'),
                  );
                }
                if (snapshot.hasError) {
                  return ListTile(
                    leading: const Icon(Icons.error_outline),
                    title: const Text('Chat provider settings unavailable'),
                    subtitle: const Text('Could not read the local provider configuration.'),
                    onTap: _openProviderSetup,
                  );
                }
                final provider = snapshot.data;
                return ListTile(
                  leading: Icon(provider == null ? Icons.cloud_off_outlined : Icons.cloud_done_outlined),
                  title: Text(provider?.displayName ?? 'Chat provider'),
                  subtitle: Text(provider == null
                      ? 'Not connected · Set up a compatible API'
                      : '${provider.modelId} · Verified for text chat and streaming'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _openProviderSetup,
                );
              },
            ),
            const ListTile(
              title: Text('Kaggle compute'),
              subtitle: Text('Notebook compute connection is not available in this build.'),
              leading: Icon(Icons.memory_outlined),
            ),
            const Divider(),
            const ListTile(title: Text('Appearance'), leading: Icon(Icons.contrast)),
            ListenableBuilder(
              listenable: widget.settings,
              builder: (context, _) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                    ButtonSegment(value: ThemeMode.system, label: Text('System')),
                  ],
                  selected: {widget.settings.themeMode},
                  onSelectionChanged: (selection) =>
                      widget.settings.setThemeMode(selection.first),
                ),
              ),
            ),
            const SizedBox(height: 18),
            const ListTile(
              title: Text('Storage'),
              subtitle: Text('Conversation history stays on this device.'),
              leading: Icon(Icons.storage_outlined),
            ),
          ],
        ),
      );
}
