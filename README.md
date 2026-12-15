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

## Current implementation

- Onboarding, drawer navigation, local conversation history, Library empty state, and persisted Light/Dark/System appearance.
- SQLite migrations own conversations, messages, tasks, queue entries, Library metadata, and provider configuration metadata.
- The task repository persists queued work against its original conversation, supports moving queued work to the front and removing it, and records lifecycle timestamps without claiming provider execution.
- A verified OpenAI Chat Completions-compatible text endpoint can be configured from Profile. The base URL, model ID, and API key are tested before activation; the key is stored in encrypted platform storage.
- Chat responses stream into the conversation and are persisted as they arrive, including partial output on failure.

The endpoint must support `POST /chat/completions`, bearer API-key authentication, and server-sent event streaming. Enter the service's API base URL ending in `/v1` and its model ID. The verification request sends a synthetic prompt; ordinary chat sends the conversation context to that endpoint. Setup explains this before verification.

Image/video generation, Kaggle connection, queue execution, full Library downloads, and other provider adapters are not connected yet. This foundation does not require Firebase or an EmptyFace backend.
