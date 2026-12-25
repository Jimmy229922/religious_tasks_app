import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/core/widgets/islamic_card_generator_dialog.dart';
import 'package:religious_tasks_app/core/widgets/quran_text_formatter.dart';
import 'package:religious_tasks_app/features/quran/data/quran_data.dart';
import 'package:religious_tasks_app/features/quran/screens/quran_surah_reader_screen.dart';
import 'package:religious_tasks_app/features/quranic_duas/data/quranic_duas_data.dart';

class QuranicDuasScreen extends StatefulWidget {
  const QuranicDuasScreen({super.key});

  @override
  State<QuranicDuasScreen> createState() => _QuranicDuasScreenState();
}

class _QuranicDuasScreenState extends State<QuranicDuasScreen> {
  static const String _favoritesKey = 'quranic_duas_favorites_v1';
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  final PageController _pageController = PageController();
  String _selectedCategoryId = 'all';
  bool _favoritesOnly = false;
  int _currentIndex = 0;
  double _fontSize = 24.0;
  Set<String> _favoriteIds = {};

  static final Map<int, SurahInfo> _surahByNumber = {
    for (final s in QuranData.surahs) s.number: s,
  };

  List<QuranicDuaItem> get _filteredItems {
    return QuranicDuasData.items.where((item) {
      if (_favoritesOnly && !_favoriteIds.contains(item.id)) return false;
      return item.matchesCategory(_selectedCategoryId);
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _loadFavorites();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadFavorites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_favoritesKey) ?? const [];
      if (!mounted) return;
      setState(() {
        _favoriteIds = saved.toSet();
      });
    } catch (_) {}
  }

  Future<void> _toggleFavorite(String id) async {
    HapticFeedback.lightImpact();
    final updated = Set<String>.from(_favoriteIds);
    final added = !updated.contains(id);
    if (added) {
      updated.add(id);
    } else {
      updated.remove(id);
    }
    final nextLen = QuranicDuasData.items.where((item) {
      if (_favoritesOnly && !updated.contains(item.id)) return false;
      return item.matchesCategory(_selectedCategoryId);
    }).length;
    setState(() {
      _favoriteIds = updated;
      if (_currentIndex >= nextLen && nextLen > 0) {
        _currentIndex = nextLen - 1;
      } else if (nextLen == 0) {
        _currentIndex = 0;
      }
    });
    if (_pageController.hasClients && nextLen > 0) {
      _pageController.jumpToPage(_currentIndex);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_favoritesKey, updated.toList());
    } catch (_) {}
  }

  void _selectCategory(String categoryId) {
    if (_selectedCategoryId == categoryId && !_favoritesOnly) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedCategoryId = categoryId;
      _favoritesOnly = false;
      _currentIndex = 0;
    });
    if (_pageController.hasClients) {
      _pageController.jumpToPage(0);
    }
  }

  void _toggleFavoritesFilter() {
    HapticFeedback.selectionClick();
    setState(() {
      _favoritesOnly = !_favoritesOnly;
      _currentIndex = 0;
    });
    if (_pageController.hasClients) {
      _pageController.jumpToPage(0);
    }
  }

  void _cycleFontSize() {
    HapticFeedback.selectionClick();
    setState(() {
      _fontSize = _fontSize == 24.0
          ? 28.0
          : _fontSize == 28.0
              ? 20.0
              : 24.0;
    });
  }

  void _goToPage(int index, int total) {
    if (index < 0 || index >= total || !_pageController.hasClients) return;
    HapticFeedback.selectionClick();
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _copyDua(QuranicDuaItem item) {
    final text = '﴿${item.text}﴾\n[${item.verseRef}]';
    Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: context.primaryColor,
        duration: const Duration(seconds: 2),
        content: Text(
          'تم نسخ الدعاء الكريم بنجاح',
          style: GoogleFonts.cairo(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  void _shareCard(QuranicDuaItem item) {
    showDialog<void>(
      context: context,
      builder: (_) => IslamicCardGeneratorDialog(
        title: item.title,
        content: '﴿${item.text}﴾',
        subtitle: item.verseRef,
      ),
    );
  }

  void _openInMushaf(QuranicDuaItem item) {
    final surah = _surahByNumber[item.surahNumber];
    if (surah == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QuranSurahReaderScreen(
          surah: surah,
          initialPage: item.pageNumber,
          initialHighlightStartAyah: item.startAyah,
          initialHighlightEndAyah: item.endAyah,
        ),
      ),
    );
  }

  String _ar(int value) => QuranTextFormatter.toArabicDigits(value.toString());

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final items = _filteredItems;
    final safeIndex =
        items.isEmpty ? 0 : _currentIndex.clamp(0, items.length - 1);
    final accent = isDark ? _goldLight : context.primaryColor;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: context.appScaffoldBg,
        appBar: AppBar(
          title: Text(
            'أدعية من القرآن الكريم',
            style: GoogleFonts.cairo(
              fontWeight: FontWeight.bold,
              fontSize: 18,
              color: isDark ? _goldLight : Colors.white,
            ),
          ),
          centerTitle: true,
          backgroundColor: isDark ? context.appHeaderBg : context.primaryColor,
          foregroundColor: isDark ? _goldLight : Colors.white,
          elevation: 0,
          actions: [
            IconButton(
              icon: const Icon(Icons.format_size_rounded),
              tooltip: 'حجم الخط',
              onPressed: _cycleFontSize,
            ),
            IconButton(
              icon: Icon(
                _favoritesOnly
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: _favoritesOnly
                    ? const Color(0xFFF43F5E)
                    : (isDark ? _goldLight : Colors.white),
              ),
              tooltip: 'المفضلة',
              onPressed: _toggleFavoritesFilter,
            ),
          ],
        ),
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: context.appBgGradient,
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                _buildCategoryStrip(isDark),
                if (items.isNotEmpty)
                  _buildProgressBar(safeIndex, items.length, isDark, accent),
                Expanded(
                  child: items.isEmpty
                      ? _buildEmptyState(isDark)
                      : PageView.builder(
                          controller: _pageController,
                          physics: const BouncingScrollPhysics(),
                          itemCount: items.length,
                          onPageChanged: (index) {
                            if (_currentIndex != index) {
                              setState(() => _currentIndex = index);
                            }
                          },
                          itemBuilder: (context, index) {
                            final item = items[index];
                            return RepaintBoundary(
                              child: _buildDuaCard(item, isDark, accent),
                            );
                          },
                        ),
                ),
                if (items.isNotEmpty)
                  _buildNavigationBar(safeIndex, items.length, isDark, accent),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryStrip(bool isDark) {
    return SizedBox(
      height: 52,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: QuranicDuasData.categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = QuranicDuasData.categories[index];
          final selected = !_favoritesOnly && _selectedCategoryId == cat.id;
          return ChoiceChip(
            label: Text(
              cat.title,
              style: GoogleFonts.cairo(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: selected
                    ? (isDark ? const Color(0xFF0A1F18) : Colors.white)
                    : (isDark ? Colors.white70 : const Color(0xFF334155)),
              ),
            ),
            selected: selected,
            selectedColor: isDark ? _gold : context.primaryColor,
            backgroundColor: isDark ? const Color(0xFF10241E) : Colors.white,
            side: BorderSide(
              color: selected
                  ? (isDark ? _goldLight : context.primaryColor)
                  : _gold.withValues(alpha: isDark ? 0.30 : 0.25),
            ),
            showCheckmark: false,
            onSelected: (_) => _selectCategory(cat.id),
          );
        },
      ),
    );
  }

  Widget _buildProgressBar(
    int currentIndex,
    int total,
    bool isDark,
    Color accent,
  ) {
    final progress = (currentIndex + 1) / total;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 2, 18, 8),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                _favoritesOnly
                    ? 'المفضلة • ${_ar(currentIndex + 1)} من ${_ar(total)}'
                    : 'دعاء ${_ar(currentIndex + 1)} من ${_ar(total)}',
                style: GoogleFonts.cairo(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: accent,
                ),
              ),
              const Spacer(),
              Text(
                'اسحب للتقليب',
                style: GoogleFonts.cairo(
                  fontSize: 11,
                  color: isDark ? Colors.white54 : Colors.black45,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 4.5,
              backgroundColor: _gold.withValues(alpha: isDark ? 0.16 : 0.20),
              valueColor: AlwaysStoppedAnimation<Color>(
                isDark ? _gold : context.primaryColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDuaCard(QuranicDuaItem item, bool isDark, Color accent) {
    final isFav = _favoriteIds.contains(item.id);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: context.appCardGradient,
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: _gold.withValues(alpha: isDark ? 0.45 : 0.38),
            width: 1.3,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.08),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          children: [
            ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(22)),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: isDark ? 0.10 : 0.08),
                  border: Border(
                    bottom: BorderSide(
                      color: _gold.withValues(alpha: isDark ? 0.26 : 0.22),
                    ),
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      item.title,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.cairo(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDark ? _goldLight : context.primaryColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.black.withValues(alpha: 0.24)
                            : Colors.white.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _gold.withValues(alpha: 0.40),
                        ),
                      ),
                      child: Text(
                        item.verseRef,
                        style: GoogleFonts.cairo(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : const Color(0xFF334155),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 20,
                  ),
                  child: SelectableText(
                    '﴿${item.text}﴾',
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: _fontSize,
                      height: 2.15,
                      color: isDark ? Colors.white : const Color(0xFF0F2922),
                    ),
                  ),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: _gold.withValues(alpha: isDark ? 0.22 : 0.18),
                  ),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _cardAction(
                    icon: isFav
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    label: isFav ? 'محفوظ' : 'مفضلة',
                    color: isFav
                        ? const Color(0xFFF43F5E)
                        : (isDark ? Colors.white70 : const Color(0xFF334155)),
                    onTap: () => _toggleFavorite(item.id),
                  ),
                  _cardAction(
                    icon: Icons.copy_rounded,
                    label: 'نسخ',
                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                    onTap: () => _copyDua(item),
                  ),
                  _cardAction(
                    icon: Icons.image_rounded,
                    label: 'بطاقة',
                    color: accent,
                    onTap: () => _shareCard(item),
                  ),
                  _cardAction(
                    icon: Icons.menu_book_rounded,
                    label: 'المصحف',
                    color: accent,
                    onTap: () => _openInMushaf(item),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cardAction({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 21, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              style: GoogleFonts.cairo(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavigationBar(
    int currentIndex,
    int total,
    bool isDark,
    Color accent,
  ) {
    final canPrev = currentIndex > 0;
    final canNext = currentIndex < total - 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed:
                  canPrev ? () => _goToPage(currentIndex - 1, total) : null,
              style: OutlinedButton.styleFrom(
                foregroundColor: accent,
                padding: const EdgeInsets.symmetric(vertical: 11),
                side: BorderSide(
                  color: canPrev
                      ? _gold.withValues(alpha: 0.55)
                      : _gold.withValues(alpha: 0.18),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.chevron_right_rounded),
                  const SizedBox(width: 4),
                  Text(
                    'السابق',
                    style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              onPressed:
                  canNext ? () => _goToPage(currentIndex + 1, total) : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark ? _gold : context.primaryColor,
                foregroundColor:
                    isDark ? const Color(0xFF0A1F18) : Colors.white,
                disabledBackgroundColor:
                    isDark ? Colors.white12 : Colors.black12,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'التالي',
                    style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_left_rounded),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.favorite_border_rounded,
              size: 52,
              color: _gold.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 12),
            Text(
              'لا توجد أدعية في المفضلة بعد',
              style: GoogleFonts.cairo(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? _goldLight : context.primaryColor,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'اضغط على رمز القلب أسفل أي دعاء لحفظه والعودة إليه سريعاً.',
              textAlign: TextAlign.center,
              style: GoogleFonts.cairo(
                fontSize: 13,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
