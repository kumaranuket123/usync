# Usync: Technical Architecture

## 1. Overview

Usync is a Flutter app (Android and iOS, portrait-only) for realtime emotional connection between two partners. The backend is Supabase (Postgres, Realtime, Storage, Edge Functions). Firebase is used only to deliver push notifications through FCM.

```
 Flutter app (Phone A)                          Flutter app (Phone B)
 BLoC / GetIt / go_router                       BLoC / GetIt / go_router
   |        |         |                           |        |         |
   | REST/RPC| Realtime| Storage                  | REST/RPC| Realtime| Storage
   v        v         v                           v        v         v
 +---------------------------- Supabase ---------------------------------+
 | Postgres + RLS | Realtime channel couple:<id> | Storage (memories)     |
 | RPC functions  | Presence, Broadcast          | Edge Function send-push|
 +-----------------------------------------------------+-----------------+
                                                       | FCM
                                                       v
                                              Partner's device (push)
```

## 2. Client architecture

Clean architecture under `lib/`, with BLoC for state, GetIt for dependency injection and go_router for navigation.

| Layer | Responsibility |
|---|---|
| `domain/` | Entities and `I*Repository` interfaces (auth, couple, mood, memory, canvas, touch, notification) |
| `data/` | Remote data sources (`SupabaseAuthSource`, `CoupleChannelSource`, `StorageSource`), local data sources (Hive, SharedPreferences), models, repository implementations |
| `presentation/` | One folder per feature (`bloc/`, `screens/`), plus shared widgets, custom painters and animations |
| `core/` | DI, router, theme, constants, extensions, utils, crypto, services |

- **DI:** repositories are lazy singletons bound to their interface. BLoCs are factories. Only `AuthBloc`, `SettingsBloc` and `ThemeBloc` are app-wide; every other BLoC is created per screen.
- **Navigation:** main tabs sit inside a `ShellRoute` (bottom navigation). Pre-auth and pairing routes sit outside it. `RouteGuards.redirect` reads the current Supabase user and limits unauthenticated users to splash, onboarding and login.
- **Theming:** five themes built on `UsyncThemeData`, persisted through `ThemeBloc`.
- **Offline:** moods, dates, doodles and bucket-list items added offline are stored locally (Hive) and sent when the connection returns.

## 3. Backend components

### Postgres (durable data)
Tables: `profiles`, `device_tokens`, `couples`, `invite_codes`, `moods`, `memories`, `milestones`, `notifications`, `canvas_strokes`, `question_answers`, `bucket_items`, `user_public_keys`, `user_key_backups`, `couple_keys`.

- Every table is scoped by `couple_id`.
- Row-level security (RLS) uses `is_couple_member` and `is_active_couple_member`, so a user can only touch their own couple's rows.
- The partner's current mood is the latest `moods` row.
- Schema lives in `supabase/schema.sql`; later changes are in `supabase/migrations/`.

### RPC functions (state changes)
Couple state changes never write directly to tables. They go through server functions:

| RPC | Purpose |
|---|---|
| `join_with_code` | Pair with a partner using an invite code |
| `disconnect_couple` | Either partner can disconnect |
| `set_relationship_mode` | `together` or `long_distance`, shared by both |
| `set_next_meet` | Shared next-meeting date |
| `set_bucket_item_done` | Records who ticked an item and when |
| `publish_public_key`, `put_couple_keys` | Encryption key exchange |
| `get_question_state` | Returns the partner's answer only after the caller has answered |
| `get_app_config` | Server switches such as minimum build, callable before sign-in |
| `get_access` | Free, grandfathered, premium, trial or expired |

### Realtime
One private channel per couple, `couple:<id>`, handled by `CoupleChannelSource`:
- **Presence:** online status.
- **Broadcast:** touch events and live canvas stroke chunks.
- Access is enforced by policies on `realtime.messages`.
- Finished strokes are saved to `canvas_strokes`.

### Storage
A private `memories` bucket with objects at `<couple_id>/<uuid>.png`. `memories.thumbnail_url` stores the path, and the repository swaps in signed URLs.

### Edge Function
`send-push` receives the notification and calls FCM using the `FCM_SERVICE_ACCOUNT` secret.

## 4. Data flows

### Sign-in and pairing
1. The user picks a Google account (native `google_sign_in`).
2. The ID token is exchanged with `signInWithIdToken`.
3. On first sign-in, the `handle_new_user` trigger creates the `profiles` row from the Google name.
4. One partner generates a 4-character invite code (valid 24 hours). The other enters it and `join_with_code` creates the couple.

### Touch sync
1. Phone A joins `couple:<id>` and tracks Presence.
2. On press-and-hold, A broadcasts touch events.
3. Phone B receives them and vibrates. If both hold, both see the overlap.
4. There is no `onDisconnect`: touch ends when the partner's Presence leaves.

### Shared canvas
1. Stroke chunks are broadcast live over the channel.
2. When a stroke is finished, it is saved to `canvas_strokes`.
3. A late joiner loads the saved strokes, then follows the live chunks.

### Push notifications
1. An action inserts a row into `notifications`.
2. The `notify_push` trigger fires the `send-push` Edge Function.
3. The function sends a message through FCM to the partner's `device_tokens` row.
4. The app handles foreground and tap events in `PushNotificationService`. A data-only message with `action: canvas_widget` or `locate` is handled in a background isolate.

### Question of the day
Users can only read their own `question_answers` rows. `get_question_state` returns the partner's answer only once the caller has answered.

## 5. Security and encryption

End-to-end encryption is being added in phases (see `docs/security.md`).

- `CryptoService`, `KeyService` and `SecureKeyStore` form the foundation. Keys are never stored outside the `SecureKeyStore`, and never logged.
- `EncryptionRepository.sync()` shares keys between partners. The server only holds public keys and sealed values (`user_public_keys`, `user_key_backups`, `couple_keys`).
- Moods, answers, bucket list, next-meet date, memories, pictures, drawings, location and timeline dates are encrypted on the device.
- App lock uses the phone's biometric or screen lock; no biometric data reaches the app or server.
- Lock-screen notifications never show what the user wrote.
- Deleting an account or disconnecting permanently deletes shared data.

## 6. Technology stack

| Area | Technology |
|---|---|
| Framework | Flutter 3.41.9 (pinned with FVM), Dart |
| State management | `flutter_bloc` |
| DI | GetIt |
| Navigation | go_router |
| Backend | Supabase (Postgres, Realtime, Storage, Edge Functions) |
| Push | Firebase Cloud Messaging (`firebase_messaging`) |
| Auth | Google Sign-In to a Supabase session |
| Local storage | Hive, SharedPreferences, secure key store |
| Android widget | `home_widget` (Live Doodle) |
| Linting and tests | `flutter_lints`, `flutter test` |

## 7. Integrations

- **Supabase:** auth, database, realtime, storage and functions (project `usync`).
- **Google Sign-In:** native account picker; client IDs in `core/constants/google_config.dart`.
- **Firebase (FCM only):** push delivery. `lib/firebase_options.dart` is generated by FlutterFire.
- **Android home-screen widget:** updated from background pushes.

## 8. Key technical decisions

| Decision | Reason |
|---|---|
| Supabase over a custom backend | Postgres with RLS gives strong data isolation per couple, plus realtime and storage in one service |
| Firebase kept for FCM only | Reliable push delivery, without a second backend to maintain |
| RPCs for couple state changes | Business rules (pairing, disconnect, who ticked an item) are enforced on the server, not trusted to the client |
| Postgres for durable data, Realtime channel for live data | Touch and live strokes are transient and need low latency; finished data must be durable and protected by RLS |
| One private channel per couple | Simple access control through policies on `realtime.messages` |
| Presence instead of `onDisconnect` | Supabase Realtime has no disconnect hook, so touch ends when Presence leaves |
| Hidden-until-answered via RPC | The partner's answer is never readable from the table, so it cannot leak by querying |
| End-to-end encryption in phases | Lets the server stay blind to content, while rolling out without breaking existing data |
| Signed URLs for private storage | Pictures stay private; the database stores only the path |
| BLoC factories, repository singletons | Fresh state per screen, shared data access across the app |
| Clean architecture | Features can be added without touching other layers, and repositories can be tested with fakes |
| FVM-pinned Flutter | Every developer and CI run builds with the same version |

## 9. Known constraints

- Items added before encryption shipped are covered as each partner opens the app.
- One couple per account.
- The Live Doodle widget is Android-only.
