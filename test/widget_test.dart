import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:religious_tasks_app/core/constants/app_constants.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/athkar/data/athkar_data.dart';
import 'package:religious_tasks_app/features/athkar/providers/athkar_view_model.dart';
import 'package:religious_tasks_app/features/athkar/screens/athkar_details_screen.dart';
import 'package:religious_tasks_app/features/athkar/screens/duaa_safar_screen.dart';
import 'package:religious_tasks_app/features/athkar/screens/qiyam_layl_screen.dart';
import 'package:religious_tasks_app/features/athkar/screens/surah_kahf_screen.dart';
import 'package:religious_tasks_app/features/happiness_jar/data/happiness_jar_data.dart';
import 'package:religious_tasks_app/features/happiness_jar/screens/happiness_jar_screen.dart';
import 'package:religious_tasks_app/features/names_of_allah/screens/names_of_allah_screen.dart';
import 'package:religious_tasks_app/features/prayers/screens/prayer_details_screen.dart';
import 'package:religious_tasks_app/features/qibla/screens/qibla_screen.dart';
import 'package:religious_tasks_app/features/quran/data/qcf_mushaf_repository.dart';
import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/data/quran_repository.dart';
import 'package:religious_tasks_app/features/quran/screens/khatmah_screen.dart';
import 'package:religious_tasks_app/features/quran/screens/quran_surah_reader_screen.dart';
import 'package:religious_tasks_app/features/quran/widgets/mushaf_marks_guide_sheet.dart';
import 'package:religious_tasks_app/features/quran/widgets/mushaf_paged_reader.dart';
import 'package:religious_tasks_app/features/radio/providers/radio_view_model.dart';
import 'package:religious_tasks_app/features/radio/screens/radio_screen.dart';
import 'package:religious_tasks_app/features/ruqyah/screens/ruqyah_screen.dart';
import 'package:religious_tasks_app/features/settings/screens/permissions_onboarding_screen.dart';
import 'package:religious_tasks_app/features/settings/screens/settings_screen.dart';
import 'package:religious_tasks_app/features/tasbeeh/screens/guided_tasbeeh_screen.dart';
import 'package:religious_tasks_app/features/tasks/providers/tasks_view_model.dart';
import 'package:religious_tasks_app/features/tasks/screens/tasks_screen.dart';
import 'package:religious_tasks_app/features/tasks/widgets/prayers_timeline_section.dart';
import 'package:religious_tasks_app/features/tasks/widgets/quick_access_section.dart';
import 'package:religious_tasks_app/shared/services/notifications/notification_preferences.dart';
import 'package:religious_tasks_app/shared/services/notifications/notification_preferences_service.dart';
import 'package:religious_tasks_app/shared/services/updates/app_update_service.dart';
import 'package:religious_tasks_app/shared/widgets/app_update_notice_dialog.dart';
import 'package:religious_tasks_app/features/quran/services/khatmah_planner_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('ThemeProvider uses system mode by default', () {
    final provider = ThemeProvider();

    expect(provider.appThemeMode, AppThemeMode.system);
    expect(provider.themeMode, ThemeMode.system);
  });

  test('ThemeProvider changes theme mode correctly', () {
    final provider = ThemeProvider();

    provider.setThemeMode(AppThemeMode.dark);
    expect(provider.appThemeMode, AppThemeMode.dark);
    expect(provider.themeMode, ThemeMode.dark);

    provider.setThemeMode(AppThemeMode.light);
    expect(provider.appThemeMode, AppThemeMode.light);
    expect(provider.themeMode, ThemeMode.light);
  });

  test('ThemeProvider manages quran theme mode correctly', () async {
    final provider = ThemeProvider();

    expect(provider.quranThemeMode, AppThemeMode.system);

    await provider.setQuranThemeMode(AppThemeMode.dark);
    expect(provider.quranThemeMode, AppThemeMode.dark);

    await provider.setQuranThemeMode(AppThemeMode.light);
    expect(provider.quranThemeMode, AppThemeMode.light);
  });

  test('ThemeProvider manages accent color, text scale, and OLED black',
      () async {
    final provider = ThemeProvider();

    expect(provider.accentColor, AppAccentColor.emerald);
    expect(provider.textScaleFactor, 1.0);
    expect(provider.useOledBlack, isTrue);

    await provider.setAccentColor(AppAccentColor.royalBlue);
    await provider.setTextScaleFactor(1.16);
    await provider.setUseOledBlack(false);

    expect(provider.accentColor, AppAccentColor.royalBlue);
    expect(provider.getDynamicSeedColor(12), AppAccentColor.royalBlue.color);
    expect(provider.textScaleFactor, 1.16);
    expect(provider.useOledBlack, isFalse);

    await provider.resetAppearanceDefaults();
    expect(provider.appThemeMode, AppThemeMode.system);
    expect(provider.accentColor, AppAccentColor.emerald);
    expect(provider.textScaleFactor, 1.0);
    expect(provider.useOledBlack, isTrue);
  });

  test('NotificationPreferences defaults match expected notification setup',
      () {
    final preferences = NotificationPreferences.defaults();

    expect(preferences.adhanSoundType, AdhanSoundType.full);
    expect(preferences.hourlyDhikrEnabled, isTrue);
    expect(preferences.hourlyDhikrIntervalMinutes, 10);
    expect(preferences.morningAthkarReminderEnabled, isTrue);
    expect(preferences.eveningAthkarReminderEnabled, isTrue);
    expect(preferences.floatingDhikrEnabled, isFalse);
    expect(preferences.salawatReminderEnabled, isTrue);
    expect(preferences.salawatIntervalMinutes, 15);
    expect(preferences.stopAdhanOnVolumeButton, isFalse);
    expect(preferences.stopSalawatOnVolumeButton, isFalse);
    expect(preferences.happinessJarEnabled, isTrue);
    expect(preferences.happinessJarHour, 17);
    expect(preferences.happinessJarMinute, 0);
    expect(preferences.isAdhanEnabled('fajr'), isTrue);
    expect(preferences.isAdhanEnabled('sunrise'), isFalse);
    expect(preferences.getPrayerOffset('fajr'), 0);
  });

  test('NotificationPreferencesService persists volume-stop and moazzen prefs',
      () async {
    final service = NotificationPreferencesService();

    await service.setSelectedMoazzenId('afasy');
    await service.setStopAdhanOnVolumeButton(true);
    await service.setStopSalawatOnVolumeButton(true);
    await service.setHappinessJarEnabled(false);
    await service.setHappinessJarTime(20, 30);

    final loaded = await service.load();
    expect(loaded.selectedMoazzenId, 'afasy');
    expect(loaded.stopAdhanOnVolumeButton, isTrue);
    expect(loaded.stopSalawatOnVolumeButton, isTrue);
    expect(loaded.happinessJarEnabled, isFalse);
    expect(loaded.happinessJarHour, 20);
    expect(loaded.happinessJarMinute, 30);
  });

  test('HappinessJarData provides rich messages and deterministic daily picks',
      () {
    expect(HappinessJarData.messages.length, greaterThanOrEqualTo(60));

    final day1 = HappinessJarData.getMessageForDate(DateTime(2026, 5, 1));
    final day1Repeat = HappinessJarData.getMessageForDate(DateTime(2026, 5, 1));
    final day2 = HappinessJarData.getMessageForDate(DateTime(2026, 5, 2));

    expect(day1.id, day1Repeat.id);
    expect(day2.id, isNot(day1.id));

    final randomHope = HappinessJarData.getRandomMessage(
      category: HappinessCategory.hope,
      excludeId: 'h1',
    );
    expect(randomHope.category, HappinessCategory.hope);
    expect(randomHope.id, isNot('h1'));

    for (final msg in HappinessJarData.messages) {
      final preview = msg.notificationPreview;
      expect(preview.isNotEmpty, isTrue);
      expect(HappinessMessage.visualLength(preview), lessThanOrEqualTo(38));
      expect(preview.contains('...'), isFalse);
    }
  });

  test('Sleep Athkar places Surah Al-Mulk last and QuranRepository isolates Surah 67',
      () async {
    final sleepAthkar = buildSleepAthkar();
    expect(sleepAthkar, isNotEmpty);
    expect(sleepAthkar.last.text, contains('الْمُلْكِ'));

    final pages = await QuranRepository.getSurahPages(67);
    expect(pages, [562, 563, 564]);

    final page564MulkOnly =
        await QuranRepository.getPageContent(564, onlySurahNumber: 67);
    expect(page564MulkOnly.sections, isNotEmpty);
    expect(
      page564MulkOnly.sections.every((s) => s.surahNumber == 67),
      isTrue,
    );
  });

  test('TasksViewModel updates gratitude counter and cycles blessings', () async {
    await StorageService.init();
    final vm = TasksViewModel();
    addTearDown(vm.dispose);

    final initialBlessing = vm.currentBlessing;
    expect(vm.gratitudeCount, 0);

    await vm.incrementGratitude();
    expect(vm.gratitudeCount, 1);

    vm.cycleBlessing();
    expect(vm.currentBlessing, isNot(initialBlessing));
  });

  test(
      'TasksViewModel.buildContextSuggestions surfaces prayer actions and rich suggestions',
      () async {
    await StorageService.init();
    final vm = TasksViewModel();
    addTearDown(vm.dispose);

    final coords = Coordinates(30.0444, 31.2357);
    final params = CalculationMethod.egyptian.getParameters();
    final date = DateComponents(2026, 11, 20); // Friday
    final times = PrayerTimes(coords, date, params);

    final asrSuggestions = vm.buildContextSuggestions(
      now: times.asr.add(const Duration(minutes: 10)),
      prayerTimes: times,
    );
    expect(asrSuggestions.first.action, ContextSuggestionAction.prayer);
    expect(asrSuggestions.first.prayerName, 'صلاة العصر');
    expect(
      asrSuggestions.any((s) => s.action == ContextSuggestionAction.surahKahf),
      isTrue,
    );
    expect(
      asrSuggestions
          .any((s) => s.action == ContextSuggestionAction.happinessJar),
      isTrue,
    );

    final maghribSuggestions = vm.buildContextSuggestions(
      now: times.maghrib.add(const Duration(minutes: 5)),
      prayerTimes: times,
    );
    expect(maghribSuggestions.first.action, ContextSuggestionAction.prayer);
    expect(maghribSuggestions.first.prayerName, 'صلاة المغرب');
  });

  test('AppUpdateService compares semantic version parts safely', () {
    expect(AppUpdateService.isVersionGreater('3.8.7', '3.8.6'), isTrue);
    expect(AppUpdateService.isVersionGreater('3.10.0', '3.9.9'), isTrue);
    expect(AppUpdateService.isVersionGreater('3.8', '3.8.0'), isFalse);
    expect(AppUpdateService.isVersionGreater('3.8.6', '3.8.6'), isFalse);
    expect(AppUpdateService.isVersionGreater('3.8.5', '3.8.6'), isFalse);
  });

  test('AppUpdateService uses build number only for the same version', () {
    expect(
      AppUpdateService.isUpdateAvailable(
        latestVersion: '3.7.0',
        latestBuildNumber: 100,
        currentVersion: '3.8.6',
        currentBuildNumber: 37,
      ),
      isFalse,
    );
    expect(
      AppUpdateService.isUpdateAvailable(
        latestVersion: '3.8.6',
        latestBuildNumber: 38,
        currentVersion: '3.8.6',
        currentBuildNumber: 37,
      ),
      isTrue,
    );
    expect(
      AppUpdateService.isUpdateAvailable(
        latestVersion: '3.8.7',
        latestBuildNumber: 1,
        currentVersion: '3.8.6',
        currentBuildNumber: 37,
      ),
      isTrue,
    );
  });

  test('KhatmahPlan calculates page ranges from its start date and page', () {
    final plan = KhatmahPlan(
      targetDays: 30,
      startPage: 1,
      startDateMillis: DateTime(2026, 11, 1).millisecondsSinceEpoch,
    );

    expect(plan.pagesPerDay, 21);
    expect(
      plan.getTodayRequirement(now: DateTime(2026, 11, 1)),
      contains('من الصفحة 1 إلى 21'),
    );
    expect(
      plan.getTodayRequirement(now: DateTime(2026, 11, 2)),
      contains('من الصفحة 22 إلى 42'),
    );
    final rangeDay1 = plan.getTodayRange(now: DateTime(2026, 11, 1));
    expect(rangeDay1.firstPage, 1);
    expect(rangeDay1.lastPage, 21);
    expect(rangeDay1.isCompleted, isFalse);
  });

  test('QuranTextFormatter parses Arabic digits and extracts full verse text',
      () {
    expect(QuranTextFormatter.toEnglishDigits('٢٥٥'), '255');
    expect(QuranTextFormatter.parseVerseNumber('١٢'), 12);
    expect(QuranTextFormatter.parseVerseNumber('42'), 42);

    const sample =
        'الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ ﴿٢﴾ الرَّحْمَٰنِ الرَّحِيمِ ﴿٣﴾';
    expect(
      QuranTextFormatter.extractFullVerseText(sample, '2'),
      'الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ',
    );
    expect(
      QuranTextFormatter.extractFullVerseText(sample, '٣'),
      'الرَّحْمَٰنِ الرَّحِيمِ',
    );
  });

  test('QuranRepository resolves verse text, Madani page, and ayah count',
      () async {
    final verseText = await QuranRepository.getVerseText(1, 2);
    expect(verseText, isNotNull);
    expect(verseText, contains('رَبِّ'));

    final page = await QuranRepository.getPageForAyah(2, 255);
    expect(page, 42);

    expect(QuranRepository.getCompletedAyahsCount(1, 7), 7);
    expect(QuranRepository.getCompletedAyahsCount(2, 5), 12);
    expect(QuranRepository.getCompletedAyahsCount(114, 6), 6236);
  });

  test('QiblaMath normalizes angles and avoids 360 wrap-around jumps', () {
    expect(QiblaMath.normalizeAngle(-90), 270);
    expect(QiblaMath.normalizeAngle(-179), 181);
    expect(QiblaMath.normalizeAngle(360), 0);
    expect(QiblaMath.normalizeAngle(365), 5);

    // Crossing North (359 -> 1) should be +2 degrees, not -358
    expect(QiblaMath.shortestSignedDelta(359, 1), 2);
    expect(QiblaMath.shortestSignedDelta(1, 359), -2);

    // Turning from East (90) toward Cairo Qibla (~136) -> turn right (+46)
    final cairoQibla = Qibla(Coordinates(30.0444, 31.2357)).direction;
    expect(cairoQibla, inInclusiveRange(130.0, 142.0));
    final diffFromEast = QiblaMath.shortestSignedDelta(90, cairoQibla);
    expect(diffFromEast, greaterThan(40));
    expect(QiblaMath.isAligned(diffFromEast), isFalse);
    expect(QiblaMath.isAligned(2.5), isTrue);
    expect(QiblaMath.isAligned(-3.5), isTrue);
  });

  testWidgets('Key screens render cleanly in Light Mode with proper contrast',
      (WidgetTester tester) async {
    Widget wrapLight(Widget child) {
      return MaterialApp(
        themeMode: ThemeMode.light,
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.light,
          scaffoldBackgroundColor: const Color(0xFFF6F7FB),
          cardTheme: const CardThemeData(
            color: Colors.white,
            surfaceTintColor: Colors.transparent,
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.black87,
          ),
        ),
        home: child,
      );
    }

    await tester.pumpWidget(wrapLight(const QiyamLaylScreen()));
    await tester.pump();
    final qiyamAppBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(qiyamAppBar.foregroundColor, Colors.white);

    await tester.pumpWidget(wrapLight(const RuqyahScreen()));
    await tester.pump();
    expect(find.text('الرقية الشرعية المكتوبة'), findsOneWidget);

    await tester.pumpWidget(wrapLight(const DuaaSafarScreen()));
    await tester.pump();
    expect(find.text('دعاء السفر'), findsOneWidget);

    await tester.pumpWidget(wrapLight(const GuidedTasbeehScreen()));
    await tester.pump();
    expect(find.text('حلقة ذكر'), findsOneWidget);

    await tester.pumpWidget(wrapLight(const NamesOfAllahScreen()));
    await tester.pump();
    expect(find.text('أسماء الله الحسنى الـ 99'), findsOneWidget);

    await tester.pumpWidget(wrapLight(const PrayerDetailsScreen(
      prayerName: 'الفجر',
    )));
    await tester.pump();
    expect(find.text('أذكار بعد الصلاة'), findsOneWidget);

    await tester.pumpWidget(wrapLight(const HappinessJarScreen()));
    await tester.pump();
    expect(find.text('برطمان السعادة 💛'), findsOneWidget);
    expect(find.text('اسحب رسالة سعادة جديدة ✨'), findsOneWidget);
    expect(find.textContaining('رسالة مبهجة'), findsNothing);
    expect(find.textContaining('إشعار يومي'), findsNothing);

    await tester.tap(find.text('اسحب رسالة سعادة جديدة ✨'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('تُفتح لك رسالة سعادة الآن...'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1050));
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('تُفتح لك رسالة سعادة الآن...'), findsNothing);
    expect(find.text('اسحب رسالة سعادة جديدة ✨'), findsOneWidget);

    await tester.pumpWidget(
      wrapLight(
        ChangeNotifierProvider(
          create: (_) => RadioViewModel(),
          child: const RadioScreen(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('راديو القرآن الكريم'), findsOneWidget);
    expect(find.text('بث مباشر على مدار الساعة'), findsOneWidget);

    await StorageService.init();
    final tasksVm = TasksViewModel();
    try {
      await tester.pumpWidget(
        wrapLight(
          Scaffold(
            body: QuickAccessSection(vm: tasksVm, isDark: false),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('القرآن الكريم'), findsOneWidget);
      expect(find.text('برطمان السعادة'), findsOneWidget);
      expect(find.text('التسبيح'), findsNothing);
    } finally {
      tasksVm.dispose();
    }
  });

  testWidgets(
      'Redesigned TasksScreen handles compact, standard, and tablet widths with large text scale without overflow',
      (WidgetTester tester) async {
    await StorageService.init();
    final themeProvider = ThemeProvider();
    final tasksVm = TasksViewModel();

    final originalOnError = FlutterError.onError;
    final recordedErrors = <FlutterErrorDetails>[];
    FlutterError.onError = (details) {
      recordedErrors.add(details);
    };

    try {
      Future<void> pumpViewport({
        required Size size,
        required double textScale,
        required Brightness brightness,
      }) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          ChangeNotifierProvider<TasksViewModel>.value(
            value: tasksVm,
            child: MaterialApp(
              key: ValueKey('$size-$textScale-$brightness'),
              locale: const Locale('ar'),
              supportedLocales: const [Locale('ar')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: ThemeData(
                useMaterial3: true,
                brightness: brightness,
                scaffoldBackgroundColor: brightness == Brightness.dark
                    ? const Color(0xFF0B131E)
                    : const Color(0xFFF6F7FB),
              ),
              builder: (context, child) {
                final mq = MediaQuery.of(context);
                return MediaQuery(
                  data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
                  child: child ?? const SizedBox.shrink(),
                );
              },
              home: TasksScreen(themeProvider: themeProvider),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(recordedErrors, isEmpty,
            reason: recordedErrors.map((e) => e.exceptionAsString()).join('\n'));
      }

      // 1. Compact phone + large text scale (1.3x) in Light Mode
      await pumpViewport(
        size: const Size(320, 720),
        textScale: 1.3,
        brightness: Brightness.light,
      );
      expect(find.text('مواقيت الصلاة'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('القرآن الكريم'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('القرآن الكريم'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('والمزيد من الخدمات والخصائص...'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('والمزيد من الخدمات والخصائص...'), findsOneWidget);
      expect(recordedErrors, isEmpty,
          reason: recordedErrors.map((e) => e.exceptionAsString()).join('\n'));

      // 2. Standard phone in Dark Mode
      await pumpViewport(
        size: const Size(390, 844),
        textScale: 1.0,
        brightness: Brightness.dark,
      );
      expect(find.text('مواقيت الصلاة'), findsOneWidget);
      expect(recordedErrors, isEmpty,
          reason: recordedErrors.map((e) => e.exceptionAsString()).join('\n'));

      // 3. Tablet width + 1.16x text scale in Light Mode
      await pumpViewport(
        size: const Size(840, 1024),
        textScale: 1.16,
        brightness: Brightness.light,
      );
      expect(find.text('مواقيت الصلاة'), findsOneWidget);
      expect(recordedErrors, isEmpty,
          reason: recordedErrors.map((e) => e.exceptionAsString()).join('\n'));
    } finally {
      FlutterError.onError = originalOnError;
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tasksVm.dispose();
    }
  });

  testWidgets(
      'PrayersTimelineSection handles narrow, standard, and wide widths with large text scale without overflow',
      (WidgetTester tester) async {
    await StorageService.init();
    final tasksVm = _FakePrayersTasksViewModel();
    if (tasksVm.prayerTasks.isNotEmpty) {
      tasksVm.prayerTasks.first.isCompleted = true;
    }

    final originalOnError = FlutterError.onError;
    final recordedErrors = <FlutterErrorDetails>[];
    FlutterError.onError = (details) {
      recordedErrors.add(details);
    };

    try {
      for (final spec in [
        (width: 320.0, scale: 1.35, dark: false),
        (width: 390.0, scale: 1.16, dark: true),
        (width: 720.0, scale: 1.15, dark: false),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('prayers-${spec.width}-${spec.scale}-${spec.dark}'),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: ThemeData(
              useMaterial3: true,
              brightness: spec.dark ? Brightness.dark : Brightness.light,
            ),
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(textScaler: TextScaler.linear(spec.scale)),
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: spec.width,
                    child: PrayersTimelineSection(
                      vm: tasksVm,
                      prayerTasks: tasksVm.prayerTasks,
                      isDark: spec.dark,
                      onOpenDetails: (_) {},
                      onToggleCompletion: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('الفجر'), findsOneWidget);
        expect(find.text('التالية'), findsOneWidget);
        expect(find.text('تمت'), findsOneWidget);
        expect(find.text('أتممتها'), findsWidgets);
      }
    } finally {
      FlutterError.onError = originalOnError;
      tasksVm.dispose();
    }
    expect(recordedErrors, isEmpty,
        reason: recordedErrors.map((e) => e.exceptionAsString()).join('\n'));
  });

  testWidgets(
      'MushafMarksGuideButton opens guide sheet across light/dark and responsive widths without overflow',
      (WidgetTester tester) async {
    final originalOnError = FlutterError.onError;
    final recordedErrors = <FlutterErrorDetails>[];
    FlutterError.onError = (details) {
      recordedErrors.add(details);
    };

    try {
      for (final spec in [
        (width: 320.0, scale: 1.2, dark: false),
        (width: 390.0, scale: 1.0, dark: true),
        (width: 720.0, scale: 1.15, dark: false),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('guide-${spec.width}-${spec.scale}-${spec.dark}'),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: ThemeData(
              useMaterial3: true,
              brightness: spec.dark ? Brightness.dark : Brightness.light,
            ),
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(textScaler: TextScaler.linear(spec.scale)),
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: spec.width,
                    child: Align(
                      alignment: Alignment.center,
                      child: MushafMarksGuideButton(isDark: spec.dark),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.byTooltip('دليل علامات المصحف'));
        await tester.pumpAndSettle();

        expect(find.text('دليل علامات المصحف'), findsOneWidget);
        expect(find.text('أولًا: علامات الوقف والوصل'), findsOneWidget);
        expect(find.text('الوقف اللازم'), findsOneWidget);
        expect(find.textContaining('يَسْمَعُونَ'), findsOneWidget);
        expect(find.text('متابعة القراءة'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('ثانيًا: علامات الضبط والرموز'),
          240,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('ثانيًا: علامات الضبط والرموز'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('التسهيل'),
          240,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('التسهيل'), findsOneWidget);

        await tester.tap(find.text('متابعة القراءة'));
        await tester.pumpAndSettle();
        expect(find.text('دليل علامات المصحف'), findsNothing);
      }
    } finally {
      FlutterError.onError = originalOnError;
    }
    expect(recordedErrors, isEmpty,
        reason: recordedErrors.map((e) => e.exceptionAsString()).join('\n'));
  });

  testWidgets(
      'QuranSurahReaderScreen, singleSurahOnly reader, and SurahKahfScreen toggle MushafMarksGuideButton with header',
      (WidgetTester tester) async {
    await StorageService.init();
    final themeProvider = ThemeProvider();
    addTearDown(themeProvider.dispose);
    final surahKahfMeta = QuranData.surahs.firstWhere((s) => s.number == 18);
    final surahMulkMeta = QuranData.surahs.firstWhere((s) => s.number == 67);

    Widget wrapReader(Widget screen) {
      return ChangeNotifierProvider<ThemeProvider>.value(
        value: themeProvider,
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: screen,
        ),
      );
    }

    for (final screen in <Widget>[
      QuranSurahReaderScreen(surah: surahKahfMeta, initialPage: 293),
      QuranSurahReaderScreen(
        surah: surahMulkMeta,
        initialPage: 562,
        singleSurahOnly: true,
      ),
      const SurahKahfScreen(),
    ]) {
      await tester.pumpWidget(wrapReader(screen));
      await tester.pump();

      expect(find.byTooltip('دليل علامات المصحف'), findsNothing);

      await tester.tapAt(const Offset(200, 300));
      await tester.pump();

      expect(find.byTooltip('دليل علامات المصحف'), findsOneWidget);

      await tester.tap(find.byTooltip('دليل علامات المصحف'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('دليل علامات المصحف'), findsOneWidget);

      await tester.tap(find.byTooltip('إغلاق'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('دليل علامات المصحف'), findsNothing);
      expect(find.byTooltip('دليل علامات المصحف'), findsOneWidget);

      await tester.tapAt(const Offset(200, 300));
      await tester.pump();
      expect(find.byTooltip('دليل علامات المصحف'), findsNothing);
    }
  });

  test(
      'KhatmahPlannerService computes 5-prayer slices, smart rebalance, streaks, archive, and reminder settings',
      () async {
    final start = DateTime(2026, 12, 1);
    final plan = KhatmahPlan(
      targetDays: 30,
      startPage: 1,
      startDateMillis: start.millisecondsSinceEpoch,
    );

    final slices = plan.getPrayerSlices(now: start);
    expect(slices.length, 5);
    expect(slices.first.key, 'fajr');
    expect(slices.first.startPage, 1);
    expect(slices.last.key, 'isha');
    expect(slices.last.endPage, 21);
    expect(
      slices.fold<int>(0, (sum, s) => sum + s.pageCount),
      21,
    );

    final preview = plan.previewRebalance(
      100,
      now: DateTime(2026, 12, 26),
    );
    expect(preview.remainingPages, 505);
    expect(preview.remainingDays, 5);
    expect(preview.shouldSuggestExtension, isTrue);
    expect(preview.extendDurationDays, greaterThan(5));

    await KhatmahPlannerService.savePlan(
      30,
      startPage: 1,
      startDateMillis: start.millisecondsSinceEpoch,
    );
    final rebalanced = await KhatmahPlannerService.rebalancePlan(
      100,
      extendDuration: true,
      now: DateTime(2026, 12, 26),
    );
    expect(rebalanced.startPage, 100);
    expect(rebalanced.targetDays, preview.extendDurationDays);

    await KhatmahPlannerService.recordPagesRead(10, now: DateTime(2026, 12, 4));
    await KhatmahPlannerService.recordPagesRead(12, now: DateTime(2026, 12, 5));
    await KhatmahPlannerService.recordPagesRead(8, now: DateTime(2026, 12, 6));
    final log = await KhatmahPlannerService.loadDailyLog(
      now: DateTime(2026, 12, 6),
    );
    expect(log.todayPages, 8);
    expect(log.currentStreak, 3);
    expect(log.last7Days(now: DateTime(2026, 12, 6)).length, 7);

    final history = await KhatmahPlannerService.completeKhatmah(
      startPage: 1,
      startDateMillis: start.millisecondsSinceEpoch,
      now: DateTime(2026, 12, 6),
    );
    expect(history.length, 1);
    expect(history.first.index, 1);
    expect(history.first.totalDays, 6);
    expect(await KhatmahPlannerService.loadPlan(), isNull);

    const reminder = KhatmahReminderSettings(
      enabled: true,
      hour: 21,
      minute: 15,
    );
    await KhatmahPlannerService.saveReminderSettings(reminder);
    final loadedReminder = await KhatmahPlannerService.loadReminderSettings();
    expect(loadedReminder.enabled, isTrue);
    expect(loadedReminder.hour, 21);
    expect(loadedReminder.minute, 15);
  });

  test(
      'KhatmahPlannerService isolates savedPage from lastReadPage and main Quran keys',
      () async {
    await KhatmahPlannerService.saveKhatmahPosition(5);
    await KhatmahPlannerService.saveKhatmahLastReadPage(9);

    final pos = await KhatmahPlannerService.loadKhatmahPosition();
    expect(pos.savedPage, 5);
    expect(pos.lastReadPage, 9);
    expect(pos.hasUncommittedBrowse, isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('quran_global_bookmark_page'), isNull);
    expect(prefs.getInt('last_read_page_number'), isNull);
  });

  testWidgets(
      'KhatmahScreen renders isolated page tracking, updates savedPage without touching main Quran, and opens archive/dua without overflow',
      (WidgetTester tester) async {
    await StorageService.init();
    await KhatmahPlannerService.savePlan(30, startPage: 1);
    await KhatmahPlannerService.saveKhatmahPosition(5, recordProgress: false);
    await KhatmahPlannerService.saveKhatmahLastReadPage(9);
    await KhatmahPlannerService.recordPagesRead(15);
    final tasksVm = TasksViewModel();
    addTearDown(tasksVm.dispose);

    final originalOnError = FlutterError.onError;
    final recordedErrors = <FlutterErrorDetails>[];
    FlutterError.onError = (details) {
      recordedErrors.add(details);
    };

    try {
      await tester.pumpWidget(
        ChangeNotifierProvider<TasksViewModel>.value(
          value: tasksVm,
          child: const MaterialApp(
            locale: Locale('ar'),
            supportedLocales: [Locale('ar')],
            localizationsDelegates: [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: KhatmahScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('متابع ومخطط الختمة'), findsOneWidget);
      expect(find.text('متابعة التصفح (ص ٩)'), findsOneWidget);
      expect(find.text('المحفوظ ص ٥'), findsOneWidget);
      expect(find.text('خطة الختمة الذكية'), findsOneWidget);
      expect(find.text('توزيع الورد بعد الصلوات الخمس'), findsOneWidget);

      await tester.tap(find.text('التحديث والأجزاء'));
      await tester.pumpAndSettle();

      expect(find.text('تحديث موضع الختمة بالصفحة'), findsOneWidget);
      expect(find.text('رقم الصفحة'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '293');
      await tester.pump();
      expect(find.textContaining('الكهف'), findsWidgets);

      await tester.ensureVisible(find.text('حفظ كموضع الختمة'));
      await tester.tap(find.text('حفظ كموضع الختمة'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final updatedPos = await KhatmahPlannerService.loadKhatmahPosition();
      expect(updatedPos.savedPage, 293);
      expect(updatedPos.lastReadPage, 293);
      expect(tasksVm.lastPage, 1);

      await tester.tap(find.text('النشاط والسجل'));
      await tester.pumpAndSettle();
      expect(find.text('الاستمرارية ونشاط الأسبوع'), findsOneWidget);

      await tester.tap(find.text('سجل الختمات'));
      await tester.pumpAndSettle();
      expect(find.text('سجل الختمات المكتملة'), findsOneWidget);

      await tester.tap(find.text('دعاء الختم').last);
      await tester.pumpAndSettle();
      expect(find.text('دعاء ختم القرآن الكريم'), findsOneWidget);

      await tester.tap(find.text('إغلاق'));
      await tester.pumpAndSettle();
      expect(find.text('دعاء ختم القرآن الكريم'), findsNothing);
    } finally {
      FlutterError.onError = originalOnError;
    }
    expect(recordedErrors, isEmpty,
        reason: recordedErrors.map((e) => e.exceptionAsString()).join('\n'));
  });

  testWidgets(
      'QuranSurahReaderScreen in khatmahMode shows Khatmah header and 1-tap page save button',
      (WidgetTester tester) async {
    await StorageService.init();
    final themeProvider = ThemeProvider();
    addTearDown(themeProvider.dispose);
    final surahKahfMeta = QuranData.surahs.firstWhere((s) => s.number == 18);

    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>.value(
        value: themeProvider,
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: QuranSurahReaderScreen(
            surah: surahKahfMeta,
            initialPage: 293,
            khatmahMode: true,
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tapAt(const Offset(200, 300));
    await tester.pump();

    expect(find.textContaining('وضع الختمة'), findsOneWidget);
    expect(find.text('حفظ هذه الصفحة لموضع الختمة (ص ٢٩٣)'), findsOneWidget);
  });

  testWidgets(
      'QuranSurahReaderScreen in khatmahMode displays daily target and celebration banner upon reaching today end page',
      (WidgetTester tester) async {
    await StorageService.init();
    await KhatmahPlannerService.savePlan(30, startPage: 1);
    await KhatmahPlannerService.saveKhatmahPosition(1, recordProgress: false);
    final themeProvider = ThemeProvider();
    final tasksVm = TasksViewModel();
    addTearDown(() {
      themeProvider.dispose();
      tasksVm.dispose();
    });
    final surahBaqarahMeta = QuranData.surahs.firstWhere((s) => s.number == 2);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
          ChangeNotifierProvider<TasksViewModel>.value(value: tasksVm),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: QuranSurahReaderScreen(
            surah: surahBaqarahMeta,
            initialPage: 21,
            khatmahMode: true,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(
      find.text('ما شاء الله! وصلت لنهاية ورد اليوم (ص ٢١)'),
      findsOneWidget,
    );
    expect(find.text('حفظ وإتمام ورد اليوم'), findsOneWidget);
    expect(find.text('مواصلة القراءة'), findsOneWidget);

    await tester.tapAt(const Offset(200, 120));
    await tester.pump();

    expect(find.textContaining('هدف اليوم: ص ٢١'), findsWidgets);
    expect(
      find.text('وصلت لهدف اليوم (ص ٢١) — احفظ لإتمام الورد'),
      findsOneWidget,
    );

    await tester.tap(find.text('حفظ وإتمام ورد اليوم'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final pos = await KhatmahPlannerService.loadKhatmahPosition();
    expect(pos.savedPage, 21);
    expect(find.text('ما شاء الله! وصلت لنهاية ورد اليوم (ص ٢١)'), findsNothing);
    expect(
      find.text('هذه هي صفحة الختمة المحفوظة (ص ٢١) ✓'),
      findsOneWidget,
    );
  });

  testWidgets(
      'PermissionsOnboardingScreen renders luxury Islamic layout across light/dark and responsive widths without overflow',
      (WidgetTester tester) async {
    final originalOnError = FlutterError.onError;
    final recordedErrors = <FlutterErrorDetails>[];
    FlutterError.onError = (details) {
      recordedErrors.add(details);
    };

    try {
      for (final spec in [
        (width: 320.0, scale: 1.2, dark: false),
        (width: 390.0, scale: 1.0, dark: true),
        (width: 720.0, scale: 1.15, dark: false),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('onb-${spec.width}-${spec.scale}-${spec.dark}'),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: ThemeData(
              useMaterial3: true,
              brightness: spec.dark ? Brightness.dark : Brightness.light,
            ),
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(textScaler: TextScaler.linear(spec.scale)),
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: SizedBox(
              width: spec.width,
              child: const PermissionsOnboardingScreen(),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('أهلاً بك في رفيق المسلم'), findsOneWidget);
        expect(find.text('ملاحظة هامة: اختر صوت الشيخ للأذان'), findsOneWidget);
        expect(find.text('الصلاحيات الأساسية'), findsOneWidget);
        expect(find.text('الإشعارات والتنبيهات'), findsOneWidget);
        expect(find.text('الموقع الجغرافي'), findsOneWidget);
        expect(find.text('تفعيل الصلاحيات الأساسية الآن'), findsOneWidget);
      }
    } finally {
      FlutterError.onError = originalOnError;
    }
    expect(recordedErrors, isEmpty,
        reason: recordedErrors.map((e) => e.exceptionAsString()).join('\n'));
  });

  testWidgets(
      'KhatmahScreen initial entry renders quick presets, guide card, bottom footer, and smart planner sheet without overflow',
      (WidgetTester tester) async {
    await StorageService.init();
    final tasksVm = TasksViewModel();
    addTearDown(tasksVm.dispose);

    final originalOnError = FlutterError.onError;
    final recordedErrors = <FlutterErrorDetails>[];
    FlutterError.onError = (details) {
      recordedErrors.add(details);
    };

    try {
      for (final spec in [
        (width: 320.0, scale: 1.2, dark: false),
        (width: 390.0, scale: 1.0, dark: true),
        (width: 720.0, scale: 1.1, dark: false),
      ]) {
        await tester.pumpWidget(
          ChangeNotifierProvider<TasksViewModel>.value(
            value: tasksVm,
            child: MaterialApp(
              key: ValueKey('khatmah-init-${spec.width}-${spec.dark}'),
              locale: const Locale('ar'),
              supportedLocales: const [Locale('ar')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: ThemeData(
                useMaterial3: true,
                brightness: spec.dark ? Brightness.dark : Brightness.light,
              ),
              builder: (context, child) {
                final mq = MediaQuery.of(context);
                return MediaQuery(
                  data: mq.copyWith(textScaler: TextScaler.linear(spec.scale)),
                  child: child ?? const SizedBox.shrink(),
                );
              },
              home: SizedBox(
                width: spec.width,
                child: const KhatmahScreen(),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('خطة الختمة الذكية'), findsOneWidget);
        expect(find.text('كيف تعمل متابعة الختمة؟'), findsOneWidget);
        expect(find.text('تخصيص خطة عبر المنظم الذكي'), findsOneWidget);
        expect(find.textContaining('وَرَتِّلِ الْقُرْآنَ تَرْتِيلًا'), findsOneWidget);
      }

      await tester.ensureVisible(find.text('تخصيص خطة عبر المنظم الذكي'));
      await tester.tap(find.text('تخصيص خطة عبر المنظم الذكي'));
      await tester.pumpAndSettle();

      expect(find.text('المنظم الذكي للختمة'), findsOneWidget);
      expect(find.text('اختر باقة الختمة المناسبة'), findsOneWidget);
      expect(find.text('معاينة خطتك اليومية وتوزيع الصلوات'), findsOneWidget);
      expect(find.textContaining('الختم المتوقع:'), findsOneWidget);

      await tester.tap(find.text('١٥ يوماً'));
      await tester.pump();
      expect(find.text('٤١ صفحة'), findsOneWidget);

      await tester.tap(find.text('اعتماد خطة الختمة الذكية'));
      await tester.pumpAndSettle();

      final savedPlan = await KhatmahPlannerService.loadPlan();
      expect(savedPlan, isNotNull);
      expect(savedPlan!.targetDays, 15);
    } finally {
      FlutterError.onError = originalOnError;
    }
    expect(recordedErrors, isEmpty,
        reason: recordedErrors.map((e) => e.exceptionAsString()).join('\n'));
  });

  testWidgets(
      'MushafPagedReader marks scroll activity during swipes so heavy prefetch waits for idle',
      (WidgetTester tester) async {
    await StorageService.init();
    final controller = PageController(initialPage: 9);
    final pageNotifier = ValueNotifier<int>(10);
    addTearDown(() {
      controller.dispose();
      pageNotifier.dispose();
    });
    final changedPages = <int>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MushafPagedReader(
            controller: controller,
            isDark: false,
            accentColor: Colors.teal,
            loadingSourceName: 'المصحف',
            bookmarkedPage: null,
            onToggleControls: () {},
            onPageChanged: (_, page, __) => changedPages.add(page),
            highlightedVerseKeyBuilder: (_, __) => null,
            toastPageNotifier: pageNotifier,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(QcfMushafRepository.isScrollActive, isFalse);

    final gesture = await tester.startGesture(const Offset(200, 300));
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    expect(QcfMushafRepository.isScrollActive, isTrue);

    await gesture.moveBy(const Offset(-260, 0));
    await gesture.up();
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(QcfMushafRepository.isScrollActive, isFalse);
    expect(changedPages, isNotEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MushafPagedReader stays stable during rapid consecutive page flips',
      (WidgetTester tester) async {
    await StorageService.init();
    final controller = PageController(initialPage: 300);
    final pageNotifier = ValueNotifier<int>(301);
    addTearDown(() {
      controller.dispose();
      pageNotifier.dispose();
    });
    final changedPages = <int>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MushafPagedReader(
            controller: controller,
            isDark: false,
            accentColor: Colors.teal,
            loadingSourceName: 'المصحف',
            bookmarkedPage: null,
            onToggleControls: () {},
            onPageChanged: (_, page, __) => changedPages.add(page),
            highlightedVerseKeyBuilder: (_, __) => null,
            toastPageNotifier: pageNotifier,
          ),
        ),
      ),
    );
    await tester.pump();

    for (int i = 0; i < 5; i++) {
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1500);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump(const Duration(milliseconds: 60));
    }
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(changedPages.length, greaterThanOrEqualTo(3));
    expect(QcfMushafRepository.isScrollActive, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'AthkarDetailsScreen switches smoothly between Morning and Evening via header pill and hides pill for Sleep Athkar',
      (WidgetTester tester) async {
    await StorageService.init();
    final themeProvider = ThemeProvider();
    final tasksVm = TasksViewModel();
    final athkarVm = AthkarViewModel();
    addTearDown(() {
      themeProvider.dispose();
      tasksVm.dispose();
      athkarVm.dispose();
    });

    final originalOnError = FlutterError.onError;
    final recordedErrors = <FlutterErrorDetails>[];
    FlutterError.onError = (details) {
      recordedErrors.add(details);
    };

    try {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
            ChangeNotifierProvider<TasksViewModel>.value(value: tasksVm),
            ChangeNotifierProvider<AthkarViewModel>.value(value: athkarVm),
          ],
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(textScaler: const TextScaler.linear(1.15)),
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: const SizedBox(
              width: 320,
              child: AthkarDetailsScreen(
                title: kAthkarMorning,
                isMorning: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text(kAthkarMorning), findsWidgets);
      expect(find.text(kAthkarEvening), findsOneWidget);
      expect(find.byIcon(Icons.swap_horiz_rounded), findsOneWidget);

      await tester.tap(find.text(kAthkarEvening));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text(kAthkarEvening), findsWidgets);
      expect(find.text(kAthkarMorning), findsOneWidget);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
            ChangeNotifierProvider<TasksViewModel>.value(value: tasksVm),
            ChangeNotifierProvider<AthkarViewModel>.value(value: athkarVm),
          ],
          child: const MaterialApp(
            locale: Locale('ar'),
            supportedLocales: [Locale('ar')],
            localizationsDelegates: [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: AthkarDetailsScreen(
              title: kAthkarSleep,
              isMorning: false,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byIcon(Icons.swap_horiz_rounded), findsNothing);
    } finally {
      FlutterError.onError = originalOnError;
    }
    expect(recordedErrors, isEmpty,
        reason: recordedErrors.map((e) => e.exceptionAsString()).join('\n'));
  });

  test(
      'TasksViewModel syncs Khatmah/Quran/Athkar widget payloads and reconciles offline widget Tasbeeh delta',
      () async {
    await StorageService.init();
    await KhatmahPlannerService.savePlan(30, startPage: 1);
    await KhatmahPlannerService.saveKhatmahPosition(45, recordProgress: false);

    final savedWidgetData = <String, dynamic>{};
    final updatedWidgets = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    messenger.setMockMethodCallHandler(
      const MethodChannel('home_widget'),
      (call) async {
        if (call.method == 'saveWidgetData') {
          final args = Map<String, dynamic>.from(call.arguments as Map);
          savedWidgetData[args['id'] as String] = args['data'];
          return true;
        }
        if (call.method == 'updateWidget') {
          final args = Map<String, dynamic>.from(call.arguments as Map);
          updatedWidgets.add(
            (args['android'] ?? args['name'] ?? '').toString(),
          );
          return true;
        }
        return null;
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('religious_tasks_app/native_adhan'),
      (call) async {
        if (call.method == 'consumeWidgetTasbeehDelta') {
          return <String, dynamic>{'delta': 5, 'todayCount': 5};
        }
        return null;
      },
    );

    addTearDown(() {
      messenger.setMockMethodCallHandler(
          const MethodChannel('home_widget'), null);
      messenger.setMockMethodCallHandler(
          const MethodChannel('religious_tasks_app/native_adhan'), null);
    });

    final vm = _FakePrayersTasksViewModel();
    addTearDown(vm.dispose);

    await vm.syncWidgetTasbeehDelta();
    expect(vm.totalDhikrCount, 5);

    await vm.syncHomeWidgetsNow();

    expect(savedWidgetData['fajr_ts'], isA<int>());
    expect(savedWidgetData['dhuhr_ts'], isA<int>());
    expect(savedWidgetData['asr_ts'], isA<int>());
    expect(savedWidgetData['maghrib_ts'], isA<int>());
    expect(savedWidgetData['isha_ts'], isA<int>());
    expect(savedWidgetData['tasks_date_key'], isNotEmpty);
    expect(savedWidgetData['app_total_dhikr'], 5);
    expect(savedWidgetData['quran_is_khatmah'], isTrue);
    expect(savedWidgetData['quran_page'], 45);
    expect(savedWidgetData['quran_khatmah_goal_page'], 21);
    expect(
      updatedWidgets,
      containsAll([
        'PrayerWidgetProvider',
        'DhikrWidgetProvider',
        'VerseWidgetProvider',
        'QuranWidgetProvider',
      ]),
    );
  });

  testWidgets(
      'TasksScreen displays Moazzen selection banner when default system sound is active and hides it on dismiss',
      (WidgetTester tester) async {
    await StorageService.init();
    final themeProvider = ThemeProvider();
    final tasksVm = TasksViewModel();
    addTearDown(() {
      themeProvider.dispose();
      tasksVm.dispose();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
          ChangeNotifierProvider<TasksViewModel>.value(value: tasksVm),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: TasksScreen(themeProvider: themeProvider),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('اختر صوت الشيخ لوقت الأذان'), findsOneWidget);
    expect(find.text('الانتقال للإعدادات واختيار الشيخ'), findsOneWidget);

    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('اختر صوت الشيخ لوقت الأذان'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('moazzen_setup_banner_dismissed'), isTrue);
  });

  testWidgets(
      'SettingsScreen highlights and scrolls to Moazzen picker section when highlightMoazzen is true',
      (WidgetTester tester) async {
    await StorageService.init();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/package_info'),
      (call) async => <String, dynamic>{
        'appName': 'رفيق المسلم',
        'packageName': 'com.jimmy.religiousapp',
        'version': '3.10.0',
        'buildNumber': '53',
      },
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/package_info'),
        null,
      );
    });

    final themeProvider = ThemeProvider();
    final tasksVm = TasksViewModel();
    addTearDown(() {
      themeProvider.dispose();
      tasksVm.dispose();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
          ChangeNotifierProvider<TasksViewModel>.value(value: tasksVm),
        ],
        child: const MaterialApp(
          locale: Locale('ar'),
          supportedLocales: [Locale('ar')],
          localizationsDelegates: [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: SettingsScreen(highlightMoazzen: true),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('صوت الشيخ لوقت الأذان'), findsOneWidget);
    expect(find.text('اختر من هنا ✨'), findsOneWidget);

    await tester.tap(find.text('اختيار صوت الشيخ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('اختر صوت الشيخ لوقت الأذان'), findsOneWidget);
    expect(find.text('اختر من هنا ✨'), findsNothing);
  });

  test('AppUpdateService snoozes for current day and re-shows next day', () async {
    final prefs = await SharedPreferences.getInstance();
    final day1 = DateTime(2026, 12, 7, 10, 0);
    final day1Later = DateTime(2026, 12, 7, 23, 55);
    final day2 = DateTime(2026, 12, 8, 0, 5);

    expect(AppUpdateService.shouldShowUpdateDialog(prefs, now: day1), isTrue);

    await AppUpdateService.snoozeUntilTomorrow(prefs, now: day1);
    expect(
      AppUpdateService.shouldShowUpdateDialog(prefs, now: day1Later),
      isFalse,
    );
    expect(AppUpdateService.shouldShowUpdateDialog(prefs, now: day2), isTrue);

    await AppUpdateService.clearSnooze(prefs);
    expect(
      prefs.getString(AppUpdateService.snoozedDateKey),
      isNull,
    );
  });

  testWidgets('AppUpdateNoticeDialog renders cleanly without update button and snoozes only when checked', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final prefs = await SharedPreferences.getInstance();
    final themeProvider = ThemeProvider();
    addTearDown(themeProvider.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<ThemeProvider>.value(
        value: themeProvider,
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) {
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.15),
              ),
              child: child!,
            );
          },
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    showAppUpdateNoticeDialog(
                      ctx,
                      updateInfo: {
                        'version': '3.11.0',
                        'buildNumber': 54,
                        'releaseNotes': 'تحسينات في الأداء والودجت',
                      },
                      prefs: prefs,
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('يتوفر إصدار جديد من رفيق المسلم'), findsOneWidget);
    expect(find.text('الإصدار ٣.١١.٠'), findsOneWidget);
    expect(find.text('عدم الإظهار مرة أخرى اليوم'), findsOneWidget);
    expect(find.text('حسناً، فهمت'), findsOneWidget);
    expect(find.textContaining('تحديث الآن'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('حسناً، فهمت'));
    await tester.pumpAndSettle();
    expect(AppUpdateService.shouldShowUpdateDialog(prefs), isTrue);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('عدم الإظهار مرة أخرى اليوم'));
    await tester.pump();
    await tester.tap(find.text('حسناً، فهمت'));
    await tester.pumpAndSettle();

    expect(AppUpdateService.shouldShowUpdateDialog(prefs), isFalse);
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    expect(
      AppUpdateService.shouldShowUpdateDialog(prefs, now: tomorrow),
      isTrue,
    );
  });
}

class _FakePrayersTasksViewModel extends TasksViewModel {
  final PrayerTimes _fakePrayerTimes = PrayerTimes.today(
    Coordinates(30.0444, 31.2357),
    CalculationMethod.egyptian.getParameters(),
  );

  @override
  PrayerTimes? get prayerTimes => _fakePrayerTimes;

  @override
  String get nextPrayerName => 'العصر';
}
