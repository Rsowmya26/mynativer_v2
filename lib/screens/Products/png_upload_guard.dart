// lib/screens/Products/png_upload_guard.dart
// Shared check for the Icon and Banner uploads: PNG only, max 2 MB.
import 'dart:typed_data';

/// Maximum allowed size for icon / banner images (2 MB).
const int kMaxImageUploadBytes = 2 * 1024 * 1024;

/// Returns an error message if the file is not allowed, or null if it is OK.
String? validatePngUpload({
  required String fileName,
  required Uint8List bytes,
}) {
  // 1) Extension must be .png (when the picker gives us a name)
  if (fileName.isNotEmpty && !fileName.toLowerCase().endsWith('.png')) {
    return 'Only PNG images are allowed.';
  }

  // 2) Real PNG content check (89 50 4E 47 0D 0A 1A 0A) so a renamed
  //    .jpg / .webp cannot sneak through.
  const sig = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  final isPng =
      bytes.length >= sig.length &&
      List.generate(sig.length, (i) => bytes[i] == sig[i]).every((e) => e);
  if (!isPng) return 'Only PNG images are allowed.';

  // 3) Size limit
  if (bytes.length > kMaxImageUploadBytes) {
    final mb = (bytes.length / (1024 * 1024)).toStringAsFixed(2);
    return 'Image is $mb MB. Maximum allowed size is 2 MB.';
  }
  return null;
}
