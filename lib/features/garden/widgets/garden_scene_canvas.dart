import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import '../models/dhikr_garden.dart';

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
  };

  static int _cacheWidthForSprite(String assetPath) =>
      _spriteCacheWidths[assetPath] ?? 300;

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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 7),
    )..repeat(reverse: true);
    _waterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat();
    _burstController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_precached) return;
    _precached = true;
    _warmGardenAssets();
  }

  @override
  void didUpdateWidget(covariant GardenSceneCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.burstNonce != oldWidget.burstNonce && widget.burstNonce > 0) {
      _burstController.forward(from: 0);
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
      _warmGardenAssets();
    }
  }

  void _warmGardenAssets() {
    if (!mounted) return;
    final mood = _resolveTimeMood();
    final effectiveProfile = widget.profile.forRealm(widget.realmNumber);
    final activeBg = _bgAssetFor(mood);
    precacheImage(
      ResizeImage.resizeIfNeeded(_bgCacheWidth, null, AssetImage(activeBg)),
      context,
      onError: (_, __) {},
    );

    final neededSprites = <String>{
      if (effectiveProfile.riverTier > 0) _spriteRiverStream,
      if (effectiveProfile.salawatRosesCount >= 15) _spriteParadiseDove,
      ..._buildPlacements(
        effectiveProfile,
        isExpanded: widget.height >= 290,
      ).map((p) => p.assetPath),
    };
    for (final path in neededSprites) {
      precacheImage(
        ResizeImage.resizeIfNeeded(
          _cacheWidthForSprite(path),
          null,
          AssetImage(path),
        ),
        context,
        onError: (_, __) {},
      );
    }

    if (widget.profile.unlockedRealmsCount > 1) {
      final nextBiomeIdx = (widget.realmNumber % 4).clamp(0, 3);
      final nextBg = _bgAssetForBiome(nextBiomeIdx, mood);
      if (nextBg != activeBg) {
        precacheImage(
          ResizeImage.resizeIfNeeded(_bgCacheWidth, null, AssetImage(nextBg)),
          context,
          onError: (_, __) {},
        );
      }
    }
  }

  @override
  void dispose() {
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

  int get _biomeIndex => ((widget.realmNumber - 1) % 4).clamp(0, 3);

  String _bgAssetForBiome(int biomeIdx, GardenTimeMood mood) {
    if (biomeIdx > 0) {
      return _extraBiomes[biomeIdx - 1];
    }
    return switch (mood) {
      GardenTimeMood.fajr || GardenTimeMood.day =>
        'assets/images/garden/garden_bg_day.webp',
      GardenTimeMood.sunset => 'assets/images/garden/garden_bg_sunset.webp',
      GardenTimeMood.night => 'assets/images/garden/garden_bg_night.webp',
    };
  }

  String _bgAssetFor(GardenTimeMood mood) => _bgAssetForBiome(_biomeIndex, mood);

  double _riverCenterXFor(int biomeIdx) => switch (biomeIdx) {
        1 => 0.56,
        _ => 0.50,
      };

  GardenElementZone _hitZone(Offset local, Size size, DhikrGardenProfile effective) {
    final nx = (local.dx / size.width).clamp(0.0, 1.0);
    final ny = (local.dy / size.height).clamp(0.0, 1.0);
    final biomeIdx = _biomeIndex;
    final riverX = _riverCenterXFor(biomeIdx);

    if (effective.hasActiveKahfLight && ny < 0.22 && nx > 0.30 && nx < 0.70) {
      return GardenElementZone.light;
    }
    final palaceCx = biomeIdx == 1 ? 0.37 : 0.50;
    if ((effective.salawatRosesCount >= 15 || effective.palacesCount >= 5) &&
        (nx - palaceCx).abs() < 0.095 &&
        ny >= 0.35 &&
        ny <= 0.58) {
      return GardenElementZone.floralArch;
    }
    final bool hasL1 = effective.palacesCount >= 2 ||
        effective.palmsCount >= 10 ||
        effective.nightLanternsCount >= 1 ||
        effective.totalPlantings >= 25;
    final bool hasL2 = effective.palacesCount >= 8 ||
        effective.palmsCount >= 28 ||
        effective.totalPlantings >= 60;
    final l1X = biomeIdx == 1 ? 0.24 : 0.39;
    final l2X = biomeIdx == 1 ? 0.50 : 0.61;
    final l1Y = biomeIdx == 1 ? 0.59 : 0.58;
    final l2Y = biomeIdx == 1 ? 0.60 : 0.58;
    if ((hasL1 && (nx - l1X).abs() < 0.045 && ny >= l1Y - 0.18 && ny <= l1Y + 0.03) ||
        (hasL2 && (nx - l2X).abs() < 0.045 && ny >= l2Y - 0.18 && ny <= l2Y + 0.03)) {
      return GardenElementZone.lantern;
    }
    if (biomeIdx == 2 &&
        effective.riverTier > 0 &&
        (nx - 0.50).abs() < 0.14 &&
        ny >= 0.45 &&
        ny <= 0.82) {
      return GardenElementZone.waterfall;
    }
    final f1X = biomeIdx == 1 ? 0.28 : (biomeIdx == 2 ? 0.20 : 0.66);
    final f1Y = biomeIdx == 1 ? 0.82 : (biomeIdx == 2 ? 0.80 : 0.90);
    final f2X = biomeIdx == 1 ? 0.81 : (biomeIdx == 2 ? 0.80 : 0.37);
    final f2Y = biomeIdx == 1 ? 0.82 : (biomeIdx == 2 ? 0.80 : 0.82);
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
  ) {
    final palaces = profile.palacesCount;
    if (palaces <= 0) return;

    final double cx = biomeIdx == 1 ? 0.37 : 0.50;
    final double cy = biomeIdx == 1 ? 0.46 : (biomeIdx == 2 ? 0.46 : 0.472);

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
      ));
    }

    final List<(int, String, double, double, double, bool)> wings =
        biomeIdx == 1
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
              ];

    for (final w in wings) {
      if (palaces < w.$1) continue;
      if (palaces >= 10 &&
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
  }) {
    if (riverTier <= 0) return false;
    final riverX = _riverCenterXFor(biomeIdx);
    if (biomeIdx == 2 &&
        (x - 0.50).abs() < (0.125 + itemPadX) &&
        y >= 0.48 &&
        y <= 0.82) {
      return true;
    }
    final double riverTop = biomeIdx == 2 ? 0.70 : 0.46;
    if (y < riverTop - 0.025) return false;
    final double t = ((y - riverTop) / (1.0 - riverTop)).clamp(0.0, 1.0);
    final double scaled = t * (_riverRibbonBounds.length - 1);
    final int idx = scaled.floor().clamp(0, _riverRibbonBounds.length - 2);
    final double frac = scaled - idx;
    final a = _riverRibbonBounds[idx];
    final b = _riverRibbonBounds[idx + 1];
    final double minU = a.$1 + (b.$1 - a.$1) * frac;
    final double maxU = a.$2 + (b.$2 - a.$2) * frac;
    final double riverW = 0.28 + riverTier * 0.07;
    final double leftBank = riverX + (minU - 0.5) * riverW;
    final double rightBank = riverX + (maxU - 0.5) * riverW;
    return x >= leftBank - itemPadX && x <= rightBank + itemPadX;
  }

  bool _isTallFoliageBlockedByLandmark(
    _SlotSpec slot,
    List<_GardenSpritePlacement> landmarks,
    int riverTier,
    int palacesCount,
    int biomeIdx,
  ) {
    if (palacesCount > 0 && slot.y < 0.56) {
      final palaceCenterX = biomeIdx == 1 ? 0.44 : 0.50;
      if ((slot.x - palaceCenterX).abs() < 0.36) {
        return true;
      }
    }
    if (_isInsideRiverCorridor(
      slot.x,
      slot.y,
      biomeIdx,
      riverTier,
      itemPadX: 0.055,
    )) {
      return true;
    }
    for (final lm in landmarks) {
      if (slot.y < lm.anchorY - 0.005) continue;
      final clearX = lm.assetPath == _spriteMarbleFountain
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
    int riverTier,
  ) {
    if (_isInsideRiverCorridor(
      slot.x,
      slot.y,
      biomeIdx,
      riverTier,
      itemPadX: 0.040,
    )) {
      return true;
    }
    for (final lm in landmarks) {
      if (lm.assetPath == _spriteMarbleFountain) {
        if ((slot.x - lm.anchorX).abs() < 0.056 &&
            slot.y >= lm.anchorY - 0.01 &&
            slot.y <= lm.anchorY + 0.06) {
          return true;
        }
      } else if (lm.assetPath == _spriteLanternPillar) {
        if ((slot.x - lm.anchorX).abs() < 0.036 &&
            (slot.y - lm.anchorY).abs() < 0.04) {
          return true;
        }
      } else if (lm.assetPath == _spriteGoldenBridge ||
          lm.assetPath == _spriteWaterfallCascade) {
        if ((slot.x - lm.anchorX).abs() < 0.11 &&
            slot.y >= lm.anchorY - 0.03 &&
            slot.y <= lm.anchorY + 0.05) {
          return true;
        }
      } else if (lm.assetPath == _spriteFloralArch) {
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
    bool isExpanded = false,
  }) {
    final items = <_GardenSpritePlacement>[];
    final landmarks = <_GardenSpritePlacement>[];
    final biomeIdx = _biomeIndex;
    final riverX = _riverCenterXFor(biomeIdx);
    final double palaceCx = biomeIdx == 1 ? 0.37 : 0.50;

    _addPalacePlacements(items, profile, biomeIdx);

    final bool hasL1 = profile.palacesCount >= 2 ||
        profile.palmsCount >= 10 ||
        profile.nightLanternsCount >= 1 ||
        profile.totalPlantings >= 25;
    final bool hasL2 = profile.palacesCount >= 8 ||
        profile.palmsCount >= 28 ||
        profile.totalPlantings >= 60;

    if (hasL1) {
      landmarks.add(_GardenSpritePlacement(
        assetPath: _spriteLanternPillar,
        anchorX: biomeIdx == 1 ? 0.24 : 0.39,
        anchorY: biomeIdx == 1 ? 0.59 : 0.58,
        widthFactor: 0.068,
        heightFactor: 0.175,
        shadowScale: 0.55,
        isHeroGlow: true,
      ));
    }
    if (hasL2) {
      landmarks.add(_GardenSpritePlacement(
        assetPath: _spriteLanternPillar,
        anchorX: biomeIdx == 1 ? 0.50 : 0.61,
        anchorY: biomeIdx == 1 ? 0.60 : 0.58,
        widthFactor: 0.068,
        heightFactor: 0.175,
        flipX: biomeIdx != 1,
        shadowScale: 0.55,
        isHeroGlow: true,
      ));
    }

    if (biomeIdx == 2 && profile.riverTier > 0) {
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
    final double bridgeY = biomeIdx == 2 ? 0.85 : 0.69;

    if (profile.salawatRosesCount >= 15 || profile.palacesCount >= 5) {
      landmarks.add(_GardenSpritePlacement(
        assetPath: _spriteFloralArch,
        anchorX: palaceCx,
        anchorY: 0.565,
        widthFactor: 0.155,
        heightFactor: 0.215,
        shadowScale: 0.72,
        isHeroGlow: true,
      ));
    }

    if (bridgeReady) {
      landmarks.add(_GardenSpritePlacement(
        assetPath: _spriteGoldenBridge,
        anchorX: riverX,
        anchorY: bridgeY,
        widthFactor: biomeIdx == 2 ? 0.24 : 0.25,
        heightFactor: biomeIdx == 2 ? 0.17 : 0.185,
        hideShadow: true,
        isHeroGlow: true,
      ));
    }

    final f1X = biomeIdx == 1 ? 0.28 : (biomeIdx == 2 ? 0.20 : 0.66);
    final f1Y = biomeIdx == 1 ? 0.82 : (biomeIdx == 2 ? 0.80 : 0.90);
    final f2X = biomeIdx == 1 ? 0.81 : (biomeIdx == 2 ? 0.80 : 0.37);
    final f2Y = biomeIdx == 1 ? 0.82 : (biomeIdx == 2 ? 0.80 : 0.82);

    if (profile.fountainsCount >= 1) {
      landmarks.add(_GardenSpritePlacement(
        assetPath: _spriteMarbleFountain,
        anchorX: f1X,
        anchorY: f1Y,
        widthFactor: 0.132,
        heightFactor: 0.19,
        shadowScale: 0.85,
        isHeroGlow: true,
      ));
    }
    if (profile.fountainsCount >= 2) {
      landmarks.add(_GardenSpritePlacement(
        assetPath: _spriteMarbleFountain,
        anchorX: f2X,
        anchorY: f2Y,
        widthFactor: 0.132,
        heightFactor: 0.19,
        flipX: true,
        shadowScale: 0.85,
        isHeroGlow: true,
      ));
    }

    items.addAll(landmarks);

    final palmSlots = switch (biomeIdx) {
      1 => _oasisPalmSlots,
      2 => _highlandPalmSlots,
      3 => _terracePalmSlots,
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
      )) {
        continue;
      }
      final double horizonScale =
          (profile.palacesCount > 0 && slot.y < 0.62) ? 0.80 : 1.0;
      final String palmAsset;
      if (profile.palmTier >= 3 || biomeIdx == 1) {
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
        )) {
          continue;
        }
        items.add(_GardenSpritePlacement(
          assetPath: i.isEven ? _spritePalmRoyal : _spritePalmGolden,
          anchorX: slot.x,
          anchorY: slot.y,
          widthFactor: 0.15 * slot.scale,
          heightFactor: 0.31 * slot.scale,
          flipX: slot.flipX,
          shadowScale: 0.70 * slot.scale,
          category: GardenDhikrType.palm,
        ));
      }
    }

    final treeSlots = switch (biomeIdx) {
      1 => _oasisTreeSlots,
      2 => _highlandTreeSlots,
      3 => _terraceTreeSlots,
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
      )) {
        continue;
      }
      final double horizonScale =
          (profile.palacesCount > 0 && slot.y < 0.62) ? 0.80 : 1.0;
      final String treeAsset = switch (i % 3) {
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
        )) {
          continue;
        }
        items.add(_GardenSpritePlacement(
          assetPath: i.isEven ? _spriteTreeFlowering : _spriteTreeGolden,
          anchorX: slot.x,
          anchorY: slot.y,
          widthFactor: 0.16 * slot.scale,
          heightFactor: 0.28 * slot.scale,
          flipX: slot.flipX,
          shadowScale: 0.80 * slot.scale,
          category: GardenDhikrType.tree,
        ));
      }
    }

    final roseSlots = switch (biomeIdx) {
      1 => _oasisRoseSlots,
      2 => _highlandRoseSlots,
      3 => _terraceRoseSlots,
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
      )) {
        continue;
      }
      final String roseAsset = switch (i % 3) {
        0 => _spriteRoseBush,
        1 => _spriteRoseWhite,
        _ => _spriteRoseCrimson,
      };
      items.add(_GardenSpritePlacement(
        assetPath: roseAsset,
        anchorX: slot.x,
        anchorY: slot.y,
        widthFactor: 0.092 * slot.scale,
        heightFactor: 0.135 * slot.scale,
        flipX: slot.flipX,
        shadowScale: 0.62 * slot.scale,
        category: GardenDhikrType.salawat,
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
        )) {
          continue;
        }
        items.add(_GardenSpritePlacement(
          assetPath: i.isEven ? _spriteRoseCrimson : _spriteRoseBush,
          anchorX: slot.x,
          anchorY: slot.y,
          widthFactor: 0.094 * slot.scale,
          heightFactor: 0.138 * slot.scale,
          flipX: slot.flipX,
          shadowScale: 0.62 * slot.scale,
          category: GardenDhikrType.salawat,
        ));
      }
    }

    final treasureSlots = switch (biomeIdx) {
      1 => _oasisTreasureSlots,
      2 => _highlandTreasureSlots,
      3 => _terraceTreasureSlots,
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
      )) {
        continue;
      }
      final String treasureAsset = switch (i % 3) {
        0 => _spriteTreasureChest,
        1 => _spriteTreasureJewels,
        _ => _spriteTreasureUrn,
      };
      items.add(_GardenSpritePlacement(
        assetPath: treasureAsset,
        anchorX: slot.x,
        anchorY: slot.y,
        widthFactor: 0.074 * slot.scale,
        heightFactor: 0.115 * slot.scale,
        flipX: slot.flipX,
        shadowScale: 0.70 * slot.scale,
        category: GardenDhikrType.treasure,
        isHeroGlow: i < 4 && profile.treasureTier >= 3,
      ));
    }

    items.sort((a, b) => a.anchorY.compareTo(b.anchorY));
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final mood = _resolveTimeMood();
    final bgAsset = _bgAssetFor(mood);
    final isNight = mood == GardenTimeMood.night;
    final biomeIdx = _biomeIndex;
    final effectiveProfile = widget.profile.forRealm(widget.realmNumber);
    final isTrulyEmpty = effectiveProfile.totalPlantings == 0 &&
        effectiveProfile.riverTier == 0 &&
        (widget.realmNumber > 1 ||
            (!effectiveProfile.hasActiveKahfLight &&
                effectiveProfile.ikhlasRemainder == 0));
    final placements = _buildPlacements(
      effectiveProfile,
      isExpanded: widget.height >= 290,
    );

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
                      _hitZone(details.localPosition, size, effectiveProfile),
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
                    child: Image.asset(
                      bgAsset,
                      key: ValueKey<String>('${bgAsset}_${mood.name}'),
                      fit: BoxFit.cover,
                      width: width,
                      height: widget.height,
                      cacheWidth: _bgCacheWidth,
                      gaplessPlayback: true,
                      color: biomeIdx > 0 && isNight
                          ? const Color(0xFF0A1D3A).withValues(alpha: 0.56)
                          : (biomeIdx > 0 && mood == GardenTimeMood.sunset
                              ? const Color(0xFFEA580C).withValues(alpha: 0.22)
                              : null),
                      colorBlendMode: biomeIdx > 0 && isNight
                          ? BlendMode.multiply
                          : (biomeIdx > 0 && mood == GardenTimeMood.sunset
                              ? BlendMode.softLight
                              : null),
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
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
                  if (effectiveProfile.riverTier > 0)
                    _buildRiverLayer(
                      width,
                      widget.height,
                      effectiveProfile.riverTier,
                      biomeIdx,
                      isNight,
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
                  if (biomeIdx == 2 && effectiveProfile.riverTier > 0)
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
                          ),
                        );
                      },
                    ),
                  ),
                  if (widget.lastPlantedType != null)
                    _buildPlantFeedbackBadge(width, widget.height, biomeIdx),
                  if (effectiveProfile.recentBlessings.isNotEmpty)
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: GestureDetector(
                        onTap: widget.onBlessingsTap,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF071A14).withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFF67E8F9).withValues(alpha: 0.6),
                            ),
                          ),
                          child: Text(
                            '💧 غيث ${QuranTextFormatter.toArabicDigits(effectiveProfile.recentBlessings.length.toString())} دعوات',
                            style: GoogleFonts.cairo(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFFA5F3FC),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (isTrulyEmpty)
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: effectiveProfile.recentBlessings.isNotEmpty ? 46 : 14,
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

  Widget _buildPlantFeedbackBadge(
    double width,
    double height,
    int biomeIdx,
  ) {
    final type = widget.lastPlantedType!;
    final (cx, cy, label) = switch (type) {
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
          biomeIdx == 1 ? 0.36 : 0.50,
          0.38,
          '+١ 🏰',
        ),
      GardenDhikrType.salawat => (0.48, 0.72, '+١ 🌸'),
    };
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

  Widget _buildRiverLayer(
    double width,
    double height,
    int riverTier,
    int biomeIdx,
    bool isNight,
  ) {
    final riverW = width * (0.28 + riverTier * 0.07);
    final riverH = biomeIdx == 2 ? height * 0.30 : height * 0.54;
    final centerX = _riverCenterXFor(biomeIdx);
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
            child: Image.asset(
              _spriteRiverStream,
              fit: BoxFit.fill,
              cacheWidth: _cacheWidthForSprite(_spriteRiverStream),
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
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
    final double expandScale =
        isNaturalDecor ? (1.0 + (verticalStretch - 1.0) * 0.72) : 1.0;
    final spriteW = canvasWidth * item.widthFactor * expandScale;
    final spriteH = canvasHeight *
        item.heightFactor *
        (isNaturalDecor ? math.sqrt(expandScale) : 1.0);
    final left = (canvasWidth * item.anchorX) - (spriteW / 2);
    final top = (canvasHeight * item.anchorY) - spriteH;
    final shadowW = spriteW * 0.72 * item.shadowScale;
    final shadowH = math.max(5.0, spriteH * 0.11);

    Widget spriteImg = Image.asset(
      item.assetPath,
      width: spriteW,
      height: spriteH,
      fit: BoxFit.contain,
      alignment: Alignment.bottomCenter,
      cacheWidth: _cacheWidthForSprite(item.assetPath),
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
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

      final animatedCrown = AnimatedBuilder(
        animation: _ambientController,
        builder: (context, child) {
          final wave = math.sin(
            (_ambientController.value * math.pi * 2) +
                (item.anchorX * 7.0) +
                (item.anchorY * 4.0),
          );
          final skew = wave * item.swayFactor * 1.45;
          final tilt = wave * item.swayFactor * 0.72;
          final skewMat = Matrix4.identity()..setEntry(0, 1, skew);
          final matrix = Matrix4.rotationZ(tilt)..multiply(skewMat);
          return Transform(
            alignment: Alignment.topCenter,
            origin: Offset(0, pivotY),
            transform: matrix,
            child: child,
          );
        },
        child: crownBase,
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
        _burstController.status != AnimationStatus.dismissed) {
      spriteImg = AnimatedBuilder(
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
              bottom: spriteH * 0.08,
              child: Container(
                width: spriteW * 0.92,
                height: spriteH * 0.72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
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

  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  _GardenAtmospherePainter({
    required this.profile,
    required this.isNight,
    required this.ambientT,
    required this.waterT,
    required this.burstT,
    required this.lastPlantedType,
    required this.biomeIdx,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (profile.hasActiveKahfLight) {
      final rect = Rect.fromLTWH(
        size.width * 0.34,
        0,
        size.width * 0.32,
        size.height * 0.62,
      );
      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _goldLight.withValues(alpha: 0.26),
            _gold.withValues(alpha: 0.10),
            Colors.transparent,
          ],
        ).createShader(rect);
      canvas.drawRect(rect, paint);
    }

    if (profile.palacesCount == 0 && profile.ikhlasRemainder > 0) {
      final progress = (profile.ikhlasRemainder / 10.0).clamp(0.1, 0.95);
      final cx = biomeIdx == 1 ? 0.36 : 0.50;
      final center = Offset(size.width * cx, size.height * 0.44);
      final auraPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            _goldLight.withValues(alpha: 0.32 * progress + 0.1),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: 34));
      canvas.drawCircle(center, 34, auraPaint);
    }

    if (profile.recentBlessings.isNotEmpty || profile.blessingsCount > 0) {
      final int ghaithLevel = math.max(
        profile.recentBlessings.length,
        profile.blessingsCount,
      );
      final int dropCount = (10 + (ghaithLevel * 3)).clamp(10, 42);
      final double rainAlpha =
          (0.34 + (ghaithLevel.clamp(1, 10) * 0.024)).clamp(0.34, 0.58);
      final rainPaint = Paint()
        ..color = const Color(0xFF67E8F9).withValues(alpha: rainAlpha)
        ..strokeWidth = ghaithLevel >= 5 ? 1.6 : 1.4
        ..strokeCap = StrokeCap.round;
      for (int i = 0; i < dropCount; i++) {
        final double phaseOffset = (i / dropCount) + ((i * 7) % 13) * 0.031;
        final double progress = (waterT + phaseOffset) % 1.0;
        final rx =
            size.width * (0.05 + ((i * 23) % 90) / 100.0) - progress * 10;
        final ry = -12.0 + progress * (size.height * 0.96 + 12.0);
        final double streak = ghaithLevel >= 5 ? 10.5 : 8.5;
        canvas.drawLine(
          Offset(rx, ry),
          Offset(rx - 2.6, ry + streak),
          rainPaint,
        );
      }
    }

    if (profile.riverTier >= 2) {
      final shimmerAlpha =
          (0.35 + 0.35 * math.sin(ambientT * math.pi * 2)).clamp(0.15, 0.8);
      final p = Paint()..color = Colors.white.withValues(alpha: shimmerAlpha);
      final rxBase = biomeIdx == 1 ? 0.56 : 0.50;
      for (int i = 0; i < 6; i++) {
        final sx = size.width * (rxBase + (i.isEven ? -0.025 : 0.025));
        final sy = size.height * (0.58 + i * 0.065);
        canvas.drawCircle(Offset(sx, sy), 1.8, p);
      }
    }

    if (isNight || profile.nightLanternsCount > 0) {
      final count = math.min(12, 3 + profile.nightLanternsCount);
      for (int i = 0; i < count; i++) {
        final phase = (ambientT * math.pi * 2) + i * 1.3;
        final fx = size.width * (0.10 + ((i * 19) % 80) / 100.0) +
            math.sin(phase) * 8;
        final fy = size.height * (0.25 + ((i * 29) % 60) / 100.0) +
            math.cos(phase) * 6;
        final alpha = (0.3 + 0.55 * (0.5 + 0.5 * math.sin(phase))).clamp(0.1, 0.9);
        canvas.drawCircle(
          Offset(fx, fy),
          2.0,
          Paint()..color = _goldLight.withValues(alpha: alpha),
        );
      }
    }

    if (profile.isWateredToday) {
      final alpha =
          (0.30 + 0.45 * math.sin(ambientT * math.pi * 2)).clamp(0.1, 0.85);
      final p = Paint()..color = _goldLight.withValues(alpha: alpha);
      for (int i = 0; i < 8; i++) {
        final sx = size.width * (0.10 + i * 0.11);
        final sy = size.height * (0.28 + ((i * 37) % 52) / 100.0) - ambientT * 8;
        canvas.drawCircle(Offset(sx, sy), 1.8, p);
      }
    }

    if (burstT > 0 && burstT < 1.0) {
      final center = switch (lastPlantedType) {
        GardenDhikrType.palm => Offset(
            size.width * (biomeIdx == 1 || biomeIdx == 2 ? 0.78 : 0.22),
            size.height * 0.58,
          ),
        GardenDhikrType.tree => Offset(
            size.width * (biomeIdx == 1 || biomeIdx == 2 ? 0.22 : 0.78),
            size.height * 0.58,
          ),
        GardenDhikrType.treasure => Offset(size.width * 0.68, size.height * 0.82),
        GardenDhikrType.ikhlas => Offset(
            size.width * (biomeIdx == 1 ? 0.36 : 0.50),
            size.height * 0.42,
          ),
        GardenDhikrType.salawat || null => Offset(
            size.width * 0.48,
            size.height * 0.78,
          ),
      };
      final radius = 14 + burstT * 52;
      final alpha = (1.0 - burstT).clamp(0.0, 1.0);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..color = _goldLight.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GardenAtmospherePainter oldDelegate) {
    return true;
  }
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

  const _RiverFlowPainter({
    required this.flowT,
    required this.riverTier,
    required this.isWaterfall,
    required this.isNight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (isWaterfall) {
      _paintWaterfall(canvas, size);
      return;
    }

    final clipPath = Path()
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

    canvas.save();
    canvas.clipPath(clipPath);

    final baseTint = isNight ? const Color(0xFFBAE6FD) : Colors.white;
    final ribbonPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < 9; i++) {
      final t = (flowT + i / 9.0) % 1.0;
      final fade = (t < 0.16
              ? t / 0.16
              : (t > 0.84 ? (1.0 - t) / 0.16 : 1.0))
          .clamp(0.0, 1.0);
      final centerBias = math.sin(t * math.pi * 2.2) * (size.width * 0.08);
      final laneOffset = ((i % 3) - 1) * size.width * (0.04 + t * 0.06);
      final cx = size.width * 0.50 + centerBias + laneOffset;
      final cy = size.height * (0.06 + t * 0.90);
      final halfSpan = size.width * (0.05 + t * 0.09);

      ribbonPaint
        ..color = baseTint.withValues(alpha: fade * (0.22 + riverTier * 0.05))
        ..strokeWidth = 1.1 + t * 1.4;

      final ripple = Path()
        ..moveTo(cx - halfSpan, cy)
        ..quadraticBezierTo(cx, cy + 3.0 * t, cx + halfSpan, cy);
      canvas.drawPath(ripple, ribbonPaint);
    }

    final sparklePaint = Paint();
    for (int i = 0; i < 10; i++) {
      final t = (flowT * 1.2 + i * 0.13) % 1.0;
      final fade = (1.0 - (t - 0.5).abs() * 2.0).clamp(0.0, 1.0);
      final sx = size.width * (0.38 + ((i * 19) % 24) / 100.0) +
          math.sin(t * math.pi * 2) * (size.width * 0.06);
      final sy = size.height * (0.10 + t * 0.85);
      sparklePaint.color = const Color(0xFFFDE68A).withValues(alpha: fade * 0.42);
      canvas.drawCircle(Offset(sx, sy), 1.3 + t * 0.9, sparklePaint);
    }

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
        oldDelegate.isNight != isNight;
  }
}
