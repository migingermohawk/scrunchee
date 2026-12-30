import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/tag_rules.dart';

/// BACKLOG-AA89: the rules as data, and what they say about downloading.
void main() {
  const allowRule = TagRule(id: 'a', name: 'Kids', tags: ['kids']);
  const warnRule = TagRule(id: 'w', name: 'Slow', tags: ['slow', 'usenet'], download: TagRuleDownload.warn);
  const blockRule = TagRule(
    id: 'b',
    name: 'Stream',
    tags: ['stream'],
    download: TagRuleDownload.block,
    message: 'Not on this device',
    offersReplacement: true,
  );
  final rules = [allowRule, warnRule, blockRule];

  test('JSON round trip keeps every field', () {
    final decoded = TagRules.parse(TagRules.encode(rules));
    expect(decoded.map((r) => r.id), ['a', 'w', 'b']);
    expect(decoded[1].tags, ['slow', 'usenet']);
    expect(decoded[1].download, TagRuleDownload.warn);
    expect(decoded[2].message, 'Not on this device');
    expect(decoded[2].offersReplacement, isTrue);
    expect(decoded[0].showBadge, isTrue);
  });

  test('unreadable or empty storage means no rules', () {
    expect(TagRules.parse(''), isEmpty);
    expect(TagRules.parse('not json'), isEmpty);
    expect(TagRules.parse('{"a":1}'), isEmpty);
    expect(TagRules.parse('[]'), isEmpty);
  });

  test('matching is case-insensitive and any tag of a rule counts', () {
    expect(TagRules.matching(['USENET'], rules: rules).map((r) => r.id), ['w']);
    expect(TagRules.matching(['kids', 'stream'], rules: rules).map((r) => r.id), ['a', 'b']);
    expect(TagRules.matching(['other'], rules: rules), isEmpty);
    expect(TagRules.matching(null, rules: rules), isEmpty);
  });

  test('download verdict: block over warn over allow, and nothing without a match', () {
    expect(TagRules.downloadVerdict(['kids'], rules: rules).policy, TagRuleDownload.allow);
    expect(TagRules.downloadVerdict(['slow'], rules: rules).policy, TagRuleDownload.warn);
    final both = TagRules.downloadVerdict(['slow', 'stream'], rules: rules);
    expect(both.policy, TagRuleDownload.block);
    expect(both.rule!.id, 'b');
    expect(TagRules.downloadVerdict(['nothing'], rules: rules).rule, isNull);
    expect(TagRules.downloadVerdict(['stream'], rules: const []).policy, TagRuleDownload.allow);
  });

  test('every curated icon and colour key resolves, unknown keys fall back', () {
    for (final key in TagRuleIcons.all.keys) {
      expect(TagRule(id: 'x', name: 'x', icon: key).iconData, TagRuleIcons.all[key]);
    }
    for (final key in TagRuleColors.all.keys) {
      expect(TagRule(id: 'x', name: 'x', color: key).colorValue, TagRuleColors.all[key]);
    }
    expect(const TagRule(id: 'x', name: 'x', icon: 'nope').iconData, TagRuleIcons.all['label']);
    // today's two built-in colours are in the set
    expect(TagRuleColors.all.keys, containsAll(['green', 'lightBlue']));
  });
}
