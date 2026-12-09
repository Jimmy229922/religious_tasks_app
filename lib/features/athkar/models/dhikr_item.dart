class DhikrItem {
  String text;
  String reward;
  String virtueDetails;
  String source;
  int count;
  int current;
  final bool isOptional;
  final bool isCustom;
  final String? audioUrl;
  final String? fallbackAudioUrl;
  final int? audioRepeatOverride;
  final String? audioTitle;

  DhikrItem({
    required this.text,
    required this.reward,
    this.virtueDetails = '',
    this.source = '',
    required this.count,
    this.current = 0,
    this.isOptional = false,
    this.isCustom = false,
    this.audioUrl,
    this.fallbackAudioUrl,
    this.audioRepeatOverride,
    this.audioTitle,
  });

  bool get hasAudio => audioUrl != null && audioUrl!.isNotEmpty;
}
