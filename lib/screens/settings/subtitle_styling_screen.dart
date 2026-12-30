import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../i18n/strings.g.dart';
import '../../services/settings_service.dart';
import '../../utils/dialogs.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import '../../widgets/subtitle_preview.dart';
import '../../theme/mono_tokens.dart';
import 'settings_utils.dart';

class SubtitleStylingScreen extends StatelessWidget {
  const SubtitleStylingScreen({super.key});

  String _assOverrideLabel(SubAssOverride value) {
    return switch (value) {
      SubAssOverride.no => t.subtitlingStyling.assOverrideNo,
      SubAssOverride.yes => t.subtitlingStyling.assOverrideYes,
      SubAssOverride.scale => t.subtitlingStyling.assOverrideScale,
      SubAssOverride.force => t.subtitlingStyling.assOverrideForce,
      SubAssOverride.strip => t.subtitlingStyling.assOverrideStrip,
    };
  }

  String _formatPosition(int value) {
    if (value == 0) return t.subtitlingStyling.positionTop;
    if (value == 100) return t.subtitlingStyling.positionBottom;
    return '$value%';
  }

  String _renderResolutionLabel(SubtitleRenderResolution value) {
    return switch (value) {
      SubtitleRenderResolution.screen => t.subtitlingStyling.renderResolutionScreen,
      SubtitleRenderResolution.video => t.subtitlingStyling.renderResolutionVideo,
      SubtitleRenderResolution.threeQuarter => '¾',
      SubtitleRenderResolution.half => '½',
      SubtitleRenderResolution.third => '⅓',
      SubtitleRenderResolution.quarter => '¼',
    };
  }

  Future<void> _reset(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context,
      title: t.subtitlingStyling.reset,
      message: t.subtitlingStyling.resetConfirm,
      confirmText: t.common.reset,
      isDestructive: true,
    );
    if (!confirmed) return;
    await SettingsService.instance.resetSubtitleStyle();
    if (context.mounted) showSuccessSnackBar(context, t.subtitlingStyling.resetDone);
  }

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: Text(t.screens.subtitleStyling),
      // UI-21: a sample line in the saved style, above the rows while they scroll.
      pinnedHeader: const _PreviewHeader(),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Text(
            t.subtitlingStyling.previewNote,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tokens(context).textMuted),
          ),
        ),
        SettingsGroup(
          title: t.subtitlingStyling.text,
          children: [
            SettingSelectionTile<SubAssOverride, SubAssOverride>(
              pref: SettingsService.subAssOverride,
              icon: Symbols.subtitles_rounded,
              title: t.subtitlingStyling.assOverride,
              subtitleBuilder: _assOverrideLabel,
              options: SubAssOverride.values.map((v) => DialogOption(value: v, title: _assOverrideLabel(v))).toList(),
              decode: (v) => v,
              encode: (v) => v,
            ),
            // Android libass overlay: full or a fractional render scale (perf knob for
            // render-bound low-end TVs; heavy/animated signs raster faster at < 1).
            if (Platform.isAndroid)
              SettingSelectionTile<SubtitleRenderResolution, SubtitleRenderResolution>(
                pref: SettingsService.subtitleRenderResolution,
                icon: Symbols.aspect_ratio_rounded,
                title: t.subtitlingStyling.renderResolution,
                subtitleBuilder: _renderResolutionLabel,
                options: const [
                  SubtitleRenderResolution.screen,
                  SubtitleRenderResolution.threeQuarter,
                  SubtitleRenderResolution.half,
                  SubtitleRenderResolution.third,
                  SubtitleRenderResolution.quarter,
                ].map((v) => DialogOption(value: v, title: _renderResolutionLabel(v))).toList(),
                decode: (v) => v,
                encode: (v) => v,
              ),
            SettingNumberTile(
              pref: SettingsService.subtitleFontSize,
              icon: Symbols.format_size_rounded,
              title: t.subtitlingStyling.fontSize,
              subtitleBuilder: (v) => '$v',
              labelText: t.subtitlingStyling.fontSize,
              suffixText: '',
              min: 10,
              max: SubtitlePreview.largestSize,
            ),
            SettingColorTile(
              pref: SettingsService.subtitleTextColor,
              icon: Symbols.format_color_text_rounded,
              title: t.subtitlingStyling.textColor,
            ),
            SettingNumberTile(
              pref: SettingsService.subtitlePosition,
              icon: Symbols.vertical_align_bottom_rounded,
              title: t.subtitlingStyling.position,
              subtitleBuilder: _formatPosition,
              labelText: t.subtitlingStyling.position,
              suffixText: '%',
              min: 0,
              max: 100,
            ),
            SettingSwitchTile(
              pref: SettingsService.subtitleBold,
              icon: Symbols.format_bold_rounded,
              title: t.subtitlingStyling.bold,
            ),
            SettingSwitchTile(
              pref: SettingsService.subtitleItalic,
              icon: Symbols.format_italic_rounded,
              title: t.subtitlingStyling.italic,
            ),
          ],
        ),

        SettingsGroup(
          title: t.subtitlingStyling.border,
          children: [
            SettingNumberTile(
              pref: SettingsService.subtitleBorderSize,
              icon: Symbols.border_style_rounded,
              title: t.subtitlingStyling.borderSize,
              subtitleBuilder: (v) => '$v',
              labelText: t.subtitlingStyling.borderSize,
              suffixText: '',
              min: 0,
              max: SubtitlePreview.largestOutline,
            ),
            SettingColorTile(
              pref: SettingsService.subtitleBorderColor,
              icon: Symbols.border_color_rounded,
              title: t.subtitlingStyling.borderColor,
            ),
          ],
        ),

        SettingsGroup(
          title: t.subtitlingStyling.background,
          children: [
            SettingNumberTile(
              pref: SettingsService.subtitleBackgroundOpacity,
              icon: Symbols.opacity_rounded,
              title: t.subtitlingStyling.backgroundOpacity,
              subtitleBuilder: (v) => '$v%',
              labelText: t.subtitlingStyling.backgroundOpacity,
              suffixText: '%',
              min: 0,
              max: 100,
            ),
            SettingColorTile(
              pref: SettingsService.subtitleBackgroundColor,
              icon: Symbols.format_color_fill_rounded,
              title: t.subtitlingStyling.backgroundColor,
            ),
          ],
        ),
        SettingsGroup(
          children: [
            SettingNavigationTile(
              icon: Symbols.restart_alt_rounded,
              title: t.subtitlingStyling.reset,
              onTap: () => unawaited(_reset(context)),
            ),
          ],
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

/// The pinned strip with the [SubtitlePreview], a fifth of the screen high.
class _PreviewHeader extends StatelessWidget {
  const _PreviewHeader();

  @override
  Widget build(BuildContext context) =>
      SliverPersistentHeader(pinned: true, delegate: _PreviewDelegate(MediaQuery.sizeOf(context).height * 0.2));
}

class _PreviewDelegate extends SliverPersistentHeaderDelegate {
  /// Room above and below the strip, so rows pass under it cleanly.
  static const _margin = EdgeInsets.symmetric(horizontal: 16, vertical: 8);

  final double stripHeight;

  const _PreviewDelegate(this.stripHeight);

  @override
  double get minExtent => stripHeight + _margin.vertical;

  @override
  double get maxExtent => minExtent;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final svc = SettingsService.instance;
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Padding(
        padding: _margin,
        // Redrawn as soon as any of these is saved.
        child: ListenableBuilder(
          listenable: Listenable.merge([
            svc.listenable(SettingsService.subtitleFontSize),
            svc.listenable(SettingsService.subtitleTextColor),
            svc.listenable(SettingsService.subtitleBold),
            svc.listenable(SettingsService.subtitleItalic),
            svc.listenable(SettingsService.subtitleBorderSize),
            svc.listenable(SettingsService.subtitleBorderColor),
            svc.listenable(SettingsService.subtitleBackgroundColor),
            svc.listenable(SettingsService.subtitleBackgroundOpacity),
            svc.listenable(SettingsService.subtitlePosition),
          ]),
          builder: (context, _) => SubtitlePreview(
            fontSize: svc.read(SettingsService.subtitleFontSize),
            textColor: svc.read(SettingsService.subtitleTextColor),
            bold: svc.read(SettingsService.subtitleBold),
            italic: svc.read(SettingsService.subtitleItalic),
            borderSize: svc.read(SettingsService.subtitleBorderSize),
            borderColor: svc.read(SettingsService.subtitleBorderColor),
            backgroundColor: svc.read(SettingsService.subtitleBackgroundColor),
            backgroundOpacity: svc.read(SettingsService.subtitleBackgroundOpacity),
            position: svc.read(SettingsService.subtitlePosition),
            mpv: !(Platform.isAndroid && svc.read(SettingsService.useExoPlayer)),
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_PreviewDelegate oldDelegate) => oldDelegate.stripHeight != stripHeight;
}
