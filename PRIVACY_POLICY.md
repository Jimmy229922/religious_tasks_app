# سياسة الخصوصية لتطبيق رفيق المسلم

**آخر تحديث:** 25 ديسمبر 2026  
**المطوّر:** Ahmed Gamal | Jimmy  
**معرّف التطبيق:** `com.jimmy.religiousapp`

يشرح هذا المستند البيانات التي يعالجها تطبيق «رفيق المسلم» ولماذا، والخدمات التي قد تتلقى بيانات عند استخدام خصائص اختيارية. التطبيق مجاني، ولا يعرض إعلانات، ولا يستخدم البيانات للإعلانات أو بيعها.

## البيانات واستخدامها

| الفئة | الغرض | مكان المعالجة والتخزين |
|---|---|---|
| الموقع الدقيق والتقريبي | حساب مواقيت الصلاة واتجاه القبلة وعرض اسم الموقع | تحفظ آخر إحداثيات واسم موقع محليًا على الجهاز. قد يستخدم نظام Android أو مزود تحديد الاسم الجغرافي الإحداثيات لتحويلها إلى اسم مكان. لا تتضمن النسخة السحابية الإحداثيات أو اسم الموقع. |
| تفضيلات العبادة والتقدم | المهام، الأذكار، التسبيح، الختمة، وإعدادات التنبيهات | محليًا في `SharedPreferences`. يمكن للمستخدم اختيار رفع مجموعة محددة منها في نسخة Supabase السحابية. |
| حساب Google | توثيق مالك النسخة السحابية | يعالج Google بيانات تسجيل الدخول، ويستقبل Supabase معرّف المستخدم والبريد المؤكد لإنشاء جلسة آمنة. لا يُستخدم البريد المرسل من التطبيق وحده كإثبات ملكية. |
| النسخة السحابية | النسخ والاستعادة والحذف | تخزن Supabase بيانات التقدم المسموح بها فقط، مرتبطة بمعرّف مستخدم مصادق عليه. تستبعد رموز الجلسة والبريد والموقع والمفاتيح الداخلية. |
| مساهمة التحدي العام | تحديث عداد تسبيح عام | يرسل التطبيق مقدار مساهمة محدودًا إلى Supabase. يجب أن ينفذ الخادم التحديث ذريًا مع التحقق من الجلسة وحدود الاستخدام. |
| الاستماع للراديو | تشغيل بث القرآن المباشر | يتصل الجهاز مباشرة بمشغلي البث؛ وقد يرون عنوان IP وبيانات الاتصال التقنية المعتادة. لا يرسل التطبيق إليهم ملف النسخة الاحتياطية أو الموقع المخزن. |
| شاشة سورة الكهف | عرض السورة من Quran.com | تفتح الصفحة داخل WebView عبر HTTPS، ولذلك قد يستقبل مزود الصفحة عنوان IP وبيانات المتصفح التقنية. |
| التحقق من التحديث | معرفة وجود إصدار أحدث | يتحقق التطبيق من بيانات الإصدار عبر Supabase وخدمة Google Play، ثم يوجّه المستخدم إلى Google Play للتحديث. لا ينزل التطبيق APK ولا يثبته جانبيًا. |
| الخط العربي | عرض خط Cairo عند عدم توفره محليًا | قد تطلب مكتبة Google Fonts ملف الخط عبر الشبكة، بما يتضمن بيانات الاتصال التقنية المعتادة. |

## الصلاحيات

- الموقع: لحساب المواقيت والقبلة، ويمكن رفضه؛ تعتمد النتيجة عندئذ على بيانات محفوظة أو إدخال يدوي إن كان متاحًا.
- الإشعارات والمنبهات الدقيقة: لتنبيهات الصلاة والأذكار. يستخدم التطبيق `SCHEDULE_EXACT_ALARM`، وقد يعمل بتنبيه غير دقيق إذا لم يمنح المستخدم الإذن.
- النافذة العائمة: اختيارية، ولا تُطلب للراديو تلقائيًا؛ تستخدم فقط عند تفعيل خصائص العرض العائم.
- **إذن بيانات الاستخدام (`PACKAGE_USAGE_STATS`) — ميزة اختيارية تمامًا (وضع الالتزام بالأذكار):**
  - أُضيفت هذه الميزة استجابةً لطلب المستخدمين الراغبين في مساعدة أنفسهم على عدم تفويت أذكار الصباح أو المساء.
  - **الميزة معطَّلة افتراضيًا وغير إلزامية إطلاقًا**؛ لا يُطلب الإذن إلا إذا فعّلها المستخدم بنفسه وبعد موافقته الصريحة على شاشة الإفصاح الواضحة (Prominent Disclosure) التي تشرح عملها قبل فتح إعدادات النظام.
  - يُستخدم الإذن **محليًا على جهاز المستخدم فقط** وخلال وقت أذكار الصباح أو المساء غير المكتملة فقط، وذلك لمعرفة ما إذا فُتح تطبيق آخر لعرض شاشة تذكير بالأذكار فوقه.
  - **لا نجمع ولا نخزّن ولا نرسل ولا نشارك أي بيانات عن التطبيقات المثبّتة أو سجل الاستخدام مع أي خادم أو طرف ثالث مطلقًا.**
  - تتوقف الخدمة تلقائيًا بمجرد إتمام الأذكار، وتستثني دائمًا تطبيقات المكالمات والطوارئ والرسائل والإعدادات ولوحة المفاتيح والشاشة الرئيسية، كما توفّر زر «طوارئ — تأجيل ٥ دقائق» ويمكن إيقافها أو إلغاء الإذن في أي وقت.
- خدمات المقدمة، ملء الشاشة، وتجاهل تحسين البطارية: لدعم التنبيهات والصوت في الخلفية، وتظل خاضعة لاختيار المستخدم وسياسات Android.

## المشاركة ومقدمو الخدمات

لا نبيع البيانات ولا نشاركها للإعلانات. قد تعالج Google وSupabase وQuran.com ومشغلو البث وGoogle Fonts الحد الأدنى اللازم لتقديم الخصائص المذكورة وفق سياساتهم. يتم استخدام اتصالات HTTPS للخدمات التي يتحكم فيها التطبيق.

## الاحتفاظ والحذف

- تبقى البيانات المحلية حتى يحذفها المستخدم من داخل التطبيق، أو يمسح بيانات التطبيق، أو يزيل التطبيق.
- تبقى النسخة السحابية حتى يستبدلها المستخدم أو يحذفها من مسار الحذف داخل التطبيق.
- حذف النسخة السحابية يجب أن يتم بعد تسجيل الدخول، ويقتصر على سجل المستخدم الحالي بواسطة سياسات RLS في Supabase.
- لا يجوز اعتبار الحذف السحابي محققًا في الإنتاج قبل تطبيق ترحيل RLS المرفق واختباره فعليًا.

## الأطفال والأمان

التطبيق ليس مصممًا لجمع بيانات الأطفال عمدًا. على ولي الأمر مراجعة صلاحيات الموقع والحساب والاتصال قبل تمكينها لقاصر.

## التواصل

البريد: `ahmed9ahmed779@gmail.com`

هذه الوثيقة ملف جاهز للاستضافة، لكنها لا تمثل رابط HTTPS عامًا حتى ينشرها المالك فعليًا.

---

# Rafiq Al Muslim Privacy Policy

**Last updated:** December 25, 2026

Rafiq Al Muslim is free, contains no ads, and does not sell data or use it for advertising. The app processes location locally for prayer times and Qibla and stores the last coordinates and place name on the device. Android's geocoding provider may process coordinates to resolve a place name.

Optional Google sign-in creates a Supabase Auth session. A reviewed subset of progress and preferences may then be stored in Supabase under the authenticated user ID; email, location, session tokens, and internal keys are excluded from backups. Radio streams, Quran.com, Supabase app update checks, Google Play in-app updates, and Google Fonts may receive ordinary network metadata such as the IP address when their features are used.

Users can remove local data by clearing app data or uninstalling. Authenticated users can request deletion of their own cloud backup from the app. Production cloud isolation and deletion must not be claimed until the supplied RLS migration is applied and verified. Contact: `ahmed9ahmed779@gmail.com`.

### Optional Athkar Focus Guard (`PACKAGE_USAGE_STATS` & `SYSTEM_ALERT_WINDOW`)

Added in response to user requests, Rafiq Al Muslim offers a **strictly optional, disabled-by-default** "Athkar Focus Guard" feature. No user is ever forced to enable it or grant its permissions. Only after the user explicitly enables the feature and accepts an in-app Prominent Disclosure dialog does the app direct them to grant Android Usage Access and Overlay permissions.

When enabled, Usage Access is checked **100% locally on the device and only while Morning or Evening Athkar remain incomplete during their scheduled window**, solely to display an Athkar reminder screen if another app is opened. **No app usage history or installed-app list is ever collected, stored, uploaded, or shared with any server or third party.** Phone, dialer, emergency, SMS, Settings, SystemUI, Home Launcher, and keyboard apps are permanently excluded. A "5-minute emergency snooze" button is always available, the service stops immediately once Athkar are completed, and users may disable the feature or revoke permissions at any time.
