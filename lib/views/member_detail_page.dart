import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../viewmodels/member_viewmodel.dart';
import '../views/add_edit_member_page.dart';
import '../models/member.dart';

class MemberDetailPage extends StatelessWidget {
  final String studentId;

  const MemberDetailPage({super.key, required this.studentId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: Text(
          'Member Details',
          style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.w600),
        ),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1.h),
          child: Container(height: 1.h, color: Colors.grey[300]),
        ),
        actions: [
          Consumer<MemberViewModel>(
            builder: (context, viewModel, child) {
              final student = viewModel.getMemberById(studentId);
              if (student != null) {
                return PopupMenuButton<String>(
                  icon: Icon(Icons.more_vert, size: 24.w),
                  onSelected: (value) {
                    switch (value) {
                      case 'edit':
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                AddEditMemberPage(studentId: studentId),
                          ),
                        );
                        break;
                      case 'delete':
                        _showDeleteDialog(context, viewModel, student);
                        break;
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined, size: 20.w),
                          SizedBox(width: 12.w),
                          Text('Edit', style: TextStyle(fontSize: 14.sp)),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline,
                            size: 20.w,
                            color: Colors.red,
                          ),
                          SizedBox(width: 12.w),
                          Text(
                            'Delete',
                            style: TextStyle(
                              color: Colors.red,
                              fontSize: 14.sp,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
      body: Selector<MemberViewModel, Member?>(
        selector: (_, vm) => vm.getMemberById(studentId),
        builder: (context, student, _) {
          if (student == null) {
            return Center(
              child: Text(
                'Member not found',
                style: TextStyle(color: Colors.grey, fontSize: 14.sp),
              ),
            );
          }

          return _buildBody(context, student);
        },
      ),
    );
  }

  Widget _buildBody(BuildContext context, Member student) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(16.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(context, student),
          SizedBox(height: 20.h),
          _buildBasicInfo(context, student),
          SizedBox(height: 16.h),
          _buildMembershipInfo(context, student),
          SizedBox(height: 16.h),
          _buildWeightTrainingPlans(context, student),
          SizedBox(height: 16.h),
          _buildCardioPlans(context, student),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, Member student) {
    final now = DateTime.now();
    final expiryDate = student.membershipExpiryDate;
    final isExpired = expiryDate?.isBefore(now) ?? true;
    final daysRemaining = expiryDate?.difference(now).inDays;

    return Container(
      width: double.infinity,
      height: 260.h,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12.w),
        border: Border.all(color: Colors.grey[300]!),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.1),
            blurRadius: 4.w,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12.w),
            child: SizedBox.expand(
              child: student.imageUrl != null
                  ? CachedNetworkImage(
                      imageUrl: student.imageUrl!,
                      cacheKey:
                          'member_${student.data['Sr_No'] ?? student.id}_detail',
                      maxWidthDiskCache: 800,
                      maxHeightDiskCache: 800,
                      memCacheWidth: 600,
                      memCacheHeight: 600,
                      fit: BoxFit.cover,
                      fadeInDuration: const Duration(milliseconds: 300),
                      placeholder: (context, url) =>
                          _buildFallbackImage(isExpired),
                      errorWidget: (context, url, error) {
                        debugPrint(
                          '⚠️ Failed to load detail image: $url - Error: $error',
                        );
                        return _buildFallbackImage(isExpired);
                      },
                    )
                  : _buildFallbackImage(isExpired),
            ),
          ),
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12.w),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.2),
                    Colors.black.withValues(alpha: 0.5),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 16.h,
            left: 0,
            right: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  student.name,
                  style: TextStyle(
                    fontSize: 22.sp,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    shadows: [
                      Shadow(
                        color: Colors.black54,
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 8.h),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 14.w,
                    vertical: 6.h,
                  ),
                  decoration: BoxDecoration(
                    color: isExpired
                        ? Colors.red[900]!.withValues(alpha: 0.8)
                        : Colors.green[900]!.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(20.w),
                    border: Border.all(
                      color: isExpired ? Colors.red[300]! : Colors.green[300]!,
                      width: 1.w,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isExpired
                            ? Icons.warning_outlined
                            : Icons.check_circle_outline,
                        color: Colors.white,
                        size: 16.w,
                      ),
                      SizedBox(width: 6.w),
                      Text(
                        isExpired
                            ? 'Expired ${daysRemaining?.abs() ?? 0} days ago'
                            : '$daysRemaining ${daysRemaining == 1 ? "day" : "days"} remaining',
                        style: TextStyle(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFallbackImage(bool isExpired) {
    return Container(
      color: isExpired ? Colors.red[100] : Colors.green[100],
      child: Center(
        child: Icon(
          isExpired ? Icons.person_off : Icons.person,
          size: 60.w,
          color: isExpired ? Colors.red[700] : Colors.green[700],
        ),
      ),
    );
  }

  Widget _buildBasicInfo(BuildContext context, Member student) {
    final srNo = student.data['Sr_No']?.toString() ?? student.id;
    final phoneNo = student.data['Phone_No']?.toString() ?? '';

    return Container(
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8.w),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Basic Information',
            style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 16.h),
          _buildInfoRow('Serial Number', srNo),
          _buildInfoRow('Name', student.name),
          if (phoneNo.isNotEmpty) _buildInfoRow('Phone Number', phoneNo),
        ],
      ),
    );
  }

  Widget _buildMembershipInfo(BuildContext context, Member student) {
    final dateFormatter = DateFormat('d-M-yyyy');
    final startDate = student.joiningDate != null
        ? dateFormatter.format(student.joiningDate!)
        : 'Not set';
    final expiryDate = student.membershipExpiryDate != null
        ? dateFormatter.format(student.membershipExpiryDate!)
        : 'Not set';
    final paymentDate = student.paymentDate != null
        ? dateFormatter.format(student.paymentDate!)
        : 'Not set';
    final months = student.data['Months']?.toString() ?? 'Not set';

    return Container(
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8.w),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Membership Information',
            style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 16.h),
          _buildInfoRow('Start Date', startDate),
          _buildInfoRow('Payment Date', paymentDate),
          _buildInfoRow('Duration (Months)', months),
          _buildInfoRow('Expiry Date', expiryDate),
        ],
      ),
    );
  }

  Widget _buildWeightTrainingPlans(BuildContext context, Member student) {
    final plans = {
      'Monthly Plan': student.data['Weight_Month'],
      'Quarterly Plan': student.data['Weight_Quarterly'],
      'Half-Yearly Plan': student.data['Weight_HalfYear'],
      'Yearly Plan': student.data['Weight_Yearly'],
    };

    final hasData = plans.values.any(
      (v) => v != null && v.toString().isNotEmpty,
    );

    return Container(
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8.w),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.fitness_center, size: 20.w, color: Colors.blue[700]),
              SizedBox(width: 8.w),
              Text(
                'Weight Training Plans',
                style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          SizedBox(height: 16.h),
          if (!hasData)
            Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 8.h),
                child: Text(
                  'No weight training plans',
                  style: TextStyle(fontSize: 13.sp, color: Colors.grey[500]),
                ),
              ),
            )
          else
            Column(
              children: plans.entries
                  .where(
                    (e) => e.value != null && e.value.toString().isNotEmpty,
                  )
                  .map(
                    (e) =>
                        _buildPlanCard(e.key, e.value.toString(), Colors.blue),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildCardioPlans(BuildContext context, Member student) {
    final plans = {
      'Monthly Plan': student.data['Cardio_Weight_Month'],
      'Quarterly Plan': student.data['Cardio_Weight_Quarterly'],
      'Half-Yearly Plan': student.data['Cardio_Weight_HalfYear'],
      'Yearly Plan': student.data['Cardio_Weight_Yearly'],
    };

    final hasData = plans.values.any(
      (v) => v != null && v.toString().isNotEmpty,
    );

    return Container(
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8.w),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.directions_run, size: 20.w, color: Colors.orange[700]),
              SizedBox(width: 8.w),
              Text(
                'Cardio + Weight Training Plans',
                style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          SizedBox(height: 16.h),
          if (!hasData)
            Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 8.h),
                child: Text(
                  'No cardio plans',
                  style: TextStyle(fontSize: 13.sp, color: Colors.grey[500]),
                ),
              ),
            )
          else
            Column(
              children: plans.entries
                  .where(
                    (e) => e.value != null && e.value.toString().isNotEmpty,
                  )
                  .map(
                    (e) => _buildPlanCard(
                      e.key,
                      e.value.toString(),
                      Colors.orange,
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildPlanCard(String title, String value, MaterialColor baseColor) {
    return Container(
      margin: EdgeInsets.only(bottom: 8.h),
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: baseColor[50],
        borderRadius: BorderRadius.circular(6.w),
        border: Border.all(color: baseColor[200]!),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 14.sp,
              fontWeight: FontWeight.w500,
              color: baseColor[900],
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 14.sp,
              fontWeight: FontWeight.w600,
              color: baseColor[700],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140.w,
            child: Text(
              label,
              style: TextStyle(fontSize: 13.sp, color: Colors.grey[600]),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? 'Not set' : value,
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.w500,
                color: Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showDeleteDialog(
    BuildContext context,
    MemberViewModel viewModel,
    Member student,
  ) {
    final TextEditingController confirmController = TextEditingController();
    String? errorText;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (builderContext, setDialogState) => AlertDialog(
          title: Text('Delete Member', style: TextStyle(fontSize: 18.sp)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This will permanently delete ${student.name}.\n\n'
                'Type "${student.name}" to confirm:',
                style: TextStyle(fontSize: 14.sp),
              ),
              SizedBox(height: 12.h),
              TextField(
                controller: confirmController,
                decoration: InputDecoration(
                  hintText: 'Type member name here',
                  hintStyle: TextStyle(
                    fontSize: 13.sp,
                    color: Colors.grey[400],
                  ),
                  errorText: errorText,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6.w),
                  ),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 10.h,
                  ),
                ),
                style: TextStyle(fontSize: 14.sp),
                autofocus: true,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('Cancel', style: TextStyle(fontSize: 14.sp)),
            ),
            ElevatedButton(
              onPressed: () async {
                if (confirmController.text.trim() != student.name) {
                  setDialogState(() {
                    errorText =
                        'Name does not match. Please type "${student.name}" exactly.';
                  });
                  return;
                }
                try {
                  await viewModel.deleteMember(student.id);
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                    Navigator.pop(context);
                  }
                } catch (e) {
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Failed to delete: $e')),
                    );
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              child: Text('Delete', style: TextStyle(fontSize: 14.sp)),
            ),
          ],
        ),
      ),
    );
  }
}
