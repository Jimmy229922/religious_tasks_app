import 'dart:convert';

import 'package:religious_tasks_app/core/services/storage_service.dart';
import '../models/dhikr_item.dart';

class DhikrSeed {
  final String text;
  final String reward;
  final String virtueDetails;
  final String source;
  final int count;
  final bool isOptional;
  final String? audioUrl;
  final String? fallbackAudioUrl;
  final int? audioRepeatOverride;
  final String? audioTitle;

  const DhikrSeed({
    required this.text,
    required this.reward,
    this.virtueDetails = '',
    this.source = '',
    required this.count,
    this.isOptional = false,
    this.audioUrl,
    this.fallbackAudioUrl,
    this.audioRepeatOverride,
    this.audioTitle,
  });
}

String _hisnUrl(int id) => 'https://www.hisnmuslim.com/audio/ar/$id.mp3';
String _hisnFallbackUrl(int id) =>
    'https://cdn.jsdelivr.net/gh/rn0x/Adhkar-json@main/audio/$id.mp3';
String _quranSurahUrl(int surah) =>
    'https://cdn.mp3quran.net/audio/mishary-alafasy/r1/${surah.toString().padLeft(3, '0')}.mp3';
const String _ayatKursiAudioUrl =
    'https://everyayah.com/data/Alafasy_64kbps/002255.mp3';
const String _ayatKursiFallbackUrl = 'https://www.hisnmuslim.com/audio/ar/75.mp3';
String _masnunUrl(int id) => 'https://islamicapi.com/audio/dua/$id.mp3';
String _masnunFallbackUrl(int id) =>
    'https://cdn.jsdelivr.net/gh/islamicapi/masnun-dua@main/audio/$id.mp3';
const String _eveningBlessingAudioUrl =
    'https://cdn.jsdelivr.net/gh/kemolama89-netizen/dethar-application@main/public/audio/adhkar/evening/morning_007.mp3';

enum CustomDhikrTarget { morning, evening, both }

class CustomDhikrModel {
  final String id;
  final String text;
  final String reward;
  final int count;
  final CustomDhikrTarget target;

  const CustomDhikrModel({
    required this.id,
    required this.text,
    required this.reward,
    required this.count,
    required this.target,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'reward': reward,
        'count': count,
        'target': target.name,
      };

  factory CustomDhikrModel.fromJson(Map<String, dynamic> json) {
    final rawTarget = json['target'] as String? ?? 'both';
    final target = CustomDhikrTarget.values.firstWhere(
      (e) => e.name == rawTarget,
      orElse: () => CustomDhikrTarget.both,
    );
    return CustomDhikrModel(
      id: json['id']?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      reward: json['reward']?.toString() ?? '',
      count: (json['count'] is int)
          ? (json['count'] as int).clamp(1, 10000)
          : int.tryParse(json['count']?.toString() ?? '')?.clamp(1, 10000) ?? 1,
      target: target,
    );
  }
}

class CustomAthkarRepository {
  static const String _storageKey = 'custom_user_athkar_v1';

  static List<CustomDhikrModel> loadAll() {
    try {
      final raw = StorageService.instance.prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((e) => CustomDhikrModel.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.text.trim().isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveAll(List<CustomDhikrModel> items) async {
    final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
    await StorageService.instance.prefs.setString(_storageKey, encoded);
  }

  static List<DhikrItem> getForMorning() {
    return loadAll()
        .where((e) =>
            e.target == CustomDhikrTarget.morning ||
            e.target == CustomDhikrTarget.both)
        .map((e) => DhikrItem(
              text: e.text,
              reward: e.reward.isNotEmpty ? e.reward : 'ذكر خاص مضاف',
              count: e.count,
              isCustom: true,
            ))
        .toList();
  }

  static List<DhikrItem> getForEvening() {
    return loadAll()
        .where((e) =>
            e.target == CustomDhikrTarget.evening ||
            e.target == CustomDhikrTarget.both)
        .map((e) => DhikrItem(
              text: e.text,
              reward: e.reward.isNotEmpty ? e.reward : 'ذكر خاص مضاف',
              count: e.count,
              isCustom: true,
            ))
        .toList();
  }
}

const String _ayatKursiText =
    'آيَةُ الْكُرْسِيِّ: «اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ ۚ لَا تَأْخُذُهُ سِنَةٌ وَلَا نَوْمٌ ۚ لَهُ مَا فِي السَّمَاوَاتِ وَمَا فِي الْأَرْضِ ۗ مَنْ ذَا الَّذِي يَشْفَعُ عِنْدَهُ إِلَّا بِإِذْنِهِ ۚ يَعْلَمُ مَا بَيْنَ أَيْدِيهِمْ وَمَا خَلْفَهُمْ ۖ وَلَا يُحِيطُونَ بِشَيْءٍ مِنْ عِلْمِهِ إِلَّا بِمَا شَاءَ ۚ وَسِعَ كُرْسِيُّهُ السَّمَاوَاتِ وَالْأَرْضَ ۖ وَلَا يَئُودُهُ حِفْظُهُمَا ۚ وَهُوَ الْعَلِيُّ الْعَظِيمُ»';
const String _surahIkhlas =
    'قُلْ هُوَ اللَّهُ أَحَدٌ ﴿١﴾ اللَّهُ الصَّمَدُ ﴿٢﴾ لَمْ يَلِدْ وَلَمْ يُولَدْ ﴿٣﴾ وَلَمْ يَكُنْ لَهُ كُفُوًا أَحَدٌ ﴿٤﴾';
const String _surahFalaq =
    'قُلْ أَعُوذُ بِرَبِّ الْفَلَقِ ﴿١﴾ مِنْ شَرِّ مَا خَلَقَ ﴿٢﴾ وَمِنْ شَرِّ غَاسِقٍ إِذَا وَقَبَ ﴿٣﴾ وَمِنْ شَرِّ النَّفَّاثَاتِ فِي الْعُقَدِ ﴿٤﴾ وَمِنْ شَرِّ حَاسِدٍ إِذَا حَسَدَ ﴿٥﴾';
const String _surahNas =
    'قُلْ أَعُوذُ بِرَبِّ النَّاسِ ﴿١﴾ مَلِكِ النَّاسِ ﴿٢﴾ إِلَٰهِ النَّاسِ ﴿٣﴾ مِنْ شَرِّ الْوَسْوَاسِ الْخَنَّاسِ ﴿٤﴾ الَّذِي يُوَسْوِسُ فِي صُدُورِ النَّاسِ ﴿٥﴾ مِنَ الْجِنَّةِ وَالنَّاسِ ﴿٦﴾';

const String _morningInvocation =
    'أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ. رَبِّ أَسْأَلُكَ خَيْرَ مَا فِي هَذَا الْيَوْمِ وَخَيْرَ مَا بَعْدَهُ، وَأَعُوذُ بِكَ مِنْ شَرِّ مَا فِي هَذَا الْيَوْمِ وَشَرِّ مَا بَعْدَهُ، رَبِّ أَعُوذُ بِكَ مِنَ الْكَسَلِ وَسُوءِ الْكِبَرِ، رَبِّ أَعُوذُ بِكَ مِنْ عَذَابٍ فِي النَّارِ وَعَذَابٍ فِي الْقَبْرِ.';
const String _eveningInvocation =
    'أَمْسَيْنَا وَأَمْسَى الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ. رَبِّ أَسْأَلُكَ خَيْرَ مَا فِي هَذِهِ اللَّيْلَةِ وَخَيْرَ مَا بَعْدَهَا، وَأَعُوذُ بِكَ مِنْ شَرِّ مَا فِي هَذِهِ اللَّيْلَةِ وَشَرِّ مَا بَعْدَهَا، رَبِّ أَعُوذُ بِكَ مِنَ الْكَسَلِ وَسُوءِ الْكِبَرِ، رَبِّ أَعُوذُ بِكَ مِنْ عَذَابٍ فِي النَّارِ وَعَذَابٍ فِي الْقَبْرِ.';
const String _morningLife =
    'اللَّهُمَّ بِكَ أَصْبَحْنَا، وَبِكَ أَمْسَيْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ النُّشُورُ.';
const String _eveningLife =
    'اللَّهُمَّ بِكَ أَمْسَيْنَا، وَبِكَ أَصْبَحْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ الْمَصِيرُ.';
const String _sayyidIstighfar =
    'اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ بِذَنْبِي فَاغْفِرْ لِي فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ.';
const String _morningBlessing =
    'اللَّهُمَّ مَا أَصْبَحَ بِي مِنْ نِعْمَةٍ أَوْ بِأَحَدٍ مِنْ خَلْقِكَ فَمِنْكَ وَحْدَكَ لَا شَرِيكَ لَكَ، فَلَكَ الْحَمْدُ وَلَكَ الشُّكْرُ.';
const String _eveningBlessing =
    'اللَّهُمَّ مَا أَمْسَى بِي مِنْ نِعْمَةٍ أَوْ بِأَحَدٍ مِنْ خَلْقِكَ فَمِنْكَ وَحْدَكَ لَا شَرِيكَ لَكَ، فَلَكَ الْحَمْدُ وَلَكَ الشُّكْرُ.';
const String _ridhaText =
    'رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ صَلَّى اللَّهُ عَلَيْهِ وَسَلَّمَ نَبِيًّا.';
const String _afwAafiyahText =
    'اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَفْوَ وَالْعَافِيَةَ فِي الدُّنْيَا وَالْآخِرَةِ، اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَفْوَ وَالْعَافِيَةَ فِي دِينِي وَدُنْيَايَ وَأَهْلِي وَمَالِي، اللَّهُمَّ اسْتُرْ عَوْرَاتِي وَآمِنْ رَوْعَاتِي، اللَّهُمَّ احْفَظْنِي مِنْ بَيْنِ يَدَيَّ وَمِنْ خَلْفِي وَعَنْ يَمِينِي وَعَنْ شِمَالِي وَمِنْ فَوْقِي، وَأَعُوذُ بِعَظَمَتِكَ أَنْ أُغْتَالَ مِنْ تَحْتِي.';
const String _aafiniText =
    'اللَّهُمَّ عَافِنِي فِي بَدَنِي، اللَّهُمَّ عَافِنِي فِي سَمْعِي، اللَّهُمَّ عَافِنِي فِي بَصَرِي، لَا إِلَهَ إِلَّا أَنْتَ.';
const String _kufrFaqrText =
    'اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْكُفْرِ وَالْفَقْرِ، وَأَعُوذُ بِكَ مِنْ عَذَابِ الْقَبْرِ، لَا إِلَهَ إِلَّا أَنْتَ.';
const String _hisbiAllahText =
    'حَسْبِيَ اللَّهُ لَا إِلَهَ إِلَّا هُوَ ۖ عَلَيْهِ تَوَكَّلْتُ ۖ وَهُوَ رَبُّ الْعَرْشِ الْعَظِيمِ.';
const String _bismillahText =
    'بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ.';
const String _ilmNafiText =
    'اللَّهُمَّ إِنِّي أَسْأَلُكَ عِلْمًا نَافِعًا، وَرِزْقًا طَيِّبًا، وَعَمَلًا مُتَقَبَّلًا.';
const String _yaHayyText =
    'يَا حَيُّ يَا قَيُّومُ بِرَحْمَتِكَ أَسْتَغِيثُ، أَصْلِحْ لِي شَأْنِي كُلَّهُ وَلَا تَكِلْنِي إِلَى نَفْسِي طَرْفَةَ عَيْنٍ.';
const String _fitrahMorning =
    'أَصْبَحْنَا عَلَى فِطْرَةِ الْإِسْلَامِ، وَعَلَى كَلِمَةِ الْإِخْلَاصِ، وَعَلَى دِينِ نَبِيِّنَا مُحَمَّدٍ صَلَّى اللَّهُ عَلَيْهِ وَسَلَّمَ، وَعَلَى مِلَّةِ أَبِينَا إِبْرَاهِيمَ حَنِيفًا مُسْلِمًا وَمَا كَانَ مِنَ الْمُشْرِكِينَ.';
const String _fitrahEvening =
    'أَمْسَيْنَا عَلَى فِطْرَةِ الْإِسْلَامِ، وَعَلَى كَلِمَةِ الْإِخْلَاصِ، وَعَلَى دِينِ نَبِيِّنَا مُحَمَّدٍ صَلَّى اللَّهُ عَلَيْهِ وَسَلَّمَ، وَعَلَى مِلَّةِ أَبِينَا إِبْرَاهِيمَ حَنِيفًا مُسْلِمًا وَمَا كَانَ مِنَ الْمُشْرِكِينَ.';
const String _tahlilText =
    'لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ.';
const String _subhanAllahText = 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ.';
const String _subhanAllah3Text =
    'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ: عَدَدَ خَلْقِهِ، وَرِضَا نَفْسِهِ، وَزِنَةَ عَرْشِهِ، وَمِدَادَ كَلِمَاتِهِ.';
const String _aoodhuKalimahText =
    'أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ مِنْ شَرِّ مَا خَلَقَ.';
const String _salawatText =
    'اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ.';
const String _faterText =
    'اللَّهُمَّ فَاطِرَ السَّمَاوَاتِ وَالْأَرْضِ، عَالِمَ الْغَيْبِ وَالشَّهَادَةِ، رَبَّ كُلِّ شَيْءٍ وَمَلِيكَهُ، أَشْهَدُ أَنْ لَا إِلَهَ إِلَّا أَنْتَ، أَعُوذُ بِكَ مِنْ شَرِّ نَفْسِي وَمِنْ شَرِّ الشَّيْطَانِ وَشِرْكِهِ، وَأَنْ أَقْتَرِفَ عَلَى نَفْسِي سُوءًا أَوْ أَجُرَّهُ إِلَى مُسْلِمٍ.';

// --- الأدعية والتحصينات الإضافية الجديدة ---
const String _duaaIblisText =
    'اللَّهُمَّ إِنَّكَ سَلَّطْتَ عَلَيْنَا عَدُوًّا مِنْ غَيْرِنَا، بَصِيرًا بِعُيُوبِنَا، مُطَّلِعًا عَلَى عَوْرَاتِنَا، يَرَانَا هُوَ وَقَبِيلُهُ مِنْ حَيْثُ لَا نَرَاهُ. اللَّهُمَّ يَئِّسْهُ مِنَّا كَمَا يَئَّسْتَهُ مِنْ رَحْمَتِكَ، وَقَنِّطْهُ مِنَّا كَمَا قَنَّطْتَهُ مِنْ عَفْوِكَ، وَبَاعِدْ بَيْنَنَا وَبَيْنَهُ كَمَا بَاعَدْتَ بَيْنَهُ وَبَيْنَ جَنَّتِكَ.';

const String _duaaSihrText =
    'اللَّهُمَّ إِنَّكَ قَدْ أَقْدَرْتَ بَعْضَ خَلْقِكَ عَلَى السِّحْرِ وَالشَّرِّ، وَلَكِنَّكَ احْتَفَظْتَ لِذَاتِكَ بِإِذْنِ الضَّرِّ، فَأَعُوذُ بِمَا احْتَفَظْتَ بِهِ مِمَّا أَقْدَرْتَ عَلَيْهِ، بِحَقِّ قَوْلِكَ: «وَمَا هُمْ بِضَارِّينَ بِهِ مِنْ أَحَدٍ إِلَّا بِإِذْنِ اللَّهِ». [سُورَةُ الْبَقَرَةِ: 102]';

const String _duaaAynText =
    'عَيْنٌ نَظَرَتْ فَاخْتَرَقَتْ، فَأَصَابَهَا إِعْصَارٌ فِيهِ نَارٌ فَاحْتَرَقَتْ. «وَاللَّهُ مِنْ وَرَائِهِمْ مُحِيطٌ، بَلْ هُوَ قُرْآنٌ مَجِيدٌ فِي لَوْحٍ مَحْفُوظٍ». «فَاللَّهُ خَيْرٌ حَافِظًا وَهُوَ أَرْحَمُ الرَّاحِمِينَ».';

const String _duaaKalimatTammatText =
    'أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ الَّتِي لَا يُجَاوِزُهُنَّ بَرٌّ وَلَا فَاجِرٌ، مِنْ شَرِّ مَا خَلَقَ وَذَرَأَ وَبَرَأَ، وَمِنْ شَرِّ مَا يَنْزِلُ مِنَ السَّمَاءِ، وَمِنْ شَرِّ مَا يَعْرُجُ فِيهَا، وَمِنْ شَرِّ مَا ذَرَأَ فِي الْأَرْضِ، وَمِنْ شَرِّ مَا يَخْرُجُ مِنْهَا، وَمِنْ شَرِّ فِتَنِ اللَّيْلِ وَالنَّهَارِ، وَمِنْ شَرِّ كُلِّ طَارِقٍ إِلَّا طَارِقًا يَطْرُقُ بِخَيْرٍ، يَا رَحْمَنُ.';

const String _duaaBismillahDetailedText =
    'بِسْمِ اللَّهِ مَا شَاءَ اللَّهُ، وَلَا يَسُوقُ الْخَيْرَ إِلَّا اللَّهُ. بِسْمِ اللَّهِ مَا شَاءَ اللَّهُ، وَلَا يَصْرِفُ السُّوءَ إِلَّا اللَّهُ. بِسْمِ اللَّهِ مَا شَاءَ اللَّهُ، مَا كَانَ مِنْ نِعْمَةٍ فَمِنَ اللَّهِ. بِسْمِ اللَّهِ وَالْحَمْدُ لِلَّهِ، مُحَمَّدٌ رَسُولُ اللَّهِ، لَا قُوَّةَ إِلَّا بِاللَّهِ. بِسْمِ اللَّهِ عَلَى دِينِي وَنَفْسِي. بِسْمِ اللَّهِ عَلَى أَهْلِي وَمَالِي. بِسْمِ اللَّهِ عَلَى كُلِّ شَيْءٍ أَعْطَانِيهِ رَبِّي. بِسْمِ اللَّهِ خَيْرِ الْأَسْمَاءِ. بِسْمِ اللَّهِ رَبِّ الْأَرْضِ وَالسَّمَاءِ. بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ دَاءٌ. بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ، وَهُوَ السَّمِيعُ الْعَلِيمُ. بِسْمِ اللَّهِ افْتَتَحْتُ، وَبِاللَّهِ اخْتَتَمْتُ، وَعَلَى اللَّهِ تَوَكَّلْتُ. لَا قُوَّةَ إِلَّا بِاللَّهِ، وَاللَّهُ أَكْبَرُ.';

const String _duaaKhawfText =
    'اللَّهُمَّ إِنَّ فِي تَدْبِيرِكَ مَا يُغْنِي عَنِ الْحِيَلِ، وَفِي كَرَمِكَ مَا هُوَ فَوْقَ الْأَمَلِ، وَفِي عَفْوِكَ مَا يَمْحُو الزَّلَلَ، وَفِي حِلْمِكَ مَا يَسُدُّ الْخَلَلَ. اللَّهُمَّ يَا وَلِيِّي فِي نِعْمَتِي، يَا مُؤْنِسِي فِي وَحْشَتِي، يَا مَلَاذِي عِنْدَ كُرْبَتِي، اجْعَلْ مَا أَخَافُهُ وَأَحْذَرُهُ بَرْدًا وَسَلَامًا عَلَى قَلْبِي، كَمَا جَعَلْتَ النَّارَ بَرْدًا وَسَلَامًا عَلَى إِبْرَاهِيمَ.';

// --- Sleep Athkar Texts ---
const String _sleepBismika =
    'بِاسْمِكَ رَبِّي وَضَعْتُ جَنْبِي، وَبِكَ أَرْفَعُهُ، فَإِنْ أَمْسَكْتَ نَفْسِي فَارْحَمْهَا، وَإِنْ أَرْسَلْتَهَا فَاحْفَظْهَا بِمَا تَحْفَظُ بِهِ عِبَادَكَ الصَّالِحِينَ.';
const String _sleepBismikaAllahumma = 'بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا.';
const String _sleepQini =
    'اللَّهُمَّ قِنِي عَذَابَكَ يَوْمَ تَبْعَثُ عِبَادَكَ.';
const String _sleepWudu =
    'اللَّهُمَّ أَسْلَمْتُ نَفْسِي إِلَيْك، وَفَوَّضْتُ أَمْرِي إِلَيْك، وَوَجَّهْتُ وَجْهِي إِلَيْك، وَأَلْجَأْتُ ظَهْرِي إِلَيْك، رَغْبَةً وَرَهْبَةً إِلَيْك، لَا مَلْجَأَ وَلَا مَنْجَا مِنْكَ إِلَّا إِلَيْك، آمَنْتُ بِكِتَابِكَ الَّذِي أَنْزَلْتَ، وَبِنَبِيِّكَ الَّذِي أَرْسَلْتَ.';
const String _surahMulk = 'قِرَاءَةُ سُورَةِ الْمُلْكِ.';

final DhikrSeed _ridhaSeed = DhikrSeed(
  text: _ridhaText,
  reward: 'حقا على الله أن يرضيه',
  virtueDetails:
      'من قال حين يصبح وحين يمسي ثلاث مرات: رضيت بالله رباً وبالإسلام ديناً وبمحمد ﷺ نبياً، كان حقاً على الله أن يرضيه يوم القيامة، وهو تجديد يومي للرضا واليقين.',
  source: 'سنن أبي داود (5072) والترمذي (3389) ومسند أحمد، عن ثوبان رضي الله عنه.',
  count: 3,
  audioUrl: _hisnUrl(87),
  fallbackAudioUrl: _hisnFallbackUrl(87),
  audioTitle: 'رضيت بالله رباً',
);
final DhikrSeed _hisbiAllahSeed = DhikrSeed(
  text: _hisbiAllahText,
  reward: 'كفاية الهم والبلاء',
  virtueDetails:
      'من داوم على قولها سبع مرات صباحاً ومساءً صادقاً متوكلاً على الله، كفاه الله ما أهمّه من أمور الدنيا والآخرة ودفع عنه أسباب القلق والاضطراب.',
  source: 'سنن أبي داود (5081) موقوفاً على أبي الدرداء رضي الله عنه، وعمل اليوم والليلة لابن السني.',
  count: 7,
  audioUrl: _hisnUrl(83),
  fallbackAudioUrl: _hisnFallbackUrl(83),
  audioTitle: 'حسبي الله لا إله إلا هو',
);
final DhikrSeed _bismillahSeed = DhikrSeed(
  text: _bismillahText,
  reward: 'حفظ من كل سوء',
  virtueDetails:
      'من قالها ثلاث مرات إذا أصبح لم تصبه فجأة بلاء حتى يمسي، ومن قالها حين يمسي ثلاث مرات لم تصبه فجأة بلاء حتى يصبح، وفيه توكل وحفظ بأسماء الله الحسنى.',
  source: 'سنن أبي داود (5088) والترمذي (3388) وابن ماجه (3869)، عن عثمان بن عفان رضي الله عنه (حديث حسن صحيح).',
  count: 3,
  audioUrl: _hisnUrl(86),
  fallbackAudioUrl: _hisnFallbackUrl(86),
  audioTitle: 'بسم الله الذي لا يضر',
);
final DhikrSeed _tahlilOptionalSeed = DhikrSeed(
  text: _tahlilText,
  reward: 'توحيد وتجديد الإيمان وذكر عظيم (ذكر إضافي)',
  virtueDetails:
      'من قالها في يوم مائة مرة كانت له عدل عشر رقاب، وكُتبت له مائة حسنة، ومُحيت عنه مائة سيئة، وكانت له حرزاً من الشيطان يومه ذلك حتى يمسي.',
  source: 'متفق عليه: صحيح البخاري (3293) وصحيح مسلم (2691) عن أبي هريرة رضي الله عنه.',
  count: 100,
  isOptional: true,
  audioUrl: _hisnUrl(93),
  fallbackAudioUrl: _hisnFallbackUrl(93),
  audioTitle: 'لا إله إلا الله وحده لا شريك له',
);
final DhikrSeed _subhanAllahSeed = DhikrSeed(
  text: _subhanAllahText,
  reward: 'غفران الذنوب وإن كانت مثل زبد البحر (ذكر إضافي)',
  virtueDetails:
      'من قال حين يصبح وحين يمسي: سبحان الله وبحمده مائة مرة، لم يأتِ أحد يوم القيامة بأفضل مما جاء به إلا أحد قال مثل ما قال أو زاد عليه، وتُحط خطاياه وإن كانت مثل زبد البحر.',
  source: 'صحيح مسلم (2692) ومتفق عليه في فضلها (البخاري 6405 ومسلم 2691) عن أبي هريرة رضي الله عنه.',
  count: 100,
  isOptional: true,
  audioUrl: _hisnUrl(91),
  fallbackAudioUrl: _hisnFallbackUrl(91),
  audioTitle: 'سبحان الله وبحمده',
);
final DhikrSeed _salawatSeed = DhikrSeed(
  text: _salawatText,
  reward: 'الصلاة والسلام على النبي',
  virtueDetails:
      'من صلى على النبي ﷺ حين يصبح عشراً وحين يمسي عشراً أدركته شفاعته ﷺ يوم القيامة، كما أن الصلاة الواحدة يثيب الله بها عشراً.',
  source: 'المعجم الكبير للطبراني عن أبي الدرداء رضي الله عنه (حسنه الألباني في صحيح الجامع 6357).',
  count: 10,
  audioUrl: _hisnUrl(98),
  fallbackAudioUrl: _hisnFallbackUrl(98),
  audioTitle: 'الصلاة على النبي ﷺ',
);

final List<DhikrSeed> _morningSeeds = [
  const DhikrSeed(
    text: _ayatKursiText,
    reward: 'حفظ ورعاية حتى تمسي',
    virtueDetails:
        'أعظم آية في كتاب الله، ومن قرأها حين يصبح أُجير من الجن والشياطين وحُفظ برعاية الله حتى يمسي، وفيها إثبات وحدانية الله وحفظه لخلقه.',
    source: 'النسائي في السنن الكبرى والطبراني عن أبي بن كعب رضي الله عنه (صحيح الترغيب 662)، وأصل فضلها في صحيح مسلم (810) وصحيح البخاري (2311).',
    count: 1,
    audioUrl: _ayatKursiAudioUrl,
    fallbackAudioUrl: _ayatKursiFallbackUrl,
    audioTitle: 'آية الكرسي',
  ),
  DhikrSeed(
    text: _surahIkhlas,
    reward: 'المعوذات (سورة الإخلاص)',
    virtueDetails:
        'تعدل ثلث القرآن الكريم، وبقراءتها ثلاث مرات مع الفلق والناس صباحاً ومساءً تكفي المسلم من كل شر وسوء بإذن الله.',
    source: 'سنن أبي داود (5082) والترمذي (3575) عن عبد الله بن خبيب رضي الله عنه (حديث حسن صحيح)، وفضلها تعدل ثلث القرآن في صحيح البخاري (5013).',
    count: 3,
    audioUrl: _quranSurahUrl(112),
    fallbackAudioUrl: _hisnUrl(76),
    audioTitle: 'سورة الإخلاص',
  ),
  DhikrSeed(
    text: _surahFalaq,
    reward: 'المعوذات (سورة الفلق)',
    virtueDetails:
        'من المعوذتين اللتين لم يُنزَل مثلهما في التحصين والاستعاذة؛ يُستعاذ بها من شر المخلوقات والغاسق والحاسد والسحر، وتكفي مع الإخلاص والناس ثلاثاً من كل شيء.',
    source: 'سنن أبي داود (5082) والترمذي (3575)، وصحيح مسلم (814) عن عقبة بن عامر رضي الله عنه.',
    count: 3,
    audioUrl: _quranSurahUrl(113),
    fallbackAudioUrl: _hisnUrl(76),
    audioTitle: 'سورة الفلق',
  ),
  DhikrSeed(
    text: _surahNas,
    reward: 'المعوذات (سورة الناس)',
    virtueDetails:
        'تحصين عظيم من وساوس الشيطان الخنّاس في الصدور، ومع الإخلاص والفلق ثلاث مرات صباحاً ومساءً تكفيك من كل شر.',
    source: 'سنن أبي داود (5082) والترمذي (3575)، وصحيح مسلم (814) عن عقبة بن عامر رضي الله عنه.',
    count: 3,
    audioUrl: _quranSurahUrl(114),
    fallbackAudioUrl: _hisnUrl(76),
    audioTitle: 'سورة الناس',
  ),
  DhikrSeed(
    text: _morningInvocation,
    reward: 'ذكر وتوحيد وبركة اليوم',
    virtueDetails:
        'إقرار بأن الملك والحمد كله لله مع دخول الصباح، وسؤال الخير والبركة في اليوم وما بعده، والاستعاذة من الكسل وسوء الكبر وعذاب النار والقبر.',
    source: 'صحيح مسلم (2723) عن عبد الله بن مسعود رضي الله عنه.',
    count: 1,
    audioUrl: _hisnUrl(77),
    fallbackAudioUrl: _hisnFallbackUrl(77),
    audioTitle: 'أصبحنا وأصبح الملك لله',
  ),
  DhikrSeed(
    text: _morningLife,
    reward: 'تفويض الأمر لله',
    virtueDetails:
        'اعتراف بقدرة الله في الإحياء والإماتة وتجدّد اليوم بنعمته، وتذكير بالبعث والنشور إليه سبحانه.',
    source: 'سنن الترمذي (3391) وأبي داود (5068) وابن ماجه (3868) عن أبي هريرة رضي الله عنه.',
    count: 1,
    audioUrl: _hisnUrl(78),
    fallbackAudioUrl: _hisnFallbackUrl(78),
    audioTitle: 'اللهم بك أصبحنا',
  ),
  DhikrSeed(
    text: _sayyidIstighfar,
    reward: 'غفران الذنوب إن مت في يومك',
    virtueDetails:
        'أفضل صيغ الاستغفار؛ من قالها من النهار موقناً بها فمات من يومه قبل أن يمسي فهو من أهل الجنة.',
    source: 'صحيح البخاري (6306) عن شداد بن أوس رضي الله عنه.',
    count: 1,
    audioUrl: _hisnUrl(79),
    fallbackAudioUrl: _hisnFallbackUrl(79),
    audioTitle: 'سيد الاستغفار',
  ),
  DhikrSeed(
    text: _morningBlessing,
    reward: 'شكر النعمة وتجديدها',
    virtueDetails:
        'من قالها حين يصبح فقد أدّى شكر يومه، لأن فيها ردّ كل نعمة في النفس والخلق إلى الله وحده واعترافاً بفضله.',
    source: 'سنن أبي داود (5073) والنسائي في السنن الكبرى عن عبد الله بن غنام رضي الله عنه.',
    count: 1,
    audioUrl: _hisnUrl(81),
    fallbackAudioUrl: _hisnFallbackUrl(81),
    audioTitle: 'اللهم ما أصبح بي من نعمة',
  ),
  _ridhaSeed,
  DhikrSeed(
    text: _afwAafiyahText,
    reward: 'دعاء جامع للعفو والعافية والحفظ',
    virtueDetails:
        'لم يكن رسول الله ﷺ يدع هذه الدعوات حين يمسي وحين يصبح؛ فيها سؤال العافية في الدين والدنيا والأهل والمال، وطلب الستر والأمن والحفظ من كل الجهات.',
    source: 'سنن أبي داود (5074) وابن ماجه (3871) عن عبد الله بن عمر رضي الله عنهما (صححه الحاكم ووافقه الذهبي).',
    count: 1,
    audioUrl: _hisnUrl(84),
    fallbackAudioUrl: _hisnFallbackUrl(84),
    audioTitle: 'اللهم إني أسألك العفو والعافية',
  ),
  DhikrSeed(
    text: _aafiniText,
    reward: 'سؤال العافية في البدن والسمع والبصر',
    virtueDetails:
        'دعاء نبوي مبارك يُقال ثلاث مرات صباحاً ومساءً لحفظ الحواس والبدن وسؤال المعافاة في الدنيا والآخرة.',
    source: 'سنن أبي داود (5090) ومسند أحمد عن أبي بكرة رضي الله عنه.',
    count: 3,
    audioUrl: _hisnUrl(82),
    fallbackAudioUrl: _hisnFallbackUrl(82),
    audioTitle: 'اللهم عافني في بدني',
  ),
  DhikrSeed(
    text: _kufrFaqrText,
    reward: 'استعاذة من الكفر والفقر وعذاب القبر',
    virtueDetails:
        'جمع بين الاستعاذة من فقر القلب والدين وفقر الدنيا وعذاب القبر، لما بين الكفر والفقر من فتنة عظيمة إذا لم يصبر العبد.',
    source: 'سنن أبي داود (5090) وسنن النسائي (5465) عن أبي بكرة رضي الله عنه.',
    count: 3,
    audioUrl: _masnunUrl(259),
    fallbackAudioUrl: _masnunFallbackUrl(259),
    audioTitle: 'اللهم إني أعوذ بك من الكفر والفقر',
  ),
  _bismillahSeed,
  _hisbiAllahSeed,
  DhikrSeed(
    text: _ilmNafiText,
    reward: 'سؤال العلم النافع والرزق الطيب والعمل المتقبل',
    virtueDetails:
        'كان النبي ﷺ يقولها بعد السلام من صلاة الفجر، وهي تجمع أصول السعادة: علم يهدي، ورزق حلال طيب، وعمل خالص مقبول.',
    source: 'سنن ابن ماجه (925) ومسند أحمد عن أم سلمة رضي الله عنها.',
    count: 1,
    audioUrl: _hisnUrl(95),
    fallbackAudioUrl: _hisnFallbackUrl(95),
    audioTitle: 'اللهم إني أسألك علماً نافعاً',
  ),
  DhikrSeed(
    text: _yaHayyText,
    reward: 'استغاثة بالله لإصلاح الحال والثبات',
    virtueDetails:
        'وصية النبي ﷺ لابنته فاطمة رضي الله عنها أن تقولها إذا أصبحت وإذا أمست، وفيها تفويض تام لله وطلب التوفيق في كل شأن.',
    source: 'السنن الكبرى للنسائي (10405) والمستدرك للحاكم عن أنس بن مالك رضي الله عنه (حسنه الألباني).',
    count: 1,
    audioUrl: _hisnUrl(88),
    fallbackAudioUrl: _hisnFallbackUrl(88),
    audioTitle: 'يا حي يا قيوم برحمتك أستغيث',
  ),
  DhikrSeed(
    text: _fitrahMorning,
    reward: 'تجديد العهد على التوحيد والفطرة',
    virtueDetails:
        'كان النبي ﷺ يفتتح بها صباحه إقراراً بالثبات على فطرة الإسلام وكلمة التوحيد واتباع سنة النبي ﷺ وملة إبراهيم عليه السلام.',
    source: 'مسند أحمد (15360) والسنن الكبرى للنسائي عن عبد الرحمن بن أبزى رضي الله عنه.',
    count: 1,
    audioUrl: _hisnUrl(90),
    fallbackAudioUrl: _hisnFallbackUrl(90),
    audioTitle: 'أصبحنا على فطرة الإسلام',
  ),
  DhikrSeed(
    text: _faterText,
    reward: 'تفويض الأمر لله والاستعاذة من النفس والشيطان',
    virtueDetails:
        'علّمها النبي ﷺ لأبي بكر الصديق رضي الله عنه ليقولها إذا أصبح وإذا أمسى وإذا أخذ مضجعه؛ حماية من شر النفس والشيطان والوقوع في المعاصي أو ظلم المسلمين.',
    source: 'سنن أبي داود (5067) والترمذي (3392) وقال: حسن صحيح، عن أبي هريرة رضي الله عنه.',
    count: 1,
    audioUrl: _hisnUrl(85),
    fallbackAudioUrl: _hisnFallbackUrl(85),
    audioTitle: 'اللهم فاطر السماوات والأرض',
  ),
  DhikrSeed(
    text: _subhanAllah3Text,
    reward: 'تسبيح وتعظيم لله بألفاظ جامعة',
    virtueDetails:
        'أربع كلمات ثقيلة في الميزان علّمها النبي ﷺ لأم المؤمنين جويرية رضي الله عنها، وتعدل ساعات طويلة من الذكر المتواصل.',
    source: 'صحيح مسلم (2726) عن أم المؤمنين جويرية بنت الحارث رضي الله عنها.',
    count: 3,
    audioUrl: _hisnUrl(94),
    fallbackAudioUrl: _hisnFallbackUrl(94),
    audioTitle: 'سبحان الله وبحمده عدد خلقه',
  ),
  DhikrSeed(
    text: _aoodhuKalimahText,
    reward: 'تحصين واستعاذة من كل شر',
    virtueDetails:
        'الاستعاذة بكلمات الله الكاملة الشافية من شر كل مخلوق مؤذٍ؛ من قالها حين يمسي لم يضره لدغة أو أذى في ليلته، وتُشرع في الصباح والمساء.',
    source: 'صحيح مسلم (2708) وسنن الترمذي (3604) عن أبي هريرة رضي الله عنه.',
    count: 3,
    audioUrl: _hisnUrl(97),
    fallbackAudioUrl: _hisnFallbackUrl(97),
    audioTitle: 'أعوذ بكلمات الله التامات',
  ),
  _salawatSeed,

  // الأدعية والتحصينات الإضافية المفصلة
  const DhikrSeed(
    text: _duaaIblisText,
    reward: 'استعاذة وتحصين من كيد العدو والشيطان',
    virtueDetails:
        'دعاء تحصين مأثور يتضمن الاستعاذة بالله من وساوس الشيطان ومكائده، واللجوء إلى حول الله وقوته لإبعاد كيده.',
    source: 'من الأدعية المأثورة في التحصين والرقية (ليس حديثاً مرفوعاً مسنداً).',
    count: 1,
  ),
  const DhikrSeed(
    text: _duaaSihrText,
    reward: 'حماية واستعاذة من السحر والشيطان وكل ذي شر',
    virtueDetails:
        'توسّل إلى الله بقدرته وإرادته بأن الضر والنفع بيده وحده سبحانه، استناداً إلى قوله تعالى: ﴿وَمَا هُمْ بِضَارِّينَ بِهِ مِنْ أَحَدٍ إِلَّا بِإِذْنِ اللَّهِ﴾.',
    source: 'من أدعية الرقية والتحصين المأثورة المستمدة من آية سورة البقرة (102).',
    count: 1,
  ),
  const DhikrSeed(
    text: _duaaAynText,
    reward: 'تحصين ودفع للعين والحسد والشرور',
    virtueDetails:
        'دعاء رقية وتحصين يُقرأ مع آيات الحفظ من سورتَي البروج ويوسف (فالله خير حافظاً وهو أرحم الراحمين) طلباً للوقاية من العين والحسد.',
    source: 'من أدعية الرقية الشرعية المأثورة المقترنة بآيات من سورة البروج (20-22) ويوسف (64).',
    count: 1,
  ),
  const DhikrSeed(
    text: _duaaKalimatTammatText,
    reward: 'حفظ شامل واستعاذة جامعة من طوارق الليل والنهار',
    virtueDetails:
        'الاستعاذة الجامعة التي نزل بها جبريل عليه السلام على النبي ﷺ ليلة كيد الشياطين، وفيها التحصين من شر ما في السماء والأرض وفتن الليل والنهار.',
    source: 'مسند أحمد (15461) وموطأ مالك عن عبد الرحمن بن خنبش رضي الله عنه (صححه الألباني في السلسلة الصحيحة).',
    count: 1,
  ),
  const DhikrSeed(
    text: _duaaBismillahDetailedText,
    reward: 'بركة وتحصين وحفظ للنفس والأهل والمال والنعمة',
    virtueDetails:
        'ترديد اسم الله والتوكل عليه في الدين والنفس والأهل والمال، استمداداً لمعنى التفويض والحفظ الإلهي.',
    source: 'من الأدعية المأثورة في التحصين (مجموع من أذكار التسمية المأثورة وحديث «بسم الله الذي لا يضر مع اسمه شيء»).',
    count: 1,
  ),
  const DhikrSeed(
    text: _duaaKhawfText,
    reward: 'دعاء عند الخوف والكرب والشدائد وسؤال السكينة',
    virtueDetails:
        'مناجاة صادقة في أوقات القلق والشدة تطلب من الله السكينة واللطف والفرج، وتستحضر معجزة نجاة إبراهيم عليه السلام.',
    source: 'من الأدعية المأثورة للسكينة وتفريج الكرب (ليس حديثاً نبوياً مسنداً).',
    count: 1,
  ),
];

final List<DhikrSeed> _eveningSeeds = [
  const DhikrSeed(
    text: _ayatKursiText,
    reward: 'حفظ ورعاية حتى تصبح',
    virtueDetails:
        'أعظم آية في كتاب الله، ومن قرأها حين يمسي أُجير من الجن والشياطين وحُفظ برعاية الله حتى يصبح.',
    source: 'النسائي في السنن الكبرى والطبراني عن أبي بن كعب رضي الله عنه (صحيح الترغيب 662)، وأصل فضلها في صحيح مسلم (810) وصحيح البخاري (2311).',
    count: 1,
    audioUrl: _ayatKursiAudioUrl,
    fallbackAudioUrl: _ayatKursiFallbackUrl,
    audioTitle: 'آية الكرسي',
  ),
  DhikrSeed(
    text: _surahIkhlas,
    reward: 'المعوذات (سورة الإخلاص)',
    virtueDetails:
        'تعدل ثلث القرآن الكريم، وبقراءتها ثلاث مرات مع الفلق والناس مساءً وصباحاً تكفي المسلم من كل شر وسوء بإذن الله.',
    source: 'سنن أبي داود (5082) والترمذي (3575) عن عبد الله بن خبيب رضي الله عنه (حديث حسن صحيح).',
    count: 3,
    audioUrl: _quranSurahUrl(112),
    fallbackAudioUrl: _hisnUrl(76),
    audioTitle: 'سورة الإخلاص',
  ),
  DhikrSeed(
    text: _surahFalaq,
    reward: 'المعوذات (سورة الفلق)',
    virtueDetails:
        'تحصين عظيم في المساء من شر ما خلق الله ومن غاسق الليل إذا وقب ومن الحاسد والسحر، وتكفي مع الإخلاص والناس ثلاثاً من كل شيء.',
    source: 'سنن أبي داود (5082) والترمذي (3575)، وصحيح مسلم (814) عن عقبة بن عامر رضي الله عنه.',
    count: 3,
    audioUrl: _quranSurahUrl(113),
    fallbackAudioUrl: _hisnUrl(76),
    audioTitle: 'سورة الفلق',
  ),
  DhikrSeed(
    text: _surahNas,
    reward: 'المعوذات (سورة الناس)',
    virtueDetails:
        'تحصين عظيم من وساوس الشيطان الخنّاس في الصدور، ومع الإخلاص والفلق ثلاث مرات مساءً وصباحاً تكفيك من كل شيء.',
    source: 'سنن أبي داود (5082) والترمذي (3575)، وصحيح مسلم (814) عن عقبة بن عامر رضي الله عنه.',
    count: 3,
    audioUrl: _quranSurahUrl(114),
    fallbackAudioUrl: _hisnUrl(76),
    audioTitle: 'سورة الناس',
  ),
  DhikrSeed(
    text: _eveningInvocation,
    reward: 'ذكر وتوحيد وبركة الليل',
    virtueDetails:
        'إقرار بأن الملك والحمد كله لله مع دخول المساء، وسؤال خير الليلة وما بعدها، والاستعاذة من الكسل وسوء الكبر وعذاب النار والقبر.',
    source: 'صحيح مسلم (2723) عن عبد الله بن مسعود رضي الله عنه.',
    count: 1,
    audioUrl: _masnunUrl(79),
    fallbackAudioUrl: _masnunFallbackUrl(79),
    audioTitle: 'أمسينا وأمسى الملك لله',
  ),
  DhikrSeed(
    text: _eveningLife,
    reward: 'تفويض الأمر لله',
    virtueDetails:
        'اعتراف بقدرة الله في الإحياء والإماتة وتجدّد المساء بنعمته، وتذكير بأن المصير إليه سبحانه.',
    source: 'سنن الترمذي (3391) وأبي داود (5068) وابن ماجه (3868) عن أبي هريرة رضي الله عنه.',
    count: 1,
    audioUrl: _masnunUrl(81),
    fallbackAudioUrl: _masnunFallbackUrl(81),
    audioTitle: 'اللهم بك أمسينا',
  ),
  DhikrSeed(
    text: _sayyidIstighfar,
    reward: 'غفران الذنوب إن مت في ليلتك',
    virtueDetails:
        'سيد الاستغفار؛ من قالها من الليل وهو موقن بها فمات قبل أن يصبح فهو من أهل الجنة.',
    source: 'صحيح البخاري (6306) عن شداد بن أوس رضي الله عنه.',
    count: 1,
    audioUrl: _hisnUrl(79),
    fallbackAudioUrl: _hisnFallbackUrl(79),
    audioTitle: 'سيد الاستغفار',
  ),
  const DhikrSeed(
    text: _eveningBlessing,
    reward: 'شكر النعمة وتجديدها',
    virtueDetails:
        'من قالها حين يمسي فقد أدّى شكر ليلته، لأن فيها ردّ كل نعمة في النفس والخلق إلى الله وحده واعترافاً بفضله.',
    source: 'سنن أبي داود (5073) والنسائي في السنن الكبرى عن عبد الله بن غنام رضي الله عنه.',
    count: 1,
    audioUrl: _eveningBlessingAudioUrl,
    audioTitle: 'اللهم ما أمسى بي من نعمة',
  ),
  _ridhaSeed,
  DhikrSeed(
    text: _afwAafiyahText,
    reward: 'دعاء جامع للعفو والعافية والحفظ',
    virtueDetails:
        'لم يكن رسول الله ﷺ يدع هذه الدعوات حين يمسي وحين يصبح؛ فيها سؤال العافية في الدين والدنيا والأهل والمال، وطلب الستر والأمن والحفظ من كل الجهات.',
    source: 'سنن أبي داود (5074) وابن ماجه (3871) عن عبد الله بن عمر رضي الله عنهما (صححه الحاكم ووافقه الذهبي).',
    count: 1,
    audioUrl: _hisnUrl(84),
    fallbackAudioUrl: _hisnFallbackUrl(84),
    audioTitle: 'اللهم إني أسألك العفو والعافية',
  ),
  DhikrSeed(
    text: _aafiniText,
    reward: 'سؤال العافية في البدن والسمع والبصر',
    virtueDetails:
        'دعاء نبوي مبارك يُقال ثلاث مرات مساءً وصباحاً لحفظ الحواس والبدن وسؤال المعافاة في الدنيا والآخرة.',
    source: 'سنن أبي داود (5090) ومسند أحمد عن أبي بكرة رضي الله عنه.',
    count: 3,
    audioUrl: _hisnUrl(82),
    fallbackAudioUrl: _hisnFallbackUrl(82),
    audioTitle: 'اللهم عافني في بدني',
  ),
  DhikrSeed(
    text: _kufrFaqrText,
    reward: 'استعاذة من الكفر والفقر وعذاب القبر',
    virtueDetails:
        'جمع بين الاستعاذة من فقر القلب والدين وفقر الدنيا وعذاب القبر، لما بين الكفر والفقر من فتنة عظيمة إذا لم يصبر العبد.',
    source: 'سنن أبي داود (5090) وسنن النسائي (5465) عن أبي بكرة رضي الله عنه.',
    count: 3,
    audioUrl: _masnunUrl(259),
    fallbackAudioUrl: _masnunFallbackUrl(259),
    audioTitle: 'اللهم إني أعوذ بك من الكفر والفقر',
  ),
  _bismillahSeed,
  _hisbiAllahSeed,
  DhikrSeed(
    text: _yaHayyText,
    reward: 'استغاثة بالله لإصلاح الحال والثبات',
    virtueDetails:
        'وصية النبي ﷺ لابنته فاطمة رضي الله عنها أن تقولها إذا أصبحت وإذا أمست، وفيها تفويض تام لله وطلب التوفيق في كل شأن.',
    source: 'السنن الكبرى للنسائي (10405) والمستدرك للحاكم عن أنس بن مالك رضي الله عنه (حسنه الألباني).',
    count: 1,
    audioUrl: _hisnUrl(88),
    fallbackAudioUrl: _hisnFallbackUrl(88),
    audioTitle: 'يا حي يا قيوم برحمتك أستغيث',
  ),
  DhikrSeed(
    text: _fitrahEvening,
    reward: 'تجديد العهد على التوحيد والفطرة',
    virtueDetails:
        'يُقال في المساء إقراراً بالثبات على فطرة الإسلام وكلمة التوحيد واتباع سنة النبي ﷺ وملة إبراهيم عليه السلام.',
    source: 'مسند أحمد (15360) والسنن الكبرى للنسائي عن عبد الرحمن بن أبزى رضي الله عنه.',
    count: 1,
    audioUrl: _masnunUrl(85),
    fallbackAudioUrl: _masnunFallbackUrl(85),
    audioTitle: 'أمسينا على فطرة الإسلام',
  ),
  DhikrSeed(
    text: _faterText,
    reward: 'تفويض الأمر لله والاستعاذة من النفس والشيطان',
    virtueDetails:
        'علّمها النبي ﷺ لأبي بكر الصديق رضي الله عنه ليقولها إذا أصبح وإذا أمسى وإذا أخذ مضجعه؛ حماية من شر النفس والشيطان والوقوع في المعاصي.',
    source: 'سنن أبي داود (5067) والترمذي (3392) وقال: حسن صحيح، عن أبي هريرة رضي الله عنه.',
    count: 1,
    audioUrl: _hisnUrl(85),
    fallbackAudioUrl: _hisnFallbackUrl(85),
    audioTitle: 'اللهم فاطر السماوات والأرض',
  ),
  DhikrSeed(
    text: _subhanAllah3Text,
    reward: 'تسبيح وتعظيم لله بألفاظ جامعة',
    virtueDetails:
        'أربع كلمات ثقيلة في الميزان علّمها النبي ﷺ لأم المؤمنين جويرية رضي الله عنها، وتعدل ساعات طويلة من الذكر المتواصل.',
    source: 'صحيح مسلم (2726) عن أم المؤمنين جويرية بنت الحارث رضي الله عنها.',
    count: 3,
    audioUrl: _hisnUrl(94),
    fallbackAudioUrl: _hisnFallbackUrl(94),
    audioTitle: 'سبحان الله وبحمده عدد خلقه',
  ),
  DhikrSeed(
    text: _aoodhuKalimahText,
    reward: 'تحصين واستعاذة من كل شر',
    virtueDetails:
        'من قالها حين يمسي ثلاث مرات لم يضره لدغة أو حُمة تلك الليلة، وهي استعاذة جامعة بكلمات الله الكاملة من شر كل مخلوق.',
    source: 'صحيح مسلم (2708) وسنن الترمذي (3604) عن أبي هريرة رضي الله عنه.',
    count: 3,
    audioUrl: _hisnUrl(97),
    fallbackAudioUrl: _hisnFallbackUrl(97),
    audioTitle: 'أعوذ بكلمات الله التامات',
  ),
  _salawatSeed,

  // الأدعية والتحصينات الإضافية المفصلة
  const DhikrSeed(
    text: _duaaIblisText,
    reward: 'استعاذة وتحصين من كيد العدو والشيطان',
    virtueDetails:
        'دعاء تحصين مأثور يتضمن الاستعاذة بالله من وساوس الشيطان ومكائده، واللجوء إلى حول الله وقوته لإبعاد كيده.',
    source: 'من الأدعية المأثورة في التحصين والرقية (ليس حديثاً مرفوعاً مسنداً).',
    count: 1,
  ),
  const DhikrSeed(
    text: _duaaSihrText,
    reward: 'حماية واستعاذة من السحر والشيطان وكل ذي شر',
    virtueDetails:
        'توسّل إلى الله بقدرته وإرادته بأن الضر والنفع بيده وحده سبحانه، استناداً إلى قوله تعالى: ﴿وَمَا هُمْ بِضَارِّينَ بِهِ مِنْ أَحَدٍ إِلَّا بِإِذْنِ اللَّهِ﴾.',
    source: 'من أدعية الرقية والتحصين المأثورة المستمدة من آية سورة البقرة (102).',
    count: 1,
  ),
  const DhikrSeed(
    text: _duaaAynText,
    reward: 'تحصين ودفع للعين والحسد والشرور',
    virtueDetails:
        'دعاء رقية وتحصين يُقرأ مع آيات الحفظ من سورتَي البروج ويوسف (فالله خير حافظاً وهو أرحم الراحمين) طلباً للوقاية من العين والحسد.',
    source: 'من أدعية الرقية الشرعية المأثورة المقترنة بآيات من سورة البروج (20-22) ويوسف (64).',
    count: 1,
  ),
  const DhikrSeed(
    text: _duaaKalimatTammatText,
    reward: 'حفظ شامل واستعاذة جامعة من طوارق الليل والنهار',
    virtueDetails:
        'الاستعاذة الجامعة التي نزل بها جبريل عليه السلام على النبي ﷺ ليلة كيد الشياطين، وفيها التحصين من شر ما في السماء والأرض وفتن الليل والنهار.',
    source: 'مسند أحمد (15461) وموطأ مالك عن عبد الرحمن بن خنبش رضي الله عنه (صححه الألباني في السلسلة الصحيحة).',
    count: 1,
  ),
  const DhikrSeed(
    text: _duaaBismillahDetailedText,
    reward: 'بركة وتحصين وحفظ للنفس والأهل والمال والنعمة',
    virtueDetails:
        'ترديد اسم الله والتوكل عليه في الدين والنفس والأهل والمال، استمداداً لمعنى التفويض والحفظ الإلهي.',
    source: 'من الأدعية المأثورة في التحصين (مجموع من أذكار التسمية المأثورة وحديث «بسم الله الذي لا يضر مع اسمه شيء»).',
    count: 1,
  ),
  const DhikrSeed(
    text: _duaaKhawfText,
    reward: 'دعاء عند الخوف والكرب والشدائد وسؤال السكينة',
    virtueDetails:
        'مناجاة صادقة في أوقات القلق والشدة تطلب من الله السكينة واللطف والفرج، وتستحضر معجزة نجاة إبراهيم عليه السلام.',
    source: 'من الأدعية المأثورة للسكينة وتفريج الكرب (ليس حديثاً نبوياً مسنداً).',
    count: 1,
  ),
];

final List<DhikrSeed> _sleepSeeds = [
  DhikrSeed(
    text: _sleepBismika,
    reward: 'حفظ النفس وتسليمها لله',
    virtueDetails:
        'يُقال عند الاضطجاع على الشق الأيمن؛ فيه تفويض النفس إلى الله في النوم والموت، وطلب الرحمة إن قُبضت الروح، والحفظ إن أُرسلت للحياة.',
    source: 'متفق عليه: صحيح البخاري (6320) وصحيح مسلم (2714) عن أبي هريرة رضي الله عنه.',
    count: 1,
    audioUrl: _hisnUrl(102),
    fallbackAudioUrl: _hisnFallbackUrl(102),
    audioTitle: 'باسمك ربي وضعت جنبي',
  ),
  const DhikrSeed(
    text: _ayatKursiText,
    reward: 'لا يزال عليك من الله حافظ ولا يقربك شيطان',
    virtueDetails:
        'من قرأ آية الكرسي إذا أوى إلى فراشه لا يزال عليه من الله حافظ، ولا يقربه شيطان حتى يصبح.',
    source: 'صحيح البخاري (2311 / 5010) في حديث أبي هريرة رضي الله عنه.',
    count: 1,
    audioUrl: _ayatKursiAudioUrl,
    fallbackAudioUrl: _ayatKursiFallbackUrl,
    audioTitle: 'آية الكرسي',
  ),
  DhikrSeed(
    text: _sleepBismikaAllahumma,
    reward: 'ذكر الموت والحياة بالله',
    virtueDetails:
        'كان النبي ﷺ إذا أخذ مضجعه من الليل وضع يده تحت خده ثم قال: باسمك اللهم أموت وأحيا، ربطاً للنوم بالموت واليقظة بالبعث.',
    source: 'صحيح البخاري (6312 / 6314) عن حذيفة بن اليمان والبراء بن عازب رضي الله عنهما.',
    count: 1,
    audioUrl: _hisnUrl(105),
    fallbackAudioUrl: _hisnFallbackUrl(105),
    audioTitle: 'باسمك اللهم أموت وأحيا',
  ),
  DhikrSeed(
    text: _sleepQini,
    reward: 'نجاة من العذاب يوم القيامة',
    virtueDetails:
        'كان النبي ﷺ إذا أراد أن يرقد وضع يده اليمنى تحت خده الأيمن ثم قالها ثلاث مرات طلباً للأمان يوم البعث.',
    source: 'سنن أبي داود (5045) والترمذي (3398) عن البراء بن عازب وحفصة رضي الله عنهما.',
    count: 3,
    audioUrl: _hisnUrl(104),
    fallbackAudioUrl: _hisnFallbackUrl(104),
    audioTitle: 'اللهم قني عذابك يوم تبعث عبادك',
  ),
  DhikrSeed(
    text: _surahIkhlas,
    reward: 'تعدل ثلث القرآن',
    virtueDetails:
        'كان النبي ﷺ إذا أوى إلى فراشه كل ليلة جمع كفيه ثم نفث فيهما وقرأ: قل هو الله أحد، وقل أعوذ برب الفلق، وقل أعوذ برب الناس، ثم مسح بهما ما استطاع من جسده ثلاث مرات.',
    source: 'صحيح البخاري (5017) عن عائشة رضي الله عنها.',
    count: 3,
    audioUrl: _quranSurahUrl(112),
    fallbackAudioUrl: _hisnUrl(99),
    audioTitle: 'سورة الإخلاص',
  ),
  DhikrSeed(
    text: _surahFalaq,
    reward: 'تحصين من الشرور',
    virtueDetails:
        'سنة النفث والمسح بالمعوذات ثلاث مرات عند النوم لتحصين الجسد والنفس من كل شر وسحر وحسد.',
    source: 'صحيح البخاري (5017) عن عائشة رضي الله عنها.',
    count: 3,
    audioUrl: _quranSurahUrl(113),
    fallbackAudioUrl: _hisnUrl(99),
    audioTitle: 'سورة الفلق',
  ),
  DhikrSeed(
    text: _surahNas,
    reward: 'تحصين من الوسواس',
    virtueDetails:
        'ختم المسح بالمعوذات قبل النوم بسورة الناس للوقاية من وسواس الشيطان والكوابيس والأحلام المزعجة.',
    source: 'صحيح البخاري (5017) عن عائشة رضي الله عنها.',
    count: 3,
    audioUrl: _quranSurahUrl(114),
    fallbackAudioUrl: _hisnUrl(99),
    audioTitle: 'سورة الناس',
  ),
  DhikrSeed(
    text: _sleepWudu,
    reward: 'من مات عليها مات على الفطرة',
    virtueDetails:
        'قال النبي ﷺ للبراء بن عازب: إذا أتيت مضجعك فتوضأ وضوءك للصلاة ثم اضطجع على شقك الأيمن وقلها، فإن مت من ليلتك فأنت على الفطرة، واجعلهن آخر ما تتكلم به.',
    source: 'متفق عليه: صحيح البخاري (247 / 6311) وصحيح مسلم (2710) عن البراء بن عازب رضي الله عنه.',
    count: 1,
    audioUrl: _hisnUrl(111),
    fallbackAudioUrl: _hisnFallbackUrl(111),
    audioTitle: 'اللهم أسلمت نفسي إليك',
  ),
  DhikrSeed(
    text: 'سبحان الله',
    reward: 'خير من خادم (التسبيح)',
    virtueDetails:
        'تسبيح فاطمة رضي الله عنها عند النوم (33 سبحان الله، 33 الحمد لله، 34 الله أكبر)؛ أرشدها النبي ﷺ إليها وقال: هذا خير لكما من خادم، لما تمنحه من قوة وبركة في البدن والوقت.',
    source: 'متفق عليه: صحيح البخاري (3705 / 5361) وصحيح مسلم (2727) عن علي وفاطمة رضي الله عنهما.',
    count: 33,
    audioUrl: _hisnUrl(106),
    fallbackAudioUrl: _hisnFallbackUrl(106),
    audioRepeatOverride: 1,
    audioTitle: 'التسبيح قبل النوم (٣٣/٣٣/٣٤)',
  ),
  const DhikrSeed(
    text: 'الحمد لله',
    reward: 'خير من خادم (التحميد)',
    virtueDetails:
        'الجزء الثاني من تسبيح فاطمة رضي الله عنها عند النوم (33 مرة)؛ شكر لله على نعمه طوال اليوم وراحة للقلب قبل المنام.',
    source: 'متفق عليه: صحيح البخاري (3705 / 5361) وصحيح مسلم (2727) عن علي وفاطمة رضي الله عنهما.',
    count: 33,
  ),
  const DhikrSeed(
    text: 'الله أكبر',
    reward: 'خير من خادم (التكبير)',
    virtueDetails:
        'تمام المائة في تسبيح النوم (34 مرة)؛ تعظيم لله في ختام اليوم وإعانة على النشاط والبركة في اليوم التالي.',
    source: 'متفق عليه: صحيح البخاري (3705 / 5361) وصحيح مسلم (2727) عن علي وفاطمة رضي الله عنهما.',
    count: 34,
  ),
  DhikrSeed(
    text: _surahMulk,
    reward: 'تنجي من عذاب القبر وتشفع لصاحبها',
    virtueDetails:
        'كان النبي ﷺ لا ينام حتى يقرأ سورة السجدة وسورة الملك؛ وهي المانعة المنجية التي تجادل عن صاحبها حتى تُدخله الجنة وتنجيه من عذاب القبر.',
    source: 'سنن الترمذي (2891 / 2892) وأبي داود (1400) وابن ماجه (3786) عن أبي هريرة وجابر رضي الله عنهما، والمستدرك للحاكم عن ابن مسعود.',
    count: 1,
    audioUrl: _quranSurahUrl(67),
    fallbackAudioUrl: _hisnUrl(110),
    audioRepeatOverride: 1,
    audioTitle: 'سورة الملك كاملة',
  ),
];

List<DhikrItem> buildMorningAthkar() => [
      ..._buildAthkar(_morningSeeds),
      ...CustomAthkarRepository.getForMorning(),
      ..._buildAthkar([_tahlilOptionalSeed, _subhanAllahSeed]),
    ];

List<DhikrItem> buildEveningAthkar() => [
      ..._buildAthkar(_eveningSeeds),
      ...CustomAthkarRepository.getForEvening(),
      ..._buildAthkar([_tahlilOptionalSeed, _subhanAllahSeed]),
    ];

List<DhikrItem> buildSleepAthkar() => _buildAthkar(_sleepSeeds);

List<DhikrItem> _buildAthkar(List<DhikrSeed> seeds) {
  return seeds
      .map((seed) => DhikrItem(
            text: seed.text,
            reward: seed.reward,
            virtueDetails: seed.virtueDetails,
            source: seed.source,
            count: seed.count,
            isOptional: seed.isOptional,
            audioUrl: seed.audioUrl,
            fallbackAudioUrl: seed.fallbackAudioUrl,
            audioRepeatOverride: seed.audioRepeatOverride,
            audioTitle: seed.audioTitle,
          ))
      .toList(growable: false);
}
