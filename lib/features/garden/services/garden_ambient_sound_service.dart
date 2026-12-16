import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class GardenAmbientSoundService {
  GardenAmbientSoundService._internal();
  static final GardenAmbientSoundService instance =
      GardenAmbientSoundService._internal();

  static const MethodChannel _nativeChannel =
      MethodChannel('religious_tasks_app/native_adhan');

  final ValueNotifier<bool> isPlayingNotifier = ValueNotifier<bool>(false);

  Future<void> setEnabled(bool enabled) async {
    if (!enabled) {
      isPlayingNotifier.value = false;
      try {
        await _nativeChannel.invokeMethod<bool>(
          'setGardenAmbientSound',
          {'enabled': false},
        );
      } catch (_) {}
      return;
    }

    try {
      final ok = await _nativeChannel.invokeMethod<bool>(
            'setGardenAmbientSound',
            {'enabled': true},
          ) ??
          false;
      isPlayingNotifier.value = ok;
    } catch (_) {
      isPlayingNotifier.value = false;
    }
  }
}
