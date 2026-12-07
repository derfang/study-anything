import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Shared WordDown-style deep indigo gradient scaffold with responsive
/// desktop width (`900` on Windows/desktop, `640` on mobile) and
/// Windows top AppBar padding.
class WordDownScaffold extends StatelessWidget {
  final Widget? titleWidget;
  final String? title;
  final List<Widget>? actions;
  final Widget? floatingActionButton;
  final Widget body;
  final double? maxWidth;
  final bool extendBodyBehindAppBar;

  const WordDownScaffold({
    super.key,
    this.titleWidget,
    this.title,
    this.actions,
    this.floatingActionButton,
    required this.body,
    this.maxWidth,
    this.extendBodyBehindAppBar = true,
  });

  static bool get isDesktop =>
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.linux;

  static double responsiveMaxWidth({double desktop = 900, double mobile = 640}) {
    return isDesktop ? desktop : mobile;
  }

  static BoxDecoration get backgroundGradient => const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0F172A),
            Color(0xFF1E1B4B), // Deep indigo
          ],
        ),
      );

  static BoxDecoration glassCardDecoration({
    Color? color,
    Color? borderColor,
    double radius = 16,
  }) =>
      BoxDecoration(
        color: color ?? Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: borderColor ?? Colors.white12,
        ),
      );

  static InputDecoration glassInputDecoration({
    required String label,
    String? hint,
    Widget? prefixIcon,
    Widget? suffixIcon,
  }) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(color: Colors.white70),
        hintStyle: const TextStyle(color: Colors.white38),
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.07),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.white12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.white12),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFF6366F1), width: 2),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final topPad = defaultTargetPlatform == TargetPlatform.windows ? 16.0 : 0.0;
    final effectiveWidth = maxWidth ?? responsiveMaxWidth();

    return Scaffold(
      extendBodyBehindAppBar: extendBodyBehindAppBar,
      floatingActionButton: floatingActionButton,
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(kToolbarHeight + topPad),
        child: Padding(
          padding: EdgeInsets.only(top: topPad),
          child: AppBar(
            title: titleWidget ??
                (title != null
                    ? Text(
                        title!,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.3,
                        ),
                      )
                    : null),
            backgroundColor: Colors.transparent,
            elevation: 0,
            actions: actions,
          ),
        ),
      ),
      body: Container(
        decoration: backgroundGradient,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: effectiveWidth),
              child: body,
            ),
          ),
        ),
      ),
    );
  }
}
