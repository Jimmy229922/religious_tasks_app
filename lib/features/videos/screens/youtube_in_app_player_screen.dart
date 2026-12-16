import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/shared/services/audio/shared_audio_player_service.dart';
import '../models/creator_video.dart';
import '../services/videos_service.dart';

class YoutubeInAppPlayerScreen extends StatefulWidget {
  final CreatorVideo video;
  final FeaturedCreator? creator;

  const YoutubeInAppPlayerScreen({
    super.key,
    required this.video,
    this.creator,
  });

  @override
  State<YoutubeInAppPlayerScreen> createState() =>
      _YoutubeInAppPlayerScreenState();
}

class _YoutubeInAppPlayerScreenState extends State<YoutubeInAppPlayerScreen> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  late final WebViewController _controller;
  bool _isLoading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    unawaited(_pauseAnyActiveAppAudio());
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF060D12))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) {
              setState(() {
                _isLoading = true;
                _hasError = false;
              });
            }
          },
          onPageFinished: (_) {
            if (mounted) {
              setState(() => _isLoading = false);
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() {
                _isLoading = false;
                _hasError = true;
              });
            }
          },
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            final host = uri?.host.toLowerCase() ?? '';
            if (host.contains('youtube-nocookie.com') ||
                host.contains('youtube.com') ||
                host.contains('ytimg.com') ||
                host.contains('googlevideo.com') ||
                request.url == 'about:blank') {
              return NavigationDecision.navigate;
            }
            if (request.url.startsWith('https://')) {
              unawaited(VideosService.instance.openExternalPlatform(request.url));
            }
            return NavigationDecision.prevent;
          },
        ),
      );
    _loadPlayerHtml();
  }

  Future<void> _pauseAnyActiveAppAudio() async {
    try {
      await SharedAudioPlayerService.instance.acquirePlayer(
        ownerId: 'video_player',
        onOwnershipLost: () async {},
      );
      await SharedAudioPlayerService.instance.releaseOwner('video_player');
    } catch (_) {}
  }

  void _loadPlayerHtml() {
    final ytId = widget.video.youTubeId ?? '';
    final html = '''
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
<style>
  html, body {
    margin: 0;
    padding: 0;
    width: 100%;
    height: 100%;
    background-color: #060D12;
    overflow: hidden;
  }
  iframe {
    width: 100%;
    height: 100%;
    border: 0;
  }
</style>
</head>
<body>
  <iframe
    src="https://www.youtube-nocookie.com/embed/$ytId?autoplay=1&rel=0&playsinline=1"
    allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
    allowfullscreen
    referrerpolicy="strict-origin-when-cross-origin">
  </iframe>
</body>
</html>
''';
    _controller.loadHtmlString(
      html,
      baseUrl: 'https://www.youtube-nocookie.com',
    );
  }

  Future<void> _openOnPlatform() async {
    HapticFeedback.selectionClick();
    final opened =
        await VideosService.instance.openExternalPlatform(widget.video.videoUrl);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تعذر فتح الرابط الخارجي الآن',
            style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
          ),
        ),
      );
    }
  }

  Future<void> _shareVideo() async {
    HapticFeedback.selectionClick();
    final creatorPart = widget.creator != null
        ? ' — ${widget.creator!.name}'
        : '';
    final msg =
        '🎬 ${widget.video.title}$creatorPart\n${widget.video.videoUrl}\n\n🌿 عبر تطبيق رفيق المسلم';
    await SharePlus.instance.share(
      ShareParams(text: msg, subject: widget.video.title),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    final video = widget.video;
    final creator = widget.creator;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: context.appScaffoldBg,
        appBar: AppBar(
          foregroundColor: Colors.white,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          centerTitle: true,
          elevation: 0,
          title: Text(
            'مشاهدة المقطع',
            style: GoogleFonts.arefRuqaa(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'مشاركة الفيديو',
              onPressed: _shareVideo,
              icon: const Icon(Icons.share_rounded),
            ),
            IconButton(
              tooltip: 'فتح في يوتيوب',
              onPressed: _openOnPlatform,
              icon: const Icon(Icons.open_in_new_rounded),
            ),
          ],
          flexibleSpace: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? const [Color(0xFF061512), Color(0xFF0A2E26)]
                    : [context.primaryDarkColor, accent],
              ),
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 28),
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Container(
                color: const Color(0xFF060D12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    WebViewWidget(controller: _controller),
                    if (_isLoading)
                      const Center(
                        child: CircularProgressIndicator(color: _gold),
                      ),
                    if (_hasError)
                      Container(
                        color: const Color(0xFF060D12),
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.ondemand_video_rounded,
                              color: _gold,
                              size: 42,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'المقطع مقيّد من التضمين الخارجي — يمكنك مشاهدته مباشرة على يوتيوب',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.cairo(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              onPressed: _openOnPlatform,
                              icon: const Icon(Icons.open_in_new_rounded),
                              label: Text(
                                'مشاهدة على يوتيوب الآن',
                                style: GoogleFonts.cairo(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _gold,
                                foregroundColor: const Color(0xFF1E1B0C),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: video.platform.badgeColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: video.platform.badgeColor.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              video.platform.icon,
                              size: 13,
                              color: video.platform.badgeColor,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              video.platform.labelAr,
                              style: GoogleFonts.cairo(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : video.platform.badgeColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _gold.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _gold.withValues(alpha: 0.4)),
                        ),
                        child: Text(
                          video.category,
                          style: GoogleFonts.cairo(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isDark ? _goldLight : const Color(0xFF92400E),
                          ),
                        ),
                      ),
                      if (video.durationLabel.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white10
                                : Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '⏱️ ${QuranTextFormatter.toArabicDigits(video.durationLabel)}',
                            style: GoogleFonts.cairo(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    video.title,
                    style: GoogleFonts.cairo(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      height: 1.5,
                    ),
                  ),
                  if (creator != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: context.appCardGradient),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _gold.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: _gold.withValues(alpha: 0.18),
                            backgroundImage: (creator.avatarUrl ?? '').startsWith('https://')
                                ? NetworkImage(creator.avatarUrl!)
                                : null,
                            child: !(creator.avatarUrl ?? '').startsWith('https://')
                                ? const Icon(Icons.person_rounded, color: _gold)
                                : null,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        creator.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.cairo(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    if (creator.isVerified) ...[
                                      const SizedBox(width: 4),
                                      const Icon(
                                        Icons.verified_rounded,
                                        size: 16,
                                        color: Color(0xFF3B82F6),
                                      ),
                                    ],
                                  ],
                                ),
                                Text(
                                  creator.titleBadge,
                                  style: GoogleFonts.cairo(
                                    fontSize: 11,
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (video.description.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : Colors.teal.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        video.description,
                        style: GoogleFonts.cairo(
                          fontSize: 12.5,
                          height: 1.65,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  ElevatedButton.icon(
                    onPressed: _openOnPlatform,
                    icon: Icon(video.platform.icon, size: 18),
                    label: Text(
                      'مشاهدة والتفاعل على يوتيوب ↗',
                      style: GoogleFonts.cairo(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _gold,
                      foregroundColor: const Color(0xFF1E1B0C),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _shareVideo,
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: Text(
                      'مشاركة رابط الفيديو لنشر الخير',
                      style: GoogleFonts.cairo(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: BorderSide(color: _gold.withValues(alpha: 0.5)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
