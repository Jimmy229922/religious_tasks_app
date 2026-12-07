import 'dart:async';

import 'package:flutter/material.dart';
import 'package:religious_tasks_app/core/services/backup_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/community_post.dart';
import '../models/community_quota.dart';
import '../services/community_service.dart';

class CommunityViewModel extends ChangeNotifier {
  final CommunityService _service = CommunityService();

  List<CommunityPost> _feedPosts = [];
  List<CommunityPost> _myPosts = [];
  CommunityQuota? _quota;
  bool _isLoadingFeed = false;
  bool _isLoadingMyPosts = false;
  bool _isSubmitting = false;
  bool _isLinkingAccount = false;
  String? _errorMessage;
  final Set<String> _likingPostIds = <String>{};
  StreamSubscription<AuthState>? _authSub;
  bool _isDisposed = false;

  List<CommunityPost> get feedPosts => _feedPosts;
  List<CommunityPost> get myPosts => _myPosts;
  CommunityQuota? get quota => _quota;
  bool get isLoadingFeed => _isLoadingFeed;
  bool get isLoadingMyPosts => _isLoadingMyPosts;
  bool get isSubmitting => _isSubmitting;
  bool get isLinkingAccount => _isLinkingAccount;
  String? get errorMessage => _errorMessage;

  bool get isAuthenticated => _service.hasAuthenticatedSession;
  String? get currentUserEmail => _service.currentUserEmail;
  String? get displayName => _quota?.displayName;
  bool isLiking(String postId) => _likingPostIds.contains(postId);

  CommunityViewModel() {
    _listenAuth();
    Future<void>.microtask(refreshAll);
  }

  void _listenAuth() {
    if (_authSub != null || !_service.isReady) return;
    _authSub = _service.authStateChanges.listen((_) {
      unawaited(refreshAll());
    });
  }

  Future<void> refreshAll() async {
    _listenAuth();
    await Future.wait([
      loadFeed(),
      if (isAuthenticated) loadMySpace(),
    ]);
    if (!isAuthenticated) {
      _myPosts = [];
      _quota = null;
      notifyListeners();
    }
  }

  Future<void> loadFeed() async {
    _isLoadingFeed = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _feedPosts = await _service.fetchApprovedFeed();
    } catch (e) {
      debugPrint('Community feed load error: $e');
      _errorMessage = 'تعذر تحميل المنشورات الآن، اسحب للتحديث.';
    } finally {
      _isLoadingFeed = false;
      notifyListeners();
    }
  }

  Future<void> loadMySpace() async {
    if (!isAuthenticated) return;
    _isLoadingMyPosts = true;
    notifyListeners();

    try {
      final results = await Future.wait<dynamic>([
        _service.fetchMyPosts(),
        _service.fetchMyQuota(),
      ]);
      _myPosts = results[0] as List<CommunityPost>;
      _quota = results[1] as CommunityQuota?;
    } catch (e) {
      debugPrint('Community user space load error: $e');
    } finally {
      _isLoadingMyPosts = false;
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

  Future<void> saveDisplayName(String name) async {
    _isSubmitting = true;
    notifyListeners();
    try {
      final saved = await _service.setDisplayName(name);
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
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  Future<CommunityPost> submitPost({
    required String content,
    String? newDisplayName,
  }) async {
    _isSubmitting = true;
    notifyListeners();
    try {
      if (newDisplayName != null && newDisplayName.trim().isNotEmpty) {
        await _service.setDisplayName(newDisplayName);
      }
      final created = await _service.createPost(content);
      _myPosts = [created, ..._myPosts];
      _quota = await _service.fetchMyQuota();
      return created;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  Future<void> toggleLike(CommunityPost post) async {
    if (_likingPostIds.contains(post.id)) return;
    _likingPostIds.add(post.id);

    final oldLiked = post.isLikedByMe;
    final oldCount = post.likesCount;
    final optimisticLiked = !oldLiked;
    final optimisticCount =
        (oldCount + (optimisticLiked ? 1 : -1)).clamp(0, 1 << 30);

    _replaceFeedPost(
      post.copyWith(isLikedByMe: optimisticLiked, likesCount: optimisticCount),
    );
    notifyListeners();

    try {
      final server = await _service.toggleLike(post.id);
      _replaceFeedPost(
        post.copyWith(
          isLikedByMe: server.liked,
          likesCount: server.likesCount,
        ),
      );
    } catch (e) {
      _replaceFeedPost(
        post.copyWith(isLikedByMe: oldLiked, likesCount: oldCount),
      );
      rethrow;
    } finally {
      _likingPostIds.remove(post.id);
      notifyListeners();
    }
  }

  Future<bool> deleteMyPost(String postId) async {
    final deleted = await _service.deleteMyPost(postId);
    if (deleted) {
      _myPosts.removeWhere((p) => p.id == postId);
      _feedPosts.removeWhere((p) => p.id == postId);
      _quota = await _service.fetchMyQuota();
      notifyListeners();
    }
    return deleted;
  }

  Future<bool> reportPost(String postId, String reason) {
    return _service.reportPost(postId, reason);
  }

  void _replaceFeedPost(CommunityPost updated) {
    final idx = _feedPosts.indexWhere((p) => p.id == updated.id);
    if (idx != -1) {
      _feedPosts[idx] = updated;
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
    _authSub?.cancel();
    super.dispose();
  }
}
