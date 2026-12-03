import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/sketch.dart';
import 'auth_screens.dart';

/// First launch only: continue as a guest, or sign in / create an account.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.onContinue});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return AppPage(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: ContentWidth(
                maxWidth: 400,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.section),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: SketchIcon(
                          SketchGlyph.pantry,
                          size: 40,
                          strokeWidth: 2,
                          color: context.colors.accent,
                        ),
                      ),
                      const SizedBox(height: Space.lg),
                      Semantics(
                        header: true,
                        child: Center(
                          child: SquiggleText(
                            'Recipe Finder',
                            underline: 'Finder',
                            style: context.type.title.copyWith(fontSize: 44),
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.md),
                      Text(
                        "Cook from what's in your pantry.",
                        style: context.type.meta,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: Space.section),
                      FilledButton(
                        key: const Key('welcome-get-started'),
                        onPressed: onContinue,
                        child: const Text('Get started'),
                      ),
                      const SizedBox(height: Space.sm),
                      Text(
                        'No account needed.',
                        style: context.type.meta,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: Space.xl),
                      Row(
                        children: [
                          Expanded(
                            child: TextButton(
                              key: const Key('welcome-sign-in'),
                              onPressed: () => SignInScreen.open(context),
                              child: const Text('Sign in'),
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          Expanded(
                            child: TextButton(
                              key: const Key('welcome-sign-up'),
                              onPressed: () => SignUpScreen.open(context),
                              child: const Text('Create account'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
