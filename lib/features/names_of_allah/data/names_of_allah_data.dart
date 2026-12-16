class NameOfAllah {
  final int id;
  final String name;
  final String meaning;
  final String supplication;
  final int fullTrackStartMs;
  final String audioFileName;

  const NameOfAllah({
    required this.id,
    required this.name,
    required this.meaning,
    required this.supplication,
    required this.fullTrackStartMs,
    required this.audioFileName,
  });

  String get primaryAudioUrl => id == 1
      ? 'https://cdn.jsdelivr.net/gh/MohammedAbidNafi/99-Names-of-Allah@master/app/src/main/res/raw/$audioFileName'
      : 'https://cdn.jsdelivr.net/gh/ProgrammerHasan/99-names-of-allah-audios@main/$audioFileName';

  String get fallbackAudioUrl => id == 1
      ? 'https://raw.githubusercontent.com/MohammedAbidNafi/99-Names-of-Allah/master/app/src/main/res/raw/$audioFileName'
      : 'https://raw.githubusercontent.com/ProgrammerHasan/99-names-of-allah-audios/main/$audioFileName';

  String get cacheExtension => audioFileName.endsWith('.ogg') ? 'ogg' : 'mp3';
}

class NamesOfAllahData {
  static const String fullRecitationUrl =
      'https://cdn.jsdelivr.net/gh/codexahmar/Asma-Ul-Husna@master/assets/audio/names.mp3';
  static const String fullRecitationFallbackUrl =
      'https://raw.githubusercontent.com/codexahmar/Asma-Ul-Husna/master/assets/audio/names.mp3';

  static NameOfAllah byId(int id) {
    final clamped = id.clamp(1, names.length);
    return names[clamped - 1];
  }

  static int nameIdAtPositionMs(int positionMs) {
    int low = 0;
    int high = names.length - 1;
    int resultIndex = 0;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (names[mid].fullTrackStartMs <= positionMs) {
        resultIndex = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return names[resultIndex].id;
  }

  static const List<NameOfAllah> names = [
    NameOfAllah(id: 1, name: "اللَّه", meaning: "الاسم العلم الأعظم الذي يتضمن كل صفات الكمال والجلال.", supplication: "يا الله، اهدني وسددني وثبت قلبي على دينك.", fullTrackStartMs: 0, audioFileName: "allah.ogg"),
    NameOfAllah(id: 2, name: "الرَّحْمَن", meaning: "كثير الرحمة الواسعة لجميع خلقه في الدنيا.", supplication: "يا رحمن، ارحمني برحمتك الواسعة التي وسعت كل شيء.", fullTrackStartMs: 16110, audioFileName: "01_ar_rahman.mp3"),
    NameOfAllah(id: 3, name: "الرَّحِيم", meaning: "المنعم بالرحمة الخاصة بعباده المؤمنين في الآخرة.", supplication: "يا رحيم، ارحم ضعفي واغفر ذنبي واجعلني من عبادك الصالحين.", fullTrackStartMs: 19180, audioFileName: "02_ar_rahim.mp3"),
    NameOfAllah(id: 4, name: "الْمَلِك", meaning: "صاحب الملك والمالك لجميع الأشياء، التصرف الكامل فيها.", supplication: "يا ملك، مالك الملك، ارزقني القناعة واصلح لي شأني كله.", fullTrackStartMs: 20800, audioFileName: "03_al_malik.mp3"),
    NameOfAllah(id: 5, name: "الْقُدُّوس", meaning: "المنزه عن كل عيب ونقص، الطاهر من كل شوائب.", supplication: "يا قدوس، طهر قلبي من النفاق وعملي من الرياء.", fullTrackStartMs: 22230, audioFileName: "04_al_quddus.mp3"),
    NameOfAllah(id: 6, name: "السَّلاَم", meaning: "السالم من العيوب والنقائص، المفيض السلام والأمان على خلقه.", supplication: "اللهم أنت السلام ومنك السلام تباركت يا ذا الجلال والإكرام.", fullTrackStartMs: 23810, audioFileName: "05_as_salam.mp3"),
    NameOfAllah(id: 7, name: "الْمُؤْمِن", meaning: "المصدق لرسله والوافي بوعده، المأمون من ظلمه.", supplication: "يا مؤمن، آمن روعاتي واجعلني آمناً يوم الفزع الأكبر.", fullTrackStartMs: 25530, audioFileName: "06_al_mumin.mp3"),
    NameOfAllah(id: 8, name: "الْمُهَيْمِن", meaning: "الرقيب الشاهد على كل شيء، الحافظ والمسيطر على عباده.", supplication: "يا مهيمن، احفظني بحفظك واحرصني بعينك التي لا تنام.", fullTrackStartMs: 27050, audioFileName: "07_al_muhaymin.mp3"),
    NameOfAllah(id: 9, name: "الْعَزِيز", meaning: "القوي الذي لا يغلب، الغالب على أمره.", supplication: "يا عزيز، أعزني بطاعتك ولا تذلني بمعصيتك.", fullTrackStartMs: 28760, audioFileName: "08_al_aziz.mp3"),
    NameOfAllah(id: 10, name: "الْجَبَّار", meaning: "الذي يجبر الكسير ويغني الفقير، ويجبر خلقه على ما يشاء.", supplication: "يا جبار، اجبر كسري واصلح حالي وفرج همي.", fullTrackStartMs: 30510, audioFileName: "09_al_jabbar.mp3"),
    NameOfAllah(id: 11, name: "الْمُتَكَبِّر", meaning: "المنفرد بالعظمة والكبرياء، المتنزّه عن صفات الخلق.", supplication: "يا متكبر، أعذني من الكبر والعجب واجعلني خاضعاً لعظمتك.", fullTrackStartMs: 31780, audioFileName: "10_al_mutakabbir.mp3"),
    NameOfAllah(id: 12, name: "الْخَالِق", meaning: "المبدع الموجد لكل شيء من العدم على غير مثال سابق.", supplication: "يا خالق، يا من خلقتني في أحسن تقويم، احفظ جوارحي في طاعتك.", fullTrackStartMs: 33750, audioFileName: "11_al_khaliq.mp3"),
    NameOfAllah(id: 13, name: "الْبَارِئ", meaning: "الذي خلق الخلق مميزين بعضهم عن بعض دون تفاوت.", supplication: "يا بارئ، تبرأت إليك من حولي وقوتي وألجأت ظهري إليك.", fullTrackStartMs: 35440, audioFileName: "12_al_bari.mp3"),
    NameOfAllah(id: 14, name: "الْمُصَوِّر", meaning: "الذي يعطي كل مخلوق صورته الهيئة والشكلي الحكيم.", supplication: "يا مصور، حسّن خُلقي كما حسّنت خَلقي.", fullTrackStartMs: 37330, audioFileName: "13_al_musawwir.mp3"),
    NameOfAllah(id: 15, name: "الْغَفَّار", meaning: "الذي يستر الذنوب ويتجاوز عن السيئات مراراً وتكراراً.", supplication: "يا غفار، اغفر لي ذنوبي كلها دقيقها وجليلها أولها وآخرها.", fullTrackStartMs: 39090, audioFileName: "14_al_ghaffar.mp3"),
    NameOfAllah(id: 16, name: "الْقَهَّار", meaning: "الغالب الذي خضعت له الرقاب وعنت له الوجوه.", supplication: "يا قهار، اقهر عدوي واقهر شهوتي ونفسي الأمارة بالسوء.", fullTrackStartMs: 40820, audioFileName: "15_al_qahhar.mp3"),
    NameOfAllah(id: 17, name: "الْوَهَّاب", meaning: "الذي يجود بالنعم الكثيرة بغير عوض ولا مقابل.", supplication: "يا وهاب، هب لي من لدنك رحمة وهب لي ذريتك طيبة.", fullTrackStartMs: 42440, audioFileName: "16_al_wahhab.mp3"),
    NameOfAllah(id: 18, name: "الرَّزَّاق", meaning: "الخالق للرزق والفيّاض به على كل الكائنات.", supplication: "يا رزاق، ارزقني رزقاً حلالاً طيباً مباركاً فيه.", fullTrackStartMs: 43950, audioFileName: "17_ar_razzaq.mp3"),
    NameOfAllah(id: 19, name: "الْفَتَّاح", meaning: "الذي يفتح أبواب الرحمة والرزق وينصر عباده بالحق.", supplication: "يا فتاح، افتح لي أبواب خيرك ورحمتك وفرجك.", fullTrackStartMs: 45720, audioFileName: "18_al_fattah.mp3"),
    NameOfAllah(id: 20, name: "الْعَلِيم", meaning: "الذي أحاط علمه بالظواهر والبواطن، ولا يخفى عليه شيء.", supplication: "يا عليم، علمني ما ينفعني وانفعني بما علمتني وزدني علماً.", fullTrackStartMs: 47230, audioFileName: "19_al_alim.mp3"),
    NameOfAllah(id: 21, name: "الْقَابِض", meaning: "الذي يضيق الرزق أو يمسك الأرواح بحكمته.", supplication: "يا قابض، باعد بيني وبين خطاياي كما باعدت بين المشرق والمغرب.", fullTrackStartMs: 49310, audioFileName: "20_al_qabid.mp3"),
    NameOfAllah(id: 22, name: "الْبَاسِط", meaning: "الذي يوسع الرزق وينشر الرحمة على عباده بفضله.", supplication: "يا باسط، ابسط عليّ من بركاتك ورحمتك وفضلك ورزقك.", fullTrackStartMs: 50990, audioFileName: "21_al_basit.mp3"),
    NameOfAllah(id: 23, name: "الْخَافِض", meaning: "الذي يخفض الجبارين والمسرفين بذنوبهم.", supplication: "يا خافض، اخفض مقام كل ظالم ولا تجعل للظالمين عليّ سبيلاً.", fullTrackStartMs: 52880, audioFileName: "22_al_khafid.mp3"),
    NameOfAllah(id: 24, name: "الرَّافِع", meaning: "الذي يرفع أولياءه بالطاعة والإيمان في الدنيا والآخرة.", supplication: "يا رافع، ارفع درجاتي في الميزان واجعلني في أعلى عليين.", fullTrackStartMs: 54420, audioFileName: "23_ar_rafi.mp3"),
    NameOfAllah(id: 25, name: "الْمُعِزّ", meaning: "الذي يعز من يشاء بالطاعة والتقوى والقناعة.", supplication: "يا معز، أعزني بالإسلام واعز الإسلام بنا.", fullTrackStartMs: 56190, audioFileName: "audio24_24_al_muizz.mp3"),
    NameOfAllah(id: 26, name: "الْمُذِلّ", meaning: "الذي يذل أعداءه بالمعصية والخزي والخذلان.", supplication: "يا مذل، لا تذلني بين خلقك ولا تجعلني شامتاً لأعدائي.", fullTrackStartMs: 56890, audioFileName: "audio25_25_al_mudhill.mp3"),
    NameOfAllah(id: 27, name: "السَّمِيع", meaning: "الذي يسمع كل الأصوات والمناجاة ولا يشغله صوت عن صوت.", supplication: "يا سميع الدعاء، استجب دعائي ولا تردني خائباً.", fullTrackStartMs: 57780, audioFileName: "audio26_26_as_sami.mp3"),
    NameOfAllah(id: 28, name: "الْبَصِير", meaning: "الذي يبصر كل شيء ولا يخفى عليه خافية في الأرض ولا في السماء.", supplication: "يا بصير، اجعلني ممن يخشاك كأنه يراك.", fullTrackStartMs: 59530, audioFileName: "audio27_27_al_basir.mp3"),
    NameOfAllah(id: 29, name: "الْحَكَم", meaning: "القاضي العدل الذي لا يجور في حكمه مطلقاً.", supplication: "يا حكم، احكم بيني وبين خصومي بالحق وأنت خير الحاكمين.", fullTrackStartMs: 61290, audioFileName: "audio28_28_al_hakam.mp3"),
    NameOfAllah(id: 30, name: "الْعَدْل", meaning: "الذي يعطي كل ذي حق حقه بغير ظلم ولا حيف.", supplication: "يا عدل، عاملنا بفضلك ورحمتك ولا تعاملنا بعدلك وجزائك.", fullTrackStartMs: 62130, audioFileName: "audio29_29_al_adl.mp3"),
    NameOfAllah(id: 31, name: "الَّطِيف", meaning: "البر بعباده والرفيق بهم، الموصل للخير بطرق خفية.", supplication: "يا لطيف، ألطف بي في قضائك واجعل عاقبة أمري خيراً.", fullTrackStartMs: 62930, audioFileName: "audio30_30_al_latif.mp3"),
    NameOfAllah(id: 32, name: "الْخَبِير", meaning: "الذي يعلم خفايا الأمور ودقائق الأشياء.", supplication: "يا خبير، اعلم بحالي وحاجتي واكفني ما أهمني.", fullTrackStartMs: 63800, audioFileName: "audio31_31_al_khabir.mp3"),
    NameOfAllah(id: 33, name: "الْحَلِيم", meaning: "الذي لا يعاجل بالعقوبة بل يمهل عباده ليتوبوا.", supplication: "يا حليم، لا تعاجلني بذنوبي وارزقني التوبة النصوح.", fullTrackStartMs: 66030, audioFileName: "audio32_32_al_halim.mp3"),
    NameOfAllah(id: 34, name: "الْعَظِيم", meaning: "الكبير الذي لا تعظمه الأعظام الموصوف بصفات الجلال.", supplication: "يا عظيم، عظم محبة دينك في قلبي ووفقني لمرضاتك.", fullTrackStartMs: 67180, audioFileName: "audio33_33_al_azim.mp3"),
    NameOfAllah(id: 35, name: "الْغَفُور", meaning: "كثير المغفرة والستر لعباده التائبين.", supplication: "يا غفور، فاغفر لي مغفرة من عندك وارحمني.", fullTrackStartMs: 69110, audioFileName: "audio34_34_al_ghafur.mp3"),
    NameOfAllah(id: 36, name: "الشَّكُور", meaning: "الذي يثيب على العمل القليل بال أجر الجزيل.", supplication: "يا شكور، تقبل مني يسير عملي واجعل ثوابه كبيراً.", fullTrackStartMs: 69970, audioFileName: "audio35_35_ash_shakur.mp3"),
    NameOfAllah(id: 37, name: "الْعَلِيّ", meaning: "الرفيع القادر فوق كل خلقه بذاته وصفاته.", supplication: "يا علي، ارفع مقامي بعلم ينفع وعمل صالح يُقبل.", fullTrackStartMs: 71710, audioFileName: "audio36_36_al_ali.mp3"),
    NameOfAllah(id: 38, name: "الْكَبِير", meaning: "العظيم في ذاته وصفاته، أكبر من كل شيء.", supplication: "الله أكبر كبيراً والحمد لله كثيراً وسبحان الله بكرة وأصيلاً.", fullTrackStartMs: 72820, audioFileName: "audio37_37_al_kabir.mp3"),
    NameOfAllah(id: 39, name: "الْحَفِيظ", meaning: "الذي يحفظ كل شيء وأعمال العباد ولا ينسى.", supplication: "يا حفيظ، احفظني من بين يدي ومن خلفي وعن يميني وعن شمالي.", fullTrackStartMs: 73970, audioFileName: "audio38_38_al_hafiz.mp3"),
    NameOfAllah(id: 40, name: "الْمُقِيت", meaning: "الخالق للأقوات والموزع لها والمقتدر عليها.", supplication: "يا مقيت، ارزقني قوت يومي واكفني بحلالك عن حرامك.", fullTrackStartMs: 75180, audioFileName: "audio39_39_al_muqit.mp3"),
    NameOfAllah(id: 41, name: "الْحَسِيب", meaning: "الذي يكفي عباده جميع حوائجهم والمحاسب لهم.", supplication: "حسبي الله ونعم الوكيل، عليك توكلت وإليك أنبت.", fullTrackStartMs: 76980, audioFileName: "audio40_40_al_hasib.mp3"),
    NameOfAllah(id: 42, name: "الْجَلِيل", meaning: "الموصوف بنعوت الجلال والعظمة والكمال.", supplication: "يا ذا الجلال والإكرام، أكرمني برضاك والجنة.", fullTrackStartMs: 78010, audioFileName: "audio41_41_al_jalil.mp3"),
    NameOfAllah(id: 43, name: "الْكَرِيم", meaning: "الجوّاد الذي لا ينفد عطاؤه ويعطي بدون سؤال.", supplication: "يا كريم، أكرم نزلي ووسع مدخلي ولا تحرمني فضلك.", fullTrackStartMs: 79750, audioFileName: "audio42_42_al_karim.mp3"),
    NameOfAllah(id: 44, name: "الرَّقِيب", meaning: "المطلع على الأحوال والضمائر والحركات والسكنات.", supplication: "يا رقيب، اعصمني من المعاصي في السّر والعلن.", fullTrackStartMs: 80820, audioFileName: "audio43_43_ar_raqib.mp3"),
    NameOfAllah(id: 45, name: "الْمُجِيب", meaning: "الذي يجيب دعوة الداعين وسؤال السائلين.", supplication: "يا مجيب الدعوات، استجب دعائي واقضِ حاجتي.", fullTrackStartMs: 82570, audioFileName: "audio44_44_al_mujib.mp3"),
    NameOfAllah(id: 46, name: "الْوَاسِع", meaning: "الذي وسعت رحمته وعلمه ورحمته ورزقه كل شيء.", supplication: "يا واسع المغفرة، اغفر لي ولوالدي وللمؤمنين.", fullTrackStartMs: 84270, audioFileName: "audio45_45_al_wasi.mp3"),
    NameOfAllah(id: 47, name: "الْحَكِيم", meaning: "الذي يضع الأمور في مواضعها المحددة بحكمة.", supplication: "يا حكيم، وفقني لما فيه الخير والصواب في أموري.", fullTrackStartMs: 85710, audioFileName: "audio46_46_al_hakim.mp3"),
    NameOfAllah(id: 48, name: "الْوَدُود", meaning: "المحب لعباده الصالحين والمحبوب في قلوبهم.", supplication: "يا ودود، القِ محبتي في قلوب عبادك الصالحين.", fullTrackStartMs: 86940, audioFileName: "audio47_47_al_wadud.mp3"),
    NameOfAllah(id: 49, name: "الْمَجِيد", meaning: "العظيم الشريف المجد الواسع الكرم والفضل.", supplication: "يا مجيد، مجّد ذكري بالطاعة والخير في الدنيا والآخرة.", fullTrackStartMs: 87950, audioFileName: "audio48_48_al_majid.mp3"),
    NameOfAllah(id: 50, name: "الْبَاعِث", meaning: "الذي يبحث الخلائق يوم القيامة للحساب والجزاء.", supplication: "يا باعث، ابعثني يوم القيامة آثناً ومستبشراً برحمتك.", fullTrackStartMs: 89980, audioFileName: "audio49_49_al_bayes.mp3"),
    NameOfAllah(id: 51, name: "الشَّهِيد", meaning: "الذي لا يعزب عنه شيء، الشاهد على عباده.", supplication: "يا شهيد، اشهد لي بالإيمان والتوحيد عند الموت.", fullTrackStartMs: 91910, audioFileName: "audio50_50_ash_shahid.mp3"),
    NameOfAllah(id: 52, name: "الْحَقّ", meaning: "الموجود بغير زوال، الذي أمره ونبيه ودينه حق.", supplication: "يا حق، ثبتني على الحق واهدني إلى صراطك المستقيم.", fullTrackStartMs: 93210, audioFileName: "audio51_51_al_haqq.mp3"),
    NameOfAllah(id: 53, name: "الْوَكِيل", meaning: "الذي يتولى أمور عباده الكافية والمدبر لها.", supplication: "يا وكيل، توكلت عليك في كل أموري فكن لي خير وكيل.", fullTrackStartMs: 93910, audioFileName: "audio52_52_al_wakil.mp3"),
    NameOfAllah(id: 54, name: "الْقَوِيّ", meaning: "الذي لا يعجزه شيء وله القدرة التامة.", supplication: "يا قوي، قوّني على طاعتك والعمل بما يرضيك.", fullTrackStartMs: 95400, audioFileName: "audio53_53_al_qawi.mp3"),
    NameOfAllah(id: 55, name: "الْمَتِين", meaning: "الشديد القوة الذي لا تلحقه مشقة في أفعاله.", supplication: "يا متين، ثبت أقدامي وزدني ثباتاً في الدين.", fullTrackStartMs: 96530, audioFileName: "audio54_54_al_matin.mp3"),
    NameOfAllah(id: 56, name: "الْوَلِيّ", meaning: "الناصر لعباده المؤمنين والمحب والمحبوب لهم.", supplication: "يا ولي، تولني فيمن توليت وعافني فيمن عافيت.", fullTrackStartMs: 98570, audioFileName: "audio55_55_al_wali.mp3"),
    NameOfAllah(id: 57, name: "الْحَمِيد", meaning: "المحمود على كل حال وفي كل وقت ولحظة.", supplication: "يا حميد، لك الحمد حتى ترضى ولك الحمد إذا رضيت.", fullTrackStartMs: 99690, audioFileName: "audio56_56_al_hamid.mp3"),
    NameOfAllah(id: 58, name: "الْمُحْصِي", meaning: "الذي أحصى كل شيء بعلمه وعدد الذرات والأنفاس.", supplication: "يا محصي، لا تحصِ عليّ عيوبي واغفر لي ما قدمت وما أخرت.", fullTrackStartMs: 101160, audioFileName: "audio57_57_al_muhsi.mp3"),
    NameOfAllah(id: 59, name: "الْمُبْدِئ", meaning: "الذي بدأ خلق الخلائق أول مرة من غير شيء.", supplication: "يا مبدئ، ابدأ لي بأمر خير واجعل عاقبته الفلاح.", fullTrackStartMs: 101860, audioFileName: "audio58_58_al_mubdi.mp3"),
    NameOfAllah(id: 60, name: "الْمُعِيد", meaning: "الذي يعيد الخلائق بعد موتهم وفنائهم للحساب.", supplication: "يا معيد، أعد عليّ النعم واجعل عودتي إليك عودة نصوحاً.", fullTrackStartMs: 103110, audioFileName: "audio59_59_al_muid.mp3"),
    NameOfAllah(id: 61, name: "الْمُحْيِي", meaning: "الذي يحيي الأجساد والأرواح والقلوب بالإيمان.", supplication: "يا محيي، أحيِ قلبي بنور معرفتك وطاعتك.", fullTrackStartMs: 104930, audioFileName: "audio60_60_al_muhyi.mp3"),
    NameOfAllah(id: 62, name: "الْمُمِيت", meaning: "الذي يميت الأحياء بكتل آجالهم الحكيمة.", supplication: "يا مميت، أمتني على الإيمان والتوحيد غير خزايا ولا مفتونين.", fullTrackStartMs: 105730, audioFileName: "audio61_61_al_mumit.mp3"),
    NameOfAllah(id: 63, name: "الْحَيّ", meaning: "الدائم الباقي الذي لا يموت ولا يزول.", supplication: "يا حي يا قيوم، برحمتك أستغيث أصلح لي شأني كله.", fullTrackStartMs: 107180, audioFileName: "audio62_62_al_hayy.mp3"),
    NameOfAllah(id: 64, name: "الْقَيُّوم", meaning: "القائم بنفسه المقيم لغيره من جميع المخلوقات.", supplication: "يا قيوم، أقم لي أمري كله ولا تكلني إلى نفسي طرفة عين.", fullTrackStartMs: 107960, audioFileName: "audio63_63_al_qayyum.mp3"),
    NameOfAllah(id: 65, name: "الْوَاجِد", meaning: "الذي لا يعوزه شيء، الظافر بكل ما يريد.", supplication: "يا واجد، ارزقني الوجدان والرضا بما قسمت لي.", fullTrackStartMs: 109800, audioFileName: "audio64_64_al_wajid.mp3"),
    NameOfAllah(id: 66, name: "الْمَاجِد", meaning: "الواسع الكرم العظيم الشرف والفضل.", supplication: "يا ماجد، أفرغ عليّ صبراً وتوفني مع الأبرار.", fullTrackStartMs: 111390, audioFileName: "audio65_65_al_majid.mp3"),
    NameOfAllah(id: 67, name: "الْواحِد", meaning: "المتنزه عن الشريك والتركيب والشبيه.", supplication: "يا واحد يا أحد، يا من لم يلد ولم يولد ولم يكن له كفواً أحد.", fullTrackStartMs: 113060, audioFileName: "audio66_66_al_wahid.mp3"),
    NameOfAllah(id: 68, name: "الصَّمَد", meaning: "الذي تقصده الخلائق في جميع الحوائج والضرورات.", supplication: "يا صمد، صمدت إليك بحاجتي وافتقاري فاقضها لي.", fullTrackStartMs: 115100, audioFileName: "audio68_68_as_samad.mp3"),
    NameOfAllah(id: 69, name: "الْقَادِر", meaning: "المقتدر الذي إذا أراد شيئاً قال له كن فيكون.", supplication: "يا قادر، أنت القادر على فرج همي فافرج عني.", fullTrackStartMs: 116250, audioFileName: "audio69_69_al_qadir.mp3"),
    NameOfAllah(id: 70, name: "الْمُقْتَدِر", meaning: "البالغ التمام في القدرة والسيطرة.", supplication: "يا مقتدر، قدر لي الخير حيث كان ثم رضني به.", fullTrackStartMs: 117300, audioFileName: "audio70_70_al_muqtadir.mp3"),
    NameOfAllah(id: 71, name: "الْمُقَدِّم", meaning: "الذي يقدم الأشياء في مواضعها بحكمته.", supplication: "يا مقدم، قدم لي في الخير ولا تؤخرني عن العبادة.", fullTrackStartMs: 118920, audioFileName: "audio71_71_al_muqaddim.mp3"),
    NameOfAllah(id: 72, name: "الْمُؤَخِّر", meaning: "الذي يؤخر ما يشاء من الأمور لحكمة صائبة.", supplication: "يا مؤخر، باعد بيني وبين الذنوب والآثام.", fullTrackStartMs: 120480, audioFileName: "audio72_72_al_muakhkhir.mp3"),
    NameOfAllah(id: 73, name: "الأَوَّل", meaning: "الذي ليس قبله شيء وهو قبل كل خلق.", supplication: "يا أول، أنت الأول فليس قبلك شيء فلك الحمد.", fullTrackStartMs: 121970, audioFileName: "audio73_73_al_awwal.mp3"),
    NameOfAllah(id: 74, name: "الأَخِر", meaning: "الباقي بعد فناء الخلائق والذي ليس بعده شيء.", supplication: "يا آخر، اجعل خير عمري آخره وخير عملي خواتيمه.", fullTrackStartMs: 122720, audioFileName: "audio74_74_al_akhir.mp3"),
    NameOfAllah(id: 75, name: "الظَّاهِر", meaning: "الذي ظهر بعظمته وآياته العالية المتنوعة.", supplication: "يا ظاهر، اظهر الحق وازهق الباطل.", fullTrackStartMs: 124600, audioFileName: "audio75_75_az_zahir.mp3"),
    NameOfAllah(id: 76, name: "الْبَاطِن", meaning: "الذي خفي على الأبصار وأحاط بكل باطن وسر.", supplication: "يا باطن، طهر باطني وسريرتي واجعلها خيراً من علانيتي.", fullTrackStartMs: 126120, audioFileName: "audio76_76_al_batin.mp3"),
    NameOfAllah(id: 77, name: "الْوَالِي", meaning: "المالك المتصرف المدبر لأمور خلقه.", supplication: "يا والي، تولّ أصل شأني ولا تكلني إلى خلقه.", fullTrackStartMs: 127690, audioFileName: "audio77_77_al_wali.mp3"),
    NameOfAllah(id: 78, name: "الْمُتَعَالِي", meaning: "المنزه عن صفات المخلوقين المتعالي عن كل نقص.", supplication: "يا متعالي، تباركت وتعاليت يا ذا الجلال والإكرام.", fullTrackStartMs: 129100, audioFileName: "audio78_78_al_mutaali.mp3"),
    NameOfAllah(id: 79, name: "الْبَرّ", meaning: "العطوف المحسن بعباده الواسع العطاء.", supplication: "يا بر، يا محسن، أحسن إليّ بفضلك وإحسانك.", fullTrackStartMs: 130440, audioFileName: "audio79_79_al_barr.mp3"),
    NameOfAllah(id: 80, name: "التَّوَّاب", meaning: "الذي يقبل توبة عباده ويبدل سيئاتهم حسنات.", supplication: "يا تواب، تب عليّ إنك أنت التواب الرحيم.", fullTrackStartMs: 130950, audioFileName: "audio80_80_at_tawwab.mp3"),
    NameOfAllah(id: 81, name: "الْمُنْتَقِم", meaning: "الذي يعاقب العصاة والظلمة بالعدل.", supplication: "يا منتقم، انتصر لنا من الظالمين ولا تسلطهم علينا.", fullTrackStartMs: 132860, audioFileName: "audio81_81_al_muntaqim.mp3"),
    NameOfAllah(id: 82, name: "العَفُوّ", meaning: "الذي يمحو السيئات والتجاوز عن الذنوب.", supplication: "اللهم إنك عفو تحب العفو فاعفُ عني.", fullTrackStartMs: 134440, audioFileName: "audio82_82_al_afuw.mp3"),
    NameOfAllah(id: 83, name: "الرَّؤُوف", meaning: "الشديد الرحمة بالعباد والعطف عليهم.", supplication: "يا رؤوف، ارأف بي في جميع أموري ويسرها لي.", fullTrackStartMs: 135760, audioFileName: "audio83_83_ar_rauf.mp3"),
    NameOfAllah(id: 84, name: "مَالِكُ الْمُلْك", meaning: "الذي يتي الملك من يشاء وينزعه ممن يشاء.", supplication: "قل اللهم مالك الملك تؤتي الملك من تشاء وتنزع الملك ممن تشاء.", fullTrackStartMs: 137060, audioFileName: "audio84_84_malik_ul_mulk.mp3"),
    NameOfAllah(id: 85, name: "ذُو الْجَلاَلِ وَالإِكْرَام", meaning: "المستحق لجميع معاني العظمة والكرم والجود.", supplication: "يا ذا الجلال والإكرام، ثبت قلبي على طاعتك.", fullTrackStartMs: 138810, audioFileName: "audio85_85_dhul_jalaal_wal_ikraam.mp3"),
    NameOfAllah(id: 86, name: "الْمُقْسِط", meaning: "العادل الذي ينصف المظلوم من الظالم.", supplication: "يا مقسط، أنصفني واجعلني عادلاً في قولي وعملي.", fullTrackStartMs: 143300, audioFileName: "audio86_86_al_muqsit.mp3"),
    NameOfAllah(id: 87, name: "الْجَامِع", meaning: "الذي يجمع الخلائق يوم القيامة للحساب.", supplication: "يا جامع الناس ليوم لا ريب فيه اجمع بيني وبين الخير.", fullTrackStartMs: 144190, audioFileName: "audio87_87_al_jame.mp3"),
    NameOfAllah(id: 88, name: "الْغَنِيّ", meaning: "الذي لا يحتاج إلى أحد وكل الخلق مفتقرون إليه.", supplication: "يا غني، أغنني بفضلك وبحلالك عن حرامك.", fullTrackStartMs: 145460, audioFileName: "audio88_88_al_ghani.mp3"),
    NameOfAllah(id: 89, name: "الْمُغْنِي", meaning: "الذي يسد فقر عباده ويفيض عليهم من رزقه.", supplication: "يا مغني، أغنِ فقري وافتح لي أبواب رزقك.", fullTrackStartMs: 146900, audioFileName: "audio89_89_al_mughni.mp3"),
    NameOfAllah(id: 90, name: "الْمَانِع", meaning: "الذي يمنع البلاء عن عباده ويمنع عطاءه لحكمة.", supplication: "يا مانع، امنع عني كل شر وبلية ومرض.", fullTrackStartMs: 147640, audioFileName: "audio90_90_al_mani.mp3"),
    NameOfAllah(id: 91, name: "الضَّارّ", meaning: "الذي يبتلي من يشاء بالضر لحكمة وتطهير.", supplication: "يا ضار يا نافع، أعوذ بك من الضر والشرور.", fullTrackStartMs: 150030, audioFileName: "audio91_91_ad_darr.mp3"),
    NameOfAllah(id: 92, name: "النَّافِع", meaning: "الذي يوصل النفع والخير لكل من يشاء من عباده.", supplication: "يا نافع، انفعني بالقرآن العظيم واجعله شفيعاً لي.", fullTrackStartMs: 154260, audioFileName: "audio92_92_an_nafi.mp3"),
    NameOfAllah(id: 93, name: "النُّور", meaning: "الهادي المرشد الذي أنار السموات والأرض.", supplication: "يا نور، نور قلبي بنور هدايتك وطاعتك.", fullTrackStartMs: 155710, audioFileName: "audio93_93_an_nur.mp3"),
    NameOfAllah(id: 94, name: "الْهَادِي", meaning: "الذي يهدي عباده إلى الصراط المستقيم بفضله.", supplication: "يا هادي، اهدني واهدِ بي واجعلني سبباً لمن اهتدى.", fullTrackStartMs: 156940, audioFileName: "audio94_94_al_hadi.mp3"),
    NameOfAllah(id: 95, name: "الْبَدِيع", meaning: "الذي أبدع الخلق على غير مثال سابق بغير طراز.", supplication: "يا بديع السموات والأرض، ابدع لي فرجاً من حيث لا أحتسب.", fullTrackStartMs: 158240, audioFileName: "audio95_95_al_badi.mp3"),
    NameOfAllah(id: 96, name: "الْبَاقِي", meaning: "الدائم الوجود بغير نهاية بعد فناء الخلق.", supplication: "يا باقي، أنت الباقي وكل شيء هالك إلا وجهك.", fullTrackStartMs: 159520, audioFileName: "audio96_96_al_baqi.mp3"),
    NameOfAllah(id: 97, name: "الْوَارِث", meaning: "الباقي بعد فناء جميع الخلائق والمالك الحقيقي.", supplication: "يا وارث، ارزقني من لدنك علماً وارثاً نافعاً.", fullTrackStartMs: 161520, audioFileName: "audio97_97_al_warith.mp3"),
    NameOfAllah(id: 98, name: "الرَّشِيد", meaning: "المستغني عن مرشد، الذي يرشد خلقه بالحق.", supplication: "يا رشيد، أرشدني لأحب الأعمال والأقوال إليك.", fullTrackStartMs: 162970, audioFileName: "audio98_98_ar_rashid.mp3"),
    NameOfAllah(id: 99, name: "الصَّبُور", meaning: "الذي لا يعاجل العصاة بالعقوبة بل يصبر عليهم.", supplication: "يا صبور، أفرغ عليّ صبراً وتوفني مسلماً.", fullTrackStartMs: 164810, audioFileName: "audio99_99_as_sabur.mp3"),
  ];
}
