import 'dart:typed_data';

import 'package:crc32_checksum/crc32_checksum.dart';
import 'package:ecutester/ecu_protocol.dart';
import 'package:ecutester/main.dart';
import 'package:flutter_test/flutter_test.dart';

/// Returns the queued answers, one per request; empty once they run out.
class _FakeConnection implements EcuSerialConnection {
  _FakeConnection(this.answers);

  final List<List<int>> answers;
  var requests = 0;

  @override
  String get portName => 'TEST';

  @override
  Future<Uint8List> requestFrame() async {
    requests++;
    return Uint8List.fromList(answers.isEmpty ? [] : answers.removeAt(0));
  }

  @override
  void dispose() {}
}

List<int> _validPacket() {
  final body = Uint8List(ecuResponseBodyLength);
  final crc = ByteData(4)..setUint32(0, Crc32.calculate(body), Endian.big);
  return [
    ecuResponseBodyLength >> 8,
    ecuResponseBodyLength & 0xff,
    ...body,
    ...crc.buffer.asUint8List(),
  ];
}

void main() {
  test('accepts a port that answers with a valid packet', () async {
    final connection = _FakeConnection([_validPacket()]);
    expect(await probeEcuConnection(connection), isTrue);
    expect(connection.requests, 1);
  });

  test('accepts a valid packet after leftover bytes, split over requests', () {
    final packet = _validPacket();
    final connection = _FakeConnection([
      [0x12, 0x34, ...packet.sublist(0, 700)],
      packet.sublist(700),
    ]);
    expect(probeEcuConnection(connection), completion(isTrue));
  });

  test('rejects a port that does not answer', () async {
    final connection = _FakeConnection([]);
    expect(await probeEcuConnection(connection), isFalse);
    expect(connection.requests, 3);
  });

  test('rejects a packet with a wrong CRC', () async {
    final packet = _validPacket();
    packet[packet.length - 1] ^= 0xff;
    expect(await probeEcuConnection(_FakeConnection([packet])), isFalse);
  });
}
