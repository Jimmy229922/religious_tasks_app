import 'dart:async';

import 'package:flutter/material.dart';
import 'package:religious_tasks_app/core/services/backup_service.dart';
import 'package:religious_tasks_app/core/services/storage_service.dart';
import 'package:religious_tasks_app/features/garden/services/dhikr_garden_service.dart';
import 'package:religious_tasks_app/shared/services/notifications/app_notification_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/community_post.dart';
import '../models/community_quota.dart';
import '../services/community_service.dart';
import '../services/referral_verification_service.dart';

class CommunityViewModel extends ChangeNotifier {
  static const String _seenPostIdsKey = 'community_seen_post_ids_v1';
  static const int _maxStoredSeenIds = 250;
  static const int _feedPageSize = 12;

  final CommunityService _service = CommunityService();

  List<CommunityPost> _feedPosts = [];
  List<CommunityPost> _myPosts = [];
  CommunityQuota? _quota;
  CommunityImpact? _myImpact;
  CommunityPostCategory? _selectedCategory;
  bool _isLoadingFeed = false;
  List<String> _feedOrderIds = [];
  int _loadedRegularCount = 0;
  int _feedGeneration = 0;
  bool _isLoadingMoreFeed = false;
  bool _hasMoreFeed = true;
  bool _isLoadingMyPosts = false;
  bool _isLoadingImpact = false;
  bool _isSubmitting = false;
  bool _isLinkingAccount = false;
  String? _errorMessage;
  final Set<String> _likingPostIds = <String>{};
  final Set<String> _seenPostIds = <String>{};
  final Set<String> _watchedPendingIds = <String>{};
  final Set<String> _notifiedApprovedIds = <String>{};
  bool _hasSyncedMyPostsOnce = false;
  bool _realtimeSubscribed = false;
  bool _isTabVisible = false;
  StreamSubscription<AuthState>? _authSub;
  Timer? _deferredInitTimer;
  Timer? _realtimeDebounceTimer;
  Timer? _pendingPollTimer;
  int _deferredInitAttempts = 0;
  DateTime? _lastFeedFetchAt;
  Future<void>? _inFlightRefreshAll;
  bool _isDisposed = false;

  List<CommunityPost>? _cachedFilteredFeed;
  CommunityPostCategory? _cachedFilteredCategory;

  List<CommunityPost> get feedPosts => _feedPosts;
  List<CommunityPost> get filteredFeedPosts {
    final category = _selectedCategory;
    if (category == null) return _feedPosts;
    if (_cachedFilteredFeed != null && _cachedFilteredCategory == category) {
      return _cachedFilteredFeed!;
    }
    final filtered =
        _feedPosts.where((post) => post.category == category).toList();
    _cachedFilteredCategory = category;
    _cachedFilteredFeed = filtered;
    return filtered;
  }

  void _invalidateFilteredFeedCache() {
    _cachedFilteredFeed = null;
    _cachedFilteredCategory = null;
  }

  List<CommunityPost> get myPosts => _myPosts;
  CommunityPostCategory? get selectedCategory => _selectedCategory;
  CommunityImpact? get myImpact => _myImpact;
  bool get isLoadingImpact => _isLoadingImpact;

  void setSelectedCategory(CommunityPostCategory? category) {
    if (_selectedCategory == category) return;
    _selectedCategory = category;
    notifyListeners();
  }

  String? get mostLikedPostId {
    for (final post in _feedPosts) {
      if (!post.isPinned) {
        return post.likesCount > 0 ? post.id : null;
      }
    }
    return null;
  }
  CommunityQuota? get quota => _quota;
  bool get isLoadingFeed => _isLoadingFeed;
  bool get isLoadingMoreFeed => _isLoadingMoreFeed;
  bool get hasMoreFeed => _hasMoreFeed;
  bool get isLoadingMyPosts => _isLoadingMyPosts;
  bool get isSubmitting => _isSubmitting;
  bool get isLinkingAccount => _isLinkingAccount;
  String? get errorMessage => _errorMessage;

  int get unreadCount {
    if (_isTabVisible || _feedPosts.isEmpty) return 0;
    int count = 0;
    for (final post in _feedPosts) {
      if (!post.isMine && !_seenPostIds.contains(post.id)) {
        count++;
      }
    }
    return count;
  }

  bool get isAuthenticated => _service.hasAuthenticatedSession;
  String? get currentUserEmail => _service.currentUserEmail;
  String? get displayName => _quota?.displayName;
  bool isLiking(String postId) => _likingPostIds.contains(postId);

  CommunityViewModel() {
    _loadSeenPostIds();
    _loadApprovalTracking();
    _listenAuth();
    Future<void>.microtask(refreshAll);
  }

  void _loadApprovalTracking() {
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    final watched = prefs.getStringList(CommunityService.watchedPendingIdsKey);
    if (watched != null) {
      _watchedPendingIds.addAll(watched.where((id) => id.isNotEmpty));
    }
    final notified =
        prefs.getStringList(CommunityService.notifiedApprovedIdsKey);
    if (notified != null) {
      _notifiedApprovedIds.addAll(notified.where((id) => id.isNotEmpty));
    }
  }

  Future<void> _persistApprovalTracking() async {
    if (!StorageService.isInitialized) return;
    final prefs = StorageService.instance.prefs;
    await prefs.setStringList(
      CommunityService.watchedPendingIdsKey,
      _watchedPendingIds.toList(growable: false),
    );
    final notifiedList = _notifiedApprovedIds.toList(growable: false);
    final trimmedNotified = notifiedList.length > _maxStoredSeenIds
        ? notifiedList.sublist(notifiedList.length - _maxStoredSeenIds)
        : notifiedList;
    await prefs.setStringList(
      CommunityService.notifiedApprovedIdsKey,
      trimmedNotified,
    );
  }

  Future<void> _reconcileMyPostApprovals(
    List<CommunityPost> previousMyPosts,
    List<CommunityPost> nextMyPosts,
  ) async {
    if (StorageService.isInitialized &&
        (_watchedPendingIds.isNotEmpty ||
            nextMyPosts.any((p) => p.status == CommunityPostStatus.pending))) {
      try {
        await StorageService.instance.prefs.reload();
        _loadApprovalTracking();
      } catch (_) {}
    }

    final prevStatuses = <String, CommunityPostStatus>{
      for (final post in previousMyPosts) post.id: post.status,
    };

    bool trackingChanged = false;
    final newlyApproved = <CommunityPost>[];

    for (final post in nextMyPosts) {
      if (post.status == CommunityPostStatus.pending) {
        if (_watchedPendingIds.add(post.id)) {
          trackingChanged = true;
        }
      } else if (post.status == CommunityPostStatus.approved) {
        final wasWatched = _watchedPendingIds.remove(post.id);
        final wasPendingInSession =
            prevStatuses[post.id] == CommunityPostStatus.pending;
        if (wasWatched) {
          trackingChanged = true;
        }

        final shouldNotify =
            (wasWatched || wasPendingInSession || _hasSyncedMyPostsOnce) &&
                !_notifiedApprovedIds.contains(post.id);
        if (shouldNotify) {
          _notifiedApprovedIds.add(post.id);
          trackingChanged = true;
          newlyApproved.add(post);
        } else if (!_hasSyncedMyPostsOnce &&
            _notifiedApprovedIds.add(post.id)) {
          trackingChanged = true;
        }
      } else {
        if (_watchedPendingIds.remove(post.id)) {
          trackingChanged = true;
        }
      }
    }

    _hasSyncedMyPostsOnce = true;

    if (trackingChanged) {
      await _persistApprovalTracking();
    }

    _syncPendingPollTimer();
    unawaited(AppNotificationService().cancelCommunityPendingCheckAlarm());

    for (final post in newlyApproved) {
      try {
        await AppNotificationService().showCommunityPostApprovedNotification(
          postId: post.id,
          contentSnippet: post.content,
        );
      } catch (e) {
        debugPrint('Community approval notification error: $e');
      }
    }
  }

  void _syncPendingPollTimer() {
    if (_isDisposed ||
        _watchedPendingIds.isEmpty ||
        !_service.isReady ||
        !isAuthenticated) {
      _pendingPollTimer?.cancel();
      _pendingPollTimer = null;
      return;
    }
    if (_pendingPollTimer != null) return;
    _pendingPollTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (_isDisposed || _watchedPendingIds.isEmpty || !_service.isReady) {
        _pendingPollTimer?.cancel();
        _pendingPollTimer = null;
        return;
      }
      if (!_isLoadingFeed && !_isLoadingMyPosts) {
        unawaited(refreshAll());
      }
    });
  }

  Future<void> markPostApprovalNotified(String postId) async {
    if (postId.isEmpty) return;
    final removedPending = _watchedPendingIds.remove(postId);
    final addedNotified = _notifiedApprovedIds.add(postId);
    if (removedPending || addedNotified) {
      await _persistApprovalTracking();
      _syncPendingPollTimer();
    }
  }

  void _ensureRealtimeSubscribed() {
    if (_realtimeSubscribed || !_service.isReady || _isDisposed) return;
    _service.subscribeToPostsChanges(_onRealtimePostPayload);
    _realtimeSubscribed = true;
  }

  void _onRealtimePostPayload(PostgresChangePayload payload) {
    if (_isDisposed) return;

    if (payload.eventType == PostgresChangeEvent.delete) {
      final deletedId = payload.oldRecord['id']?.toString() ?? '';
      if (deletedId.isEmpty) {
        _scheduleSilentRealtimeSync();
        return;
      }
      _removePostLocally(deletedId);
      return;
    }

    final record = payload.newRecord;
    final postId = record['id']?.toString() ?? '';
    if (postId.isEmpty) {
      _scheduleSilentRealtimeSync();
      return;
    }

    if (payload.eventType == PostgresChangeEvent.update) {
      final rawStatus = record['status']?.toString();
      final nextStatus = rawStatus == null
          ? null
          : switch (rawStatus) {
              'approved' => CommunityPostStatus.approved,
              'rejected' => CommunityPostStatus.rejected,
              'needs_edit' => CommunityPostStatus.needsEdit,
              _ => CommunityPostStatus.pending,
            };
      final rawCategory = record['category']?.toString();
      final nextCategory = rawCategory == null
          ? null
          : CommunityPostCategory.fromString(rawCategory);
      final nextLikes = (record['likes_count'] as num?)?.toInt();
      final nextContent = record['content']?.toString();
      final nextAuthorName = record['author_name']?.toString();
      final nextRejectionReason = record['rejection_reason']?.toString();
      final nextIsPinned =
          record.containsKey('is_pinned') ? record['is_pinned'] == true : null;
      final nextPinnedAt = record['pinned_at'] != null
          ? DateTime.tryParse(record['pinned_at'].toString())?.toLocal()
          : null;
      final nextApprovedAt = record['approved_at'] != null
          ? DateTime.tryParse(record['approved_at'].toString())?.toLocal()
          : null;
      final nextExpiresAt = record['expires_at'] != null
          ? DateTime.tryParse(record['expires_at'].toString())?.toLocal()
          : null;

      bool changed = false;
      bool needsSilentRefresh = false;

      final feedIdx = _feedPosts.indexWhere((p) => p.id == postId);
      if (nextStatus != null && nextStatus != CommunityPostStatus.approved) {
        if (feedIdx != -1) {
          _feedPosts = _feedPosts.where((p) => p.id != postId).toList();
          _feedOrderIds = _feedOrderIds.where((id) => id != postId).toList();
          _invalidateFilteredFeedCache();
          changed = true;
        }
      } else if (feedIdx != -1) {
        final existing = _feedPosts[feedIdx];
        final updated = existing.copyWith(
          authorName: nextAuthorName,
          content: nextContent,
          category: nextCategory,
          status: nextStatus,
          likesCount: _likingPostIds.contains(postId) ? null : nextLikes,
          rejectionReason: nextRejectionReason,
          isPinned: nextIsPinned,
          pinnedAt: nextPinnedAt,
          approvedAt: nextApprovedAt,
          expiresAt: nextExpiresAt,
        );
        if (updated.isExpired) {
          _feedPosts = _feedPosts.where((p) => p.id != postId).toList();
          _feedOrderIds = _feedOrderIds.where((id) => id != postId).toList();
        } else {
          _feedPosts[feedIdx] = updated;
        }
        _invalidateFilteredFeedCache();
        changed = true;
      } else if (nextStatus == CommunityPostStatus.approved) {
        needsSilentRefresh = true;
      }

      final myIdx = _myPosts.indexWhere((p) => p.id == postId);
      if (myIdx != -1) {
        final existing = _myPosts[myIdx];
        _myPosts[myIdx] = existing.copyWith(
          authorName: nextAuthorName,
          content: nextContent,
          category: nextCategory,
          status: nextStatus,
          likesCount: _likingPostIds.contains(postId) ? null : nextLikes,
          rejectionReason: nextRejectionReason,
          isPinned: nextIsPinned,
          pinnedAt: nextPinnedAt,
          approvedAt: nextApprovedAt,
          expiresAt: nextExpiresAt,
        );
        changed = true;
        if (existing.status != CommunityPostStatus.approved &&
            nextStatus == CommunityPostStatus.approved) {
          needsSilentRefresh = true;
        }
      } else if (record['author_id']?.toString() == _service.currentUserId &&
          isAuthenticated) {
        needsSilentRefresh = true;
      }

      if (changed) {
        notifyListeners();
      }
      if (needsSilentRefresh) {
        _scheduleSilentRealtimeSync();
      }
      return;
    }

    final rawStatus = record['status']?.toString();
    final isMine = record['author_id']?.toString() == _service.currentUserId;
    if (rawStatus == 'approved' || (isMine && isAuthenticated)) {
      _scheduleSilentRealtimeSync();
    }
  }

  void _removePostLocally(String postId) {
    final prevMyLen = _myPosts.length;
    final prevFeedLen = _feedPosts.length;
    final prevOrderLen = _feedOrderIds.length;
    _myPosts = _myPosts.where((p) => p.id != postId).toList();
    _feedPosts = _feedPosts.where((p) => p.id != postId).toList();
    _feedOrderIds = _feedOrderIds.where((id) => id != postId).toList();
    final removedWatched = _watchedPendingIds.remove(postId);
    final changed = _myPosts.length != prevMyLen ||
        _feedPosts.length != prevFeedLen ||
        _feedOrderIds.length != prevOrderLen;
    if (changed) {
      if (_feedPosts.length != prevFeedLen) {
        _invalidateFilteredFeedCache();
      }
      notifyListeners();
    }
    if (removedWatched) {
      unawaited(_persistApprovalTracking());
      _syncPendingPollTimer();
      if (_watchedPendingIds.isEmpty) {
        unawaited(AppNotificationService().cancelCommunityPendingCheckAlarm());
      }
    }
  }

  void _scheduleSilentRealtimeSync() {
    if (_isDisposed) return;
    _realtimeDebounceTimer?.cancel();
    _realtimeDebounceTimer = Timer(const Duration(milliseconds: 500), () {
      if (_isDisposed) return;
      unawaited(refreshAll(silent: true));
    });
  }

  void _loadSeenPostIds() {
    if (!StorageService.isInitialized) return;
    final saved =
        StorageService.instance.prefs.getStringList(_seenPostIdsKey);
    if (saved != null) {
      _seenPostIds.addAll(saved.where((id) => id.isNotEmpty));
    }
  }

  Future<void> _persistSeenPostIds() async {
    if (!StorageService.isInitialized) return;
    await StorageService.instance.prefs.setStringList(
      _seenPostIdsKey,
      _seenPostIds.toList(growable: false),
    );
  }

  void _markCurrentFeedSeenInternal() {
    bool changed = false;
    for (final post in _feedPosts) {
      if (_seenPostIds.add(post.id)) {
        changed = true;
      }
    }
    if (!changed) return;

    if (_seenPostIds.length > _maxStoredSeenIds) {
      final activeIds = _feedPosts.map((p) => p.id).toSet();
      final kept = <String>[
        for (final id in _seenPostIds)
          if (activeIds.contains(id)) id,
      ];
      if (kept.length < _maxStoredSeenIds) {
        final remaining = _seenPostIds
            .where((id) => !activeIds.contains(id))
            .toList(growable: false);
        final extraCount =
            (_maxStoredSeenIds - kept.length).clamp(0, remaining.length);
        kept.addAll(remaining.sublist(remaining.length - extraCount));
      }
      _seenPostIds
        ..clear()
        ..addAll(kept);
    }
    unawaited(_persistSeenPostIds());
  }

  void setTabVisible(bool visible) {
    if (_isTabVisible == visible) return;
    _isTabVisible = visible;
    if (visible) {
      _markCurrentFeedSeenInternal();
      unawaited(refreshFeedIfStale(minInterval: const Duration(seconds: 30)));
    }
    notifyListeners();
  }

  void markFeedAsSeen() {
    final prevCount = unreadCount;
    _markCurrentFeedSeenInternal();
    if (unreadCount != prevCount) {
      notifyListeners();
    }
  }

  void _scheduleDeferredInitRetry() {
    if (_isDisposed || _service.isReady) return;
    if (_deferredInitTimer != null || _deferredInitAttempts >= 15) return;
    _deferredInitAttempts++;
    _deferredInitTimer = Timer(const Duration(milliseconds: 350), () {
      _deferredInitTimer = null;
      if (_isDisposed) return;
      if (_service.isReady) {
        _listenAuth();
        unawaited(refreshAll());
      } else {
        _scheduleDeferredInitRetry();
      }
    });
  }

  Future<void> refreshFeedIfStale({
    Duration minInterval = const Duration(seconds: 60),
  }) async {
    if (_isDisposed || _isLoadingFeed) return;
    if (!_service.isReady) {
      _scheduleDeferredInitRetry();
      return;
    }
    if (_watchedPendingIds.isNotEmpty) {
      await refreshAll();
      return;
    }
    final last = _lastFeedFetchAt;
    if (last != null && DateTime.now().difference(last) < minInterval) {
      return;
    }
    await refreshAll();
  }

  void _listenAuth() {
    if (_authSub != null || !_service.isReady) return;
    _authSub = _service.authStateChanges.listen((data) {
      if (data.event == AuthChangeEvent.initialSession) return;
      unawaited(refreshAll());
    });
  }

  Future<void> refreshAll({bool reshuffle = false, bool silent = false}) async {
    if (!_service.isReady) {
      _scheduleDeferredInitRetry();
      return;
    }
    final inFlight = _inFlightRefreshAll;
    if (inFlight != null) {
      return inFlight;
    }
    Future<void> run() async {
      _listenAuth();
      _ensureRealtimeSubscribed();
      await Future.wait([
        loadFeed(reshuffle: reshuffle, silent: silent),
        if (isAuthenticated) loadMySpace(silent: silent),
        if (isAuthenticated)
          ReferralVerificationService.instance.fetchMyProfile(),
      ]);
      if (!isAuthenticated) {
        ReferralVerificationService.instance.clearCachedProfile();
        _myPosts = [];
        _quota = null;
        _hasSyncedMyPostsOnce = false;
        notifyListeners();
      }
    }

    final future = run();
    _inFlightRefreshAll = future;
    try {
      await future;
    } finally {
      if (identical(_inFlightRefreshAll, future)) {
        _inFlightRefreshAll = null;
      }
    }
  }

  Future<void> loadFeed({bool reshuffle = false, bool silent = false}) async {
    if (!_service.isReady) {
      _scheduleDeferredInitRetry();
      return;
    }
    if (!silent) {
      _isLoadingFeed = true;
      _errorMessage = null;
      notifyListeners();
    }

    try {
      final generation = ++_feedGeneration;
      final preserve =
          (!reshuffle && _feedOrderIds.isNotEmpty) ? _feedOrderIds : null;
      final result = await _service.fetchShuffledFeedInitial(
        pageSize: _feedPageSize,
        preserveOrder: preserve,
        minLoadCount: preserve != null ? _loadedRegularCount : 0,
      );
      if (generation != _feedGeneration) return;
      _feedPosts = List<CommunityPost>.of(result.initialPosts);
      _feedOrderIds = List<String>.of(result.orderedRegularIds);
      _loadedRegularCount = result.loadedRegularCount;
      _hasMoreFeed = _loadedRegularCount < _feedOrderIds.length;
      _invalidateFilteredFeedCache();
      _lastFeedFetchAt = DateTime.now();
      if (_isTabVisible) {
        _markCurrentFeedSeenInternal();
      }
    } catch (e) {
      debugPrint('Community feed load error: $e');
      if (!silent) {
        _errorMessage = 'تعذر تحميل المنشورات الآن، اسحب للتحديث.';
      }
    } finally {
      if (!silent) {
        _isLoadingFeed = false;
      }
      notifyListeners();
    }
  }

  Future<void> loadMoreFeed() async {
    if (_isDisposed ||
        !_service.isReady ||
        _isLoadingFeed ||
        _isLoadingMoreFeed ||
        !_hasMoreFeed) {
      return;
    }
    if (_loadedRegularCount >= _feedOrderIds.length) {
      _hasMoreFeed = false;
      notifyListeners();
      return;
    }
    _isLoadingMoreFeed = true;
    notifyListeners();

    final generation = _feedGeneration;
    try {
      final start = _loadedRegularCount;
      final end = start + _feedPageSize > _feedOrderIds.length
          ? _feedOrderIds.length
          : start + _feedPageSize;
      final nextIds = _feedOrderIds.sublist(start, end);
      final fetched = await _service.fetchApprovedPostsByIds(nextIds);
      if (generation != _feedGeneration) return;
      _loadedRegularCount = end;
      _hasMoreFeed = end < _feedOrderIds.length;
      if (fetched.isNotEmpty) {
        final existingIds = _feedPosts.map((p) => p.id).toSet();
        final fresh = fetched.where((p) => !existingIds.contains(p.id));
        _feedPosts = <CommunityPost>[..._feedPosts, ...fresh];
        _invalidateFilteredFeedCache();
        if (_isTabVisible) {
          _markCurrentFeedSeenInternal();
        }
      }
    } catch (e) {
      debugPrint('Community feed loadMore error: $e');
    } finally {
      _isLoadingMoreFeed = false;
      notifyListeners();
    }
  }

  Future<void> loadMySpace({bool silent = false}) async {
    if (!isAuthenticated) return;
    if (!silent) {
      _isLoadingMyPosts = true;
      notifyListeners();
    }

    try {
      final prevMyPosts = _myPosts;
      final results = await Future.wait<dynamic>([
        _service.fetchMyPosts(),
        _service.fetchMyQuota(),
      ]);
      final fetchedPosts = results[0] as List<CommunityPost>;
      _myPosts = List<CommunityPost>.of(fetchedPosts);
      _quota = results[1] as CommunityQuota?;
      await _reconcileMyPostApprovals(prevMyPosts, fetchedPosts);
    } catch (e) {
      debugPrint('Community user space load error: $e');
    } finally {
      if (!silent) {
        _isLoadingMyPosts = false;
      }
      notifyListeners();
    }
  }

  Future<String?> linkGoogleAccount() async {
    if (_isLinkingAccount) return null;
    _isLinkingAccount = true;
    notifyListeners();

    try {
      final email = await BackupService.selectGoogleAccount();
      if (email != null) {
        await refreshAll();
      }
      return email;
    } finally {
      _isLinkingAccount = false;
      notifyListeners();
    }
  }

  Future<void> refreshImpact() async {
    if (!isAuthenticated) {
      if (_myImpact != null) {
        _myImpact = null;
        notifyListeners();
      }
      return;
    }
    if (_isLoadingImpact) return;
    _isLoadingImpact = true;
    notifyListeners();
    try {
      final impact = await _service.fetchMyImpact();
      if (impact != null) {
        _myImpact = impact;
      }
    } finally {
      _isLoadingImpact = false;
      if (!_isDisposed) {
        notifyListeners();
      }
    }
  }

  Future<void> saveDisplayName(String name) async {
    _isSubmitting = true;
    notifyListeners();
    try {
      final saved = await _service.setDisplayName(name);
      DhikrGardenService.instance.applyUnifiedDisplayName(saved);
      final current = _quota;
      _quota = CommunityQuota(
        displayName: saved,
        usedPosts: current?.usedPosts ?? 0,
        maxPosts: current?.maxPosts ?? 5,
        remainingPosts: current?.remainingPosts ?? 5,
      );
      _myPosts = _myPosts
          .map(
            (p) => p.status != CommunityPostStatus.rejected && !p.isExpired
                ? p.copyWith(authorName: saved)
                : p,
          )
          .toList();
      _feedPosts = _feedPosts
          .map((p) => p.isMine ? p.copyWith(authorName: saved) : p)
          .toList();
      _invalidateFilteredFeedCache();
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  Future<CommunityPost> submitPost({
    required String content,
    CommunityPostCategory category = CommunityPostCategory.thought,
    String? newDisplayName,
  }) async {
    _isSubmitting = true;
    notifyListeners();
    try {
      if (newDisplayName != null && newDisplayName.trim().isNotEmpty) {
        final saved = await _service.setDisplayName(newDisplayName);
        DhikrGardenService.instance.applyUnifiedDisplayName(saved);
      }
      final created = await _service.createPost(content, category: category);
      _myPosts = [created, ..._myPosts];
      if (created.status == CommunityPostStatus.pending) {
        _watchedPendingIds.add(created.id);
        await _persistApprovalTracking();
        _syncPendingPollTimer();
      }
      _quota = await _service.fetchMyQuota();
      return created;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  Future<bool> toggleLike(CommunityPost post) async {
    if (_likingPostIds.contains(post.id)) return false;
    _likingPostIds.add(post.id);

    final oldLiked = post.isLikedByMe;
    final oldCount = post.likesCount;
    final optimisticLiked = !oldLiked;
    final optimisticCount =
        (oldCount + (optimisticLiked ? 1 : -1)).clamp(0, 1 << 30);

    _replacePostEverywhere(
      post.copyWith(isLikedByMe: optimisticLiked, likesCount: optimisticCount),
    );
    notifyListeners();

    bool needsFinalNotify = false;
    try {
      final server = await _service.toggleLike(
        post.id,
        expectedCurrentLiked: oldLiked,
      );
      final resolvedCount =
          server.likesCount >= 0 ? server.likesCount : oldCount;
      _replacePostEverywhere(
        post.copyWith(
          isLikedByMe: server.liked,
          likesCount: resolvedCount,
        ),
      );
      if (server.liked != optimisticLiked ||
          resolvedCount != optimisticCount) {
        needsFinalNotify = true;
      }
      if (!server.wasAlreadySynced && server.liked) {
        unawaited(
          ReferralVerificationService.instance.fetchMyProfile().then((_) {
            if (server.challengeJustGranted && !_isDisposed) {
              unawaited(refreshAll());
            }
          }),
        );
      }
      return !server.wasAlreadySynced && server.challengeJustGranted;
    } catch (e) {
      _replacePostEverywhere(
        post.copyWith(isLikedByMe: oldLiked, likesCount: oldCount),
      );
      needsFinalNotify = true;
      rethrow;
    } finally {
      _likingPostIds.remove(post.id);
      if (needsFinalNotify) {
        notifyListeners();
      }
    }
  }

  Future<bool> deleteMyPost(String postId) async {
    final prevMyPosts = List<CommunityPost>.of(_myPosts);
    final prevFeedPosts = List<CommunityPost>.of(_feedPosts);
    final prevOrderIds = List<String>.of(_feedOrderIds);
    final wasWatched = _watchedPendingIds.contains(postId);

    _myPosts = _myPosts.where((p) => p.id != postId).toList();
    _feedPosts = _feedPosts.where((p) => p.id != postId).toList();
    _feedOrderIds = _feedOrderIds.where((id) => id != postId).toList();
    _watchedPendingIds.remove(postId);
    _invalidateFilteredFeedCache();
    notifyListeners();

    bool deleted = false;
    try {
      deleted = await _service.deleteMyPost(postId);
    } catch (_) {
      _myPosts = prevMyPosts;
      _feedPosts = prevFeedPosts;
      _feedOrderIds = prevOrderIds;
      if (wasWatched) _watchedPendingIds.add(postId);
      _invalidateFilteredFeedCache();
      notifyListeners();
      rethrow;
    }

    if (!deleted) {
      _myPosts = prevMyPosts;
      _feedPosts = prevFeedPosts;
      _feedOrderIds = prevOrderIds;
      if (wasWatched) _watchedPendingIds.add(postId);
      _invalidateFilteredFeedCache();
      notifyListeners();
      return false;
    }

    if (wasWatched) {
      await _persistApprovalTracking();
      _syncPendingPollTimer();
      if (_watchedPendingIds.isEmpty) {
        await AppNotificationService().cancelCommunityPendingCheckAlarm();
      }
    }
    try {
      _quota = await _service.fetchMyQuota();
      notifyListeners();
    } catch (_) {}
    return true;
  }

  Future<bool> reportPost(String postId, String reason) {
    return _service.reportPost(postId, reason);
  }

  void _replacePostEverywhere(CommunityPost updated) {
    final feedIdx = _feedPosts.indexWhere((p) => p.id == updated.id);
    if (feedIdx != -1) {
      _feedPosts[feedIdx] = updated;
      _invalidateFilteredFeedCache();
    }
    final myIdx = _myPosts.indexWhere((p) => p.id == updated.id);
    if (myIdx != -1) {
      _myPosts[myIdx] = updated;
    }
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _pendingPollTimer?.cancel();
    _realtimeDebounceTimer?.cancel();
    _deferredInitTimer?.cancel();
    _authSub?.cancel();
    unawaited(_service.unsubscribeFromPostsChanges());
    super.dispose();
  }
}
