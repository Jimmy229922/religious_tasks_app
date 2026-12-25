import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:religious_tasks_app/core/theme/theme_provider.dart';
import 'package:religious_tasks_app/shared/services/notifications/salawat_audio_service.dart';

Future<void> showSalawatVoicePickerSheet(
  BuildContext context, {
  required String currentVoiceId,
  required Future<void> Function(String voiceId, String? filePath) onSelected,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _SalawatVoicePickerSheet(
      currentVoiceId: currentVoiceId,
      onSelected: onSelected,
    ),
  );
}

class _SalawatVoicePickerSheet extends StatefulWidget {
  final String currentVoiceId;
  final Future<void> Function(String voiceId, String? filePath) onSelected;

  const _SalawatVoicePickerSheet({
    required this.currentVoiceId,
    required this.onSelected,
  });

  @override
  State<_SalawatVoicePickerSheet> createState() =>
      _SalawatVoicePickerSheetState();
}

class _SalawatVoicePickerSheetState extends State<_SalawatVoicePickerSheet> {
  static const Color _gold = Color(0xFFD4AF37);
  static const Color _goldLight = Color(0xFFFDE68A);

  late String _selectedId;
  String? _previewingId;

  @override
  void initState() {
    super.initState();
    _selectedId = widget.currentVoiceId;
    unawaited(SalawatAudioService.instance.refreshDownloadedIds());
    unawaited(SalawatAudioService.instance.refreshCatalog(force: true));
  }

  @override
  void dispose() {
    unawaited(SalawatAudioService.instance.stopPreview());
    super.dispose();
  }

  Future<void> _selectVoice(SalawatVoice voice) async {
    final service = SalawatAudioService.instance;
    String? filePath;
    if (voice.isDownloadable) {
      filePath = await service.resolveLocalFilePath(voice.id);
      if (filePath == null) {
        filePath = await service.ensureVoiceDownloaded(voice);
        if (filePath == null) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(
                'تعذر تحميل الصوت، تحقق من الاتصال بالإنترنت.',
                style: GoogleFonts.cairo(),
              ),
            ),
          );
          return;
        }
      }
    }
    await widget.onSelected(voice.id, filePath);
    if (!mounted) return;
    setState(() => _selectedId = voice.id);
  }

  Future<void> _togglePreview(SalawatVoice voice) async {
    final service = SalawatAudioService.instance;
    if (_previewingId == voice.id) {
      await service.stopPreview();
      if (mounted) setState(() => _previewingId = null);
      return;
    }
    String? filePath;
    if (voice.isDownloadable) {
      filePath = await service.resolveLocalFilePath(voice.id);
      if (filePath == null) {
        filePath = await service.ensureVoiceDownloaded(voice);
        if (filePath == null) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(
                'تعذر تحميل الصوت للمعاينة الآن.',
                style: GoogleFonts.cairo(),
              ),
            ),
          );
          return;
        }
      }
    }
    await service.previewVoice(voice.id, filePath: filePath);
    if (mounted) setState(() => _previewingId = voice.id);
  }

  Future<void> _deleteLocal(SalawatVoice voice) async {
    final service = SalawatAudioService.instance;
    if (_previewingId == voice.id) {
      await service.stopPreview();
      if (mounted) setState(() => _previewingId = null);
    }
    await service.deleteLocalVoice(voice.id);
    if (_selectedId == voice.id) {
      await widget.onSelected('default', null);
      if (mounted) setState(() => _selectedId = 'default');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.primaryColor;
    final service = SalawatAudioService.instance;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.78,
        ),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0E1B18) : const Color(0xFFFFFDF8),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          boxShadow: [
            BoxShadow(
              color: _gold.withValues(alpha: isDark ? 0.50 : 0.45),
              offset: const Offset(0, -1.4),
              blurRadius: 0,
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _gold.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _gold.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Icon(
                        Icons.music_note_rounded,
                        size: 20,
                        color: isDark ? _goldLight : accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'أصوات الصلاة على النبي ﷺ',
                            style: GoogleFonts.cairo(
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            'الصوت الافتراضي مدمج، وأي صوت إضافي يُحمَّل عند الطلب فقط',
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
                    ValueListenableBuilder<bool>(
                      valueListenable: service.isLoadingCatalogNotifier,
                      builder: (_, loading, __) {
                        if (loading) {
                          return const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          );
                        }
                        return IconButton(
                          icon: const Icon(Icons.refresh_rounded, size: 20),
                          onPressed: () => service.refreshCatalog(force: true),
                        );
                      },
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                color: isDark ? Colors.white10 : Colors.black12,
              ),
              Flexible(
                child: ValueListenableBuilder<List<SalawatVoice>>(
                  valueListenable: service.voicesNotifier,
                  builder: (_, voices, __) {
                    return ValueListenableBuilder<Set<String>>(
                      valueListenable: service.downloadedIdsNotifier,
                      builder: (_, downloadedIds, __) {
                        return ValueListenableBuilder<Map<String, double>>(
                          valueListenable: service.progressNotifier,
                          builder: (_, progressMap, __) {
                            return ListView.separated(
                              shrinkWrap: true,
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                              itemCount: voices.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (ctx, idx) {
                                final v = voices[idx];
                                final isSelected = _selectedId == v.id;
                                final isReady = !v.isDownloadable ||
                                    downloadedIds.contains(v.id);
                                final progress = progressMap[v.id];
                                final isDownloading = progress != null;
                                final isPreviewing = _previewingId == v.id;

                                return Container(
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? (isDark
                                            ? const Color(0xFF14362C)
                                            : accent.withValues(alpha: 0.08))
                                        : (isDark
                                            ? Colors.white.withValues(alpha: 0.04)
                                            : Colors.white),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: isSelected
                                          ? _gold
                                          : (isDark
                                              ? Colors.white10
                                              : Colors.grey.shade200),
                                      width: isSelected ? 1.3 : 1,
                                    ),
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTap: isDownloading
                                        ? null
                                        : () => _selectVoice(v),
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        10,
                                        12,
                                        10,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Row(
                                            children: [
                                              Icon(
                                                isSelected
                                                    ? Icons.check_circle_rounded
                                                    : (isReady
                                                        ? Icons
                                                            .radio_button_unchecked_rounded
                                                        : Icons
                                                            .cloud_download_outlined),
                                                size: 22,
                                                color: isSelected
                                                    ? (isDark
                                                        ? _goldLight
                                                        : accent)
                                                    : (isDark
                                                        ? Colors.white54
                                                        : Colors.grey.shade500),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Flexible(
                                                          child: Text(
                                                            v.title,
                                                            maxLines: 1,
                                                            overflow: TextOverflow
                                                                .ellipsis,
                                                            style:
                                                                GoogleFonts.cairo(
                                                              fontSize: 13.5,
                                                              fontWeight:
                                                                  FontWeight.bold,
                                                              color: isDark
                                                                  ? Colors.white
                                                                  : const Color(
                                                                      0xFF0F172A,
                                                                    ),
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(width: 6),
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 7,
                                                            vertical: 1,
                                                          ),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: _gold
                                                                .withValues(
                                                              alpha: isDark
                                                                  ? 0.16
                                                                  : 0.14,
                                                            ),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                              999,
                                                            ),
                                                          ),
                                                          child: Text(
                                                            v.sizeLabel,
                                                            style: GoogleFonts
                                                                .cairo(
                                                              fontSize: 9.8,
                                                              fontWeight:
                                                                  FontWeight.bold,
                                                              color: isDark
                                                                  ? _goldLight
                                                                  : const Color(
                                                                      0xFF92400E,
                                                                    ),
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    if (v.description.isNotEmpty)
                                                      Text(
                                                        v.description,
                                                        maxLines: 2,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style:
                                                            GoogleFonts.cairo(
                                                          fontSize: 10.8,
                                                          color: isDark
                                                              ? Colors.white60
                                                              : Colors
                                                                  .grey.shade600,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              IconButton(
                                                tooltip: isPreviewing
                                                    ? 'إيقاف'
                                                    : 'معاينة',
                                                onPressed: isDownloading
                                                    ? null
                                                    : () => _togglePreview(v),
                                                icon: Icon(
                                                  isPreviewing
                                                      ? Icons.stop_circle_rounded
                                                      : Icons
                                                          .play_circle_fill_rounded,
                                                  size: 28,
                                                  color: isPreviewing
                                                      ? Colors.redAccent
                                                      : (isDark
                                                          ? _goldLight
                                                          : accent),
                                                ),
                                              ),
                                              if (v.isDownloadable && isReady)
                                                IconButton(
                                                  tooltip: 'حذف من الجهاز',
                                                  onPressed: () => _deleteLocal(v),
                                                  icon: Icon(
                                                    Icons.delete_outline_rounded,
                                                    size: 20,
                                                    color: isDark
                                                        ? Colors.white54
                                                        : Colors.grey.shade600,
                                                  ),
                                                ),
                                            ],
                                          ),
                                          if (isDownloading) ...[
                                            const SizedBox(height: 8),
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              child: LinearProgressIndicator(
                                                value: progress,
                                                minHeight: 4.5,
                                                backgroundColor: isDark
                                                    ? Colors.white12
                                                    : Colors.grey.shade200,
                                                color: _gold,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
