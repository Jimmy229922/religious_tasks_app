export interface QuickTemplate {
  category: string;
  label: string;
  title: string;
  body: string;
  route: string;
}

export const TEMPLATE_CATEGORIES: Array<{ id: string; label: string }> = [
  { id: 'friday', label: '🕌 يوم الجمعة والسنن' },
  { id: 'ramadan', label: '🌙 رمضان والعشر الأواخر' },
  { id: 'fasting', label: '🗓️ الصيام والأيام الفاضلة' },
  { id: 'quran', label: '📖 القرآن والختمة' },
  { id: 'athkar', label: '📿 الأذكار والتحصين' },
  { id: 'prayers', label: '🤲 الصلوات والنوافل' },
  { id: 'tasbeeh', label: '✨ التسبيح والمناجاة' },
  { id: 'community', label: '🕊️ خواطر الخير' },
  { id: 'heart', label: '💛 جبر الخواطر والطمأنينة' },
  { id: 'akhlaq', label: '🤝 الأخلاق وصلة الرحم' },
  { id: 'seasons', label: '🌦️ مناسبات وتذكيرات' },
  { id: 'tools', label: '📻 الراديو والخدمات' },
];

export const QUICK_TEMPLATES: Record<string, QuickTemplate> = {
  friday_kahf: {
    category: 'friday',
    label: '📖 سورة الكهف وساعة الاستجابة',
    title: 'جمعة مباركة 🕌 لا تنسَ سورة الكهف',
    body: 'نورٌ ما بين الجمعتين؛ اغتنم يوم الجمعة بقراءة سورة الكهف والإكثار من الصلاة على النبي ﷺ وساعة الاستجابة قبل المغرب 🤲',
    route: 'surah_kahf',
  },
  friday_early: {
    category: 'friday',
    label: '🕌 التبكير للجمعة والغسل والطيب',
    title: 'اغتنم أجر التبكير لصلاة الجمعة 🕌',
    body: 'الغسل والطيب ولبس أحسن الثياب والتبكير إلى المسجد من أعظم سنن الجمعة؛ تفقّد قائمة سنن الجمعة الآن 🤍',
    route: 'friday_sunan',
  },
  friday_salawat: {
    category: 'friday',
    label: '✨ الإكثار من الصلاة على النبي ﷺ',
    title: 'أكثروا من الصلاة على النبي ﷺ في يوم الجمعة ✨',
    body: 'إن صلاتكم معروضة عليه؛ عطّر لسانك بالصلاة على الحبيب المصطفى ﷺ الآن واكسب عشراً بكل صلاة 📿',
    route: 'tasbeeh',
  },
  friday_dua_hour: {
    category: 'friday',
    label: '🤲 ساعة الاستجابة قبل المغرب',
    title: 'ساعةٌ لا يردّ الله فيها سائلاً 🤲',
    body: 'لا تفوّت آخر ساعة بعد العصر يوم الجمعة؛ ارفع يديك بالدعاء لنفسك وأهلك وأحبتك بقلبٍ خاشع 🤍',
    route: 'friday_sunan',
  },
  friday_sunan_all: {
    category: 'friday',
    label: '📋 قائمة سنن يوم الجمعة كاملة',
    title: 'دليل سنن يوم الجمعة وآدابها 📋',
    body: 'رتّب يومك المبارك بكل سنن الجمعة في صفحة واحدة؛ افتح القائمة الآن وتابع ما أنجزته 🕌',
    route: 'friday_sunan',
  },
  ram_welcome: {
    category: 'ramadan',
    label: '🌙 استقبال رمضان وتجديد النية',
    title: 'أهلاً بشهر القرآن والرحمة 🌙',
    body: 'جدّد نيتك مع الله واجعل رمضان هذا العام نقطة تحوّل في عبادتك وقربك من كتاب الله 🤍',
    route: 'quran',
  },
  ram_suhoor: {
    category: 'ramadan',
    label: '🥣 بركة السحور والاستغفار بالأسحار',
    title: 'تسحّروا فإن في السحور بركة 🌙',
    body: 'لا تفرّط في وقت السحر؛ فهو وقت النزول الإلهي والاستغفار والدعاء قبل أذان الفجر 🤲',
    route: 'adhkar_morning',
  },
  ram_iftar_dua: {
    category: 'ramadan',
    label: '🍽️ دعوة الصائم عند الإفطار',
    title: 'دعوة الصائم لا تُردّ عند فطره 🤲',
    body: 'الدقائق الأخيرة قبل أذان المغرب من أثمن لحظات اليوم؛ ألحّ على الله بدعواتك وأمنياتك الآن ✨',
    route: 'tasbeeh',
  },
  ram_taraweeh: {
    category: 'ramadan',
    label: '🕌 قيام التراويح وملازمة المصحف',
    title: 'من قام رمضان إيماناً واحتساباً 🌙',
    body: 'حافظ على صلاة التراويح ووردك اليومي من القرآن لتنال مغفرة ما تقدم من ذنبك 📖',
    route: 'quran',
  },
  ram_last_ten: {
    category: 'ramadan',
    label: '🌟 العشر الأواخر وليلة القدر',
    title: 'شدّ مئزرك.. بدأت ليالي العتق 🌟',
    body: 'التمس ليلة القدر في الليالي الوترية، وأكثر من: «اللهم إنك عفوٌ تحب العفو فاعفُ عنّا» 🤲',
    route: 'tasbeeh',
  },
  ram_zakat_fitr: {
    category: 'ramadan',
    label: '🤝 تذكير بزكاة الفطر والصدقات',
    title: 'طُهرةٌ للصائم وطُعمةٌ للمساكين 🤝',
    body: 'لا تنسَ إخراج زكاة الفطر في وقتها وإدخال السرور على بيوت المحتاجين قبل صلاة العيد 🤍',
    route: 'none',
  },
  fasting_sunnah: {
    category: 'fasting',
    label: '🌙 تذكير بصيام الإثنين أو الخميس',
    title: 'تذكير بسنّة الصيام غداً 🌙',
    body: 'تُعرض الأعمال يومي الإثنين والخميس؛ فإن استطعت أن تصوم غداً أو تذكّر غيرك فالدالّ على الخير كفاعله 🤍',
    route: 'none',
  },
  fast_white_days: {
    category: 'fasting',
    label: '🌕 صيام الأيام البيض (١٣-١٤-١٥)',
    title: 'تذكير بصيام الأيام البيض 🌕',
    body: 'صيام ثلاثة أيام من كل شهر يعدل صيام الدهر كله؛ انوِ صيام الأيام البيض ولا تحرم نفسك الأجر 🤍',
    route: 'none',
  },
  fast_shawwal: {
    category: 'fasting',
    label: '🌟 صيام الست من شوال',
    title: 'أتبع رمضان بستٍّ من شوال 🌟',
    body: 'من صام رمضان ثم أتبعه ستاً من شوال كان كصيام الدهر؛ اغتنم الأجر العظيم هذا الشهر 🤲',
    route: 'none',
  },
  fast_dhulhijjah: {
    category: 'fasting',
    label: '🕋 العشر الأوائل من ذي الحجة',
    title: 'أعظم أيام الدنيا.. عشر ذي الحجة 🕋',
    body: 'أكثر في هذه الأيام المباركة من التهليل والتكبير والتحميد والصيام، فالعمل الصالح فيها أحب إلى الله ✨',
    route: 'tasbeeh',
  },
  fast_arafah_ashura: {
    category: 'fasting',
    label: '🤲 صيام يوم عرفة / عاشوراء',
    title: 'يومٌ يكفّر الله به الذنوب 🤲',
    body: 'انشر تذكير الصيام وأكثر من الدعاء والذكر والتكبير، فخير الدعاء دعاء هذه الأيام الفاضلة 🤍',
    route: 'tasbeeh',
  },
  quran_daily_wird: {
    category: 'quran',
    label: '📖 ورد القرآن اليومي (لا تهجر مصحفك)',
    title: 'صفحةٌ من القرآن تُنير يومك 📖',
    body: 'لا تجعل يومك يمر دون قراءة وردك من كتاب الله ولو بآياتٍ يسيرة تُحيي قلبك 🤍',
    route: 'quran',
  },
  quran_surah_mulk: {
    category: 'quran',
    label: '🌙 سورة الملك المنجية قبل النوم',
    title: 'تذكير بقراءة سورة الملك قبل النوم 🌙',
    body: 'سورة تبارك هي المانعة المنجية من عذاب القبر؛ اقرأها الآن قبل أن تنام في دقيقة واحدة 📖',
    route: 'surah_mulk',
  },
  quran_kursi_sleep: {
    category: 'quran',
    label: '🛡️ آية الكرسي والمعوذات قبل المنام',
    title: 'حصّن نفسك قبل النوم 🛡️',
    body: 'لا تنم قبل قراءة آية الكرسي والمعوذات وأذكار النوم ليحفظك الله بحفظه حتى تصبح 🌙',
    route: 'adhkar_evening',
  },
  quran_baqarah: {
    category: 'quran',
    label: '🏡 بركة قراءة سورة البقرة في البيت',
    title: 'البيت الذي تُقرأ فيه البقرة تغشاه البركة 🏡',
    body: 'أخذها بركة وتركها حسرة؛ اجعل لك نصيباً يومياً من سورة البقرة في بيتك 📖',
    route: 'quran',
  },
  quran_tadabbur: {
    category: 'quran',
    label: '💡 تدبّر آية ورسالة لقلبك',
    title: 'توقّف وتدبّر كلام ربك اليوم 💡',
    body: 'افتح مصحفك الآن واقرأ آياتٍ بتأنٍّ وتدبّر، فإن القرآن شفاءٌ لما في الصدور 🤍',
    route: 'quran',
  },
  quran_khatmah: {
    category: 'quran',
    label: '🔖 استكمال ختمتك من آخر صفحة',
    title: 'أكمل ختمتك القرآنية الآن 🔖',
    body: 'المواظبة على القليل الدائم تصنع الختمات؛ افتح آخر صفحة توقّفت عندها وتابع التلاوة 📖',
    route: 'quran',
  },
  athkar_morn_read: {
    category: 'athkar',
    label: '☀️ أذكار الصباح (قراءة)',
    title: 'حصّن يومك بأذكار الصباح ☀️',
    body: 'أصبحنا وأصبح الملك لله؛ دقائق قليلة بأذكار الصباح تمنحك حفظاً وبركةً وانشراح صدر 🤍',
    route: 'adhkar_morning',
  },
  athkar_morn_audio: {
    category: 'athkar',
    label: '🎧 أذكار الصباح (استماع صوتي)',
    title: 'استمع الآن لأذكار الصباح بصوت عذب 🎧',
    body: 'لو كنت مشغولاً أو في طريقك، شغّل أذكار الصباح الصوتية وتحصّن بالذكر أينما كنت ☀️',
    route: 'athkar_auto_morning',
  },
  athkar_even_read: {
    category: 'athkar',
    label: '🌆 أذكار المساء (قراءة)',
    title: 'طمئن قلبك بأذكار المساء 🌆',
    body: 'أمسينا وأمسى الملك لله؛ اختم نهارك بأذكار المساء لتحصين نفسك وأهلك 🤍',
    route: 'adhkar_evening',
  },
  athkar_even_audio: {
    category: 'athkar',
    label: '🎧 أذكار المساء (استماع صوتي)',
    title: 'استمع الآن لأذكار المساء بصوت هادئ 🎧',
    body: 'شغّل التلاوة التلقائية لأذكار المساء واستشعر السكينة والهدوء في ختام يومك 🌆',
    route: 'athkar_auto_evening',
  },
  athkar_istighfar: {
    category: 'athkar',
    label: '🤲 سيد الاستغفار والتحصين اليومي',
    title: 'من قالها موقناً بها دخل الجنة 🤲',
    body: 'ردّد سيد الاستغفار صباحاً ومساءً بقلبٍ خاشع: «اللهم أنت ربي لا إله إلا أنت...» 🤍',
    route: 'adhkar_morning',
  },
  athkar_after_salah: {
    category: 'athkar',
    label: '📿 أذكار ما بعد الصلاة المفروضة',
    title: 'لا تستعجل القيام بعد صلاتك 📿',
    body: 'سبّح ٣٣ واحمد ٣٣ وكبّر ٣٣ واختم بـ«لا إله إلا الله» لتنال مغفرة الذنوب ولو كانت مثل زبد البحر ✨',
    route: 'tasbeeh',
  },
  athkar_garden_launch: {
    category: 'athkar',
    label: '🌴 بستان الذكر التفاعلي (اغرس في بستانك)',
    title: 'ميزة جديدة: بستان الذكر التفاعلي 🌴✨',
    body: 'كل تسبيحة تزرع نخلةً أو شجرةً أو تبني قصراً في بستانك التخيلي! ادخل الآن واغرس بذكرك وتنافس مع إخوتك في الخير 🤍',
    route: 'dhikr_garden',
  },
  pray_duha: {
    category: 'prayers',
    label: '🌤️ صلاة الضحى (صلاة الأوابين)',
    title: 'لا تضيّع ركعتي الضحى اليوم 🌤️',
    body: 'ركعتان في الضحى تجزئان عن صدقة ٣٦٠ مفصلاً في جسدك؛ دقائق قليلة وأجرٌ عظيم 🤍',
    route: 'none',
  },
  pray_qiyam: {
    category: 'prayers',
    label: '🌌 قيام الليل وصلاة الوتر',
    title: 'شرف المؤمن قيامه بالليل 🌌',
    body: 'اختم يومك ولو بركعة وترٍ تناجي فيها ربك وتسأله من فضله في جوف الليل 🤲',
    route: 'none',
  },
  pray_sunan_rawatib: {
    category: 'prayers',
    label: '🏛️ السنن الرواتب وبناء بيت في الجنة',
    title: 'اثنتا عشرة ركعةً تبني لك بيتاً في الجنة 🏛️',
    body: 'حافظ على السنن الرواتب قبل الفروض وبعدها وتابع التزامك اليومي في جدول الصلوات ✨',
    route: 'statistics',
  },
  pray_khushoo: {
    category: 'prayers',
    label: '🕋 الصلاة في وقتها والخشوع فيها',
    title: 'أرحنا بها.. حان وقت التهيّؤ للصلاة 🕋',
    body: 'الصلاة عماد الدين ومفتاح الراحة النفسية؛ بادر إليها في أول وقتها وتوجّه لقبلتك مطمئناً 🤍',
    route: 'qibla',
  },
  pray_fajr_isha: {
    category: 'prayers',
    label: '🌙 حفظ صلاتي الفجر والعشاء',
    title: 'من صلى البردين دخل الجنة 🌙',
    body: 'لا تفرّط في صلاة الفجر والعشاء، فهما أثقل الصلوات على المنافقين وأعظمها نوراً للمؤمنين ✨',
    route: 'none',
  },
  tasbeeh_challenge: {
    category: 'tasbeeh',
    label: '📿 التحدي العالمي للتسبيح',
    title: 'شاركنا الأجر في التحدي العالمي للتسبيح 📿',
    body: 'دقائق يسيرة من الذكر ترفع درجاتك وتزيد عدّاد المسلمين جميعاً؛ افتح صفحة التسبيح الآن وشارك معنا 🤲',
    route: 'tasbeeh',
  },
  tas_baqiyat: {
    category: 'tasbeeh',
    label: '💎 الباقيات الصالحات في دقائق',
    title: 'أحب الكلام إلى الله أربع 💎',
    body: 'سبحان الله، والحمد لله، ولا إله إلا الله، والله أكبر؛ ردّدها الآن بالسبحة الإلكترونية ✨',
    route: 'tasbeeh',
  },
  tas_salawat: {
    category: 'tasbeeh',
    label: '🕊️ ورد الصلاة على الحبيب ﷺ',
    title: 'تُكفى همّك ويُغفر ذنبك بالصلاة على النبي ﷺ 🕊️',
    body: 'اجعل لك ورداً الآن من الصلاة الإبراهيمية أو الصلاة المختصرة على رسول الله ﷺ 🤍',
    route: 'tasbeeh',
  },
  tas_la_hawla: {
    category: 'tasbeeh',
    label: '🗝️ كنز من كنوز الجنة',
    title: 'أكثر من: لا حول ولا قوة إلا بالله 🗝️',
    body: 'استعن بالله بها عند التعب والحاجة والهم، فهي كنزٌ من كنوز الجنة وفرجٌ قريب 🤲',
    route: 'tasbeeh',
  },
  tas_tahlil_100: {
    category: 'tasbeeh',
    label: '🌟 التهليل ١٠٠ مرة في الصباح أو المساء',
    title: 'أجر عشر رقاب ومائة حسنة في ٣ دقائق 🌟',
    body: 'قل: «لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير» ١٠٠ مرة 📿',
    route: 'tasbeeh',
  },
  community_bless: {
    category: 'community',
    label: '🕊️ تشجيع التفاعل في خواطر الخير',
    title: 'كلمة طيبة صدقة 🕊️',
    body: 'تفقّد خواطر الخير اليوم، وشارك إخوتك دعوةً صادقة أو خاطرةً طيبة تفتح بها باب أجرٍ جارٍ 🤍',
    route: 'community',
  },
  comm_dua_brother: {
    category: 'community',
    label: '🤲 دعوة بظهر الغيب لأخيك المسلم',
    title: 'ولكَ بمثل ما تدعو لأخيك 🤲',
    body: 'ادخل إلى خواطر الخير الآن وأمِّن على دعوات إخوتك أو اكتب دعوةً صادقة تشرح بها صدراً 🤍',
    route: 'community',
  },
  comm_ayah_share: {
    category: 'community',
    label: '📖 شارك آية أو حكمة أثرت فيك',
    title: 'بلّغوا عني ولو آية 📖',
    body: 'انشر آية قرآنية أو فائدة إيمانية قصيرة في خواطر الخير لعلّ الله يهدي بها قلباً 🕊️',
    route: 'community',
  },
  comm_sick_relief: {
    category: 'community',
    label: '🤍 الدعاء للمرضى والمكروبين',
    title: 'لعلّها ساعة استجابة لمرضانا 🤍',
    body: 'خصّ مرضى المسلمين والمهمومين بدعوةٍ من القلب في خواطر الخير يكتب الله لك بها الأجر 🤲',
    route: 'community',
  },
  comm_sadaqah_word: {
    category: 'community',
    label: '🌱 أثرٌ باقٍ وكلمة طيبة',
    title: 'اترك أثراً طيباً يذكرك به الناس في الدعاء 🌱',
    body: 'أجمل الخواطر تبقى وتُقرأ وتُثاب عليها كلما انتفع بها مسلم؛ تفقّد خواطر الخير الآن ✨',
    route: 'community',
  },
  comm_like_challenge: {
    category: 'community',
    label: '☑️ تحدي الـ ١٠ تفاعلات للتوثيق الأزرق ٧ أيام',
    title: 'هدية التوثيق الأزرق ٧ أيام في انتظارك ☑️✨',
    body: 'ادخل إلى «خواطر الخير» وتفاعل بـ ١٠ (آمين / أعجبني) على خواطر إخوتك لتفعيل العلامة الزرقاء لحسابك لمدة ٧ أيام تلقائياً 🕊️',
    route: 'community',
  },
  heart_jar: {
    category: 'heart',
    label: '🎁 برطمان السعادة (رسالة طمأنينة)',
    title: 'رسالة أمل وسكينة تنتظرك 🎁',
    body: 'افتح برطمان السعادة الآن واسحب ورقةً تذكّرك برحمة الله ولطفه وتُدخل السرور على قلبك 💛',
    route: 'happiness_jar',
  },
  heart_relief: {
    category: 'heart',
    label: '🕊️ رسالة طمأنينة عند الضيق والهم',
    title: 'إن مع العسر يسراً.. لا تحزن 🕊️',
    body: 'ما ضاقت إلا لتُفرج بإذن الله؛ اقرأ رسالة جبر خاطر من برطمان السعادة وجدّد أملك بالله 💛',
    route: 'happiness_jar',
  },
  heart_tawakkul: {
    category: 'heart',
    label: '🌿 التوكل وحسن الظن بالله',
    title: 'ومن يتوكل على الله فهو حسبه 🌿',
    body: 'سلّم أمرك لربك الكريم واطمئن لتدبيره؛ افتح برطمان السعادة الآن وتفاءل بالخير 🤍',
    route: 'happiness_jar',
  },
  heart_shukr: {
    category: 'heart',
    label: '✨ لئن شكرتم لأزيدنّكم',
    title: 'تذكّر نعماً تحيط بك الآن واحمد الله ✨',
    body: 'الحمد لله في السراء والضراء يزيد النعم ويباركها؛ افتح رسالة امتنان في برطمان السعادة 💛',
    route: 'happiness_jar',
  },
  heart_patience: {
    category: 'heart',
    label: '🌈 وبشّر الصابرين.. العوض الجميل',
    title: 'عوض الله أجمل مما فقدت 🌈',
    body: 'اصبر واحتسب، فكل تعبٍ في طاعة الله أو ابتلاء يُمحى برضوانه؛ اسحب رسالة أمل الآن 🤍',
    route: 'happiness_jar',
  },
  akhlaq_parents: {
    category: 'akhlaq',
    label: '❤️ بر الوالدين وطلب رضاهما',
    title: 'بابٌ من أوسع أبواب الجنة ❤️',
    body: 'بادر اليوم بسؤالٍ حانٍ أو دعوةٍ صادقة لوالديك أحياءً وأمواتاً، فبرّهما بركةُ عمرك ورزقك 🤲',
    route: 'none',
  },
  akhlaq_kinship: {
    category: 'akhlaq',
    label: '🤝 صلة الرحم وبركة العمر والرزق',
    title: 'صِل رحمك ولو برسالةٍ طيبة اليوم 🤝',
    body: 'الرحم معلّقة بالعرش؛ اسأل عن قريبٍ لم تتواصل معه منذ مدة وأدخل عليه الفرح 🤍',
    route: 'none',
  },
  akhlaq_sadaqah: {
    category: 'akhlaq',
    label: '🪙 صدقة اليوم ولو باليسير',
    title: 'داووا مرضاكم بالصدقة وتصدّقوا لو بشق تمرة 🪙',
    body: 'ما نقص مالٌ من صدقة؛ ابتسم في وجه أخيك، وأطعم، وساعد محتاجاً تُظلّك صدقتك يوم القيامة ✨',
    route: 'none',
  },
  akhlaq_tongue: {
    category: 'akhlaq',
    label: '🤐 حفظ اللسان والكلمة الطيبة',
    title: 'قل خيراً أو اصمت.. احفظ حسناتك 🤐',
    body: 'تجنّب الغيبة والجدال وأشغل لسانك بالذكر والكلمة الطيبة التي ترفعك عند الله 🕊️',
    route: 'community',
  },
  seas_rain: {
    category: 'seasons',
    label: '🌧️ الدعاء وقت نزول المطر',
    title: 'اللهم صيّباً نافعاً 🌧️ وقت استجابة',
    body: 'إذا نزل الغيث فاعلم أن أبواب السماء مفتوحة؛ ادعُ الله لنفسك وأحبتك وبلاد المسلمين 🤲',
    route: 'none',
  },
  seas_new_hijri: {
    category: 'seasons',
    label: '🌙 بداية شهر هجري جديد وتجديد العهد',
    title: 'اللهم أهله علينا بالأمن والإيمان 🌙',
    body: 'مع مطلع شهرٍ جديد، راجع أهدافك الإيمانية وإنجازك في العبادات وابدأ بدايةً أقوى 🤍',
    route: 'statistics',
  },
  seas_grave_visit: {
    category: 'seasons',
    label: '🤲 الدعاء لأمواتنا وأموات المسلمين',
    title: 'لا تنسَ موتانا من صالح دعائك 🤲',
    body: 'اللهم اغفر لهم وارحمهم وأسكنهم فسيح جناتك، فدعاؤك يصلهم هديةً وأنساً في قبورهم 🤍',
    route: 'none',
  },
  seas_seek_knowledge: {
    category: 'seasons',
    label: '🎙️ مجالس العلم وسماع الخير',
    title: 'طريقٌ إلى الجنة.. استمع للعلم النافع 🎙️',
    body: 'خصّص دقائق من يومك للاستماع للقرآن الكريم وتدبّر معانيه عبر الإذاعات المباشرة 📻',
    route: 'radio',
  },
  tool_radio: {
    category: 'tools',
    label: '📻 إذاعات القرآن الكريم المباشرة',
    title: 'عطّر بيتك بتلاوات كبار القراء 📻',
    body: 'استمع الآن لبث إذاعات القرآن الكريم المباشر على مدار الساعة بدون انقطاع 🎧',
    route: 'radio',
  },
  tool_stats: {
    category: 'tools',
    label: '📊 راجع إحصائياتك وسلاسل المواظبة',
    title: 'تفقد إنجازك الإيماني وسلسلة التزامك 📊',
    body: 'راقب تقدّمك في الصلوات والأذكار والقرآن لتحفّز نفسك على الثبات والمزيد ✨',
    route: 'statistics',
  },
  tool_qibla: {
    category: 'tools',
    label: '🧭 اتجاه القبلة الدقيق',
    title: 'حدّد اتجاه القبلة بدقة أينما كنت 🧭',
    body: 'في السفر أو العمل أو أي مكان جديد، افتح بوصلة القبلة في التطبيق بضغطة واحدة 🕋',
    route: 'qibla',
  },
  tool_moazzen_cfg: {
    category: 'tools',
    label: '🔔 اضبط صوت المؤذن والأذكار',
    title: 'خصّص صوت المؤذن وتنبيهاتك كما تحب 🔔',
    body: 'يمكنك اختيار صوت الشيخ المفضل للأذان وتحديد أوقات الأذكار والورد من الإعدادات بسهولة ⚙️',
    route: 'settings',
  },
  tool_share_app: {
    category: 'tools',
    label: '💚 شارك التطبيق واكسب الأجر الجاري',
    title: 'الدال على الخير كفاعله 💚',
    body: 'تفقّد خدمات التطبيق المتنوعة وشاركه مع أهلك وأصدقائك ليصلك أجر كل آية وذكر يقرؤونه 🤲',
    route: 'services',
  },
};

export const ROUTE_LABELS: Record<string, string> = {
  none: 'إشعار عام بدون فتح صفحة',
  friday_sunan: 'يوم الجمعة وسننها',
  surah_kahf: 'سورة الكهف',
  surah_mulk: 'سورة الملك',
  quran: 'القرآن الكريم',
  tasbeeh: 'التسبيح الإلكتروني',
  community: 'خواطر الخير',
  adhkar_morning: 'أذكار الصباح',
  adhkar_evening: 'أذكار المساء',
  athkar_auto_morning: 'استماع أذكار الصباح',
  athkar_auto_evening: 'استماع أذكار المساء',
  radio: 'راديو القرآن الكريم',
  happiness_jar: 'برطمان السعادة',
  qibla: 'اتجاه القبلة',
  statistics: 'الإحصائيات',
  services: 'الخدمات والمزايا',
  settings: 'الإعدادات والمؤذن',
  settings_account: 'حسابك والتوثيق والدعوات',
  dhikr_garden: 'بستان الذكر التفاعلي',
  videos: 'مرئيات دعوية',
};

export const NOTIFY_MENU_REPLY_MARKUP = {
  inline_keyboard: [
    [{ text: '📢 إشعار عام بدون صفحة', callback_data: 'notif_route:none' }],
    [
      { text: '🕌 يوم الجمعة', callback_data: 'notif_route:friday_sunan' },
      { text: '📖 سورة الكهف', callback_data: 'notif_route:surah_kahf' },
    ],
    [
      { text: '📕 القرآن الكريم', callback_data: 'notif_route:quran' },
      { text: '📿 التسبيح', callback_data: 'notif_route:tasbeeh' },
    ],
    [
      { text: '🕊️ خواطر الخير', callback_data: 'notif_route:community' },
      { text: '🎁 برطمان السعادة', callback_data: 'notif_route:happiness_jar' },
    ],
    [
      { text: '🌅 أذكار الصباح', callback_data: 'notif_route:adhkar_morning' },
      { text: '🌇 أذكار المساء', callback_data: 'notif_route:adhkar_evening' },
    ],
    [
      { text: '📻 راديو القرآن', callback_data: 'notif_route:radio' },
      { text: '🧭 اتجاه القبلة', callback_data: 'notif_route:qibla' },
    ],
    [
      { text: '🌴 بستان الذكر', callback_data: 'notif_route:dhikr_garden' },
      { text: '🎬 مرئيات دعوية', callback_data: 'notif_route:videos' },
    ],
    [
      {
        text: '⚡ مكتبة القوالب السريعة (١٢ قسماً جاهزاً)',
        callback_data: 'notif_templates:menu',
      },
    ],
  ],
};

export function buildTemplateCategoriesMarkup(): {
  inline_keyboard: Array<Array<Record<string, string>>>;
} {
  const rows: Array<Array<Record<string, string>>> = [];
  for (let i = 0; i < TEMPLATE_CATEGORIES.length; i += 2) {
    const pair = TEMPLATE_CATEGORIES.slice(i, i + 2).map((cat) => ({
      text: cat.label,
      callback_data: `tpl_cat:${cat.id}`,
    }));
    rows.push(pair);
  }
  rows.push([{ text: '🔙 رجوع لقائمة الإشعار', callback_data: 'notif_menu:main' }]);
  return { inline_keyboard: rows };
}

export function buildCategoryTemplatesMarkup(categoryId: string): {
  inline_keyboard: Array<Array<Record<string, string>>>;
} {
  const rows: Array<Array<Record<string, string>>> = [];
  for (const [key, tpl] of Object.entries(QUICK_TEMPLATES)) {
    if (tpl.category === categoryId) {
      rows.push([{ text: tpl.label, callback_data: `tpl_view:${key}` }]);
    }
  }
  rows.push([{ text: '🔙 رجوع للأقسام', callback_data: 'notif_templates:menu' }]);
  return { inline_keyboard: rows };
}
