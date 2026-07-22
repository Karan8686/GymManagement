import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/member.dart';
import '../views/add_edit_member_page.dart';

class MemberCardWidget extends StatefulWidget {
  final Member student;
  final VoidCallback onViewDetails;

  const MemberCardWidget({
    super.key,
    required this.student,
    required this.onViewDetails,
  });

  @override
  State<MemberCardWidget> createState() => _MemberCardWidgetState();
}

class _MemberCardWidgetState extends State<MemberCardWidget> {
  bool _isExpanded = false;

  String _getMembershipType(Member member) {
    final feeCols = [
      'Weight_Month',
      'Weight_Quarterly',
      'Weight_HalfYear',
      'Weight_Yearly',
      'Cardio_Weight_Month',
      'Cardio_Weight_Quarterly',
      'Cardio_Weight_HalfYear',
      'Cardio_Weight_Yearly',
    ];

    for (var col in feeCols) {
      final value = member.data[col]?.toString().trim();
      if (value != null && value.isNotEmpty && value != '0') {
        return _formatPlanName(col);
      }
    }
    return 'N/A';
  }

  String _formatPlanName(String raw) {
    return raw
        .replaceAll('_', ' ')
        .replaceAll('Weight', 'Wt')
        .replaceAll('Cardio', 'C')
        .replaceAll('Month', '1M')
        .replaceAll('Quarterly', '3M')
        .replaceAll('HalfYear', '6M')
        .replaceAll('Yearly', '12M');
  }

  Widget _buildInitialsAvatar(String name, bool isExpired) {
    return Container(
      color: isExpired ? Colors.red[100] : Colors.green[100],
      child: Center(
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : '?',
          style: TextStyle(
            fontSize: 14.sp,
            color: isExpired ? Colors.red[700] : Colors.green[700],
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Color _getNameColor(int? remainingDays) {
    if (remainingDays == null) return Colors.black87;
    if (remainingDays < 0) return Colors.red[700]!;
    if (remainingDays <= 7) return Colors.orange[700]!;
    return Colors.green[700]!;
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'N/A';
    return '${date.day}-${date.month}-${date.year}';
  }

  String _getDaysRemainingText(int? remainingDays) {
    if (remainingDays == null) return 'N/A';
    if (remainingDays < 0) {
      return 'Expired ${(-remainingDays)}d ago';
    } else if (remainingDays == 0) {
      return 'Expires today';
    } else {
      return '$remainingDays ${remainingDays == 1 ? "day" : "days"} left';
    }
  }

  Widget _buildInfoItem(String label, String value, Color valueColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11.sp, color: Colors.grey[600]),
        ),
        SizedBox(height: 2.h),
        Text(
          value,
          style: TextStyle(
            fontSize: 13.sp,
            fontWeight: FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final remainingDays = widget.student.membershipExpiryDate
        ?.difference(now)
        .inDays;
    final isExpired = remainingDays != null && remainingDays < 0;
    final imageUrl = widget.student.imageUrl;
    final membershipType = _getMembershipType(widget.student);
    final daysRemainingText = _getDaysRemainingText(remainingDays);

    return Container(
      margin: EdgeInsets.only(bottom: 10.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6.w),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () {
              setState(() {
                _isExpanded = !_isExpanded;
              });
            },
            child: Padding(
              padding: EdgeInsets.all(12.w),
              child: Row(
                children: [
                  SizedBox(
                    width: 60.w,
                    height: 60.w,
                    child: ClipOval(
                      child: imageUrl != null
                          ? CachedNetworkImage(
                              imageUrl: imageUrl,
                              cacheKey:
                                  'member_${widget.student.data['Sr_No'] ?? widget.student.id}_thumb',
                              maxWidthDiskCache: 200,
                              maxHeightDiskCache: 200,
                              memCacheWidth: 200,
                              memCacheHeight: 200,
                              fit: BoxFit.cover,
                              fadeInDuration: const Duration(milliseconds: 200),
                              placeholder: (context, url) =>
                                  _buildInitialsAvatar(
                                    widget.student.name,
                                    isExpired,
                                  ),
                              errorWidget: (context, url, error) {
                                debugPrint(
                                  '⚠️ Failed to load image: $url - Error: $error',
                                );
                                return _buildInitialsAvatar(
                                  widget.student.name,
                                  isExpired,
                                );
                              },
                            )
                          : _buildInitialsAvatar(
                              widget.student.name,
                              isExpired,
                            ),
                    ),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.student.name,
                          style: TextStyle(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.w600,
                            color: Colors.black87,
                          ),
                        ),
                        SizedBox(height: 2.h),
                        Text(
                          membershipType,
                          style: TextStyle(
                            fontSize: 12.sp,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 28.w,
                        height: 28.w,
                        child: InkWell(
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => AddEditMemberPage(
                                  studentId: widget.student.id,
                                ),
                              ),
                            );
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.grey[100],
                              borderRadius: BorderRadius.circular(4.w),
                            ),
                            child: Icon(
                              Icons.edit_outlined,
                              size: 16.w,
                              color: Colors.black54,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 4.w),
                      SizedBox(
                        width: 28.w,
                        height: 28.w,
                        child: InkWell(
                          onTap: widget.onViewDetails,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.grey[100],
                              borderRadius: BorderRadius.circular(4.w),
                            ),
                            child: Icon(
                              Icons.arrow_forward_ios,
                              size: 12.w,
                              color: Colors.black54,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_isExpanded) ...[
            SizedBox(height: 10.h),
            Divider(color: Colors.grey[300], height: 1.h),
            SizedBox(height: 10.h),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 12.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _buildInfoItem(
                          'Days Remaining',
                          daysRemainingText,
                          _getNameColor(remainingDays),
                        ),
                      ),
                      Expanded(
                        child: _buildInfoItem(
                          'Expiry Date',
                          _formatDate(widget.student.membershipExpiryDate),
                          Colors.grey[700]!,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 6.h),
                  Row(
                    children: [
                      Expanded(
                        child: _buildInfoItem(
                          'Start Date',
                          _formatDate(widget.student.joiningDate),
                          Colors.grey[700]!,
                        ),
                      ),
                      if (widget.student.membershipFees > 0 ||
                          widget.student.contactNumber.isNotEmpty)
                        Expanded(
                          child: _buildInfoItem(
                            widget.student.membershipFees > 0
                                ? 'Fee'
                                : 'Contact',
                            widget.student.membershipFees > 0
                                ? '₹${widget.student.membershipFees.toStringAsFixed(0)}'
                                : widget.student.contactNumber,
                            Colors.black87,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(height: 10.h),
          ],
        ],
      ),
    );
  }
}

// Typedef for backwards compatibility
typedef StudentCardWidget = MemberCardWidget;
