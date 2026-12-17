import '../models/id_capture_result.dart';
import 'package:tesseract_ocr/ocr_engine_config.dart';
import 'package:tesseract_ocr/tesseract_ocr.dart';

typedef IdOcrTextExtractor = Future<String> Function(String sourcePath);

/// Runs local English Tesseract OCR and returns recognized text only.
///
/// On web, `tesseract_ocr` loads its OCR runtime code from jsDelivr on first
/// use. The runtime code is fetched, but the ID image bytes and bundled
/// `eng.traineddata` stay in the browser; this service does not call an OCR
/// API or upload an image. Tesseract does not provide an engine confidence
/// score through this API, so none is synthesized here.
class IdOcrService {
  IdOcrService({IdOcrTextExtractor? textExtractor})
    : _textExtractor = textExtractor ?? _extractWithTesseract;

  final IdOcrTextExtractor _textExtractor;

  Future<String> recognizeText(IdCaptureResult capture) {
    if (capture.sourcePath.trim().isEmpty) {
      throw ArgumentError.value(capture.sourcePath, 'sourcePath');
    }
    return _textExtractor(capture.sourcePath);
  }

  static Future<String> _extractWithTesseract(String sourcePath) =>
      TesseractOcr.extractText(
        sourcePath,
        config: const OCRConfig(language: 'eng', engine: OCREngine.tesseract),
      );
}
