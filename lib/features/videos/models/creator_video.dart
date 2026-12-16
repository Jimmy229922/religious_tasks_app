import 'package:flutter/material.dart';

enum VideoPlatform {
  youtube,
  facebook,
  tiktok,
  instagram,
  telegram,
  other;

  static VideoPlatform fromString(String? raw) {
    return switch ((raw ?? '').trim().toLowerCase()) {
      'youtube' => VideoPlatform.youtube,
      'facebook' => VideoPlatform.facebook,
      'tiktok' => VideoPlatform.tiktok,
      'instagram' => VideoPlatform.instagram,
      'telegram' => VideoPlatform.telegram,
      _ => VideoPlatform.other,
    };
  }

  String get labelAr => switch (this) {
        VideoPlatform.youtube => 'يوتيوب',
        VideoPlatform.facebook => 'فيسبوك',
        VideoPlatform.tiktok => 'تيك توك',
        VideoPlatform.instagram => 'إنستغرام',
        VideoPlatform.telegram => 'تليجرام',
        VideoPlatform.other => 'منصة خارجية',
      };

  String get openButtonLabelAr => switch (this) {
        VideoPlatform.youtube => 'مشاهدة على يوتيوب',
        VideoPlatform.facebook => 'مشاهدة على فيسبوك',
        VideoPlatform.tiktok => 'مشاهدة على تيك توك',
        VideoPlatform.instagram => 'مشاهدة على إنستغرام',
        VideoPlatform.telegram => 'مشاهدة على تليجرام',
        VideoPlatform.other => 'فتح الفيديو',
      };

  Color get badgeColor => switch (this) {
        VideoPlatform.youtube => const Color(0xFFDC2626),
        VideoPlatform.facebook => const Color(0xFF1877F2),
        VideoPlatform.tiktok => const Color(0xFF111827),
        VideoPlatform.instagram => const Color(0xFFC13584),
        VideoPlatform.telegram => const Color(0xFF0088CC),
        VideoPlatform.other => const Color(0xFF0F766E),
      };

  IconData get icon => switch (this) {
        VideoPlatform.youtube => Icons.smart_display_rounded,
        VideoPlatform.facebook => Icons.facebook_rounded,
        VideoPlatform.tiktok => Icons.music_note_rounded,
        VideoPlatform.instagram => Icons.photo_camera_rounded,
        VideoPlatform.telegram => Icons.send_rounded,
        VideoPlatform.other => Icons.language_rounded,
      };
}

String? extractYouTubeVideoId(String rawUrl) {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null) return null;
  final host = uri.host.toLowerCase();
  final validId = RegExp(r'^[A-Za-z0-9_-]{6,20}$');

  if (host.contains('youtu.be')) {
    final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segs.isNotEmpty && validId.hasMatch(segs.first)) {
      return segs.first;
    }
    return null;
  }

  if (host.contains('youtube.com')) {
    final v = uri.queryParameters['v'] ?? '';
    if (validId.hasMatch(v)) return v;
    final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segs.length >= 2 &&
        (segs[0] == 'shorts' || segs[0] == 'embed' || segs[0] == 'live') &&
        validId.hasMatch(segs[1])) {
      return segs[1];
    }
  }
  return null;
}

class CreatorSocialLink {
  final VideoPlatform platform;
  final String url;

  const CreatorSocialLink({
    required this.platform,
    required this.url,
  });

  String get displayLabelAr => platform == VideoPlatform.other
      ? 'الموقع الرسمي'
      : 'حساب ${platform.labelAr}';
}

class FeaturedCreator {
  final String id;
  final String name;
  final String titleBadge;
  final String bio;
  final String? avatarUrl;
  final bool isVerified;
  final int sortOrder;
  final String? youtubeUrl;
  final String? facebookUrl;
  final String? tiktokUrl;
  final String? instagramUrl;
  final String? telegramUrl;
  final String? websiteUrl;

  const FeaturedCreator({
    required this.id,
    required this.name,
    required this.titleBadge,
    required this.bio,
    this.avatarUrl,
    this.isVerified = true,
    this.sortOrder = 0,
    this.youtubeUrl,
    this.facebookUrl,
    this.tiktokUrl,
    this.instagramUrl,
    this.telegramUrl,
    this.websiteUrl,
  });

  List<CreatorSocialLink> get socialLinks {
    final list = <CreatorSocialLink>[];
    void addIfValid(VideoPlatform p, String? url) {
      final cleaned = (url ?? '').trim();
      if (cleaned.startsWith('https://')) {
        list.add(CreatorSocialLink(platform: p, url: cleaned));
      }
    }

    addIfValid(VideoPlatform.youtube, youtubeUrl);
    addIfValid(VideoPlatform.facebook, facebookUrl);
    addIfValid(VideoPlatform.tiktok, tiktokUrl);
    addIfValid(VideoPlatform.instagram, instagramUrl);
    addIfValid(VideoPlatform.telegram, telegramUrl);
    addIfValid(VideoPlatform.other, websiteUrl);
    return list;
  }

  factory FeaturedCreator.fromMap(Map<String, dynamic> map) {
    return FeaturedCreator(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString().trim() ?? 'منشئ محتوى دعوي',
      titleBadge:
          map['title_badge']?.toString().trim() ?? 'داعية ومنشئ محتوى',
      bio: map['bio']?.toString().trim() ?? '',
      avatarUrl: map['avatar_url']?.toString().trim(),
      isVerified: map['is_verified'] != false,
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      youtubeUrl: map['youtube_url']?.toString().trim(),
      facebookUrl: map['facebook_url']?.toString().trim(),
      tiktokUrl: map['tiktok_url']?.toString().trim(),
      instagramUrl: map['instagram_url']?.toString().trim(),
      telegramUrl: map['telegram_url']?.toString().trim(),
      websiteUrl: map['website_url']?.toString().trim(),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'title_badge': titleBadge,
        'bio': bio,
        if (avatarUrl != null) 'avatar_url': avatarUrl,
        'is_verified': isVerified,
        'sort_order': sortOrder,
        if (youtubeUrl != null) 'youtube_url': youtubeUrl,
        if (facebookUrl != null) 'facebook_url': facebookUrl,
        if (tiktokUrl != null) 'tiktok_url': tiktokUrl,
        if (instagramUrl != null) 'instagram_url': instagramUrl,
        if (telegramUrl != null) 'telegram_url': telegramUrl,
        if (websiteUrl != null) 'website_url': websiteUrl,
      };
}

class CreatorVideo {
  final String id;
  final String? creatorId;
  final String title;
  final String description;
  final String videoUrl;
  final VideoPlatform platform;
  final String? thumbnailUrl;
  final String category;
  final String durationLabel;
  final bool isFeatured;
  final int sortOrder;
  final int clicksCount;
  final DateTime createdAt;

  const CreatorVideo({
    required this.id,
    this.creatorId,
    required this.title,
    required this.description,
    required this.videoUrl,
    required this.platform,
    this.thumbnailUrl,
    required this.category,
    required this.durationLabel,
    required this.isFeatured,
    required this.sortOrder,
    required this.clicksCount,
    required this.createdAt,
  });

  String? get youTubeId =>
      platform == VideoPlatform.youtube ? extractYouTubeVideoId(videoUrl) : null;

  bool get canPlayInApp => youTubeId != null;

  String? get effectiveThumbnailUrl {
    final explicit = (thumbnailUrl ?? '').trim();
    if (explicit.startsWith('https://')) return explicit;
    final yt = youTubeId;
    if (yt != null) {
      return 'https://i.ytimg.com/vi/$yt/hqdefault.jpg';
    }
    return null;
  }

  String? get youTubeEmbedUrl {
    final yt = youTubeId;
    if (yt == null) return null;
    return 'https://www.youtube-nocookie.com/embed/$yt?autoplay=1&rel=0&playsinline=1';
  }

  CreatorVideo copyWith({
    int? clicksCount,
  }) {
    return CreatorVideo(
      id: id,
      creatorId: creatorId,
      title: title,
      description: description,
      videoUrl: videoUrl,
      platform: platform,
      thumbnailUrl: thumbnailUrl,
      category: category,
      durationLabel: durationLabel,
      isFeatured: isFeatured,
      sortOrder: sortOrder,
      clicksCount: clicksCount ?? this.clicksCount,
      createdAt: createdAt,
    );
  }

  factory CreatorVideo.fromMap(Map<String, dynamic> map) {
    final rawUrl = map['video_url']?.toString().trim() ?? '';
    var platform = VideoPlatform.fromString(map['platform']?.toString());
    if (platform == VideoPlatform.other && extractYouTubeVideoId(rawUrl) != null) {
      platform = VideoPlatform.youtube;
    }
    return CreatorVideo(
      id: map['id']?.toString() ?? '',
      creatorId: map['creator_id']?.toString(),
      title: map['title']?.toString().trim() ?? 'مقطع دعوي',
      description: map['description']?.toString().trim() ?? '',
      videoUrl: rawUrl,
      platform: platform,
      thumbnailUrl: map['thumbnail_url']?.toString().trim(),
      category: (map['category']?.toString().trim().isNotEmpty ?? false)
          ? map['category'].toString().trim()
          : 'مقاطع قصيرة',
      durationLabel: map['duration_label']?.toString().trim() ?? '',
      isFeatured: map['is_featured'] == true,
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      clicksCount: (map['clicks_count'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '')
              ?.toLocal() ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        if (creatorId != null) 'creator_id': creatorId,
        'title': title,
        'description': description,
        'video_url': videoUrl,
        'platform': platform.name,
        if (thumbnailUrl != null) 'thumbnail_url': thumbnailUrl,
        'category': category,
        'duration_label': durationLabel,
        'is_featured': isFeatured,
        'sort_order': sortOrder,
        'clicks_count': clicksCount,
        'created_at': createdAt.toIso8601String(),
      };
}
