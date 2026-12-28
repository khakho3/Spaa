import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'game_session.dart';

class GameServerException implements Exception {
  const GameServerException(this.message);

  final String message;

  @override
  String toString() => message;
}

class GameServerService implements GameSession {
  GameServerService({String? serverUrl})
    : _serverUrl = serverUrl ?? _configuredServerUrl;

  static const _configuredServerUrl = String.fromEnvironment(
    'GAME_SERVER_URL',
    defaultValue: 'https://my-spa-game.duckdns.org',
  );

  final String _serverUrl;
  final StreamController<Map<String, dynamic>> _stateController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<String> _roomClosedController =
      StreamController<String>.broadcast();
  io.Socket? _socket;
  String? _roomCode;
  Map<String, dynamic>? _currentState;

  Stream<Map<String, dynamic>> get states => _stateController.stream;
  @override
  Stream<String> get roomClosures => _roomClosedController.stream;
  Map<String, dynamic>? get currentState => _currentState;

  Future<void> connect() async {
    if (_socket?.connected == true) return;

    final auth = Supabase.instance.client.auth;
    var session = auth.currentSession;
    if (session == null || session.accessToken.isEmpty) {
      throw const GameServerException('Sign in before joining an online game.');
    }

    final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (session.expiresAt != null && session.expiresAt! <= nowSeconds + 60) {
      try {
        session = (await auth.refreshSession()).session ?? auth.currentSession;
      } catch (_) {
        throw const GameServerException(
          'Your sign-in has expired. Sign out, then sign in again.',
        );
      }
    }
    var token = session?.accessToken;
    if (token == null || token.isEmpty) {
      throw const GameServerException(
        'Your sign-in has expired. Sign in again.',
      );
    }

    try {
      await _connectSocket(token);
    } on GameServerException catch (error) {
      if (!_looksLikeAuthError(error.message)) rethrow;
      try {
        final refreshed = await auth.refreshSession();
        final newToken = refreshed.session?.accessToken;
        if (newToken == null || newToken.isEmpty || newToken == token) {
          rethrow;
        }
        token = newToken;
        await _connectSocket(token);
      } on GameServerException {
        rethrow;
      } catch (_) {
        throw const GameServerException(
          'The server could not verify this sign-in. Sign out, then sign in again.',
        );
      }
    }
  }

  Future<void> _connectSocket(String token) async {
    final connected = Completer<void>();
    final socket = io.io(
      _serverUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'accessToken': token})
          .disableAutoConnect()
          .enableForceNew()
          .build(),
    );
    _socket = socket;

    socket.onConnect((_) {
      if (!connected.isCompleted) connected.complete();
      final roomCode = _roomCode;
      if (roomCode != null) {
        _request('join_room', {'roomCode': roomCode})
            .then((response) {
              final state = response['state'];
              if (state is Map) _publishState(Map<String, dynamic>.from(state));
            })
            .catchError((Object _) {});
      }
    });
    socket.onConnectError((error) {
      if (!connected.isCompleted) {
        connected.completeError(
          GameServerException(_socketErrorMessage(error)),
        );
      }
    });
    socket.on('room_state', (dynamic data) {
      if (data is Map) _publishState(Map<String, dynamic>.from(data));
    });
    socket.on('room_closed', (dynamic data) {
      if (data is Map && data['roomCode'] is String) {
        _roomClosedController.add(data['roomCode'] as String);
      }
    });
    socket.connect();

    try {
      await connected.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () => throw const GameServerException(
          'The game server did not respond. Check the connection and try again.',
        ),
      );
    } catch (_) {
      socket.dispose();
      if (identical(_socket, socket)) _socket = null;
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createRoom(
    int targetScore, {
    int maxPlayers = 2,
    String scoringMode = 'INDIVIDUAL',
    bool includeAceOfSpades = false,
    int turnTimerSeconds = 12,
  }) async {
    final response = await _request('create_room', {
      'targetScore': targetScore,
      'maxPlayers': maxPlayers,
      'scoringMode': scoringMode,
      'includeAceOfSpades': includeAceOfSpades,
      'turnTimerSeconds': turnTimerSeconds,
    });
    _roomCode = response['roomCode'] as String?;
    final state = response['state'];
    if (state is Map) _publishState(Map<String, dynamic>.from(state));
    return response;
  }

  Future<Map<String, dynamic>> joinRoom(String roomCode) async {
    final normalizedCode = roomCode.trim().toUpperCase();
    final response = await _request('join_room', {'roomCode': normalizedCode});
    _roomCode = response['roomCode'] as String? ?? normalizedCode;
    final state = response['state'];
    if (state is Map) _publishState(Map<String, dynamic>.from(state));
    return response;
  }

  Future<Map<String, dynamic>> previewRoom(String roomCode) async {
    final normalizedCode = roomCode.trim().toUpperCase();
    final response = await _request('preview_room', {
      'roomCode': normalizedCode,
    });
    final preview = response['preview'];
    if (preview is! Map) {
      throw const GameServerException(
        'The server returned an invalid table preview.',
      );
    }
    return Map<String, dynamic>.from(preview);
  }

  Future<void> chooseSeat(int seatIndex) async {
    final roomCode = _roomCode;
    if (roomCode == null) {
      throw const GameServerException('Join a room before choosing a seat.');
    }
    await _request('choose_seat', {
      'roomCode': roomCode,
      'seatIndex': seatIndex,
    });
  }

  Future<void> setScoringMode(String scoringMode) async {
    final roomCode = _roomCode;
    if (roomCode == null) {
      throw const GameServerException(
        'Join a room before changing the table mode.',
      );
    }
    await _request('set_scoring_mode', {
      'roomCode': roomCode,
      'scoringMode': scoringMode,
    });
  }

  Future<void> startRoom() async {
    final roomCode = _roomCode;
    if (roomCode == null) {
      throw const GameServerException('Join a room before starting the game.');
    }
    await _request('start_room', {'roomCode': roomCode});
  }

  @override
  Future<void> closeRoom() async {
    final roomCode = _roomCode;
    if (roomCode == null) {
      throw const GameServerException('Join a table before closing it.');
    }
    await _request('close_room', {'roomCode': roomCode});
    _roomCode = null;
  }

  @override
  Future<void> leaveRoom() async {
    final roomCode = _roomCode;
    if (roomCode == null) {
      throw const GameServerException('Join a table before leaving it.');
    }
    await _request('leave_room', {'roomCode': roomCode});
    _roomCode = null;
  }

  Future<Map<String, dynamic>> quickMatchAgainstAi(
    int targetScore, {
    int playerCount = 2,
    String scoringMode = 'INDIVIDUAL',
    String aiDifficulty = 'STREET_PRO',
    bool includeAceOfSpades = false,
  }) async {
    final response = await _request('quick_match_ai', {
      'targetScore': targetScore,
      'playerCount': playerCount,
      'scoringMode': scoringMode,
      'aiDifficulty': aiDifficulty,
      'includeAceOfSpades': includeAceOfSpades,
    });
    _roomCode = response['roomCode'] as String?;
    final state = response['state'];
    if (state is Map) _publishState(Map<String, dynamic>.from(state));
    return response;
  }

  Future<void> playCard(String cardId, {String? boardId}) async {
    final roomCode = _roomCode;
    if (roomCode == null) {
      throw const GameServerException('Join a room before playing a card.');
    }
    await _request('play_card', {
      'roomCode': roomCode,
      'cardId': cardId,
      if (boardId != null) 'boardId': boardId,
    });
  }

  Future<void> cutDeck(int? cutCount) async {
    final roomCode = _roomCode;
    if (roomCode == null) {
      throw const GameServerException('Join a room before cutting the deck.');
    }
    await _request('cut_deck', {'roomCode': roomCode, 'cutCount': cutCount});
  }

  Future<void> reassembleDeck() async {
    final roomCode = _roomCode;
    if (roomCode == null) {
      throw const GameServerException(
        'Join a room before reassembling the deck.',
      );
    }
    await _request('reassemble_deck', {'roomCode': roomCode});
  }

  Future<void> startNextRound() async {
    final roomCode = _roomCode;
    if (roomCode == null) {
      throw const GameServerException('Join a room before starting a round.');
    }
    await _request('start_next_round', {'roomCode': roomCode});
  }

  Future<Map<String, dynamic>> _request(
    String event,
    Map<String, dynamic> payload,
  ) async {
    final socket = _socket;
    if (socket == null || !socket.connected) {
      throw const GameServerException(
        'You are disconnected from the game server.',
      );
    }

    final acknowledgement = Completer<Map<String, dynamic>>();
    socket.emitWithAck(
      event,
      payload,
      ack: (dynamic rawResponse) {
        if (acknowledgement.isCompleted) return;
        if (rawResponse is! Map) {
          acknowledgement.completeError(
            const GameServerException(
              'The server returned an invalid response.',
            ),
          );
          return;
        }

        final response = Map<String, dynamic>.from(rawResponse);
        if (response['ok'] != true) {
          final error = response['error'];
          final message = error is Map ? error['message'] : null;
          acknowledgement.completeError(
            GameServerException(
              message is String
                  ? message
                  : 'That game action could not be completed.',
            ),
          );
          return;
        }

        final data = response['data'];
        acknowledgement.complete(
          data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{},
        );
      },
    );

    try {
      return await acknowledgement.future.timeout(
        const Duration(seconds: 12),
        onTimeout: () => throw const GameServerException(
          'The server is taking too long to respond. Try again.',
        ),
      );
    } on GameServerException {
      rethrow;
    } catch (_) {
      throw const GameServerException(
        'Could not send that action to the server.',
      );
    }
  }

  void _publishState(Map<String, dynamic> state) {
    _currentState = state;
    if (!_stateController.isClosed) _stateController.add(state);
  }

  bool _looksLikeAuthError(String message) {
    final normalized = message.toLowerCase();
    return normalized.contains('invalid') ||
        normalized.contains('session') ||
        normalized.contains('sign in') ||
        normalized.contains('unauthorized');
  }

  String _socketErrorMessage(Object? error) {
    var message = error?.toString().trim() ?? '';
    if (message.startsWith('Error: ')) message = message.substring(7);
    if (_looksLikeAuthError(message) ||
        message.contains('Supabase rejected the game server key')) {
      return message;
    }
    if (message.contains('Supabase') || message.contains('verification')) {
      return message;
    }
    return 'Could not reach the game server. Check that it is running and try again.';
  }

  Future<void> dispose() async {
    _socket?.dispose();
    _socket = null;
    if (!_stateController.isClosed) await _stateController.close();
    if (!_roomClosedController.isClosed) await _roomClosedController.close();
  }
}
