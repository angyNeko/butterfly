// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

/// Accent color used to visually distinguish required form inputs from optional
/// ones before submission (warm amber that contrasts cleanly with both the
/// primary focus highlight and the red validation error state).
Color hyperRequiredAccentColor(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
}

/// Builds a rich field label that appends a colored `*` indicator for required
/// inputs and shifts to [ColorScheme.error] when [hasError] is true.
Widget hyperFieldLabel(
  BuildContext context,
  String text, {
  bool required = false,
  bool hasError = false,
}) {
  final cs = Theme.of(context).colorScheme;
  if (!required && !hasError) return Text(text);
  final accent = hasError ? cs.error : hyperRequiredAccentColor(context);
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: Text(
          text,
          overflow: TextOverflow.ellipsis,
          style: hasError ? TextStyle(color: cs.error) : null,
        ),
      ),
      if (required)
        Text(
          ' *',
          style: TextStyle(
            color: accent,
            fontWeight: FontWeight.w800,
          ),
        ),
    ],
  );
}

/// Builds a consistent [InputDecoration] with:
/// - A colored `*` marker and subtle amber border tint when [required] is true,
///   so users can immediately tell required inputs apart from optional ones.
/// - A vivid red error border, label, and message when [hasError] is true
///   (typically set after tapping Save / Confirm with a missing value).
InputDecoration hyperInputDecoration(
  BuildContext context, {
  required String label,
  bool required = false,
  bool hasError = false,
  String? errorText,
  String? hintText,
  String? helperText,
  String? prefixText,
  String? suffixText,
  Widget? prefixIcon,
  Widget? suffixIcon,
  bool isDense = false,
}) {
  final cs = Theme.of(context).colorScheme;
  final requiredAccent = hyperRequiredAccentColor(context);
  final borderRadius = BorderRadius.circular(14);

  final enabledBorder = required && !hasError
      ? OutlineInputBorder(
          borderRadius: borderRadius,
          borderSide: BorderSide(
            color: requiredAccent.withValues(alpha: 0.45),
            width: 1.2,
          ),
        )
      : null;

  final errorBorder = OutlineInputBorder(
    borderRadius: borderRadius,
    borderSide: BorderSide(color: cs.error, width: 1.5),
  );

  final focusedErrorBorder = OutlineInputBorder(
    borderRadius: borderRadius,
    borderSide: BorderSide(color: cs.error, width: 2),
  );

  return InputDecoration(
    label: hyperFieldLabel(
      context,
      label,
      required: required,
      hasError: hasError,
    ),
    hintText: hintText,
    helperText: hasError ? null : helperText,
    helperMaxLines: 2,
    prefixText: prefixText,
    suffixText: suffixText,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    isDense: isDense,
    errorText: hasError ? (errorText ?? 'Required') : null,
    enabledBorder: enabledBorder,
    errorBorder: errorBorder,
    focusedErrorBorder: focusedErrorBorder,
  );
}

/// Subtle inline legend indicating that `*` marks required inputs.
class HyperRequiredLegend extends StatelessWidget {
  final String text;

  const HyperRequiredLegend({
    super.key,
    this.text = 'Required fields',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = hyperRequiredAccentColor(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '*',
          style: theme.textTheme.labelMedium?.copyWith(
            color: accent,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          text,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
