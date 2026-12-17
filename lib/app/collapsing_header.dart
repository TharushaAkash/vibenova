import 'dart:ui';

import 'package:flutter/material.dart';

import 'theme.dart';

/// Reusable collapsing sliver header that starts large and left-aligned on a
/// solid background, then smoothly **shrinks**, **centers**, and becomes
/// **translucent/transparent** as the user scrolls down.
class VibeNovaCollapsingHeader extends StatelessWidget {
  const VibeNovaCollapsingHeader({
    super.key,
    required this.title,
    this.leading,
    this.actions = const [],
    this.liteMode = false,
    this.expandedHeight = 76,
    this.collapsedHeight = 52,
    this.horizontalPadding = 20,
  });

  final String title;
  final Widget? leading;
  final List<Widget> actions;
  final bool liteMode;
  final double expandedHeight;
  final double collapsedHeight;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    return SliverPersistentHeader(
      pinned: true,
      delegate: _CollapsingHeaderDelegate(
        title: title,
        leading: leading,
        actions: actions,
        liteMode: liteMode,
        expandedHeight: expandedHeight,
        collapsedHeight: collapsedHeight,
        horizontalPadding: horizontalPadding,
      ),
    );
  }
}

class _CollapsingHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _CollapsingHeaderDelegate({
    required this.title,
    required this.leading,
    required this.actions,
    required this.liteMode,
    required this.expandedHeight,
    required this.collapsedHeight,
    required this.horizontalPadding,
  });

  final String title;
  final Widget? leading;
  final List<Widget> actions;
  final bool liteMode;
  final double expandedHeight;
  final double collapsedHeight;
  final double horizontalPadding;

  @override
  double get minExtent => collapsedHeight;

  @override
  double get maxExtent => expandedHeight;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final range = (maxExtent - minExtent).clamp(1.0, 200.0);
    final t = (shrinkOffset / range).clamp(0.0, 1.0);
    final curved = Curves.easeOutCubic.transform(t);

    final fontSize = lerpDouble(27.0, 17.5, curved)!;
    final align = Alignment.lerp(
      Alignment.centerLeft,
      Alignment.center,
      curved,
    )!;
    // Starts solid black at top (t=0), smoothly becomes translucent/transparent
    // as user scrolls down (t->1) so scrolling artwork peeks through.
    final bgColor = Color.lerp(
      VibeColors.background,
      VibeColors.background.withValues(alpha: liteMode ? 0.85 : 0.45),
      curved,
    )!;

    final inner = Container(
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(
          bottom: BorderSide(
            color: Colors.white.withValues(alpha: 0.08 * curved),
            width: 0.5,
          ),
        ),
      ),
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (leading != null)
            Positioned(
              left: 0,
              child: leading!,
            ),
          Padding(
            padding: EdgeInsets.only(
              left: leading != null ? 44 : 0,
              right: actions.isNotEmpty ? (actions.length * 42.0) : 0,
            ),
            child: Align(
              alignment: align,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w700,
                      letterSpacing: lerpDouble(-0.6, -0.2, curved),
                    ),
              ),
            ),
          ),
          if (actions.isNotEmpty)
            Positioned(
              right: 0,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: actions,
              ),
            ),
        ],
      ),
    );

    if (liteMode || curved < 0.05) {
      return inner;
    }

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: 16 * curved,
          sigmaY: 16 * curved,
        ),
        child: inner,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _CollapsingHeaderDelegate oldDelegate) {
    return title != oldDelegate.title ||
        liteMode != oldDelegate.liteMode ||
        expandedHeight != oldDelegate.expandedHeight ||
        collapsedHeight != oldDelegate.collapsedHeight;
  }
}

/// Shows a genuinely translucent, frosted-glass bottom sheet menu so the
/// blurred page content behind the sheet is unmistakably visible (falls back
/// to solid OLED surface when [liteMode] is ON).
Future<T?> showGlassPickerSheet<T>({
  required BuildContext context,
  required bool liteMode,
  required String title,
  String? subtitle,
  required Widget child,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.30),
    elevation: 0,
    builder: (ctx) {
      final surface = Container(
        margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: liteMode
              ? null
              : const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0x6B2C2C38),
                    Color(0x52181820),
                  ],
                ),
          color: liteMode ? VibeColors.surface : null,
          border: Border.all(
            color: Colors.white.withValues(alpha: liteMode ? 0.12 : 0.24),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 28,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.30),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                Text(title, style: Theme.of(ctx).textTheme.titleLarge),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.68),
                      fontSize: 12.5,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                child,
              ],
            ),
          ),
        ),
      );

      if (liteMode) return surface;

      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(ctx).bottom,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
            child: surface,
          ),
        ),
      );
    },
  );
}
