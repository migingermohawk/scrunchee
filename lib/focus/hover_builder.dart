import 'package:flutter/widgets.dart';

/// Tracks whether a mouse pointer is over [builder]'s result. Touch and D-pad
/// input never fire enter/exit, so this only ever reacts to a real mouse.
class HoverBuilder extends StatefulWidget {
  const HoverBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, bool hovering) builder;

  @override
  State<HoverBuilder> createState() => _HoverBuilderState();
}

class _HoverBuilderState extends State<HoverBuilder> {
  bool _hovering = false;

  void _set(bool value) {
    if (_hovering != value) setState(() => _hovering = value);
  }

  @override
  Widget build(BuildContext context) =>
      MouseRegion(onEnter: (_) => _set(true), onExit: (_) => _set(false), child: widget.builder(context, _hovering));
}
