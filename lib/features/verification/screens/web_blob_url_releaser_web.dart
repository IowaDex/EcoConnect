import 'package:web/web.dart' as web;

void revokeBlobUrl(String path) {
  if (path.startsWith('blob:')) {
    web.URL.revokeObjectURL(path);
  }
}
