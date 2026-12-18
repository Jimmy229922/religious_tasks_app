# ذاكرة مشروع «رفيق المسلم» (`religious_tasks_app`)

> مرجع معماري حي لتنسيق القرارات، قواعد البيانات، تطبيق Flutter/Android، بوت التليجرام، ولوحة التحكم الإدارية بين الجلسات. يُحدَّث عند إضافة أي ميزة أو Migration أو Edge Function جديدة.

---

## 1. الهوية التقنية وثوابت المشروع
- **المسار الرئيسي:** `d:\Jimmy\religious_tasks_app`
- **المعرّف والنسخة:** `com.jimmy.religiousapp` (`pubspec.yaml`، إصدار القاعدة `7.0.0+64` / `7.1.0+65`)
- **حزمة Flutter وAndroid:**
  - `compileSdk = 36`, `minSdk = 24`, `targetSdk = 36` (`android/app/build.gradle.kts`)
  - R8 مفعّل لنسخ Release (`isMinifyEnabled = true`, `isShrinkResources = true`, `android.r8.optimizedResourceShrinking=true`, `android/app/proguard-rules.pro`)
  - حزم الصوت الرئيسية: `audio_service 0.18.18`, `just_audio ^0.9.42`, `just_audio_background ^0.0.1-beta.15` (`0.0.1-beta.17` في `pubspec.lock`), `package_info_plus ^8.3.1`, `supabase_flutter ^2.8.3`
- **قواعد صارمة للمساعد (`/.agents/rules/`):**
  - ممنوع تشغيل `flutter analyze` أو `flutter test` أو `flutter build` أو `flutter run` عبر الأداة؛ تُطلب من المستخدم يدوياً (`build-and-type-safety.md`).
  - ممنوع أي عمليات `Git` (`git-restrictions.md`).
  - الالتزام ببروتوكول مجلس الأيجنت (`agent-council-protocol.md`) والشرح المسبق بالبلدي والموافقة الصريحة قبل التعديل.

---

## 2. خريطة ميزات Flutter (`lib/features/` + `lib/shared/`)
- **الموديولات الـ 20 تحت `lib/features/`:**
  `athkar`, `community`, `garden`, `happiness_jar`, `mosques`, `names_of_allah`, `notifications`, `notifications_center`, `onboarding`, `prayers`, `qibla`, `quran`, `radio`, `ruqyah`, `settings`, `splash`, `statistics`, `tasbeeh`, `tasks`, `videos`.
- **الخدمات الحساسة والأساسية:**
  - `lib/main.dart`: يضبط `SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge)`، ويسجّل `FlutterError.onError` و`PlatformDispatcher.instance.onError` في `AppErrorReporter.instance`، ويشغّل الخدمات المؤجلة (`_initDeferredServices`: Supabase, AlarmManager, Radio, `FcmPushService`, `AppErrorReporter.initializeAndFlush()`, `AppNotificationService`).
  - `lib/core/constants/app_constants.dart`: يحتوي `kSupabaseUrl` (`https://kqjqqaqucsbwvlaourqy.supabase.co`) و`kSupabasePublishableKey`.
  - `lib/core/navigation/app_route_tracker.dart`: يتتبع الشاشة الحالية (`currentRouteName`) لأغراض التنقل وتتبع الأعطال.
  - `lib/core/services/backup_service.dart`: النسخ الاحتياطي، تسجيل الدخول بـ Google، وحارس الجلسة الواحدة لكل جهاز (`SESSION_REPLACED`، استعلام `getAndroidId` و`getDeviceLabel`).
  - `lib/shared/services/telemetry/app_error_reporter.dart`: منظومة تتبع الأخطاء الصامتة (طابور محلي، Cooldown 15 دقيقة، سقف 15 بلاغ بالجلسة، تعقيم Tokens/Emails، إرسال لـ `report-app-error`).
  - `lib/shared/services/notifications/app_notification_service.dart` و`fcm_push_service.dart`: جدولة الأذان، الصلاة على النبي ﷺ، والذكر العائم/أيقونات الصباح والمساء وسورة الملك عبر قناة Native `religious_tasks_app/native_adhan`.

---

## 3. المعمارية الأصلية لـ Android (`android/app/src/main/kotlin/com/jimmy/religiousapp/`)
- **`MainActivity.kt`:**
  - ترث من `AudioServiceActivity()` (وليس `ComponentActivity`) مع `launchMode="singleTask"` في `AndroidManifest.xml` وحماية محرك الصوت بـ `WeakReference`.
  - **Edge-to-Edge الآمن:** دالة `applyCompatEdgeToEdge()` تستخدم `WindowCompat.setDecorFitsSystemWindows(window, false)` + `LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES` + شفافية شريط الحالة والتنقل على `< API 35` بدون تغيير `styles.xml`.
  - **قناة الصوت للأزرار:** `volumeControlStream = AudioManager.STREAM_MUSIC` مع إبقاء خيار إيقاف الصوت بزر الصوت في `dispatchKeyEvent`.
- **`AdhanPlaybackService.kt`:**
  - ترقية فورية إلى Foreground داخل `onCreate()` عبر `ServiceCompat.startForeground` + مهلة استقرار `450ms` في `finishServiceSafely()` لمنع ANR.
  - الصوت في `playSalawat()` و`playSystemSalawatSound()` يعمل بتدرج ناعم `0.06f -> 1.0f` وعلى قناة **`USAGE_MEDIA` / `CONTENT_TYPE_MUSIC` / `STREAM_MUSIC`** للتحكم به من صوت الوسائط العادي.
- **`NativeOverlayController.kt`:**
  - استبدال `flutter_overlay_window` (`OverlayService` محذوفة عبر `tools:node="remove"`) بنوافذ أندرويد أصلية خفيفة عبر `WindowManager` لكل من: الذكر العائم (بانزلاق من اليمين وإغلاق بالضغط)، أيقونات الصباح/المساء/سورة الملك، وكرة الراديو.
- **`NativeCrashRecorder.kt`:**
  - يلتقط `UncaughtExceptionHandler` والأخطاء الصامتة عبر `recordNonFatal` في `SharedPreferences("native_crash_telemetry_v1")` ويرسلها عبر `consumePendingNativeCrashes`.

---

## 4. منطق بستان الذكر وحلقات الذكر والسبحة (`garden`, `shared_dhikr_circles`, `tasbeeh`)
- **عزل الروَض (`lib/features/garden/models/dhikr_garden.dart` + `dhikr_garden_service.dart`):**
  - السقف الأقصى للروضات **`1000` روضة** (`DhikrGardenProfile.maxRealms = 1000`) مع حدود محفوظة في `user_dhikr_gardens.realm_baselines` (`2..999`) والانتقال السريع لأي روضة عند فتح أكثر من 4 روضات.
  - العناصر الخمسة (`palms`, `trees`, `salawat_roses`, `treasures`, `palaces`) + `rawatib` + `score` معزولة بحد أدنى (`_effectiveBaselineValue` التكراري) وحد أقصى (`nextBaseline`).
  - **الأنهار والفوانيس:** كل `1` نهر (`morningEveningCompletions`) يفتح روضة بالتسلسل (`_effectiveRiversForRealm`: الروضة `<=` العدد) وكذلك الفوانيس (`_effectiveNightLanternsForRealm`).
  - **تبويبات «بستان الذاكرين» والصفحات (`dhikr_garden_screen.dart` + `DhikrGardenViewModel`):**
    - `all_time` («السبّاقون دائماً 👑»)، `weekly` («فرسان الأسبوع 🏆» لرصيد `weekly_points > 0`)، `overall` («الأعلى غرساً 🌴»)، `palaces` («أهل القصور 🏰» لـ `palaces_count > 0`)، `recent` («الأحدث ✨» بترتيب `coalesce(last_planted_at, updated_at) desc`) + دعم التحميل المتدرج (`عرض المزيد` كل 30 مستخدم).
- **توحيد الاسم المرتبط بـ Gmail (`community_profiles.display_name`):**
  - الاسم المعتمد الوحيد في البرنامج هو الاسم المسجل في «خواطر الخير» (`community_profiles.display_name`)، ويُعمَّم تلقائياً عبر Trigger (`trg_propagate_community_display_name`) إلى `user_dhikr_gardens`، `community_posts`، `garden_blessings`، `user_verification_records`، `global_challenge_rate_limits`، `shared_dhikr_circle_bans`، و`shared_dhikr_circles`.
- **تحدي المليون وحلقات الصدقة الجارية (`TasbeehCounter` + `SharedDhikrCircleService`):**
  - مؤشر وشريط تحميل واضح داخل دائرة التسبيح أثناء مهلة الانتظار (`TasbeehCounter`) + مهلة `1200ms` وحماية `AntiSpamGuard` المتصاعدة.

---

## 5. خريطة Supabase وبوت التليجرام ولوحة الويب
- **المشروع:** `kqjqqaqucsbwvlaourqy`
- **أبرز الـ Migrations الحديثة (`supabase/migrations/`):**
  - `202612180003`: `app_navigation_settings`
  - `202612180005` & `202612180010`: دقة عد البستان + `realm_baselines` + حظر الحلقات
  - `202612180006`: `user_active_sessions` و`multi_device_login_alerts`
  - `202612180008`: الإخفاء الصامت في البستان (`is_shadow_hidden_by_admin`)
  - `202612180009`: `app_push_schedules` الموحدة لـ FCM + `dispatch_due_athkar_pushes`
  - `202612180011`: تتبع الأخطاء الصامت (`app_error_groups`, `app_error_affected_devices`, `app_error_events`, `report_app_error`)
  - `202612180012` & `202612180013`: استعادة حدود الروَض التاريخية، `admin_reconcile_garden_baselines`، وتبويب `all_time` في `fetch_public_dhikr_gardens`
  - `202612180014`: مصادقة لوحة الإدارة عبر Telegram OTP (`admin_dashboard_otps`, `admin_dashboard_sessions`)
  - `202612180015`: توحيد الاسم على مرجع خواطر الخير + رفع سقف الروضات إلى `1000` + تنقية ترتيب تبويبات بساتين الذاكرين (`weekly > 0`, `palaces > 0`, `last_planted_at`)
- **Edge Functions (`supabase/functions/`):**
  - `telegram-community-notify/`: مركز أوامر وإشعارات البوت (`index.ts`، `errors.ts`، `garden.ts`، `circles.ts`، `challenge.ts`، `verify.ts`، `videos.ts`، `tabs.ts`، `templates.ts`، `fcm.ts`، `session_alerts.ts`، `helpers.ts`).
  - `report-app-error/`: استقبال تقارير الأعطال (`Verify JWT = OFF`) وإرسال التنبيه الفوري لتليجرام.
  - `admin-dashboard-api/`: واجهة API مؤمّنة بـ Telegram OTP + جلسات مشفرة لخدمة لوحة الإدارة `admin_dashboard/`.
  - `share-link/`: إعادة توجيه ومعلومات روابط مشاركة الحلقات.
- **مكتب إدارة الويب (`admin_dashboard/`):**
  - موقع ويب عربي RTL خفيف بدون Node/npm (`index.html`, `styles.css`, `app.js`) معزول تماماً عن `pubspec.yaml` ومحمّي بدخول Telegram OTP.
