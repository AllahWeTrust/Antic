# ANTIC

**Ancient Intelligence · Future Technology**

Cross-platform Flutter/Dart foundation for creating, managing, and orchestrating persistent AI agents.

## Architecture

Layered, modular architecture under `lib/`:

- `lib/domain/` — Pure Dart entities (`Workspace`, `WorkspaceManifest`), enums (`DeploymentType`, `ConnectionStatus`), and port interfaces (`WorkspaceRepository`, `LocalWorkspaceStorage`, `RemoteWorkspaceGateway`, `RealtimeChannel`). No Flutter dependencies.
- `lib/application/` — Use cases (`WorkspaceService`) and Riverpod state (`WorkspaceListController`, `openedWorkspaceProvider`).
- `lib/infrastructure/` — Drift/SQLite registry (`AppDatabase`, `DriftWorkspaceRepository`), platform storage adapters (`IoLocalWorkspaceStorage` / `BrowserLocalWorkspaceStorage`), HTTP/Dio gateway (`HttpRemoteWorkspaceGateway`), WebSocket connector (`WebSocketRealtimeConnector`), and demo seeder.
- `lib/core/` — Brand palette, theme, responsive tiers, and reusable UI primitives.
- `lib/presentation/` — Workspace onboarding screen and workspace home shell (`Coming soon`).
- `lib/app/` — Composition root (`bootstrap.dart`), GoRouter setup (`app.dart`, `routes.dart`).

## Development

Ensure Flutter (`C:\Users\ASUS\dev\flutter\bin` on this machine) is on `PATH`.

```powershell
flutter pub get
dart run build_runner build
flutter analyze
flutter test
```

### Run & Build

```powershell
# Web
flutter run -d chrome
flutter build web --release

# Windows (requires Windows Developer Mode + Visual Studio Desktop C++ workload)
flutter run -d windows
flutter build windows --release
```

To test list virtualization with a large dataset, pass `--dart-define=ANTIC_DEMO_BULK=500`.
