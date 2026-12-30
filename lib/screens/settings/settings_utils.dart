import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:flutter/material.dart';

import '../../focus/focusable_slider.dart';
import '../../focus/focusable_text_field.dart';
import '../../focus/input_mode_tracker.dart';
import '../../i18n/strings.g.dart';
import '../../widgets/dialog_action_button.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/tv_color_picker.dart';
import '../../services/settings_service.dart';
import '../../widgets/app_popup.dart';

/// Model for option selection dialogs.
class DialogOption<T> {
  final T value;
  final String title;
  final String? subtitle;

  const DialogOption({required this.value, required this.title, this.subtitle});
}

typedef _SettingsDialogContentBuilder =
    Widget Function(
      BuildContext dialogContext,
      BuildContext contentContext,
      StateSetter setDialogState,
      FocusNode saveFocusNode,
    );

typedef _SettingsDialogActionsBuilder = List<Widget> Function(BuildContext dialogContext, StateSetter setDialogState);

void _showSettingsInputDialog({
  required BuildContext context,
  required String title,
  required _SettingsDialogContentBuilder contentBuilder,
  required Future<bool> Function(BuildContext dialogContext) onSave,
  _SettingsDialogActionsBuilder? leadingActionsBuilder,
  VoidCallback? onDispose,
}) {
  showAppPopup<void>(
    context: context,
    builder: (_) => _SettingsInputDialog(
      title: title,
      contentBuilder: contentBuilder,
      onSave: onSave,
      leadingActionsBuilder: leadingActionsBuilder,
      onDispose: onDispose,
    ),
  );
}

class _SettingsInputDialog extends StatefulWidget {
  final String title;
  final _SettingsDialogContentBuilder contentBuilder;
  final Future<bool> Function(BuildContext dialogContext) onSave;
  final _SettingsDialogActionsBuilder? leadingActionsBuilder;
  final VoidCallback? onDispose;

  const _SettingsInputDialog({
    required this.title,
    required this.contentBuilder,
    required this.onSave,
    this.leadingActionsBuilder,
    this.onDispose,
  });

  @override
  State<_SettingsInputDialog> createState() => _SettingsInputDialogState();
}

class _SettingsInputDialogState extends State<_SettingsInputDialog> {
  final _saveFocusNode = FocusNode(debugLabel: 'SettingsInputSave');

  @override
  void dispose() {
    _saveFocusNode.dispose();
    widget.onDispose?.call();
    super.dispose();
  }

  Future<void> _save() async {
    final shouldClose = await widget.onSave(context);
    if (shouldClose && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AppPopupContent(
      title: Text(widget.title),
      content: widget.contentBuilder(context, context, setState, _saveFocusNode),
      actions: [
        ...?widget.leadingActionsBuilder?.call(context, setState),
        DialogActionButton(onPressed: () => Navigator.pop(context), label: t.common.cancel),
        DialogActionButton(focusNode: _saveFocusNode, onPressed: _save, label: t.common.save),
      ],
    );
  }
}

/// Shows a selection dialog with focusable rows for dpad/keyboard navigation.
/// Used for settings with 5+ options (language, buffer size, etc.).
Future<T?> showSelectionDialog<T>({
  required BuildContext context,
  required String title,
  String? description,
  required List<DialogOption<T>> options,
  required T currentValue,
}) {
  final focusFirstItem = InputModeTracker.isKeyboardMode(context);
  // D-pad focus starts on the current value, else the first option — with
  // nothing focused the D-pad kept driving the screen behind (Fix this
  // version's reason picker from Home on TV, 2026-10-17).
  final focusValue = options.any((o) => o.value == currentValue) ? currentValue : options.firstOrNull?.value;
  return showAppPopup<T>(
    context: context,
    builder: (dialogContext) => AppPopupContent(
      title: Text(title),
      contentPadding: const EdgeInsets.only(top: 12, bottom: 24),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: .min,
          children: [
            if (description != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Text(
                  description,
                  style: Theme.of(
                    dialogContext,
                  ).textTheme.bodyMedium?.copyWith(color: Theme.of(dialogContext).colorScheme.onSurfaceVariant),
                ),
              ),
            ...options.map((option) {
              final selected = option.value == currentValue;
              return FocusableListTile(
                key: ValueKey(option.value),
                leading: Icon(
                  selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: selected ? Theme.of(dialogContext).colorScheme.primary : null,
                ),
                title: Text(option.title),
                subtitle: option.subtitle != null ? Text(option.subtitle!) : null,
                selected: selected,
                autofocus: focusFirstItem && option.value == focusValue,
                onTap: () => Navigator.pop(dialogContext, option.value),
              );
            }),
          ],
        ),
      ),
    ),
  );
}

/// The one popup for every number setting (BACKLOG-AA98, the "Value row"): the current value in
/// words and a slider (user, 2026-10-26: no separate number box beside a slider). Save writes it;
/// Cancel leaves it alone.
void showValueDialog({
  required BuildContext context,
  required String title,
  String? description,
  required int min,
  required int max,
  int step = 1,
  required int currentValue,
  required String Function(int value) valueLabel,
  String? minLabel,
  String? maxLabel,
  String? labelText,
  String? suffixText,
  required Future<void> Function(int value) onSave,
}) {
  var value = currentValue.clamp(min, max);
  final slots = ((max - min) / step).round();

  int snap(double v) => (min + (((v - min) / step).round() * step)).clamp(min, max);

  _showSettingsInputDialog(
    context: context,
    title: title,
    contentBuilder: (dialogContext, ctx, setDialogState, saveFocusNode) {
      final theme = Theme.of(ctx);
      final muted = theme.colorScheme.onSurfaceVariant;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (description != null) ...[
            Text(description, style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
            const SizedBox(height: 16),
          ],
          Center(child: Text(valueLabel(value), style: theme.textTheme.headlineSmall)),
          const SizedBox(height: 8),
          FocusableSlider(
            value: value.toDouble(),
            min: min.toDouble(),
            max: max.toDouble(),
            divisions: slots > 0 && slots <= 200 ? slots : null,
            autofocus: true,
            onChanged: (v) => setDialogState(() {
              value = snap(v);
            }),
          ),
          if (minLabel != null || maxLabel != null)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(minLabel ?? '', style: theme.textTheme.bodySmall?.copyWith(color: muted)),
                Text(maxLabel ?? '', style: theme.textTheme.bodySmall?.copyWith(color: muted)),
              ],
            ),
        ],
      );
    },
    onSave: (_) async {
      await onSave(value);
      return true;
    },
  );
}

/// Restarts the app at its root route. Used after settings changes (locale,
/// performance-tier override) that can't be picked up by rebuilding in place.
void restartApp(BuildContext context) {
  Navigator.of(context, rootNavigator: true).pushNamedAndRemoveUntil('/', (route) => false);
}

/// Convert `#RRGGBB` (or `#AARRGGBB`) hex to [Color]. Defaults to black on parse error.
Color hexToColor(String hex) {
  final buffer = StringBuffer();
  if (hex.length == 7) buffer.write('ff');
  buffer.write(hex.replaceFirst('#', ''));
  return Color(int.tryParse(buffer.toString(), radix: 16) ?? 0xff000000);
}

/// Convert [Color] to `#RRGGBB` hex (uppercase). Drops alpha.
String colorToHex(Color color) {
  String two(num c) => ((c * 255.0).round() & 0xff).toRadixString(16).padLeft(2, '0');
  return '#${two(color.r)}${two(color.g)}${two(color.b)}'.toUpperCase();
}

/// Shows a color picker dialog. Uses [TvColorPicker] in keyboard/D-pad mode,
/// otherwise the standard FlexColorPicker. Calls [onSave] with `#RRGGBB`.
void showColorInputDialog({
  required BuildContext context,
  required String title,
  required String currentHex,
  required Future<void> Function(String hex) onSave,
}) {
  if (InputModeTracker.isKeyboardMode(context)) {
    _showColorInputDialogTV(context: context, title: title, currentHex: currentHex, onSave: onSave);
  } else {
    _showColorInputDialogStandard(context: context, title: title, currentHex: currentHex, onSave: onSave);
  }
}

Future<void> _showColorInputDialogStandard({
  required BuildContext context,
  required String title,
  required String currentHex,
  required Future<void> Function(String hex) onSave,
}) async {
  final initial = hexToColor(currentHex);
  final selected = await showColorPickerDialog(
    context,
    initial,
    title: Text(title),
    barrierColor: Colors.black54,
    width: 40,
    height: 40,
    spacing: 0,
    runSpacing: 0,
    borderRadius: 4,
    wheelDiameter: 165,
    enableOpacity: false,
    showColorCode: true,
    colorCodeHasColor: true,
    pickersEnabled: const <ColorPickerType, bool>{
      ColorPickerType.both: false,
      ColorPickerType.primary: true,
      ColorPickerType.accent: false,
      ColorPickerType.wheel: true,
      ColorPickerType.custom: false,
    },
    actionButtons: const ColorPickerActionButtons(okButton: true, closeButton: true, dialogActionButtons: false),
  );
  if (selected != initial) await onSave(colorToHex(selected));
}

void _showColorInputDialogTV({
  required BuildContext context,
  required String title,
  required String currentHex,
  required Future<void> Function(String hex) onSave,
}) {
  Color picked = hexToColor(currentHex);
  _showSettingsInputDialog(
    context: context,
    title: title,
    contentBuilder: (_, _, setDialogState, saveFocusNode) {
      return TvColorPicker(
        initialColor: picked,
        onColorChanged: (c) => setDialogState(() => picked = c),
        onConfirm: () => saveFocusNode.requestFocus(),
      );
    },
    onSave: (_) async {
      await onSave(colorToHex(picked));
      return true;
    },
  );
}

/// Shows a text input dialog with regex validation and reset-to-default support.
/// Plain single-field text input dialog (dpad/TV friendly via
/// [FocusableTextField]); the free-form sibling of [showRegexInputDialog].
void showTextInputDialog({
  required BuildContext context,
  required String title,
  required String labelText,
  required String currentValue,
  required Future<void> Function(String value) onSave,
}) {
  final controller = TextEditingController(text: currentValue);

  _showSettingsInputDialog(
    context: context,
    title: title,
    contentBuilder: (_, _, _, saveFocusNode) {
      return FocusableTextField(
        controller: controller,
        onNavigateDown: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.down),
        onNavigateUp: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.up),
        decoration: InputDecoration(labelText: labelText),
        autofocus: true,
        textInputAction: TextInputAction.done,
        onEditingComplete: () => saveFocusNode.requestFocus(),
      );
    },
    onSave: (_) async {
      await onSave(controller.text.trim());
      return true;
    },
    onDispose: controller.dispose,
  );
}

void showRegexInputDialog({
  required BuildContext context,
  required String title,
  required String currentValue,
  required String defaultValue,
  required Future<void> Function(String value) onSave,
}) {
  final controller = TextEditingController(text: currentValue);
  String? errorText;

  _showSettingsInputDialog(
    context: context,
    title: title,
    contentBuilder: (_, _, setDialogState, saveFocusNode) {
      return FocusableTextField(
        controller: controller,
        onNavigateDown: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.down),
        onNavigateUp: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.up),
        decoration: InputDecoration(labelText: 'Regex', errorText: errorText),
        autofocus: true,
        textInputAction: TextInputAction.done,
        onEditingComplete: () => saveFocusNode.requestFocus(),
        onChanged: (value) {
          setDialogState(() {
            try {
              RegExp(value, caseSensitive: false);
              errorText = null;
            } catch (_) {
              errorText = t.settings.invalidRegex;
            }
          });
        },
      );
    },
    leadingActionsBuilder: (_, setDialogState) => [
      DialogActionButton(
        onPressed: () {
          controller.text = defaultValue;
          setDialogState(() => errorText = null);
        },
        label: t.settings.resetToDefault,
      ),
    ],
    onSave: (_) async {
      if (errorText != null) return false;
      await onSave(controller.text);
      return true;
    },
    onDispose: controller.dispose,
  );
}

/// Asks for one line of text (a key, a label) and saves it to [pref] when confirmed.
Future<void> showTextValueDialog(
  BuildContext context, {
  required StringPref pref,
  required String title,
  required String description,
  required String hint,
  required String current,
}) async {
  final controller = TextEditingController(text: current);
  final result = await showAppPopup<String>(
    context: context,
    builder: (dialogContext) => AppPopupContent(
      title: Text(title),
      content: Column(
        mainAxisSize: .min,
        crossAxisAlignment: .start,
        children: [
          Text(description),
          const SizedBox(height: 16),
          FocusableTextField(
            controller: controller,
            onNavigateDown: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.down),
            onNavigateUp: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.up),
            autofocus: true,
            decoration: InputDecoration(hintText: hint),
          ),
        ],
      ),
      actions: [
        DialogActionButton(onPressed: () => Navigator.pop(dialogContext), label: t.common.cancel),
        DialogActionButton(
          onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
          label: t.common.save,
          isPrimary: true,
        ),
      ],
    ),
  );
  if (result != null) {
    await SettingsService.instance.write(pref, result);
  }
}
