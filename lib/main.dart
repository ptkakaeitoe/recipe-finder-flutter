import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'auth/auth_scope.dart';
import 'auth/auth_service.dart';
import 'auth/supabase_auth_service.dart';
import 'data/cached_recipe_api.dart';
import 'data/catalog_cache.dart';
import 'data/fake_recipe_api.dart';
import 'data/guest_recipe_api.dart';
import 'data/http_recipe_api.dart';
import 'data/local_store.dart';
import 'data/recipe_api.dart';
import 'screens/auth_screens.dart';
import 'screens/shell.dart';
import 'screens/welcome_screen.dart';
import 'state/app_state.dart';
import 'state/theme_controller.dart';
import 'theme/app_theme.dart';
import 'widgets/common.dart';

const _apiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'https://recipe-finder-backend-seven.vercel.app',
);
const _useFakeApi = bool.fromEnvironment('USE_FAKE_API');

// The publishable key is public by design; row access is enforced on the
// server.
const _supabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://fkrheihmbkpnxybtyhcm.supabase.co',
);
const _supabaseKey = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
  defaultValue: 'sb_publishable_6m-nOKyMROtVkrKTgvXO1A_hzgY06NF',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await LocalStore.load();

  if (_useFakeApi) {
    // Offline demo: in-memory accounts (demo@example.com / password).
    const latency = Duration(milliseconds: 400);
    final catalog = FakeRecipeApi(latency: latency).asCatalog;
    final accounts = <String, FakeRecipeApi>{};
    runApp(
      RecipeFinderApp(
        store: store,
        auth: FakeAuthService(
          accounts: const {'demo@example.com': 'password'},
          latency: latency,
        ),
        apiFor: (user) => user == null
            ? GuestRecipeApi(store: store, catalog: catalog)
            : accounts.putIfAbsent(
                user.id,
                () => FakeRecipeApi(latency: latency, pantry: const []),
              ),
      ),
    );
    return;
  }

  await sb.Supabase.initialize(url: _supabaseUrl, publishableKey: _supabaseKey);
  final auth = SupabaseAuthService(sb.Supabase.instance.client.auth);
  final catalog = HttpRecipeApi(baseUrl: _apiUrl);
  final account = HttpRecipeApi(baseUrl: _apiUrl, tokens: auth);
  // Last responses per account, shown when offline. Never holds auth data.
  final cache = CatalogCache(await SharedPreferences.getInstance());
  store.onGuestDataCleared = () => cache.clear(scope: 'guest');
  runApp(
    RecipeFinderApp(
      store: store,
      auth: auth,
      apiFor: (user) => user == null
          ? CachedRecipeApi(
              GuestRecipeApi(store: store, catalog: catalog),
              cache: cache,
              scope: 'guest',
            )
          : CachedRecipeApi(account, cache: cache, scope: 'user:${user.id}'),
    ),
  );
}

/// The app. Guests (no account) use [apiFor] `(null)`, which keeps the
/// pantry and saved recipes on the device; signed-in users get the account
/// API. Whenever the account changes, the shell and [AppState] are rebuilt
/// from scratch so every tab reloads for the new user.
class RecipeFinderApp extends StatefulWidget {
  RecipeFinderApp({
    super.key,
    RecipeApi? api,
    RecipeApi Function(AuthUser? user)? apiFor,
    this.auth,
    this.store,
  }) : assert(api != null || apiFor != null),
       apiFor = apiFor ?? ((_) => api!);

  final RecipeApi Function(AuthUser? user) apiFor;

  /// Defaults to a signed-out [FakeAuthService].
  final AuthService? auth;

  /// Defaults to an in-memory store with the welcome screen already seen.
  final LocalStore? store;

  @override
  State<RecipeFinderApp> createState() => _RecipeFinderAppState();
}

final _lightTheme = buildAppTheme();
final _darkTheme = buildAppTheme(Brightness.dark);

class _RecipeFinderAppState extends State<RecipeFinderApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late final AuthService _auth = widget.auth ?? FakeAuthService();
  late final LocalStore _store =
      widget.store ?? LocalStore.memory(welcomeSeen: true);
  late AuthUser? _user = _auth.user;
  late AppState _state = AppState(widget.apiFor(_user));
  late final ThemeController _theme = ThemeController(_store);
  bool _recovering = false;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _auth.addListener(_onAuthChanged);
    if (_user != null && _store.hasGuestData) _importGuestData();
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    _state.dispose();
    _theme.dispose();
    super.dispose();
  }

  void _onAuthChanged() {
    final next = _auth.user;
    if (next?.id != _user?.id) {
      final previous = _user;
      final old = _state;
      // Guest data belongs to nobody once an account signs out.
      if (next == null && previous != null) _store.clearGuestData();
      setState(() {
        _user = next;
        _state = AppState(widget.apiFor(next));
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      _navigator.currentState?.popUntil((r) => r.isFirst);
      if (next != null) {
        _store.markWelcomeSeen();
        if (_store.hasGuestData) _importGuestData();
      }
    } else if (next != null && next.email != _user?.email) {
      setState(() => _user = next);
    }

    if (_auth.recoveringPassword && !_recovering) {
      _recovering = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _navigator.currentState?.push(
          MaterialPageRoute<void>(builder: (_) => const NewPasswordScreen()),
        );
        _recovering = false;
      });
    }
  }

  /// Moves the guest's pantry and saved recipes into the account that just
  /// signed in. On failure the local copy is kept and the user can retry.
  Future<void> _importGuestData() async {
    if (_importing || !_store.hasGuestData) return;
    _importing = true;
    final state = _state;
    final pantry = [for (final i in _store.pantry) i.name];
    final saved = _store.saved.reversed.toList();
    try {
      await state.api.importGuestData(pantry: pantry, saved: saved);
      await _store.clearGuestData();
      if (!mounted || state != _state) return;
      state.dataChanged();
      _notify(_movedMessage(pantry.length, saved.length));
    } catch (e) {
      if (!mounted || state != _state) return;
      _notify(
        "Couldn't move your guest data. ${errorMessage(e)}",
        isError: true,
        retry: _importGuestData,
      );
    } finally {
      _importing = false;
    }
  }

  static String _movedMessage(int pantry, int saved) {
    String n(int count, String one, String many) =>
        '$count ${count == 1 ? one : many}';
    final parts = [
      if (pantry > 0) n(pantry, 'pantry item', 'pantry items'),
      if (saved > 0) n(saved, 'saved recipe', 'saved recipes'),
    ];
    return 'Moved ${parts.join(' and ')} to your account';
  }

  void _notify(String text, {bool isError = false, VoidCallback? retry}) {
    final context = _navigator.currentContext;
    if (context == null) return;
    showMessage(
      context,
      text,
      isError: isError,
      actionLabel: retry == null ? null : 'Retry',
      onAction: retry,
    );
  }

  Future<void> _continueAsGuest() async {
    await _store.markWelcomeSeen();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final showWelcome = _user == null && !_store.welcomeSeen;
    return AuthScope(
      auth: _auth,
      child: AppScope(
        state: _state,
        child: ThemeScope(
          controller: _theme,
          child: ValueListenableBuilder(
            valueListenable: _theme,
            builder: (context, mode, _) => MaterialApp(
              navigatorKey: _navigator,
              debugShowCheckedModeBanner: false,
              title: 'Recipe Finder',
              theme: _lightTheme,
              darkTheme: _darkTheme,
              themeMode: mode,
              scrollBehavior: const AppScrollBehavior(),
              home: showWelcome
                  ? WelcomeScreen(onContinue: _continueAsGuest)
                  : AppShell(key: ValueKey(_user?.id ?? 'guest')),
            ),
          ),
        ),
      ),
    );
  }
}
