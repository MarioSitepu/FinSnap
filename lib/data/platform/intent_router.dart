import 'dart:async';
import 'dart:io';

import 'package:finance_app/presentation/widgets/quick_entry_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

final class SakuAiIntentAction {
  const SakuAiIntentAction({
    required this.mode,
    this.sharedImagePath,
  });

  final QuickEntryMode mode;
  final String? sharedImagePath;
}

/// Bridges Android `sakuai://quick-add` deep links (`F-102`) and `ACTION_SEND`
/// `image/*` share intents (`F-103`) into Flutter [QuickEntrySheet].
class IntentRouter {
  IntentRouter();

  static const MethodChannel _methodChannel = MethodChannel('sakuai/intents');
  static const EventChannel _eventChannel = EventChannel('sakuai/intent_events');

  static SakuAiIntentAction? parseUri(Uri uri) {
    if (uri.scheme.toLowerCase() != 'sakuai' ||
        uri.host.toLowerCase() != 'quick-add') {
      return null;
    }

    final rawMode = uri.queryParameters['mode']?.toLowerCase();
    final mode = switch (rawMode) {
      'ai' => QuickEntryMode.ai,
      'ocr' => QuickEntryMode.ocr,
      _ => QuickEntryMode.manual,
    };
    return SakuAiIntentAction(mode: mode);
  }

  static SakuAiIntentAction? parseNativePayload(Object? raw) {
    if (raw is! Map<Object?, Object?>) return null;
    final kind = raw['kind'] as String?;
    if (kind == 'share_image') {
      final path = raw['path'] as String?;
      if (path != null && path.isNotEmpty) {
        return SakuAiIntentAction(
          mode: QuickEntryMode.ocr,
          sharedImagePath: path,
        );
      }
      return null;
    }
    if (kind == 'deep_link') {
      final uriString = raw['uri'] as String?;
      if (uriString != null && uriString.isNotEmpty) {
        final uri = Uri.tryParse(uriString);
        if (uri != null) return parseUri(uri);
      }
    }
    return null;
  }

  Future<SakuAiIntentAction?> consumeInitialIntent() async {
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      final raw = await _methodChannel.invokeMethod<Object?>('getInitialIntent');
      return parseNativePayload(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Stream<SakuAiIntentAction> get intentStream {
    if (kIsWeb || !Platform.isAndroid) {
      return const Stream<SakuAiIntentAction>.empty();
    }
    return _eventChannel
        .receiveBroadcastStream()
        .handleError((Object _) {})
        .map(parseNativePayload)
        .where((action) => action != null)
        .cast<SakuAiIntentAction>();
  }
}
