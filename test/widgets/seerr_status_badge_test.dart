import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/widgets/seerr_status_badge.dart';

void main() {
  setUpAll(() {
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  group('seerrStatusPresentation', () {
    test('declined overrides media status regardless of its value', () {
      final presentation = seerrStatusPresentation(
        mediaStatus: RequestStatus.processing,
        approvalStatus: RequestApprovalStatus.declined,
      );
      expect(presentation.label, t.seerr.statusDeclined);
    });

    test('notRequested has an empty label (no badge text, just the button)', () {
      final presentation = seerrStatusPresentation(mediaStatus: RequestStatus.notRequested, approvalStatus: null);
      expect(presentation.label, isEmpty);
    });

    test('pending maps to the pending label', () {
      final presentation = seerrStatusPresentation(
        mediaStatus: RequestStatus.pending,
        approvalStatus: RequestApprovalStatus.pending,
      );
      expect(presentation.label, t.seerr.statusPending);
    });

    test('processing maps to the processing label', () {
      final presentation = seerrStatusPresentation(mediaStatus: RequestStatus.processing);
      expect(presentation.label, t.seerr.statusProcessing);
    });

    test('partiallyAvailable maps to the partially-available label', () {
      final presentation = seerrStatusPresentation(mediaStatus: RequestStatus.partiallyAvailable);
      expect(presentation.label, t.seerr.statusPartiallyAvailable);
    });

    test('available maps to the available label', () {
      final presentation = seerrStatusPresentation(mediaStatus: RequestStatus.available);
      expect(presentation.label, t.seerr.statusAvailable);
    });

    test('unknown maps to the unknown label', () {
      final presentation = seerrStatusPresentation(mediaStatus: RequestStatus.unknown);
      expect(presentation.label, t.seerr.statusUnknown);
    });
  });
}
