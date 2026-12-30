import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/theme/depth_style.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/theme/mono_tokens.dart';
import 'package:scrunchee/theme/theme_preset.dart';

MonoTokens _tokensFor(ThemePreset preset, {bool dark = false, DepthStyle depthStyle = DepthStyle.auto}) =>
    monoTheme(dark: dark, preset: preset, depthStyle: depthStyle).extension<MonoTokens>()!;

void main() {
  group('monoTheme per-preset UI tokens (BACKLOG-C11, Feature 31)', () {
    test('mono matches the original unchanged defaults', () {
      final t = _tokensFor(ThemePreset.mono);

      expect(t.radiusSm, 8);
      expect(t.cardElevated, isFalse);
      expect(t.cardFocusScaleBoost, 0);
      expect(t.navItemVerticalPadding, 12);
      expect(t.navItemSelectedWeight, FontWeight.w600);
    });

    test('crimson is sharper/flatter with a punchier focus pop and denser/bolder nav rows', () {
      final t = _tokensFor(ThemePreset.crimson);

      expect(t.radiusSm, lessThan(8));
      expect(t.cardElevated, isFalse);
      expect(t.cardFocusScaleBoost, greaterThan(0));
      expect(t.navItemVerticalPadding, lessThan(12));
      expect(t.navItemSelectedWeight.value, greaterThan(FontWeight.w600.value));
    });

    test('frost is rounder/elevated with more spacious/lighter nav rows, no focus-scale boost', () {
      final t = _tokensFor(ThemePreset.frost);

      expect(t.radiusSm, greaterThan(8));
      expect(t.cardElevated, isTrue);
      expect(t.cardFocusScaleBoost, 0);
      expect(t.navItemVerticalPadding, greaterThan(12));
      expect(t.navItemSelectedWeight.value, lessThan(FontWeight.w600.value));
    });

    test('amber matches the unchanged defaults, same as mono', () {
      final t = _tokensFor(ThemePreset.amber);

      expect(t.radiusSm, 8);
      expect(t.cardElevated, isFalse);
      expect(t.cardFocusScaleBoost, 0);
      expect(t.navItemVerticalPadding, 12);
      expect(t.navItemSelectedWeight, FontWeight.w600);
    });

    test('plum matches the unchanged defaults — its distinguishing touch is its accent color, not shape', () {
      final t = _tokensFor(ThemePreset.plum);

      expect(t.radiusSm, 8);
      expect(t.cardElevated, isFalse);
      expect(t.cardFocusScaleBoost, 0);
      expect(t.navItemVerticalPadding, 12);
      expect(t.navItemSelectedWeight, FontWeight.w600);
      // The real differentiation: a genuine accent color, unlike mono where
      // accent falls back to the neutral text color (no visible accent).
      final mono = _tokensFor(ThemePreset.mono);
      expect(t.accent, isNot(equals(mono.accent)));
    });

    test('every non-mono preset carries a distinct radiusSm or cardElevated or cardFocusScaleBoost, except plum', () {
      // Guards against silently losing a preset's shape differentiation in
      // a future refactor — plum is the deliberate exception (color-only).
      for (final preset in [ThemePreset.crimson, ThemePreset.frost]) {
        final t = _tokensFor(preset);
        final mono = _tokensFor(ThemePreset.mono);
        final differs =
            t.radiusSm != mono.radiusSm ||
            t.cardElevated != mono.cardElevated ||
            t.cardFocusScaleBoost != mono.cardFocusScaleBoost;
        expect(differs, isTrue, reason: '$preset should differ from mono in at least one card-shape dimension');
      }
    });
  });

  group('monoTheme DepthStyle axis (BACKLOG-C15)', () {
    test('auto reproduces the exact preset-only behavior for every preset (default, zero behavior change)', () {
      for (final preset in ThemePreset.values) {
        final autoTokens = _tokensFor(preset);
        final implicitTokens = monoTheme(dark: false, preset: preset).extension<MonoTokens>()!;
        expect(autoTokens.cardElevated, implicitTokens.cardElevated, reason: '$preset');
        expect(autoTokens.frostedGlass, implicitTokens.frostedGlass, reason: '$preset');
        expect(autoTokens.cardFocusScaleBoost, implicitTokens.cardFocusScaleBoost, reason: '$preset');
      }
    });

    test('flat strips every preset down to no shadow/blur/extra pop, even Frost and Crimson', () {
      final frost = _tokensFor(ThemePreset.frost, depthStyle: DepthStyle.flat);
      expect(frost.cardElevated, isFalse);
      expect(frost.frostedGlass, isFalse);

      final crimson = _tokensFor(ThemePreset.crimson, depthStyle: DepthStyle.flat);
      expect(crimson.cardFocusScaleBoost, 0);
    });

    test('elevated adds the shadow-lift feel to any color preset without frosted blur', () {
      for (final preset in [ThemePreset.mono, ThemePreset.plum, ThemePreset.crimson, ThemePreset.amber]) {
        final t = _tokensFor(preset, depthStyle: DepthStyle.elevated);
        expect(t.cardElevated, isTrue, reason: '$preset');
        expect(t.frostedGlass, isFalse, reason: '$preset');
      }
    });

    test('glass adds both the shadow lift and frosted blur to any color preset', () {
      for (final preset in [ThemePreset.mono, ThemePreset.plum, ThemePreset.crimson, ThemePreset.amber]) {
        final t = _tokensFor(preset, depthStyle: DepthStyle.glass);
        expect(t.cardElevated, isTrue, reason: '$preset');
        expect(t.frostedGlass, isTrue, reason: '$preset');
      }
    });

    test('elevated/glass preserve a preset\'s own focus-scale identity (Crimson\'s punch) rather than zeroing it', () {
      final elevated = _tokensFor(ThemePreset.crimson, depthStyle: DepthStyle.elevated);
      final glass = _tokensFor(ThemePreset.crimson, depthStyle: DepthStyle.glass);
      expect(elevated.cardFocusScaleBoost, greaterThan(0));
      expect(glass.cardFocusScaleBoost, greaterThan(0));
    });

    test('depth style never touches shape/spacing/typography — those stay the preset\'s own identity', () {
      for (final depthStyle in DepthStyle.values) {
        final t = _tokensFor(ThemePreset.crimson, depthStyle: depthStyle);
        expect(t.radiusSm, lessThan(8), reason: '$depthStyle');
        expect(t.navItemVerticalPadding, lessThan(12), reason: '$depthStyle');
        expect(t.navItemSelectedWeight.value, greaterThan(FontWeight.w600.value), reason: '$depthStyle');
      }
    });
  });
}
