import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/focusable_action_bar.dart';
import 'package:scrunchee/mixins/grid_focus_node_mixin.dart';
import 'package:scrunchee/screens/focusable_detail_screen_mixin.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TvDetectionService.debugSetTVOverride(false);
  });

  tearDown(() {
    TvDetectionService.debugSetTVOverride(null);
  });
}

class _TestDetailScreen extends StatefulWidget {
  final VoidCallback? onTopTargetTap;

  const _TestDetailScreen({this.onTopTargetTap});

  @override
  State<_TestDetailScreen> createState() => _TestDetailScreenState();
}

class _TestDetailScreenState extends State<_TestDetailScreen>
    with GridFocusNodeMixin<_TestDetailScreen>, FocusableDetailScreenMixin<_TestDetailScreen> {
  @override
  bool get hasItems => true;

  @override
  List<FocusableAction> getAppBarActions() => const [];

  @override
  void dispose() {
    disposeFocusResources();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return buildDetailScaffold(
      slivers: [
        SliverToBoxAdapter(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTopTargetTap,
            child: const SizedBox(height: 80, child: Text('Top target')),
          ),
        ),
        SliverList.builder(
          itemCount: 80,
          itemBuilder: (context, index) => SizedBox(height: 80, child: Text('Row $index')),
        ),
      ],
    );
  }
}
