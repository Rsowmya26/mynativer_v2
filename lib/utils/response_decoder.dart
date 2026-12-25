// lib/utils/response_decoder.dart
import 'dart:convert';

import 'package:archive/archive.dart';

/// Unpacks a compressed API response (base64 text -> gzip bytes -> UTF-8 JSON).
/// Plain responses are returned unchanged, so old APIs keep working.
dynamic decodeApiResponse(dynamic res) {
  if (res is! Map) return res;

  // The wrapper normally sits under "content"; top level is accepted too.
  final content = res['content'];
  final inContent = content is Map && content['compressed'] == true;
  final Map wrapper = inContent ? content : res;

  if (wrapper['encrypted'] == true) {
    throw const FormatException('Encrypted responses are not supported yet');
  }
  if (wrapper['compressed'] != true) return res;

  if (wrapper['compression_type'] != 'gzip' ||
      wrapper['encoding'] != 'base64') {
    throw FormatException(
      'Unsupported response format: '
      '${wrapper['compression_type']} / ${wrapper['encoding']}',
    );
  }

  final packed = base64Decode(wrapper['data'] as String);

  // The server labels the data "gzip" but currently sends zlib (starts 78 9C).
  // Real gzip starts 1F 8B, so check the bytes and accept either.
  final isGzip = packed.length > 2 && packed[0] == 0x1f && packed[1] == 0x8b;
  final bytes =
      isGzip
          ? GZipDecoder().decodeBytes(packed)
          : ZLibDecoder().decodeBytes(packed);
  final decoded = jsonDecode(utf8.decode(bytes));

  if (!inContent) return decoded;

  // The decoded text is normally the whole response: {"content": {...}}.
  final outer = Map<String, dynamic>.from(res);
  if (decoded is Map && decoded.containsKey('content')) {
    return <String, dynamic>{...outer, ...decoded};
  }
  return <String, dynamic>{...outer, 'content': decoded};
}
