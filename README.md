# EmptyFace

EmptyFace is an Android-first Flutter workspace for AI chat, media creation, and notebook-backed compute. The app is local-first: SQLite owns conversations and task metadata, generated files belong in private app storage, and credentials belong in encrypted platform storage.

## Development setup

- Flutter SDK: `C:\Users\MANIKANTA\develop\flutter`
- Android SDK: `C:\Users\MANIKANTA\AppData\Local\Android\Sdk`
- Java: JDK 21
- Android minimum SDK: 26; target SDK: 36

After Flutter/Dart is allowed to run in the local environment:

```powershell
flutter pub get
flutter analyze
flutter build apk --debug
```

Provider configuration, API calls, image/video generation, Kaggle jobs, and downloads are not connected yet. The first slice establishes app bootstrap, navigation, local data ownership, secure-secret boundary, and appearance preferences. It does not require Firebase or an EmptyFace backend.
