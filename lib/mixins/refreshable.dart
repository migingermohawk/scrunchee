mixin Refreshable {
  void refresh();
}

mixin FullRefreshable {
  void fullRefresh();
}

mixin FocusableTab {
  void focusActiveTabIfReady();

  /// BACKLOG-AA44 (2026-10-17, user decision): true when landing back on
  /// this tab — Back from a pushed page, Right from the sidebar, picking the
  /// tab again — should start over at the top row's first poster
  /// ([focusActiveTabIfReady]) instead of restoring wherever focus was left.
  bool get resetsFocusOnReturn => false;
}

mixin SearchInputFocusable {
  void focusSearchInput();
  void setSearchQuery(String query);
}

mixin LibraryLoadable {
  void loadLibraryByKey(String libraryGlobalKey);
}
