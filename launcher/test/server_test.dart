import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:athlon_launcher/server.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _reply(Uint8List header) {
  final name = utf8.encode('Athlon City');
  return Uint8List.fromList([
    ...header,
    0,
    7,
    0,
    24,
    0,
    name.length,
    0,
    0,
    0,
    ...name,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
  ]);
}

void main() {
  test('validates client schemes and builds the documented join URL', () {
    const settings = ServerSettings(
      host: 'play.example.com',
      port: 7777,
      clientScheme: 'samp',
    );
    expect(settings.joinUri.toString(), 'samp://play.example.com:7777');
    expect(ServerSettings.validScheme('https'), isFalse);
    expect(ServerSettings.validScheme('samp://'), isFalse);
    expect(ServerSettings.validHost('play.example.com:7777'), isFalse);
  });

  test('rejects truncated replies and mismatched query headers', () {
    final header = ServerInfo.request(InternetAddress.loopbackIPv4, 7777);
    final reply = _reply(header);
    expect(
      ServerInfo.parse(Uint8List.sublistView(reply, 0, 22), header),
      isNull,
    );
    reply[10] = 0;
    expect(ServerInfo.parse(reply, header), isNull);
  });

  test('queries a server and returns its name and player counts', () async {
    final socket = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(socket.close);
    final sub = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final request = socket.receive()!;
      expect(
        request.data,
        ServerInfo.request(InternetAddress.loopbackIPv4, socket.port),
      );
      socket.send(_reply(request.data), request.address, request.port);
    });
    addTearDown(sub.cancel);

    final info = await ServerInfo.query(
      ServerSettings(host: '127.0.0.1', port: socket.port, clientScheme: ''),
    );
    expect(info?.name, 'Athlon City');
    expect(info?.players, 7);
    expect(info?.capacity, 24);
    expect(info?.passwordRequired, isFalse);
  });
}
