import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

/// Limits on the remote listener for devices that have not signed in or
/// paired yet (SEC-03). They gain no access, but without limits one could
/// open many connections or send one huge message and run the receiving
/// device out of memory.
abstract final class RemoteListenerLimits {
  /// What one connection may send, all messages together, before it signs in.
  /// Sign-in and pairing messages are well under 2 KB.
  static const int preAuthBytes = 16 * 1024;

  /// Connections that have not signed in yet, at once.
  static const int pendingConnections = 8;

  /// The largest single frame, signed in or not. Remote commands are a few
  /// hundred bytes.
  static const int maxFrameBytes = 1024 * 1024;
}

/// The socket under a server-side WebSocket that counts the bytes a device
/// sends until [lift] is called, and drops the connection once they pass
/// [budget]. `dart:io` gathers a whole message before handing it over, so the
/// size has to be checked here, under the WebSocket, not on its messages.
class ByteBudgetSocket extends StreamView<Uint8List> implements Socket {
  ByteBudgetSocket._(this._socket, this._meter, Stream<Uint8List> stream) : super(stream);

  factory ByteBudgetSocket(Socket socket, {required int budget}) {
    final meter = _Meter(budget);
    final counted = socket.transform(
      StreamTransformer<Uint8List, Uint8List>.fromHandlers(
        handleData: (chunk, sink) {
          if (meter.exceeded) return;
          if (!meter.lifted) {
            meter.used += chunk.length;
            if (meter.used > meter.budget) {
              meter.exceeded = true;
              socket.destroy();
              return;
            }
          }
          sink.add(chunk);
        },
      ),
    );
    return ByteBudgetSocket._(socket, meter, counted);
  }

  final Socket _socket;
  final _Meter _meter;

  /// Whether the connection was dropped for sending too much.
  bool get exceeded => _meter.exceeded;

  /// Stops counting: the device has signed in.
  void lift() => _meter.lifted = true;

  @override
  Encoding get encoding => _socket.encoding;

  @override
  set encoding(Encoding value) => _socket.encoding = value;

  @override
  void add(List<int> data) => _socket.add(data);

  @override
  void addError(Object error, [StackTrace? stackTrace]) => _socket.addError(error, stackTrace);

  @override
  Future addStream(Stream<List<int>> stream) => _socket.addStream(stream);

  @override
  Future close() => _socket.close();

  @override
  Future get done => _socket.done;

  @override
  Future flush() => _socket.flush();

  @override
  void write(Object? object) => _socket.write(object);

  @override
  void writeAll(Iterable objects, [String separator = '']) => _socket.writeAll(objects, separator);

  @override
  void writeCharCode(int charCode) => _socket.writeCharCode(charCode);

  @override
  void writeln([Object? object = '']) => _socket.writeln(object);

  @override
  InternetAddress get address => _socket.address;

  @override
  int get port => _socket.port;

  @override
  InternetAddress get remoteAddress => _socket.remoteAddress;

  @override
  int get remotePort => _socket.remotePort;

  @override
  void destroy() => _socket.destroy();

  @override
  bool setOption(SocketOption option, bool enabled) => _socket.setOption(option, enabled);

  @override
  Uint8List getRawOption(RawSocketOption option) => _socket.getRawOption(option);

  @override
  void setRawOption(RawSocketOption option) => _socket.setRawOption(option);
}

class _Meter {
  _Meter(this.budget);

  final int budget;
  int used = 0;
  bool lifted = false;
  bool exceeded = false;
}

const _webSocketGuid = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';

/// Upgrades [request] to a WebSocket the way [WebSocketTransformer.upgrade]
/// does, but on a [ByteBudgetSocket] holding the device to
/// [RemoteListenerLimits.preAuthBytes] until it signs in, with frames capped
/// at [RemoteListenerLimits.maxFrameBytes] and no compression. Answers 400
/// and returns null for a request that isn't a WebSocket upgrade.
Future<({WebSocket socket, ByteBudgetSocket budget})?> upgradeWithByteBudget(
  HttpRequest request, {
  int budget = RemoteListenerLimits.preAuthBytes,
}) async {
  final response = request.response;
  String? key;
  try {
    if (WebSocketTransformer.isUpgradeRequest(request)) key = request.headers.value('Sec-WebSocket-Key');
  } on HttpException {
    key = null; // A header sent twice.
  }
  if (key == null) {
    response.statusCode = HttpStatus.badRequest;
    unawaited(response.close());
    return null;
  }
  final accept = base64Encode(crypto.sha1.convert(utf8.encode('$key$_webSocketGuid')).bytes);
  response
    ..statusCode = HttpStatus.switchingProtocols
    ..headers.add(HttpHeaders.connectionHeader, 'Upgrade')
    ..headers.add(HttpHeaders.upgradeHeader, 'websocket')
    ..headers.add('Sec-WebSocket-Accept', accept);
  response.headers.contentLength = 0;
  final raw = await response.detachSocket();
  final guarded = ByteBudgetSocket(raw, budget: budget);
  final socket = WebSocket.fromUpgradedSocket(
    guarded,
    serverSide: true,
    compression: CompressionOptions.compressionOff,
    maxPayloadLength: RemoteListenerLimits.maxFrameBytes,
  );
  return (socket: socket, budget: guarded);
}
