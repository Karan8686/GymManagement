import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/config/app_motion.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/config/gym_plans.dart';
import '../../../plans/presentation/providers/plan_providers.dart';

/// Selectable 2-column grid of active [GymPlan] options, returning the selected
/// plan key, fee, and duration in months.
class PlanSelector extends ConsumerWidget {
  final String? selectedPlanKey;
  final void Function(String planKey, double fee, int months) onPlanSelected;
  final List<GymPlan>? plans;

  const PlanSelector({
    super.key,
    required this.selectedPlanKey,
    required this.onPlanSelected,
    this.plans,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    List<GymPlan> effectivePlans = plans ?? ref.watch(activePlansProvider);
    if (plans == null &&
        selectedPlanKey != null &&
        !effectivePlans.any((p) => p.key == selectedPlanKey)) {
      final allPlans = ref.watch(plansProvider).valueOrNull ?? GymPlans.all;
      final archived = GymPlans.byKey(selectedPlanKey!, plans: allPlans);
      if (archived != null) {
        effectivePlans = [...effectivePlans, archived];
      }
    }
    final spacing = 8.w;

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = (constraints.maxWidth - spacing) / 2;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: effectivePlans.map((plan) {
            final isSelected = plan.key == selectedPlanKey;
            return SizedBox(
              width: itemWidth,
              child: _PlanCard(
                plan: plan,
                isSelected: isSelected,
                onTap: () => onPlanSelected(plan.key, plan.fee, plan.months),
              ),
            );
          }).toList(growable: false),
        );
      },
    );
  }
}

class _PlanCard extends StatelessWidget {
  final GymPlan plan;
  final bool isSelected;
  final VoidCallback onTap;

  const _PlanCard({
    required this.plan,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final durationLabel =
        '${plan.months} ${plan.months == 1 ? 'Month' : 'Months'}';
    final fastDuration = AppMotion.duration(context, AppMotion.fast);

    return TactileScale(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8.w),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8.w),
          child: AnimatedContainer(
            duration: fastDuration,
            curve: AppMotion.standardCurve,
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 10.h),
            decoration: BoxDecoration(
              color: isSelected
                  ? context.appColors.primary.withValues(alpha: 0.12)
                  : context.appColors.surfaceContainer,
              borderRadius: BorderRadius.circular(8.w),
              border: Border.all(
                color: isSelected
                    ? context.appColors.primary
                    : context.appColors.subtleBorder,
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        plan.category.toUpperCase(),
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 9.sp,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                          color: isSelected
                              ? context.appColors.primary
                              : context.appColors.mutedText,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: fastDuration,
                      switchInCurve: AppMotion.standardCurve,
                      switchOutCurve: AppMotion.standardCurve,
                      child: isSelected
                          ? Icon(
                              Icons.check_circle,
                              key: const ValueKey('selected'),
                              size: 14.w,
                              color: context.appColors.primary,
                            )
                          : SizedBox(
                              key: const ValueKey('unselected'),
                              width: 14.w,
                              height: 14.w,
                            ),
                    ),
                  ],
                ),
                SizedBox(height: 4.h),
                Text(
                  durationLabel,
                  style: TextStyle(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w600,
                    color: context.appColors.onSurface,
                  ),
                ),
                SizedBox(height: 4.h),
                Text(
                  '₹${plan.fee == plan.fee.roundToDouble() ? plan.fee.toInt() : plan.fee.toStringAsFixed(2)}',
                  style: GoogleFonts.anton(
                    fontSize: 17.sp,
                    letterSpacing: 0.5,
                    color: isSelected ? context.appColors.primary : context.appColors.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
