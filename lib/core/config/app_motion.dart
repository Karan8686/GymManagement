import 'dart:math' as math;

import 'package:animations/animations.dart';
import 'package:classes/core/config/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material3_expressive_loading_indicator/material3_expressive_loading_indicator.dart';

/// Centralized motion tokens and reduced-motion helpers.
abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 280);
  static const Duration route = Duration(milliseconds: 350);

  static const Curve standardCurve = Curves.easeOutCubic;
  static const Curve emphasizedCurve = Curves.easeInOutCubicEmphasized;

  /// Returns [Duration.zero] when platform reduced-motion is enabled.
  static Duration duration(BuildContext context, Duration base) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : base;
  }
}

/// Material 3 shared-axis page route honoring [AppMotion] and reduced motion.
class SharedAxisPageRoute<T> extends PageRouteBuilder<T> {
  SharedAxisPageRoute({
    required WidgetBuilder builder,
    SharedAxisTransitionType transitionType =
        SharedAxisTransitionType.horizontal,
    Color? fillColor,
    super.settings,
    super.fullscreenDialog,
  }) : super(
          transitionDuration: AppMotion.route,
          reverseTransitionDuration: AppMotion.route,
          pageBuilder: (context, animation, secondaryAnimation) =>
              builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            if (AppMotion.duration(context, AppMotion.route) == Duration.zero) {
              return child;
            }
            return SharedAxisTransition(
              animation: animation,
              secondaryAnimation: secondaryAnimation,
              transitionType: transitionType,
              fillColor: fillColor ?? Theme.of(context).scaffoldBackgroundColor,
              child: child,
            );
          },
        );

  @override
  Duration get transitionDuration {
    final navContext = navigator?.context;
    if (navContext != null) {
      return AppMotion.duration(navContext, AppMotion.route);
    }
    return super.transitionDuration;
  }

  @override
  Duration get reverseTransitionDuration {
    final navContext = navigator?.context;
    if (navContext != null) {
      return AppMotion.duration(navContext, AppMotion.route);
    }
    return super.reverseTransitionDuration;
  }
}

/// Subtle press-scale wrapper with optional tap handling and haptic feedback.
class TactileScale extends StatefulWidget {
  const TactileScale({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = 0.97,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;
  final bool haptic;

  @override
  State<TactileScale> createState() => _TactileScaleState();
}

class _TactileScaleState extends State<TactileScale> {
  bool _pressed = false;

  void _setPressed(bool pressed) {
    if (pressed && !_pressed) {
      if (widget.haptic) {
        HapticFeedback.selectionClick();
      }
      setState(() => _pressed = true);
    } else if (!pressed && _pressed) {
      setState(() => _pressed = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scaledChild = AnimatedScale(
      scale: _pressed ? widget.pressedScale : 1.0,
      duration: AppMotion.duration(context, const Duration(milliseconds: 100)),
      curve: AppMotion.standardCurve,
      child: widget.child,
    );

    if (widget.onTap != null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.onTap,
        child: scaledChild,
      );
    }

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: scaledChild,
    );
  }
}

/// Fades and slides [child] upward on mount with a capped index-based delay.
class StaggeredEntrance extends StatelessWidget {
  const StaggeredEntrance({
    super.key,
    required this.index,
    required this.child,
  });

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return child;
    }

    final clampedIndex = math.min(math.max(index, 0), 6);
    final delayMs = clampedIndex * 30;
    final totalMs = AppMotion.medium.inMilliseconds + delayMs;
    final delayFraction = delayMs / totalMs;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: totalMs),
      curve: Interval(delayFraction, 1.0, curve: AppMotion.standardCurve),
      child: child,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 12.h * (1 - value)),
            child: child,
          ),
        );
      },
    );
  }
}

/// Material 3 expressive morphing loading indicator styled for the app theme.
class ExpressiveLoader extends StatelessWidget {
  const ExpressiveLoader({
    super.key,
    this.size,
    this.color,
    this.semanticsLabel,
  });

  final double? size;
  final Color? color;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return ExpressiveLoadingIndicator(
      color: color ?? context.appColors.primary,
      constraints: size != null
          ? BoxConstraints.tightFor(width: size, height: size)
          : null,
      semanticsLabel: semanticsLabel,
    );
  }
}
