// lib/screens/Products/product_audio_player.dart
// Playable audio row used in the product EDIT modal (Media tab).
// Streams through the CORS-enabled PHP proxy so it also works on Flutter Web.
import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// NOTE: edit modal uses the "Product" folder (singular).
const String kProductAudioProxy =
    'https://ni.nativer.in/ac/gamma/crista/api/Product/audio_proxy.php';

String productAudioProxyUrl(String url) =>
    url.startsWith(kProductAudioProxy)
        ? url
        : '$kProductAudioProxy?url=${Uri.encodeQueryComponent(url)}';

/// Only one clip plays at a time.
class _ProductAudioHub {
  static final ValueNotifier<String?> active = ValueNotifier<String?>(null);
}

class ProductAudioTile extends StatefulWidget {
  final String url;
  final String label;
  final Color color;
  final Color background;
  final Color textColor;
  const ProductAudioTile({
    super.key,
    required this.url,
    required this.label,
    this.color = const Color(0xFF3B6FFF),
    this.background = const Color(0xFFF6F8FC),
    this.textColor = const Color(0xFF111318),
  });

  @override
  State<ProductAudioTile> createState() => _ProductAudioTileState();
}

class _ProductAudioTileState extends State<ProductAudioTile> {
  late final String _id = identityHashCode(this).toString();
  AudioPlayer? _player;
  final List<StreamSubscription> _subs = [];
  PlayerState _state = PlayerState.stopped;
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _ProductAudioHub.active.addListener(_onHub);
  }

  void _onHub() {
    if (_ProductAudioHub.active.value != _id && _state == PlayerState.playing) {
      _player?.pause();
    }
  }

  AudioPlayer _ensure() {
    var pl = _player;
    if (pl != null) return pl;
    pl = _player = AudioPlayer();
    _subs.addAll([
      pl.onPlayerStateChanged.listen((s) {
        if (mounted) setState(() => _state = s);
      }),
      pl.onPositionChanged.listen((d) {
        if (mounted) setState(() => _pos = d);
      }),
      pl.onDurationChanged.listen((d) {
        if (mounted) setState(() => _dur = d);
      }),
      pl.onPlayerComplete.listen((_) {
        if (mounted) setState(() => _pos = Duration.zero);
      }),
    ]);
    return pl;
  }

  Future<void> _toggle() async {
    HapticFeedback.selectionClick();
    try {
      if (_state == PlayerState.playing) {
        await _player?.pause();
        return;
      }
      final pl = _ensure();
      _ProductAudioHub.active.value = _id;
      setState(() => _loading = true);
      if (_state == PlayerState.paused) {
        await pl.resume();
      } else {
        try {
          await pl.play(UrlSource(productAudioProxyUrl(widget.url)));
        } catch (_) {
          // Proxy unreachable → direct link (works on mobile).
          await pl.play(UrlSource(widget.url));
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text("Couldn't play this audio"),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString();
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _ProductAudioHub.active.removeListener(_onHub);
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    final playing = _state == PlayerState.playing;
    final total = _dur.inMilliseconds;
    final progress =
        total <= 0 ? 0.0 : (_pos.inMilliseconds / total).clamp(0.0, 1.0);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 2),
      decoration: BoxDecoration(
        color: widget.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: _toggle,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                  child:
                      _loading
                          ? const Padding(
                            padding: EdgeInsets.all(9),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                          : Icon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: widget.textColor,
                      ),
                    ),
                    const Text(
                      'Currently saved',
                      style: TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
                    ),
                  ],
                ),
              ),
              Text(
                '${_fmt(_pos)} / ${_fmt(_dur)}',
                style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: SliderComponentShape.noOverlay,
              activeTrackColor: c,
              inactiveTrackColor: c.withOpacity(0.2),
              thumbColor: c,
            ),
            child: Slider(
              value: progress,
              onChanged:
                  total <= 0
                      ? null
                      : (v) => _player?.seek(
                        Duration(milliseconds: (v * total).round()),
                      ),
            ),
          ),
        ],
      ),
    );
  }
}
