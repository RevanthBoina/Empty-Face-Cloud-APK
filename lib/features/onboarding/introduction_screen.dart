import 'package:flutter/material.dart';

import '../../app/bootstrap.dart';

class IntroductionScreen extends StatelessWidget {
  const IntroductionScreen({super.key, required this.dependencies});
  final AppDependencies dependencies;

  Future<void> _continue() async {
    await dependencies.settings.completeIntroduction();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.face_6_outlined,
                      size: 42, color: theme.colorScheme.primary),
                  const SizedBox(height: 24),
                  Text('Your AI workspace', style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 12),
                  Text(
                    'Chat, create images and videos, and keep conversations and saved outputs organised on this device.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Provider connections and Kaggle compute can be set up later. No account is required to enter.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _continue,
                      child: const Text('Continue'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
