import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:win_utility_ui/core/ipc/frame_codec.dart';
import 'package:win_utility_ui/core/ipc/ipc_contract.dart';

/// The Dart framing implementation has to agree with the .NET one byte for byte. These cases
/// mirror `engine/WinUtility.Tests/FramingTests.cs` so a change on one side fails on both.
void main() {
  group('FrameCodec.encode', () {
    test('emits a Content-Length header matching the UTF-8 byte count', () {
      final Uint8List frame = FrameCodec.encode(<String, Object?>{'a': 'é'});
      final String text = utf8.decode(frame);

      // "é" is two bytes in UTF-8, so the header must say 10, not the 9 characters of the JSON.
      expect(text, startsWith('Content-Length: 10\r\n'));
      expect(text, contains('Content-Type: application/vnd.winutility.jsonrpc+json'));
      expect(text, endsWith('\r\n\r\n{"a":"é"}'));
    });

    test('refuses a payload above the protocol limit', () {
      expect(
        () => FrameCodec.encodeBytes(Uint8List(kMaxPayloadBytes + 1)),
        throwsA(isA<FrameProtocolException>()),
      );
    });
  });

  group('FrameDecoder', () {
    test('decodes a single frame', () {
      final FrameDecoder decoder = FrameDecoder();
      final List<Uint8List> payloads =
          decoder.addChunk(FrameCodec.encode(<String, Object?>{'id': 1}));

      expect(payloads, hasLength(1));
      expect(FrameDecoder.decodeEnvelope(payloads.single), <String, Object?>{'id': 1});
    });

    test('decodes several frames delivered in one chunk', () {
      final FrameDecoder decoder = FrameDecoder();
      final BytesBuilder builder = BytesBuilder()
        ..add(FrameCodec.encode(<String, Object?>{'id': 1}))
        ..add(FrameCodec.encode(<String, Object?>{'id': 2}))
        ..add(FrameCodec.encode(<String, Object?>{'id': 3}));

      final List<Uint8List> payloads = decoder.addChunk(builder.takeBytes());

      expect(
        payloads.map(FrameDecoder.decodeEnvelope).map((Map<String, Object?> e) => e['id']),
        <int>[1, 2, 3],
      );
    });

    test('reassembles a frame delivered one byte at a time', () {
      // The worst case a real pipe can produce, and the case a per-chunk parser gets wrong.
      final FrameDecoder decoder = FrameDecoder();
      final Uint8List frame = FrameCodec.encode(<String, Object?>{
        'method': 'engine.ping',
        'params': <String, Object?>{'nonce': 'abc'},
      });

      final List<Uint8List> collected = <Uint8List>[];
      for (int i = 0; i < frame.length; i++) {
        collected.addAll(decoder.addChunk(<int>[frame[i]]));
      }

      expect(collected, hasLength(1));
      expect(FrameDecoder.decodeEnvelope(collected.single)['method'], 'engine.ping');
    });

    test('handles a chunk that ends mid-header and mid-payload', () {
      final FrameDecoder decoder = FrameDecoder();
      final Uint8List a = FrameCodec.encode(<String, Object?>{'id': 1, 'pad': 'xxxxxxxxxx'});
      final Uint8List b = FrameCodec.encode(<String, Object?>{'id': 2});
      final Uint8List combined = Uint8List.fromList(<int>[...a, ...b]);

      // Split at a point that lands inside the second frame's header.
      final int split = a.length + 8;
      expect(decoder.addChunk(combined.sublist(0, split)), hasLength(1));
      expect(decoder.addChunk(combined.sublist(split)), hasLength(1));
    });

    test('ignores unknown headers, which is what makes MINOR revisions safe', () {
      final FrameDecoder decoder = FrameDecoder();
      final List<int> frame = <int>[
        ...ascii.encode(
          'Content-Length: 8\r\nX-Future: whatever\r\nContent-Type: application/json\r\n\r\n',
        ),
        ...utf8.encode('{"ok":1}'),
      ];

      final List<Uint8List> payloads = decoder.addChunk(frame);
      expect(FrameDecoder.decodeEnvelope(payloads.single), <String, Object?>{'ok': 1});
    });

    test('accepts case-insensitive header names', () {
      final FrameDecoder decoder = FrameDecoder();
      final List<int> frame = <int>[
        ...ascii.encode('content-LENGTH: 2\r\n\r\n'),
        ...utf8.encode('{}'),
      ];

      expect(decoder.addChunk(frame), hasLength(1));
    });

    test('preserves multi-byte characters across a split payload', () {
      final FrameDecoder decoder = FrameDecoder();
      const Map<String, Object?> envelope = <String, Object?>{
        'path': r'C:\Users\日本語\Ordner ü\📁',
      };
      final Uint8List frame = FrameCodec.encode(envelope);

      // Split inside the multi-byte sequence.
      final int split = frame.length - 5;
      expect(decoder.addChunk(frame.sublist(0, split)), isEmpty);

      final List<Uint8List> payloads = decoder.addChunk(frame.sublist(split));
      expect(FrameDecoder.decodeEnvelope(payloads.single), envelope);
    });

    test('rejects a missing Content-Length', () {
      final FrameDecoder decoder = FrameDecoder();
      expect(
        () => decoder.addChunk(ascii.encode('Content-Type: application/json\r\n\r\n{}')),
        throwsA(isA<FrameProtocolException>()),
      );
    });

    test('rejects a non-numeric Content-Length', () {
      final FrameDecoder decoder = FrameDecoder();
      expect(
        () => decoder.addChunk(ascii.encode('Content-Length: banana\r\n\r\n{}')),
        throwsA(isA<FrameProtocolException>()),
      );
    });

    test('rejects a Content-Length above the protocol limit', () {
      final FrameDecoder decoder = FrameDecoder();
      expect(
        () => decoder.addChunk(ascii.encode('Content-Length: ${kMaxPayloadBytes + 1}\r\n\r\n')),
        throwsA(isA<FrameProtocolException>()),
      );
    });

    test('rejects a header block that never terminates', () {
      final FrameDecoder decoder = FrameDecoder();
      expect(
        () => decoder.addChunk(ascii.encode('x' * (8 * 1024 + 64))),
        throwsA(isA<FrameProtocolException>()),
      );
    });

    test('buffers an incomplete payload rather than emitting it', () {
      final FrameDecoder decoder = FrameDecoder();
      final Uint8List frame = FrameCodec.encode(<String, Object?>{'id': 1, 'pad': 'y' * 100});

      expect(decoder.addChunk(frame.sublist(0, frame.length - 10)), isEmpty);
      expect(decoder.bufferedBytes, greaterThan(0));
      expect(decoder.addChunk(frame.sublist(frame.length - 10)), hasLength(1));
    });

    test('round-trips a payload larger than a typical socket read', () {
      final FrameDecoder decoder = FrameDecoder();
      final Map<String, Object?> envelope = <String, Object?>{'payload': 'a' * (512 * 1024)};
      final Uint8List frame = FrameCodec.encode(envelope);

      final List<Uint8List> collected = <Uint8List>[];
      const int chunkSize = 64 * 1024;
      for (int offset = 0; offset < frame.length; offset += chunkSize) {
        collected.addAll(
          decoder.addChunk(
            frame.sublist(offset, (offset + chunkSize).clamp(0, frame.length)),
          ),
        );
      }

      expect(FrameDecoder.decodeEnvelope(collected.single), envelope);
    });

    test('rejects a payload that is not a JSON object', () {
      expect(
        () => FrameDecoder.decodeEnvelope(Uint8List.fromList(utf8.encode('[1,2,3]'))),
        throwsA(isA<FrameProtocolException>()),
      );
    });
  });
}
