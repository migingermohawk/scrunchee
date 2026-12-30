import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../screens/settings/settings_utils.dart';
import '../services/settings_service.dart';
import 'app_icon.dart';
import 'clickable_cursor.dart';
import 'settings_section.dart';

/// Reactive setting tiles bound to a [Pref] via [SettingsService.listenable].
/// Eliminates the field-mirror + setState + manual reload pattern that used to
/// surround every settings row.

class _TileBase {
  static SettingsService get _svc => SettingsService.instance;
}

/// SwitchListTile bound to a [Pref<bool>].
class SettingSwitchTile extends StatelessWidget {
  final Pref<bool> pref;
  final IconData icon;
  final String title;
  final String? subtitle;
  final FutureOr<void> Function(bool)? onAfterWrite;
  final bool enabled;
  final FocusNode? focusNode;

  /// Async gate checked only when turning the toggle ON (never when turning
  /// it off). Returning false leaves the pref unwritten — used for toggles
  /// where flipping it on has a real consequence the user should confirm
  /// first (e.g. Trakt scrobbling conflicting with a server-side sync
  /// plugin), rather than every settings switch needing its own bespoke
  /// confirm-dialog wiring.
  final Future<bool> Function()? confirmEnable;

  const SettingSwitchTile({
    super.key,
    required this.pref,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onAfterWrite,
    this.enabled = true,
    this.focusNode,
    this.confirmEnable,
  });

  @override
  Widget build(BuildContext context) {
    final svc = _TileBase._svc;
    return ValueListenableBuilder<bool>(
      valueListenable: svc.listenable(pref),
      builder: (_, value, _) => ClickableCursor(
        enabled: enabled,
        child: SwitchListTile(
          focusNode: focusNode,
          secondary: AppIcon(icon, fill: 1),
          title: Text(title),
          subtitle: subtitle != null ? Text(subtitle!) : null,
          value: value,
          onChanged: enabled
              ? (v) async {
                  if (v) {
                    final confirm = confirmEnable;
                    if (confirm != null && !await confirm()) return;
                  }
                  await svc.write(pref, v);
                  final callback = onAfterWrite;
                  if (callback != null) await callback(v);
                }
              : null,
        ),
      ),
    );
  }
}

/// Standard settings row that navigates to another screen.
class SettingNavigationTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final WidgetBuilder? destinationBuilder;
  final VoidCallback? onTap;
  final FocusNode? focusNode;
  final IconData trailingIcon;

  const SettingNavigationTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.destinationBuilder,
    this.onTap,
    this.focusNode,
    this.trailingIcon = Symbols.chevron_right_rounded,
  }) : assert(destinationBuilder != null || onTap != null);

  @override
  Widget build(BuildContext context) {
    return ClickableCursor(
      child: ListTile(
        focusNode: focusNode,
        leading: AppIcon(icon, fill: 1),
        title: Text(title),
        subtitle: subtitle != null ? Text(subtitle!) : null,
        trailing: AppIcon(trailingIcon, fill: 1),
        onTap: onTap ?? () => Navigator.push(context, MaterialPageRoute(builder: destinationBuilder!)),
      ),
    );
  }
}

/// A "Value row" (BACKLOG-AA98): shows the current value as its subtitle and opens
/// [showValueDialog] (a slider and an exact-number box together) to change it. A slider is never
/// drawn inline in a settings list.
class SettingNumberTile extends StatelessWidget {
  final Pref<int> pref;
  final IconData icon;
  final String title;

  /// Words for a value: the row's subtitle (what is set now) and the big label in the popup.
  final String Function(int) subtitleBuilder;
  final String labelText;
  final String suffixText;
  final int min;
  final int max;
  final int step;

  /// Shown in the popup above the slider, and under its two ends.
  final String? description;
  final String? minLabel;
  final String? maxLabel;
  final FutureOr<void> Function(int)? onAfterWrite;

  const SettingNumberTile({
    super.key,
    required this.pref,
    required this.icon,
    required this.title,
    required this.subtitleBuilder,
    required this.labelText,
    required this.suffixText,
    required this.min,
    required this.max,
    this.step = 1,
    this.description,
    this.minLabel,
    this.maxLabel,
    this.onAfterWrite,
  });

  @override
  Widget build(BuildContext context) {
    final svc = _TileBase._svc;
    return ValueListenableBuilder<int>(
      valueListenable: svc.listenable(pref),
      builder: (_, value, _) => ClickableCursor(
        child: ListTile(
          leading: AppIcon(icon, fill: 1),
          title: Text(title),
          subtitle: Text(subtitleBuilder(value)),
          trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
          onTap: () => showValueDialog(
            context: context,
            title: title,
            description: description,
            labelText: labelText,
            suffixText: suffixText,
            min: min,
            max: max,
            step: step,
            minLabel: minLabel,
            maxLabel: maxLabel,
            currentValue: value,
            valueLabel: subtitleBuilder,
            onSave: (v) async {
              await svc.write(pref, v);
              final callback = onAfterWrite;
              if (callback != null) await callback(v);
            },
          ),
        ),
      ),
    );
  }
}

/// ListTile that opens [showSelectionDialog] and writes the chosen value.
/// [encode]/[decode] map between the [Pref<S>] storage type and the option
/// type [T] (e.g. enum-stored-as-string preset → [TranscodeQualityPreset]).
class SettingSelectionTile<T, S> extends StatelessWidget {
  final Pref<S> pref;
  final IconData icon;
  final String title;

  /// Words for the chosen value, shown as the row's subtitle (what is set now). Defaults to the
  /// title of the matching option.
  final String Function(T)? subtitleBuilder;
  final List<DialogOption<T>> options;
  final T Function(S) decode;
  final S Function(T) encode;
  final FutureOr<void> Function(T)? onAfterWrite;

  /// What the choice is about, shown at the top of the popup.
  final String? description;

  /// When false the row is shown but cannot be opened; [disabledSubtitle] then says why.
  final bool enabled;
  final String? disabledSubtitle;

  /// Shown instead of the stored value (for example while another setting forces it); the stored
  /// choice is untouched and comes back when the row is enabled again.
  final T? selectedOverride;

  const SettingSelectionTile({
    super.key,
    required this.pref,
    required this.icon,
    required this.title,
    this.subtitleBuilder,
    required this.options,
    required this.decode,
    required this.encode,
    this.onAfterWrite,
    this.description,
    this.enabled = true,
    this.disabledSubtitle,
    this.selectedOverride,
  });

  String _label(T value) {
    final custom = subtitleBuilder;
    if (custom != null) return custom(value);
    for (final option in options) {
      if (option.value == value) return option.title;
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final svc = _TileBase._svc;
    return ValueListenableBuilder<S>(
      valueListenable: svc.listenable(pref),
      builder: (_, raw, _) {
        final value = selectedOverride ?? decode(raw);
        final subtitle = !enabled && disabledSubtitle != null ? disabledSubtitle! : _label(value);
        return ClickableCursor(
          enabled: enabled,
          child: ListTile(
            enabled: enabled,
            leading: AppIcon(icon, fill: 1),
            title: Text(title),
            subtitle: Text(subtitle),
            trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
            onTap: !enabled
                ? null
                : () async {
                    final picked = await showSelectionDialog<T>(
                      context: context,
                      title: title,
                      description: description,
                      options: options,
                      currentValue: value,
                    );
                    if (picked == null) return;
                    await svc.write(pref, encode(picked));
                    final callback = onAfterWrite;
                    if (callback != null) await callback(picked);
                  },
          ),
        );
      },
    );
  }
}

/// One option of a [SettingChoiceSection].
class SettingChoiceOption<T> {
  final T value;
  final String title;
  final String? description;
  final IconData icon;

  const SettingChoiceOption({required this.value, required this.title, required this.icon, this.description});
}

/// A section of radio-style options bound to a [Pref]: a heading with a description, then one
/// row per option with the chosen one marked. Exactly one option is chosen at a time and the
/// change applies at once. Used where a page exists only to choose (the Theme page); a single
/// row that opens a popup is [SettingSelectionTile].
class SettingChoiceSection<T, S> extends StatelessWidget {
  final Pref<S> pref;
  final String title;
  final String description;
  final List<SettingChoiceOption<T>> options;
  final T Function(S) decode;
  final S Function(T) encode;
  final FutureOr<void> Function(T)? onAfterWrite;

  const SettingChoiceSection({
    super.key,
    required this.pref,
    required this.title,
    required this.description,
    required this.options,
    required this.decode,
    required this.encode,
    this.onAfterWrite,
  });

  @override
  Widget build(BuildContext context) {
    final svc = _TileBase._svc;
    return ValueListenableBuilder<S>(
      valueListenable: svc.listenable(pref),
      builder: (context, raw, _) {
        final current = decode(raw);
        return Semantics(
          container: true,
          label: title,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SettingsSectionHeader(title, description: description),
              SettingsGroup(
                children: [
                  for (final option in options)
                    _ChoiceTile<T>(
                      option: option,
                      selected: option.value == current,
                      onChosen: () async {
                        if (option.value == current) return;
                        await svc.write(pref, encode(option.value));
                        final callback = onAfterWrite;
                        if (callback != null) await callback(option.value);
                      },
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

class _ChoiceTile<T> extends StatelessWidget {
  final SettingChoiceOption<T> option;
  final bool selected;
  final VoidCallback onChosen;

  const _ChoiceTile({required this.option, required this.selected, required this.onChosen});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      child: ClickableCursor(
        child: ListTile(
          minVerticalPadding: 12,
          leading: AppIcon(option.icon, fill: 1),
          title: Text(option.title),
          subtitle: option.description != null ? Text(option.description!) : null,
          trailing: AppIcon(
            selected ? Symbols.radio_button_checked_rounded : Symbols.radio_button_unchecked_rounded,
            fill: 1,
            color: selected ? primary : null,
          ),
          selected: selected,
          onTap: onChosen,
        ),
      ),
    );
  }
}

/// ListTile that opens [showRegexInputDialog] for a [Pref<String>].
class SettingRegexTile extends StatelessWidget {
  final Pref<String> pref;
  final IconData icon;
  final String title;
  final String subtitle;
  final String defaultValue;
  final FutureOr<void> Function(String)? onAfterWrite;

  const SettingRegexTile({
    super.key,
    required this.pref,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.defaultValue,
    this.onAfterWrite,
  });

  @override
  Widget build(BuildContext context) {
    final svc = _TileBase._svc;
    return ValueListenableBuilder<String>(
      valueListenable: svc.listenable(pref),
      builder: (_, value, _) => ClickableCursor(
        child: ListTile(
          leading: AppIcon(icon, fill: 1),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
          onTap: () => showRegexInputDialog(
            context: context,
            title: title,
            currentValue: value,
            defaultValue: defaultValue,
            onSave: (v) async {
              await svc.write(pref, v);
              final callback = onAfterWrite;
              if (callback != null) await callback(v);
            },
          ),
        ),
      ),
    );
  }
}

/// ListTile that opens [showColorInputDialog] for a hex-string [Pref].
/// Trailing widget is a small color swatch.
class SettingColorTile extends StatelessWidget {
  final Pref<String> pref;
  final IconData icon;
  final String title;
  final String? subtitle;
  final FutureOr<void> Function(String hex)? onAfterWrite;

  const SettingColorTile({
    super.key,
    required this.pref,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onAfterWrite,
  });

  @override
  Widget build(BuildContext context) {
    final svc = _TileBase._svc;
    return ValueListenableBuilder<String>(
      valueListenable: svc.listenable(pref),
      builder: (_, hex, _) => ClickableCursor(
        child: ListTile(
          leading: AppIcon(icon, fill: 1),
          title: Text(title),
          subtitle: subtitle != null ? Text(subtitle!) : null,
          trailing: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: hexToColor(hex),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            ),
          ),
          onTap: () => showColorInputDialog(
            context: context,
            title: title,
            currentHex: hex,
            onSave: (v) async {
              await svc.write(pref, v);
              final callback = onAfterWrite;
              if (callback != null) await callback(v);
            },
          ),
        ),
      ),
    );
  }
}
