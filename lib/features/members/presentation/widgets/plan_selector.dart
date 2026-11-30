import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/config/gym_plans.dart';

/// Selectable 2-column grid of all 8 [GymPlans] options, returning the selected
/// plan key, fee, and duration in months.
class PlanSelector extends StatelessWidget {
  final String? selectedPlanKey;
  final void Function(String planKey, double fee, int months) onPlanSelected;

  const PlanSelector({
    super.key,
    required this.selectedPlanKey,
    required this.onPlanSelected,
  });

  @override
  Widget build(BuildContext context) {
    final spacing = 8.w;

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = (constraints.maxWidth - spacing) / 2;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: GymPlans.all.map((plan) {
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

    return Material(
      color: isSelected
          ? AppTheme.primary.withValues(alpha: 0.12)
          : AppTheme.surfaceContainer,
      borderRadius: BorderRadius.circular(8.w),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8.w),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 10.h),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8.w),
            border: Border.all(
              color: isSelected
                  ? AppTheme.primary
                  : Colors.white.withValues(alpha: 0.1),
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
                            ? AppTheme.primary
                            : AppTheme.mutedText,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (isSelected)
                    Icon(
                      Icons.check_circle,
                      size: 14.w,
                      color: AppTheme.primary,
                    ),
                ],
              ),
              SizedBox(height: 4.h),
              Text(
                durationLabel,
                style: TextStyle(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                '₹${plan.fee.toInt()}',
                style: GoogleFonts.anton(
                  fontSize: 17.sp,
                  letterSpacing: 0.5,
                  color: isSelected ? AppTheme.primary : AppTheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
