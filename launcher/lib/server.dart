import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

class ServerSettings {
  const ServerSettings({
    required this.host,
    required this.port,
    required this.clientScheme,
  });

  static const _key = 'server_settings';
  static final hostPattern = RegExp(
    r'^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)*[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$',
  );
  static final schemePattern = RegExp(r'^[a-z][a-z0-9+.-]{1,31}$');
  static const _reservedSchemes = {
    'android-app',
    'content',
    'file',
    'ftp',
    'http',
    'https',
    'intent',
    'javascript',
    'mailto',
    'market',
    'sms',
    'tel',
  };

  final String host;
  final int port;
  final String clientScheme;

  bool get isConfigured => host.isNotEmpty && port >= 1 && port <= 65535;
  String get address => '$host:$port';
  Uri? get joinUri => isConfigured && clientScheme.isNotEmpty
      ? Uri(scheme: clientScheme, host: host, port: port)
      : null;

  static bool validHost(String host) =>
      host.length <= 253 && hostPattern.hasMatch(host);

  static bool validScheme(String scheme) =>
      scheme.isEmpty ||
      (schemePattern.hasMatch(scheme) && !_reservedSchemes.contains(scheme));

  static Future<ServerSettings> load() async {
    const defaults = ServerSettings(
      host: String.fromEnvironment('SERVER_HOST'),
      port: int.fromEnvironment('SERVER_PORT', defaultValue: 7777),
      clientScheme: String.fromEnvironment('CLIENT_SCHEME'),
    );
    final raw = await SharedPreferencesAsync().getString(_key);
    if (raw == null) return defaults;

    try {
      final saved = jsonDecode(raw);
      if (saved
          case {
            'host': final String host,
            'port': final int port,
            'scheme': final String scheme,
          }
          when validHost(host) &&
              port >= 1 &&
              port <= 65535 &&
              validScheme(scheme)) {
        return ServerSettings(host: host, port: port, clientScheme: scheme);
      }
    } on FormatException {
      return defaults;
    }
    return defaults;
  }

  Future<void> save() => SharedPreferencesAsync().setString(
    _key,
    jsonEncode({'host': host, 'port': port, 'scheme': clientScheme}),
  );
}

class ServerInfo {
  const ServerInfo({
    required this.name,
    required this.players,
    required this.capacity,
    required this.passwordRequired,
  });

  final String name;
  final int players;
  final int capacity;
  final bool passwordRequired;

  /// Encodes the open.mp/SA-MP IPv4 server info query.
  static Uint8List request(InternetAddress ip, int port) => Uint8List.fromList([
    ...ascii.encode('SAMP'),
    ...ip.rawAddress,
    port & 0xff,
    port >> 8,
    0x69,
  ]);

  static ServerInfo? parse(Uint8List packet, Uint8List expectedHeader) {
    const nameStart = 20;
    if (packet.length < nameStart || expectedHeader.length != 11) return null;
    for (var i = 0; i < expectedHeader.length; i++) {
      if (packet[i] != expectedHeader[i]) return null;
    }
    final bytes = ByteData.sublistView(packet);
    final nameLength = bytes.getUint32(16, Endian.little);
    if (nameLength > packet.length - nameStart) return null;
    final rawName = packet.sublist(nameStart, nameStart + nameLength);
    final decoded = utf8.decode(rawName, allowMalformed: true);

    return ServerInfo(
      name: decoded.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ').trim(),
      players: bytes.getUint16(12, Endian.little),
      capacity: bytes.getUint16(14, Endian.little),
      passwordRequired: packet[11] != 0,
    );
  }

  static Future<ServerInfo?> query(ServerSettings server) async {
    const timeout = Duration(seconds: 3);
    RawDatagramSocket? socket;
    try {
      final addresses = await InternetAddress.lookup(
        server.host,
        type: InternetAddressType.IPv4,
      ).timeout(timeout);
      if (addresses.isEmpty) return null;
      final ip = addresses.first;
      final packet = request(ip, server.port);
      final connection = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        0,
      );
      socket = connection;
      final reply = connection
          .where((event) => event == RawSocketEvent.read)
          .map((_) => connection.receive())
          .where(
            (datagram) =>
                datagram != null &&
                datagram.address == ip &&
                datagram.port == server.port,
          )
          .cast<Datagram>()
          .map((datagram) => parse(datagram.data, packet))
          .firstWhere((info) => info != null, orElse: () => null);
      connection.send(packet, ip, server.port);
      return await reply.timeout(timeout);
    } on SocketException {
      return null;
    } on TimeoutException {
      return null;
    } finally {
      socket?.close();
    }
  }
}
