import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

final class OcrExtractionResult {
  const OcrExtractionResult({
    required this.rawText,
    required this.ocrHash,
  });

  final String rawText;
  final String ocrHash;
}

/// On-device Google ML Kit OCR extractor (`F-201`).
/// Original receipt images stay strictly on-device and are never uploaded.
class OcrReceiptService {
  OcrReceiptService({TextRecognizer? recognizer})
      : _recognizer = kIsWeb
            ? null
            : (recognizer ?? TextRecognizer(script: TextRecognitionScript.latin));

  final TextRecognizer? _recognizer;

  Future<OcrExtractionResult> extractFromImagePath(String imagePath) async {
    if (kIsWeb || _recognizer == null) {
      throw UnsupportedError(
        'Scan OCR on-device ML Kit hanya tersedia di perangkat Android.',
      );
    }
    final inputImage = InputImage.fromFilePath(imagePath);
    final recognized = await _recognizer.processImage(inputImage);
    final rawText = recognized.text.trim();
    final normalized = rawText.replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    final hash = sha256.convert(utf8.encode(normalized)).toString();
    return OcrExtractionResult(rawText: rawText, ocrHash: hash);
  }

  Future<void> dispose() async {
    await _recognizer?.close();
  }
}
