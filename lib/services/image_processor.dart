// lib/services/image_processor.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// IMAGE PROCESSOR  –  Dart port of imageResizer.js  (smartProcess)
//
// Exact same logic as the JS file:
//   • Resize only if LARGEST dimension > 1080px  (aspect preserved)
//   • Convert non-JPEG to JPEG
//   • ALWAYS add staff badge when staffDetails provided
//   • White background (for transparent PNGs etc.)
//   • JPEG quality 0.7  (= 70)
//
// Badge (bottom-left, 250×80px box, 10px padding from edges):
//   Line 1 : Staff: {employeeName}
//   Line 2 : ID: {employeeId}
//   Line 3 : Time: {timestamp}
//   Line 4 : Location: {location}  (truncated to 28 chars like JS)
//
// Required pubspec.yaml:
//   image: ^4.1.7
//   geolocator: ^11.0.0
//   intl: ^0.19.0
//   path_provider: ^2.1.3
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'; // debugPrint
import 'package:geolocator/geolocator.dart';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

// ─── Staff Details (mirrors JS staffDetails object) ──────────────────────────

class StaffDetails {
  final String employeeId;
  final String employeeName;
  final String timestamp;
  final String location;

  const StaffDetails({
    required this.employeeId,
    required this.employeeName,
    required this.timestamp,
    required this.location,
  });
}

// ─── Result ───────────────────────────────────────────────────────────────────

class ImageProcessResult {
  final Uint8List bytes;
  final String suggestedFileName; // ready to pass to uploadStockImage
  final bool processed;
  final List<String>
  actions; // 'resized', 'format_converted', 'badge_added', 'kept_as_is'
  final int originalSize;
  final int outputSize;

  ImageProcessResult({
    required this.bytes,
    required this.suggestedFileName,
    required this.processed,
    required this.actions,
    required this.originalSize,
    required this.outputSize,
  });
}

// ─── Main class ───────────────────────────────────────────────────────────────

class ImageProcessor {
  static const int _targetSize = 1080;
  static const int _jpegQuality = 70; // quality 0.7 in JS

  // ── smartProcess — exact Dart port of ImageResizer.smartProcess() ──────────

  static Future<ImageProcessResult> smartProcess({
    required File file,
    required String productId,
    required StaffDetails staff,
  }) async {
    final rawBytes = await file.readAsBytes();
    final originalName = file.path.split('/').last;
    return _process(
      rawBytes: rawBytes,
      originalName: originalName,
      productId: productId,
      staff: staff,
    );
  }

  // ── smartProcessBytes — web-safe version (no File dependency) ─────────────
  // Use this on Flutter Web where File() is not available.
  // Pass XFile.readAsBytes() and XFile.name directly.

  static Future<ImageProcessResult> smartProcessBytes({
    required Uint8List bytes,
    required String originalName,
    required String productId,
    required StaffDetails staff,
  }) async {
    return _process(
      rawBytes: bytes,
      originalName: originalName,
      productId: productId,
      staff: staff,
    );
  }

  // ── shared implementation ──────────────────────────────────────────────────

  static Future<ImageProcessResult> _process({
    required Uint8List rawBytes,
    required String originalName,
    required String productId,
    required StaffDetails staff,
  }) async {
    final originalSize = rawBytes.length;
    final isAlreadyJpeg =
        originalName.toLowerCase().endsWith('.jpg') ||
        originalName.toLowerCase().endsWith('.jpeg');

    // Decode — the pure-Dart decoder can throw a RangeError on malformed or
    // unusual JPEGs (e.g. truncated data, extra camera payloads). Turn that
    // into a clear message the packer can act on instead of a raw RangeError.
    img.Image? decoded;
    try {
      decoded = await compute(_decodeImage, rawBytes);
    } catch (e) {
      debugPrint('[ImageProcessor] Decode failed ($originalSize bytes): $e');
      throw Exception(
        'Could not read this photo. Please retake it or pick a different one.',
      );
    }
    if (decoded == null) throw Exception('Unsupported image format');

    final w = decoded.width;
    final h = decoded.height;
    final largestDimension = w > h ? w : h;

    final needsResize = largestDimension > _targetSize;
    final needsConversion = !isAlreadyJpeg;
    const hasBadge = true; // staffDetails always provided in this app

    final actions = <String>[];

    // ── Decision logic (matches JS exactly) ───────────────────────────────────
    img.Image result;

    if (!needsResize && !needsConversion && !hasBadge) {
      // kept_as_is — won't happen here since hasBadge is always true
      actions.add('kept_as_is');
      result = decoded;
    } else if (!needsResize && (needsConversion || hasBadge)) {
      // Convert/badge only — no resize
      result = await compute(_whiteBackground, decoded);
      if (needsConversion) actions.add('format_converted');
      if (hasBadge) actions.add('badge_added');
      result = await compute(
        _addBadge,
        _BadgeArgs(image: result, staff: staff),
      );
    } else {
      // Resize + convert + badge
      result = await compute(
        _resizeAndBadge,
        _ResizeBadgeArgs(image: decoded, targetSize: _targetSize, staff: staff),
      );
      actions.add('resized');
      if (needsConversion) actions.add('format_converted');
      if (hasBadge) actions.add('badge_added');
    }

    // Encode JPEG quality 70
    final jpegBytes = await compute(
      _encodeJpeg,
      _EncodeArgs(image: result, quality: _jpegQuality),
    );

    // Filename: {productId}_{dd}_{mm}_{yyyy}_{originalBaseName}.jpg
    final now = DateTime.now();
    final dd = now.day.toString().padLeft(2, '0');
    final mm = now.month.toString().padLeft(2, '0');
    final baseName = originalName.replaceAll(RegExp(r'\.[^.]+$'), '');
    final suggestedFileName =
        '${productId}_${dd}_${mm}_${now.year}_$baseName.jpg';

    return ImageProcessResult(
      bytes: jpegBytes,
      suggestedFileName: suggestedFileName,
      processed: actions.first != 'kept_as_is',
      actions: actions,
      originalSize: originalSize,
      outputSize: jpegBytes.length,
    );
  }

  // ── GPS helper ────────────────────────────────────────────────────────────

  static Future<String> getCurrentLocation() async {
    try {
      // 1. Check if GPS service is on
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('[GPS] Location service disabled');
        return 'Location unavailable';
      }

      // 2. Check / request permission
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        debugPrint('[GPS] Permission denied: $perm');
        return 'Location unavailable';
      }

      // 3. Try last known position first (instant, no warm-up needed)
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        debugPrint(
          '[GPS] Using last known: ${last.latitude}, ${last.longitude}',
        );
        return '${last.latitude.toStringAsFixed(6)}, ${last.longitude.toStringAsFixed(6)}';
      }

      // 4. Fresh fix — give it 15 seconds
      debugPrint('[GPS] Requesting fresh position...');
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.low,
      ).timeout(
        const Duration(seconds: 15),
        onTimeout: () {
          debugPrint('[GPS] Timed out after 15s');
          throw Exception('GPS timeout');
        },
      );

      debugPrint('[GPS] Got position: ${pos.latitude}, ${pos.longitude}');
      return '${pos.latitude.toStringAsFixed(6)}, ${pos.longitude.toStringAsFixed(6)}';
    } catch (e) {
      debugPrint('[GPS] Error: $e');
      return 'Location unavailable';
    }
  }

  static String formatTimestamp(DateTime dt) =>
      DateFormat('dd/MM/yyyy HH:mm').format(dt);
}

// ─── Isolate helpers (compute-safe, no Flutter deps) ─────────────────────────

img.Image? _decodeImage(Uint8List bytes) => img.decodeImage(bytes);

// White background fill (for transparent PNGs — same as JS ctx.fillStyle='#FFFFFF')
img.Image _whiteBackground(img.Image src) {
  final out = img.Image(width: src.width, height: src.height);
  img.fill(out, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(out, src);
  return out;
}

// ── Badge ─────────────────────────────────────────────────────────────────────
// Matches JS addStaffBadge() exactly:
//   padding=10, badgeWidth=250, badgeHeight=80
//   position: bottom-left
//   bg: rgba(0,0,0,0.7)
//   text: white, 12px Arial, lineHeight=16, startY=badgeY+8, textX=badgeX+8
//   Lines: Staff / ID / Time / Location (truncated to 28 chars)

class _BadgeArgs {
  final img.Image image;
  final StaffDetails staff;
  const _BadgeArgs({required this.image, required this.staff});
}

img.Image _addBadge(_BadgeArgs args) {
  final image = img.Image.from(args.image);
  final staff = args.staff;

  const padding = 10;
  const badgeWidth = 250;
  const badgeHeight = 80;

  final badgeX = padding;
  final badgeY = image.height - badgeHeight - padding;

  // Semi-transparent black background (rgba 0,0,0,0.7 → alpha≈178)
  const alpha = 178; // 0.7 * 255
  for (int y = badgeY; y < badgeY + badgeHeight; y++) {
    for (int x = badgeX; x < badgeX + badgeWidth; x++) {
      if (x < 0 || x >= image.width || y < 0 || y >= image.height) continue;
      final src = image.getPixel(x, y);
      final a = alpha / 255;
      final r = ((src.r * (1 - a))).round().clamp(0, 255);
      final g = ((src.g * (1 - a))).round().clamp(0, 255);
      final b = ((src.b * (1 - a))).round().clamp(0, 255);
      image.setPixelRgba(x, y, r, g, b, 255);
    }
  }

  // Text: white
  final white = img.ColorRgb8(255, 255, 255);
  final font = img.arial14; // closest to 12px Arial
  const lineHeight = 16;
  final textX = badgeX + 8;
  int textY = badgeY + 8;

  // Line 1: Staff: {employeeName}
  img.drawString(
    image,
    'Staff: ${staff.employeeName}',
    font: font,
    x: textX,
    y: textY,
    color: white,
  );
  textY += lineHeight;

  // Line 2: ID: {employeeId}
  img.drawString(
    image,
    'ID: ${staff.employeeId}',
    font: font,
    x: textX,
    y: textY,
    color: white,
  );
  textY += lineHeight;

  // Line 3: Time: {timestamp}
  img.drawString(
    image,
    'Time: ${staff.timestamp}',
    font: font,
    x: textX,
    y: textY,
    color: white,
  );
  textY += lineHeight;

  // Line 4: Location (truncated to 28 chars — same as JS)
  var loc = staff.location;
  if (loc.length > 28) loc = '${loc.substring(0, 25)}...';
  img.drawString(
    image,
    'Location: $loc',
    font: font,
    x: textX,
    y: textY,
    color: white,
  );

  return image;
}

// ── Resize + white bg + badge ─────────────────────────────────────────────────

class _ResizeBadgeArgs {
  final img.Image image;
  final int targetSize;
  final StaffDetails staff;
  const _ResizeBadgeArgs({
    required this.image,
    required this.targetSize,
    required this.staff,
  });
}

img.Image _resizeAndBadge(_ResizeBadgeArgs args) {
  final src = args.image;
  final largest = src.width > src.height ? src.width : src.height;
  final factor = largest / args.targetSize;
  final newW = (src.width / factor).round();
  final newH = (src.height / factor).round();

  // White background
  final canvas = img.Image(width: newW, height: newH);
  img.fill(canvas, color: img.ColorRgb8(255, 255, 255));

  // Draw resized image on top
  final resized = img.copyResize(
    src,
    width: newW,
    height: newH,
    interpolation: img.Interpolation.linear,
  );
  img.compositeImage(canvas, resized);

  // Add badge
  return _addBadge(_BadgeArgs(image: canvas, staff: args.staff));
}

// ── Encode ────────────────────────────────────────────────────────────────────

class _EncodeArgs {
  final img.Image image;
  final int quality;
  const _EncodeArgs({required this.image, required this.quality});
}

Uint8List _encodeJpeg(_EncodeArgs args) =>
    Uint8List.fromList(img.encodeJpg(args.image, quality: args.quality));