import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';

import 'package:religious_tasks_app/core/services/storage_service.dart';

class InAppReviewService {
  InAppReviewService._internal();
  static final InAppReviewService instance = InAppReviewService._internal();

  static const String _momentsKey = 'growth_positive_moments_count';
  static const String _lastPromptMsKey = 'growth_last_review_prompt_ms';
  static const String _promptCountKey = 'growth_review_prompt_count';

  static const int _minPositiveMoments = 3;
  static const int _maxLifetimePrompts = 3;
  static const int _cooldownMs = 60 * 24 * 60 * 60 * 1000;

  bool _sessionPrompted = false;

  void recordPositiveMoment({bool immediate = false}) {
    unawaited(_handleMoment(immediate: immediate));
  }

  Future<void> _handleMoment({required bool immediate}) async {
    if (_sessionPrompted || !StorageService.isInitialized) return;
    try {
      final prefs = StorageService.instance.prefs;
      final moments = (prefs.getInt(_momentsKey) ?? 0) + 1;
      await prefs.setInt(_momentsKey, moments);

      if (moments < _minPositiveMoments) return;

      final promptCount = prefs.getInt(_promptCountKey) ?? 0;
      if (promptCount >= _maxLifetimePrompts) return;

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final lastMs = prefs.getInt(_lastPromptMsKey) ?? 0;
      if (lastMs > 0 && (nowMs - lastMs) < _cooldownMs) return;

      _sessionPrompted = true;
      if (!immediate) {
        await Future<void>.delayed(const Duration(milliseconds: 700));
      }

      final review = InAppReview.instance;
      if (await review.isAvailable()) {
        await prefs.setInt(_lastPromptMsKey, nowMs);
        await prefs.setInt(_promptCountKey, promptCount + 1);
        await review.requestReview();
      }
    } catch (e) {
      debugPrint('InAppReviewService skipped: $e');
    }
  }
}
