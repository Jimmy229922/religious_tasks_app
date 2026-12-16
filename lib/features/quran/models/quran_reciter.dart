class QuranReciter {
  final String id;
  final String name;
  final String subtitle;
  final String folder;
  final int bitrateKbps;
  final int approxSecondsPerPage;

  const QuranReciter({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.folder,
    this.bitrateKbps = 64,
    this.approxSecondsPerPage = 120,
  });

  String buildAyahUrl(int surahNumber, int ayahNumber) {
    final surah = surahNumber.toString().padLeft(3, '0');
    final ayah = ayahNumber.toString().padLeft(3, '0');
    return 'https://everyayah.com/data/$folder/$surah$ayah.mp3';
  }
}

class QuranReciters {
  static const List<QuranReciter> all = [
    QuranReciter(
      id: 'husary',
      name: 'الشيخ محمود خليل الحصري',
      subtitle: 'مرتل متقن للتعليم وضبط القراءة',
      folder: 'Husary_64kbps',
      bitrateKbps: 64,
      approxSecondsPerPage: 135,
    ),
    QuranReciter(
      id: 'minshawi',
      name: 'الشيخ محمد صديق المنشاوي',
      subtitle: 'ترتيل خاشع بالصوت الندي',
      folder: 'Minshawy_Murattal_128kbps',
      bitrateKbps: 128,
      approxSecondsPerPage: 125,
    ),
    QuranReciter(
      id: 'alafasy',
      name: 'الشيخ مشاري راشد العفاسي',
      subtitle: 'تلاوة واضحة ومحببة للمراجعة',
      folder: 'Alafasy_64kbps',
      bitrateKbps: 64,
      approxSecondsPerPage: 115,
    ),
    QuranReciter(
      id: 'abdul_basit',
      name: 'الشيخ عبد الباسط عبد الصمد',
      subtitle: 'مصحف مرتل بأداء متزن',
      folder: 'Abdul_Basit_Murattal_64kbps',
      bitrateKbps: 64,
      approxSecondsPerPage: 130,
    ),
    QuranReciter(
      id: 'muaiqly',
      name: 'الشيخ ماهر المعيقلي',
      subtitle: 'ترتيل هادئ من المسجد الحرام',
      folder: 'Maher_AlMuaiqly_64kbps',
      bitrateKbps: 64,
      approxSecondsPerPage: 105,
    ),
    QuranReciter(
      id: 'dosari',
      name: 'الشيخ ياسر الدوسري',
      subtitle: 'تلاوة مؤثرة واضحة المخارج',
      folder: 'Yasser_Ad-Dussary_128kbps',
      bitrateKbps: 128,
      approxSecondsPerPage: 115,
    ),
  ];

  static QuranReciter byId(String? id) {
    if (id == null || id.isEmpty) return all.first;
    for (final reciter in all) {
      if (reciter.id == id) return reciter;
    }
    return all.first;
  }
}
