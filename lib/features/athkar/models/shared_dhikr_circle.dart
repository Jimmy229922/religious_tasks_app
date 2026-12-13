class SharedDhikrCircle {
  final String id;
  final String shareCode;
  final String title;
  final String dhikrPhrase;
  final String intentionText;
  final String creatorName;
  final int targetCount;
  final int currentCount;
  final int participantsCount;
  final DateTime? createdAt;

  const SharedDhikrCircle({
    required this.id,
    required this.shareCode,
    required this.title,
    required this.dhikrPhrase,
    required this.intentionText,
    required this.creatorName,
    required this.targetCount,
    required this.currentCount,
    required this.participantsCount,
    this.createdAt,
  });

  double get progressRatio {
    if (targetCount <= 0) return 0;
    return (currentCount / targetCount).clamp(0.0, 1.0);
  }

  bool get isTargetReached => currentCount >= targetCount;

  SharedDhikrCircle copyWith({
    int? currentCount,
    int? participantsCount,
  }) {
    return SharedDhikrCircle(
      id: id,
      shareCode: shareCode,
      title: title,
      dhikrPhrase: dhikrPhrase,
      intentionText: intentionText,
      creatorName: creatorName,
      targetCount: targetCount,
      currentCount: currentCount ?? this.currentCount,
      participantsCount: participantsCount ?? this.participantsCount,
      createdAt: createdAt,
    );
  }

  factory SharedDhikrCircle.fromMap(Map<String, dynamic> map) {
    return SharedDhikrCircle(
      id: map['id']?.toString() ?? '',
      shareCode: map['share_code']?.toString().trim().toUpperCase() ?? '',
      title: map['title']?.toString() ?? '',
      dhikrPhrase: map['dhikr_phrase']?.toString() ?? '',
      intentionText: map['intention_text']?.toString() ?? '',
      creatorName: map['creator_name']?.toString() ?? 'فاعل خير',
      targetCount: ((map['target_count'] as num?)?.toInt() ?? 1000).clamp(33, 1000000),
      currentCount: ((map['current_count'] as num?)?.toInt() ?? 0).clamp(0, 1000000000),
      participantsCount: ((map['participants_count'] as num?)?.toInt() ?? 1).clamp(1, 10000000),
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString())?.toLocal()
          : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'share_code': shareCode,
        'title': title,
        'dhikr_phrase': dhikrPhrase,
        'intention_text': intentionText,
        'creator_name': creatorName,
        'target_count': targetCount,
        'current_count': currentCount,
        'participants_count': participantsCount,
        if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
      };
}
