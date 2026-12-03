import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project/auth/auth_service.dart';
import 'package:project/data/fake_recipe_api.dart';
import 'package:project/data/guest_recipe_api.dart';
import 'package:project/data/local_store.dart';
import 'package:project/data/recipe_api.dart';
import 'package:project/main.dart';
import 'package:project/models/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FailingImportApi extends FakeRecipeApi {
  FailingImportApi() : super(pantry: const []);
  int attempts = 0;

  @override
  Future<ImportResult> importGuestData({
    required List<String> pantry,
    required List<int> saved,
  }) async {
    attempts++;
    throw const ApiException('The server had a problem.', statusCode: 500);
  }
}

/// Guest mode backed by a fake catalogue; each account gets [accountApi].
class Harness {
  Harness({
    LocalStore? store,
    AuthService? auth,
    RecipeApi? accountApi,
    FakeRecipeApi? catalog,
  }) : store = store ?? LocalStore.memory(welcomeSeen: true),
       auth = auth ?? FakeAuthService(),
       accountApi = accountApi ?? FakeRecipeApi(pantry: const []),
       catalog = catalog ?? FakeRecipeApi(pantry: const []);

  final LocalStore store;
  final AuthService auth;
  final RecipeApi accountApi;
  final FakeRecipeApi catalog;
  final requestedFor = <String?>[];

  late final guestApi = GuestRecipeApi(
    store: store,
    catalog: catalog.asCatalog,
  );

  RecipeFinderApp app() => RecipeFinderApp(
    store: store,
    auth: auth,
    apiFor: (user) {
      requestedFor.add(user?.id);
      return user == null ? guestApi : accountApi;
    },
  );

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
  }
}

Future<void> openAccount(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('account-button')));
  await tester.pumpAndSettle();
}

Future<void> signInWith(
  WidgetTester tester,
  String email,
  String password,
) async {
  await tester.enterText(find.byKey(const Key('auth-email')), email);
  await tester.enterText(find.byKey(const Key('auth-password')), password);
  await tester.tap(find.byKey(const Key('sign-in-submit')));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('welcome: shown on first launch only, Get started is guest', (
    tester,
  ) async {
    final store = await LocalStore.load();
    final h = Harness(store: store);
    await h.pump(tester);

    expect(find.text('Recipe Finder'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
    expect(find.byKey(const Key('welcome-sign-in')), findsOneWidget);
    expect(find.byKey(const Key('welcome-sign-up')), findsOneWidget);

    await tester.tap(find.byKey(const Key('welcome-get-started')));
    await tester.pumpAndSettle();
    expect(find.text("What's cooking today?"), findsOneWidget);
    expect(find.byTooltip('Account (guest)'), findsOneWidget);

    // Next launch: straight into the tabs.
    await tester.pumpWidget(const SizedBox());
    final relaunched = Harness(store: await LocalStore.load());
    await relaunched.pump(tester);
    expect(find.text('Get started'), findsNothing);
    expect(find.text("What's cooking today?"), findsOneWidget);
  });

  testWidgets('sign in: validation, show password, wrong password error', (
    tester,
  ) async {
    final h = Harness(
      store: LocalStore.memory(),
      auth: FakeAuthService(accounts: {'cook@example.com': 'secret123'}),
    );
    await h.pump(tester);
    await tester.tap(find.byKey(const Key('welcome-sign-in')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('sign-in-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Enter your email'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('auth-email')), 'cook@');
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address'), findsOneWidget);

    // Show / hide password.
    EditableText field() => tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('auth-password')),
        matching: find.byType(EditableText),
      ),
    );
    expect(field().obscureText, isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(field().obscureText, isFalse);

    await signInWith(tester, 'cook@example.com', 'wrong');
    expect(find.text('Wrong email or password.'), findsOneWidget);
    expect(h.auth.user, isNull);

    await signInWith(tester, 'cook@example.com', 'secret123');
    expect(find.text("What's cooking today?"), findsOneWidget);
    expect(find.byTooltip('Account'), findsOneWidget);
  });

  testWidgets('sign up: confirmation required shows Check your email', (
    tester,
  ) async {
    final h = Harness(auth: FakeAuthService(requireConfirmation: true));
    await h.pump(tester);
    await openAccount(tester);
    await tester.tap(find.byKey(const Key('account-create')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('auth-email')), 'new@ex.com');
    await tester.enterText(find.byKey(const Key('auth-password')), 'short');
    await tester.tap(find.byKey(const Key('sign-up-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Use at least 8 characters'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('auth-password')),
      'longenough',
    );
    await tester.tap(find.byKey(const Key('sign-up-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Check your email'), findsOneWidget);
    expect(find.textContaining('new@ex.com'), findsOneWidget);
    expect(h.auth.user, isNull);
  });

  testWidgets('account: guest view', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await openAccount(tester);

    expect(find.text('Guest'), findsOneWidget);
    expect(
      find.text(
        "You're using the app as a guest. Your pantry and saved recipes "
        'are stored on this device.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('account-create')), findsOneWidget);
    expect(find.byKey(const Key('account-sign-in')), findsOneWidget);
    expect(find.byKey(const Key('account-sign-out')), findsNothing);
  });

  testWidgets('account: signed-in view, sign out resets to an empty guest', (
    tester,
  ) async {
    final store = LocalStore.memory(welcomeSeen: true);
    final h = Harness(
      store: store,
      auth: FakeAuthService(
        signedIn: const AuthUser(id: 'u1', email: 'cook@example.com'),
      ),
      accountApi: FakeRecipeApi(pantry: const ['Garlic', 'Rice']),
    );
    await h.pump(tester);
    expect(h.requestedFor, ['u1']);

    // Leave Home so we can see the shell reset.
    await tester.tap(find.text('Pantry').last);
    await tester.pumpAndSettle();
    expect(find.text('Garlic'), findsOneWidget);
    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pantry').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();
    await openAccount(tester);
    expect(find.text('cook@example.com'), findsOneWidget);
    expect(find.byKey(const Key('account-delete')), findsOneWidget);

    // Cancel keeps the session.
    await tester.tap(find.byKey(const Key('account-sign-out')));
    await tester.pumpAndSettle();
    expect(find.text('Sign out?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(h.auth.user, isNotNull);

    await tester.tap(find.byKey(const Key('account-sign-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sign-out-confirm')));
    await tester.pumpAndSettle();

    expect(h.auth.user, isNull);
    expect(h.requestedFor, ['u1', null]);
    expect(find.text('Signed out'), findsOneWidget);
    expect(find.text("What's cooking today?"), findsOneWidget);
    expect(find.byTooltip('Account (guest)'), findsOneWidget);

    // The guest pantry is empty; the account's items are gone from view.
    await tester.tap(find.text('Pantry').last);
    await tester.pumpAndSettle();
    expect(find.text('Garlic'), findsNothing);
    expect(find.text('Your pantry is empty'), findsWidgets);
  });

  testWidgets('switching tabs then signing in starts the new user on Home', (
    tester,
  ) async {
    final h = Harness(
      auth: FakeAuthService(accounts: {'a@ex.com': 'password1'}),
      accountApi: FakeRecipeApi(pantry: const ['Butter']),
    );
    await h.pump(tester);
    await tester.tap(find.text('Pantry').last);
    await tester.pumpAndSettle();
    expect(find.text('Your pantry is empty'), findsWidgets);

    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();
    await openAccount(tester);
    await tester.tap(find.byKey(const Key('account-sign-in')));
    await tester.pumpAndSettle();
    await signInWith(tester, 'a@ex.com', 'password1');

    expect(find.text("What's cooking today?"), findsOneWidget);
    await tester.tap(find.text('Pantry').last);
    await tester.pumpAndSettle();
    expect(find.text('Butter'), findsOneWidget);
  });

  testWidgets('sign in moves guest data to the account and clears it', (
    tester,
  ) async {
    final store = await LocalStore.load();
    await store.markWelcomeSeen();
    final account = FakeRecipeApi(pantry: const []);
    final h = Harness(
      store: store,
      auth: FakeAuthService(accounts: {'a@ex.com': 'password1'}),
      accountApi: account,
    );
    final guest = h.guestApi;
    await guest.addIngredient('Eggs');
    await guest.addIngredient('Rice');
    final recipe = (await h.catalog.getRecipes(limit: 1)).items.single;
    await guest.setSaved(recipe.id, true);
    await h.pump(tester);

    await openAccount(tester);
    await tester.tap(find.byKey(const Key('account-sign-in')));
    await tester.pumpAndSettle();
    await signInWith(tester, 'a@ex.com', 'password1');

    expect(
      find.text('Moved 2 pantry items and 1 saved recipe to your account'),
      findsOneWidget,
    );
    expect(store.hasGuestData, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('guest_pantry'), isNull);
    expect((await account.getIngredients()).map((i) => i.name), [
      'Eggs',
      'Rice',
    ]);
    expect((await account.getSaved()).map((r) => r.id), [recipe.id]);
  });

  testWidgets('failed import keeps guest data and offers retry', (
    tester,
  ) async {
    final store = LocalStore.memory(welcomeSeen: true);
    final account = FailingImportApi();
    final h = Harness(
      store: store,
      auth: FakeAuthService(accounts: {'a@ex.com': 'password1'}),
      accountApi: account,
    );
    await h.guestApi.addIngredient('Eggs');
    await h.pump(tester);

    await openAccount(tester);
    await tester.tap(find.byKey(const Key('account-sign-in')));
    await tester.pumpAndSettle();
    await signInWith(tester, 'a@ex.com', 'password1');

    expect(
      find.textContaining("Couldn't move your guest data."),
      findsOneWidget,
    );
    expect(store.pantry.map((i) => i.name), ['Eggs']);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(account.attempts, 2);
    expect(store.hasGuestData, isTrue);
  });

  testWidgets('delete account: confirm, deletes on the server, signs out', (
    tester,
  ) async {
    final account = FakeRecipeApi(pantry: const ['Garlic']);
    final h = Harness(
      auth: FakeAuthService(
        signedIn: const AuthUser(id: 'u1', email: 'cook@example.com'),
      ),
      accountApi: account,
    );
    await h.pump(tester);
    await openAccount(tester);

    await tester.tap(find.byKey(const Key('account-delete')));
    await tester.pumpAndSettle();
    expect(find.text('Delete account?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('delete-account-confirm')));
    await tester.pumpAndSettle();

    expect(await account.getIngredients(), isEmpty);
    expect(h.auth.user, isNull);
    expect(find.text('Account deleted'), findsOneWidget);
    expect(find.byTooltip('Account (guest)'), findsOneWidget);
  });

  testWidgets('password reset link opens the new password screen', (
    tester,
  ) async {
    final auth = FakeAuthService(accounts: {'a@ex.com': 'password1'});
    final h = Harness(auth: auth);
    await h.pump(tester);

    auth.openRecoveryLink('a@ex.com');
    await tester.pumpAndSettle();
    expect(find.text('New password'), findsWidgets);
    await tester.enterText(find.byKey(const Key('auth-password')), 'newpass99');
    await tester.tap(find.byKey(const Key('new-password-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Password updated'), findsOneWidget);
    expect(auth.recoveringPassword, isFalse);
  });

  testWidgets('guest: pantry and saved survive a relaunch', (tester) async {
    final store = await LocalStore.load();
    await store.markWelcomeSeen();
    final h = Harness(store: store);
    await h.pump(tester);

    await tester.tap(find.text('Pantry').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('pantry-input')), 'Eggs, Rice');
    await tester.tap(find.byKey(const Key('pantry-add')));
    await tester.pumpAndSettle();
    expect(find.text('2 ingredients'), findsOneWidget);

    final reloaded = await LocalStore.load();
    expect(reloaded.pantry.map((i) => i.name), ['Eggs', 'Rice']);

    await tester.tap(find.byKey(const Key('pantry-clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pantry-clear-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Cleared 2 ingredients'), findsOneWidget);
    expect((await LocalStore.load()).pantry, isEmpty);
  });

  test(
    'guest store: add, rename, remove, clear and saved order persist',
    () async {
      final store = await LocalStore.load();
      final api = GuestRecipeApi(
        store: store,
        catalog: FakeRecipeApi().asCatalog,
      );
      final eggs = await api.addIngredient(' Eggs ');
      await api.addIngredient('Rice');
      await expectLater(
        api.addIngredient('eggs'),
        throwsA(isA<ApiException>().having((e) => e.isConflict, '409', true)),
      );
      await api.updateIngredient(eggs.id, 'Duck eggs');
      await api.setSaved(52772, true);
      await api.setSaved(52771, true);

      var reloaded = await LocalStore.load();
      expect(reloaded.pantry.map((i) => i.name), ['Duck eggs', 'Rice']);
      expect(reloaded.saved, [52771, 52772]);

      await api.deleteIngredient(eggs.id);
      await api.setSaved(52772, false);
      reloaded = await LocalStore.load();
      expect(reloaded.pantry.map((i) => i.name), ['Rice']);
      expect(reloaded.saved, [52771]);

      expect(await api.clearPantry(), 1);
      expect((await LocalStore.load()).pantry, isEmpty);
    },
  );

  test('guest api: matches against the local pantry, overlays saved', () async {
    final store = LocalStore.memory();
    final api = GuestRecipeApi(
      store: store,
      catalog: FakeRecipeApi().asCatalog,
    );
    expect(await api.getRecommendations(), isEmpty);
    await api.addIngredient('Eggs');
    final recs = await api.getRecommendations();
    expect(recs, isNotEmpty);
    expect(recs.every((r) => r.availableCount > 0), isTrue);

    final first = recs.first;
    await api.setSaved(first.id, true);
    expect((await api.getRecipe(first.id)).isSaved, isTrue);
    final saved = await api.getSaved();
    expect(saved.map((r) => r.id), [first.id]);
    expect(saved.single.isSaved, isTrue);
  });

  test('fake clearPantry empties the pantry and reports the count', () async {
    final api = FakeRecipeApi(pantry: const ['A', 'B', 'C']);
    expect(await api.clearPantry(), 3);
    expect(await api.getIngredients(), isEmpty);
    expect(await api.getRecommendations(), isEmpty);
    expect(
      await api.getRecipes(),
      isA<RecipePage>().having((p) => p.total, 'total', greaterThan(0)),
    );
  });
}
