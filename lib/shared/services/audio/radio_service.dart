import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:religious_tasks_app/shared/services/audio/shared_audio_player_service.dart';

class RadioStation {
  final String id;
  final String title;
  final String subtitle;
  final String badge;
  final String url;
  final String? fallbackUrl;
  final String category; // 'radios', 'reciters', 'tafseer'
  final String? artUri;

  const RadioStation({
    required this.id,
    required this.title,
    this.subtitle = 'بث قرآني مباشر على مدار الساعة',
    this.badge = 'مباشر',
    required this.url,
    this.fallbackUrl,
    this.category = 'reciters',
    this.artUri,
  });
}

class RadioService {
  static final RadioService _instance = RadioService._internal();
  factory RadioService() => _instance;
  RadioService._internal();

  static const String _ownerId = 'radio';

  AudioPlayer? get _playerInstance =>
      SharedAudioPlayerService.instance.playerIfOwner(_ownerId);

  bool get isPlaying => _playerInstance?.playing ?? false;
  PlayerState get currentPlayerState =>
      _playerInstance?.playerState ?? PlayerState(false, ProcessingState.idle);

  final StreamController<PlayerState> _playerStateController =
      StreamController<PlayerState>.broadcast();
  final StreamController<IcyMetadata?> _icyController =
      StreamController<IcyMetadata?>.broadcast();

  Stream<PlayerState> get playerStateStream => _playerStateController.stream;
  Stream<IcyMetadata?> get icyMetadataStream => _icyController.stream;

  double _volume = 1.0;
  int _playToken = 0;
  bool _isStartingStation = false;
  bool _manualStopOrPause = false;
  bool _isReconnecting = false;
  int _reconnectAttempts = 0;
  RadioStation? _activeStation;

  static const List<RadioStation> stations = [
    RadioStation(
      id: 'cairo_quran_official',
      title: 'إذاعة القرآن الكريم من القاهرة (98.2 / 89.8 FM)',
      subtitle: 'البث الرسمي المباشر من القاهرة • تردد ٩٨.٢ و ٨٩.٨ FM',
      badge: 'القاهرة مباشر',
      url: 'https://stream.radiojar.com/8s5u5tpdtwzuv',
      fallbackUrl: 'https://n0a.radiojar.com/8s5u5tpdtwzuv',
      category: 'radios',
    ),
    RadioStation(
      id: 'cairo_quran',
      title: 'إذاعة القرآن الكريم (تلاوات عامة ومباشرة)',
      subtitle: 'تلاوات مختارة وبرامج قرآنية على مدار الساعة',
      badge: 'إذاعة عامة',
      url: 'https://qurango.net/radio/mix',
      fallbackUrl: 'https://qurango.net/radio/tarateel',
      category: 'radios',
    ),
    RadioStation(
      id: 'saudi_quran',
      title: 'إذاعة القرآن الكريم من السعودية',
      subtitle: 'البث الرسمي المباشر من المملكة العربية السعودية',
      badge: 'السعودية مباشر',
      url: 'https://stream.radiojar.com/0tpy1h0kxtzuv',
      fallbackUrl: 'https://qurango.net/radio/salma',
      category: 'radios',
    ),
    RadioStation(
      id: 'quran_live',
      title: 'بث مباشر للقرآن الكريم (تراويح وتلاوات)',
      subtitle: 'تراتيل وتلاوات هادئة طوال اليوم',
      badge: 'تراتيل',
      url: 'https://qurango.net/radio/tarateel',
      fallbackUrl: 'https://qurango.net/radio/mix',
      category: 'radios',
    ),
    RadioStation(
      id: 'roqyah',
      title: 'إذاعة الرقية الشرعية',
      subtitle: 'آيات السكينة والرقية الشرعية والتحصين',
      badge: 'رقية وتحصين',
      url: 'https://qurango.net/radio/roqiah',
      fallbackUrl: 'https://backup.qurango.net/radio/roqiah',
      category: 'radios',
    ),
    RadioStation(
      id: 'tafseer',
      title: 'إذاعة تفسير القرآن الكريم',
      subtitle: 'تدبر معاني الآيات الكريمة وتفسيرها الميسر',
      badge: 'تفسير وتدبر',
      url: 'https://qurango.net/radio/tafseer',
      fallbackUrl: 'https://backup.qurango.net/radio/tafseer',
      category: 'tafseer',
    ),
    RadioStation(
      id: 'mishary_alafasi',
      title: 'الشيخ مشاري العفاسي',
      subtitle: 'تلاوات عذبة خاشعة برواية حفص عن عاصم',
      badge: 'مرتل',
      url: 'https://qurango.net/radio/mishary_alafasi',
      fallbackUrl: 'https://backup.qurango.net/radio/mishary_alafasi',
      category: 'reciters',
    ),
    RadioStation(
      id: 'abdulbasit_mojawwad',
      title: 'الشيخ عبد الباسط عبد الصمد (المجود)',
      subtitle: 'المصحف المجود بصوت القيثارة الذهبية',
      badge: 'مجود',
      url: 'https://qurango.net/radio/abdulbasit_abdulsamad_mojawwad',
      fallbackUrl: 'https://backup.qurango.net/radio/abdulbasit_abdulsamad_mojawwad',
      category: 'reciters',
    ),
    RadioStation(
      id: 'minshawi_mojawwad',
      title: 'الشيخ محمد صديق المنشاوي (المجود)',
      subtitle: 'تلاوات مجودة خاشعة تأسر القلوب',
      badge: 'مجود',
      url: 'https://qurango.net/radio/mohammed_siddiq_alminshawi_mojawwad',
      fallbackUrl: 'https://backup.qurango.net/radio/mohammed_siddiq_alminshawi_mojawwad',
      category: 'reciters',
    ),
    RadioStation(
      id: 'minshawi_mrtl',
      title: 'الشيخ محمد صديق المنشاوي (مرتل)',
      subtitle: 'المصحف المرتل بصوت الشيخ المنشاوي',
      badge: 'مرتل',
      url: 'https://qurango.net/radio/mohammed_siddiq_alminshawi',
      fallbackUrl: 'https://backup.qurango.net/radio/mohammed_siddiq_alminshawi',
      category: 'reciters',
    ),
    RadioStation(
      id: 'hussary',
      title: 'الشيخ محمود خليل الحصري',
      subtitle: 'إتقان أحكام التجويد ومخارج الحروف',
      badge: 'مرتل',
      url: 'https://qurango.net/radio/mahmoud_khalil_alhussary',
      fallbackUrl: 'https://backup.qurango.net/radio/mahmoud_khalil_alhussary',
      category: 'reciters',
    ),
    RadioStation(
      id: 'maher_al_muaiqly',
      title: 'الشيخ ماهر المعيقلي',
      subtitle: 'أجواء الحرم المكي وتلاوات خاشعة',
      badge: 'مرتل',
      url: 'https://qurango.net/radio/maher',
      fallbackUrl: 'https://backup.qurango.net/radio/maher',
      category: 'reciters',
    ),
    RadioStation(
      id: 'yasser_al_dosari',
      title: 'الشيخ ياسر الدوسري',
      subtitle: 'تلاوات مؤثرة من المسجد الحرام',
      badge: 'مرتل',
      url: 'https://qurango.net/radio/yasser_aldosari',
      fallbackUrl: 'https://backup.qurango.net/radio/yasser_aldosari',
      category: 'reciters',
    ),
    RadioStation(
      id: 'nasser_al_qatami',
      title: 'الشيخ ناصر القطامي',
      subtitle: 'تلاوات هادئة ومؤثرة للخشوع والتدبر',
      badge: 'مرتل',
      url: 'https://qurango.net/radio/nasser_alqatami',
      fallbackUrl: 'https://backup.qurango.net/radio/nasser_alqatami',
      category: 'reciters',
    ),
    RadioStation(
      id: 'sudaes',
      title: 'الشيخ عبد الرحمن السديس',
      subtitle: 'تلاوات الحرم المكي الجهورية المباركة',
      badge: 'مرتل',
      url: 'https://qurango.net/radio/abdulrahman_alsudaes',
      fallbackUrl: 'https://backup.qurango.net/radio/abdulrahman_alsudaes',
      category: 'reciters',
    ),
    RadioStation(
      id: 'shuraym',
      title: 'الشيخ سعود الشريم',
      subtitle: 'ترتيل عذب يبعث السكينة في النفوس',
      badge: 'مرتل',
      url: 'https://qurango.net/radio/saud_alshuraim',
      fallbackUrl: 'https://backup.qurango.net/radio/saud_alshuraim',
      category: 'reciters',
    ),
    RadioStation(
      id: 'ahmad_al_ajmy',
      title: 'الشيخ أحمد العجمي',
      subtitle: 'صوت شجي وتلاوات خاشعة طوال اليوم',
      badge: 'مرتل',
      url: 'https://qurango.net/radio/ahmad_alajmy',
      fallbackUrl: 'https://backup.qurango.net/radio/ahmad_alajmy',
      category: 'reciters',
    ),
    RadioStation(
      id: 's_ghamedi',
      title: 'الشيخ سعد الغامدي',
      subtitle: 'ترتيل متوازن وهادئ مناسب للمراجعة والاستماع',
      badge: 'مرتل',
      url: 'https://backup.qurango.net/radio/saad_alghamdi',
      fallbackUrl: 'https://qurango.net/radio/saad_alghamdi',
      category: 'reciters',
    ),
    RadioStation(
      id: 'banna_mojawwad',
      title: 'الشيخ محمود علي البنا (المجود)',
      subtitle: 'روائع التلاوة المصرية الأصيلة',
      badge: 'مجود',
      url: 'https://qurango.net/radio/mahmoud_ali__albanna_mojawwad',
      fallbackUrl: 'https://backup.qurango.net/radio/mahmoud_ali__albanna_mojawwad',
      category: 'reciters',
    ),
    RadioStation(
      id: 'mohammad_ayyoub',
      title: 'الشيخ محمد أيوب',
      subtitle: 'تلاوة حجازية أصيلة من المسجد النبوي',
      badge: 'مرتل',
      url: 'https://backup.qurango.net/radio/mohammed_ayyub',
      fallbackUrl: 'https://qurango.net/radio/ayyoub2',
      category: 'reciters',
    ),
    RadioStation(
      id: 'juhany',
      title: 'الشيخ عبد الله الجهني',
      subtitle: 'ترتيل خاشع من رحاب المسجد الحرام',
      badge: 'مرتل',
      url: 'https://qurango.net/radio/abdullah_aljohany',
      fallbackUrl: 'https://backup.qurango.net/radio/abdullah_aljohany',
      category: 'reciters',
    ),
    RadioStation(
      id: 'tablawi',
      title: 'الشيخ محمد محمود الطبلاوي',
      subtitle: 'نغمات قرآنية أصيلة وتلاوة متقنة',
      badge: 'مرتل',
      url: 'https://qurango.net/radio/mohammad_altablaway',
      fallbackUrl: 'https://backup.qurango.net/radio/mohammad_altablaway',
      category: 'reciters',
    ),
  ];

  bool _isInitialized = false;
  Future<void>? _initFuture;

  void _handlePlayerState(PlayerState state) {
    if (!SharedAudioPlayerService.instance.isOwner(_ownerId)) return;
    if (!_playerStateController.isClosed) {
      _playerStateController.add(state);
    }
  }

  void _handlePlaybackError(Object error, StackTrace stackTrace) {
    if (!SharedAudioPlayerService.instance.isOwner(_ownerId)) return;
    debugPrint('A stream error occurred: $error');
    _scheduleAutoReconnect();
  }

  void _handleIcyMetadata(IcyMetadata? metadata) {
    if (!SharedAudioPlayerService.instance.isOwner(_ownerId)) return;
    if (!_icyController.isClosed) {
      _icyController.add(metadata);
    }
  }

  Future<void> _onOwnershipLost() async {
    _playToken++;
    _manualStopOrPause = true;
    _activeStation = null;
    _reconnectAttempts = 0;
    if (!_playerStateController.isClosed) {
      _playerStateController.add(PlayerState(false, ProcessingState.idle));
    }
  }

  static Future<void> ensureBackgroundConfigured() {
    return SharedAudioPlayerService.ensureBackgroundConfigured();
  }

  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    _volume = clamped;
    final player = _playerInstance;
    if (player == null) return;
    await player.setVolume(clamped);
  }

  Future<void> init() {
    if (_isInitialized) return Future<void>.value();
    if (_initFuture != null) return _initFuture!;
    _initFuture = () async {
      await ensureBackgroundConfigured();
      final activePlayer = await SharedAudioPlayerService.instance.acquirePlayer(
        ownerId: _ownerId,
        onOwnershipLost: _onOwnershipLost,
        onPlayerState: _handlePlayerState,
        onPlaybackError: _handlePlaybackError,
        onIcyMetadata: _handleIcyMetadata,
      );
      if ((_volume - 1.0).abs() >= 0.001) {
        await activePlayer.setVolume(_volume);
      }
      _isInitialized = true;
    }().whenComplete(() {
      _initFuture = null;
    });
    return _initFuture!;
  }

  void _scheduleAutoReconnect() {
    if (_isStartingStation ||
        _manualStopOrPause ||
        _isReconnecting ||
        _activeStation == null ||
        _reconnectAttempts >= 2) {
      return;
    }
    _isReconnecting = true;
    _reconnectAttempts++;
    final token = _playToken;
    final station = _activeStation!;
    unawaited(
      Future<void>.delayed(const Duration(seconds: 2)).then((_) async {
        try {
          if (_manualStopOrPause ||
              token != _playToken ||
              _activeStation?.id != station.id) {
            return;
          }
          await _connectStation(station, token: token);
        } catch (e) {
          debugPrint('Auto-reconnect failed for ${station.id}: $e');
        } finally {
          _isReconnecting = false;
        }
      }),
    );
  }

  Future<void> dispose() async {
    _isInitialized = false;
    await SharedAudioPlayerService.instance.releaseOwner(_ownerId);
  }

  void resume() {
    final player = _playerInstance;
    if (player != null &&
        !player.playing &&
        player.processingState == ProcessingState.ready) {
      _manualStopOrPause = false;
      player.play();
    }
  }

  Future<void> playStation(RadioStation station) async {
    final token = ++_playToken;
    _manualStopOrPause = false;
    _activeStation = station;
    _reconnectAttempts = 0;
    await _connectStation(station, token: token);
  }

  Future<void> _connectStation(
    RadioStation station, {
    required int token,
  }) async {
    _isStartingStation = true;
    try {
      _isInitialized = false;
      await init();
      if (token != _playToken || _manualStopOrPause) return;
      final activePlayer = _playerInstance;
      if (activePlayer == null) return;

      final urlsToTry = <String>{
        station.url,
        if (station.fallbackUrl != null && station.fallbackUrl != station.url)
          station.fallbackUrl!,
        if (station.url.contains('8s5u5tpdtwzuv')) ...[
          'https://n0a.radiojar.com/8s5u5tpdtwzuv',
          'https://n0e.radiojar.com/8s5u5tpdtwzuv',
          'https://n02.radiojar.com/8s5u5tpdtwzuv',
        ],
        if (station.url.contains('backup.qurango.net'))
          station.url.replaceAll('backup.qurango.net', 'qurango.net')
        else if (station.url.contains('qurango.net'))
          station.url.replaceAll('qurango.net', 'backup.qurango.net'),
      }.toList(growable: false);

      Object? lastError;

      for (final url in urlsToTry) {
        if (token != _playToken || _manualStopOrPause) return;
        try {
          final uri = Uri.parse(url);
          final headers = <String, String>{
            'User-Agent':
                'Mozilla/5.0 (Linux; Android 10) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/100.0.4896.127 Mobile Safari/537.36',
            'Accept': '*/*',
            'Icy-MetaData': '1',
            'Connection': 'keep-alive',
          };

          final source = AudioSource.uri(
            uri,
            headers: headers,
            tag: MediaItem(
              id: station.id,
              title: station.title,
              album: 'راديو القرآن الكريم',
              artUri: station.artUri != null ? Uri.parse(station.artUri!) : null,
            ),
          );

          final started = await SharedAudioPlayerService.instance.loadAndPlay(
            ownerId: _ownerId,
            player: activePlayer,
            source: source,
            isCancelled: () => token != _playToken || _manualStopOrPause,
            loadTimeout: const Duration(seconds: 12),
            verifyTimeout: const Duration(seconds: 12),
            preload: false,
            volume: _volume,
            retryOnceOnStall: false,
          );
          if (!started) return;
          if (token != _playToken || _manualStopOrPause) return;
          _reconnectAttempts = 0;
          return;
        } catch (e) {
          if (token != _playToken || _manualStopOrPause) return;
          debugPrint("Failed to play stream URL $url: $e");
          lastError = e;
        }
      }

      if (token == _playToken && !_manualStopOrPause && lastError != null) {
        throw lastError;
      }
    } finally {
      if (token == _playToken) {
        _isStartingStation = false;
      }
    }
  }

  Future<void> stop() async {
    _playToken++;
    _manualStopOrPause = true;
    _activeStation = null;
    _reconnectAttempts = 0;
    _isInitialized = false;
    await SharedAudioPlayerService.instance.releaseOwner(_ownerId);
    if (!_playerStateController.isClosed) {
      _playerStateController.add(PlayerState(false, ProcessingState.idle));
    }
  }

  Future<void> pause() async {
    _manualStopOrPause = true;
    final player = _playerInstance;
    if (player == null) return;
    await player.pause();
  }
}
