// lib/widgets/ProductIcon.dart
//
// Load order:
//   1. Try PNG  → product_icon_proxy.php?image_path=products/<id>.png
//   2. On error → Try JPG  → product_icon_proxy.php?image_path=products/<id>.jpg
//   3. On error → Show default placeholder icon
//
// Max 2 HTTP requests per product. Once _failed = true, zero more requests.

import 'package:flutter/material.dart';
import '../services/api_service.dart';

class ProductIcon extends StatefulWidget {
  final String productId;
  final double width;
  final double height;
  final BoxFit fit;

  const ProductIcon({
    super.key,
    required this.productId,
    this.width = 44,
    this.height = 44,
    this.fit = BoxFit.cover,
  });

  @override
  State<ProductIcon> createState() => _ProductIconState();
}

class _ProductIconState extends State<ProductIcon> {
  // 0 = trying PNG, 1 = trying JPG, 2 = all failed → show placeholder
  int _stage = 0;

  String get _currentUrl {
    if (_stage == 0) {
      return ApiService.productIconProxyUrl(widget.productId, extension: 'png');
    }
    return ApiService.productIconProxyUrl(widget.productId, extension: 'jpg');
  }

  void _onError() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _stage++);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Stage 2 = both PNG and JPG failed → show placeholder, zero more requests
    if (_stage >= 2) return _placeholder();

    return Image.network(
      _currentUrl,
      key: ValueKey(_currentUrl), // force rebuild when URL changes
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      // ✅ On 404 or any error: advance to next stage (PNG→JPG→placeholder)
      errorBuilder: (context, error, stackTrace) {
        _onError();
        return _placeholder();
      },
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return SizedBox(
          width: widget.width,
          height: widget.height,
          child: Center(
            child: SizedBox(
              width: widget.width * 0.35,
              height: widget.height * 0.35,
              child: const CircularProgressIndicator(
                strokeWidth: 1.5,
                color: Color(0xFF7C3AED),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _placeholder() => Container(
    width: widget.width,
    height: widget.height,
    decoration: BoxDecoration(
      color: const Color(0xFFF0F2F7),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Icon(
      Icons.image_not_supported_outlined,
      size: widget.width * 0.45,
      color: const Color(0xFF9CA3AF),
    ),
  );
}
