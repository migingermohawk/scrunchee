import 'package:flutter/material.dart';

import '../i18n/strings.g.dart';
import 'dialog_action_button.dart';
import 'app_popup.dart';
import '../focus/focusable_text_field.dart';

/// Searchable picker for a single tag/label value, backed by the same
/// cross-server tag aggregation used by the tagged-row home-screen settings.
/// Also reused by the media-source-badge (stream/download) label settings so
/// both pick from real server tags instead of free-typed text (#29).
class TagPickerDialog extends StatefulWidget {
  final String title;
  final String description;
  final String hint;
  final String initialValue;
  final Future<List<String>> Function() fetchAvailableTags;

  const TagPickerDialog({
    super.key,
    required this.title,
    required this.description,
    required this.hint,
    required this.initialValue,
    required this.fetchAvailableTags,
  });

  @override
  State<TagPickerDialog> createState() => _TagPickerDialogState();
}

class _TagPickerDialogState extends State<TagPickerDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initialValue);
  late final Future<List<String>> _future = widget.fetchAvailableTags();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppPopupContent(
      title: Text(widget.title),
      content: SizedBox(
        width: 320,
        height: 420,
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            Text(widget.description),
            const SizedBox(height: 12),
            FocusableTextField(
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(hintText: widget.hint),
              onChanged: (v) => setState(() => _query = v),
              onSubmitted: (v) => Navigator.pop(context, v.trim()),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: FutureBuilder<List<String>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final tags = snapshot.data ?? const [];
                  final query = _query.trim().toLowerCase();
                  final filtered = query.isEmpty ? tags : tags.where((t) => t.toLowerCase().contains(query)).toList();
                  if (filtered.isEmpty) {
                    return Center(
                      child: Text(
                        t.settings.taggedRowTagPickerEmpty,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    );
                  }
                  return ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final tag = filtered[index];
                      return ListTile(dense: true, title: Text(tag), onTap: () => Navigator.pop(context, tag));
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        DialogActionButton(onPressed: () => Navigator.pop(context), label: t.common.cancel),
        DialogActionButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          label: t.common.save,
          isPrimary: true,
        ),
      ],
    );
  }
}
