import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'common.dart';
import 'sketch.dart';

/// One top-level destination.
class SketchDestination {
  const SketchDestination(this.label, this.glyph);
  final String label;
  final SketchGlyph glyph;
}

/// Phone navigation: four hand-drawn icons under a wobbly ink line; the
/// active one is paprika with a squiggle under its label.
class SketchNavBar extends StatelessWidget {
  const SketchNavBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<SketchDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const double height = 74;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: SizedBox(
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: -4,
                child: SketchDivider(
                  seed: 21,
                  color: context.colors.ink,
                  thickness: 1.6,
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < destinations.length; i++)
                    Expanded(
                      child: _NavItem(
                        destination: destinations[i],
                        selected: i == selectedIndex,
                        onTap: () => onSelected(i),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Wide navigation: brand, destinations, the account at the bottom, and a
/// wobbly vertical line between the rail and the page.
class SketchNavRail extends StatelessWidget {
  const SketchNavRail({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.trailing,
    this.extended = false,
  });

  final List<SketchDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget trailing;

  /// Labels beside the icons (large screens) instead of below.
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final width = extended ? Sizes.railExtendedWidth : Sizes.railWidth;
    return SizedBox(
      width: width,
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: extended ? Space.lg : Space.sm,
              ),
              child: Column(
                crossAxisAlignment: extended
                    ? CrossAxisAlignment.stretch
                    : CrossAxisAlignment.center,
                children: [
                  const SizedBox(height: Space.xl),
                  Semantics(
                    header: true,
                    label: 'Recipe Finder',
                    excludeSemantics: true,
                    child: Padding(
                      padding: EdgeInsets.only(left: extended ? Space.sm : 0),
                      child: Text(
                        extended ? 'Recipe Finder' : 'RF',
                        style: context.type.heading.copyWith(
                          color: extended
                              ? context.colors.ink
                              : context.colors.accentText,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.xxl),
                  for (var i = 0; i < destinations.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.sm),
                      child: SizedBox(
                        height: extended ? 56 : 72,
                        child: _NavItem(
                          destination: destinations[i],
                          selected: i == selectedIndex,
                          horizontal: extended,
                          onTap: () => onSelected(i),
                        ),
                      ),
                    ),
                  const Spacer(),
                  trailing,
                  const SizedBox(height: Space.lg),
                ],
              ),
            ),
          ),
          SketchDivider(
            seed: 22,
            axis: Axis.vertical,
            color: context.colors.ink,
            thickness: 1.4,
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
    this.horizontal = false,
  });

  final SketchDestination destination;
  final bool selected;
  final VoidCallback onTap;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      selected: selected,
      semanticLabel: destination.label,
      builder: (context, hovered, focused) {
        final color = selected
            ? c.accentText
            : hovered
            ? c.ink
            : c.muted;
        final label = ExcludeSemantics(
          child: Text(
            destination.label,
            style: AppType.small.copyWith(
              color: color,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              fontSize: horizontal ? 16 : 13,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        );
        final squiggle = AnimatedOpacity(
          opacity: selected ? 1 : 0,
          duration: Motion.of(context, Motion.fast),
          child: NavSquiggle(width: horizontal ? 40 : 34),
        );
        final icon = SketchIcon(destination.glyph, size: 24, color: color);

        final Widget content = horizontal
            ? Row(
                children: [
                  const SizedBox(width: Space.sm),
                  icon,
                  const SizedBox(width: Space.md),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [label, const SizedBox(height: 2), squiggle],
                    ),
                  ),
                ],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  icon,
                  const SizedBox(height: 2),
                  label,
                  const SizedBox(height: 2),
                  squiggle,
                ],
              );

        return FocusRing(
          visible: focused,
          seed: destination.label.length,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            decoration: ShapeDecoration(
              color: hovered && !selected
                  ? c.ink.withValues(alpha: 0.04)
                  : Colors.transparent,
              shape: const SketchBorder.control(),
            ),
            child: content,
          ),
        );
      },
    );
  }
}
