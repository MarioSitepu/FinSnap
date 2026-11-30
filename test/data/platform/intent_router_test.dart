import 'package:finance_app/data/platform/intent_router.dart';
import 'package:finance_app/presentation/widgets/quick_entry_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('IntentRouter.parseUri', () {
    test('parses finsnap://quick-add?mode=manual|ai|ocr deep links', () {
      final manual = IntentRouter.parseUri(Uri.parse('finsnap://quick-add?mode=manual'));
      expect(manual?.mode, equals(QuickEntryMode.manual));
      expect(manual?.sharedImagePath, isNull);

      final ai = IntentRouter.parseUri(Uri.parse('finsnap://quick-add?mode=ai'));
      expect(ai?.mode, equals(QuickEntryMode.ai));

      final ocr = IntentRouter.parseUri(Uri.parse('finsnap://quick-add?mode=ocr'));
      expect(ocr?.mode, equals(QuickEntryMode.ocr));
    });

    test('defaults unknown mode on finsnap://quick-add to manual', () {
      final fallback = IntentRouter.parseUri(Uri.parse('finsnap://quick-add'));
      expect(fallback?.mode, equals(QuickEntryMode.manual));
    });

    test('ignores unrelated schemes or hosts', () {
      expect(IntentRouter.parseUri(Uri.parse('https://example.com')), isNull);
      expect(IntentRouter.parseUri(Uri.parse('finsnap://other')), isNull);
    });
  });

  group('IntentRouter.parseNativePayload', () {
    test('parses native shared image payload into OCR mode with image path', () {
      final action = IntentRouter.parseNativePayload({
        'kind': 'share_image',
        'path': '/data/cache/shared_qris.jpg',
      });
      expect(action?.mode, equals(QuickEntryMode.ocr));
      expect(action?.sharedImagePath, equals('/data/cache/shared_qris.jpg'));
    });

    test('parses native deep_link payload', () {
      final action = IntentRouter.parseNativePayload({
        'kind': 'deep_link',
        'uri': 'finsnap://quick-add?mode=ai',
      });
      expect(action?.mode, equals(QuickEntryMode.ai));
    });
  });
}
