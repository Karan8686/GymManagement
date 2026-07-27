import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:google_fonts/google_fonts.dart';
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
    final initials = name.split(' ').map((e) => e.isNotEmpty ? e[0] : '').take(2).join().toUpperCase();
    return Container(
      color: isExpired ? const Color(0xFF3A1F1F) : const Color(0xFF1F3A22),
      child: Center(
        child: Text(
          initials.isNotEmpty ? initials : '?',
          style: GoogleFonts.anton(
            color: isExpired ? const Color(0xFFFFA5A5) : const Color(0xFFC3F400),
            fontWeight: FontWeight.w600,
            fontSize: 16.sp,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }

  Color _getNameColor(int? remainingDays) {
    if (remainingDays == null) return Colors.white;
    if (remainingDays < 0) return const Color(0xFFFFA5A5);
    if (remainingDays <= 7) return Colors.orange[300]!;
    return const Color(0xFFC3F400);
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
          style: TextStyle(fontSize: 11.sp, color: const Color(0xFF8E9379)),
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

    final isUnpaid = widget.student.membershipExpiryDate != null &&
        remainingDays != null &&
        remainingDays >= 0 &&
        widget.student.membershipFees > 0 &&
        widget.student.paymentDate == null;

    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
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
                  Container(
                    width: 48.w,
                    height: 48.w,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4.w),
                      border: Border.all(color: Colors.white.withOpacity(0.1), width: 1),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3.w),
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
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.student.name.toUpperCase(),
                                style: GoogleFonts.anton(
                                  fontSize: 16.sp,
                                  color: Colors.white,
                                  letterSpacing: 0.5,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isUnpaid) ...[
                              SizedBox(width: 4.w),
                              Container(
                                padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF3A1F1F),
                                  borderRadius: BorderRadius.circular(4.w),
                                  border: Border.all(color: const Color(0xFFFFA5A5).withOpacity(0.3)),
                                ),
                                child: Text(
                                  'PENDING',
                                  style: TextStyle(
                                    fontSize: 9.sp,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFFFFA5A5),
                                  ),
                                ),
                              ),
                            ],
                          ],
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
                              color: const Color(0xFF131313),
                              borderRadius: BorderRadius.circular(8.w),
                            ),
                            child: Icon(
                              Icons.edit_outlined,
                              size: 16.w,
                              color: const Color(0xFF8E9379),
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
                              color: const Color(0xFF131313),
                              borderRadius: BorderRadius.circular(8.w),
                            ),
                            child: Icon(
                              Icons.arrow_forward_ios,
                              size: 12.w,
                              color: const Color(0xFF8E9379),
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
            Divider(color: Colors.white.withOpacity(0.05), height: 1.h),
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
                          Colors.white70,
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
                          Colors.white70,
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
                            Colors.white,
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
