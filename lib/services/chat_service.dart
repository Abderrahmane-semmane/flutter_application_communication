import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:pointycastle/export.dart' show RSAPublicKey;
import 'package:web_socket_channel/web_socket_channel.dart';

import 'auth_service.dart';
import 'crypto_service.dart';

const maxPhotoBytes = 5 * 1024 * 1024;
const maxTextCharacters = 4000;
const _maxTextBytes = 64 * 1024;

class ChatMessage {
  ChatMessage.text(String value) : text = value, photo = null;
  ChatMessage.photo(Uint8List bytes) : text = null, photo = bytes;

  final String? text;
  final Uint8List? photo;

  Uint8List encode() {
    final body = photo ?? utf8.encode(text!);
    final limit = photo == null ? _maxTextBytes : maxPhotoBytes;
    if (body.isEmpty || body.length > limit) {
      throw const FormatException('Taille de message invalide.');
    }
    return Uint8List(body.length + 1)
      ..[0] = photo == null ? 0 : 1
      ..setRange(1, body.length + 1, body);
  }

  static ChatMessage decode(Uint8List data) {
    if (data.length < 2) throw const FormatException('Message vide.');
    final body = Uint8List.sublistView(data, 1);
    return switch (data.first) {
      0 when body.length <= _maxTextBytes => ChatMessage.text(
        utf8.decode(body),
      ),
      // Le décodeur Web utilisé dans Safari lit parfois tout le tampon.
      1 when body.length <= maxPhotoBytes => ChatMessage.photo(
        Uint8List.fromList(body),
      ),
      _ => throw const FormatException('Format de message invalide.'),
    };
  }
}

class ChatEntry {
  ChatEntry(this.message, {required this.mine}) : time = DateTime.now();

  final ChatMessage message;
  final bool mine;
  final DateTime time;
}

class _Peer {
  _Peer(this.session, this.key);

  final String session;
  final RSAPublicKey key;
}

class ChatService extends ChangeNotifier {
  ChatService(AuthService auth)
    : username = auth.username!,
      _token = auth.token!,
      _uri = Uri.parse(auth.wsUrl),
      _crypto = CryptoService('${auth.wsUrl}|${auth.username}');

  final String username;
  final String _token;
  final Uri _uri;
  final CryptoService _crypto;
  final _peers = <String, Map<String, _Peer>>{};
  final _accounts = <String>{};
  final _history = <String, List<ChatEntry>>{};
  final _unread = <String, int>{};
  final _pending = <String, Completer<bool>>{};
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retry;
  Timer? _connectDeadline;
  bool _closed = false;
  int _nextId = 0;
  int _retryDelay = 1;
  String? _activeContact;

  bool connected = false;
  bool connecting = true;
  String status = 'Préparation de la messagerie…';
  String? receiveError;

  bool isOnline(String peer) => connected && _peers.containsKey(peer);
  List<ChatEntry> history(String peer) => _history[peer] ?? const [];
  int unreadCount(String peer) => _unread[peer] ?? 0;

  void viewContact(String? peer) {
    _activeContact = peer;
    _unread.remove(peer);
  }

  List<String> get contacts => _accounts.toList()
    ..sort((first, second) {
      final a = _history[first]?.last.time.millisecondsSinceEpoch ?? 0;
      final b = _history[second]?.last.time.millisecondsSinceEpoch ?? 0;
      if (a != b) return b.compareTo(a);
      if (isOnline(first) != isOnline(second)) return isOnline(first) ? -1 : 1;
      return first.toLowerCase().compareTo(second.toLowerCase());
    });

  Future<void> start() async {
    try {
      if (!await _crypto.loadKeyPair()) await _crypto.generateKeyPair();
    } catch (_) {
      if (_closed) return;
      connecting = false;
      status = 'Impossible de préparer les clés de chiffrement.';
      notifyListeners();
      return;
    }
    if (!_closed) _connect();
  }

  void _connect() {
    connecting = true;
    status = 'Connexion au serveur local…';
    notifyListeners();

    final socket = WebSocketChannel.connect(
      _uri.replace(queryParameters: {..._uri.queryParameters, 'token': _token}),
    );
    _channel = socket;
    _connectDeadline = Timer(
      const Duration(seconds: 6),
      () => _disconnect(socket),
    );
    Future<void> received = Future.value();
    _subscription = socket.stream.listen(
      (frame) {
        received = received.then((_) async {
          if (_channel != socket) return;
          try {
            await _receive(socket, frame as String);
          } catch (_) {
            if (_channel != socket) return;
            receiveError = 'Un message reçu est illisible.';
            notifyListeners();
          }
        });
      },
      onError: (Object _) => _disconnect(socket),
      onDone: () => _disconnect(socket),
      cancelOnError: true,
    );
    unawaited(_register(socket));
  }

  Future<void> _register(WebSocketChannel socket) async {
    try {
      await socket.ready;
      if (_channel != socket) return;
      _write(socket, {
        'type': 'register_key',
        'public_key': _crypto.encodePublicKey(),
      });
    } catch (_) {
      _disconnect(socket);
    }
  }

  void _disconnect(WebSocketChannel socket) {
    if (_channel != socket) return;
    _channel = null;
    _connectDeadline?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(socket.sink.close());
    _failPending();
    connected = false;
    _peers.clear();
    if (socket.closeCode == 4001) {
      connecting = false;
      status = 'Session expirée · reconnecte-toi';
    } else if (socket.closeCode == 4003) {
      connecting = false;
      status = 'Ce compte est ouvert sur un autre appareil.';
    } else {
      status = 'Serveur indisponible · reconnexion…';
      _retry = Timer(Duration(seconds: _retryDelay), _connect);
      if (_retryDelay < 8) _retryDelay *= 2;
    }
    notifyListeners();
  }

  void _failPending() {
    for (final pending in _pending.values) {
      if (!pending.isCompleted) pending.complete(false);
    }
    _pending.clear();
  }

  Future<void> _receive(WebSocketChannel socket, String frame) async {
    final event = jsonDecode(frame) as Map<String, dynamic>;
    switch (event['type']) {
      case 'welcome':
        _connectDeadline?.cancel();
        _retryDelay = 1;
        _peers.clear();
        _accounts
          ..clear()
          ..addAll(_history.keys)
          ..addAll(
            (event['contacts'] as List? ?? const []).whereType<String>(),
          );
        for (final user in event['users'] as List) {
          _addPeer(user as Map<String, dynamic>);
        }
        connected = true;
        connecting = false;
        status = 'Connecté au réseau local';
      case 'user_joined':
        _addPeer(event);
      case 'device_left':
        final name = event['username'] as String;
        final devices = _peers[name];
        devices?.remove(event['session']);
        if (devices?.isEmpty ?? false) _peers.remove(name);
      case 'user_left':
        _peers.remove(event['username']);
      case 'message_ack':
        _pending.remove(event['id'])?.complete(event['relayed'] == true);
        return;
      case 'message':
        final from = event['from'] as String;
        final id = event['id'] as String;
        final plaintext = await _crypto.decryptMessage(
          event['encrypted_session_key'] as String,
          event['data'] as String,
          messageContext(from, username, id),
        );
        if (_channel != socket) return;
        _record(from, ChatEntry(ChatMessage.decode(plaintext), mine: false));
        if (from != _activeContact) {
          _unread.update(from, (count) => count + 1, ifAbsent: () => 1);
        }
        receiveError = null;
      default:
        return;
    }
    notifyListeners();
  }

  void _addPeer(Map<String, dynamic> profile) {
    final name = profile['username'] as String;
    if (name == username) return;
    _accounts.add(name);
    try {
      final key = _crypto.decodePublicKey(profile['public_key'] as String);
      if (key.modulus?.bitLength != 2048 ||
          key.publicExponent != BigInt.from(65537)) {
        throw const FormatException('Clé publique RSA invalide.');
      }
      final session = profile['session'] as String;
      (_peers[name] ??= {})[session] = _Peer(session, key);
    } on FormatException {
      return;
    } on TypeError {
      return;
    }
  }

  Future<bool> send(String to, ChatMessage message) async {
    final socket = _channel;
    final peers = _peers[to]?.values.toList();
    if (!connected || socket == null || peers == null) return false;
    final Uint8List bytes;
    try {
      bytes = message.encode();
    } on FormatException {
      return false;
    }
    final results = await Future.wait(
      peers.map((peer) => _sendToDevice(socket, to, peer, bytes)),
    );
    if (_closed || !results.contains(true)) return false;
    _record(to, ChatEntry(message, mine: true));
    notifyListeners();
    return true;
  }

  Future<bool> _sendToDevice(
    WebSocketChannel socket,
    String to,
    _Peer peer,
    Uint8List bytes,
  ) async {
    final id = (++_nextId).toString();
    try {
      final encrypted = await _crypto.encryptMessage(
        bytes,
        peer.key,
        messageContext(username, to, id),
      );
      if (_channel != socket || _peers[to]?[peer.session] != peer) return false;
      final ack = _pending[id] = Completer<bool>();
      _write(socket, {
        'type': 'message',
        'to': to,
        'to_session': peer.session,
        'id': id,
        'encrypted_session_key': encrypted.key,
        'data': encrypted.data,
      });
      return await ack.future.timeout(
        const Duration(seconds: 20),
        onTimeout: () => false,
      );
    } catch (_) {
      return false;
    } finally {
      _pending.remove(id);
    }
  }

  void _record(String peer, ChatEntry entry) {
    _accounts.add(peer);
    (_history[peer] ??= []).add(entry);
  }

  static List<int> messageContext(String from, String to, String id) =>
      utf8.encode(jsonEncode([from, to, id]));

  void _write(WebSocketChannel socket, Map<String, Object> message) {
    socket.sink.add(jsonEncode(message));
  }

  @override
  void dispose() {
    _closed = true;
    _retry?.cancel();
    _connectDeadline?.cancel();
    _failPending();
    unawaited(_subscription?.cancel());
    final socket = _channel;
    _channel = null;
    unawaited(socket?.sink.close());
    super.dispose();
  }
}
