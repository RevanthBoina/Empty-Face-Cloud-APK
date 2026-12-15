import 'package:flutter/material.dart';

import '../features/create/create_screen.dart';
import '../features/onboarding/introduction_screen.dart';
import 'bootstrap.dart';
import 'settings/app_settings.dart';
import 'theme/app_theme.dart';

class EmptyFaceApp extends StatelessWidget {
  const EmptyFaceApp({super.key, required this.dependencies});

  final AppDependencies dependencies;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: dependencies.settings,
        builder: (context, _) => MaterialApp(
          title: 'EmptyFace',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: dependencies.settings.themeMode,
          home: dependencies.settings.hasCompletedIntroduction
              ? CreateScreen(dependencies: dependencies)
              : IntroductionScreen(dependencies: dependencies),
        ),
      );
}
