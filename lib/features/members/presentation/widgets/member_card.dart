import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/config/app_motion.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/config/gym_plans.dart';
import '../../../../core/storage/cloudinary_storage_service.dart';
import '../../../whatsapp/presentation/whatsapp_sharing_service.dart';
import '../../../whatsapp/presentation/widgets/whatsapp_icon.dart';
import '../../domain/member.dart';
import 'status_badge.dart';

/// Card displaying a gym [Member]'s avatar, serial number, name, contact,
/// active plan badge, [StatusBadge], days remaining/expired, and optional
/// WhatsApp reminder quick action.
class MemberCard extends ConsumerWidget {
  final Member member;
  final VoidCallback? onTap;
  final VoidCallback? onWhatsAppTap;
  final bool showWhatsAppAction;
  final bool enableHero;
  final List<GymPlan>? plans;

  const MemberCard({
    super.key,
    required this.member,
    this.onTap,
    this.onWhatsAppTap,
    this.showWhatsAppAction = false,
    this.enableHero = false,
    this.plans,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = member.status;
    final isExpiredOrInactive =
        status == MemberStatus.expired || status == MemberStatus.inactive;
    final planName = member.activePlanNameFor(plans ?? GymPlans.all);
    final daysText = _daysRemainingText();
    final daysColor = _daysColor(context, status);
    final showWhatsApp = showWhatsAppAction || onWhatsAppTap != null;

    final card = Material(
      color: context.appColors.surfaceContainer,
      borderRadius: BorderRadius.circular(8.w),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8.w),
        child: Container(
          padding: EdgeInsets.all(12.w),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8.w),
            border: Border.all(
              color: context.appColors.subtleBorder,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              _buildAvatar(context, isExpiredOrInactive),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (member.srNo.isNotEmpty) ...[
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 5.w,
                              vertical: 1.h,
                            ),
                            decoration: BoxDecoration(
                              color: context.appColors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(4.w),
                              border: Border.all(
                                color: context.appColors.subtleBorder,
                              ),
                            ),
                            child: Text(
                              '#${member.srNo}',
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 10.sp,
                                fontWeight: FontWeight.w700,
                                color: context.appColors.mutedText,
                              ),
                            ),
                          ),
                          SizedBox(width: 6.w),
                        ],
                        Expanded(
                          child: Text(
                            member.name.toUpperCase(),
                            style: GoogleFonts.anton(
                              fontSize: 16.sp,
                              color: context.appColors.onSurface,
                              letterSpacing: 0.5,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 4.h),
                    Row(
                      children: [
                        if (member.contactNumber.isNotEmpty) ...[
                          Icon(
                            Icons.phone_outlined,
                            size: 12.w,
                            color: context.appColors.mutedText,
                          ),
                          SizedBox(width: 4.w),
                          Text(
                            member.contactNumber,
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 11.sp,
                              color: context.appColors.mutedText,
                            ),
                          ),
                        ],
                        if (member.contactNumber.isNotEmpty &&
                            planName != null) ...[
                          SizedBox(width: 8.w),
                          Text(
                            '•',
                            style: TextStyle(
                              fontSize: 11.sp,
                              color: context.appColors.mutedText,
                            ),
                          ),
                          SizedBox(width: 8.w),
                        ],
                        if (planName != null)
                          Flexible(
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6.w,
                                vertical: 1.h,
                              ),
                              decoration: BoxDecoration(
                                color: context.appColors.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(4.w),
                              ),
                              child: Text(
                                planName,
                                style: TextStyle(
                                  fontSize: 10.sp,
                                  fontWeight: FontWeight.w600,
                                  color: context.appColors.primary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: 6.h),
                    Row(
                      children: [
                        StatusBadge(status: status, compact: true),
                        SizedBox(width: 8.w),
                        Expanded(
                          child: Text(
                            daysText,
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w600,
                              color: daysColor,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (showWhatsApp) ...[
                SizedBox(width: 4.w),
                _WhatsAppButton(
                  onTap: onWhatsAppTap ??
                      () => ref
                          .read(whatsAppSharingServiceProvider)
                          .sendWhatsApp(context, member),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (onTap != null) {
      return TactileScale(
        pressedScale: 0.985,
        child: card,
      );
    }

    return card;
  }

  Widget _buildAvatar(BuildContext context, bool isExpiredOrInactive) {
    final imageUrl = member.imageUrl;
    final cacheId = member.srNo.isNotEmpty ? member.srNo : member.id;

    final avatar = Container(
      width: 48.w,
      height: 48.w,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6.w),
        border: Border.all(
          color: context.appColors.subtleBorder,
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5.w),
        child: imageUrl != null && imageUrl.isNotEmpty
            ? CachedNetworkImage(
                imageUrl: CloudinaryStorageService.optimizedUrl(
                  imageUrl,
                  width: 200,
                  height: 200,
                  cropFace: true,
                ),
                cacheKey: 'member_${cacheId}_thumb_${imageUrl.hashCode}',
                maxWidthDiskCache: 200,
                maxHeightDiskCache: 200,
                memCacheWidth: 200,
                memCacheHeight: 200,
                fit: BoxFit.cover,
                fadeInDuration: const Duration(milliseconds: 200),
                placeholder: (context, url) =>
                    _InitialsAvatar(name: member.name, isMuted: isExpiredOrInactive),
                errorWidget: (context, url, error) =>
                    _InitialsAvatar(name: member.name, isMuted: isExpiredOrInactive),
              )
            : _InitialsAvatar(name: member.name, isMuted: isExpiredOrInactive),
      ),
    );

    if (enableHero) {
      return Hero(
        tag: 'member-avatar-${member.id}',
        child: avatar,
      );
    }

    return avatar;
  }

  String _daysRemainingText() {
    final until = member.daysUntilExpiry;
    if (until == null) return 'No expiry';
    if (until < 0) return 'Expired ${member.daysExpired}d ago';
    if (until == 0) return 'Expires today';
    return '$until ${until == 1 ? "day" : "days"} left';
  }

  Color _daysColor(BuildContext context, MemberStatus status) {
    switch (status) {
      case MemberStatus.active:
        return context.appColors.primary;
      case MemberStatus.expiringSoon:
        return context.appColors.warning;
      case MemberStatus.expired:
        return context.appColors.error;
      case MemberStatus.inactive:
        return context.appColors.mutedText;
    }
  }
}

class _InitialsAvatar extends StatelessWidget {
  final String name;
  final bool isMuted;

  const _InitialsAvatar({
    required this.name,
    required this.isMuted,
  });

  @override
  Widget build(BuildContext context) {
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .map((e) => e[0])
        .take(2)
        .join()
        .toUpperCase();

    return Container(
      color: isMuted
          ? context.appColors.error.withValues(alpha: 0.14)
          : context.appColors.primary.withValues(alpha: 0.14),
      child: Center(
        child: Text(
          initials.isNotEmpty ? initials : '?',
          style: GoogleFonts.anton(
            color: isMuted ? context.appColors.error : context.appColors.primary,
            fontWeight: FontWeight.w600,
            fontSize: 16.sp,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }
}

class _WhatsAppButton extends StatelessWidget {
  final VoidCallback onTap;

  const _WhatsAppButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12.w),
        child: SizedBox(
          width: 48.w,
          height: 48.w,
          child: Center(
            child: Container(
              width: 34.w,
              height: 34.w,
              decoration: BoxDecoration(
                color: context.appColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8.w),
                border: Border.all(
                  color: context.appColors.primary.withValues(alpha: 0.25),
                  width: 1,
                ),
              ),
              child: Center(
                child: WhatsAppIcon(
                  size: 16.w,
                  color: context.appColors.primary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
