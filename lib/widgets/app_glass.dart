import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme/app_style.dart';

/// One optical surface. Do not paint an opaque panel behind this widget.
class AppGlass extends StatelessWidget {
  const AppGlass({
    super.key,
    required this.child,
    this.radius = 24,
    this.padding,
    this.width,
    this.height,
    this.chrome = false,
    this.enabled = true,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;
  final bool chrome;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) {
      return SizedBox(
        width: width,
        height: height,
        child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
      );
    }
    return GlassContainer(
      useOwnLayer: true,
      // Refraction belongs to floating controls. Scrolling content uses the
      // cheaper clear surface and never refracts its own text.
      quality: chrome ? GlassQuality.premium : GlassQuality.minimal,
      settings: LiquidGlassSettings.ios27Light.copyWith(
        bodyMode: GlassBodyMode.clear,
        glassColor: Colors.white.withValues(alpha: chrome ? 0.035 : 0.055),
        blur: chrome ? 0.6 : 1.8,
        // The regular preset also contains a second, broad frost pass. Disable
        // that cloud so lowering the tint actually yields clear glass.
        frost: 0,
        frostOpacity: 0,
        frostClamp: 0,
        frostWeight: 1,
        blurWeight: 1,
        saturation: 1.05,
        thickness: chrome ? 18 : 6,
        rimShade: 0.22,
        rimLight: 0.65,
        bodyShade: 0,
        // The lightweight surface needs its own subtle edge highlight; its
        // fill stays clear instead of using opacity to define the boundary.
        lightIntensity: chrome ? 0 : 0.12,
        shadow: const [
          BoxShadow(
            color: Color(0x08182840),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      shape: LiquidRoundedSuperellipse(borderRadius: radius),
      clipBehavior: Clip.antiAlias,
      width: width,
      height: height,
      padding: padding,
      child: child,
    );
  }
}

/// A shared backdrop gives the clear surfaces something to transmit, without
/// stacking a separate opaque gradient in every tab.
class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child});
  static Color get backgroundColor => AppColors.groupedBackground;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(color: backgroundColor, child: child);
  }
}

/// Stable reading surface. Optical effects are reserved for floating controls.
class AppContentSurface extends StatelessWidget {
  const AppContentSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}
