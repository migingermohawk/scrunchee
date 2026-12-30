import 'package:flutter/widgets.dart';

import '../utils/app_logger.dart';

/// The main screen's tab pages: one shows at a time, like an [IndexedStack], but each tab is
/// built on its first visit and kept from then on (SP-03, BACKLOG-AB14). Building every tab at
/// startup made Discovery, Libraries, Social and the rest load behind the tab you start on.
///
/// Built-ness follows the tab, not its position, so a tab that appears, disappears or moves
/// (plugin sync, tab order) keeps its state. Tabs that aren't showing have their tickers off.
class LazyTabStack<T extends Object> extends StatefulWidget {
  const LazyTabStack({super.key, required this.tabs, required this.current, required this.builder});

  /// The visible tabs, in order.
  final List<T> tabs;

  /// The tab to show. When it isn't in [tabs], the first tab shows.
  final T current;

  /// Builds a tab's page. Called only for tabs visited at least once.
  final Widget Function(T tab) builder;

  @override
  State<LazyTabStack<T>> createState() => _LazyTabStackState<T>();
}

class _LazyTabStackState<T extends Object> extends State<LazyTabStack<T>> {
  final Set<T> _built = {};

  @override
  Widget build(BuildContext context) {
    final tabs = widget.tabs;
    if (tabs.isEmpty) return const SizedBox.shrink();
    final index = tabs.indexOf(widget.current).clamp(0, tabs.length - 1);
    // Logged so a device log shows when each tab really started loading.
    if (_built.add(tabs[index])) appLogger.i('Tabs: building ${tabs[index]} on its first visit');
    return IndexedStack(
      index: index,
      clipBehavior: Clip.none,
      children: [
        for (var i = 0; i < tabs.length; i++)
          if (_built.contains(tabs[i]))
            TickerMode(enabled: i == index, child: widget.builder(tabs[i]))
          else
            const SizedBox.shrink(),
      ],
    );
  }
}
