import 'dart:async';

import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/athkar/screens/athkar_details_screen.dart';
import 'package:religious_tasks_app/features/athkar/screens/friday_sunan_screen.dart';
import 'package:religious_tasks_app/features/athkar/screens/full_athkar_audio_screen.dart';
import 'package:religious_tasks_app/features/athkar/screens/surah_kahf_screen.dart';
import 'package:religious_tasks_app/features/community/screens/community_posts_screen.dart';
import 'package:religious_tasks_app/features/garden/screens/dhikr_garden_screen.dart';
import 'package:religious_tasks_app/features/garden/screens/garden_contest_screen.dart';
import 'package:religious_tasks_app/features/happiness_jar/screens/happiness_jar_screen.dart';
import 'package:religious_tasks_app/features/qibla/screens/qibla_screen.dart';
import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/data/quran_page_mapping.dart';
import 'package:religious_tasks_app/features/quran/screens/quran_index_screen.dart';
import 'package:religious_tasks_app/features/quran/screens/quran_surah_reader_screen.dart';
import 'package:religious_tasks_app/features/radio/screens/radio_screen.dart';
import 'package:religious_tasks_app/features/settings/screens/settings_screen.dart';
import 'package:religious_tasks_app/features/statistics/screens/statistics_screen.dart';
import 'package:religious_tasks_app/features/support/screens/support_screen.dart';
import 'package:religious_tasks_app/features/tasbeeh/screens/custom_tasbeeh_screen.dart';
import 'package:religious_tasks_app/features/tasks/providers/tasks_view_model.dart';
import 'package:religious_tasks_app/features/videos/screens/islamic_videos_screen.dart';
import 'package:religious_tasks_app/shared/widgets/app_refresh_indicator.dart';

import '../models/app_inbox_notification.dart';
import '../providers/notifications_center_view_model.dart';
import 'community_edit_request_sheet.dart';

Future<void> showNotificationsInboxSheet(
  BuildContext context, {
  void Function(int tabIndex)? onSwitchTab,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _NotificationsInboxSheet(onSwitchTab: onSwitchTab),
  );
}

Future<bool> openAppInboxRouteTarget(
  BuildContext context, {
  required String target,
  void Function(int tabIndex)? onSwitchTab,
  bool popCurrentRoute = false,
}) async {
  if (target.isEmpty || target == 'none') return false;

  final rootNav = Navigator.of(context);
  final tasksVm = Provider.of<TasksViewModel>(context, listen: false);
  final coords =
      tasksVm.prayerTimes?.coordinates ?? Coordinates(21.4225, 39.8262);

  if (popCurrentRoute) {
    rootNav.pop();
  }

  if (target == 'community' && onSwitchTab != null) {
    onSwitchTab(3);
    return true;
  }
  if (target == 'videos' && onSwitchTab != null) {
    onSwitchTab(5);
    return true;
  }
  if (target == 'services' && onSwitchTab != null) {
    onSwitchTab(2);
    return true;
  }
  if (target == 'dhikr_garden' && onSwitchTab != null) {
    onSwitchTab(4);
    return true;
  }

  final Widget? destination = switch (target) {
    'friday_sunan' => const FridaySunanScreen(),
    'surah_kahf' => const SurahKahfScreen(),
    'surah_mulk' => QuranSurahReaderScreen(
        surah: QuranData.surahs.firstWhere(
          (s) => s.number == 67,
          orElse: () => QuranData.surahs.first,
        ),
        initialPage: QuranPageMapping.surahStartPage[67] ?? 562,
        singleSurahOnly: true,
      ),
    'quran' => const QuranIndexScreen(openLastReadOnStart: true),
    'tasbeeh' => const CustomTasbeehScreen(),
    'community' => const CommunityPostsScreen(),
    'adhkar_morning' => const AthkarDetailsScreen(
        title: 'أذكار الصباح',
        isMorning: true,
      ),
    'adhkar_evening' => const AthkarDetailsScreen(
        title: 'أذكار المساء',
        isMorning: false,
      ),
    'athkar_auto_morning' => const FullAthkarAudioScreen(isMorning: true),
    'athkar_auto_evening' => const FullAthkarAudioScreen(isMorning: false),
    'radio' => const RadioScreen(),
    'happiness_jar' => const HappinessJarScreen(),
    'dhikr_garden' => const DhikrGardenScreen(),
    'garden_contest' => const GardenContestScreen(),
    'videos' => const IslamicVideosScreen(),
    'qibla' => QiblaScreen(coordinates: coords),
    'statistics' => StatisticsScreen(
        morningStreak: tasksVm.morningStreak,
        eveningStreak: tasksVm.eveningStreak,
        sleepStreak: tasksVm.sleepStreak,
      ),
    'settings' => const SettingsScreen(),
    'settings_account' => const SettingsScreen(initialTabIndex: 3),
    'support' => const SupportScreen(),
    _ => null,
  };

  if (destination != null) {
    unawaited(
      rootNav.push(
        MaterialPageRoute(
          settings: RouteSettings(name: '/$target'),
          builder: (_) => destination,
        ),
      ),
    );
    return true;
  }
  return false;
}

class _NotificationsInboxSheet extends StatefulWidget {
  final void Function(int tabIndex)? onSwitchTab;

  const _NotificationsInboxSheet({this.onSwitchTab});

  @override
  State<_NotificationsInboxSheet> createState() =>
      _NotificationsInboxSheetState();
}

class _NotificationsInboxSheetState extends State<_NotificationsInboxSheet> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);
  static const Color _emerald = Color(0xFF10B981);

  NotificationsCenterViewModel? _notifVm;

  @override
  void initState() {
    super.initState();
    _notifVm = Provider.of<NotificationsCenterViewModel>(context, listen: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final prayerTimes =
          Provider.of<TasksViewModel>(context, listen: false).prayerTimes;
      final notifVm = _notifVm ??
          Provider.of<NotificationsCenterViewModel>(context, listen: false);
      notifVm.setInboxVisible(true);
      unawaited(
        notifVm.refreshNotifications(prayerTimes: prayerTimes, force: true),
      );
    });
  }

  @override
  void dispose() {
    _notifVm?.setInboxVisible(false);
    super.dispose();
  }

  String _formatRelativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) {
      return 'منذ ${QuranTextFormatter.toArabicDigits(diff.inMinutes.toString())} د';
    }
    if (diff.inHours < 24) {
      return 'منذ ${QuranTextFormatter.toArabicDigits(diff.inHours.toString())} س';
    }
    if (diff.inDays < 30) {
      return 'منذ ${QuranTextFormatter.toArabicDigits(diff.inDays.toString())} ي';
    }
    final d = QuranTextFormatter.toArabicDigits(dt.day.toString());
    final m = QuranTextFormatter.toArabicDigits(dt.month.toString());
    return '$d/$m';
  }

  Future<void> _handleNotificationTap(
    BuildContext context,
    AppInboxNotification item,
    NotificationsCenterViewModel vm,
  ) async {
    HapticFeedback.selectionClick();
    await vm.markAsRead(item.id);
    unawaited(vm.recordNotificationClicked(item));
    if (!context.mounted) return;

    if (item.actionType == AppNotificationActionType.communityEdit ||
        item.kind == AppNotificationKind.communityEditRequest) {
      await showCommunityEditRequestSheet(context, notification: item);
      return;
    }

    if (item.actionType == AppNotificationActionType.openRoute &&
        (item.actionTarget ?? '').isNotEmpty) {
      await openAppInboxRouteTarget(
        context,
        target: item.actionTarget!,
        onSwitchTab: widget.onSwitchTab,
        popCurrentRoute: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenHeight = MediaQuery.of(context).size.height;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        constraints: BoxConstraints(
          minHeight: screenHeight * 0.42,
          maxHeight: screenHeight * 0.84,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: context.appBgGradient,
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border(
            top: BorderSide(
              color: _gold.withValues(alpha: 0.65),
              width: 1.5,
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Consumer<NotificationsCenterViewModel>(
            builder: (context, vm, _) {
              final items = vm.notifications;

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 44,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: _gold.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _gold.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Icon(
                            Icons.notifications_active_rounded,
                            color: isDark ? _goldLight : const Color(0xFF92400E),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'الإشعارات والتنبيهات',
                                style: GoogleFonts.cairo(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                              Text(
                                vm.unreadCount > 0
                                    ? 'لديك ${QuranTextFormatter.toArabicDigits(vm.unreadCount.toString())} إشعارات جديدة'
                                    : 'أنت مطّلع على جميع التنبيهات',
                                style: GoogleFonts.cairo(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.white60
                                      : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (items.isNotEmpty && vm.unreadCount > 0)
                          TextButton(
                            onPressed: vm.markAllAsRead,
                            child: Text(
                              'تحديد الكل كمقروء',
                              style: GoogleFonts.cairo(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _emerald,
                              ),
                            ),
                          ),
                        IconButton(
                          icon: Icon(
                            Icons.close_rounded,
                            color:
                                isDark ? Colors.white60 : Colors.grey.shade600,
                          ),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: _gold.withValues(alpha: 0.25),
                  ),
                  if (vm.isLoading && items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: CircularProgressIndicator(color: _gold),
                      ),
                    )
                  else if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 46,
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.notifications_none_rounded,
                            size: 46,
                            color: _gold.withValues(alpha: 0.6),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'لا توجد إشعارات حالياً',
                            style: GoogleFonts.cairo(
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white70
                                  : const Color(0xFF334155),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'ستظهر هنا التنبيهات العامة وتذكيرات المناسبات وطلبات تعديل خواطر الخير.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.cairo(
                              fontSize: 11.5,
                              color: isDark
                                  ? Colors.white54
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Flexible(
                      child: AppRefreshIndicator(
                        onRefresh: vm.refreshNotifications,
                        color: _gold,
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                          physics: kAppPullToRefreshPhysics,
                          itemCount: items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            return _buildNotificationCard(
                              context,
                              item,
                              vm,
                              isDark,
                            );
                          },
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationCard(
    BuildContext context,
    AppInboxNotification item,
    NotificationsCenterViewModel vm,
    bool isDark,
  ) {
    final isUnread = !vm.isRead(item.id) || item.hasPendingEditDecision;
    final isEditReq = item.kind == AppNotificationKind.communityEditRequest;
    final isInteractive =
        item.actionType == AppNotificationActionType.openRoute &&
            (item.actionTarget ?? '').isNotEmpty;

    final badgeColor = isEditReq
        ? Colors.amber.shade700
        : (isInteractive ? _emerald : _gold);
    final badgeText = isEditReq
        ? (item.responseStatus == CommunityEditResponseStatus.pending
            ? 'طلب تعديل ✏️'
            : item.responseStatus == CommunityEditResponseStatus.accepted
                ? 'تم إرسال التعديل ✓'
                : 'تم إلغاء الخاطرة')
        : (item.isLocalSmart
            ? (item.actionTarget == 'adhkar_morning'
                ? 'أذكار الصباح ☀️'
                : item.actionTarget == 'adhkar_evening'
                    ? 'أذكار المساء 🌆'
                    : item.actionTarget == 'surah_mulk'
                        ? 'وقت النوم 🌙'
                        : 'سنة الجمعة 🕌')
            : (isInteractive ? 'إشعار تفاعلي ⚡' : 'إشعار عام 📢'));

    final iconData = isEditReq
        ? Icons.edit_note_rounded
        : (isInteractive
            ? Icons.touch_app_rounded
            : Icons.campaign_rounded);

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _handleNotificationTap(context, item, vm),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: context.appCardGradient,
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isUnread
                ? _gold.withValues(alpha: 0.85)
                : _gold.withValues(alpha: isDark ? 0.25 : 0.35),
            width: isUnread ? 1.4 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: (isUnread ? _gold : Colors.black)
                  .withValues(alpha: isDark ? 0.14 : 0.06),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: isDark ? 0.2 : 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: badgeColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Icon(
                    iconData,
                    size: 20,
                    color: isDark ? _goldLight : badgeColor,
                  ),
                ),
                if (isUnread)
                  Positioned(
                    top: -3,
                    right: -3,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: Colors.redAccent,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color:
                              isDark ? const Color(0xFF0A1916) : Colors.white,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          badgeText,
                          style: GoogleFonts.cairo(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: isDark ? _goldLight : badgeColor,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        _formatRelativeTime(item.createdAt),
                        style: GoogleFonts.cairo(
                          fontSize: 10.5,
                          color: isDark
                              ? Colors.white54
                              : const Color(0xFF64748B),
                        ),
                      ),
                      if (!item.hasPendingEditDecision) ...[
                        const SizedBox(width: 4),
                        InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            vm.dismissNotification(item.id);
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: isDark
                                  ? Colors.white54
                                  : const Color(0xFF94A3B8),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.title,
                    style: GoogleFonts.cairo(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.body,
                    style: GoogleFonts.cairo(
                      fontSize: 12,
                      height: 1.5,
                      color:
                          isDark ? Colors.white70 : const Color(0xFF475569),
                    ),
                  ),
                  if (isEditReq || isInteractive) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          isEditReq
                              ? Icons.open_in_new_rounded
                              : Icons.arrow_back_rounded,
                          size: 14,
                          color: _emerald,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          item.actionLabel ??
                              (isEditReq
                                  ? 'اضغط لعرض التعديل والرد'
                                  : 'اضغط للانتقال'),
                          style: GoogleFonts.cairo(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: _emerald,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
