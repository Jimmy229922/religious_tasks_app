import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/services/home_announcement_service.dart';

class HomeAnnouncementBanner extends StatelessWidget {
  final HomeAnnouncementConfig config;
  final bool isDark;
  final VoidCallback? onTap;
  final VoidCallback? onDismiss;

  const HomeAnnouncementBanner({
    super.key,
    required this.config,
    required this.isDark,
    this.onTap,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final palette = _resolvePalette(config.tone, isDark);
    final hasAction =
        config.actionTarget.isNotEmpty && config.actionTarget != 'none';

    return RepaintBoundary(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: hasAction ? onTap : null,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: palette.gradient,
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: palette.border,
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: palette.shadow,
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  margin: const EdgeInsets.only(top: 1),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: palette.accent.withValues(alpha: isDark ? 0.22 : 0.14),
                    border: Border.all(
                      color: palette.accent.withValues(alpha: 0.55),
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    palette.icon,
                    size: 17,
                    color: palette.accent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (config.badgeLabel.isNotEmpty || hasAction) ...[
                        Row(
                          children: [
                            if (config.badgeLabel.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: palette.accent
                                      .withValues(alpha: isDark ? 0.22 : 0.14),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: palette.accent.withValues(alpha: 0.45),
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  config.badgeLabel,
                                  style: GoogleFonts.cairo(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: palette.badgeText,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                            if (hasAction) ...[
                              const SizedBox(width: 6),
                              Icon(
                                Icons.arrow_back_ios_new_rounded,
                                size: 11,
                                color: palette.accent.withValues(alpha: 0.85),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                      ],
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 88),
                        child: Scrollbar(
                          thumbVisibility: false,
                          child: SingleChildScrollView(
                            physics: const BouncingScrollPhysics(),
                            child: Text(
                              config.message,
                              style: GoogleFonts.cairo(
                                fontSize: 12.2,
                                fontWeight: FontWeight.w700,
                                height: 1.45,
                                color: isDark
                                    ? const Color(0xFFF1F5F9)
                                    : const Color(0xFF0F172A),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (config.isDismissible && onDismiss != null) ...[
                  const SizedBox(width: 4),
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: onDismiss,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: isDark
                            ? Colors.white60
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  _BannerPalette _resolvePalette(String tone, bool isDark) {
    switch (tone) {
      case 'emerald':
        return _BannerPalette(
          gradient: isDark
              ? const [Color(0xFF0D2B22), Color(0xFF081D17)]
              : const [Color(0xFFECFDF5), Color(0xFFD1FAE5)],
          border: (isDark ? const Color(0xFF34D399) : const Color(0xFF059669))
              .withValues(alpha: isDark ? 0.55 : 0.45),
          accent: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
          badgeText: isDark ? const Color(0xFFA7F3D0) : const Color(0xFF065F46),
          shadow: (isDark ? Colors.black : const Color(0xFF059669))
              .withValues(alpha: isDark ? 0.30 : 0.10),
          icon: Icons.campaign_rounded,
        );
      case 'info':
        return _BannerPalette(
          gradient: isDark
              ? const [Color(0xFF102235), Color(0xFF0B1826)]
              : const [Color(0xFFEFF6FF), Color(0xFFDBEAFE)],
          border: (isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB))
              .withValues(alpha: isDark ? 0.55 : 0.42),
          accent: isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
          badgeText: isDark ? const Color(0xFFBFDBFE) : const Color(0xFF1E40AF),
          shadow: (isDark ? Colors.black : const Color(0xFF2563EB))
              .withValues(alpha: isDark ? 0.30 : 0.10),
          icon: Icons.info_outline_rounded,
        );
      case 'alert':
        return _BannerPalette(
          gradient: isDark
              ? const [Color(0xFF331519), Color(0xFF220E11)]
              : const [Color(0xFFFEF2F2), Color(0xFFFEE2E2)],
          border: (isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626))
              .withValues(alpha: isDark ? 0.58 : 0.45),
          accent: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
          badgeText: isDark ? const Color(0xFFFECACA) : const Color(0xFF991B1B),
          shadow: (isDark ? Colors.black : const Color(0xFFDC2626))
              .withValues(alpha: isDark ? 0.32 : 0.10),
          icon: Icons.priority_high_rounded,
        );
      case 'gold':
      default:
        return _BannerPalette(
          gradient: isDark
              ? const [Color(0xFF241E0E), Color(0xFF17130A)]
              : const [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
          border: const Color(0xFFD4AF37)
              .withValues(alpha: isDark ? 0.60 : 0.55),
          accent: isDark ? const Color(0xFFFDE68A) : const Color(0xFFB45309),
          badgeText: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
          shadow: (isDark ? Colors.black : const Color(0xFFD4AF37))
              .withValues(alpha: isDark ? 0.32 : 0.14),
          icon: Icons.campaign_rounded,
        );
    }
  }
}

class _BannerPalette {
  final List<Color> gradient;
  final Color border;
  final Color accent;
  final Color badgeText;
  final Color shadow;
  final IconData icon;

  const _BannerPalette({
    required this.gradient,
    required this.border,
    required this.accent,
    required this.badgeText,
    required this.shadow,
    required this.icon,
  });
}
