import 'package:flutter/material.dart';
import 'package:speedsharemob/StreamScreen.dart';
import 'package:speedsharemob/services/browse_engine.dart';
import 'package:speedsharemob/theme/speedshare_theme.dart';
import 'package:speedsharemob/widgets/speedshare_components.dart';

/// Persistent audio mini player bar pinned above bottom tabs (mobile) or bottom of main pane (desktop).
class AudioMiniPlayerBar extends StatelessWidget {
  final BrowseEngine engine;
  final double horizontalPadding;

  const AudioMiniPlayerBar({
    super.key,
    required this.engine,
    this.horizontalPadding = 16,
  });

  @override
  Widget build(BuildContext context) {
    final item = engine.currentAudioItem;
    if (item == null) return const SizedBox.shrink();

    final c = context.ss;
    return Material(
      color: c.surface,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.line, width: 1)),
        ),
        padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: 10,
        ),
        child: Row(
          children: [
            const SsIconBox(
              icon: Icons.music_note_rounded,
              size: 38,
              iconSize: 19,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: InkWell(
                onTap: () => showNowPlayingSheet(context, engine),
                borderRadius: BorderRadius.circular(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                    Text(
                      'Streaming from ${engine.currentAudioSourceName} · ${SsFormatters.formatDuration(engine.audioPosition)} / ${SsFormatters.formatDuration(engine.audioDuration)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: c.muted),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            SsButton(
              label: engine.isAudioPlaying ? 'Pause' : 'Play',
              icon: engine.isAudioPlaying
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              variant: SsButtonVariant.primary,
              small: true,
              onPressed: engine.togglePlayPause,
            ),
            const SizedBox(width: 4),
            SsIconButton(
              icon: Icons.close_rounded,
              tooltip: 'Stop',
              onPressed: engine.stopAudio,
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the full "Now playing" sheet matching `player()` in the redesign.
Future<void> showNowPlayingSheet(
  BuildContext context,
  BrowseEngine engine,
) {
  return showSsSheet(
    context: context,
    maxWidth: 420,
    builder: (ctx) => _NowPlayingSheet(engine: engine),
  );
}

class _NowPlayingSheet extends StatelessWidget {
  final BrowseEngine engine;

  const _NowPlayingSheet({required this.engine});

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    return AnimatedBuilder(
      animation: engine,
      builder: (context, _) {
        final item = engine.currentAudioItem;
        if (item == null) {
          return const SizedBox.shrink();
        }
        final durMs = engine.audioDuration.inMilliseconds;
        final posMs = engine.audioPosition.inMilliseconds;
        final sliderVal =
            durMs > 0 ? posMs.clamp(0, durMs).toDouble() : 0.0;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Now playing',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                  SsIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                height: 120,
                decoration: BoxDecoration(
                  color: c.surface2,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  Icons.music_note_rounded,
                  size: 42,
                  color: c.accent,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                item.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Streaming from ${engine.currentAudioSourceName} · ${SsFormatters.formatBytes(item.size)}',
                style: TextStyle(fontSize: 13, color: c.muted),
              ),
              const SizedBox(height: 10),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 6,
                  activeTrackColor: c.accent,
                  inactiveTrackColor: c.surface2,
                  thumbColor: c.accent,
                  overlayShape: SliderComponentShape.noOverlay,
                ),
                child: Slider(
                  value: sliderVal,
                  max: durMs > 0 ? durMs.toDouble() : 1.0,
                  onChanged: durMs > 0
                      ? (v) => engine.seekAudio(Duration(milliseconds: v.toInt()))
                      : null,
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    SsFormatters.formatDuration(engine.audioPosition),
                    style: TextStyle(fontSize: 12, color: c.muted),
                  ),
                  Text(
                    SsFormatters.formatDuration(engine.audioDuration),
                    style: TextStyle(fontSize: 12, color: c.muted),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SsIconButton(
                    icon: Icons.skip_previous_rounded,
                    iconSize: 24,
                    size: 42,
                    tooltip: 'Previous',
                    onPressed: engine.playPreviousAudio,
                  ),
                  const SizedBox(width: 12),
                  SsButton(
                    label: engine.isAudioPlaying ? 'Pause' : 'Play',
                    icon: engine.isAudioPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    variant: SsButtonVariant.primary,
                    onPressed: engine.togglePlayPause,
                  ),
                  const SizedBox(width: 12),
                  SsIconButton(
                    icon: Icons.skip_next_rounded,
                    iconSize: 24,
                    size: 42,
                    tooltip: 'Next',
                    onPressed: engine.playNextAudio,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SsPillChip(
                    label: 'Loop',
                    selected: engine.isAudioLoop,
                    onTap: engine.toggleLoop,
                  ),
                  SsPillChip(
                    label: 'Shuffle',
                    selected: engine.isAudioShuffle,
                    onTap: engine.toggleShuffle,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    'Volume',
                    style: TextStyle(fontSize: 13, color: c.muted),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Slider(
                      value: engine.audioVolume,
                      activeColor: c.accent,
                      inactiveColor: c.surface2,
                      onChanged: engine.setVolume,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: SsButton(
                      label: 'Open in VLC',
                      onPressed: () {
                        final url = engine.currentAudioUrl;
                        if (url == null) return;
                        if (engine.isAudioPlaying) engine.togglePlayPause();
                        VideoStreamPlayerModal.openMediaInExternalPlayer(
                          context: context,
                          mediaItem: item,
                          mediaUrl: url,
                          isLocal: engine.currentAudioIsLocal,
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SsButton(
                      label: 'Stop',
                      variant: SsButtonVariant.primary,
                      onPressed: () {
                        engine.stopAudio();
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
