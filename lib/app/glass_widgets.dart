import 'dart:ui';

import 'package:flutter/material.dart';

import 'theme.dart';

/// Fixed-chrome Liquid Glass container.
///
/// Uses real-time [BackdropFilter] blur ONLY for fixed chrome (never inside
/// scrolling lists) to maintain locked 60 fps. Automatically falls back to a
/// crisp opaque surface with zero blur overhead when [liteMode] is enabled.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    required this.liteMode,
    this.useBlur = true,
    this.borderRadius = 28,
    this.padding,
    this.blurSigma = 24,
    this.tintColor,
    this.borderColor,
  });

  final Widget child;
  final bool liteMode;
  final bool useBlur;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blurSigma;
  final Color? tintColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final decoration = BoxDecoration(
      color: liteMode
          ? VibeColors.liteChromeFill
          : (tintColor ?? VibeColors.glassFill),
      borderRadius: radius,
      border: Border.all(
        color: borderColor ?? VibeColors.glassRim,
        width: 1,
      ),
      gradient: liteMode
          ? null
          : LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(alpha: 0.14),
                Colors.white.withValues(alpha: 0.04),
              ],
            ),
    );

    final inner = Container(
      padding: padding,
      decoration: decoration,
      child: child,
    );

    if (liteMode || !useBlur) {
      return ClipRRect(borderRadius: radius, child: inner);
    }

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: inner,
      ),
    );
  }
}

/// Circular Liquid Glass button (used for Back `<`, Profile avatar, and
/// detached Search button on mobile).
class GlassCircleButton extends StatelessWidget {
  const GlassCircleButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.liteMode,
    this.useBlur = true,
    this.size = 52,
    this.iconSize = 22,
    this.iconColor = Colors.white,
    this.tooltip,
    this.isActive = false,
    this.activeColor,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool liteMode;
  final bool useBlur;
  final double size;
  final double iconSize;
  final Color iconColor;
  final String? tooltip;
  final bool isActive;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final accent = activeColor ?? Theme.of(context).colorScheme.primary;
    final button = GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: size,
        height: size,
        child: GlassSurface(
          liteMode: liteMode,
          useBlur: useBlur,
          borderRadius: size / 2,
          tintColor: isActive ? accent.withValues(alpha: 0.24) : null,
          borderColor: isActive ? accent.withValues(alpha: 0.6) : null,
          child: Center(
            child: Icon(
              icon,
              size: iconSize,
              color: isActive ? accent : iconColor,
            ),
          ),
        ),
      ),
    );

    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

/// Rounded OLED grouped card matching the Settings & Library sections in `ss/`.
class OledSectionCard extends StatelessWidget {
  const OledSectionCard({
    super.key,
    required this.children,
    this.padding = EdgeInsets.zero,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: VibeColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: VibeColors.borderSubtle),
      ),
      child: Padding(
        padding: padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

/// Uppercase subtle section label (e.g., `APPEARANCE`, `PERFORMANCE`, `PLAYBACK`).
class OledSectionLabel extends StatelessWidget {
  const OledSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 12, bottom: 8, top: 20),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          color: VibeColors.textMuted,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.0,
        ),
      ),
    );
  }
}

/// Coloured rounded-square icon badge matching `ss/` Settings rows.
class SettingsIconBadge extends StatelessWidget {
  const SettingsIconBadge({
    super.key,
    required this.icon,
    required this.color,
  });

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: Colors.white, size: 19),
    );
  }
}
