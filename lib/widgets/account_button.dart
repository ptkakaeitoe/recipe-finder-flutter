import 'package:flutter/material.dart';

import '../auth/auth_scope.dart';
import '../screens/account_screen.dart';
import '../theme/app_theme.dart';
import 'sketch.dart';

/// Opens the account screen: a hand-drawn square with a person sketch for
/// guests, or the account's initial when signed in. With [label], used in
/// the extended rail next to the email.
class AccountButton extends StatelessWidget {
  const AccountButton({super.key, this.label = false});

  final bool label;

  @override
  Widget build(BuildContext context) {
    final user = AuthScope.of(context).user;
    final initial = user == null || user.email.isEmpty
        ? null
        : user.email.characters.first.toUpperCase();

    final face = initial == null
        ? SketchIcon(SketchGlyph.person, size: 20, color: context.colors.ink)
        : Text(
            initial,
            style: AppType.heading.copyWith(
              fontSize: 24,
              height: 1,
              color: context.colors.ink,
            ),
          );

    void open() => AccountScreen.open(context);
    final tooltip = user == null ? 'Account (guest)' : 'Account';
    final outline = SketchBorder(
      seed: 4,
      long: 255,
      short: 18,
      varyBySize: false,
      side: BorderSide(color: context.colors.ink, width: Strokes.control),
    );

    if (label) {
      return TextButton(
        onPressed: open,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: Space.sm),
          alignment: Alignment.centerLeft,
          minimumSize: const Size(0, 56),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: ShapeDecoration(shape: outline),
              child: face,
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Text(
                user?.email ?? 'Guest',
                style: context.type.label.copyWith(fontSize: 15),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }

    return IconButton(
      tooltip: tooltip,
      onPressed: open,
      style:
          IconButton.styleFrom(
            fixedSize: const Size(44, 44),
            minimumSize: const Size(44, 44),
            shape: outline,
            tapTargetSize: MaterialTapTargetSize.padded,
          ).copyWith(
            // Keyboard focus swaps the ink pen for the accent.
            side: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.focused)
                  ? BorderSide(
                      color: context.colors.accent,
                      width: Strokes.focus,
                    )
                  : outline.side,
            ),
          ),
      icon: face,
    );
  }
}
