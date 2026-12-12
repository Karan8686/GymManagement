import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/config/app_motion.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/config/gym_plans.dart';
import '../../../../core/supabase/result.dart';
import '../providers/plan_providers.dart';

/// Admin screen for viewing, creating, editing, and archiving membership plans.
class ManagePlansScreen extends ConsumerStatefulWidget {
  const ManagePlansScreen({super.key});

  @override
  ConsumerState<ManagePlansScreen> createState() => _ManagePlansScreenState();
}

class _ManagePlansScreenState extends ConsumerState<ManagePlansScreen> {
  final Set<String> _togglingIds = <String>{};
  bool _isRetrying = false;

  Future<void> _retryLoadPlans() async {
    if (_isRetrying) return;
    setState(() => _isRetrying = true);
    try {
      await ref.read(plansProvider.notifier).refresh();
    } finally {
      if (mounted) {
        setState(() => _isRetrying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final plansAsync = ref.watch(plansProvider);

    return Scaffold(
      backgroundColor: context.appColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'MEMBERSHIP PLANS',
          style: GoogleFonts.anton(
            fontSize: 20.sp,
            letterSpacing: 1.5,
            color: context.appColors.primary,
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: context.appColors.primary,
        foregroundColor: context.appColors.onPrimary,
        onPressed: () => _openPlanSheet(
          context,
          ref,
          nextSortOrder: (plansAsync.valueOrNull?.length ?? 0) + 1,
          existingKeys:
              plansAsync.valueOrNull?.map((p) => p.key.toLowerCase()).toSet() ??
                  const {},
        ),
        icon: Icon(Icons.add, size: 20.w),
        label: Text(
          'NEW PLAN',
          style: GoogleFonts.anton(fontSize: 13.sp, letterSpacing: 1),
        ),
      ),
      body: plansAsync.when(
        loading: () => Center(
          child: CircularProgressIndicator(color: context.appColors.primary),
        ),
        error: (err, _) => Center(
          child: Padding(
            padding: EdgeInsets.all(24.w),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, color: context.appColors.error, size: 36.w),
                SizedBox(height: 12.h),
                Text(
                  'Failed to load plans',
                  style: GoogleFonts.anton(fontSize: 16.sp, color: context.appColors.onSurface),
                ),
                SizedBox(height: 8.h),
                ElevatedButton(
                  onPressed: _isRetrying ? null : _retryLoadPlans,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.appColors.primary,
                    foregroundColor: context.appColors.onPrimary,
                  ),
                  child: _isRetrying
                      ? SizedBox(
                          width: 16.w,
                          height: 16.w,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: context.appColors.onPrimary,
                          ),
                        )
                      : const Text('RETRY'),
                ),
              ],
            ),
          ),
        ),
        data: (plans) {
          final activePlans =
              plans.where((p) => p.isActive).toList(growable: false);
          final archivedPlans =
              plans.where((p) => !p.isActive).toList(growable: false);

          return RefreshIndicator(
            color: context.appColors.primary,
            backgroundColor: context.appColors.surfaceContainer,
            onRefresh: () => ref.read(plansProvider.notifier).refresh(),
            child: ListView(
              padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 96.h),
              children: [
                _SectionHeader(
                  title: 'ACTIVE PLANS (${activePlans.length})',
                  color: context.appColors.primary,
                ),
                SizedBox(height: 8.h),
                if (activePlans.isEmpty)
                  const _EmptySectionCard(
                    message: 'No active plans. Tap NEW PLAN to add one.',
                  )
                else
                  ...activePlans.map(
                    (plan) {
                      final toggleKey =
                          (plan.id != null && plan.id!.isNotEmpty)
                              ? plan.id!
                              : plan.key;
                      return _PlanListTile(
                        plan: plan,
                        onEdit: () =>
                            _openPlanSheet(context, ref, existing: plan),
                        onToggleActive: _togglingIds.contains(toggleKey)
                            ? null
                            : () => _toggleActive(plan),
                      );
                    },
                  ),
                if (archivedPlans.isNotEmpty) ...[
                  SizedBox(height: 20.h),
                  _SectionHeader(
                    title: 'ARCHIVED PLANS (${archivedPlans.length})',
                    color: context.appColors.mutedText,
                  ),
                  SizedBox(height: 8.h),
                  ...archivedPlans.map(
                    (plan) {
                      final toggleKey =
                          (plan.id != null && plan.id!.isNotEmpty)
                              ? plan.id!
                              : plan.key;
                      return _PlanListTile(
                        plan: plan,
                        onEdit: () =>
                            _openPlanSheet(context, ref, existing: plan),
                        onToggleActive: _togglingIds.contains(toggleKey)
                            ? null
                            : () => _toggleActive(plan),
                      );
                    },
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _toggleActive(GymPlan plan) async {
    final toggleKey =
        (plan.id != null && plan.id!.isNotEmpty) ? plan.id! : plan.key;
    if (_togglingIds.contains(toggleKey)) return;
    setState(() => _togglingIds.add(toggleKey));
    try {
      final result =
          await ref.read(plansProvider.notifier).togglePlanActive(plan);
      if (!mounted) return;
      result.when(
        success: (updated) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: context.appColors.surfaceContainer,
              content: Text(
                updated.isActive
                    ? '${updated.label} reactivated'
                    : '${updated.label} archived',
                style: TextStyle(color: context.appColors.onSurface),
              ),
            ),
          );
        },
        failure: (failure) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: context.appColors.surfaceContainer,
              content: Text(
                failure.message,
                style: TextStyle(color: context.appColors.error),
              ),
            ),
          );
        },
      );
    } finally {
      if (mounted) {
        setState(() => _togglingIds.remove(toggleKey));
      }
    }
  }

  Future<void> _openPlanSheet(
    BuildContext context,
    WidgetRef ref, {
    GymPlan? existing,
    int nextSortOrder = 1,
    Set<String> existingKeys = const {},
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.appColors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16.w)),
      ),
      builder: (_) => _PlanFormSheet(
        existing: existing,
        defaultSortOrder: existing?.sortOrder ?? nextSortOrder,
        existingKeys: existingKeys,
        onSave: (plan) async {
          final notifier = ref.read(plansProvider.notifier);
          return existing == null
              ? notifier.createPlan(plan)
              : notifier.updatePlan(plan);
        },
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final Color color;

  const _SectionHeader({required this.title, required this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: GoogleFonts.jetBrainsMono(
        fontSize: 11.sp,
        fontWeight: FontWeight.bold,
        letterSpacing: 1,
        color: color,
      ),
    );
  }
}

class _EmptySectionCard extends StatelessWidget {
  final String message;

  const _EmptySectionCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: context.appColors.surfaceContainer,
        borderRadius: BorderRadius.circular(8.w),
        border: Border.all(color: context.appColors.subtleBorder),
      ),
      child: Text(
        message,
        style: TextStyle(color: context.appColors.mutedText, fontSize: 13.sp),
      ),
    );
  }
}

class _PlanListTile extends StatelessWidget {
  final GymPlan plan;
  final VoidCallback onEdit;
  final VoidCallback? onToggleActive;

  const _PlanListTile({
    required this.plan,
    required this.onEdit,
    required this.onToggleActive,
  });

  @override
  Widget build(BuildContext context) {
    final durationLabel =
        '${plan.months} ${plan.months == 1 ? 'Month' : 'Months'}';

    return Padding(
      padding: EdgeInsets.only(bottom: 10.h),
      child: TactileScale(
        child: Container(
          padding: EdgeInsets.all(14.w),
          decoration: BoxDecoration(
            color: plan.isActive
                ? context.appColors.surfaceContainer
                : context.appColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10.w),
            border: Border.all(
              color: plan.isActive
                  ? context.appColors.subtleBorder
                  : context.appColors.divider,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8.w,
                            vertical: 3.h,
                          ),
                          decoration: BoxDecoration(
                            color: plan.isActive
                                ? context.appColors.primary.withValues(alpha: 0.14)
                                : context.appColors.subtleBorder,
                            borderRadius: BorderRadius.circular(4.w),
                          ),
                          child: Text(
                            plan.category.toUpperCase(),
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 9.sp,
                              fontWeight: FontWeight.bold,
                              color: plan.isActive
                                  ? context.appColors.primary
                                  : context.appColors.mutedText,
                            ),
                          ),
                        ),
                        SizedBox(width: 8.w),
                        Text(
                          durationLabel,
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 10.sp,
                            color: context.appColors.mutedText,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 6.h),
                    Text(
                      plan.label,
                      style: TextStyle(
                        fontSize: 15.sp,
                        fontWeight: FontWeight.w600,
                        color: plan.isActive ? context.appColors.onSurface : context.appColors.mutedText,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      'Key: ${plan.key}',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10.sp,
                        color: context.appColors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 12.w),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '₹${plan.fee == plan.fee.roundToDouble() ? plan.fee.toInt() : plan.fee.toStringAsFixed(2)}',
                    style: GoogleFonts.anton(
                      fontSize: 20.sp,
                      color:
                          plan.isActive ? context.appColors.primary : context.appColors.mutedText,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Edit Plan',
                        visualDensity: VisualDensity.compact,
                        onPressed: onEdit,
                        icon: Icon(
                          Icons.edit_outlined,
                          size: 18.w,
                          color: context.appColors.mutedText,
                        ),
                      ),
                      IconButton(
                        tooltip: plan.isActive ? 'Archive Plan' : 'Reactivate Plan',
                        visualDensity: VisualDensity.compact,
                        onPressed: onToggleActive,
                        icon: Icon(
                          plan.isActive
                              ? Icons.archive_outlined
                              : Icons.unarchive_outlined,
                          size: 18.w,
                          color: plan.isActive
                              ? context.appColors.mutedText
                              : context.appColors.primary,
                        ),
                      ),
                    ],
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

class _PlanFormSheet extends StatefulWidget {
  final GymPlan? existing;
  final int defaultSortOrder;
  final Set<String> existingKeys;
  final Future<Result<GymPlan>> Function(GymPlan plan) onSave;

  const _PlanFormSheet({
    required this.existing,
    required this.defaultSortOrder,
    required this.existingKeys,
    required this.onSave,
  });

  @override
  State<_PlanFormSheet> createState() => _PlanFormSheetState();
}

class _PlanFormSheetState extends State<_PlanFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelController;
  late final TextEditingController _keyController;
  late final TextEditingController _categoryController;
  late final TextEditingController _feeController;
  late final TextEditingController _monthsController;
  late final TextEditingController _sortOrderController;
  bool _isSaving = false;
  bool _keyManuallyEdited = false;
  String? _errorText;

  late final String _initialLabel;
  late final String _initialCategory;
  late final String _initialFee;
  late final String _initialMonths;
  late final String _initialSortOrder;

  bool get _hasChanges {
    if (widget.existing == null) return true;
    return _labelController.text.trim() != _initialLabel.trim() ||
        _categoryController.text.trim() != _initialCategory.trim() ||
        _feeController.text.trim() != _initialFee.trim() ||
        _monthsController.text.trim() != _initialMonths.trim() ||
        _sortOrderController.text.trim() != _initialSortOrder.trim();
  }

  void _onFieldChanged() {
    if (widget.existing != null && mounted) {
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _labelController = TextEditingController(text: existing?.label ?? '')
      ..addListener(_onFieldChanged);
    _keyController = TextEditingController(text: existing?.key ?? '');
    _categoryController =
        TextEditingController(text: existing?.category ?? 'Weight')
          ..addListener(_onFieldChanged);
    _feeController = TextEditingController(
      text: existing != null
          ? (existing.fee == existing.fee.roundToDouble()
              ? existing.fee.toInt().toString()
              : existing.fee.toString())
          : '',
    )..addListener(_onFieldChanged);
    _monthsController = TextEditingController(
      text: existing != null ? existing.months.toString() : '1',
    )..addListener(_onFieldChanged);
    _sortOrderController = TextEditingController(
      text: widget.defaultSortOrder.toString(),
    )..addListener(_onFieldChanged);
    _keyManuallyEdited = existing != null;

    _initialLabel = _labelController.text;
    _initialCategory = _categoryController.text;
    _initialFee = _feeController.text;
    _initialMonths = _monthsController.text;
    _initialSortOrder = _sortOrderController.text;
  }

  @override
  void dispose() {
    _labelController.dispose();
    _keyController.dispose();
    _categoryController.dispose();
    _feeController.dispose();
    _monthsController.dispose();
    _sortOrderController.dispose();
    super.dispose();
  }

  void _syncKeyFromLabel(String label) {
    if (_keyManuallyEdited || widget.existing != null) return;
    final sanitized = label
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    _keyController.text = sanitized;
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    final plan = GymPlan(
      id: widget.existing?.id,
      key: _keyController.text.trim(),
      label: _labelController.text.trim(),
      category: _categoryController.text.trim(),
      fee: double.parse(_feeController.text.trim()),
      months: int.parse(_monthsController.text.trim()),
      isActive: widget.existing?.isActive ?? true,
      sortOrder: int.tryParse(_sortOrderController.text.trim()) ??
          widget.defaultSortOrder,
    );

    final result = await widget.onSave(plan);
    if (!mounted) return;

    result.when(
      success: (_) => Navigator.of(context).pop(),
      failure: (failure) {
        setState(() {
          _isSaving = false;
          _errorText = failure.message;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, bottomInset + 20.h),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isEditing ? 'EDIT PLAN' : 'NEW MEMBERSHIP PLAN',
                style: GoogleFonts.anton(
                  fontSize: 18.sp,
                  letterSpacing: 1.2,
                  color: context.appColors.primary,
                ),
              ),
              SizedBox(height: 16.h),
              _buildField(
                controller: _labelController,
                label: 'Plan Label',
                hint: 'e.g. Personal Training Monthly',
                onChanged: _syncKeyFromLabel,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Label is required' : null,
              ),
              SizedBox(height: 12.h),
              _buildField(
                controller: _keyController,
                label: 'Plan Key',
                hint: 'e.g. PT_Monthly',
                readOnly: isEditing,
                onChanged: (_) => _keyManuallyEdited = true,
                validator: (v) {
                  final text = v?.trim() ?? '';
                  if (text.isEmpty) return 'Key is required';
                  if (!RegExp(r'^[A-Za-z0-9_]+$').hasMatch(text)) {
                    return 'Use letters, numbers, and underscores only';
                  }
                  if (!isEditing &&
                      widget.existingKeys.contains(text.toLowerCase())) {
                    return 'A plan with this key already exists';
                  }
                  return null;
                },
              ),
              SizedBox(height: 12.h),
              _buildField(
                controller: _categoryController,
                label: 'Category',
                hint: 'e.g. Weight or Cardio + Weight',
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Category is required'
                    : null,
              ),
              SizedBox(height: 12.h),
              Row(
                children: [
                  Expanded(
                    child: _buildField(
                      controller: _feeController,
                      label: 'Fee (₹)',
                      hint: '600',
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      validator: (v) {
                        final parsed = double.tryParse(v?.trim() ?? '');
                        if (parsed == null || parsed < 0) {
                          return 'Enter fee >= 0';
                        }
                        return null;
                      },
                    ),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: _buildField(
                      controller: _monthsController,
                      label: 'Months',
                      hint: '1',
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        final parsed = int.tryParse(v?.trim() ?? '');
                        if (parsed == null || parsed < 1 || parsed > 120) {
                          return 'Enter 1–120';
                        }
                        return null;
                      },
                    ),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: _buildField(
                      controller: _sortOrderController,
                      label: 'Order',
                      hint: '1',
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        final text = v?.trim() ?? '';
                        if (text.isEmpty) return null;
                        final parsed = int.tryParse(text);
                        if (parsed == null || parsed < 0) {
                          return 'Enter >= 0';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              if (_errorText != null) ...[
                SizedBox(height: 10.h),
                Text(
                  _errorText!,
                  style: TextStyle(color: context.appColors.error, fontSize: 12.sp),
                ),
              ],
              SizedBox(height: 20.h),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed:
                      (!_isSaving && (!isEditing || _hasChanges))
                          ? _submit
                          : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        (!_isSaving && (!isEditing || _hasChanges))
                            ? context.appColors.primary
                            : context.appColors.surfaceContainerHighest,
                    foregroundColor: context.appColors.onPrimary,
                    disabledBackgroundColor: context.appColors.surfaceContainerHighest,
                    disabledForegroundColor: context.appColors.mutedText,
                    padding: EdgeInsets.symmetric(vertical: 14.h),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8.w),
                    ),
                  ),
                  child: _isSaving
                      ? SizedBox(
                          height: 18.w,
                          width: 18.w,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: context.appColors.onPrimary,
                          ),
                        )
                      : Text(
                          isEditing ? 'SAVE CHANGES' : 'CREATE PLAN',
                          style: GoogleFonts.anton(
                            fontSize: 14.sp,
                            letterSpacing: 1,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String hint,
    bool readOnly = false,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      readOnly: readOnly,
      keyboardType: keyboardType,
      onChanged: onChanged,
      validator: validator,
      style: TextStyle(
        color: readOnly ? context.appColors.mutedText : context.appColors.onSurface,
        fontSize: 14.sp,
      ),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: GoogleFonts.jetBrainsMono(
          fontSize: 11.sp,
          color: context.appColors.mutedText,
        ),
        hintStyle: TextStyle(color: context.appColors.mutedText, fontSize: 13.sp),
        filled: true,
        fillColor: context.appColors.surfaceContainer,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8.w),
          borderSide: BorderSide(color: context.appColors.subtleBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8.w),
          borderSide: BorderSide(color: context.appColors.subtleBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8.w),
          borderSide: BorderSide(color: context.appColors.primary),
        ),
      ),
    );
  }
}
