import 'dart:typed_data';

/// A locally captured or selected image, ready for quality checks and OCR.
///
/// On web, [sourcePath] can be a browser blob URL. Consumers should prefer
/// [bytes] for display rather than assuming the path is a filesystem path.
class IdCaptureResult {
  const IdCaptureResult({
    required this.sourcePath,
    required this.bytes,
    required this.filename,
  });

  final String sourcePath;
  final Uint8List bytes;
  final String filename;
}
