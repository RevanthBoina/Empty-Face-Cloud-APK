import 'package:flutter/material.dart';

import '../../app/settings/app_settings.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.settings});
  final AppSettings settings;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: ListView(
          children: [
            const ListTile(
              title: Text('Account and providers'),
              subtitle: Text('Provider setup is not available in this build.'),
              leading: Icon(Icons.cloud_outlined),
            ),
            const ListTile(
              title: Text('Kaggle compute'),
              subtitle: Text('Connect Kaggle when notebook workflows are added.'),
              leading: Icon(Icons.memory_outlined),
            ),
            const Divider(),
            const ListTile(title: Text('Appearance'), leading: Icon(Icons.contrast)),
            ListenableBuilder(
              listenable: settings,
              builder: (context, _) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                    ButtonSegment(value: ThemeMode.system, label: Text('System')),
                  ],
                  selected: {settings.themeMode},
                  onSelectionChanged: (selection) => settings.setThemeMode(selection.first),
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
