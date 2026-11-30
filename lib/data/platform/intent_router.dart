import 'dart:async';
import 'dart:io';

import 'package:finance_app/presentation/widgets/quick_entry_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

final class FinSnapIntentAction {
  const FinSnapIntentAction({
    required this.mode,
    this.sharedImagePath,
  });

  final QuickEntryMode mode;
  final String? sharedImagePath;
}

/// Bridges Android `finsnap://quick-add` deep links (`F-102`) and `ACTION_SEND`
/// `image/*` share intents (`F-103`) into Flutter [QuickEntrySheet].
class IntentRouter {
  IntentRouter();

  static const MethodChannel _methodChannel = MethodChannel('finsnap/intents');
  static const EventChannel _eventChannel = EventChannel('finsnap/intent_events');

  static FinSnapIntentAction? parseUri(Uri uri) {
    if (uri.scheme.toLowerCase() != 'finsnap' ||
        uri.host.toLowerCase() != 'quick-add') {
      return null;
    }

    final rawMode = uri.queryParameters['mode']?.toLowerCase();
    final mode = switch (rawMode) {
      'ai' => QuickEntryMode.ai,
      'ocr' => QuickEntryMode.ocr,
      _ => QuickEntryMode.manual,
    };
    return FinSnapIntentAction(mode: mode);
  }

  static FinSnapIntentAction? parseNativePayload(Object? raw) {
    if (raw is! Map<Object?, Object?>) return null;
    final kind = raw['kind'] as String?;
    if (kind == 'share_image') {
      final path = raw['path'] as String?;
      if (path != null && path.isNotEmpty) {
        return FinSnapIntentAction(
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

  Future<FinSnapIntentAction?> consumeInitialIntent() async {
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

  Stream<FinSnapIntentAction> get intentStream {
    if (kIsWeb || !Platform.isAndroid) {
      return const Stream<FinSnapIntentAction>.empty();
    }
    return _eventChannel
        .receiveBroadcastStream()
        .handleError((Object _) {})
        .map(parseNativePayload)
        .where((action) => action != null)
        .cast<FinSnapIntentAction>();
  }
}
