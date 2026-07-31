import 'dart:convert';
import 'dart:typed_data';

import 'ipc_contract.dart';

/// Thrown when the engine sends bytes that are not a valid v1.0 frame.
///
/// A framing violation means the stream position is no longer trustworthy, so callers close
/// the channel instead of trying to resynchronise.
class FrameProtocolException implements Exception {
  const FrameProtocolException(this.message);

  final String message;

  @override
  String toString() => 'FrameProtocolException: $message';
}

/// Encodes and decodes the `Content-Length` framing from `docs/IPC_CONTRACT.md` §2.2.
abstract final class FrameCodec {
  static const String _contentLength = 'Content-Length';
  static const String _contentType = 'Content-Type';
  static const String _contentTypeValue =
      'application/vnd.winutility.jsonrpc+json; charset=utf-8';

  /// Encodes a JSON-RPC envelope into a single frame.
  static Uint8List encode(Map<String, Object?> envelope) =>
      encodeBytes(utf8.encode(jsonEncode(envelope)));

  /// Encodes an already-serialised payload into a single frame.
  static Uint8List encodeBytes(List<int> payload) {
    if (payload.length > kMaxPayloadBytes) {
      throw FrameProtocolException(
        'Refusing to send a ${payload.length} byte payload; the protocol limit is '
        '$kMaxPayloadBytes.',
      );
    }

    final List<int> header = ascii.encode(
      '$_contentLength: ${payload.length}\r\n'
      '$_contentType: $_contentTypeValue\r\n'
      '\r\n',
    );

    // One buffer, one write: the header and payload must never be split across writes or a
    // slow peer can observe a partial frame.
    final Uint8List frame = Uint8List(header.length + payload.length)
      ..setRange(0, header.length, header)
      ..setRange(header.length, header.length + payload.length, payload);

    return frame;
  }
}

/// Incremental frame decoder.
///
/// A single socket read can deliver half a header, several whole frames, or a frame plus the
/// first byte of the next one, so decoding has to be stateful rather than per-chunk.
class FrameDecoder {
  final BytesBuilder _buffer = BytesBuilder(copy: true);
  Uint8List _pending = Uint8List(0);

  /// Bytes buffered but not yet forming a complete frame. Exposed for diagnostics and tests.
  int get bufferedBytes => _pending.length;

  /// Feeds bytes in and returns every complete payload that became available.
  List<Uint8List> addChunk(List<int> chunk) {
    if (chunk.isEmpty) {
      return const <Uint8List>[];
    }

    _buffer
      ..add(_pending)
      ..add(chunk);
    _pending = _buffer.takeBytes();

    final List<Uint8List> payloads = <Uint8List>[];
    int offset = 0;

    while (true) {
      final int headerEnd = _indexOfHeaderTerminator(_pending, offset);
      if (headerEnd < 0) {
        if (_pending.length - offset > _maxHeaderBytes) {
          throw const FrameProtocolException(
            'Frame header exceeded $_maxHeaderBytes bytes without a CRLFCRLF terminator.',
          );
        }
        break;
      }

      final int contentLength = _parseContentLength(
        ascii.decode(_pending.sublist(offset, headerEnd), allowInvalid: true),
      );

      final int payloadStart = headerEnd + 4;
      if (_pending.length - payloadStart < contentLength) {
        break;
      }

      payloads.add(
        Uint8List.sublistView(_pending, payloadStart, payloadStart + contentLength),
      );
      offset = payloadStart + contentLength;
    }

    _pending = offset == 0
        ? _pending
        : Uint8List.fromList(_pending.sublist(offset));

    return payloads;
  }

  /// Discards buffered bytes.
  ///
  /// Called when a channel is replaced: a half-read frame from a dead session must not be
  /// prepended to the first frame of the next one.
  void reset() {
    _buffer.clear();
    _pending = Uint8List(0);
  }

  /// Decodes a payload into a JSON-RPC envelope.
  static Map<String, Object?> decodeEnvelope(Uint8List payload) {
    final Object? decoded = jsonDecode(utf8.decode(payload));
    if (decoded is! Map<String, Object?>) {
      throw const FrameProtocolException('Frame payload is not a JSON object.');
    }
    return decoded;
  }

  static const int _maxHeaderBytes = 8 * 1024;

  static int _indexOfHeaderTerminator(Uint8List bytes, int from) {
    for (int i = from; i + 3 < bytes.length; i++) {
      if (bytes[i] == 0x0D && bytes[i + 1] == 0x0A && bytes[i + 2] == 0x0D && bytes[i + 3] == 0x0A) {
        return i;
      }
    }
    return -1;
  }

  static int _parseContentLength(String headerBlock) {
    int? contentLength;

    for (final String rawLine in headerBlock.split('\r\n')) {
      final String line = rawLine.trim();
      if (line.isEmpty) {
        continue;
      }

      final int colon = line.indexOf(':');
      if (colon <= 0) {
        throw FrameProtocolException('Malformed frame header line: "$line".');
      }

      final String name = line.substring(0, colon).trim();
      // Unknown headers are ignored so headers can be added in a MINOR contract revision.
      if (name.toLowerCase() != 'content-length') {
        continue;
      }

      final String value = line.substring(colon + 1).trim();
      final int? parsed = int.tryParse(value);
      if (parsed == null || parsed < 0) {
        throw FrameProtocolException(
          'Content-Length "$value" is not a non-negative integer.',
        );
      }
      contentLength = parsed;
    }

    if (contentLength == null) {
      throw const FrameProtocolException(
        'Frame is missing the required Content-Length header.',
      );
    }

    if (contentLength > kMaxPayloadBytes) {
      throw FrameProtocolException(
        'Content-Length $contentLength exceeds the $kMaxPayloadBytes byte limit.',
      );
    }

    return contentLength;
  }
}
