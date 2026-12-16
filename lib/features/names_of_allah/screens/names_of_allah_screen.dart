import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/widgets/islamic_card_generator_dialog.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import '../data/names_of_allah_data.dart';
import '../services/names_of_allah_audio_service.dart';

class NamesOfAllahScreen extends StatefulWidget {
  const NamesOfAllahScreen({super.key});

  @override
  State<NamesOfAllahScreen> createState() => _NamesOfAllahScreenState();
}

class _NamesOfAllahScreenState extends State<NamesOfAllahScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _gridScrollController = ScrollController();
  final NamesOfAllahAudioService _audioService =
      NamesOfAllahAudioService.instance;
  String _searchQuery = '';
  bool _autoScrollEnabled = true;
  double _lastGridViewportWidth = 360;
  DateTime? _lastUserManualScrollAt;

  @override
  void initState() {
    super.initState();
    _audioService.activeNameIdNotifier.addListener(_handleActiveNameChanged);
  }

  @override
  void dispose() {
    _audioService.activeNameIdNotifier.removeListener(_handleActiveNameChanged);
    _gridScrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _handleActiveNameChanged() {
    if (!mounted || !_autoScrollEnabled) return;
    if (_audioService.state.mode != NamesAudioMode.fullRecitation) return;
    if (_lastUserManualScrollAt != null &&
        DateTime.now().difference(_lastUserManualScrollAt!) <
            const Duration(seconds: 3)) {
      return;
    }
    _scrollToActiveName(_audioService.activeNameIdNotifier.value);
  }

  void _scrollToActiveName(int? activeId) {
    if (activeId == null || !_gridScrollController.hasClients) return;
    final list = _filteredNames;
    final idx = list.indexWhere((e) => e.id == activeId);
    if (idx < 0) return;
    final row = idx ~/ 2;
    final tileWidth = ((_lastGridViewportWidth - 32 - 12) / 2).clamp(100.0, 600.0);
    final tileHeight = tileWidth / 0.85;
    final rowStride = tileHeight + 12.0;
    final rowTop = 16.0 + row * rowStride;
    final viewport = _gridScrollController.position.viewportDimension;
    final targetOffset = (rowTop - (viewport - tileHeight) * 0.35).clamp(
      0.0,
      _gridScrollController.position.maxScrollExtent,
    );
    if ((targetOffset - _gridScrollController.offset).abs() > 24) {
      _gridScrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
  }

  String _formatDurationAr(Duration duration) {
    final totalSeconds = duration.inSeconds.clamp(0, 35999);
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return QuranTextFormatter.toArabicDigits('$minutes:$seconds');
  }

  List<NameOfAllah> get _filteredNames {
    if (_searchQuery.isEmpty) return NamesOfAllahData.names;
    return NamesOfAllahData.names.where((item) {
      return item.name.contains(_searchQuery) ||
          item.meaning.contains(_searchQuery) ||
          item.supplication.contains(_searchQuery);
    }).toList();
  }

  void _openCardGenerator(NameOfAllah name) {
    showDialog(
      context: context,
      builder: (_) => IslamicCardGeneratorDialog(
        title: "اسم الله الحسنى: ${name.name}",
        content: "${name.meaning}\n\n✨ الدعاء والتعبد:\n${name.supplication}",
        subtitle: "أسماء الله الحسنى - الاسم رقم ${name.id}",
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor:
            isDark ? const Color(0xFF0B131E) : const Color(0xFFF8FAFC),
        appBar: AppBar(
          title: Text(
            "أسماء الله الحسنى الـ 99",
            style: GoogleFonts.arefRuqaa(
              fontWeight: FontWeight.bold,
              fontSize: 22,
            ),
          ),
          centerTitle: true,
          elevation: 0,
          backgroundColor: Colors.transparent,
        ),
        body: Column(
          children: [
            // Search Bar
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: TextField(
                controller: _searchController,
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val.trim();
                  });
                },
                decoration: InputDecoration(
                  hintText: "ابحث عن اسم، معنى، أو دعاء...",
                  prefixIcon: const Icon(Icons.search_rounded, color: Colors.teal),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                            });
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: Colors.teal.withValues(alpha: 0.3)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: Colors.teal.withValues(alpha: 0.2)),
                  ),
                ),
              ),
            ),

            // Header count
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              child: _buildAudioStudioCard(isDark),
            ),

            const SizedBox(height: 8),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Row(
                children: [
                  const Icon(Icons.stars_rounded, color: Colors.amber, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    "عدد الأسماء المعروضة (${_filteredNames.length})",
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white70 : Colors.grey[800],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 8),

            // Names Grid View
            Expanded(
              child: _filteredNames.isEmpty
                  ? Center(
                      child: Text(
                        "لم نجد أي اسم مطابق للبحث",
                        style: GoogleFonts.cairo(color: Colors.grey),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        _lastGridViewportWidth = constraints.maxWidth;
                        return NotificationListener<UserScrollNotification>(
                          onNotification: (notification) {
                            if (notification.direction != ScrollDirection.idle) {
                              _lastUserManualScrollAt = DateTime.now();
                            }
                            return false;
                          },
                          child: GridView.builder(
                            controller: _gridScrollController,
                            padding: const EdgeInsets.all(16),
                            physics: const BouncingScrollPhysics(),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              childAspectRatio: 0.85,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                            ),
                            itemCount: _filteredNames.length,
                            itemBuilder: (context, index) {
                              final item = _filteredNames[index];
                              return ValueListenableBuilder<int?>(
                                valueListenable:
                                    _audioService.activeNameIdNotifier,
                                builder: (context, activeId, _) {
                                  final isHighlighted = activeId == item.id;
                                  return Card(
                                    elevation: isHighlighted ? 6 : 2,
                                    shadowColor: isHighlighted
                                        ? Colors.amber.withValues(alpha: 0.38)
                                        : null,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                      side: BorderSide(
                                        color: isHighlighted
                                            ? Colors.amber
                                            : (isDark
                                                ? Colors.white12
                                                : Colors.teal
                                                    .withValues(alpha: 0.2)),
                                        width: isHighlighted ? 2.0 : 1.0,
                                      ),
                                    ),
                                    color: isHighlighted
                                        ? (isDark
                                            ? const Color(0xFF272318)
                                            : const Color(0xFFFFFBEB))
                                        : (isDark
                                            ? const Color(0xFF1E293B)
                                            : Colors.white),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(18),
                                      onTap: () => _showNameDetailsDialog(
                                        context,
                                        item,
                                        isDark,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(12.0),
                                        child: Column(
                                          children: [
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 8,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: isHighlighted
                                                        ? Colors.amber
                                                        : Colors.amber
                                                            .withValues(
                                                                alpha: 0.2),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            10),
                                                  ),
                                                  child: Text(
                                                    "#${QuranTextFormatter.toArabicDigits(item.id.toString())}",
                                                    style:
                                                        GoogleFonts.ibmPlexMono(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: isHighlighted
                                                          ? const Color(
                                                              0xFF1E1B0C)
                                                          : Colors
                                                              .amber.shade800,
                                                    ),
                                                  ),
                                                ),
                                                _buildCardSpeakerButton(
                                                  item,
                                                  isHighlighted,
                                                  isDark,
                                                ),
                                              ],
                                            ),
                                            const Spacer(),
                                            Text(
                                              item.name,
                                              textAlign: TextAlign.center,
                                              style: GoogleFonts.arefRuqaa(
                                                fontSize: 22,
                                                fontWeight: FontWeight.bold,
                                                color: isDark
                                                    ? Colors.amberAccent
                                                    : Colors.teal.shade900,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              item.meaning,
                                              textAlign: TextAlign.center,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: isDark
                                                    ? Colors.white60
                                                    : Colors.grey[700],
                                              ),
                                            ),
                                            const Spacer(),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _showNameDetailsDialog(BuildContext context, NameOfAllah name, bool isDark) {
    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          backgroundColor: isDark ? const Color(0xFF18181B) : Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    "الاسم رقم ${name.id}",
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, color: Colors.amber),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  name.name,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.arefRuqaa(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.amberAccent : Colors.teal.shade900,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white10 : Colors.teal.shade50,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.info_outline, size: 18, color: Colors.teal),
                          const SizedBox(width: 6),
                          Text(
                            "المعنى والبيان:",
                            style: GoogleFonts.cairo(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Colors.teal,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        name.meaning,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          color: isDark ? Colors.white70 : Colors.grey[800],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(Icons.volunteer_activism_rounded,
                              size: 18, color: Colors.amber),
                          const SizedBox(width: 6),
                          Text(
                            "الدعاء والتعبد باسمه:",
                            style: GoogleFonts.cairo(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Colors.amber.shade800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        name.supplication,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          height: 1.4,
                          color: isDark ? Colors.amberAccent : Colors.teal.shade900,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                ValueListenableBuilder<NamesAudioState>(
                  valueListenable: _audioService.stateNotifier,
                  builder: (context, audioState, _) {
                    final isThisSingle =
                        audioState.mode == NamesAudioMode.singleName &&
                            audioState.activeNameId == name.id;
                    final isLoadingThis =
                        isThisSingle && audioState.status == NamesAudioStatus.loading;
                    final isPlayingThis =
                        isThisSingle && audioState.status == NamesAudioStatus.playing;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () => _audioService.playSingleName(name),
                                icon: isLoadingThis
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Icon(
                                        isPlayingThis
                                            ? Icons.pause_rounded
                                            : Icons.volume_up_rounded,
                                        color: Colors.white,
                                      ),
                                label: Text(
                                  isLoadingThis
                                      ? "جاري التحميل..."
                                      : (isPlayingThis
                                          ? "إيقاف مؤقت"
                                          : "استماع لنطق الاسم"),
                                  style: GoogleFonts.cairo(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.amber.shade700,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  _openCardGenerator(name);
                                },
                                icon: const Icon(
                                  Icons.share_rounded,
                                  color: Colors.white,
                                ),
                                label: Text(
                                  "بطاقة ومشاركة",
                                  style: GoogleFonts.cairo(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.teal,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _audioService.playFullRecitation(
                              startFromNameId: name.id,
                            );
                          },
                          icon: const Icon(Icons.playlist_play_rounded, size: 20),
                          label: Text(
                            "بدء التلاوة الكاملة من هذا الاسم",
                            style: GoogleFonts.cairo(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor:
                                isDark ? Colors.amberAccent : Colors.teal.shade800,
                            side: BorderSide(
                              color: Colors.amber.withValues(alpha: 0.55),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCardSpeakerButton(
    NameOfAllah item,
    bool isHighlighted,
    bool isDark,
  ) {
    Widget iconChild(NamesAudioState? state) {
      final isThisSingle = state != null &&
          state.mode == NamesAudioMode.singleName &&
          state.activeNameId == item.id;
      final isLoading =
          isThisSingle && state.status == NamesAudioStatus.loading;
      final isPlayingSingle =
          isThisSingle && state.status == NamesAudioStatus.playing;
      final isFullHighlighted = isHighlighted &&
          state != null &&
          state.mode == NamesAudioMode.fullRecitation &&
          state.status == NamesAudioStatus.playing;

      if (isLoading) {
        return const SizedBox(
          width: 15,
          height: 15,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Colors.amber,
          ),
        );
      }
      return Icon(
        isPlayingSingle
            ? Icons.pause_rounded
            : (isFullHighlighted
                ? Icons.graphic_eq_rounded
                : Icons.volume_up_rounded),
        size: 17,
        color: isHighlighted
            ? (isDark ? Colors.amberAccent : Colors.amber.shade900)
            : (isDark ? Colors.tealAccent.shade200 : Colors.teal.shade700),
      );
    }

    return Material(
      color: isHighlighted
          ? Colors.amber.withValues(alpha: 0.22)
          : (isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.teal.withValues(alpha: 0.08)),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => _audioService.playSingleName(item),
        child: SizedBox(
          width: 32,
          height: 32,
          child: Center(
            child: isHighlighted
                ? ValueListenableBuilder<NamesAudioState>(
                    valueListenable: _audioService.stateNotifier,
                    builder: (context, state, _) => iconChild(state),
                  )
                : iconChild(null),
          ),
        ),
      ),
    );
  }

  Widget _buildAudioStudioCard(bool isDark) {
    return ValueListenableBuilder<NamesAudioState>(
      valueListenable: _audioService.stateNotifier,
      builder: (context, state, _) {
        if (!state.isActive) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? const [Color(0xFF132235), Color(0xFF0F1B2A)]
                    : const [Color(0xFFF0FDFA), Colors.white],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: Colors.amber.withValues(alpha: isDark ? 0.35 : 0.45),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.graphic_eq_rounded,
                    color: Colors.amber,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "التلاوة الصوتية لأسماء الله الحسنى",
                        style: GoogleFonts.cairo(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.teal.shade900,
                        ),
                      ),
                      Text(
                        "تلاوة كاملة مع تتبع تلقائي • أو اضغط 🔊 على أي اسم",
                        style: GoogleFonts.cairo(
                          fontSize: 10.5,
                          color: isDark ? Colors.white60 : Colors.grey[700],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: () => _audioService.playFullRecitation(),
                  icon: const Icon(Icons.play_arrow_rounded, size: 19),
                  label: Text(
                    "تشغيل الكل",
                    style: GoogleFonts.cairo(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        final activeName =
            NamesOfAllahData.byId(state.activeNameId ?? 1);
        final isFullMode = state.mode == NamesAudioMode.fullRecitation;

        return Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? const [Color(0xFF172536), Color(0xFF0E1B2B)]
                  : const [Color(0xFFFFFBEB), Colors.white],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Colors.amber.withValues(alpha: 0.65),
              width: 1.3,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.amber.withValues(alpha: isDark ? 0.12 : 0.16),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      "#${QuranTextFormatter.toArabicDigits(activeName.id.toString())}",
                      style: GoogleFonts.ibmPlexMono(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.amberAccent : Colors.amber.shade900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          activeName.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.arefRuqaa(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? Colors.amberAccent
                                : Colors.teal.shade900,
                          ),
                        ),
                        Text(
                          isFullMode
                              ? "التلاوة الكاملة المتزامنة"
                              : "نطق الاسم منفرداً",
                          style: GoogleFonts.cairo(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white60 : Colors.grey[700],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isFullMode)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        setState(() {
                          _autoScrollEnabled = !_autoScrollEnabled;
                        });
                        if (_autoScrollEnabled) {
                          _lastUserManualScrollAt = null;
                          _scrollToActiveName(
                            _audioService.activeNameIdNotifier.value,
                          );
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _autoScrollEnabled
                              ? Colors.teal.withValues(alpha: 0.2)
                              : Colors.grey.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _autoScrollEnabled
                                ? Colors.teal
                                : Colors.grey.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.my_location_rounded,
                              size: 13,
                              color: _autoScrollEnabled
                                  ? (isDark
                                      ? Colors.tealAccent
                                      : Colors.teal.shade800)
                                  : Colors.grey,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              "تتبع تلقائي",
                              style: GoogleFonts.cairo(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: _autoScrollEnabled
                                    ? (isDark
                                        ? Colors.tealAccent
                                        : Colors.teal.shade800)
                                    : Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    TextButton.icon(
                      onPressed: () => _audioService.playFullRecitation(
                        startFromNameId: activeName.id,
                      ),
                      icon: const Icon(Icons.playlist_play_rounded, size: 16),
                      label: Text(
                        "تشغيل من هنا للكل",
                        style: GoogleFonts.cairo(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.teal,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 30),
                      ),
                    ),
                  IconButton(
                    tooltip: "تكرار",
                    onPressed: _audioService.toggleRepeat,
                    icon: Icon(
                      Icons.repeat_rounded,
                      size: 19,
                      color: state.repeatEnabled
                          ? Colors.amber
                          : (isDark ? Colors.white54 : Colors.grey[600]),
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                  IconButton(
                    tooltip: "إيقاف",
                    onPressed: _audioService.stop,
                    icon: Icon(
                      Icons.close_rounded,
                      size: 19,
                      color: isDark ? Colors.white60 : Colors.grey[700],
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                ],
              ),
              if (state.status == NamesAudioStatus.error) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        state.errorMessage ?? "تعذّر تشغيل الصوت",
                        style: GoogleFonts.cairo(
                          fontSize: 11,
                          color: Colors.redAccent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _audioService.retry,
                      child: Text(
                        "إعادة المحاولة",
                        style: GoogleFonts.cairo(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                if (isFullMode)
                  ValueListenableBuilder<({Duration position, Duration duration})>(
                    valueListenable: _audioService.progressNotifier,
                    builder: (context, progress, _) {
                      final totalMs = progress.duration.inMilliseconds;
                      final posMs = progress.position.inMilliseconds;
                      final sliderMax = totalMs > 0 ? totalMs.toDouble() : 1.0;
                      final sliderVal = totalMs > 0
                          ? posMs.clamp(0, totalMs).toDouble()
                          : 0.0;
                      return Column(
                        children: [
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                              overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 12,
                              ),
                            ),
                            child: Slider(
                              value: sliderVal,
                              min: 0.0,
                              max: sliderMax,
                              activeColor: Colors.amber,
                              inactiveColor:
                                  Colors.amber.withValues(alpha: 0.22),
                              onChanged: totalMs > 0
                                  ? (v) => _audioService.seekTo(
                                        Duration(milliseconds: v.round()),
                                      )
                                  : null,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _formatDurationAr(progress.position),
                                  style: GoogleFonts.cairo(
                                    fontSize: 10,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.grey[700],
                                  ),
                                ),
                                Text(
                                  _formatDurationAr(progress.duration),
                                  style: GoogleFonts.cairo(
                                    fontSize: 10,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.grey[700],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: "الاسم السابق",
                      onPressed: _audioService.jumpToPreviousName,
                      icon: const Icon(Icons.skip_next_rounded, size: 24),
                      color: isDark ? Colors.white70 : Colors.teal.shade800,
                    ),
                    const SizedBox(width: 12),
                    Material(
                      color: Colors.teal,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _audioService.togglePlayPause,
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: Center(
                            child: state.status == NamesAudioStatus.loading
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(
                                    state.status == NamesAudioStatus.playing
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton(
                      tooltip: "الاسم التالي",
                      onPressed: _audioService.jumpToNextName,
                      icon: const Icon(Icons.skip_previous_rounded, size: 24),
                      color: isDark ? Colors.white70 : Colors.teal.shade800,
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
