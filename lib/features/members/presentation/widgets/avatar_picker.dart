import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/storage/cloudinary_storage_service.dart';

/// Circular avatar preview supporting either a local [File] or network URL,
/// with a camera/gallery picker bottom sheet.
class AvatarPicker extends StatelessWidget {
  final String? imageUrl;
  final File? imageFile;
  final String initials;
  final ValueChanged<File> onImagePicked;
  final double radius;
  final bool enabled;

  const AvatarPicker({
    super.key,
    this.imageUrl,
    this.imageFile,
    this.initials = '?',
    required this.onImagePicked,
    this.radius = 48,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final size = (radius * 2).w;

    return GestureDetector(
      onTap: enabled ? () => _showSourceSheet(context) : null,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.appColors.surfaceContainer,
                border: Border.all(
                  color: context.appColors.primary.withValues(alpha: 0.4),
                  width: 1.5,
                ),
              ),
              child: ClipOval(child: _buildPreview(context)),
            ),
            if (enabled)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 30.w,
                  height: 30.w,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.appColors.primary,
                    border: Border.all(
                      color: context.appColors.background,
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    Icons.camera_alt_outlined,
                    size: 15.w,
                    color: context.appColors.onPrimary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview(BuildContext context) {
    if (imageFile != null) {
      return Image.file(
        imageFile!,
        fit: BoxFit.cover,
      );
    }

    final url = imageUrl?.trim();
    if (url != null && url.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: CloudinaryStorageService.optimizedUrl(
          url,
          width: 300,
          height: 300,
          cropFace: true,
        ),
        fit: BoxFit.cover,
        placeholder: (context, url) => _buildInitials(context),
        errorWidget: (context, url, error) => _buildInitials(context),
      );
    }

    return _buildInitials(context);
  }

  Widget _buildInitials(BuildContext context) {
    final display = initials.trim().isNotEmpty ? initials.trim() : '?';
    return Center(
      child: Text(
        display.toUpperCase(),
        style: GoogleFonts.anton(
          fontSize: (radius * 0.55).sp,
          color: context.appColors.primary,
          letterSpacing: 1,
        ),
      ),
    );
  }

  Future<void> _showSourceSheet(BuildContext context) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: context.appColors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14.w)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 12.h, horizontal: 8.w),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: Icon(
                    Icons.camera_alt_outlined,
                    color: context.appColors.primary,
                  ),
                  title: Text(
                    'Take Photo',
                    style: TextStyle(
                      fontSize: 15.sp,
                      color: context.appColors.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
                ),
                ListTile(
                  leading: Icon(
                    Icons.photo_library_outlined,
                    color: context.appColors.primary,
                  ),
                  title: Text(
                    'Choose from Gallery',
                    style: TextStyle(
                      fontSize: 15.sp,
                      color: context.appColors.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  onTap: () =>
                      Navigator.of(sheetContext).pop(ImageSource.gallery),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (source == null) return;

    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 800,
        maxHeight: 800,
      );
      if (picked != null && context.mounted) {
        onImagePicked(File(picked.path));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to access camera or gallery'),
          ),
        );
      }
    }
  }
}
