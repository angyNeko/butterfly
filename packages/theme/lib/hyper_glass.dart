// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shared HyperOS 4 ("Soft Light Glass" / "Life Aesthetics") visual tokens and
/// reusable UI primitives: ambient canvas, soft-light glass squircle cards,
/// real BackdropFilter frosted floating pills, circular glass icon buttons,
/// and overflow-proof sliding segmented controls.
abstract final class HyperTokens {
  static const double cardRadius = 24.0;
  static const double compactRadius = 18.0;
  static const double sheetRadius = 28.0;
  static const double pillRadius = 999.0;

  /// Responsive breakpoint switching Compact (< 840dp) vs Wide (>= 840dp).
  static const double wideBreakpoint = 840.0;

  /// Bottom scroll padding so the last item scrolls comfortably above the
  /// HyperOS 4 floating glass navigation dock.
  static const double floatingNavClearance = 112.0;

  static Color canvasBase(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF080A0E)
          : const Color(0xFFF3F5F9);

  static Color glassFill(Brightness brightness, {double? opacity}) {
    if (brightness == Brightness.dark) {
      return const Color(0xFF161B23).withValues(alpha: opacity ?? 0.80);
    }
    return Colors.white.withValues(alpha: opacity ?? 0.88);
  }

  static Color glassBorder(Brightness brightness, {double? opacity}) {
    if (brightness == Brightness.dark) {
      return Colors.white.withValues(alpha: opacity ?? 0.11);
    }
    return const Color(0xFF0F172A).withValues(alpha: opacity ?? 0.06);
  }

  static Color frostedFill(Brightness brightness) =>
      brightness == Brightness.dark
          ? const Color(0xFF181D26).withValues(alpha: 0.76)
          : Colors.white.withValues(alpha: 0.82);

  static Color frostedRim(Brightness brightness) =>
      brightness == Brightness.dark
          ? Colors.white.withValues(alpha: 0.16)
          : Colors.white.withValues(alpha: 0.90);
}

/// ThemeExtension capturing surface/chrome differences across Light,
/// Standard Dark (Soft Light Glass), and True OLED (pure #000000 + matte
/// charcoal surfaces).
@immutable
class HyperVisualTheme extends ThemeExtension<HyperVisualTheme> {
  final bool isOled;
  final Color canvasBase;
  final bool showAmbientGlow;
  final Color cardFill;
  final Color cardBorder;
  final bool cardTopSheen;
  final Color circleButtonFill;
  final Color circleButtonBorder;
  final Color frostedFill;
  final Color frostedRim;
  final Color dockActivePill;

  const HyperVisualTheme({
    required this.isOled,
    required this.canvasBase,
    required this.showAmbientGlow,
    required this.cardFill,
    required this.cardBorder,
    required this.cardTopSheen,
    required this.circleButtonFill,
    required this.circleButtonBorder,
    required this.frostedFill,
    required this.frostedRim,
    required this.dockActivePill,
  });

  static const light = HyperVisualTheme(
    isOled: false,
    canvasBase: Color(0xFFF3F5F9),
    showAmbientGlow: true,
    cardFill: Color(0xE0FFFFFF),
    cardBorder: Color(0x0F0F172A),
    cardTopSheen: true,
    circleButtonFill: Color(0xD1FFFFFF),
    circleButtonBorder: Color(0x120F172A),
    frostedFill: Color(0xE6E9ECF2),
    frostedRim: Color(0x10000000),
    dockActivePill: Colors.white,
  );

  static const dark = HyperVisualTheme(
    isOled: false,
    canvasBase: Color(0xFF080A0E),
    showAmbientGlow: true,
    cardFill: Color(0xCC161B23),
    cardBorder: Color(0x1CFFFFFF),
    cardTopSheen: true,
    circleButtonFill: Color(0x14FFFFFF),
    circleButtonBorder: Color(0x1FFFFFFF),
    frostedFill: Color(0xD6181D26),
    frostedRim: Color(0x1CFFFFFF),
    dockActivePill: Color(0xFF0B0E14),
  );

  static const oled = HyperVisualTheme(
    isOled: true,
    canvasBase: Colors.black,
    showAmbientGlow: false,
    cardFill: Color(0xFF1F1F22),
    cardBorder: Colors.transparent,
    cardTopSheen: false,
    circleButtonFill: Color(0xFF262629),
    circleButtonBorder: Colors.transparent,
    frostedFill: Color(0xE0232326),
    frostedRim: Color(0x14FFFFFF),
    dockActivePill: Color(0xFF0E0E10),
  );

  static HyperVisualTheme of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<HyperVisualTheme>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  HyperVisualTheme copyWith({
    bool? isOled,
    Color? canvasBase,
    bool? showAmbientGlow,
    Color? cardFill,
    Color? cardBorder,
    bool? cardTopSheen,
    Color? circleButtonFill,
    Color? circleButtonBorder,
    Color? frostedFill,
    Color? frostedRim,
    Color? dockActivePill,
  }) {
    return HyperVisualTheme(
      isOled: isOled ?? this.isOled,
      canvasBase: canvasBase ?? this.canvasBase,
      showAmbientGlow: showAmbientGlow ?? this.showAmbientGlow,
      cardFill: cardFill ?? this.cardFill,
      cardBorder: cardBorder ?? this.cardBorder,
      cardTopSheen: cardTopSheen ?? this.cardTopSheen,
      circleButtonFill: circleButtonFill ?? this.circleButtonFill,
      circleButtonBorder: circleButtonBorder ?? this.circleButtonBorder,
      frostedFill: frostedFill ?? this.frostedFill,
      frostedRim: frostedRim ?? this.frostedRim,
      dockActivePill: dockActivePill ?? this.dockActivePill,
    );
  }

  @override
  HyperVisualTheme lerp(ThemeExtension<HyperVisualTheme>? other, double t) {
    if (other is! HyperVisualTheme) return this;
    return HyperVisualTheme(
      isOled: t < 0.5 ? isOled : other.isOled,
      canvasBase: Color.lerp(canvasBase, other.canvasBase, t) ?? canvasBase,
      showAmbientGlow: t < 0.5 ? showAmbientGlow : other.showAmbientGlow,
      cardFill: Color.lerp(cardFill, other.cardFill, t) ?? cardFill,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t) ?? cardBorder,
      cardTopSheen: t < 0.5 ? cardTopSheen : other.cardTopSheen,
      circleButtonFill:
          Color.lerp(circleButtonFill, other.circleButtonFill, t) ??
              circleButtonFill,
      circleButtonBorder:
          Color.lerp(circleButtonBorder, other.circleButtonBorder, t) ??
              circleButtonBorder,
      frostedFill: Color.lerp(frostedFill, other.frostedFill, t) ?? frostedFill,
      frostedRim: Color.lerp(frostedRim, other.frostedRim, t) ?? frostedRim,
      dockActivePill:
          Color.lerp(dockActivePill, other.dockActivePill, t) ?? dockActivePill,
    );
  }
}

/// Subtle HyperOS 4 ambient background canvas that gives Soft Light Glass cards
/// atmospheric depth, or renders pure #000000 black in True OLED mode.
class HyperAmbientCanvas extends StatelessWidget {
  final Widget child;
  final Color? accentColor;

  const HyperAmbientCanvas({super.key, required this.child, this.accentColor});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visual = HyperVisualTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final tint = accentColor ?? theme.colorScheme.primary;
    final base = visual.canvasBase;

    if (!visual.showAmbientGlow) {
      return ColoredBox(color: base, child: child);
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: base,
        gradient: RadialGradient(
          center: const Alignment(-0.55, -0.92),
          radius: 1.25,
          colors: [
            tint.withValues(alpha: isDark ? 0.14 : 0.10),
            base,
          ],
          stops: const [0.0, 0.72],
        ),
      ),
      child: child,
    );
  }
}

/// HyperOS 4 "Soft Light Glass" squircle card (or borderless matte charcoal
/// card in True OLED mode).
class HyperGlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final Color? tintColor;
  final VoidCallback? onTap;
  final bool elevated;

  const HyperGlassCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = HyperTokens.cardRadius,
    this.tintColor,
    this.onTap,
    this.elevated = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visual = HyperVisualTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(borderRadius);

    final baseFill = (tintColor != null && !visual.isOled)
        ? Color.alphaBlend(
            tintColor!.withValues(alpha: isDark ? 0.16 : 0.10),
            visual.cardFill,
          )
        : visual.cardFill;

    final borderColor = (tintColor != null && !visual.isOled)
        ? tintColor!.withValues(alpha: isDark ? 0.34 : 0.24)
        : visual.cardBorder;

    final content =
        padding != null ? Padding(padding: padding!, child: child) : child;

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: baseFill,
        borderRadius: radius,
        gradient: visual.cardTopSheen
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color.alphaBlend(
                    Colors.white.withValues(alpha: isDark ? 0.05 : 0.55),
                    baseFill,
                  ),
                  baseFill,
                ],
              )
            : null,
        border: borderColor.a > 0
            ? Border.all(color: borderColor, width: 1.0)
            : null,
        boxShadow: isDark
            ? (elevated && !visual.isOled
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.34),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : null)
            : [
                BoxShadow(
                  color: const Color(0xFF0F172A)
                      .withValues(alpha: elevated ? 0.07 : 0.04),
                  blurRadius: elevated ? 22 : 16,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: onTap != null
            ? InkWell(onTap: onTap, borderRadius: radius, child: content)
            : content,
      ),
    );
  }
}

/// Real BackdropFilter frosted-glass capsule / surface used for HyperOS 4
/// floating navigation bars, floating pills, and quick-action orbs.
class HyperFrostedGlass extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final double blurSigma;
  final Color? fillColor;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;

  const HyperFrostedGlass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(HyperTokens.pillRadius),
    ),
    this.blurSigma = 24.0,
    this.fillColor,
    this.borderColor,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final visual = HyperVisualTheme.of(context);
    final isDark = brightness == Brightness.dark;
    final effectiveFill = fillColor ?? visual.frostedFill;
    final effectiveBorder = borderColor ?? visual.frostedRim;

    return Container(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.10),
            blurRadius: 26,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: effectiveFill,
              borderRadius: borderRadius,
              border: Border.all(color: effectiveBorder, width: 1.0),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Circular translucent glass icon button matching HyperOS 4 system app headers
/// (or borderless matte dark circle in True OLED mode).
class HyperGlassIconButton extends StatelessWidget {
  final Widget icon;
  final String? tooltip;
  final VoidCallback onPressed;
  final double size;

  const HyperGlassIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    final visual = HyperVisualTheme.of(context);

    final button = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: visual.circleButtonFill,
        border: visual.circleButtonBorder.a > 0
            ? Border.all(color: visual.circleButtonBorder)
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onPressed();
          },
          customBorder: const CircleBorder(),
          child: Center(child: icon),
        ),
      ),
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

/// Data model for a single segment inside [HyperSegmentedControl].
class HyperSegment<T> {
  final T value;
  final String label;
  final IconData? icon;

  const HyperSegment({required this.value, required this.label, this.icon});
}

/// Overflow-proof HyperOS 4 frosted pill segmented control with a smooth
/// animated sliding active capsule.
class HyperSegmentedControl<T> extends StatelessWidget {
  final List<HyperSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final double height;

  const HyperSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.height = 44,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visual = HyperVisualTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final selectedIndex = segments
        .indexWhere((s) => s.value == selected)
        .clamp(0, segments.length - 1);

    final trackColor = visual.isOled
        ? visual.cardFill
        : (isDark
            ? Colors.white.withValues(alpha: 0.08)
            : const Color(0xFF0F172A).withValues(alpha: 0.06));
    final thumbColor = visual.isOled ? visual.dockActivePill : Colors.white;
    final activeFg = visual.isOled
        ? Colors.white
        : (isDark ? const Color(0xFF0D1117) : theme.colorScheme.primary);
    final inactiveFg = visual.isOled
        ? Colors.white.withValues(alpha: 0.56)
        : theme.colorScheme.onSurfaceVariant;

    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(HyperTokens.pillRadius),
        border: visual.isOled
            ? null
            : Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.09)
                    : const Color(0xFF0F172A).withValues(alpha: 0.05),
              ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final itemWidth =
              segments.isEmpty ? 0.0 : constraints.maxWidth / segments.length;

          return Stack(
            children: [
              if (segments.isNotEmpty)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: selectedIndex * itemWidth,
                  top: 0,
                  bottom: 0,
                  width: itemWidth,
                  child: Container(
                    decoration: BoxDecoration(
                      color: thumbColor,
                      borderRadius: BorderRadius.circular(
                        HyperTokens.pillRadius,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.28 : 0.08,
                          ),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
              Row(
                children: [
                  for (final seg in segments)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (seg.value != selected) {
                            HapticFeedback.selectionClick();
                          }
                          onChanged(seg.value);
                        },
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (seg.icon != null) ...[
                                    Icon(
                                      seg.icon,
                                      size: 16,
                                      color: seg.value == selected
                                          ? activeFg
                                          : inactiveFg,
                                    ),
                                    const SizedBox(width: 5),
                                  ],
                                  Text(
                                    seg.label,
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: seg.value == selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: seg.value == selected
                                          ? activeFg
                                          : inactiveFg,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Consistent HyperOS 4 bottom-sheet drag handle.
class HyperSheetHandle extends StatelessWidget {
  const HyperSheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Container(
        width: 38,
        height: 4.5,
        margin: const EdgeInsets.only(top: 10, bottom: 10),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.24)
              : const Color(0xFF0F172A).withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(HyperTokens.pillRadius),
        ),
      ),
    );
  }
}

/// Consistent HyperOS 4 section label (Settings & Dashboard style).
class HyperSectionLabel extends StatelessWidget {
  final String text;
  final EdgeInsetsGeometry padding;

  const HyperSectionLabel(
    this.text, {
    super.key,
    this.padding = const EdgeInsets.fromLTRB(6, 4, 6, 8),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

/// HyperOS 4 collapsible large header (Settings / Notes / Calendar style):
/// Displays an expansive bold display title at rest that smoothly glides into
/// a pinned frosted-glass toolbar bar on scroll, without overlapping actions.
class HyperSliverAppBar extends StatelessWidget {
  final String title;
  final List<Widget>? actions;
  final Widget? leading;
  final bool automaticallyImplyLeading;
  final double expandedHeight;
  final double toolbarHeight;

  /// Approximate width reserved on the right for [actions] when collapsed so
  /// the compact toolbar title never collides with trailing glass icon buttons.
  final double collapsedTrailingReserve;

  const HyperSliverAppBar({
    super.key,
    required this.title,
    this.actions,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.expandedHeight = 104,
    this.toolbarHeight = 58,
    this.collapsedTrailingReserve = 72,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visual = HyperVisualTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasBack =
        leading != null ||
        (automaticallyImplyLeading && Navigator.canPop(context));

    return SliverAppBar(
      pinned: true,
      expandedHeight: expandedHeight,
      toolbarHeight: toolbarHeight,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      automaticallyImplyLeading: automaticallyImplyLeading,
      leading: leading,
      actions: actions,
      flexibleSpace: LayoutBuilder(
        builder: (context, constraints) {
          final topInset = MediaQuery.of(context).padding.top;
          final minH = topInset + toolbarHeight;
          final maxH = topInset + expandedHeight;
          final denom = (maxH - minH).clamp(1.0, double.infinity);
          final t = ((maxH - constraints.maxHeight) / denom).clamp(0.0, 1.0);
          final glassOpacity = ((t - 0.15) / 0.85).clamp(0.0, 1.0);

          final leftPad = lerpDouble(20.0, hasBack ? 56.0 : 20.0, t)!;
          final rightPad = lerpDouble(20.0, collapsedTrailingReserve, t)!;
          final fontSize = lerpDouble(28.0, 19.5, t)!;
          final bottomPad = lerpDouble(10.0, (toolbarHeight - 25.0) / 2, t)!;

          return Stack(
            fit: StackFit.expand,
            children: [
              if (glassOpacity > 0.01)
                ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: 18 * glassOpacity,
                      sigmaY: 18 * glassOpacity,
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: visual.canvasBase.withValues(
                          alpha: (visual.isOled
                                  ? 0.88
                                  : (isDark ? 0.78 : 0.86)) *
                              glassOpacity,
                        ),
                        border: Border(
                          bottom: BorderSide(
                            color: HyperTokens.glassBorder(
                              theme.brightness,
                              opacity: (visual.isOled
                                      ? 0.06
                                      : (isDark ? 0.10 : 0.06)) *
                                  glassOpacity,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: leftPad,
                right: rightPad,
                bottom: bottomPad,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: fontSize,
                    fontWeight: FontWeight.w800,
                    letterSpacing: lerpDouble(-0.6, -0.3, t),
                    color: theme.colorScheme.onSurface,
                    height: 1.15,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
