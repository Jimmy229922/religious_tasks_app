import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class UpdateViewModel extends ChangeNotifier {
  static const String playStoreWebUrl =
      'https://play.google.com/store/apps/details?id=com.jimmy.religiousapp';
  static final Uri _playStoreAppUri =
      Uri.parse('market://details?id=com.jimmy.religiousapp');
  static final Uri _playStoreWebUri = Uri.parse(playStoreWebUrl);

  Map<String, dynamic>? _updateInfo;

  Map<String, dynamic>? get updateInfo => _updateInfo;

  void setUpdateInfo(Map<String, dynamic> info) {
    _updateInfo = info;
    notifyListeners();
  }

  static Future<bool> openPlayStore() async {
    try {
      if (await canLaunchUrl(_playStoreAppUri)) {
        final opened = await launchUrl(
          _playStoreAppUri,
          mode: LaunchMode.externalApplication,
        );
        if (opened) return true;
      }
    } catch (_) {}

    try {
      return await launchUrl(
        _playStoreWebUri,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> startUpdate() async {
    if (_updateInfo == null) return;
    await openPlayStore();
  }
}
