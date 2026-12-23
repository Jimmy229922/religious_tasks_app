import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/dhikr_garden.dart';
import '../services/garden_theme_pack_service.dart';

enum GardenTimeMood { fajr, day, sunset, night }

class _GardenSpritePlacement {
  final String assetPath;
  final double anchorX;
  final double anchorY;
  final double widthFactor;
  final double heightFactor;
  final double swayFactor;
  final bool flipX;
  final double shadowScale;
  final GardenDhikrType? category;
  final bool isHeroGlow;
  final bool hideShadow;
  final int threshold;

  const _GardenSpritePlacement({
    required this.assetPath,
    required this.anchorX,
    required this.anchorY,
    required this.widthFactor,
    required this.heightFactor,
    this.swayFactor = 0.0,
    this.flipX = false,
    this.shadowScale = 1.0,
    this.category,
    this.isHeroGlow = false,
    this.hideShadow = false,
    this.threshold = 0,
  });
}

class _SlotSpec {
  final int threshold;
  final double x;
  final double y;
  final double scale;
  final bool flipX;

  const _SlotSpec(
    this.threshold,
    this.x,
    this.y,
    this.scale, {
    this.flipX = false,
  });
}

class GardenSceneCanvas extends StatefulWidget {
  final DhikrGardenProfile profile;
  final double height;
  final int burstNonce;
  final GardenDhikrType? lastPlantedType;
  final GardenTimeMood? moodOverride;
  final int realmNumber;
  final bool isActive;
  final ValueChanged<GardenElementZone>? onZoneTap;
  final VoidCallback? onBlessingsTap;

  const GardenSceneCanvas({
    super.key,
    required this.profile,
    this.height = 250,
    this.burstNonce = 0,
    this.lastPlantedType,
    this.moodOverride,
    this.realmNumber = 1,
    this.isActive = true,
    this.onZoneTap,
    this.onBlessingsTap,
  });

  @override
  State<GardenSceneCanvas> createState() => _GardenSceneCanvasState();
}

class _GardenSceneCanvasState extends State<GardenSceneCanvas>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const String _spritePalmLush =
      'assets/images/garden/sprites/sprite_palm_lush.webp';
  static const String _spritePalmGolden =
      'assets/images/garden/sprites/sprite_palm_golden.webp';
  static const String _spritePalmRoyal =
      'assets/images/garden/sprites/sprite_palm_royal.webp';
  static const String _spriteTreeLush =
      'assets/images/garden/sprites/sprite_tree_lush.webp';
  static const String _spriteTreeFlowering =
      'assets/images/garden/sprites/sprite_tree_flowering.webp';
  static const String _spriteTreeGolden =
      'assets/images/garden/sprites/sprite_tree_golden.webp';
  static const String _spriteRoseBush =
      'assets/images/garden/sprites/sprite_rose_bush.webp';
  static const String _spriteRoseWhite =
      'assets/images/garden/sprites/sprite_rose_white.webp';
  static const String _spriteRoseCrimson =
      'assets/images/garden/sprites/sprite_rose_crimson.webp';
  static const String _spriteTreasureChest =
      'assets/images/garden/sprites/sprite_treasure_chest.webp';
  static const String _spriteTreasureJewels =
      'assets/images/garden/sprites/sprite_treasure_jewels.webp';
  static const String _spriteTreasureUrn =
      'assets/images/garden/sprites/sprite_treasure_urn.webp';
  static const String _spritePalacePavilion =
      'assets/images/garden/sprites/sprite_palace_pavilion.webp';
  static const String _spritePalacePearl =
      'assets/images/garden/sprites/sprite_palace_pearl.webp';
  static const String _spritePalaceGrand =
      'assets/images/garden/sprites/sprite_palace_grand.webp';
  static const String _spritePalaceImperial =
      'assets/images/garden/sprites/sprite_palace_imperial.webp';
  static const String _spritePalaceCelestial =
      'assets/images/garden/sprites/sprite_palace_celestial.webp';
  static const String _spriteGoldenBridge =
      'assets/images/garden/sprites/sprite_golden_bridge.webp';
  static const String _spriteMarbleFountain =
      'assets/images/garden/sprites/sprite_marble_fountain.webp';
  static const String _spriteRiverStream =
      'assets/images/garden/sprites/sprite_river_stream.webp';
  static const String _spriteParadiseDove =
      'assets/images/garden/sprites/sprite_paradise_dove.webp';
  static const String _spriteLanternPillar =
      'assets/images/garden/sprites/sprite_lantern_pillar.webp';
  static const String _spriteWaterfallCascade =
      'assets/images/garden/sprites/sprite_waterfall_cascade.webp';
  static const String _spriteFloralArch =
      'assets/images/garden/sprites/sprite_floral_arch.webp';

  static const String _r20Palm1 =
      'assets/images/garden/r20/sprites/r20_palm_1.webp';
  static const String _r20Palm2 =
      'assets/images/garden/r20/sprites/r20_palm_2.webp';
  static const String _r20Palm3 =
      'assets/images/garden/r20/sprites/r20_palm_3.webp';
  static const String _r20Tree1 =
      'assets/images/garden/r20/sprites/r20_tree_1.webp';
  static const String _r20Tree2 =
      'assets/images/garden/r20/sprites/r20_tree_2.webp';
  static const String _r20Tree3 =
      'assets/images/garden/r20/sprites/r20_tree_3.webp';
  static const String _r20Rose1 =
      'assets/images/garden/r20/sprites/r20_rose_1.webp';
  static const String _r20Rose2 =
      'assets/images/garden/r20/sprites/r20_rose_2.webp';
  static const String _r20Rose3 =
      'assets/images/garden/r20/sprites/r20_rose_3.webp';
  static const String _r20Treasure1 =
      'assets/images/garden/r20/sprites/r20_treasure_1.webp';
  static const String _r20Treasure2 =
      'assets/images/garden/r20/sprites/r20_treasure_2.webp';
  static const String _r20Treasure3 =
      'assets/images/garden/r20/sprites/r20_treasure_3.webp';
  static const String _r20PalacePavilion =
      'assets/images/garden/r20/sprites/r20_palace_pavilion.webp';
  static const String _r20PalacePearl =
      'assets/images/garden/r20/sprites/r20_palace_pearl.webp';
  static const String _r20PalaceGrand =
      'assets/images/garden/r20/sprites/r20_palace_grand.webp';
  static const String _r20PalaceImperial =
      'assets/images/garden/r20/sprites/r20_palace_imperial.webp';
  static const String _r20Bridge =
      'assets/images/garden/r20/sprites/r20_bridge.webp';
  static const String _r20Fountain =
      'assets/images/garden/r20/sprites/r20_fountain.webp';
  static const String _r20Lantern =
      'assets/images/garden/r20/sprites/r20_lantern.webp';
  static const String _r20FanoosCrimson =
      'assets/images/garden/r20/sprites/r20_fanoos_crimson.webp';
  static const String _r20FanoosAmberPost =
      'assets/images/garden/r20/sprites/r20_fanoos_amber_post.webp';
  static const String _r20MoonFull =
      'assets/images/garden/r20/sprites/r20_moon_full.webp';
  static const String _r20Arch =
      'assets/images/garden/r20/sprites/r20_arch.webp';

  static const Set<int> _realmsWithPaintedMoon = <int>{17, 26};

  static const int _bgCacheWidth = 960;

  static const Map<String, int> _spriteCacheWidths = <String, int>{
    _spritePalmLush: 220,
    _spritePalmGolden: 220,
    _spritePalmRoyal: 220,
    _spriteTreeLush: 220,
    _spriteTreeFlowering: 220,
    _spriteTreeGolden: 220,
    _spriteRoseBush: 140,
    _spriteRoseWhite: 140,
    _spriteRoseCrimson: 140,
    _spriteTreasureChest: 140,
    _spriteTreasureJewels: 140,
    _spriteTreasureUrn: 140,
    _spritePalacePavilion: 340,
    _spritePalacePearl: 260,
    _spritePalaceGrand: 260,
    _spritePalaceImperial: 520,
    _spritePalaceCelestial: 260,
    _spriteGoldenBridge: 384,
    _spriteMarbleFountain: 260,
    _spriteRiverStream: 420,
    _spriteParadiseDove: 144,
    _spriteLanternPillar: 180,
    _spriteWaterfallCascade: 360,
    _spriteFloralArch: 320,
    _r20Palm1: 220,
    _r20Palm2: 220,
    _r20Palm3: 220,
    _r20Tree1: 240,
    _r20Tree2: 240,
    _r20Tree3: 220,
    _r20Rose1: 150,
    _r20Rose2: 150,
    _r20Rose3: 150,
    _r20Treasure1: 150,
    _r20Treasure2: 150,
    _r20Treasure3: 140,
    _r20PalacePavilion: 300,
    _r20PalacePearl: 300,
    _r20PalaceGrand: 220,
    _r20PalaceImperial: 560,
    _r20Bridge: 384,
    _r20Fountain: 260,
    _r20Lantern: 120,
    _r20FanoosCrimson: 110,
    _r20FanoosAmberPost: 100,
    _r20MoonFull: 160,
    _r20Arch: 320,
  };

  static const String _cloudV3Prefix = 'cloud:v3:';

  static const Map<String, String> _v3FallbackAssets = <String, String>{
    '${_cloudV3Prefix}palace_imperial': _r20PalaceImperial,
    '${_cloudV3Prefix}palace_pavilion': _r20PalacePavilion,
    '${_cloudV3Prefix}palace_pearl': _r20PalacePearl,
    '${_cloudV3Prefix}palace_grand': _r20PalaceGrand,
    '${_cloudV3Prefix}palm_1': _r20Palm1,
    '${_cloudV3Prefix}palm_2': _r20Palm2,
    '${_cloudV3Prefix}palm_3': _r20Palm3,
    '${_cloudV3Prefix}tree_1': _r20Tree1,
    '${_cloudV3Prefix}tree_2': _r20Tree2,
    '${_cloudV3Prefix}tree_3': _r20Tree3,
    '${_cloudV3Prefix}rose_1': _r20Rose1,
    '${_cloudV3Prefix}rose_2': _r20Rose2,
    '${_cloudV3Prefix}rose_3': _r20Rose3,
    '${_cloudV3Prefix}treasure_1': _r20Treasure1,
    '${_cloudV3Prefix}treasure_2': _r20Treasure2,
    '${_cloudV3Prefix}treasure_3': _r20Treasure3,
    '${_cloudV3Prefix}arch': _r20Arch,
    '${_cloudV3Prefix}bridge': _r20Bridge,
    '${_cloudV3Prefix}fountain': _r20Fountain,
    '${_cloudV3Prefix}fanoos_amber_post': _r20FanoosAmberPost,
    '${_cloudV3Prefix}fanoos_crimson': _r20FanoosCrimson,
    '${_cloudV3Prefix}river_1': _spriteRiverStream,
    '${_cloudV3Prefix}river_2': _spriteRiverStream,
    '${_cloudV3Prefix}river_3': _spriteRiverStream,
    '${_cloudV3Prefix}river_canal_fill': _spriteRiverStream,
  };

  static bool _isLanternAsset(String path) =>
      path == _r20FanoosAmberPost ||
      path == _r20FanoosCrimson ||
      path == '${_cloudV3Prefix}fanoos_amber_post' ||
      path == '${_cloudV3Prefix}fanoos_crimson';

  static (String, String)? _parseCloudSprite(String assetPath) {
    if (!assetPath.startsWith('cloud:')) return null;
    final parts = assetPath.split(':');
    if (parts.length != 3 || parts[1].isEmpty || parts[2].isEmpty) return null;
    return (parts[1], parts[2]);
  }

  static int _cacheWidthForSprite(String assetPath) {
    final direct = _spriteCacheWidths[assetPath];
    if (direct != null) return direct;
    final fallback = _v3FallbackAssets[assetPath];
    if (fallback != null) return _spriteCacheWidths[fallback] ?? 300;
    return 300;
  }

  static const List<_SlotSpec> _meadowPalmSlots = [
    _SlotSpec(1, 0.22, 0.56, 0.80),
    _SlotSpec(2, 0.13, 0.62, 0.88, flipX: true),
    _SlotSpec(3, 0.29, 0.60, 0.84),
    _SlotSpec(4, 0.08, 0.72, 0.96, flipX: true),
    _SlotSpec(5, 0.19, 0.70, 0.94),
    _SlotSpec(6, 0.35, 0.53, 0.72, flipX: true),
    _SlotSpec(7, 0.14, 0.80, 1.06),
    _SlotSpec(8, 0.26, 0.74, 0.96, flipX: true),
    _SlotSpec(9, 0.07, 0.58, 0.82),
    _SlotSpec(10, 0.33, 0.65, 0.88, flipX: true),
    _SlotSpec(11, 0.17, 0.51, 0.70),
    _SlotSpec(12, 0.38, 0.69, 0.90, flipX: true),
    _SlotSpec(13, 0.09, 0.85, 1.10),
    _SlotSpec(14, 0.34, 0.75, 0.94, flipX: true),
    _SlotSpec(15, 0.29, 0.50, 0.66),
    _SlotSpec(16, 0.39, 0.56, 0.74, flipX: true),
    _SlotSpec(17, 0.62, 0.53, 0.72),
    _SlotSpec(18, 0.05, 0.66, 0.86),
    _SlotSpec(19, 0.74, 0.52, 0.70, flipX: true),
    _SlotSpec(20, 0.12, 0.54, 0.72, flipX: true),
    _SlotSpec(21, 0.35, 0.80, 0.96),
    _SlotSpec(22, 0.21, 0.64, 0.86),
    _SlotSpec(23, 0.25, 0.72, 0.90, flipX: true),
    _SlotSpec(24, 0.35, 0.83, 1.00, flipX: true),
    _SlotSpec(25, 0.85, 0.53, 0.72),
    _SlotSpec(26, 0.16, 0.75, 0.96),
    _SlotSpec(27, 0.66, 0.74, 0.94),
    _SlotSpec(28, 0.06, 0.78, 0.98, flipX: true),
    _SlotSpec(30, 0.25, 0.52, 0.68),
    _SlotSpec(31, 0.61, 0.78, 0.94),
    _SlotSpec(32, 0.42, 0.63, 0.80, flipX: true),
    _SlotSpec(33, 0.40, 0.74, 0.92, flipX: true),
    _SlotSpec(34, 0.76, 0.72, 0.90),
    _SlotSpec(35, 0.59, 0.57, 0.76),
    _SlotSpec(36, 0.11, 0.70, 0.88),
    _SlotSpec(38, 0.68, 0.55, 0.74, flipX: true),
    _SlotSpec(39, 0.38, 0.79, 0.96),
    _SlotSpec(40, 0.31, 0.70, 0.88, flipX: true),
    _SlotSpec(42, 0.21, 0.90, 1.08),
    _SlotSpec(44, 0.18, 0.87, 1.12),
    _SlotSpec(46, 0.79, 0.89, 1.06, flipX: true),
    _SlotSpec(48, 0.05, 0.52, 0.70, flipX: true),
    _SlotSpec(50, 0.37, 0.60, 0.78),
    _SlotSpec(52, 0.38, 0.52, 0.68),
    _SlotSpec(55, 0.63, 0.64, 0.82, flipX: true),
    _SlotSpec(58, 0.29, 0.89, 1.08, flipX: true),
  ];

  static const List<_SlotSpec> _meadowTreeSlots = [
    _SlotSpec(1, 0.78, 0.57, 0.82),
    _SlotSpec(2, 0.87, 0.63, 0.90, flipX: true),
    _SlotSpec(3, 0.71, 0.61, 0.86),
    _SlotSpec(4, 0.92, 0.73, 0.98, flipX: true),
    _SlotSpec(5, 0.81, 0.71, 0.95),
    _SlotSpec(6, 0.66, 0.53, 0.74, flipX: true),
    _SlotSpec(7, 0.86, 0.81, 1.06),
    _SlotSpec(8, 0.75, 0.73, 0.94, flipX: true),
    _SlotSpec(9, 0.93, 0.59, 0.84),
    _SlotSpec(10, 0.67, 0.66, 0.88, flipX: true),
    _SlotSpec(11, 0.83, 0.52, 0.72),
    _SlotSpec(12, 0.62, 0.72, 0.90, flipX: true),
    _SlotSpec(13, 0.91, 0.85, 1.10),
    _SlotSpec(14, 0.64, 0.78, 0.96, flipX: true),
    _SlotSpec(15, 0.61, 0.58, 0.76),
    _SlotSpec(16, 0.36, 0.59, 0.78, flipX: true),
    _SlotSpec(17, 0.95, 0.67, 0.88, flipX: true),
    _SlotSpec(18, 0.59, 0.65, 0.82),
    _SlotSpec(19, 0.89, 0.54, 0.74),
    _SlotSpec(20, 0.41, 0.66, 0.82, flipX: true),
    _SlotSpec(21, 0.79, 0.65, 0.88, flipX: true),
    _SlotSpec(22, 0.29, 0.67, 0.86),
    _SlotSpec(23, 0.66, 0.83, 1.00),
    _SlotSpec(24, 0.36, 0.78, 0.94),
    _SlotSpec(25, 0.84, 0.75, 0.96, flipX: true),
    _SlotSpec(27, 0.57, 0.55, 0.72, flipX: true),
    _SlotSpec(28, 0.94, 0.79, 1.00),
    _SlotSpec(29, 0.70, 0.74, 0.90),
    _SlotSpec(30, 0.63, 0.62, 0.80),
    _SlotSpec(31, 0.73, 0.51, 0.70, flipX: true),
    _SlotSpec(32, 0.22, 0.73, 0.88, flipX: true),
    _SlotSpec(33, 0.38, 0.72, 0.88),
    _SlotSpec(34, 0.60, 0.68, 0.84),
    _SlotSpec(35, 0.84, 0.86, 1.04),
    _SlotSpec(36, 0.19, 0.78, 0.96, flipX: true),
    _SlotSpec(38, 0.89, 0.70, 0.90, flipX: true),
    _SlotSpec(40, 0.26, 0.61, 0.80),
    _SlotSpec(41, 0.61, 0.75, 0.88, flipX: true),
    _SlotSpec(42, 0.72, 0.71, 0.90),
    _SlotSpec(44, 0.60, 0.86, 1.02, flipX: true),
    _SlotSpec(45, 0.39, 0.86, 1.00),
    _SlotSpec(46, 0.82, 0.88, 1.10, flipX: true),
    _SlotSpec(47, 0.31, 0.74, 0.90),
    _SlotSpec(48, 0.72, 0.90, 1.08),
    _SlotSpec(50, 0.62, 0.52, 0.68),
    _SlotSpec(55, 0.95, 0.53, 0.70, flipX: true),
  ];

  static const List<_SlotSpec> _meadowRoseSlots = [
    _SlotSpec(1, 0.29, 0.84, 0.92),
    _SlotSpec(2, 0.71, 0.84, 0.92, flipX: true),
    _SlotSpec(3, 0.16, 0.90, 1.00),
    _SlotSpec(4, 0.84, 0.90, 1.00, flipX: true),
    _SlotSpec(5, 0.38, 0.74, 0.82),
    _SlotSpec(6, 0.62, 0.74, 0.82, flipX: true),
    _SlotSpec(7, 0.08, 0.84, 0.90),
    _SlotSpec(8, 0.92, 0.84, 0.90, flipX: true),
    _SlotSpec(9, 0.42, 0.82, 0.88),
    _SlotSpec(10, 0.23, 0.75, 0.80, flipX: true),
    _SlotSpec(11, 0.77, 0.75, 0.80),
    _SlotSpec(12, 0.36, 0.94, 1.04, flipX: true),
    _SlotSpec(13, 0.64, 0.94, 1.04),
    _SlotSpec(14, 0.12, 0.72, 0.76),
    _SlotSpec(15, 0.88, 0.72, 0.76, flipX: true),
    _SlotSpec(16, 0.42, 0.65, 0.72),
    _SlotSpec(17, 0.58, 0.65, 0.72, flipX: true),
    _SlotSpec(18, 0.26, 0.95, 1.06),
    _SlotSpec(19, 0.74, 0.95, 1.06, flipX: true),
    _SlotSpec(20, 0.58, 0.82, 0.88),
    _SlotSpec(22, 0.34, 0.88, 0.94),
    _SlotSpec(24, 0.66, 0.88, 0.94, flipX: true),
    _SlotSpec(26, 0.19, 0.81, 0.86),
    _SlotSpec(28, 0.40, 0.89, 0.96),
    _SlotSpec(29, 0.81, 0.81, 0.86, flipX: true),
    _SlotSpec(31, 0.60, 0.89, 0.96, flipX: true),
    _SlotSpec(32, 0.06, 0.93, 0.98),
    _SlotSpec(35, 0.94, 0.93, 0.98, flipX: true),
    _SlotSpec(37, 0.23, 0.87, 0.92),
    _SlotSpec(39, 0.42, 0.76, 0.82),
    _SlotSpec(41, 0.77, 0.87, 0.92, flipX: true),
    _SlotSpec(43, 0.58, 0.76, 0.82, flipX: true),
    _SlotSpec(46, 0.39, 0.96, 1.04),
    _SlotSpec(48, 0.31, 0.69, 0.74),
    _SlotSpec(50, 0.61, 0.96, 1.04, flipX: true),
    _SlotSpec(53, 0.69, 0.69, 0.74, flipX: true),
    _SlotSpec(56, 0.29, 0.91, 0.96),
    _SlotSpec(59, 0.14, 0.96, 1.06),
    _SlotSpec(62, 0.71, 0.91, 0.96, flipX: true),
    _SlotSpec(65, 0.86, 0.96, 1.06, flipX: true),
    _SlotSpec(68, 0.36, 0.61, 0.70),
    _SlotSpec(72, 0.43, 0.92, 0.96),
    _SlotSpec(75, 0.64, 0.61, 0.70, flipX: true),
    _SlotSpec(79, 0.57, 0.92, 0.96, flipX: true),
    _SlotSpec(86, 0.22, 0.65, 0.72),
    _SlotSpec(95, 0.78, 0.65, 0.72, flipX: true),
  ];

  static const List<_SlotSpec> _meadowTreasureSlots = [
    _SlotSpec(1, 0.67, 0.87, 0.90),
    _SlotSpec(2, 0.80, 0.91, 0.96, flipX: true),
    _SlotSpec(3, 0.33, 0.89, 0.94),
    _SlotSpec(4, 0.90, 0.81, 0.86, flipX: true),
    _SlotSpec(5, 0.19, 0.94, 0.96),
    _SlotSpec(6, 0.74, 0.79, 0.82, flipX: true),
    _SlotSpec(7, 0.61, 0.94, 0.98),
    _SlotSpec(8, 0.26, 0.81, 0.84, flipX: true),
    _SlotSpec(9, 0.86, 0.95, 0.98),
    _SlotSpec(10, 0.10, 0.90, 0.92, flipX: true),
    _SlotSpec(11, 0.39, 0.92, 0.96),
    _SlotSpec(12, 0.61, 0.83, 0.86),
    _SlotSpec(14, 0.39, 0.83, 0.86, flipX: true),
    _SlotSpec(16, 0.76, 0.87, 0.92),
    _SlotSpec(17, 0.72, 0.96, 1.00),
    _SlotSpec(19, 0.24, 0.87, 0.92, flipX: true),
    _SlotSpec(20, 0.24, 0.96, 1.00, flipX: true),
    _SlotSpec(22, 0.38, 0.74, 0.78),
    _SlotSpec(24, 0.93, 0.89, 0.92),
    _SlotSpec(26, 0.62, 0.74, 0.78, flipX: true),
    _SlotSpec(29, 0.08, 0.79, 0.82, flipX: true),
    _SlotSpec(32, 0.43, 0.87, 0.90),
    _SlotSpec(34, 0.64, 0.73, 0.78),
    _SlotSpec(36, 0.57, 0.87, 0.90, flipX: true),
    _SlotSpec(38, 0.14, 0.86, 0.88),
    _SlotSpec(40, 0.36, 0.73, 0.78, flipX: true),
  ];

  static const List<_SlotSpec> _oasisPalmSlots = [
    _SlotSpec(1, 0.69, 0.56, 0.82),
    _SlotSpec(2, 0.81, 0.61, 0.90, flipX: true),
    _SlotSpec(3, 0.13, 0.57, 0.82),
    _SlotSpec(4, 0.74, 0.68, 0.94, flipX: true),
    _SlotSpec(5, 0.88, 0.69, 0.98),
    _SlotSpec(6, 0.58, 0.54, 0.76, flipX: true),
    _SlotSpec(7, 0.21, 0.62, 0.86),
    _SlotSpec(8, 0.83, 0.79, 1.06, flipX: true),
    _SlotSpec(9, 0.92, 0.58, 0.82),
    _SlotSpec(10, 0.65, 0.74, 0.98),
    _SlotSpec(11, 0.08, 0.68, 0.90, flipX: true),
    _SlotSpec(12, 0.78, 0.51, 0.72),
    _SlotSpec(13, 0.91, 0.84, 1.10),
    _SlotSpec(14, 0.70, 0.83, 1.08, flipX: true),
    _SlotSpec(15, 0.17, 0.51, 0.70),
    _SlotSpec(16, 0.54, 0.62, 0.82, flipX: true),
    _SlotSpec(18, 0.86, 0.53, 0.72),
    _SlotSpec(20, 0.62, 0.64, 0.84, flipX: true),
    _SlotSpec(22, 0.95, 0.65, 0.88),
    _SlotSpec(24, 0.76, 0.77, 0.98, flipX: true),
    _SlotSpec(26, 0.06, 0.55, 0.76),
    _SlotSpec(28, 0.67, 0.50, 0.68, flipX: true),
    _SlotSpec(30, 0.88, 0.76, 1.00),
    _SlotSpec(33, 0.72, 0.62, 0.84, flipX: true),
    _SlotSpec(36, 0.94, 0.77, 1.02),
    _SlotSpec(40, 0.24, 0.53, 0.72, flipX: true),
    _SlotSpec(44, 0.61, 0.85, 1.06),
    _SlotSpec(48, 0.82, 0.88, 1.12, flipX: true),
    _SlotSpec(50, 0.41, 0.56, 0.74),
    _SlotSpec(52, 0.11, 0.76, 0.96),
    _SlotSpec(54, 0.68, 0.57, 0.76, flipX: true),
    _SlotSpec(56, 0.27, 0.58, 0.78),
    _SlotSpec(58, 0.74, 0.89, 1.12, flipX: true),
    _SlotSpec(59, 0.89, 0.88, 1.10),
  ];

  static const List<_SlotSpec> _oasisTreeSlots = [
    _SlotSpec(1, 0.24, 0.66, 0.86),
    _SlotSpec(2, 0.14, 0.74, 0.94, flipX: true),
    _SlotSpec(3, 0.33, 0.72, 0.90),
    _SlotSpec(4, 0.09, 0.82, 1.02, flipX: true),
    _SlotSpec(5, 0.29, 0.81, 0.98),
    _SlotSpec(6, 0.42, 0.58, 0.78, flipX: true),
    _SlotSpec(7, 0.19, 0.87, 1.08),
    _SlotSpec(8, 0.49, 0.62, 0.80, flipX: true),
    _SlotSpec(9, 0.37, 0.62, 0.82),
    _SlotSpec(10, 0.62, 0.61, 0.80, flipX: true),
    _SlotSpec(11, 0.11, 0.62, 0.80),
    _SlotSpec(12, 0.86, 0.75, 0.96, flipX: true),
    _SlotSpec(13, 0.36, 0.88, 1.08),
    _SlotSpec(14, 0.69, 0.76, 0.96, flipX: true),
    _SlotSpec(15, 0.55, 0.55, 0.74),
    _SlotSpec(17, 0.06, 0.70, 0.88, flipX: true),
    _SlotSpec(19, 0.27, 0.57, 0.76),
    _SlotSpec(21, 0.45, 0.70, 0.86, flipX: true),
    _SlotSpec(23, 0.18, 0.77, 0.96),
    _SlotSpec(25, 0.39, 0.79, 0.96, flipX: true),
    _SlotSpec(28, 0.07, 0.89, 1.10),
    _SlotSpec(31, 0.31, 0.52, 0.70, flipX: true),
    _SlotSpec(34, 0.67, 0.67, 0.86),
    _SlotSpec(38, 0.77, 0.71, 0.90, flipX: true),
    _SlotSpec(42, 0.22, 0.84, 1.02),
    _SlotSpec(46, 0.47, 0.52, 0.70, flipX: true),
    _SlotSpec(48, 0.64, 0.70, 0.88),
    _SlotSpec(50, 0.15, 0.66, 0.84),
    _SlotSpec(52, 0.42, 0.68, 0.86, flipX: true),
    _SlotSpec(55, 0.80, 0.82, 1.02, flipX: true),
    _SlotSpec(57, 0.25, 0.89, 1.08),
  ];

  static const List<_SlotSpec> _oasisRoseSlots = [
    _SlotSpec(1, 0.36, 0.88, 0.96),
    _SlotSpec(2, 0.50, 0.92, 1.02, flipX: true),
    _SlotSpec(3, 0.24, 0.85, 0.92),
    _SlotSpec(4, 0.66, 0.88, 0.96, flipX: true),
    _SlotSpec(5, 0.42, 0.77, 0.82),
    _SlotSpec(6, 0.78, 0.84, 0.92, flipX: true),
    _SlotSpec(7, 0.14, 0.92, 1.00),
    _SlotSpec(8, 0.87, 0.90, 0.98, flipX: true),
    _SlotSpec(9, 0.30, 0.72, 0.76),
    _SlotSpec(10, 0.61, 0.76, 0.82, flipX: true),
    _SlotSpec(11, 0.48, 0.67, 0.72),
    _SlotSpec(12, 0.28, 0.95, 1.05, flipX: true),
    _SlotSpec(13, 0.73, 0.95, 1.05),
    _SlotSpec(14, 0.08, 0.86, 0.88),
    _SlotSpec(15, 0.93, 0.84, 0.86, flipX: true),
    _SlotSpec(16, 0.40, 0.95, 1.06),
    _SlotSpec(17, 0.59, 0.95, 1.06, flipX: true),
    _SlotSpec(18, 0.20, 0.78, 0.80),
    _SlotSpec(19, 0.72, 0.73, 0.78, flipX: true),
    _SlotSpec(20, 0.52, 0.83, 0.88),
    _SlotSpec(22, 0.33, 0.82, 0.88),
    _SlotSpec(24, 0.67, 0.80, 0.86, flipX: true),
    _SlotSpec(26, 0.16, 0.86, 0.92),
    _SlotSpec(29, 0.84, 0.80, 0.86, flipX: true),
    _SlotSpec(32, 0.46, 0.72, 0.76),
    _SlotSpec(35, 0.64, 0.69, 0.74, flipX: true),
    _SlotSpec(39, 0.22, 0.95, 1.06),
    _SlotSpec(43, 0.79, 0.95, 1.06, flipX: true),
    _SlotSpec(48, 0.37, 0.70, 0.74),
    _SlotSpec(53, 0.56, 0.63, 0.70, flipX: true),
    _SlotSpec(59, 0.11, 0.95, 1.04),
    _SlotSpec(65, 0.90, 0.95, 1.04, flipX: true),
    _SlotSpec(72, 0.44, 0.86, 0.92),
    _SlotSpec(79, 0.62, 0.92, 0.98, flipX: true),
    _SlotSpec(82, 0.44, 0.93, 1.00),
    _SlotSpec(86, 0.27, 0.65, 0.70),
    _SlotSpec(89, 0.68, 0.91, 0.96, flipX: true),
    _SlotSpec(92, 0.19, 0.90, 0.96),
    _SlotSpec(95, 0.77, 0.67, 0.72, flipX: true),
  ];

  static const List<_SlotSpec> _oasisTreasureSlots = [
    _SlotSpec(1, 0.24, 0.91, 0.94),
    _SlotSpec(2, 0.76, 0.91, 0.94, flipX: true),
    _SlotSpec(3, 0.12, 0.85, 0.88),
    _SlotSpec(4, 0.88, 0.84, 0.88, flipX: true),
    _SlotSpec(5, 0.41, 0.93, 0.98),
    _SlotSpec(6, 0.66, 0.82, 0.84, flipX: true),
    _SlotSpec(7, 0.33, 0.78, 0.82),
    _SlotSpec(8, 0.82, 0.96, 1.00, flipX: true),
    _SlotSpec(9, 0.18, 0.96, 1.00),
    _SlotSpec(10, 0.49, 0.87, 0.90, flipX: true),
    _SlotSpec(12, 0.71, 0.75, 0.78),
    _SlotSpec(14, 0.27, 0.73, 0.78, flipX: true),
    _SlotSpec(17, 0.93, 0.91, 0.92),
    _SlotSpec(20, 0.07, 0.91, 0.92, flipX: true),
    _SlotSpec(24, 0.38, 0.96, 1.00),
    _SlotSpec(29, 0.64, 0.96, 1.00, flipX: true),
    _SlotSpec(31, 0.45, 0.92, 0.94),
    _SlotSpec(34, 0.15, 0.77, 0.82),
    _SlotSpec(36, 0.68, 0.88, 0.92, flipX: true),
    _SlotSpec(38, 0.29, 0.87, 0.90),
    _SlotSpec(40, 0.84, 0.77, 0.82, flipX: true),
  ];

  static const List<_SlotSpec> _highlandPalmSlots = [
    _SlotSpec(1, 0.74, 0.60, 0.84),
    _SlotSpec(2, 0.86, 0.66, 0.92, flipX: true),
    _SlotSpec(3, 0.65, 0.58, 0.80),
    _SlotSpec(4, 0.92, 0.76, 1.00, flipX: true),
    _SlotSpec(5, 0.79, 0.73, 0.96),
    _SlotSpec(6, 0.88, 0.54, 0.76, flipX: true),
    _SlotSpec(7, 0.69, 0.82, 1.04),
    _SlotSpec(8, 0.84, 0.84, 1.08, flipX: true),
    _SlotSpec(9, 0.14, 0.66, 0.86),
    _SlotSpec(10, 0.08, 0.76, 0.96, flipX: true),
    _SlotSpec(11, 0.62, 0.70, 0.90),
    _SlotSpec(12, 0.77, 0.51, 0.72, flipX: true),
    _SlotSpec(13, 0.92, 0.88, 1.12),
    _SlotSpec(14, 0.21, 0.78, 0.98, flipX: true),
    _SlotSpec(15, 0.72, 0.50, 0.68),
    _SlotSpec(16, 0.28, 0.68, 0.84, flipX: true),
    _SlotSpec(18, 0.94, 0.61, 0.82),
    _SlotSpec(20, 0.63, 0.63, 0.82, flipX: true),
    _SlotSpec(22, 0.77, 0.67, 0.88),
    _SlotSpec(24, 0.89, 0.72, 0.94, flipX: true),
    _SlotSpec(26, 0.07, 0.61, 0.80),
    _SlotSpec(28, 0.68, 0.77, 0.96, flipX: true),
    _SlotSpec(30, 0.81, 0.78, 0.98),
    _SlotSpec(33, 0.94, 0.81, 1.02, flipX: true),
    _SlotSpec(36, 0.16, 0.72, 0.90),
    _SlotSpec(40, 0.74, 0.88, 1.10, flipX: true),
    _SlotSpec(44, 0.66, 0.52, 0.70),
    _SlotSpec(48, 0.85, 0.52, 0.70, flipX: true),
    _SlotSpec(50, 0.36, 0.57, 0.76),
    _SlotSpec(52, 0.12, 0.86, 1.08),
    _SlotSpec(54, 0.63, 0.55, 0.74, flipX: true),
    _SlotSpec(56, 0.34, 0.74, 0.92),
    _SlotSpec(58, 0.26, 0.85, 1.06, flipX: true),
    _SlotSpec(59, 0.82, 0.90, 1.08),
  ];

  static const List<_SlotSpec> _highlandTreeSlots = [
    _SlotSpec(1, 0.22, 0.59, 0.84),
    _SlotSpec(2, 0.12, 0.64, 0.92, flipX: true),
    _SlotSpec(3, 0.31, 0.63, 0.88),
    _SlotSpec(4, 0.07, 0.74, 1.00, flipX: true),
    _SlotSpec(5, 0.20, 0.73, 0.96),
    _SlotSpec(6, 0.28, 0.53, 0.74, flipX: true),
    _SlotSpec(7, 0.14, 0.82, 1.08),
    _SlotSpec(8, 0.29, 0.79, 1.02, flipX: true),
    _SlotSpec(9, 0.09, 0.56, 0.80),
    _SlotSpec(10, 0.35, 0.70, 0.90, flipX: true),
    _SlotSpec(11, 0.18, 0.50, 0.72),
    _SlotSpec(12, 0.67, 0.65, 0.86, flipX: true),
    _SlotSpec(13, 0.09, 0.87, 1.12),
    _SlotSpec(14, 0.24, 0.86, 1.10, flipX: true),
    _SlotSpec(15, 0.76, 0.69, 0.88),
    _SlotSpec(17, 0.05, 0.68, 0.88, flipX: true),
    _SlotSpec(19, 0.34, 0.58, 0.78),
    _SlotSpec(21, 0.16, 0.68, 0.88, flipX: true),
    _SlotSpec(23, 0.25, 0.75, 0.96),
    _SlotSpec(25, 0.37, 0.82, 1.00, flipX: true),
    _SlotSpec(28, 0.06, 0.82, 1.02),
    _SlotSpec(31, 0.23, 0.51, 0.70, flipX: true),
    _SlotSpec(34, 0.71, 0.57, 0.76),
    _SlotSpec(38, 0.83, 0.65, 0.84, flipX: true),
    _SlotSpec(42, 0.15, 0.88, 1.12),
    _SlotSpec(46, 0.31, 0.88, 1.10, flipX: true),
    _SlotSpec(48, 0.60, 0.65, 0.82),
    _SlotSpec(50, 0.12, 0.52, 0.70),
    _SlotSpec(52, 0.40, 0.67, 0.84, flipX: true),
    _SlotSpec(55, 0.64, 0.77, 0.96, flipX: true),
    _SlotSpec(57, 0.86, 0.86, 1.06),
  ];

  static const List<_SlotSpec> _highlandRoseSlots = [
    _SlotSpec(1, 0.34, 0.86, 0.94),
    _SlotSpec(2, 0.66, 0.86, 0.94, flipX: true),
    _SlotSpec(3, 0.21, 0.90, 1.00),
    _SlotSpec(4, 0.79, 0.90, 1.00, flipX: true),
    _SlotSpec(5, 0.37, 0.74, 0.80),
    _SlotSpec(6, 0.63, 0.74, 0.80, flipX: true),
    _SlotSpec(7, 0.11, 0.84, 0.90),
    _SlotSpec(8, 0.89, 0.84, 0.90, flipX: true),
    _SlotSpec(9, 0.27, 0.77, 0.82),
    _SlotSpec(10, 0.73, 0.77, 0.82, flipX: true),
    _SlotSpec(11, 0.39, 0.95, 1.04),
    _SlotSpec(12, 0.61, 0.95, 1.04, flipX: true),
    _SlotSpec(13, 0.15, 0.95, 1.06),
    _SlotSpec(14, 0.85, 0.95, 1.06, flipX: true),
    _SlotSpec(15, 0.18, 0.70, 0.74),
    _SlotSpec(16, 0.82, 0.70, 0.74, flipX: true),
    _SlotSpec(17, 0.32, 0.66, 0.70),
    _SlotSpec(18, 0.68, 0.66, 0.70, flipX: true),
    _SlotSpec(19, 0.27, 0.95, 1.06),
    _SlotSpec(20, 0.73, 0.95, 1.06, flipX: true),
    _SlotSpec(22, 0.36, 0.80, 0.86),
    _SlotSpec(24, 0.64, 0.80, 0.86, flipX: true),
    _SlotSpec(26, 0.23, 0.84, 0.90),
    _SlotSpec(29, 0.77, 0.84, 0.90, flipX: true),
    _SlotSpec(32, 0.07, 0.91, 0.98),
    _SlotSpec(35, 0.93, 0.91, 0.98, flipX: true),
    _SlotSpec(39, 0.30, 0.91, 0.98),
    _SlotSpec(43, 0.70, 0.91, 0.98, flipX: true),
    _SlotSpec(48, 0.12, 0.75, 0.78),
    _SlotSpec(53, 0.88, 0.75, 0.78, flipX: true),
    _SlotSpec(59, 0.21, 0.65, 0.70),
    _SlotSpec(65, 0.79, 0.65, 0.70, flipX: true),
    _SlotSpec(72, 0.35, 0.96, 1.06),
    _SlotSpec(79, 0.65, 0.96, 1.06, flipX: true),
    _SlotSpec(82, 0.39, 0.88, 0.94),
    _SlotSpec(86, 0.09, 0.96, 1.06),
    _SlotSpec(89, 0.61, 0.88, 0.94, flipX: true),
    _SlotSpec(92, 0.33, 0.72, 0.78),
    _SlotSpec(95, 0.91, 0.96, 1.06, flipX: true),
  ];

  static const List<_SlotSpec> _highlandTreasureSlots = [
    _SlotSpec(1, 0.36, 0.90, 0.92),
    _SlotSpec(2, 0.64, 0.90, 0.92, flipX: true),
    _SlotSpec(3, 0.22, 0.87, 0.90),
    _SlotSpec(4, 0.78, 0.87, 0.90, flipX: true),
    _SlotSpec(5, 0.10, 0.92, 0.96),
    _SlotSpec(6, 0.90, 0.92, 0.96, flipX: true),
    _SlotSpec(7, 0.60, 0.80, 0.82),
    _SlotSpec(8, 0.40, 0.80, 0.82, flipX: true),
    _SlotSpec(9, 0.28, 0.95, 1.00),
    _SlotSpec(10, 0.72, 0.95, 1.00, flipX: true),
    _SlotSpec(12, 0.16, 0.82, 0.84),
    _SlotSpec(14, 0.84, 0.82, 0.84, flipX: true),
    _SlotSpec(17, 0.36, 0.74, 0.78),
    _SlotSpec(20, 0.64, 0.74, 0.78, flipX: true),
    _SlotSpec(24, 0.18, 0.96, 1.00),
    _SlotSpec(29, 0.82, 0.96, 1.00, flipX: true),
    _SlotSpec(31, 0.39, 0.91, 0.94),
    _SlotSpec(34, 0.08, 0.82, 0.84),
    _SlotSpec(36, 0.61, 0.91, 0.94, flipX: true),
    _SlotSpec(38, 0.19, 0.76, 0.80),
    _SlotSpec(40, 0.92, 0.82, 0.84, flipX: true),
  ];

  static const List<_SlotSpec> _terracePalmSlots = [
    _SlotSpec(1, 0.19, 0.56, 0.78),
    _SlotSpec(2, 0.81, 0.56, 0.78, flipX: true),
    _SlotSpec(3, 0.11, 0.63, 0.88),
    _SlotSpec(4, 0.89, 0.63, 0.88, flipX: true),
    _SlotSpec(5, 0.27, 0.62, 0.84),
    _SlotSpec(6, 0.73, 0.62, 0.84, flipX: true),
    _SlotSpec(7, 0.08, 0.73, 0.98),
    _SlotSpec(8, 0.92, 0.73, 0.98, flipX: true),
    _SlotSpec(9, 0.22, 0.73, 0.94),
    _SlotSpec(10, 0.78, 0.73, 0.94, flipX: true),
    _SlotSpec(11, 0.14, 0.51, 0.70),
    _SlotSpec(12, 0.86, 0.51, 0.70, flipX: true),
    _SlotSpec(13, 0.13, 0.83, 1.08),
    _SlotSpec(14, 0.87, 0.83, 1.08, flipX: true),
    _SlotSpec(15, 0.30, 0.54, 0.74),
    _SlotSpec(16, 0.70, 0.54, 0.74, flipX: true),
    _SlotSpec(18, 0.06, 0.58, 0.80),
    _SlotSpec(20, 0.94, 0.58, 0.80, flipX: true),
    _SlotSpec(22, 0.25, 0.67, 0.86),
    _SlotSpec(24, 0.75, 0.67, 0.86, flipX: true),
    _SlotSpec(26, 0.07, 0.81, 1.04),
    _SlotSpec(28, 0.93, 0.81, 1.04, flipX: true),
    _SlotSpec(30, 0.24, 0.84, 1.06),
    _SlotSpec(33, 0.76, 0.84, 1.06, flipX: true),
    _SlotSpec(36, 0.18, 0.62, 0.82),
    _SlotSpec(40, 0.82, 0.62, 0.82, flipX: true),
    _SlotSpec(44, 0.09, 0.69, 0.90),
    _SlotSpec(48, 0.91, 0.69, 0.90, flipX: true),
    _SlotSpec(50, 0.38, 0.59, 0.78),
    _SlotSpec(52, 0.17, 0.87, 1.12),
    _SlotSpec(54, 0.62, 0.59, 0.78, flipX: true),
    _SlotSpec(56, 0.39, 0.71, 0.90),
    _SlotSpec(58, 0.83, 0.87, 1.12, flipX: true),
    _SlotSpec(59, 0.61, 0.71, 0.90),
  ];

  static const List<_SlotSpec> _terraceTreeSlots = [
    _SlotSpec(1, 0.25, 0.69, 0.88),
    _SlotSpec(2, 0.75, 0.69, 0.88, flipX: true),
    _SlotSpec(3, 0.16, 0.76, 0.96),
    _SlotSpec(4, 0.84, 0.76, 0.96, flipX: true),
    _SlotSpec(5, 0.33, 0.60, 0.78),
    _SlotSpec(6, 0.67, 0.60, 0.78, flipX: true),
    _SlotSpec(7, 0.21, 0.83, 1.02),
    _SlotSpec(8, 0.79, 0.83, 1.02, flipX: true),
    _SlotSpec(9, 0.09, 0.66, 0.86),
    _SlotSpec(10, 0.91, 0.66, 0.86, flipX: true),
    _SlotSpec(11, 0.29, 0.77, 0.94),
    _SlotSpec(12, 0.71, 0.77, 0.94, flipX: true),
    _SlotSpec(13, 0.08, 0.86, 1.08),
    _SlotSpec(14, 0.92, 0.86, 1.08, flipX: true),
    _SlotSpec(15, 0.36, 0.55, 0.72),
    _SlotSpec(17, 0.64, 0.55, 0.72, flipX: true),
    _SlotSpec(19, 0.19, 0.61, 0.80),
    _SlotSpec(21, 0.81, 0.61, 0.80, flipX: true),
    _SlotSpec(23, 0.34, 0.67, 0.84),
    _SlotSpec(25, 0.66, 0.67, 0.84, flipX: true),
    _SlotSpec(28, 0.12, 0.79, 0.98),
    _SlotSpec(31, 0.88, 0.79, 0.98, flipX: true),
    _SlotSpec(34, 0.28, 0.87, 1.06),
    _SlotSpec(38, 0.72, 0.87, 1.06, flipX: true),
    _SlotSpec(42, 0.05, 0.75, 0.94),
    _SlotSpec(46, 0.95, 0.75, 0.94, flipX: true),
    _SlotSpec(48, 0.40, 0.69, 0.86),
    _SlotSpec(50, 0.23, 0.53, 0.70),
    _SlotSpec(52, 0.60, 0.69, 0.86, flipX: true),
    _SlotSpec(55, 0.77, 0.53, 0.70, flipX: true),
    _SlotSpec(57, 0.37, 0.85, 1.02),
  ];

  static const List<_SlotSpec> _terraceRoseSlots = [
    _SlotSpec(1, 0.37, 0.82, 0.90),
    _SlotSpec(2, 0.63, 0.82, 0.90, flipX: true),
    _SlotSpec(3, 0.34, 0.92, 1.02),
    _SlotSpec(4, 0.66, 0.92, 1.02, flipX: true),
    _SlotSpec(5, 0.39, 0.70, 0.76),
    _SlotSpec(6, 0.61, 0.70, 0.76, flipX: true),
    _SlotSpec(7, 0.24, 0.90, 0.98),
    _SlotSpec(8, 0.76, 0.90, 0.98, flipX: true),
    _SlotSpec(9, 0.14, 0.92, 1.00),
    _SlotSpec(10, 0.86, 0.92, 1.00, flipX: true),
    _SlotSpec(11, 0.31, 0.76, 0.82),
    _SlotSpec(12, 0.69, 0.76, 0.82, flipX: true),
    _SlotSpec(13, 0.42, 0.64, 0.70),
    _SlotSpec(14, 0.58, 0.64, 0.70, flipX: true),
    _SlotSpec(15, 0.21, 0.68, 0.74),
    _SlotSpec(16, 0.79, 0.68, 0.74, flipX: true),
    _SlotSpec(17, 0.11, 0.82, 0.88),
    _SlotSpec(18, 0.89, 0.82, 0.88, flipX: true),
    _SlotSpec(19, 0.30, 0.95, 1.05),
    _SlotSpec(20, 0.70, 0.95, 1.05, flipX: true),
    _SlotSpec(22, 0.38, 0.88, 0.94),
    _SlotSpec(24, 0.62, 0.88, 0.94, flipX: true),
    _SlotSpec(26, 0.26, 0.81, 0.86),
    _SlotSpec(29, 0.74, 0.81, 0.86, flipX: true),
    _SlotSpec(32, 0.17, 0.85, 0.90),
    _SlotSpec(35, 0.83, 0.85, 0.90, flipX: true),
    _SlotSpec(39, 0.07, 0.92, 0.96),
    _SlotSpec(43, 0.93, 0.92, 0.96, flipX: true),
    _SlotSpec(48, 0.35, 0.66, 0.70),
    _SlotSpec(53, 0.65, 0.66, 0.70, flipX: true),
    _SlotSpec(59, 0.21, 0.96, 1.05),
    _SlotSpec(65, 0.79, 0.96, 1.05, flipX: true),
    _SlotSpec(72, 0.14, 0.72, 0.76),
    _SlotSpec(79, 0.86, 0.72, 0.76, flipX: true),
    _SlotSpec(82, 0.28, 0.85, 0.90),
    _SlotSpec(86, 0.40, 0.96, 1.05),
    _SlotSpec(89, 0.72, 0.85, 0.90, flipX: true),
    _SlotSpec(92, 0.16, 0.78, 0.84),
    _SlotSpec(95, 0.60, 0.96, 1.05, flipX: true),
  ];

  static const List<_SlotSpec> _terraceTreasureSlots = [
    _SlotSpec(1, 0.36, 0.87, 0.90),
    _SlotSpec(2, 0.64, 0.87, 0.90, flipX: true),
    _SlotSpec(3, 0.25, 0.84, 0.88),
    _SlotSpec(4, 0.75, 0.84, 0.88, flipX: true),
    _SlotSpec(5, 0.16, 0.94, 0.96),
    _SlotSpec(6, 0.84, 0.94, 0.96, flipX: true),
    _SlotSpec(7, 0.62, 0.76, 0.80),
    _SlotSpec(8, 0.38, 0.76, 0.80, flipX: true),
    _SlotSpec(9, 0.28, 0.95, 1.00),
    _SlotSpec(10, 0.72, 0.95, 1.00, flipX: true),
    _SlotSpec(12, 0.12, 0.86, 0.88),
    _SlotSpec(14, 0.88, 0.86, 0.88, flipX: true),
    _SlotSpec(17, 0.40, 0.94, 0.96),
    _SlotSpec(20, 0.60, 0.94, 0.96, flipX: true),
    _SlotSpec(24, 0.21, 0.78, 0.82),
    _SlotSpec(29, 0.79, 0.78, 0.82, flipX: true),
    _SlotSpec(31, 0.36, 0.71, 0.76),
    _SlotSpec(34, 0.08, 0.95, 0.98),
    _SlotSpec(36, 0.64, 0.71, 0.76, flipX: true),
    _SlotSpec(38, 0.19, 0.91, 0.94),
    _SlotSpec(40, 0.92, 0.95, 0.98, flipX: true),
  ];

  late final AnimationController _ambientController;
  late final AnimationController _waterController;
  late final AnimationController _burstController;
  bool _precached = false;
  final Set<String> _warmedAssetKeys = <String>{};
  DhikrGardenProfile? _cachedSourceProfile;
  int _cachedRealmNumber = -1;
  bool _cachedIsExpanded = false;
  int? _cachedPackRealm;
  String? _cachedPackFile;
  bool _cachedIsV3Ready = false;
  DhikrGardenProfile? _cachedEffectiveProfile;
  List<_GardenSpritePlacement>? _cachedPlacements;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    GardenThemePackService.instance.packVersionNotifier
        .addListener(_onPackVersionChanged);
    unawaited(
      GardenThemePackService.instance.ensureRealmDownloaded(widget.realmNumber),
    );
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 7),
      animationBehavior: AnimationBehavior.preserve,
    );
    _waterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
      animationBehavior: AnimationBehavior.preserve,
    );
    if (widget.isActive) {
      _ambientController.repeat(reverse: true);
      _waterController.repeat();
    }
    _burstController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
      animationBehavior: AnimationBehavior.preserve,
    )..addStatusListener(_onBurstStatusChanged);
  }

  void _onBurstStatusChanged(AnimationStatus status) {
    if (!mounted) return;
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      setState(() {});
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_precached) return;
    _precached = true;
    _warmGardenAssets();
  }

  void _onPackVersionChanged() {
    if (!mounted) return;
    _warmGardenAssets();
    setState(() {});
  }

  @override
  void didUpdateWidget(covariant GardenSceneCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive) {
      if (widget.isActive) {
        if (!_ambientController.isAnimating) {
          _ambientController.repeat(reverse: true);
        }
        if (!_waterController.isAnimating) {
          _waterController.repeat();
        }
      } else {
        _ambientController.stop();
        _waterController.stop();
        if (_burstController.isAnimating) {
          _burstController.reset();
        }
      }
    }
    if (widget.isActive &&
        widget.burstNonce != oldWidget.burstNonce &&
        widget.burstNonce > 0) {
      _burstController.forward(from: 0);
    }
    if (widget.realmNumber != oldWidget.realmNumber) {
      unawaited(
        GardenThemePackService.instance
            .ensureRealmDownloaded(widget.realmNumber),
      );
    }
    if (widget.realmNumber != oldWidget.realmNumber ||
        widget.moodOverride != oldWidget.moodOverride ||
        widget.profile.totalPlantings != oldWidget.profile.totalPlantings ||
        widget.profile.riverTier != oldWidget.profile.riverTier ||
        widget.profile.palacesCount != oldWidget.profile.palacesCount) {
      _warmGardenAssets();
    }
  }

  @override
  void didHaveMemoryPressure() {
    _precached = false;
    _warmedAssetKeys.clear();
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _precached = true;
      _warmGardenAssets();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(
        GardenThemePackService.instance
            .syncForUnlockedRealms(widget.profile.unlockedRealmsCount),
      );
      _warmGardenAssets();
    }
  }

  (File?, GardenRealmPackEntry?) _resolveActiveCloudPack() {
    final file = GardenThemePackService.instance
        .cachedBackgroundFileFor(widget.realmNumber);
    if (file == null) return (null, null);
    final entry = GardenThemePackService.instance.entryFor(widget.realmNumber);
    if (entry == null) return (null, null);
    return (file, entry);
  }

  (DhikrGardenProfile, List<_GardenSpritePlacement>) _resolveCachedScene(
    GardenRealmPackEntry? activePack,
  ) {
    const isExpanded = true;
    final packRealm = activePack?.realm;
    final packFile = activePack?.file;
    final isV3Ready = activePack != null &&
        activePack.isV3Sprites &&
        GardenThemePackService.instance.isSpritePackReady(activePack.spritePack);
    if (identical(widget.profile, _cachedSourceProfile) &&
        widget.realmNumber == _cachedRealmNumber &&
        isExpanded == _cachedIsExpanded &&
        packRealm == _cachedPackRealm &&
        packFile == _cachedPackFile &&
        isV3Ready == _cachedIsV3Ready &&
        _cachedEffectiveProfile != null &&
        _cachedPlacements != null) {
      return (_cachedEffectiveProfile!, _cachedPlacements!);
    }
    final effectiveProfile = widget.profile.forRealm(widget.realmNumber);
    final placements = _buildPlacements(
      effectiveProfile,
      activePack: activePack,
      isExpanded: isExpanded,
    );
    _cachedSourceProfile = widget.profile;
    _cachedRealmNumber = widget.realmNumber;
    _cachedIsExpanded = isExpanded;
    _cachedPackRealm = packRealm;
    _cachedPackFile = packFile;
    _cachedIsV3Ready = isV3Ready;
    _cachedEffectiveProfile = effectiveProfile;
    _cachedPlacements = placements;
    return (effectiveProfile, placements);
  }

  void _warmGardenAssets() {
    if (!mounted) return;
    final mood = _resolveTimeMood();
    final (cachedBgFile, activePack) = _resolveActiveCloudPack();
    final (effectiveProfile, placements) = _resolveCachedScene(activePack);
    final activeBg = _bgAssetFor(mood);
    final activeBgKey = cachedBgFile != null
        ? 'bg:${cachedBgFile.path}'
        : 'bg:$activeBg';
    if (_warmedAssetKeys.add(activeBgKey)) {
      final ImageProvider<Object> activeBgProvider;
      if (cachedBgFile != null) {
        activeBgProvider = FileImage(cachedBgFile);
      } else {
        activeBgProvider = AssetImage(activeBg);
      }
      precacheImage(
        ResizeImage.resizeIfNeeded(_bgCacheWidth, null, activeBgProvider),
        context,
        onError: (_, __) => _warmedAssetKeys.remove(activeBgKey),
      );
    }

    final isV3RiverReady = activePack != null &&
        activePack.isV3Sprites &&
        activePack.riverSprite.isNotEmpty &&
        GardenThemePackService.instance.isSpritePackReady(activePack.spritePack);
    final neededSprites = <String>{
      if (effectiveProfile.riverTier > 0)
        isV3RiverReady
            ? 'cloud:${activePack.spritePack}:${activePack.riverSprite}'
            : _spriteRiverStream,
      if (effectiveProfile.salawatRosesCount >= 15) _spriteParadiseDove,
      ...placements.map((p) => p.assetPath),
    };
    for (final path in neededSprites) {
      final parsedCloud = _parseCloudSprite(path);
      final cloudFile = parsedCloud == null
          ? null
          : GardenThemePackService.instance
              .cachedSpriteFileFor(parsedCloud.$1, parsedCloud.$2);
      final spriteKey = cloudFile != null ? 'sp:${cloudFile.path}' : 'sp:$path';
      if (!_warmedAssetKeys.add(spriteKey)) continue;
      final ImageProvider<Object> provider;
      if (cloudFile != null) {
        provider = FileImage(cloudFile);
      } else {
        provider = AssetImage(_v3FallbackAssets[path] ?? path);
      }
      precacheImage(
        ResizeImage.resizeIfNeeded(
          _cacheWidthForSprite(path),
          null,
          provider,
        ),
        context,
        onError: (_, __) => _warmedAssetKeys.remove(spriteKey),
      );
    }

    if (widget.profile.unlockedRealmsCount > 1) {
      final neighborRealms = <int>[
        if (widget.realmNumber > 1) widget.realmNumber - 1,
        if (widget.realmNumber < widget.profile.unlockedRealmsCount)
          widget.realmNumber + 1,
      ];
      for (final neighbor in neighborRealms) {
        final neighborFile =
            GardenThemePackService.instance.cachedBackgroundFileFor(neighbor);
        if (neighborFile != null) {
          final nKey = 'bg:${neighborFile.path}';
          if (_warmedAssetKeys.add(nKey)) {
            precacheImage(
              ResizeImage.resizeIfNeeded(
                _bgCacheWidth,
                null,
                FileImage(neighborFile),
              ),
              context,
              onError: (_, __) => _warmedAssetKeys.remove(nKey),
            );
          }
        } else {
          final neighborBiomeIdx =
              neighbor >= 20 ? 4 + ((neighbor - 20) % 3) : 4;
          final neighborBg = _bgAssetForBiome(neighborBiomeIdx, mood);
          if (neighborBg != activeBg) {
            final nKey = 'bg:$neighborBg';
            if (_warmedAssetKeys.add(nKey)) {
              precacheImage(
                ResizeImage.resizeIfNeeded(
                  _bgCacheWidth,
                  null,
                  AssetImage(neighborBg),
                ),
                context,
                onError: (_, __) => _warmedAssetKeys.remove(nKey),
              );
            }
          }
        }
      }
    }
  }

  @override
  void dispose() {
    GardenThemePackService.instance.packVersionNotifier
        .removeListener(_onPackVersionChanged);
    WidgetsBinding.instance.removeObserver(this);
    _ambientController.dispose();
    _waterController.dispose();
    _burstController.dispose();
    super.dispose();
  }

  GardenTimeMood _resolveTimeMood() {
    if (widget.moodOverride != null) return widget.moodOverride!;
    final hour = DateTime.now().hour;
    if (hour >= 4 && hour < 7) return GardenTimeMood.fajr;
    if (hour >= 7 && hour < 17) return GardenTimeMood.day;
    if (hour >= 17 && hour < 20) return GardenTimeMood.sunset;
    return GardenTimeMood.night;
  }

  static const List<String> _extraBiomes = [
    'assets/images/garden/garden_biome_oasis.webp',
    'assets/images/garden/garden_biome_highland.webp',
    'assets/images/garden/garden_biome_celestial.webp',
  ];

  static const List<String> _royalBiomes = [
    'assets/images/garden/r20/bg_r20_sapphire.webp',
    'assets/images/garden/r20/bg_r20_coral_sunset.webp',
    'assets/images/garden/r20/bg_r20_moonlight_jade.webp',
  ];

  static const List<_SlotSpec> _r20PalmSlots = [
    _SlotSpec(1, 0.88, 0.60, 0.86, flipX: true),
    _SlotSpec(2, 0.08, 0.64, 0.90),
    _SlotSpec(3, 0.82, 0.72, 0.96, flipX: true),
    _SlotSpec(4, 0.14, 0.76, 1.00),
    _SlotSpec(5, 0.93, 0.78, 1.06, flipX: true),
    _SlotSpec(6, 0.05, 0.82, 1.08),
    _SlotSpec(7, 0.76, 0.58, 0.80, flipX: true),
    _SlotSpec(8, 0.21, 0.59, 0.82),
    _SlotSpec(9, 0.86, 0.88, 1.12, flipX: true),
    _SlotSpec(10, 0.12, 0.90, 1.14),
    _SlotSpec(11, 0.70, 0.66, 0.88, flipX: true),
    _SlotSpec(12, 0.27, 0.68, 0.90),
    _SlotSpec(13, 0.95, 0.66, 0.90, flipX: true),
    _SlotSpec(14, 0.04, 0.56, 0.76),
    _SlotSpec(16, 0.79, 0.81, 1.02, flipX: true),
    _SlotSpec(18, 0.22, 0.84, 1.04),
    _SlotSpec(20, 0.68, 0.54, 0.74, flipX: true),
    _SlotSpec(22, 0.30, 0.56, 0.76),
    _SlotSpec(24, 0.91, 0.93, 1.14, flipX: true),
    _SlotSpec(26, 0.18, 0.69, 0.90),
    _SlotSpec(28, 0.84, 0.54, 0.74, flipX: true),
    _SlotSpec(30, 0.09, 0.72, 0.94),
    _SlotSpec(33, 0.74, 0.76, 0.94, flipX: true),
    _SlotSpec(36, 0.26, 0.79, 0.96),
    _SlotSpec(40, 0.94, 0.54, 0.72, flipX: true),
    _SlotSpec(44, 0.16, 0.54, 0.72),
    _SlotSpec(48, 0.71, 0.89, 1.08, flipX: true),
    _SlotSpec(52, 0.28, 0.91, 1.10),
    _SlotSpec(56, 0.87, 0.74, 0.96, flipX: true),
    _SlotSpec(59, 0.06, 0.93, 1.12),
  ];

  static const List<_SlotSpec> _r20TreeSlots = [
    _SlotSpec(1, 0.16, 0.63, 0.88),
    _SlotSpec(2, 0.84, 0.64, 0.88, flipX: true),
    _SlotSpec(3, 0.24, 0.73, 0.94),
    _SlotSpec(4, 0.76, 0.74, 0.94, flipX: true),
    _SlotSpec(5, 0.10, 0.77, 1.00),
    _SlotSpec(6, 0.90, 0.79, 1.00, flipX: true),
    _SlotSpec(7, 0.31, 0.63, 0.82),
    _SlotSpec(8, 0.69, 0.63, 0.82, flipX: true),
    _SlotSpec(9, 0.20, 0.86, 1.06),
    _SlotSpec(10, 0.80, 0.86, 1.06, flipX: true),
    _SlotSpec(12, 0.06, 0.68, 0.88),
    _SlotSpec(14, 0.94, 0.69, 0.88, flipX: true),
    _SlotSpec(16, 0.34, 0.74, 0.92),
    _SlotSpec(18, 0.66, 0.76, 0.92, flipX: true),
    _SlotSpec(21, 0.14, 0.56, 0.74),
    _SlotSpec(24, 0.86, 0.56, 0.74, flipX: true),
    _SlotSpec(27, 0.27, 0.85, 1.02),
    _SlotSpec(30, 0.73, 0.85, 1.02, flipX: true),
    _SlotSpec(34, 0.09, 0.89, 1.08),
    _SlotSpec(38, 0.91, 0.89, 1.08, flipX: true),
    _SlotSpec(42, 0.33, 0.58, 0.76),
    _SlotSpec(46, 0.67, 0.58, 0.76, flipX: true),
    _SlotSpec(50, 0.22, 0.78, 0.96),
  ];

  static const List<_SlotSpec> _r20RoseSlots = [
    _SlotSpec(1, 0.31, 0.84, 0.98),
    _SlotSpec(2, 0.69, 0.84, 0.98, flipX: true),
    _SlotSpec(3, 0.22, 0.92, 1.08),
    _SlotSpec(4, 0.78, 0.92, 1.08, flipX: true),
    _SlotSpec(5, 0.13, 0.86, 1.00),
    _SlotSpec(6, 0.87, 0.86, 1.00, flipX: true),
    _SlotSpec(7, 0.35, 0.70, 0.84),
    _SlotSpec(8, 0.65, 0.70, 0.84, flipX: true),
    _SlotSpec(9, 0.25, 0.78, 0.90),
    _SlotSpec(10, 0.75, 0.78, 0.90, flipX: true),
    _SlotSpec(12, 0.07, 0.94, 1.10),
    _SlotSpec(14, 0.93, 0.94, 1.10, flipX: true),
    _SlotSpec(16, 0.42, 0.89, 1.00),
    _SlotSpec(18, 0.58, 0.89, 1.00, flipX: true),
    _SlotSpec(20, 0.18, 0.72, 0.84),
    _SlotSpec(22, 0.82, 0.72, 0.84, flipX: true),
    _SlotSpec(25, 0.30, 0.95, 1.10),
    _SlotSpec(28, 0.70, 0.95, 1.10, flipX: true),
    _SlotSpec(32, 0.12, 0.76, 0.88),
    _SlotSpec(36, 0.88, 0.76, 0.88, flipX: true),
    _SlotSpec(40, 0.37, 0.79, 0.92),
    _SlotSpec(44, 0.63, 0.79, 0.92, flipX: true),
    _SlotSpec(48, 0.24, 0.67, 0.78),
    _SlotSpec(52, 0.76, 0.67, 0.78, flipX: true),
    _SlotSpec(58, 0.16, 0.96, 1.12),
    _SlotSpec(64, 0.84, 0.96, 1.12, flipX: true),
    _SlotSpec(70, 0.41, 0.95, 1.08),
    _SlotSpec(76, 0.59, 0.95, 1.08, flipX: true),
  ];

  static const List<_SlotSpec> _r20TreasureSlots = [
    _SlotSpec(1, 0.26, 0.89, 0.96),
    _SlotSpec(2, 0.74, 0.89, 0.96, flipX: true),
    _SlotSpec(3, 0.16, 0.93, 1.00),
    _SlotSpec(4, 0.84, 0.93, 1.00, flipX: true),
    _SlotSpec(5, 0.33, 0.78, 0.88),
    _SlotSpec(6, 0.67, 0.78, 0.88, flipX: true),
    _SlotSpec(7, 0.09, 0.88, 0.94),
    _SlotSpec(8, 0.91, 0.88, 0.94, flipX: true),
    _SlotSpec(10, 0.21, 0.81, 0.88),
    _SlotSpec(12, 0.79, 0.81, 0.88, flipX: true),
    _SlotSpec(15, 0.36, 0.94, 1.02),
    _SlotSpec(18, 0.64, 0.94, 1.02, flipX: true),
    _SlotSpec(22, 0.14, 0.75, 0.84),
    _SlotSpec(26, 0.86, 0.75, 0.84, flipX: true),
    _SlotSpec(30, 0.29, 0.69, 0.78),
    _SlotSpec(34, 0.71, 0.69, 0.78, flipX: true),
    _SlotSpec(38, 0.07, 0.95, 1.02),
    _SlotSpec(40, 0.93, 0.95, 1.02, flipX: true),
  ];

  int get _biomeIndex {
    if (widget.realmNumber >= 20) {
      return 4 + ((widget.realmNumber - 20) % 3);
    }
    return 4;
  }

  String _bgAssetForBiome(int biomeIdx, GardenTimeMood mood) {
    if (biomeIdx >= 4) {
      return _royalBiomes[(biomeIdx - 4).clamp(0, _royalBiomes.length - 1)];
    }
    if (biomeIdx > 0) {
      return _extraBiomes[biomeIdx - 1];
    }
    return GardenThemePackService.fallbackAsset;
  }

  String _bgAssetFor(GardenTimeMood mood) => _bgAssetForBiome(_biomeIndex, mood);

  double _palaceCenterXFor(int biomeIdx, [GardenRealmPackEntry? activePack]) =>
      0.50;

  double _riverCenterXFor(int biomeIdx, [GardenRealmPackEntry? activePack]) {
    if (activePack != null) return activePack.riverX;
    return switch (biomeIdx) {
      1 => 0.56,
      4 => 0.60,
      5 => 0.38,
      _ => 0.50,
    };
  }

  Offset _floralArchAnchorFor(
    int biomeIdx, [
    GardenRealmPackEntry? activePack,
  ]) {
    final riverX = _riverCenterXFor(biomeIdx, activePack);
    final isRoyal =
        activePack != null ? activePack.usesRoyalStructures : biomeIdx >= 4;
    final double x = riverX <= 0.46 ? 0.86 : 0.14;
    final double y = isRoyal ? 0.72 : (biomeIdx == 1 ? 0.70 : 0.71);
    return Offset(x, y);
  }

  GardenElementZone _hitZone(
    Offset local,
    Size size,
    DhikrGardenProfile effective,
    GardenRealmPackEntry? activePack,
  ) {
    final nx = (local.dx / size.width).clamp(0.0, 1.0);
    final ny = (local.dy / size.height).clamp(0.0, 1.0);
    final biomeIdx = _biomeIndex;
    final riverX = _riverCenterXFor(biomeIdx, activePack);

    if (effective.hasActiveKahfLight && ny < 0.22 && nx > 0.30 && nx < 0.70) {
      return GardenElementZone.light;
    }
    final palaceCx = _palaceCenterXFor(biomeIdx, activePack);
    final archAnchor = _floralArchAnchorFor(biomeIdx, activePack);
    if ((effective.salawatRosesCount >= 15 || effective.palacesCount >= 5) &&
        (nx - archAnchor.dx).abs() < 0.095 &&
        ny >= archAnchor.dy - 0.22 &&
        ny <= archAnchor.dy + 0.03) {
      return GardenElementZone.floralArch;
    }
    final bool hasL1 = effective.palacesCount >= 2 ||
        effective.palmsCount >= 10 ||
        effective.nightLanternsCount >= 1 ||
        effective.totalPlantings >= 25;
    final bool hasL2 = effective.palacesCount >= 8 ||
        effective.palmsCount >= 28 ||
        effective.totalPlantings >= 60;
    final l1X = (activePack != null || biomeIdx >= 4)
        ? (palaceCx - 0.14).clamp(0.10, 0.45)
        : (biomeIdx == 1 ? 0.24 : 0.39);
    final l2X = (activePack != null || biomeIdx >= 4)
        ? (palaceCx + 0.14).clamp(0.55, 0.90)
        : (biomeIdx == 1 ? 0.50 : 0.61);
    final l1Y = biomeIdx == 1 ? 0.59 : ((activePack != null || biomeIdx >= 4) ? 0.60 : 0.58);
    final l2Y = biomeIdx == 1 ? 0.60 : ((activePack != null || biomeIdx >= 4) ? 0.60 : 0.58);
    if ((hasL1 && (nx - l1X).abs() < 0.045 && ny >= l1Y - 0.18 && ny <= l1Y + 0.03) ||
        (hasL2 && (nx - l2X).abs() < 0.045 && ny >= l2Y - 0.18 && ny <= l2Y + 0.03)) {
      return GardenElementZone.lantern;
    }
    if (activePack == null &&
        biomeIdx == 2 &&
        effective.riverTier > 0 &&
        (nx - 0.50).abs() < 0.14 &&
        ny >= 0.45 &&
        ny <= 0.82) {
      return GardenElementZone.waterfall;
    }
    final f1X = activePack != null
        ? (riverX > 0.50 ? 0.22 : 0.78)
        : (biomeIdx >= 4
            ? (biomeIdx == 4 ? 0.24 : (biomeIdx == 5 ? 0.78 : 0.22))
            : (biomeIdx == 1 ? 0.28 : (biomeIdx == 2 ? 0.20 : 0.66)));
    final f1Y = (activePack != null || biomeIdx >= 4)
        ? 0.82
        : (biomeIdx == 1 ? 0.82 : (biomeIdx == 2 ? 0.80 : 0.90));
    final f2X = activePack != null
        ? (riverX > 0.50 ? 0.80 : 0.20)
        : (biomeIdx >= 4
            ? (biomeIdx == 4 ? 0.82 : (biomeIdx == 5 ? 0.20 : 0.78))
            : (biomeIdx == 1 ? 0.81 : (biomeIdx == 2 ? 0.80 : 0.37)));
    final f2Y = (activePack != null || biomeIdx >= 4)
        ? 0.84
        : (biomeIdx == 1 || biomeIdx == 2 ? 0.82 : 0.82);
    if (effective.fountainsCount >= 1 &&
        ny >= f1Y - 0.19 &&
        ny <= f1Y + 0.03 &&
        (nx - f1X).abs() < 0.085) {
      return GardenElementZone.fountain;
    }
    if (effective.fountainsCount >= 2 &&
        ny >= f2Y - 0.19 &&
        ny <= f2Y + 0.03 &&
        (nx - f2X).abs() < 0.085) {
      return GardenElementZone.fountain;
    }
    final bridgeReady = effective.hasGoldenBridge && effective.riverTier > 0;
    final bridgeY = biomeIdx == 2 ? 0.85 : 0.69;
    if (bridgeReady &&
        ny >= bridgeY - 0.18 &&
        ny <= bridgeY + 0.04 &&
        (nx - riverX).abs() < 0.13) {
      return GardenElementZone.bridge;
    }
    if (ny <= 0.50 && nx >= 0.15 && nx <= 0.85) {
      return GardenElementZone.palace;
    }
    if (ny > 0.50 && (nx - riverX).abs() < 0.12) {
      return GardenElementZone.river;
    }
    if (ny > 0.74 &&
        (nx >= 0.58 || (effective.treasuresCount >= 3 && nx <= 0.36))) {
      return GardenElementZone.treasure;
    }
    if (biomeIdx == 1 || biomeIdx == 2) {
      if (nx >= 0.58 && ny <= 0.88) return GardenElementZone.palm;
      if (nx <= 0.42 && ny <= 0.88) return GardenElementZone.tree;
    } else {
      if (nx <= 0.40 && ny <= 0.86) return GardenElementZone.palm;
      if (nx >= 0.60 && ny <= 0.86) return GardenElementZone.tree;
    }
    return GardenElementZone.rose;
  }

  void _addPalacePlacements(
    List<_GardenSpritePlacement> items,
    DhikrGardenProfile profile,
    int biomeIdx,
    GardenRealmPackEntry? activePack,
  ) {
    final palaces = profile.palacesCount;
    if (palaces <= 0) return;

    final isRoyal = activePack != null ? activePack.usesRoyalStructures : biomeIdx >= 4;
    final isV3 = activePack != null &&
        activePack.isV3Sprites &&
        GardenThemePackService.instance.isSpritePackReady(activePack.spritePack);
    final double cx = _palaceCenterXFor(biomeIdx, activePack);
    final double cy = activePack != null
        ? activePack.palaceY
        : (isRoyal
            ? (biomeIdx == 4 ? 0.472 : (biomeIdx == 5 ? 0.52 : 0.525))
            : (biomeIdx == 1 ? 0.46 : (biomeIdx == 2 ? 0.46 : 0.472)));

    if (isRoyal) {
      final palaceImperialAsset =
          isV3 ? '${_cloudV3Prefix}palace_imperial' : _r20PalaceImperial;
      final palacePavilionAsset =
          isV3 ? '${_cloudV3Prefix}palace_pavilion' : _r20PalacePavilion;
      final palacePearlAsset =
          isV3 ? '${_cloudV3Prefix}palace_pearl' : _r20PalacePearl;
      final palaceGrandAsset =
          isV3 ? '${_cloudV3Prefix}palace_grand' : _r20PalaceGrand;
      if (palaces >= 3) {
        final double heroW = palaces >= 100
            ? (palaces >= 250 ? 0.43 : 0.40)
            : (palaces >= 25 ? 0.38 : (palaces >= 10 ? 0.35 : 0.30));
        final double heroH = palaces >= 100
            ? (palaces >= 250 ? 0.50 : 0.47)
            : (palaces >= 25 ? 0.45 : (palaces >= 10 ? 0.41 : 0.36));
        items.add(_GardenSpritePlacement(
          assetPath: palaceImperialAsset,
          anchorX: cx,
          anchorY: cy,
          widthFactor: heroW,
          heightFactor: heroH,
          category: GardenDhikrType.ikhlas,
          isHeroGlow: true,
          threshold: 3,
        ));
      } else {
        items.add(_GardenSpritePlacement(
          assetPath: palacePavilionAsset,
          anchorX: cx,
          anchorY: cy,
          widthFactor: 0.24,
          heightFactor: 0.34,
          category: GardenDhikrType.ikhlas,
          isHeroGlow: true,
          threshold: 1,
        ));
      }

      final List<(int, String, double, double, double, bool)> rWings = [
        (2, palacePearlAsset, (cx - 0.145).clamp(0.09, 0.91), cy - 0.003, 0.165, false),
        (3, palacePearlAsset, (cx + 0.145).clamp(0.09, 0.91), cy - 0.003, 0.165, true),
        (5, palacePavilionAsset, (cx - 0.235).clamp(0.08, 0.92), cy - 0.005, 0.162, false),
        (8, palacePavilionAsset, (cx + 0.235).clamp(0.08, 0.92), cy - 0.005, 0.162, true),
        (13, palaceGrandAsset, (cx - 0.305).clamp(0.07, 0.93), cy - 0.006, 0.145, false),
        (17, palaceGrandAsset, (cx + 0.305).clamp(0.07, 0.93), cy - 0.006, 0.145, true),
      ];

      for (final w in rWings) {
        if (palaces < w.$1) continue;
        items.add(_GardenSpritePlacement(
          assetPath: w.$2,
          anchorX: w.$3,
          anchorY: w.$4,
          widthFactor: w.$5,
          heightFactor: w.$5 * 1.65,
          flipX: w.$6,
          category: GardenDhikrType.ikhlas,
          threshold: w.$1,
        ));
      }
      return;
    }

    if (palaces >= 3) {
      final double heroW = palaces >= 100
          ? (palaces >= 250 ? 0.40 : 0.38)
          : (palaces >= 25 ? 0.36 : (palaces >= 10 ? 0.33 : 0.28));
      final double heroH = palaces >= 100
          ? (palaces >= 250 ? 0.49 : 0.47)
          : (palaces >= 25 ? 0.44 : (palaces >= 10 ? 0.40 : 0.35));
      items.add(_GardenSpritePlacement(
        assetPath: _spritePalaceImperial,
        anchorX: cx,
        anchorY: cy,
        widthFactor: heroW,
        heightFactor: heroH,
        category: GardenDhikrType.ikhlas,
        isHeroGlow: true,
        threshold: 3,
      ));
    } else {
      items.add(_GardenSpritePlacement(
        assetPath: _spritePalacePavilion,
        anchorX: cx,
        anchorY: cy,
        widthFactor: 0.22,
        heightFactor: 0.31,
        category: GardenDhikrType.ikhlas,
        isHeroGlow: true,
        threshold: 1,
      ));
    }

    final List<(int, String, double, double, double, bool)> wings =
        activePack != null
            ? [
                (2, _spritePalacePearl, (cx - 0.15).clamp(0.09, 0.91), cy - 0.004, 0.175, false),
                (3, _spritePalacePavilion, (cx + 0.15).clamp(0.09, 0.91), cy - 0.004, 0.172, true),
                (4, _spritePalacePavilion, (cx - 0.25).clamp(0.08, 0.92), cy - 0.008, 0.158, false),
                (6, _spritePalacePearl, (cx + 0.25).clamp(0.08, 0.92), cy - 0.008, 0.162, true),
                (8, _spritePalacePearl, (cx - 0.34).clamp(0.07, 0.93), cy - 0.01, 0.145, false),
                (13, _spritePalacePavilion, (cx + 0.34).clamp(0.07, 0.93), cy - 0.01, 0.145, true),
                (17, _spritePalaceGrand, (cx - 0.19).clamp(0.09, 0.91), cy + 0.002, 0.215, false),
                (21, _spritePalaceGrand, (cx + 0.19).clamp(0.09, 0.91), cy + 0.002, 0.215, true),
              ]
            : (biomeIdx == 1
                ? [
                    (2, _spritePalacePearl, 0.22, 0.455, 0.175, false),
                    (3, _spritePalacePavilion, 0.52, 0.46, 0.175, true),
                    (5, _spritePalacePearl, 0.12, 0.445, 0.155, false),
                    (8, _spritePalacePavilion, 0.64, 0.45, 0.16, true),
                    (13, _spritePalaceGrand, 0.57, 0.47, 0.22, true),
                    (17, _spritePalacePearl, 0.74, 0.445, 0.155, false),
                    (21, _spritePalaceGrand, 0.19, 0.46, 0.21, false),
                  ]
                : [
                    (2, _spritePalacePearl, 0.33, 0.458, 0.18, false),
                    (3, _spritePalacePavilion, 0.67, 0.458, 0.175, true),
                    (4, _spritePalacePavilion, 0.22, 0.448, 0.155, false),
                    (6, _spritePalacePearl, 0.78, 0.448, 0.16, true),
                    (8, _spritePalacePearl, 0.13, 0.445, 0.145, false),
                    (13, _spritePalacePavilion, 0.87, 0.445, 0.14, true),
                    (17, _spritePalaceGrand, 0.29, 0.465, 0.23, false),
                    (21, _spritePalaceGrand, 0.71, 0.465, 0.23, true),
                    (50, _spritePalaceGrand, 0.18, 0.455, 0.20, false),
                    (250, _spritePalaceCelestial, 0.82, 0.455, 0.22, true),
                  ]);

    for (final w in wings) {
      if (palaces < w.$1) continue;
      if (activePack == null &&
          palaces >= 10 &&
          (w.$2 == _spritePalacePavilion || w.$2 == _spritePalacePearl) &&
          (w.$3 - cx).abs() < 0.16) {
        continue;
      }
      items.add(_GardenSpritePlacement(
        assetPath: w.$2,
        anchorX: w.$3,
        anchorY: w.$4,
        widthFactor: w.$5,
        heightFactor: w.$5 * 1.44,
        flipX: w.$6,
        category: GardenDhikrType.ikhlas,
        threshold: w.$1,
      ));
    }
  }

  static const List<(double, double)> _riverRibbonBounds = [
    (0.50, 0.74),
    (0.49, 0.74),
    (0.19, 0.56),
    (0.22, 0.79),
    (0.49, 0.96),
    (0.29, 0.93),
    (0.08, 0.72),
    (0.00, 0.69),
    (0.04, 0.89),
    (0.15, 0.95),
    (0.17, 0.95),
  ];

  bool _isInsideRiverCorridor(
    double x,
    double y,
    int biomeIdx,
    int riverTier, {
    required double itemPadX,
    GardenRealmPackEntry? activePack,
  }) {
    if (riverTier <= 0) return false;
    final riverX = _riverCenterXFor(biomeIdx, activePack);
    if (activePack == null &&
        biomeIdx == 2 &&
        (x - 0.50).abs() < (0.125 + itemPadX) &&
        y >= 0.48 &&
        y <= 0.82) {
      return true;
    }
    final double riverTop = (activePack == null && biomeIdx == 2) ? 0.70 : 0.46;
    if (y < riverTop - 0.025) return false;
    final double t = ((y - riverTop) / (1.0 - riverTop)).clamp(0.0, 1.0);
    final double scaled = t * (_riverRibbonBounds.length - 1);
    final int idx = scaled.floor().clamp(0, _riverRibbonBounds.length - 2);
    final double frac = scaled - idx;
    final a = _riverRibbonBounds[idx];
    final b = _riverRibbonBounds[idx + 1];
    final double minU = a.$1 + (b.$1 - a.$1) * frac;
    final double maxU = a.$2 + (b.$2 - a.$2) * frac;
    final double riverW = 0.20 + riverTier * 0.045;
    final double leftBank = riverX + (minU - 0.5) * riverW;
    final double rightBank = riverX + (maxU - 0.5) * riverW;
    return x >= leftBank - itemPadX && x <= rightBank + itemPadX;
  }

  bool _isTallFoliageBlockedByLandmark(
    _SlotSpec slot,
    List<_GardenSpritePlacement> landmarks,
    int riverTier,
    int palacesCount,
    int biomeIdx, {
    GardenRealmPackEntry? activePack,
  }) {
    if (palacesCount > 0 && slot.y < 0.56) {
      final palaceCenterX = (activePack != null || biomeIdx >= 4)
          ? _palaceCenterXFor(biomeIdx, activePack)
          : (biomeIdx == 1 ? 0.44 : 0.50);
      if ((slot.x - palaceCenterX).abs() < 0.19) {
        return true;
      }
    }
    if (_isInsideRiverCorridor(
      slot.x,
      slot.y,
      biomeIdx,
      riverTier,
      itemPadX: 0.014,
      activePack: activePack,
    )) {
      return true;
    }
    for (final lm in landmarks) {
      if (slot.y < lm.anchorY - 0.005) continue;
      final clearX =
          (lm.assetPath == _spriteMarbleFountain || lm.assetPath == _r20Fountain)
              ? 0.082
              : (lm.widthFactor * 0.44);
      const double maxFrontY = 0.12;
      if ((slot.x - lm.anchorX).abs() < clearX &&
          slot.y <= lm.anchorY + maxFrontY) {
        return true;
      }
    }
    return false;
  }

  bool _isGroundDecorBlockedByLandmark(
    _SlotSpec slot,
    List<_GardenSpritePlacement> landmarks,
    int biomeIdx,
    int riverTier, {
    GardenRealmPackEntry? activePack,
  }) {
    if (_isInsideRiverCorridor(
      slot.x,
      slot.y,
      biomeIdx,
      riverTier,
      itemPadX: 0.008,
      activePack: activePack,
    )) {
      return true;
    }
    for (final lm in landmarks) {
      if (lm.assetPath == _spriteMarbleFountain ||
          lm.assetPath == _r20Fountain) {
        if ((slot.x - lm.anchorX).abs() < 0.056 &&
            slot.y >= lm.anchorY - 0.01 &&
            slot.y <= lm.anchorY + 0.06) {
          return true;
        }
      } else if (lm.assetPath == _spriteLanternPillar ||
          lm.assetPath == _r20Lantern ||
          lm.assetPath == _r20FanoosAmberPost ||
          lm.assetPath == _r20FanoosCrimson) {
        if ((slot.x - lm.anchorX).abs() < 0.032 &&
            (slot.y - lm.anchorY).abs() < 0.035) {
          return true;
        }
      } else if (lm.assetPath == _spriteGoldenBridge ||
          lm.assetPath == _r20Bridge ||
          lm.assetPath == _spriteWaterfallCascade) {
        if ((slot.x - lm.anchorX).abs() < 0.11 &&
            slot.y >= lm.anchorY - 0.03 &&
            slot.y <= lm.anchorY + 0.05) {
          return true;
        }
      } else if (lm.assetPath == _spriteFloralArch ||
          lm.assetPath == _r20Arch) {
        if ((slot.x - lm.anchorX).abs() < 0.075 &&
            slot.y >= lm.anchorY - 0.04 &&
            slot.y <= lm.anchorY + 0.05) {
          return true;
        }
      }
    }
    return false;
  }

  static const List<_SlotSpec> _expandedFillPalms = [
    _SlotSpec(28, 0.14, 0.67, 0.92),
    _SlotSpec(30, 0.28, 0.77, 0.96, flipX: true),
    _SlotSpec(32, 0.85, 0.67, 0.92, flipX: true),
    _SlotSpec(35, 0.72, 0.76, 0.96),
    _SlotSpec(38, 0.21, 0.59, 0.80),
    _SlotSpec(42, 0.79, 0.59, 0.80, flipX: true),
    _SlotSpec(45, 0.09, 0.81, 1.02),
    _SlotSpec(48, 0.91, 0.81, 1.02, flipX: true),
    _SlotSpec(52, 0.22, 0.91, 1.08),
    _SlotSpec(55, 0.78, 0.91, 1.08, flipX: true),
  ];

  static const List<_SlotSpec> _expandedFillTrees = [
    _SlotSpec(22, 0.34, 0.62, 0.82),
    _SlotSpec(25, 0.66, 0.62, 0.82, flipX: true),
    _SlotSpec(28, 0.16, 0.71, 0.90),
    _SlotSpec(31, 0.84, 0.71, 0.90, flipX: true),
    _SlotSpec(34, 0.33, 0.86, 1.00),
    _SlotSpec(38, 0.67, 0.86, 1.00, flipX: true),
    _SlotSpec(41, 0.11, 0.91, 1.06),
    _SlotSpec(45, 0.89, 0.91, 1.06, flipX: true),
    _SlotSpec(48, 0.31, 0.71, 0.86),
    _SlotSpec(50, 0.69, 0.71, 0.86, flipX: true),
  ];

  static const List<_SlotSpec> _expandedFillRoses = [
    _SlotSpec(36, 0.17, 0.87, 0.96),
    _SlotSpec(42, 0.83, 0.87, 0.96, flipX: true),
    _SlotSpec(50, 0.28, 0.93, 1.02),
    _SlotSpec(58, 0.72, 0.93, 1.02, flipX: true),
    _SlotSpec(66, 0.11, 0.80, 0.88),
    _SlotSpec(74, 0.89, 0.80, 0.88, flipX: true),
  ];

  List<_GardenSpritePlacement> _buildPlacements(
    DhikrGardenProfile profile, {
    GardenRealmPackEntry? activePack,
    bool isExpanded = false,
  }) {
    final items = <_GardenSpritePlacement>[];
    final landmarks = <_GardenSpritePlacement>[];
    final biomeIdx = _biomeIndex;
    final isRoyal = activePack != null ? activePack.usesRoyalStructures : biomeIdx >= 4;
    final isV3 = activePack != null &&
        activePack.isV3Sprites &&
        GardenThemePackService.instance.isSpritePackReady(activePack.spritePack);
    final isRoyalFoliage =
        activePack != null ? (activePack.isRoyalSprites || isV3) : biomeIdx >= 4;
    final isBlendFoliage = activePack != null && activePack.isBlendSprites;
    final fanoosAmberAsset =
        isV3 ? '${_cloudV3Prefix}fanoos_amber_post' : _r20FanoosAmberPost;
    final fanoosCrimsonAsset =
        isV3 ? '${_cloudV3Prefix}fanoos_crimson' : _r20FanoosCrimson;
    final archAsset = isV3 ? '${_cloudV3Prefix}arch' : _r20Arch;
    final bridgeAsset = isV3 ? '${_cloudV3Prefix}bridge' : _r20Bridge;
    final fountainAsset = isV3 ? '${_cloudV3Prefix}fountain' : _r20Fountain;
    final palm1Asset = isV3 ? '${_cloudV3Prefix}palm_1' : _r20Palm1;
    final palm2Asset = isV3 ? '${_cloudV3Prefix}palm_2' : _r20Palm2;
    final palm3Asset = isV3 ? '${_cloudV3Prefix}palm_3' : _r20Palm3;
    final tree1Asset = isV3 ? '${_cloudV3Prefix}tree_1' : _r20Tree1;
    final tree2Asset = isV3 ? '${_cloudV3Prefix}tree_2' : _r20Tree2;
    final tree3Asset = isV3 ? '${_cloudV3Prefix}tree_3' : _r20Tree3;
    final rose1Asset = isV3 ? '${_cloudV3Prefix}rose_1' : _r20Rose1;
    final rose2Asset = isV3 ? '${_cloudV3Prefix}rose_2' : _r20Rose2;
    final rose3Asset = isV3 ? '${_cloudV3Prefix}rose_3' : _r20Rose3;
    final treasure1Asset = isV3 ? '${_cloudV3Prefix}treasure_1' : _r20Treasure1;
    final treasure2Asset = isV3 ? '${_cloudV3Prefix}treasure_2' : _r20Treasure2;
    final treasure3Asset = isV3 ? '${_cloudV3Prefix}treasure_3' : _r20Treasure3;
    final riverX = _riverCenterXFor(biomeIdx, activePack);
    final double palaceCx = _palaceCenterXFor(biomeIdx, activePack);

    _addPalacePlacements(items, profile, biomeIdx, activePack);

    final bool hasL1 = profile.palacesCount >= 2 ||
        profile.palmsCount >= 10 ||
        profile.nightLanternsCount >= 1 ||
        profile.totalPlantings >= 25;
    final bool hasL2 = profile.palacesCount >= 8 ||
        profile.palmsCount >= 28 ||
        profile.totalPlantings >= 60;

    if (hasL1) {
      landmarks.add(_GardenSpritePlacement(
        assetPath: fanoosAmberAsset,
        anchorX: (palaceCx - 0.14).clamp(0.10, 0.45),
        anchorY: isRoyal ? 0.60 : (biomeIdx == 1 ? 0.59 : 0.58),
        widthFactor: 0.066,
        heightFactor: 0.215,
        shadowScale: 0.52,
        isHeroGlow: true,
      ));
    }
    if (hasL2) {
      landmarks.add(_GardenSpritePlacement(
        assetPath: fanoosAmberAsset,
        anchorX: (palaceCx + 0.14).clamp(0.55, 0.90),
        anchorY: isRoyal ? 0.60 : (biomeIdx == 1 ? 0.60 : 0.58),
        widthFactor: 0.066,
        heightFactor: 0.215,
        flipX: true,
        shadowScale: 0.52,
        isHeroGlow: true,
      ));
    }
    if (profile.nightLanternsCount >= 2) {
      landmarks.add(_GardenSpritePlacement(
        assetPath: fanoosCrimsonAsset,
        anchorX: (riverX - 0.13).clamp(0.08, 0.92),
        anchorY: 0.86,
        widthFactor: 0.056,
        heightFactor: 0.145,
        shadowScale: 0.55,
        isHeroGlow: true,
      ));
      landmarks.add(_GardenSpritePlacement(
        assetPath: fanoosCrimsonAsset,
        anchorX: (riverX + 0.13).clamp(0.08, 0.92),
        anchorY: 0.86,
        widthFactor: 0.056,
        heightFactor: 0.145,
        flipX: true,
        shadowScale: 0.55,
        isHeroGlow: true,
      ));
    }
    if (profile.nightLanternsCount >= 3) {
      landmarks.add(_GardenSpritePlacement(
        assetPath: fanoosCrimsonAsset,
        anchorX: (palaceCx - 0.085).clamp(0.08, 0.92),
        anchorY: 0.565,
        widthFactor: 0.048,
        heightFactor: 0.125,
        shadowScale: 0.50,
        isHeroGlow: true,
      ));
      landmarks.add(_GardenSpritePlacement(
        assetPath: fanoosCrimsonAsset,
        anchorX: (palaceCx + 0.085).clamp(0.08, 0.92),
        anchorY: 0.565,
        widthFactor: 0.048,
        heightFactor: 0.125,
        flipX: true,
        shadowScale: 0.50,
        isHeroGlow: true,
      ));
    }

    if (activePack == null && biomeIdx == 2 && profile.riverTier > 0) {
      landmarks.add(const _GardenSpritePlacement(
        assetPath: _spriteWaterfallCascade,
        anchorX: 0.50,
        anchorY: 0.81,
        widthFactor: 0.29,
        heightFactor: 0.37,
        hideShadow: true,
      ));
    }

    final bridgeReady = profile.hasGoldenBridge && profile.riverTier > 0;
    final double bridgeY = (activePack == null && biomeIdx == 2)
        ? 0.85
        : (activePack != null && activePack.riverSprite == 'river_canal_fill'
            ? 0.83
            : (isRoyal ? 0.72 : 0.69));

    if (profile.salawatRosesCount >= 15 || profile.palacesCount >= 5) {
      final archAnchor = _floralArchAnchorFor(biomeIdx, activePack);
      landmarks.add(_GardenSpritePlacement(
        assetPath: isRoyal ? archAsset : _spriteFloralArch,
        anchorX: archAnchor.dx,
        anchorY: archAnchor.dy,
        widthFactor: isRoyal ? 0.16 : 0.155,
        heightFactor: isRoyal ? 0.23 : 0.215,
        flipX: archAnchor.dx > 0.5,
        shadowScale: 0.72,
        isHeroGlow: true,
      ));
    }

    if (bridgeReady) {
      landmarks.add(_GardenSpritePlacement(
        assetPath: isRoyal ? bridgeAsset : _spriteGoldenBridge,
        anchorX: riverX,
        anchorY: bridgeY,
        widthFactor: isRoyal ? 0.27 : (biomeIdx == 2 ? 0.24 : 0.25),
        heightFactor: isRoyal ? 0.19 : (biomeIdx == 2 ? 0.17 : 0.185),
        hideShadow: true,
        isHeroGlow: true,
      ));
    }

    final f1X = activePack != null
        ? (riverX > 0.50 ? 0.22 : 0.78)
        : (isRoyal
            ? (biomeIdx == 4 ? 0.24 : (biomeIdx == 5 ? 0.78 : 0.22))
            : (biomeIdx == 1 ? 0.28 : (biomeIdx == 2 ? 0.20 : 0.66)));
    final f1Y = isRoyal
        ? 0.82
        : (biomeIdx == 1 ? 0.82 : (biomeIdx == 2 ? 0.80 : 0.90));
    final f2X = activePack != null
        ? (riverX > 0.50 ? 0.80 : 0.20)
        : (isRoyal
            ? (biomeIdx == 4 ? 0.82 : (biomeIdx == 5 ? 0.20 : 0.78))
            : (biomeIdx == 1 ? 0.81 : (biomeIdx == 2 ? 0.80 : 0.37)));
    final f2Y = isRoyal ? 0.84 : (biomeIdx == 1 || biomeIdx == 2 ? 0.82 : 0.82);

    if (profile.fountainsCount >= 1) {
      landmarks.add(_GardenSpritePlacement(
        assetPath: isRoyal ? fountainAsset : _spriteMarbleFountain,
        anchorX: f1X,
        anchorY: f1Y,
        widthFactor: isRoyal ? 0.14 : 0.132,
        heightFactor: isRoyal ? 0.20 : 0.19,
        shadowScale: 0.85,
        isHeroGlow: true,
      ));
    }
    if (profile.fountainsCount >= 2) {
      landmarks.add(_GardenSpritePlacement(
        assetPath: isRoyal ? fountainAsset : _spriteMarbleFountain,
        anchorX: f2X,
        anchorY: f2Y,
        widthFactor: isRoyal ? 0.14 : 0.132,
        heightFactor: isRoyal ? 0.20 : 0.19,
        flipX: true,
        shadowScale: 0.85,
        isHeroGlow: true,
      ));
    }

    items.addAll(landmarks);

    final palmSlots = activePack != null
        ? _r20PalmSlots
        : switch (biomeIdx) {
            1 => _oasisPalmSlots,
            2 => _highlandPalmSlots,
            3 => _terracePalmSlots,
            4 || 5 || 6 => _r20PalmSlots,
            _ => _meadowPalmSlots,
          };
    for (int i = 0; i < palmSlots.length; i++) {
      final slot = palmSlots[i];
      if (profile.palmsCount < slot.threshold) break;
      if (_isTallFoliageBlockedByLandmark(
        slot,
        landmarks,
        profile.riverTier,
        profile.palacesCount,
        biomeIdx,
        activePack: activePack,
      )) {
        continue;
      }
      final double horizonScale =
          (profile.palacesCount > 0 && slot.y < 0.64) ? 0.62 : 1.0;
      final String palmAsset;
      if (isRoyalFoliage || (isBlendFoliage && i.isEven)) {
        palmAsset = switch ((i + widget.realmNumber) % 3) {
          0 => palm1Asset,
          1 => palm2Asset,
          _ => palm3Asset,
        };
      } else if (profile.palmTier >= 3 || biomeIdx == 1) {
        palmAsset = switch (i % 3) {
          0 => _spritePalmLush,
          1 => _spritePalmRoyal,
          _ => _spritePalmGolden,
        };
      } else {
        palmAsset = switch (i % 3) {
          0 => _spritePalmLush,
          1 => _spritePalmRoyal,
          _ => profile.palmsCount >= 10 ? _spritePalmGolden : _spritePalmLush,
        };
      }
      items.add(_GardenSpritePlacement(
        assetPath: palmAsset,
        anchorX: slot.x,
        anchorY: slot.y,
        widthFactor: 0.15 * slot.scale * horizonScale,
        heightFactor: 0.31 * slot.scale * horizonScale,
        swayFactor: i < 12 ? 0.024 + (i % 3) * 0.005 : 0.0,
        flipX: slot.flipX,
        shadowScale: 0.70 * slot.scale * horizonScale,
        category: GardenDhikrType.palm,
        threshold: slot.threshold,
      ));
    }
    if (isExpanded) {
      for (int i = 0; i < _expandedFillPalms.length; i++) {
        final slot = _expandedFillPalms[i];
        if (profile.palmsCount < slot.threshold) break;
        if (_isTallFoliageBlockedByLandmark(
          slot,
          landmarks,
          profile.riverTier,
          profile.palacesCount,
          biomeIdx,
          activePack: activePack,
        )) {
          continue;
        }
        items.add(_GardenSpritePlacement(
          assetPath: (isRoyalFoliage || (isBlendFoliage && i.isEven))
              ? (i.isEven ? palm2Asset : palm3Asset)
              : (i.isEven ? _spritePalmRoyal : _spritePalmGolden),
          anchorX: slot.x,
          anchorY: slot.y,
          widthFactor: 0.15 * slot.scale * (slot.y < 0.64 ? 0.62 : 1.0),
          heightFactor: 0.31 * slot.scale * (slot.y < 0.64 ? 0.62 : 1.0),
          flipX: slot.flipX,
          shadowScale: 0.70 * slot.scale,
          category: GardenDhikrType.palm,
          threshold: slot.threshold,
        ));
      }
    }

    final treeSlots = activePack != null
        ? _r20TreeSlots
        : switch (biomeIdx) {
            1 => _oasisTreeSlots,
            2 => _highlandTreeSlots,
            3 => _terraceTreeSlots,
            4 || 5 || 6 => _r20TreeSlots,
            _ => _meadowTreeSlots,
          };
    for (int i = 0; i < treeSlots.length; i++) {
      final slot = treeSlots[i];
      if (profile.treesCount < slot.threshold) break;
      if (_isTallFoliageBlockedByLandmark(
        slot,
        landmarks,
        profile.riverTier,
        profile.palacesCount,
        biomeIdx,
        activePack: activePack,
      )) {
        continue;
      }
      final double horizonScale =
          (profile.palacesCount > 0 && slot.y < 0.64) ? 0.62 : 1.0;
      final String treeAsset = (isRoyalFoliage || (isBlendFoliage && i.isOdd))
          ? switch ((i + widget.realmNumber) % 3) {
              0 => tree1Asset,
              1 => tree2Asset,
              _ => tree3Asset,
            }
          : switch (i % 3) {
              0 => _spriteTreeLush,
              1 => _spriteTreeGolden,
              _ => _spriteTreeFlowering,
            };
      items.add(_GardenSpritePlacement(
        assetPath: treeAsset,
        anchorX: slot.x,
        anchorY: slot.y,
        widthFactor: 0.16 * slot.scale * horizonScale,
        heightFactor: 0.28 * slot.scale * horizonScale,
        swayFactor: i < 12 ? 0.018 + (i % 2) * 0.005 : 0.0,
        flipX: slot.flipX,
        shadowScale: 0.80 * slot.scale * horizonScale,
        category: GardenDhikrType.tree,
        threshold: slot.threshold,
      ));
    }
    if (isExpanded) {
      for (int i = 0; i < _expandedFillTrees.length; i++) {
        final slot = _expandedFillTrees[i];
        if (profile.treesCount < slot.threshold) break;
        if (_isTallFoliageBlockedByLandmark(
          slot,
          landmarks,
          profile.riverTier,
          profile.palacesCount,
          biomeIdx,
          activePack: activePack,
        )) {
          continue;
        }
        items.add(_GardenSpritePlacement(
          assetPath: (isRoyalFoliage || (isBlendFoliage && i.isOdd))
              ? (i.isEven ? tree1Asset : tree2Asset)
              : (i.isEven ? _spriteTreeFlowering : _spriteTreeGolden),
          anchorX: slot.x,
          anchorY: slot.y,
          widthFactor: 0.16 * slot.scale * (slot.y < 0.64 ? 0.62 : 1.0),
          heightFactor: 0.28 * slot.scale * (slot.y < 0.64 ? 0.62 : 1.0),
          flipX: slot.flipX,
          shadowScale: 0.80 * slot.scale,
          category: GardenDhikrType.tree,
          threshold: slot.threshold,
        ));
      }
    }

    final roseSlots = activePack != null
        ? _r20RoseSlots
        : switch (biomeIdx) {
            1 => _oasisRoseSlots,
            2 => _highlandRoseSlots,
            3 => _terraceRoseSlots,
            4 || 5 || 6 => _r20RoseSlots,
            _ => _meadowRoseSlots,
          };
    for (int i = 0; i < roseSlots.length; i++) {
      final slot = roseSlots[i];
      if (profile.salawatRosesCount < slot.threshold) break;
      if (_isGroundDecorBlockedByLandmark(
        slot,
        landmarks,
        biomeIdx,
        profile.riverTier,
        activePack: activePack,
      )) {
        continue;
      }
      final String roseAsset = (isRoyalFoliage || (isBlendFoliage && i.isEven))
          ? switch ((i + widget.realmNumber) % 3) {
              0 => rose1Asset,
              1 => rose2Asset,
              _ => rose3Asset,
            }
          : switch (i % 3) {
              0 => _spriteRoseBush,
              1 => _spriteRoseWhite,
              _ => _spriteRoseCrimson,
            };
      items.add(_GardenSpritePlacement(
        assetPath: roseAsset,
        anchorX: slot.x,
        anchorY: slot.y,
        widthFactor: (isRoyalFoliage ? 0.105 : 0.092) * slot.scale,
        heightFactor: 0.135 * slot.scale,
        flipX: slot.flipX,
        shadowScale: 0.62 * slot.scale,
        category: GardenDhikrType.salawat,
        threshold: slot.threshold,
      ));
    }
    if (isExpanded) {
      for (int i = 0; i < _expandedFillRoses.length; i++) {
        final slot = _expandedFillRoses[i];
        if (profile.salawatRosesCount < slot.threshold) break;
        if (_isGroundDecorBlockedByLandmark(
          slot,
          landmarks,
          biomeIdx,
          profile.riverTier,
          activePack: activePack,
        )) {
          continue;
        }
        items.add(_GardenSpritePlacement(
          assetPath: (isRoyalFoliage || (isBlendFoliage && i.isEven))
              ? (i.isEven ? rose1Asset : rose2Asset)
              : (i.isEven ? _spriteRoseCrimson : _spriteRoseBush),
          anchorX: slot.x,
          anchorY: slot.y,
          widthFactor: (isRoyalFoliage ? 0.105 : 0.094) * slot.scale,
          heightFactor: 0.138 * slot.scale,
          flipX: slot.flipX,
          shadowScale: 0.62 * slot.scale,
          category: GardenDhikrType.salawat,
          threshold: slot.threshold,
        ));
      }
    }

    final treasureSlots = activePack != null
        ? _r20TreasureSlots
        : switch (biomeIdx) {
            1 => _oasisTreasureSlots,
            2 => _highlandTreasureSlots,
            3 => _terraceTreasureSlots,
            4 || 5 || 6 => _r20TreasureSlots,
            _ => _meadowTreasureSlots,
          };
    for (int i = 0; i < treasureSlots.length; i++) {
      final slot = treasureSlots[i];
      if (profile.treasuresCount < slot.threshold) break;
      if (_isGroundDecorBlockedByLandmark(
        slot,
        landmarks,
        biomeIdx,
        profile.riverTier,
        activePack: activePack,
      )) {
        continue;
      }
      final String treasureAsset = (isRoyalFoliage || (isBlendFoliage && i.isOdd))
          ? switch ((i + widget.realmNumber) % 3) {
              0 => treasure1Asset,
              1 => treasure2Asset,
              _ => treasure3Asset,
            }
          : switch (i % 3) {
              0 => _spriteTreasureChest,
              1 => _spriteTreasureJewels,
              _ => _spriteTreasureUrn,
            };
      items.add(_GardenSpritePlacement(
        assetPath: treasureAsset,
        anchorX: slot.x,
        anchorY: slot.y,
        widthFactor: (isRoyalFoliage ? 0.084 : 0.074) * slot.scale,
        heightFactor: (isRoyalFoliage ? 0.125 : 0.115) * slot.scale,
        flipX: slot.flipX,
        shadowScale: 0.70 * slot.scale,
        category: GardenDhikrType.treasure,
        isHeroGlow: i < 4 && profile.treasureTier >= 3,
        threshold: slot.threshold,
      ));
    }

    if (profile.riverTier > 0) {
      final riverBanks = <_SlotSpec>[
        _SlotSpec(2, (riverX - 0.125).clamp(0.06, 0.94), 0.60, 0.78),
        _SlotSpec(2, (riverX + 0.125).clamp(0.06, 0.94), 0.60, 0.78, flipX: true),
        _SlotSpec(4, (riverX - 0.125).clamp(0.06, 0.94), 0.67, 0.84),
        _SlotSpec(4, (riverX + 0.125).clamp(0.06, 0.94), 0.67, 0.84, flipX: true),
        _SlotSpec(6, (riverX - 0.135).clamp(0.06, 0.94), 0.77, 0.90),
        _SlotSpec(6, (riverX + 0.135).clamp(0.06, 0.94), 0.77, 0.90, flipX: true),
        _SlotSpec(10, (riverX - 0.155).clamp(0.06, 0.94), 0.90, 0.96),
        _SlotSpec(10, (riverX + 0.155).clamp(0.06, 0.94), 0.90, 0.96, flipX: true),
      ];
      for (int i = 0; i < riverBanks.length; i++) {
        final slot = riverBanks[i];
        if (profile.salawatRosesCount < slot.threshold) break;
        if (_isInsideRiverCorridor(
          slot.x,
          slot.y,
          biomeIdx,
          profile.riverTier,
          itemPadX: 0.006,
          activePack: activePack,
        )) {
          continue;
        }
        items.add(_GardenSpritePlacement(
          assetPath: (isRoyalFoliage || (isBlendFoliage && i.isEven))
              ? (i.isEven ? rose1Asset : rose2Asset)
              : (i.isEven ? _spriteRoseCrimson : _spriteRoseWhite),
          anchorX: slot.x,
          anchorY: slot.y,
          widthFactor: 0.088 * slot.scale,
          heightFactor: 0.125 * slot.scale,
          flipX: slot.flipX,
          shadowScale: 0.58 * slot.scale,
          category: GardenDhikrType.salawat,
          threshold: slot.threshold,
        ));
      }
      if (profile.palmsCount >= 6) {
        final bankPalms = <_SlotSpec>[
          _SlotSpec(6, (palaceCx - 0.21).clamp(0.08, 0.92), 0.54, 0.58),
          _SlotSpec(6, (palaceCx + 0.21).clamp(0.08, 0.92), 0.54, 0.58, flipX: true),
        ];
        for (int i = 0; i < bankPalms.length; i++) {
          final slot = bankPalms[i];
          if (_isInsideRiverCorridor(
            slot.x,
            slot.y,
            biomeIdx,
            profile.riverTier,
            itemPadX: 0.012,
            activePack: activePack,
          )) {
            continue;
          }
          items.add(_GardenSpritePlacement(
            assetPath: isRoyalFoliage
                ? (i.isEven ? palm1Asset : palm3Asset)
                : (i.isEven ? _spritePalmRoyal : _spritePalmGolden),
            anchorX: slot.x,
            anchorY: slot.y,
            widthFactor: 0.125 * slot.scale,
            heightFactor: 0.255 * slot.scale,
            flipX: slot.flipX,
            shadowScale: 0.64 * slot.scale,
            category: GardenDhikrType.palm,
            threshold: slot.threshold,
          ));
        }
      }
    }

    items.sort((a, b) => a.anchorY.compareTo(b.anchorY));
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final mood = _resolveTimeMood();
    final (cachedBgFile, activePack) = _resolveActiveCloudPack();
    final bgAsset = _bgAssetFor(mood);
    final isNight = activePack != null
        ? (widget.moodOverride == GardenTimeMood.night ||
            (widget.moodOverride == null && activePack.isNight))
        : mood == GardenTimeMood.night;
    final isSunset = activePack != null
        ? (widget.moodOverride == GardenTimeMood.sunset ||
            (widget.moodOverride == null && activePack.isSunset))
        : mood == GardenTimeMood.sunset;
    final biomeIdx = _biomeIndex;
    final (effectiveProfile, placements) = _resolveCachedScene(activePack);
    final isTrulyEmpty = effectiveProfile.totalPlantings == 0 &&
        effectiveProfile.riverTier == 0 &&
        (widget.realmNumber > 1 ||
            (!effectiveProfile.hasActiveKahfLight &&
                effectiveProfile.ikhlasRemainder == 0));
    final latestPlanted = widget.lastPlantedType == null
        ? null
        : _resolveLatestPlantedPlacement(placements, widget.lastPlantedType!);
    final Offset? latestBurstCenter = latestPlanted == null
        ? null
        : Offset(
            latestPlanted.anchorX,
            (latestPlanted.anchorY - latestPlanted.heightFactor * 0.36)
                .clamp(0.18, 0.86)
                .toDouble(),
          );
    final Color? bgTint = activePack != null
        ? ((isNight && !activePack.isNight)
            ? const Color(0xFF0A1D3A).withValues(alpha: 0.50)
            : ((isSunset && !activePack.isSunset && !activePack.isNight)
                ? const Color(0xFFEA580C).withValues(alpha: 0.20)
                : null))
        : (biomeIdx == 6
            ? null
            : (biomeIdx > 0 && isNight
                ? const Color(0xFF0A1D3A).withValues(
                    alpha: biomeIdx == 5 ? 0.42 : 0.56,
                  )
                : (biomeIdx > 0 &&
                        biomeIdx != 5 &&
                        mood == GardenTimeMood.sunset
                    ? const Color(0xFFEA580C).withValues(alpha: 0.22)
                    : null)));
    final BlendMode? bgBlend = bgTint == null
        ? null
        : (isNight ? BlendMode.multiply : BlendMode.softLight);
    final double activePalaceX = _palaceCenterXFor(biomeIdx, activePack);
    final double activeRiverX = _riverCenterXFor(biomeIdx, activePack);

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final size = Size(width, widget.height);
          return GestureDetector(
            onTapUp: widget.onZoneTap == null
                ? null
                : (details) => widget.onZoneTap!(
                      _hitZone(
                        details.localPosition,
                        size,
                        effectiveProfile,
                        activePack,
                      ),
                    ),
            child: SizedBox(
              width: width,
              height: widget.height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (isNight)
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF061026), Color(0xFF0A2E25)],
                        ),
                      ),
                    )
                  else
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF1E5F52), Color(0xFF0B2E22)],
                        ),
                      ),
                    ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 550),
                    child: cachedBgFile != null
                        ? Image.file(
                            cachedBgFile,
                            key: ValueKey<String>(
                              'cloud_${cachedBgFile.path}_${mood.name}_$isNight',
                            ),
                            fit: BoxFit.cover,
                            width: width,
                            height: widget.height,
                            cacheWidth: _bgCacheWidth,
                            gaplessPlayback: true,
                            color: bgTint,
                            colorBlendMode: bgBlend,
                            errorBuilder: (_, __, ___) {
                              GardenThemePackService.instance
                                  .markRealmCacheInvalid(widget.realmNumber);
                              return Image.asset(
                                GardenThemePackService.fallbackAsset,
                                fit: BoxFit.cover,
                                width: width,
                                height: widget.height,
                                cacheWidth: _bgCacheWidth,
                                gaplessPlayback: true,
                                errorBuilder: (_, __, ___) =>
                                    const SizedBox.shrink(),
                              );
                            },
                          )
                        : Image.asset(
                            bgAsset,
                            key: ValueKey<String>('${bgAsset}_${mood.name}'),
                            fit: BoxFit.cover,
                            width: width,
                            height: widget.height,
                            cacheWidth: _bgCacheWidth,
                            gaplessPlayback: true,
                            color: bgTint,
                            colorBlendMode: bgBlend,
                            errorBuilder: (_, __, ___) =>
                                const SizedBox.shrink(),
                          ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: isNight ? 0.16 : 0.04),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.22),
                        ],
                      ),
                    ),
                  ),
                  if (!(activePack != null &&
                      _realmsWithPaintedMoon.contains(activePack.realm)))
                    RepaintBoundary(
                      child: CustomPaint(
                        size: size,
                        painter: _SkyCelestialPainter(
                          isNight: isNight,
                          isSunset: isSunset,
                          realmNumber: widget.realmNumber,
                        ),
                      ),
                    ),
                  if (isNight &&
                      !(activePack != null &&
                          _realmsWithPaintedMoon.contains(activePack.realm)))
                    _buildMoonDisk(size, isSunset),
                  if (effectiveProfile.riverTier > 0)
                    _buildRiverLayer(
                      width,
                      widget.height,
                      effectiveProfile.riverTier,
                      biomeIdx,
                      isNight,
                      activePack: activePack,
                    ),
                  RepaintBoundary(
                    child: Stack(
                      fit: StackFit.expand,
                      children: placements
                          .map(
                            (item) => _buildSpriteWidget(
                              item,
                              width,
                              widget.height,
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  if (activePack == null &&
                      biomeIdx == 2 &&
                      effectiveProfile.riverTier > 0)
                    _buildWaterfallFlowOverlay(
                      width,
                      widget.height,
                      effectiveProfile.riverTier,
                      isNight,
                    ),
                  _buildFlyingDovesLayer(
                    width,
                    widget.height,
                    effectiveProfile,
                  ),
                  if (effectiveProfile.hasActiveKahfLight ||
                      (effectiveProfile.palacesCount == 0 &&
                          effectiveProfile.ikhlasRemainder > 0) ||
                      effectiveProfile.blessingsCount >= widget.realmNumber ||
                      effectiveProfile.riverTier >= 2 ||
                      _burstController.isAnimating)
                    RepaintBoundary(
                      child: AnimatedBuilder(
                        animation: Listenable.merge([
                          _ambientController,
                          _waterController,
                          _burstController,
                        ]),
                        builder: (context, _) {
                          return CustomPaint(
                            size: size,
                            painter: _GardenAtmospherePainter(
                              profile: effectiveProfile,
                              isNight: isNight,
                              ambientT: _ambientController.value,
                              waterT: _waterController.value,
                              burstT: _burstController.value,
                              lastPlantedType: widget.lastPlantedType,
                              biomeIdx: biomeIdx,
                              realmNumber: widget.realmNumber,
                              palaceCenterX: activePalaceX,
                              riverCenterX: activeRiverX,
                              burstCenterNormalized: latestBurstCenter,
                            ),
                          );
                        },
                      ),
                    ),
                  if (widget.lastPlantedType != null)
                    _buildPlantFeedbackBadge(
                      width,
                      widget.height,
                      biomeIdx,
                      activePack: activePack,
                      latestPlanted: latestPlanted,
                    ),
                  if (isTrulyEmpty)
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 14,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF071A14).withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: const Color(0xFFD4AF37).withValues(alpha: 0.55),
                            ),
                          ),
                          child: Text(
                            widget.realmNumber > 1
                                ? '🌿 ${DhikrGardenProfile.realmTitleFor(widget.realmNumber)} فُتحت للتو.. اغرس فيها أول أثر!'
                                : '🌱 أرضُ بستانك قيعانٌ طيبة.. ابدأ بالذكر ليُغرس أولُ أثر',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.cairo(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFFDE68A),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMoonDisk(Size size, bool isSunset) {
    final (center, radius) = _SkyCelestialPainter.celestialGeometry(
      size,
      widget.realmNumber,
      isSunset,
    );
    return Positioned(
      left: center.dx - radius,
      top: center.dy - radius,
      width: radius * 2,
      height: radius * 2,
      child: IgnorePointer(
        child: ClipPath(
          clipper: _MoonPhaseClipper(widget.realmNumber % 6),
          child: Image.asset(
            _r20MoonFull,
            fit: BoxFit.cover,
            cacheWidth: _cacheWidthForSprite(_r20MoonFull),
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
          ),
        ),
      ),
    );
  }

  _GardenSpritePlacement? _resolveLatestPlantedPlacement(
    List<_GardenSpritePlacement> placements,
    GardenDhikrType type,
  ) {
    _GardenSpritePlacement? best;
    for (final item in placements) {
      if (item.category != type) continue;
      if (best == null || item.threshold >= best.threshold) {
        best = item;
      }
    }
    return best;
  }

  Widget _buildPlantFeedbackBadge(
    double width,
    double height,
    int biomeIdx, {
    GardenRealmPackEntry? activePack,
    _GardenSpritePlacement? latestPlanted,
  }) {
    final type = widget.lastPlantedType!;
    final (fallbackCx, fallbackCy, label) = switch (type) {
      GardenDhikrType.palm => (
          biomeIdx == 1 || biomeIdx == 2 ? 0.76 : 0.22,
          0.52,
          '+١ 🌴',
        ),
      GardenDhikrType.tree => (
          biomeIdx == 1 || biomeIdx == 2 ? 0.22 : 0.76,
          0.52,
          '+١ 🌳',
        ),
      GardenDhikrType.treasure => (0.68, 0.74, '+١ 💎'),
      GardenDhikrType.ikhlas => (
          _palaceCenterXFor(biomeIdx, activePack),
          0.38,
          '+١ 🏰',
        ),
      GardenDhikrType.salawat => (0.48, 0.72, '+١ 🌸'),
    };
    final double cx = latestPlanted != null ? latestPlanted.anchorX : fallbackCx;
    final double cy = latestPlanted != null
        ? (latestPlanted.anchorY - latestPlanted.heightFactor * 0.58)
            .clamp(0.16, 0.80)
            .toDouble()
        : fallbackCy;
    const double badgeWidth = 88.0;
    final double left = ((width * cx) - (badgeWidth / 2))
        .clamp(8.0, math.max(8.0, width - badgeWidth - 8.0))
        .toDouble();
    final double baseTop =
        (height * cy).clamp(24.0, math.max(24.0, height - 48.0)).toDouble();

    return Positioned(
      left: left,
      top: baseTop - 36,
      width: badgeWidth,
      height: 72,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _burstController,
          builder: (context, child) {
            final status = _burstController.status;
            final t = _burstController.value;
            if (status == AnimationStatus.dismissed ||
                status == AnimationStatus.completed ||
                t >= 1.0) {
              return const SizedBox.shrink();
            }
            final double opacity = t < 0.14
                ? (t / 0.14)
                : (t < 0.72 ? 1.0 : (1.0 - ((t - 0.72) / 0.28)));
            final double scale = t < 0.20
                ? (0.72 + 0.38 * Curves.easeOut.transform(t / 0.20))
                : (t < 0.32 ? (1.10 - 0.10 * ((t - 0.20) / 0.12)) : 1.0);
            final double offsetY = 36.0 - (t * 34.0);
            return Transform.translate(
              offset: Offset(0, offsetY),
              child: Opacity(
                opacity: opacity.clamp(0.0, 1.0),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Transform.scale(
                    scale: scale,
                    child: child,
                  ),
                ),
              ),
            );
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF071A14).withValues(alpha: 0.90),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFFFDE68A),
                width: 1.4,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFD4AF37).withValues(alpha: 0.45),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              style: GoogleFonts.cairo(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: const Color(0xFFFDE68A),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFlyingDovesLayer(
    double width,
    double height,
    DhikrGardenProfile effectiveProfile,
  ) {
    final roses = effectiveProfile.salawatRosesCount;
    int doveCount = 0;
    if (roses >= 100) {
      doveCount = 4;
    } else if (roses >= 65) {
      doveCount = 3;
    } else if (roses >= 35) {
      doveCount = 2;
    } else if (roses >= 15) {
      doveCount = 1;
    }
    if (doveCount == 0) return const SizedBox.shrink();

    const baseAnchors = [
      (0.24, 0.17, 1.00, false),
      (0.75, 0.19, 0.88, true),
      (0.41, 0.11, 0.78, false),
      (0.84, 0.25, 0.82, true),
    ];

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ambientController,
        builder: (context, _) {
          final t = _ambientController.value * math.pi * 2;
          return Stack(
            clipBehavior: Clip.none,
            children: List.generate(doveCount, (i) {
              final anchor = baseAnchors[i];
              final phase = t + i * 1.65;
              final dx = math.sin(phase) * (width * 0.035);
              final dy = math.cos(phase * 1.5) * 4.5;
              final tilt = math.sin(phase) * 0.06;
              final doveSize = width * 0.068 * anchor.$3;
              final left = (width * anchor.$1) - (doveSize / 2) + dx;
              final top = (height * anchor.$2) - (doveSize / 2) + dy;

              Widget img = Image.asset(
                _spriteParadiseDove,
                width: doveSize,
                height: doveSize,
                fit: BoxFit.contain,
                cacheWidth: _cacheWidthForSprite(_spriteParadiseDove),
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
              );
              if (anchor.$4) {
                img = Transform.flip(flipX: true, child: img);
              }
              return Positioned(
                left: left,
                top: top,
                width: doveSize,
                height: doveSize,
                child: Transform.rotate(
                  angle: tilt,
                  child: Opacity(opacity: 0.94, child: img),
                ),
              );
            }),
          );
        },
      ),
    );
  }

  Widget _buildResolvedSpriteImage(
    String assetPath, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.contain,
    Alignment alignment = Alignment.bottomCenter,
  }) {
    final cacheW = _cacheWidthForSprite(assetPath);
    final parsedCloud = _parseCloudSprite(assetPath);
    if (parsedCloud != null) {
      final file = GardenThemePackService.instance
          .cachedSpriteFileFor(parsedCloud.$1, parsedCloud.$2);
      final fallback = _v3FallbackAssets[assetPath] ?? _spriteRiverStream;
      if (file != null) {
        return Image.file(
          file,
          width: width,
          height: height,
          fit: fit,
          alignment: alignment,
          cacheWidth: cacheW,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) {
            GardenThemePackService.instance
                .markSpriteCacheInvalid(parsedCloud.$1, parsedCloud.$2);
            return Image.asset(
              fallback,
              width: width,
              height: height,
              fit: fit,
              alignment: alignment,
              cacheWidth: _cacheWidthForSprite(fallback),
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
            );
          },
        );
      }
      return Image.asset(
        fallback,
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        cacheWidth: _cacheWidthForSprite(fallback),
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
      );
    }
    return Image.asset(
      assetPath,
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      cacheWidth: cacheW,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
    );
  }

  Widget _buildRiverLayer(
    double width,
    double height,
    int riverTier,
    int biomeIdx,
    bool isNight, {
    GardenRealmPackEntry? activePack,
  }) {
    final isV3River = activePack != null &&
        activePack.isV3Sprites &&
        activePack.riverSprite.isNotEmpty &&
        GardenThemePackService.instance.isSpritePackReady(activePack.spritePack);
    final riverKey = isV3River
        ? 'cloud:${activePack.spritePack}:${activePack.riverSprite}'
        : _spriteRiverStream;
    final isStraightCanal =
        isV3River && activePack.riverSprite == 'river_canal_fill';
    final riverW = (isV3River && activePack.riverWidthFactor > 0)
        ? width * activePack.riverWidthFactor
        : width * (0.28 + riverTier * 0.07);
    final riverH = (isV3River && activePack.riverTopY > 0)
        ? height * (1.0 - activePack.riverTopY) + 4
        : ((activePack == null && biomeIdx == 2)
            ? height * 0.30
            : height * 0.54);
    final centerX = _riverCenterXFor(biomeIdx, activePack);
    final opacity = switch (riverTier) {
      1 => 0.85,
      2 => 0.94,
      _ => 1.0,
    };

    return Positioned(
      left: (width * centerX) - (riverW / 2),
      bottom: -4,
      width: riverW,
      height: riverH,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Opacity(
            opacity: opacity,
            child: _buildResolvedSpriteImage(
              riverKey,
              fit: BoxFit.fill,
              alignment: Alignment.bottomCenter,
            ),
          ),
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: _waterController,
              builder: (context, _) {
                return CustomPaint(
                  painter: _RiverFlowPainter(
                    flowT: _waterController.value,
                    riverTier: riverTier,
                    isWaterfall: false,
                    isNight: isNight,
                    isStraightCanal: isStraightCanal,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWaterfallFlowOverlay(
    double width,
    double height,
    int riverTier,
    bool isNight,
  ) {
    final wfW = width * 0.29;
    final wfH = height * 0.37;
    return Positioned(
      left: (width * 0.50) - (wfW / 2),
      top: (height * 0.81) - wfH,
      width: wfW,
      height: wfH,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _waterController,
            builder: (context, _) {
              return CustomPaint(
                painter: _RiverFlowPainter(
                  flowT: _waterController.value,
                  riverTier: riverTier,
                  isWaterfall: true,
                  isNight: isNight,
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildSpriteWidget(
    _GardenSpritePlacement item,
    double canvasWidth,
    double canvasHeight,
  ) {
    final double verticalAspect = canvasHeight / math.max(1.0, canvasWidth);
    final double verticalStretch = (verticalAspect / 0.66).clamp(1.0, 1.55);
    final bool isNaturalDecor = item.category == GardenDhikrType.palm ||
        item.category == GardenDhikrType.tree ||
        item.category == GardenDhikrType.salawat ||
        item.category == GardenDhikrType.treasure;
    final bool isFrontDecor = isNaturalDecor && item.anchorY >= 0.64;
    final double expandScale = isFrontDecor
        ? math.max(1.12, 1.0 + (verticalStretch - 1.0) * 0.72)
        : 1.0;
    final spriteW = canvasWidth * item.widthFactor * expandScale;
    final spriteH = canvasHeight *
        item.heightFactor *
        (isNaturalDecor ? math.sqrt(expandScale) : 1.0);
    final left = (canvasWidth * item.anchorX) - (spriteW / 2);
    final top = (canvasHeight * item.anchorY) - spriteH;
    final shadowW = spriteW * 0.72 * item.shadowScale;
    final shadowH = math.max(5.0, spriteH * 0.11);

    Widget spriteImg = _buildResolvedSpriteImage(
      item.assetPath,
      width: spriteW,
      height: spriteH,
      fit: BoxFit.contain,
      alignment: Alignment.bottomCenter,
    );

    if (item.flipX) {
      spriteImg = Transform.flip(flipX: true, child: spriteImg);
    }

    if (item.swayFactor > 0) {
      final isPalm = item.category == GardenDhikrType.palm;
      final splitY = isPalm ? 0.55 : 0.64;
      final pivotY = spriteH * splitY;

      final staticTrunk = ClipRect(
        clipper: _VerticalSplitClipper(isTop: false, splitY: splitY - 0.015),
        child: spriteImg,
      );
      final crownBase = ClipRect(
        clipper: _VerticalSplitClipper(isTop: true, splitY: splitY + 0.015),
        child: spriteImg,
      );

      final animatedCrown = RepaintBoundary(
        child: AnimatedBuilder(
          animation: _ambientController,
          builder: (context, child) {
            final wave = math.sin(
              (_ambientController.value * math.pi * 2) +
                  (item.anchorX * 7.0) +
                  (item.anchorY * 4.0),
            );
            final skew = wave * item.swayFactor * 1.45;
            final tilt = wave * item.swayFactor * 0.72;
            final cosT = math.cos(tilt);
            final sinT = math.sin(tilt);
            final matrix = Matrix4.rotationZ(tilt)
              ..setEntry(0, 1, cosT * skew - sinT)
              ..setEntry(1, 1, sinT * skew + cosT);
            return Transform(
              alignment: Alignment.topCenter,
              origin: Offset(0, pivotY),
              transform: matrix,
              child: child,
            );
          },
          child: crownBase,
        ),
      );

      spriteImg = SizedBox(
        width: spriteW,
        height: spriteH,
        child: Stack(
          clipBehavior: Clip.none,
          children: [staticTrunk, animatedCrown],
        ),
      );
    }

    if (widget.lastPlantedType != null &&
        item.category == widget.lastPlantedType &&
        _burstController.isAnimating) {
      spriteImg = RepaintBoundary(
        child: AnimatedBuilder(
          animation: _burstController,
          builder: (context, child) {
            final t = _burstController.value;
            final bounce = t < 0.45
                ? 1.0 + math.sin((t / 0.45) * math.pi) * 0.08
                : 1.0;
            return Transform.scale(
              scale: bounce,
              alignment: Alignment.bottomCenter,
              child: child,
            );
          },
          child: spriteImg,
        ),
      );
    }

    return Positioned(
      left: left,
      top: top,
      width: spriteW,
      height: spriteH,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          if (item.isHeroGlow)
            Positioned(
              bottom: _isLanternAsset(item.assetPath)
                  ? spriteH * 0.28
                  : spriteH * 0.08,
              child: Container(
                width: spriteW *
                    (_isLanternAsset(item.assetPath)
                        ? 1.85
                        : 0.92),
                height: spriteH *
                    (_isLanternAsset(item.assetPath)
                        ? 0.92
                        : 0.72),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: _isLanternAsset(item.assetPath)
                        ? [
                            const Color(0xFFFDE68A).withValues(alpha: 0.42),
                            const Color(0xFFF59E0B).withValues(alpha: 0.18),
                            Colors.transparent,
                          ]
                        : [
                            const Color(0xFFFDE68A).withValues(alpha: 0.24),
                            Colors.transparent,
                          ],
                  ),
                ),
              ),
            ),
          if (!item.hideShadow)
            Positioned(
              bottom: -shadowH * 0.35,
              child: Container(
                width: shadowW,
                height: shadowH,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(shadowW),
                  gradient: RadialGradient(
                    colors: [
                      Colors.black.withValues(alpha: 0.32),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          spriteImg,
        ],
      ),
    );
  }
}

class _GardenAtmospherePainter extends CustomPainter {
  final DhikrGardenProfile profile;
  final bool isNight;
  final double ambientT;
  final double waterT;
  final double burstT;
  final GardenDhikrType? lastPlantedType;
  final int biomeIdx;
  final int realmNumber;
  final double palaceCenterX;
  final double riverCenterX;
  final Offset? burstCenterNormalized;

  static const Color _goldLight = Color(0xFFFDE68A);
  static final Paint _haloPaint = Paint();
  static final Paint _rayPaint = Paint();
  static final Path _rayPath = Path();
  static final Paint _motePaint = Paint();
  static final Paint _rainPaint = Paint()..strokeCap = StrokeCap.round;
  static final Paint _shimmerPaint = Paint();
  static final Paint _burstPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.2;

  _GardenAtmospherePainter({
    required this.profile,
    required this.isNight,
    required this.ambientT,
    required this.waterT,
    required this.burstT,
    required this.lastPlantedType,
    required this.biomeIdx,
    required this.realmNumber,
    required this.palaceCenterX,
    required this.riverCenterX,
    this.burstCenterNormalized,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (profile.hasActiveKahfLight) {
      final pulse = 0.85 + 0.15 * math.sin(ambientT * math.pi * 2);
      final haloCenter = Offset(size.width * palaceCenterX, size.height * 0.16);
      final haloRadius = size.width * (0.28 + 0.03 * pulse);
      _haloPaint.shader = RadialGradient(
        colors: [
          const Color(0xFFFFFBEB).withValues(alpha: 0.34 * pulse),
          _goldLight.withValues(alpha: 0.18 * pulse),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCircle(center: haloCenter, radius: haloRadius),
      );
      canvas.drawCircle(haloCenter, haloRadius, _haloPaint);

      const raySpecs = [
        (0.0, 0.15, 0.28, 0.22),
        (-0.08, 0.09, 0.18, 0.13),
        (0.08, 0.09, 0.18, 0.13),
      ];
      final rayHeight = size.height * 0.72;
      final rayBounds = Rect.fromLTWH(0, 0, size.width, rayHeight);
      for (int i = 0; i < raySpecs.length; i++) {
        final spec = raySpecs[i];
        final sway = math.sin(ambientT * math.pi * 2 + i * 1.1) * 0.012;
        final topCenter = size.width * (palaceCenterX + spec.$1 + sway);
        final topHalf = size.width * (spec.$2 * 0.5);
        final botHalf = size.width * (spec.$3 * 0.5);
        final path = _rayPath
          ..reset()
          ..moveTo(topCenter - topHalf, 0)
          ..lineTo(topCenter + topHalf, 0)
          ..lineTo(topCenter + botHalf, rayHeight)
          ..lineTo(topCenter - botHalf, rayHeight)
          ..close();
        _rayPaint.shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFFFFFBEB).withValues(alpha: spec.$4 * pulse),
            _goldLight.withValues(alpha: spec.$4 * 0.55 * pulse),
            Colors.transparent,
          ],
        ).createShader(rayBounds);
        canvas.drawPath(path, _rayPaint);
      }

      for (int i = 0; i < 10; i++) {
        final progress = (waterT + i * 0.11) % 1.0;
        final fade = math.sin(progress * math.pi).clamp(0.0, 1.0);
        final spread = (i.isEven ? -1.0 : 1.0) * (0.02 + (i % 5) * 0.025);
        final mx = size.width * (palaceCenterX + spread) +
            math.sin(ambientT * math.pi * 2 + i) * 5.0;
        final my = size.height * (0.64 - progress * 0.58);
        _motePaint.color =
            const Color(0xFFFFFBEB).withValues(alpha: 0.68 * fade);
        canvas.drawCircle(
          Offset(mx, my),
          1.4 + (i % 2) * 0.6,
          _motePaint,
        );
      }
    }

    if (profile.palacesCount == 0 && profile.ikhlasRemainder > 0) {
      final progress = (profile.ikhlasRemainder / 10.0).clamp(0.1, 0.95);
      final center = Offset(size.width * palaceCenterX, size.height * 0.44);
      _haloPaint.shader = RadialGradient(
        colors: [
          _goldLight.withValues(alpha: 0.32 * progress + 0.1),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: 34));
      canvas.drawCircle(center, 34, _haloPaint);
    }

    final int realmGhaith = profile.blessingsCount >= realmNumber
        ? (profile.blessingsCount - realmNumber + 1)
        : 0;
    if (realmGhaith > 0) {
      final int dropCount = (8 + (realmGhaith * 4)).clamp(12, 48);
      final double rainAlpha =
          (0.28 + (realmGhaith.clamp(1, 10) * 0.032)).clamp(0.31, 0.60);
      _rainPaint
        ..color = const Color(0xFF67E8F9).withValues(alpha: rainAlpha)
        ..strokeWidth = realmGhaith >= 5
            ? 1.8
            : (realmGhaith >= 3 ? 1.55 : 1.3);
      for (int i = 0; i < dropCount; i++) {
        final double phaseOffset = (i / dropCount) + ((i * 7) % 13) * 0.031;
        final double progress = (waterT + phaseOffset) % 1.0;
        final rx =
            size.width * (0.05 + ((i * 23) % 90) / 100.0) - progress * 10;
        final ry = -12.0 + progress * (size.height * 0.96 + 12.0);
        final double streak = realmGhaith >= 5
            ? 11.5
            : (realmGhaith >= 3 ? 10.0 : 8.5);
        canvas.drawLine(
          Offset(rx, ry),
          Offset(rx - 2.6, ry + streak),
          _rainPaint,
        );
      }
    }

    if (profile.riverTier >= 2) {
      final shimmerAlpha =
          (0.35 + 0.35 * math.sin(ambientT * math.pi * 2)).clamp(0.15, 0.8);
      _shimmerPaint.color = Colors.white.withValues(alpha: shimmerAlpha);
      for (int i = 0; i < 6; i++) {
        final sx = size.width * (riverCenterX + (i.isEven ? -0.025 : 0.025));
        final sy = size.height * (0.58 + i * 0.065);
        canvas.drawCircle(Offset(sx, sy), 1.8, _shimmerPaint);
      }
    }

    if (burstT > 0 && burstT < 1.0) {
      final center = burstCenterNormalized != null
          ? Offset(
              size.width * burstCenterNormalized!.dx,
              size.height * burstCenterNormalized!.dy,
            )
          : switch (lastPlantedType) {
              GardenDhikrType.palm => Offset(
                  size.width * (biomeIdx == 1 || biomeIdx == 2 ? 0.78 : 0.22),
                  size.height * 0.58,
                ),
              GardenDhikrType.tree => Offset(
                  size.width * (biomeIdx == 1 || biomeIdx == 2 ? 0.22 : 0.78),
                  size.height * 0.58,
                ),
              GardenDhikrType.treasure =>
                Offset(size.width * 0.68, size.height * 0.82),
              GardenDhikrType.ikhlas => Offset(
                  size.width * palaceCenterX,
                  size.height * 0.42,
                ),
              GardenDhikrType.salawat || null => Offset(
                  size.width * 0.48,
                  size.height * 0.78,
                ),
            };
      final radius = 14 + burstT * 52;
      final alpha = (1.0 - burstT).clamp(0.0, 1.0);
      _burstPaint.color = _goldLight.withValues(alpha: alpha);
      canvas.drawCircle(center, radius, _burstPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _GardenAtmospherePainter oldDelegate) {
    return oldDelegate.ambientT != ambientT ||
        oldDelegate.waterT != waterT ||
        oldDelegate.burstT != burstT ||
        oldDelegate.isNight != isNight ||
        oldDelegate.lastPlantedType != lastPlantedType ||
        oldDelegate.biomeIdx != biomeIdx ||
        oldDelegate.realmNumber != realmNumber ||
        oldDelegate.palaceCenterX != palaceCenterX ||
        oldDelegate.riverCenterX != riverCenterX ||
        oldDelegate.burstCenterNormalized != burstCenterNormalized ||
        !identical(oldDelegate.profile, profile);
  }
}

class _SkyCelestialPainter extends CustomPainter {
  final bool isNight;
  final bool isSunset;
  final int realmNumber;

  const _SkyCelestialPainter({
    required this.isNight,
    required this.isSunset,
    required this.realmNumber,
  });

  static (Offset, double) celestialGeometry(
    Size size,
    int realmNumber,
    bool isSunset,
  ) {
    final double xDrift = ((realmNumber % 5) - 2) * 0.022;
    final double yDrift = ((realmNumber % 3) - 1) * 0.022;
    final double baseX = (realmNumber.isEven ? 0.21 : 0.79) + xDrift;
    final double cx = size.width * baseX.clamp(0.14, 0.86);
    final double cy =
        size.height * ((isSunset ? 0.21 : 0.17) + yDrift).clamp(0.12, 0.26);
    final double baseR = math.min(size.width, size.height) *
        (0.082 + (realmNumber % 3) * 0.009);
    return (Offset(cx, cy), baseR);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final int moonPhase = realmNumber % 6;
    final int sunStyle = realmNumber % 4;
    final (center, baseR) = celestialGeometry(size, realmNumber, isSunset);
    final double cx = center.dx;
    final double cy = center.dy;

    if (isNight) {
      canvas.drawCircle(
        center,
        baseR * 3.3,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFE0F2FE).withValues(alpha: moonPhase == 0 ? 0.34 : 0.27),
              const Color(0xFF93C5FD).withValues(alpha: 0.11),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: center, radius: baseR * 3.3)),
      );

      if (moonPhase != 0) {
        canvas.drawCircle(
          center,
          baseR,
          Paint()..color = const Color(0xFF1E293B).withValues(alpha: 0.28),
        );
        canvas.drawCircle(
          center,
          baseR,
          Paint()
            ..shader = RadialGradient(
              center: const Alignment(0.3, 0.2),
              colors: [
                const Color(0xFF94A3B8).withValues(alpha: 0.22),
                Colors.transparent,
              ],
            ).createShader(Rect.fromCircle(center: center, radius: baseR)),
        );
        canvas.drawCircle(
          center,
          baseR,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8
            ..color = const Color(0xFFCBD5E1).withValues(alpha: 0.18),
        );
      }

      final starPaint = Paint()
        ..color = const Color(0xFFFFFBEB).withValues(alpha: 0.78);
      final int starCount = 4 + (realmNumber % 3);
      for (int i = 0; i < starCount; i++) {
        final angle = (realmNumber * 0.7) + (i * 1.35);
        final dist = baseR * (1.45 + (i % 3) * 0.48);
        final sx = cx + math.cos(angle) * dist;
        final sy = (cy + math.sin(angle) * dist * 0.65)
            .clamp(6.0, size.height * 0.34);
        canvas.drawCircle(Offset(sx, sy), i.isEven ? 1.5 : 1.1, starPaint);
      }
      return;
    }

    final Color coreColor =
        isSunset ? const Color(0xFFFFF7ED) : const Color(0xFFFFFBEB);
    final Color midColor =
        isSunset ? const Color(0xFFFDBA74) : const Color(0xFFFDE68A);
    final Color outerColor =
        isSunset ? const Color(0xFFFB923C) : const Color(0xFFFCD34D);

    final double haloScale = sunStyle == 2 ? 4.4 : 3.6;
    canvas.drawCircle(
      center,
      baseR * haloScale,
      Paint()
        ..shader = RadialGradient(
          colors: [
            midColor.withValues(alpha: isSunset ? 0.38 : 0.32),
            outerColor.withValues(alpha: isSunset ? 0.16 : 0.12),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCircle(center: center, radius: baseR * haloScale),
        ),
    );
    if (sunStyle == 1) {
      canvas.drawCircle(
        center,
        baseR * 1.55,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = midColor.withValues(alpha: 0.24),
      );
      canvas.drawCircle(
        center,
        baseR * 2.15,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = outerColor.withValues(alpha: 0.14),
      );
    } else if (sunStyle == 3) {
      final bloomPaint = Paint()
        ..color = midColor.withValues(alpha: isSunset ? 0.11 : 0.09);
      for (int i = 0; i < 6; i++) {
        final angle = (i * math.pi / 3.0) + (realmNumber * 0.2);
        final path = Path()
          ..moveTo(center.dx, center.dy)
          ..lineTo(
            center.dx + math.cos(angle - 0.12) * baseR * 2.9,
            center.dy + math.sin(angle - 0.12) * baseR * 2.9,
          )
          ..lineTo(
            center.dx + math.cos(angle + 0.12) * baseR * 2.9,
            center.dy + math.sin(angle + 0.12) * baseR * 2.9,
          )
          ..close();
        canvas.drawPath(path, bloomPaint);
      }
    }
    canvas.drawCircle(
      center,
      baseR * (sunStyle == 2 ? 1.12 : 0.92),
      Paint()
        ..shader = RadialGradient(
          colors: [
            coreColor.withValues(alpha: sunStyle == 2 ? 0.80 : 0.96),
            midColor.withValues(alpha: sunStyle == 2 ? 0.45 : 0.82),
          ],
        ).createShader(
          Rect.fromCircle(
            center: center,
            radius: baseR * (sunStyle == 2 ? 1.12 : 0.92),
          ),
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _SkyCelestialPainter oldDelegate) {
    return oldDelegate.isNight != isNight ||
        oldDelegate.isSunset != isSunset ||
        oldDelegate.realmNumber != realmNumber;
  }
}

class _MoonPhaseClipper extends CustomClipper<Path> {
  final int phase;

  const _MoonPhaseClipper(this.phase);

  @override
  Path getClip(Size size) {
    final double r = size.width / 2;
    final Offset c = Offset(r, r);
    final outer = Path()..addOval(Rect.fromCircle(center: c, radius: r));
    if (phase == 0) return outer;
    if (phase == 2) {
      final shade = Path()
        ..addRect(Rect.fromLTRB(c.dx + r * 0.06, 0, size.width, size.height));
      return Path.combine(PathOperation.difference, outer, shade);
    }
    final (dxFactor, dyFactor, cutRadiusFactor) = switch (phase) {
      1 => (0.96, -0.14, 0.90),
      3 => (0.36, -0.18, 0.84),
      4 => (-0.36, -0.18, 0.84),
      _ => (-0.96, -0.14, 0.90),
    };
    final inner = Path()
      ..addOval(
        Rect.fromCircle(
          center: Offset(c.dx + r * dxFactor, c.dy + r * dyFactor),
          radius: r * cutRadiusFactor,
        ),
      );
    return Path.combine(PathOperation.difference, outer, inner);
  }

  @override
  bool shouldReclip(covariant _MoonPhaseClipper oldClipper) =>
      oldClipper.phase != phase;
}

class _VerticalSplitClipper extends CustomClipper<Rect> {
  final bool isTop;
  final double splitY;

  const _VerticalSplitClipper({
    required this.isTop,
    required this.splitY,
  });

  @override
  Rect getClip(Size size) {
    if (isTop) {
      return Rect.fromLTWH(0, 0, size.width, size.height * splitY);
    }
    return Rect.fromLTWH(
      0,
      size.height * splitY,
      size.width,
      size.height * (1.0 - splitY),
    );
  }

  @override
  bool shouldReclip(covariant _VerticalSplitClipper oldClipper) {
    return oldClipper.isTop != isTop || oldClipper.splitY != splitY;
  }
}

class _RiverFlowPainter extends CustomPainter {
  final double flowT;
  final int riverTier;
  final bool isWaterfall;
  final bool isNight;
  final bool isStraightCanal;

  const _RiverFlowPainter({
    required this.flowT,
    required this.riverTier,
    required this.isWaterfall,
    required this.isNight,
    this.isStraightCanal = false,
  });

  static Size? _cachedClipSize;
  static Path? _cachedClipPath;
  static Size? _cachedCanalClipSize;
  static Path? _cachedCanalClipPath;
  static final Paint _sheenPaint = Paint();
  static final Paint _causticPaint = Paint();
  static final Paint _streakPaint = Paint();
  static final Paint _glintPaint = Paint();
  static final Paint _shorePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.4;

  static Path _getClipPath(Size size) {
    if (_cachedClipSize == size && _cachedClipPath != null) {
      return _cachedClipPath!;
    }
    final path = Path()
      ..moveTo(size.width * 0.34, size.height * 0.04)
      ..quadraticBezierTo(
        size.width * 0.56,
        size.height * 0.30,
        size.width * 0.42,
        size.height * 0.56,
      )
      ..quadraticBezierTo(
        size.width * 0.32,
        size.height * 0.78,
        size.width * 0.30,
        size.height,
      )
      ..lineTo(size.width * 0.72, size.height)
      ..quadraticBezierTo(
        size.width * 0.76,
        size.height * 0.75,
        size.width * 0.64,
        size.height * 0.50,
      )
      ..quadraticBezierTo(
        size.width * 0.56,
        size.height * 0.25,
        size.width * 0.54,
        size.height * 0.04,
      )
      ..close();
    _cachedClipSize = size;
    _cachedClipPath = path;
    return path;
  }

  static Path _getCanalClipPath(Size size) {
    if (_cachedCanalClipSize == size && _cachedCanalClipPath != null) {
      return _cachedCanalClipPath!;
    }
    final path = Path()
      ..moveTo(size.width * 0.20, 0)
      ..lineTo(size.width * 0.80, 0)
      ..lineTo(size.width * 0.98, size.height)
      ..lineTo(size.width * 0.02, size.height)
      ..close();
    _cachedCanalClipSize = size;
    _cachedCanalClipPath = path;
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (isWaterfall) {
      _paintWaterfall(canvas, size);
      return;
    }

    final clipPath = isStraightCanal ? _getCanalClipPath(size) : _getClipPath(size);
    canvas.save();
    canvas.clipPath(clipPath);

    final baseTint = isNight ? const Color(0xFFBAE6FD) : const Color(0xFFE0F2FE);
    final sheenShift = math.sin(flowT * math.pi * 2) * 0.08;
    _sheenPaint.shader = LinearGradient(
      begin: Alignment(0.0, -1.0 + sheenShift),
      end: Alignment(0.0, 1.0 + sheenShift),
      colors: [
        baseTint.withValues(alpha: 0.04),
        baseTint.withValues(alpha: 0.14 + riverTier * 0.02),
        const Color(0xFF0284C7).withValues(alpha: 0.06),
        baseTint.withValues(alpha: 0.10),
      ],
      stops: const [0.0, 0.35, 0.68, 1.0],
    ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, _sheenPaint);

    for (int i = 0; i < 8; i++) {
      final t = (flowT + i / 8.0) % 1.0;
      final fade = math.sin(t * math.pi).clamp(0.0, 1.0);
      final persp = 0.38 + t * 0.68;
      final meander = isStraightCanal
          ? 0.0
          : math.sin(t * math.pi * 2.2) * (size.width * 0.065);
      final lane = ((i % 3) - 1) * size.width * (0.045 + t * 0.055);
      final cx = size.width * 0.50 + meander + lane;
      final cy = size.height * (0.06 + t * 0.90);
      final rx = size.width * 0.11 * persp;
      final ry = size.height * 0.036 * persp;
      final rect = Rect.fromCenter(
        center: Offset(cx, cy),
        width: rx * 2,
        height: ry * 2,
      );
      _causticPaint.shader = RadialGradient(
        colors: [
          baseTint.withValues(alpha: fade * (0.32 + riverTier * 0.03)),
          baseTint.withValues(alpha: fade * 0.06),
          Colors.transparent,
        ],
      ).createShader(rect);
      canvas.drawOval(rect, _causticPaint);
    }

    for (int i = 0; i < 12; i++) {
      final t = (flowT * 2.0 + i / 12.0) % 1.0;
      final fade = math.sin(t * math.pi).clamp(0.0, 1.0);
      final persp = 0.42 + t * 0.62;
      final meander = isStraightCanal
          ? 0.0
          : math.sin(t * math.pi * 2.2) * (size.width * 0.065);
      final lane = ((i % 4) - 1.5) * size.width * (0.03 + t * 0.04);
      _streakPaint.color =
          Colors.white.withValues(alpha: fade * (0.26 + riverTier * 0.03));
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(
            size.width * 0.50 + meander + lane,
            size.height * (0.05 + t * 0.92),
          ),
          width: size.width * 0.016 * persp,
          height: size.height * 0.085 * persp,
        ),
        _streakPaint,
      );
    }

    final glintColor = isNight ? const Color(0xFFE0F2FE) : const Color(0xFFFFFBEB);
    for (int i = 0; i < 14; i++) {
      final t = (flowT + i * 0.071) % 1.0;
      final twinkle =
          (0.5 + 0.5 * math.sin((flowT * math.pi * 4) + i * 2.1)).clamp(0.0, 1.0);
      final edgeFade = math.sin(t * math.pi).clamp(0.0, 1.0);
      final persp = 0.45 + t * 0.55;
      final sx = size.width * (0.40 + ((i * 17) % 24) / 100.0) +
          math.sin(t * math.pi * 2) * (size.width * 0.05);
      final sy = size.height * (0.08 + t * 0.86);
      _glintPaint.color =
          glintColor.withValues(alpha: edgeFade * twinkle * 0.82);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(sx, sy),
          width: (3.2 + (i % 3) * 1.6) * persp,
          height: (1.0 + (i % 2) * 0.4) * persp,
        ),
        _glintPaint,
      );
    }

    final shoreBreath = 0.5 + 0.5 * math.sin(flowT * math.pi * 2);
    _shorePaint.color = baseTint.withValues(alpha: 0.14 + shoreBreath * 0.10);
    canvas.drawPath(clipPath, _shorePaint);

    canvas.restore();
  }

  void _paintWaterfall(Canvas canvas, Size size) {
    final streakPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < 10; i++) {
      final t = (flowT * 1.4 + i * 0.17) % 1.0;
      final fade = (t < 0.15
              ? t / 0.15
              : (t > 0.82 ? (1.0 - t) / 0.18 : 1.0))
          .clamp(0.0, 1.0);
      final sx = size.width * (0.36 + (i % 5) * 0.07);
      final sy = size.height * (0.18 + t * 0.64);
      final streakLen = 10.0 + (i % 3) * 4.0;
      streakPaint
        ..color = Colors.white.withValues(alpha: fade * 0.48)
        ..strokeWidth = 1.6;
      canvas.drawLine(Offset(sx, sy), Offset(sx, sy + streakLen), streakPaint);
    }

    final splashPulse = 0.5 + 0.5 * math.sin(flowT * math.pi * 2);
    final foamPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = Colors.white.withValues(alpha: 0.25 + splashPulse * 0.22);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.50, size.height * 0.88),
        width: size.width * (0.42 + splashPulse * 0.08),
        height: 8.0 + splashPulse * 3.0,
      ),
      foamPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RiverFlowPainter oldDelegate) {
    return oldDelegate.flowT != flowT ||
        oldDelegate.riverTier != riverTier ||
        oldDelegate.isWaterfall != isWaterfall ||
        oldDelegate.isNight != isNight ||
        oldDelegate.isStraightCanal != isStraightCanal;
  }
}
