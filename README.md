# Recipe Finder

Cook from what is in your pantry. Flutter client for the Recipe Finder
Express backend (recipes imported from TheMealDB).

## Run

```sh
# Against the hosted backend (https://recipe-finder-backend-seven.vercel.app)
flutter run

# Against a backend running on this machine (Android emulator: use 10.0.2.2)
flutter run --dart-define=API_URL=http://localhost:3001

# Without a backend: in-memory fake with sample TheMealDB recipes
flutter run -d chrome --dart-define=USE_FAKE_API=true

# Other Supabase project
flutter run --dart-define=SUPABASE_URL=https://xyz.supabase.co --dart-define=SUPABASE_ANON_KEY=sb_publishable_...
```

## Accounts

- Guests need no account: pantry and saved recipes are kept on the device
  (`shared_preferences`), and recipes come from the public catalogue with
  the pantry passed as `pantry=` query parameters.
- Email + password accounts use Supabase Auth; API calls send
  `Authorization: Bearer <token>`. On sign-in, guest data is moved to the
  account (`POST /api/import`) and cleared from the device.
- Email links (confirm account, reset password) open the app through
  `com.example.project://auth-callback`. Add that URL under Supabase >
  Authentication > URL Configuration > Redirect URLs. Without it, confirm in
  the browser and then sign in.
- The fake mode (`USE_FAKE_API=true`) has a demo account:
  `demo@example.com` / `password`.

## Check

```sh
flutter analyze
flutter test
flutter build apk
```

## Structure

- `lib/theme/app_theme.dart` — all design tokens (colour, type, spacing, sizes, breakpoints)
- `lib/auth/` — `AuthService` interface, Supabase implementation, in-memory fake
- `lib/data/` — `RecipeApi` interface, HTTP and guest (on-device) implementations, local store, in-memory fake, sample data
- `lib/models/` — API models
- `lib/state/` — shared `AppState` (saved flags, pantry revisions, current tab)
- `lib/screens/` — Home, Browse, Saved, Pantry, recipe detail, navigation shell
- `lib/widgets/` — shared UI (dot background, states, recipe card and grid); `sketch.dart` holds the hand-drawn system (SketchBorder, squiggle, scribble circle, arrow note, wobbly divider, check box, stroke icons)

Fonts are bundled in `assets/fonts` so nothing is fetched at runtime: Caveat (handwritten titles) and Nunito (body and UI), both from Google Fonts under the SIL Open Font License 1.1 (https://openfontlicense.org).
