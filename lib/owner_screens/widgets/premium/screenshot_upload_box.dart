import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'premium_models.dart';

/// Screenshot Upload widget - Dashed border ባዶ ሲሆን፣ Preview + Remove + Replace ካለ
///
/// ማስታወሻ: ይህ widget "image_picker" ፓኬጅ ይጠቀማል።
/// pubspec.yaml ውስጥ dependencies: ስር ይህን መስመር ይጨምሩ፦
///   image_picker: ^1.1.2
/// ከዚያ flutter pub get ያሂዱ።
class ScreenshotUploadBox extends StatelessWidget {
  final bool isAmharic;
  final File? image;
  final ValueChanged<File?> onImageChanged;

  const ScreenshotUploadBox({
    super.key,
    required this.isAmharic,
    required this.image,
    required this.onImageChanged,
  });

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked != null) {
      onImageChanged(File(picked.path));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (image != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: PremiumColors.border),
          ),
          child: Stack(
            children: [
              AspectRatio(
                aspectRatio: 16 / 10,
                child: Image.file(image!, fit: BoxFit.cover, width: double.infinity),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: GestureDetector(
                  onTap: () => onImageChanged(null),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.close_rounded, size: 16, color: Colors.white),
                  ),
                ),
              ),
              Positioned(
                bottom: 8,
                right: 8,
                child: GestureDetector(
                  onTap: _pickImage,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.refresh_rounded, size: 14, color: Colors.white),
                        const SizedBox(width: 4),
                        Text(
                          isAmharic ? 'ቀይር' : 'Replace',
                          style: const TextStyle(fontSize: 11, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: InkWell(
        onTap: _pickImage,
        borderRadius: BorderRadius.circular(16),
        child: DottedBorderBox(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 34),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: PremiumColors.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.cloud_upload_outlined,
                    color: PremiumColors.primary,
                    size: 26,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  isAmharic ? 'ስክሪንሾት ይስቀሉ' : 'Upload Screenshot',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: PremiumColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isAmharic ? 'PNG ወይም JPG' : 'PNG or JPG',
                  style: const TextStyle(fontSize: 11, color: PremiumColors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// ቀላል dashed-border ሳጥን - ተጨማሪ dependency ሳይጨመር (CustomPaint በመጠቀም ብቻ)
class DottedBorderBox extends StatelessWidget {
  final Widget child;
  const DottedBorderBox({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedBorderPainter(),
      child: child,
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = PremiumColors.border
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height),
      const Radius.circular(16),
    );

    const dashWidth = 6.0;
    const dashSpace = 5.0;
    final path = Path()..addRRect(rrect);

    for (final metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        canvas.drawPath(
          metric.extractPath(distance, distance + dashWidth),
          paint,
        );
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
