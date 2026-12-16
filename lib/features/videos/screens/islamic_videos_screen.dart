import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/shared/widgets/app_refresh_indicator.dart';
import '../models/creator_video.dart';
import '../services/videos_service.dart';
import 'youtube_in_app_player_screen.dart';

class IslamicVideosScreen extends StatefulWidget {
  final bool embedded;

  const IslamicVideosScreen({super.key, this.embedded = false});

  @override
  State<IslamicVideosScreen> createState() => _IslamicVideosScreenState();
}

class _IslamicVideosScreenState extends State<IslamicVideosScreen> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  final VideosService _service = VideosService.instance;
  final TextEditingController _searchController = TextEditingController();

  bool _showSearch = false;
  String _searchQuery = '';
  String _selectedCategory = 'الكل';
  VideoPlatform? _selectedPlatform;
  String? _selectedCreatorId;

  @override
  void initState() {
    super.initState();
    _service.loadLocalCacheIfNeeded();
    _service.subscribeRealtime();
    unawaited(_service.fetchFeed());
  }

  @override
  void dispose() {
    _service.unsubscribeRealtime();
    _searchController.dispose();
    super.dispose();
  }

  FeaturedCreator? _creatorForVideo(
    CreatorVideo video,
    List<FeaturedCreator> creators,
  ) {
    if (creators.isEmpty || video.creatorId == null) return null;
    for (final c in creators) {
      if (c.id == video.creatorId) return c;
    }
    return null;
  }

  Future<void> _openVideo(
    CreatorVideo video,
    List<FeaturedCreator> creators,
  ) async {
    HapticFeedback.selectionClick();
    unawaited(_service.trackVideoClick(video.id));
    final creator = _creatorForVideo(video, creators);

    if (video.canPlayInApp) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => YoutubeInAppPlayerScreen(
            video: video,
            creator: creator,
          ),
        ),
      );
      return;
    }

    final opened = await _service.openExternalPlatform(video.videoUrl);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تعذر فتح الفيديو في المنصة الخارجية الآن',
            style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
          ),
        ),
      );
    }
  }

  Future<void> _shareVideo(
    CreatorVideo video,
    FeaturedCreator? creator,
  ) async {
    HapticFeedback.selectionClick();
    final creatorPart = creator != null ? ' — ${creator.name}' : '';
    final msg =
        '🎬 ${video.title}$creatorPart\n${video.videoUrl}\n\n🌿 عبر تطبيق رفيق المسلم';
    await SharePlus.instance.share(
      ShareParams(text: msg, subject: video.title),
    );
  }

  List<CreatorVideo> _applyFilters(List<CreatorVideo> videos) {
    return videos.where((v) {
      if (_selectedCreatorId != null && v.creatorId != _selectedCreatorId) {
        return false;
      }
      if (_selectedCategory != 'الكل' && v.category != _selectedCategory) {
        return false;
      }
      if (_selectedPlatform != null && v.platform != _selectedPlatform) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchesTitle = v.title.toLowerCase().contains(q);
        final matchesDesc = v.description.toLowerCase().contains(q);
        final matchesCat = v.category.toLowerCase().contains(q);
        if (!matchesTitle && !matchesDesc && !matchesCat) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor:
            widget.embedded ? Colors.transparent : context.appScaffoldBg,
        appBar: AppBar(
          automaticallyImplyLeading: !widget.embedded,
          foregroundColor: Colors.white,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          centerTitle: true,
          elevation: 0,
          title: Text(
            'مرئيات دعوية',
            style: GoogleFonts.arefRuqaa(
              fontSize: 23,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          actions: [
            IconButton(
              tooltip: _showSearch ? 'إغلاق البحث' : 'بحث في الفيديوهات',
              onPressed: () {
                setState(() {
                  _showSearch = !_showSearch;
                  if (!_showSearch) {
                    _searchController.clear();
                    _searchQuery = '';
                  }
                });
              },
              icon: Icon(
                _showSearch ? Icons.close_rounded : Icons.search_rounded,
              ),
            ),
            IconButton(
              tooltip: 'تحديث',
              onPressed: () => _service.fetchFeed(forceRefresh: true),
              icon: const Icon(Icons.refresh_rounded),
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
        body: ValueListenableBuilder<List<FeaturedCreator>>(
          valueListenable: _service.creatorsNotifier,
          builder: (context, creators, _) {
            return ValueListenableBuilder<List<CreatorVideo>>(
              valueListenable: _service.videosNotifier,
              builder: (context, allVideos, _) {
                return ValueListenableBuilder<bool>(
                  valueListenable: _service.isLoadingNotifier,
                  builder: (context, isLoading, _) {
                    return ValueListenableBuilder<String?>(
                      valueListenable: _service.errorNotifier,
                      builder: (context, errorMsg, _) {
                        final categories = <String>{'الكل'};
                        final platforms = <VideoPlatform>{};
                        for (final v in allVideos) {
                          if (_selectedCreatorId == null ||
                              v.creatorId == _selectedCreatorId) {
                            categories.add(v.category);
                            platforms.add(v.platform);
                          }
                        }

                        if (!categories.contains(_selectedCategory)) {
                          _selectedCategory = 'الكل';
                        }

                        final filtered = _applyFilters(allVideos);
                        final activeCreator = _selectedCreatorId != null
                            ? creators
                                .cast<FeaturedCreator?>()
                                .firstWhere(
                                  (c) => c?.id == _selectedCreatorId,
                                  orElse: () => null,
                                )
                            : (creators.isNotEmpty ? creators.first : null);

                        return AppRefreshIndicator(
                          onRefresh: () =>
                              _service.fetchFeed(forceRefresh: true),
                          child: ListView.builder(
                            physics: kAppPullToRefreshPhysics,
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
                            itemCount: 1 +
                                (filtered.isEmpty ? 1 : filtered.length),
                            itemBuilder: (context, index) {
                              if (index == 0) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (_showSearch) ...[
                                      _buildSearchBar(isDark),
                                      const SizedBox(height: 10),
                                    ],
                                    if (creators.length > 1) ...[
                                      _buildCreatorSwitcher(
                                        creators,
                                        isDark,
                                        accent,
                                      ),
                                      const SizedBox(height: 8),
                                    ],
                                    if (activeCreator != null) ...[
                                      _buildCreatorCard(
                                        activeCreator,
                                        isDark,
                                        accent,
                                      ),
                                      const SizedBox(height: 10),
                                    ],
                                    if (categories.length > 1 ||
                                        platforms.length > 1) ...[
                                      _buildFilterSection(
                                        categories.toList(),
                                        platforms.toList(),
                                        isDark,
                                        accent,
                                      ),
                                      const SizedBox(height: 10),
                                    ],
                                  ],
                                );
                              }

                              if (filtered.isEmpty) {
                                return _buildEmptyOrLoadingState(
                                  isLoading: isLoading,
                                  errorMsg: errorMsg,
                                  hasAnyVideos: allVideos.isNotEmpty,
                                  isDark: isDark,
                                  accent: accent,
                                );
                              }

                              final video = filtered[index - 1];
                              final creator =
                                  _creatorForVideo(video, creators);
                              return _buildVideoCard(
                                video: video,
                                creator: creator,
                                creators: creators,
                                isDark: isDark,
                                accent: accent,
                              );
                            },
                          ),
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildSearchBar(bool isDark) {
    return TextField(
      controller: _searchController,
      onChanged: (val) => setState(() => _searchQuery = val.trim()),
      decoration: InputDecoration(
        hintText: 'ابحث بعنوان المقطع أو موضوعه...',
        hintStyle: GoogleFonts.cairo(fontSize: 12.5),
        prefixIcon: const Icon(Icons.search_rounded, color: _gold),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear_rounded),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
              )
            : null,
        filled: true,
        fillColor: isDark ? const Color(0xFF0E231D) : Colors.white,
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: _gold.withValues(alpha: 0.4)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: _gold.withValues(alpha: 0.3)),
        ),
      ),
    );
  }

  Widget _buildCreatorSwitcher(
    List<FeaturedCreator> creators,
    bool isDark,
    Color accent,
  ) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: ChoiceChip(
              label: Text(
                'كل القنوات',
                style: GoogleFonts.cairo(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: _selectedCreatorId == null ? Colors.white : null,
                ),
              ),
              selected: _selectedCreatorId == null,
              selectedColor: accent,
              onSelected: (_) => setState(() => _selectedCreatorId = null),
            ),
          ),
          ...creators.map((c) {
            final sel = _selectedCreatorId == c.id;
            return Padding(
              padding: const EdgeInsets.only(left: 6),
              child: ChoiceChip(
                label: Text(
                  c.name,
                  style: GoogleFonts.cairo(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: sel ? Colors.white : null,
                  ),
                ),
                selected: sel,
                selectedColor: accent,
                onSelected: (_) => setState(() => _selectedCreatorId = c.id),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildCreatorCard(
    FeaturedCreator creator,
    bool isDark,
    Color accent,
  ) {
    final links = creator.socialLinks;
    final hasAvatar = (creator.avatarUrl ?? '').startsWith('https://');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: context.appCardGradient),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _gold.withValues(alpha: isDark ? 0.42 : 0.55),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: _gold, width: 1.6),
                ),
                child: CircleAvatar(
                  radius: 26,
                  backgroundColor: _gold.withValues(alpha: 0.16),
                  backgroundImage:
                      hasAvatar ? NetworkImage(creator.avatarUrl!) : null,
                  child: !hasAvatar
                      ? const Icon(
                          Icons.play_lesson_rounded,
                          color: _gold,
                          size: 26,
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 12),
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
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: isDark ? _goldLight : accent,
                            ),
                          ),
                        ),
                        if (creator.isVerified) ...[
                          const SizedBox(width: 5),
                          const Icon(
                            Icons.verified_rounded,
                            size: 17,
                            color: Color(0xFF3B82F6),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      creator.titleBadge,
                      style: GoogleFonts.cairo(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (creator.bio.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              creator.bio,
              style: GoogleFonts.cairo(
                fontSize: 11.5,
                height: 1.5,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
          ],
          if (links.isNotEmpty) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: links.map((link) {
                  return Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _service.openExternalPlatform(link.url),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: link.platform.badgeColor
                              .withValues(alpha: isDark ? 0.18 : 0.10),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: link.platform.badgeColor
                                .withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              link.platform.icon,
                              size: 12,
                              color: isDark
                                  ? Colors.white
                                  : link.platform.badgeColor,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              link.displayLabelAr,
                              style: GoogleFonts.cairo(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : link.platform.badgeColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFilterSection(
    List<String> categories,
    List<VideoPlatform> platforms,
    bool isDark,
    Color accent,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (categories.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: categories.map((cat) {
                final sel = _selectedCategory == cat;
                return Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: ChoiceChip(
                    label: Text(
                      cat,
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: sel ? Colors.white : null,
                      ),
                    ),
                    selected: sel,
                    selectedColor: accent,
                    onSelected: (_) => setState(() => _selectedCategory = cat),
                  ),
                );
              }).toList(),
            ),
          ),
        if (platforms.length > 1) ...[
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: FilterChip(
                    label: Text(
                      'كل المنصات',
                      style: GoogleFonts.cairo(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    selected: _selectedPlatform == null,
                    selectedColor: _gold.withValues(alpha: 0.25),
                    onSelected: (_) =>
                        setState(() => _selectedPlatform = null),
                  ),
                ),
                ...platforms.map((plat) {
                  final sel = _selectedPlatform == plat;
                  return Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: FilterChip(
                      avatar: Icon(
                        plat.icon,
                        size: 13,
                        color: sel ? _goldLight : plat.badgeColor,
                      ),
                      label: Text(
                        plat.labelAr,
                        style: GoogleFonts.cairo(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      selected: sel,
                      selectedColor: _gold.withValues(alpha: 0.25),
                      onSelected: (_) => setState(
                        () => _selectedPlatform = sel ? null : plat,
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEmptyOrLoadingState({
    required bool isLoading,
    required String? errorMsg,
    required bool hasAnyVideos,
    required bool isDark,
    required Color accent,
  }) {
    if (isLoading && !hasAnyVideos) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 64),
        child: Center(child: CircularProgressIndicator(color: _gold)),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 24),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: context.appCardGradient),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _gold.withValues(alpha: 0.35)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            errorMsg != null
                ? Icons.wifi_off_rounded
                : Icons.ondemand_video_rounded,
            size: 46,
            color: _gold,
          ),
          const SizedBox(height: 10),
          Text(
            errorMsg ??
                (hasAnyVideos
                    ? 'لا توجد مقاطع مطابقة للبحث أو الفلتر المختار.'
                    : 'قريباً تُنشر هنا مختارات المرئيات والمقاطع الدعوية ✨'),
            textAlign: TextAlign.center,
            style: GoogleFonts.cairo(
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : accent,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () {
              if (hasAnyVideos) {
                setState(() {
                  _selectedCategory = 'الكل';
                  _selectedPlatform = null;
                  _selectedCreatorId = null;
                  _searchController.clear();
                  _searchQuery = '';
                });
              } else {
                _service.fetchFeed(forceRefresh: true);
              }
            },
            icon: Icon(
              hasAnyVideos ? Icons.filter_alt_off_rounded : Icons.refresh_rounded,
            ),
            label: Text(
              hasAnyVideos ? 'إظهار كل المقاطع' : 'تحديث الآن',
              style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoCard({
    required CreatorVideo video,
    required FeaturedCreator? creator,
    required List<FeaturedCreator> creators,
    required bool isDark,
    required Color accent,
  }) {
    final thumbUrl = video.effectiveThumbnailUrl;
    final clicksAr =
        QuranTextFormatter.toArabicDigits(video.clicksCount.toString());

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: context.appCardGradient),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: video.isFeatured
              ? _gold
              : _gold.withValues(alpha: isDark ? 0.35 : 0.45),
          width: video.isFeatured ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _openVideo(video, creators),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(17)),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (thumbUrl != null)
                      Image.network(
                        thumbUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            _buildFallbackPoster(video, isDark, accent),
                      )
                    else
                      _buildFallbackPoster(video, isDark, accent),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.35),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.55),
                          ],
                        ),
                      ),
                    ),
                    Center(
                      child: Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black.withValues(alpha: 0.65),
                          border: Border.all(color: _gold, width: 1.8),
                        ),
                        child: Icon(
                          video.canPlayInApp
                              ? Icons.play_arrow_rounded
                              : Icons.open_in_new_rounded,
                          color: _goldLight,
                          size: video.canPlayInApp ? 32 : 24,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: video.platform.badgeColor
                                  .withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  video.platform.icon,
                                  size: 12,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  video.platform.labelAr,
                                  style: GoogleFonts.cairo(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (video.isFeatured) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: _gold,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '⭐ مميز',
                                style: GoogleFonts.cairo(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF1E1B0C),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (video.durationLabel.isNotEmpty)
                      Positioned(
                        bottom: 10,
                        left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            QuranTextFormatter.toArabicDigits(
                              video.durationLabel,
                            ),
                            style: GoogleFonts.cairo(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    video.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.cairo(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      height: 1.45,
                    ),
                  ),
                  if (creator != null && creators.length > 1) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.person_rounded,
                          size: 13,
                          color: isDark ? _goldLight : accent,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            creator.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.cairo(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isDark ? _goldLight : accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (video.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      video.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.cairo(
                        fontSize: 11.5,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _gold.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          video.category,
                          style: GoogleFonts.cairo(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? _goldLight
                                : const Color(0xFF92400E),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.visibility_rounded,
                        size: 14,
                        color: isDark ? Colors.white54 : Colors.black45,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        clicksAr,
                        style: GoogleFonts.cairo(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () => _openVideo(video, creators),
                        icon: Icon(
                          video.canPlayInApp
                              ? Icons.play_circle_filled_rounded
                              : Icons.open_in_new_rounded,
                          size: 17,
                        ),
                        label: Text(
                          video.canPlayInApp
                              ? 'تشغيل الآن'
                              : video.platform.openButtonLabelAr,
                          style: GoogleFonts.cairo(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: isDark ? _goldLight : accent,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 32),
                        ),
                      ),
                      IconButton(
                        tooltip: 'مشاركة',
                        onPressed: () => _shareVideo(video, creator),
                        icon: const Icon(Icons.share_rounded, size: 18),
                        color: isDark ? Colors.white60 : Colors.black54,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFallbackPoster(
    CreatorVideo video,
    bool isDark,
    Color accent,
  ) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            video.platform.badgeColor.withValues(alpha: 0.75),
            isDark ? const Color(0xFF071B16) : accent,
          ],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                video.platform.icon,
                size: 38,
                color: Colors.white.withValues(alpha: 0.35),
              ),
              const SizedBox(height: 28),
              Text(
                video.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: GoogleFonts.cairo(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
