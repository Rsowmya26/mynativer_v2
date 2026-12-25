// lib/screens/Products/product_icon_slots.dart
// Up to 4 icons per product.
//   slot 1 -> PID_00023.png      (same as before)
//   slot 2 -> PID_00023_2.png
//   slot 3 -> PID_00023_3.png
//   slot 4 -> PID_00023_4.png
// The same "slot id" is used for upload AND for the proxy URL.
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';

const int kMaxProductIcons = 4;

/// slot is 1-based (1..4). Slot 1 = plain product id.
String productIconSlotId(String productId, int slot) =>
    slot <= 1 ? productId : '${productId}_$slot';

// ── Cache busting ───────────────────────────────────────────────────────
// The icon URL is the same before and after an upload, so Flutter / the
// browser keep showing the OLD picture. After every upload we call
// markProductIconsChanged(): it clears Flutter's image cache and adds
// "&v=<time>" to every icon URL so the new file is downloaded.
int _iconVersion = 0;
int get productIconVersion => _iconVersion;

void markProductIconsChanged() {
  _iconVersion = DateTime.now().millisecondsSinceEpoch;
  final cache = PaintingBinding.instance.imageCache;
  cache.clear();
  cache.clearLiveImages();
}

/// Proxy URL for a slot id (PID_00023 / PID_00023_2 ...) with cache-buster.
String productIconUrl(String slotId, {String extension = 'png'}) {
  final url = ApiService.productIconProxyUrl(slotId, extension: extension);
  return _iconVersion == 0 ? url : '$url&v=$_iconVersion';
}

// ── Known icon files (API field `product_image`) ───────────────────────────
// Both product APIs return the saved icon file names, e.g.
//   "product_image": ["PID_01245.png", "PID_01245_2.png"]
// When that list is known we request ONLY those files, so there are no
// failed png / jpg guesses for icons that do not exist.
// `null` list  = the API did not send the key (old behaviour: try png, jpg).
// empty list   = product has no icon -> nothing is requested at all.

String _imgBase(String f) {
  var s = f.trim();
  final q = s.indexOf('?');
  if (q >= 0) s = s.substring(0, q);
  final slash = s.lastIndexOf('/');
  if (slash >= 0) s = s.substring(slash + 1);
  return s;
}

String _imgStem(String f) {
  final b = _imgBase(f);
  final d = b.lastIndexOf('.');
  return d <= 0 ? b : b.substring(0, d);
}

/// Extension of a saved file name ("png" when it has none).
String productImageExt(String f) {
  final b = _imgBase(f);
  final d = b.lastIndexOf('.');
  return d <= 0 || d == b.length - 1 ? 'png' : b.substring(d + 1).toLowerCase();
}

/// Reads `product_image` from an API json. Returns null when the key is
/// missing (so callers fall back to the old png/jpg guessing).
List<String>? parseProductImageFiles(dynamic raw) {
  if (raw == null) return null;
  Iterable<dynamic>? items;
  if (raw is List) {
    items = raw;
  } else if (raw is String) {
    final s = raw.trim();
    if (s.isEmpty || s.toLowerCase() == 'null') return const [];
    items = s.split(',');
  }
  if (items == null) return null;
  return items
      .map((e) {
        if (e is Map) {
          return (e['filename'] ??
                  e['file_name'] ??
                  e['url'] ??
                  e['file_url'] ??
                  e['path'] ??
                  e['file'] ??
                  e['name'] ??
                  '')
              .toString();
        }
        return e?.toString() ?? '';
      })
      .map(_imgBase)
      .where((e) => e.isNotEmpty && e.toLowerCase() != 'null')
      .toList();
}

/// The saved file for a slot id (PID_00023 / PID_00023_2 ...), or null.
/// Prefers .png when several types exist.
String? productImageFileFor(List<String> files, String slotId) {
  final want = slotId.toLowerCase();
  String? found;
  for (final f in files) {
    if (_imgStem(f).toLowerCase() != want) continue;
    if (productImageExt(f) == 'png') return f;
    found ??= f;
  }
  return found;
}

/// Name (without extension) of the icon already saved in [slot], taken from
/// the product's `product_image` list, e.g. "PID_01245_2". null when that slot
/// has no icon yet (or the list is unknown) -> nothing is sent as the old name.
String? existingIconName(List<String>? files, String productId, int slot) {
  if (files == null) return null;
  final f = productImageFileFor(files, productIconSlotId(productId, slot));
  return f == null ? null : _imgStem(f);
}

/// Proxy URL for an exact saved file name (with cache-buster).
String productIconFileUrl(String fileName) {
  final url = ApiService.productIconProxyUrl(
    _imgStem(fileName),
    extension: productImageExt(fileName),
  );
  return _iconVersion == 0 ? url : '$url&v=$_iconVersion';
}

/// File list after a successful PNG upload to [slot] (keeps `null` = unknown).
List<String>? withUploadedIcon(List<String>? files, String productId, int slot) {
  if (files == null) return null;
  final id = productIconSlotId(productId, slot).toLowerCase();
  return [
    ...files.where((f) => _imgStem(f).toLowerCase() != id),
    productIconSlotFileName(productId, slot),
  ];
}

/// File name sent with the upload, e.g. PID_00023_2.png
String productIconSlotFileName(String productId, int slot) =>
    '${productIconSlotId(productId, slot)}.png';

/// Shows the icon saved on the server for one slot.
/// Slot 1 tries png then jpg (old icons); slots 2-4 are png only.
/// Shows a small "+" tile when nothing is saved there.
class ProductIconSlotImage extends StatefulWidget {
  final String productId;
  final int slot;
  final double size;
  final int refreshKey;

  /// Saved file names from `product_image`. null = unknown (old behaviour).
  final List<String>? imageFiles;
  const ProductIconSlotImage({
    super.key,
    required this.productId,
    required this.slot,
    this.size = 64,
    this.refreshKey = 0,
    this.imageFiles,
  });

  @override
  State<ProductIconSlotImage> createState() => _ProductIconSlotImageState();
}

class _ProductIconSlotImageState extends State<ProductIconSlotImage> {
  int _stage = 0;
  int _seenVersion = productIconVersion;

  @override
  void didUpdateWidget(covariant ProductIconSlotImage old) {
    super.didUpdateWidget(old);
    if (old.productId != widget.productId ||
        old.slot != widget.slot ||
        old.refreshKey != widget.refreshKey) {
      _stage = 0;
    }
  }

  int get _maxStage => widget.slot == 1 ? 2 : 1;

  Widget _empty() => Center(
    child: Icon(
      Icons.add_photo_alternate_outlined,
      size: widget.size * 0.4,
      color: const Color(0xFF9AA3B5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_seenVersion != productIconVersion) {
      _seenVersion = productIconVersion;
      _stage = 0; // retry after a new upload
    }
    final known = widget.imageFiles;
    if (known != null) {
      // File list known -> one request for a file that exists, none otherwise.
      final file = productImageFileFor(
        known,
        productIconSlotId(widget.productId, widget.slot),
      );
      if (file == null) return _empty();
      final fileUrl = productIconFileUrl(file);
      return Image.network(
        fileUrl,
        key: ValueKey('$fileUrl-${widget.refreshKey}'),
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => _empty(),
      );
    }
    if (_stage >= _maxStage) return _empty();
    final ext = _stage == 0 ? 'png' : 'jpg';
    final url = productIconUrl(
      productIconSlotId(widget.productId, widget.slot),
      extension: ext,
    );
    return Image.network(
      url,
      key: ValueKey('$url-${widget.refreshKey}'),
      width: widget.size,
      height: widget.size,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stack) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _stage++);
        });
        return _empty();
      },
    );
  }
}

/// Row of 4 icon tiles used in the Add / Edit product forms.
/// [picked] holds the newly chosen bytes per slot (index 0 = icon 1).
/// [existingProductId] is set when editing so saved icons are shown.
class ProductIconSlotsPicker extends StatelessWidget {
  final List<Uint8List?> picked;
  final String? existingProductId;

  /// Saved icon file names (`product_image`) of the product being edited.
  final List<String>? existingImages;
  final bool readOnly;
  final void Function(int slot) onPick;
  final void Function(int slot) onClear;

  const ProductIconSlotsPicker({
    super.key,
    required this.picked,
    required this.onPick,
    required this.onClear,
    this.existingProductId,
    this.existingImages,
    this.readOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Same width for all 4 tiles: Expanded + fixed 8px gaps between.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (int i = 0; i < kMaxProductIcons; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _tile(i + 1, picked[i])),
              ],
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Up to 4 icons · PNG only · max 2 MB each',
            style: TextStyle(fontSize: 11.5, color: Color(0xFF6B7280)),
          ),
        ],
      ),
    );
  }

  Widget _tile(int slot, Uint8List? bytes) {
    return Column(
      children: [
        GestureDetector(
          onTap: readOnly ? null : () => onPick(slot),
          child: AspectRatio(
            aspectRatio: 1,
            child: LayoutBuilder(
              builder: (context, c) {
                return Stack(
                  children: [
                    Positioned.fill(
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F6FA),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color:
                                bytes != null
                                    ? const Color(0xFF3B6FFF)
                                    : const Color(0xFFE3E7EF),
                            width: bytes != null ? 1.6 : 1,
                          ),
                        ),
                        child:
                            bytes != null
                                ? Image.memory(bytes, fit: BoxFit.cover)
                                : (existingProductId != null
                                    ? ProductIconSlotImage(
                                      productId: existingProductId!,
                                      slot: slot,
                                      size: c.maxWidth,
                                      imageFiles: existingImages,
                                    )
                                    : Center(
                                      child: Icon(
                                        Icons.add_photo_alternate_outlined,
                                        size: c.maxWidth * 0.4,
                                        color: const Color(0xFF9AA3B5),
                                      ),
                                    )),
                      ),
                    ),
                    if (bytes != null && !readOnly)
                      Positioned(
                        top: 2,
                        right: 2,
                        child: GestureDetector(
                          onTap: () => onClear(slot),
                          child: Container(
                            width: 20,
                            height: 20,
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Icon $slot',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Color(0xFF6B7280),
          ),
        ),
      ],
    );
  }
}
