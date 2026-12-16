import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/seasonal/seasonal_campaign_service.dart';

Future<void> showSeasonalCampaignDialog(
  BuildContext context, {
  required SeasonalCampaign campaign,
  required Future<void> Function() onDismissed,
  Future<void> Function()? onShared,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _SeasonalCampaignDialog(
      campaign: campaign,
      onDismissed: onDismissed,
      onShared: onShared,
    ),
  ).whenComplete(onDismissed);
}

class _SeasonalCampaignDialog extends StatefulWidget {
  final SeasonalCampaign campaign;
  final Future<void> Function() onDismissed;
  final Future<void> Function()? onShared;

  const _SeasonalCampaignDialog({
    required this.campaign,
    required this.onDismissed,
    this.onShared,
  });

  @override
  State<_SeasonalCampaignDialog> createState() =>
      _SeasonalCampaignDialogState();
}

class _SeasonalCampaignDialogState extends State<_SeasonalCampaignDialog> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  final GlobalKey _storyCardKey = GlobalKey();
  bool _isSharing = false;

  Future<void> _shareToStatus() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);

    try {
      final boundary = _storyCardKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary != null) {
        final image = await boundary.toImage(pixelRatio: 3.0);
        final byteData =
            await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          final bytes = byteData.buffer.asUint8List();
          final tempDir = await getTemporaryDirectory();
          final file = File('${tempDir.path}/rafiq_seasonal_story.png');
          await file.writeAsBytes(bytes, flush: true);

          await widget.onDismissed();
          final result = await SharePlus.instance.share(
            ShareParams(
              files: [XFile(file.path)],
              text: widget.campaign.shareCaption,
              subject: widget.campaign.hijriTitle,
            ),
          );
          if (result.status != ShareResultStatus.dismissed) {
            await widget.onShared?.call();
          }
          if (mounted) {
            Navigator.of(context).pop();
          }
          return;
        }
      }
    } catch (e) {
      debugPrint('Error sharing seasonal story card: $e');
    } finally {
      if (mounted) {
        setState(() => _isSharing = false);
      }
    }

    await widget.onDismissed();
    final fallbackResult = await SharePlus.instance.share(
      ShareParams(
        text: widget.campaign.shareCaption,
        subject: widget.campaign.hijriTitle,
      ),
    );
    if (fallbackResult.status != ShareResultStatus.dismissed) {
      await widget.onShared?.call();
    }
  }

  Future<void> _copyCaption() async {
    await Clipboard.setData(ClipboardData(text: widget.campaign.shareCaption));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تم نسخ نص المشاركة بنجاح ✓',
          style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Widget _buildBackgroundArtwork() {
    final fallback = Image.asset(
      'assets/images/seasonal_bg.webp',
      fit: BoxFit.cover,
    );
    final url = widget.campaign.imageUrl;
    if (url == null || url.isEmpty) return fallback;
    return Image.network(
      url,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => fallback,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF10191E) : Colors.white;
    final captionBg =
        isDark ? const Color(0xFF162228) : const Color(0xFFF8FAFC);
    final captionTextColor =
        isDark ? Colors.white.withValues(alpha: 0.9) : const Color(0xFF1E293B);
    final c = widget.campaign;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _gold.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _gold.withValues(alpha: 0.55),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.auto_awesome_rounded,
                          size: 14,
                          color: _gold,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'مناسبة مباركة • شاركها للخير',
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? _goldLight
                                : const Color(0xFF92400E),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.close_rounded,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: RepaintBoundary(
                  key: _storyCardKey,
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final moonReserve = constraints.maxWidth * 0.32;
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            _buildBackgroundArtwork(),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: _gold.withValues(alpha: 0.28),
                                  width: 1,
                                ),
                              ),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(18, 16, 20, 16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'التقويم الهجري',
                                        style: GoogleFonts.cairo(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white
                                              .withValues(alpha: 0.68),
                                        ),
                                      ),
                                      const Spacer(),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white
                                              .withValues(alpha: 0.07),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          border: Border.all(
                                            color:
                                                _gold.withValues(alpha: 0.28),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                              child: Image.asset(
                                                'assets/icon/app_icon_dark.webp',
                                                width: 16,
                                                height: 16,
                                                fit: BoxFit.cover,
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              'رفيق المسلم',
                                              style: GoogleFonts.cairo(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                                color: _goldLight,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Spacer(flex: 3),
                                  Padding(
                                    padding: EdgeInsetsDirectional.only(
                                      end: moonReserve,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment:
                                              AlignmentDirectional.centerStart,
                                          child: Text(
                                            c.hijriTitle,
                                            style: GoogleFonts.cairo(
                                              fontSize: 25,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                              height: 1.2,
                                            ),
                                          ),
                                        ),
                                        if (c.nightNote.isNotEmpty) ...[
                                          const SizedBox(height: 5),
                                          Text(
                                            c.nightNote,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.cairo(
                                              fontSize: 13,
                                              fontWeight: FontWeight.bold,
                                              color: _goldLight,
                                              height: 1.35,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const Spacer(flex: 2),
                                  if (c.gregorianDate.isNotEmpty) ...[
                                    Container(
                                      height: 1,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.centerRight,
                                          end: Alignment.centerLeft,
                                          colors: [
                                            _gold.withValues(alpha: 0.45),
                                            _gold.withValues(alpha: 0.08),
                                            Colors.transparent,
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.calendar_today_rounded,
                                          size: 13,
                                          color:
                                              _goldLight.withValues(alpha: 0.85),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          c.gregorianDate,
                                          style: GoogleFonts.cairo(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white
                                                .withValues(alpha: 0.92),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: BoxDecoration(
                  color: captionBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _gold.withValues(alpha: isDark ? 0.25 : 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text(
                          'النص المرفق مع المشاركة:',
                          style: GoogleFonts.cairo(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? _goldLight
                                : const Color(0xFF0F766E),
                          ),
                        ),
                        const Spacer(),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: _copyCaption,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.copy_rounded,
                                  size: 13,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black54,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  'نسخ',
                                  style: GoogleFonts.cairo(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      c.shareCaption,
                      maxLines: 5,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        height: 1.55,
                        color: captionTextColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _isSharing ? null : _shareToStatus,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 2,
                ),
                icon: _isSharing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.share_rounded, size: 20),
                label: Text(
                  _isSharing
                      ? 'جاري تجهيز البطاقة...'
                      : 'مشاركة الصورة والكلام على الحالة',
                  style: GoogleFonts.cairo(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
