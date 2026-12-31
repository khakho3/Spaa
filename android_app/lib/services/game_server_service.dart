import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../game/game_clock.dart';
import '../game/progress.dart';
import '../game/room.dart';
import 'game_session.dart';

class GameServerException implements Exception {
  const GameServerException(this.message, {this.code});

  final String message;

  /// The server's name for the problem. Null when there was no answer at all.
  final String? code;

  bool get wasRefused => code != null;

  @override
  String toString() => message;
}

/// Finds the player's sign-in token. With [renew] it must fetch a new one.
typedef AccessToken = Future<String> Function({bool renew});

/// One connection to the game server. The home screen opens it once and every
/// screen shares it, so a player stays in reach while they move around the app.
class GameServerService implements GameSession {
  GameServerService({String? serverUrl, AccessToken? accessToken})
    : _serverUrl = serverUrl ?? _configuredServerUrl,
      _accessToken = accessToken ?? _supabaseToken;

  static const _configuredServerUrl = String.fromEnvironment(
    'GAME_SERVER_URL',
    defaultValue: 'https://my-spa-game.duckdns.org',
  );
  static const _roomKey = 'spa_room_code';
  static const _connectLimit = Duration(seconds: 15);
  static const _answerLimit = Duration(seconds: 12);

  final String _serverUrl;
  final AccessToken _accessToken;
  final _room = ValueNotifier<Room?>(null);
  final _isConnected = ValueNotifier(false);
  final _progress = ValueNotifier<MatchProgress?>(null);
  final _profile = ValueNotifier<PlayerProfile?>(null);
  final _closures = StreamController<String>.broadcast();
  io.Socket? _socket;
  Completer<void>? _connecting;
  bool _renewToken = false;
  String? _roomCode;

  @override
  ValueListenable<Room?> get room => _room;
  @override
  ValueListenable<bool> get isConnected => _isConnected;
  @override
  ValueListenable<MatchProgress?> get progress => _progress;
  @override
  Stream<String> get closures => _closures.stream;

  /// Null until the server has sent it. Older servers never do.
  ValueListenable<PlayerProfile?> get profile => _profile;

  /// Resolves once connected. From then on, or after a first failure, the
  /// connection keeps coming back by itself until [dispose].
  Future<void> connect() async {
    if (_isConnected.value) return;
    final connecting = _connecting ??= Completer<void>();
    final socket = _socket ??= _createSocket();
    if (!socket.active) socket.connect();
    await connecting.future.timeout(
      _connectLimit,
      onTimeout: () => throw const GameServerException(
        'The game server did not respond. Check the connection and try again.',
      ),
    );
  }

  io.Socket _createSocket() =>
      io.io(
          _serverUrl,
          io.OptionBuilder()
              .setTransports(['websocket'])
              // Read at every connection: a token lasts an hour, a match can be longer.
              .setAuthFn((send) => unawaited(_sendToken(send)))
              .disableAutoConnect()
              .enableForceNew()
              .build(),
        )
        ..onConnect((_) => _onConnected())
        ..onDisconnect((_) => _isConnected.value = false)
        ..onConnectError(_onConnectError)
        ..on('room_state', (data) {
          // A table this player has left may still send updates; they must not reopen it.
          if (data is Map && data['roomCode'] == _roomCode) _show(data);
        })
        ..on('room_closed', (data) {
          if (data is Map && data['roomCode'] == _roomCode) {
            _loseTable('The host closed this table.');
          }
        })
        ..on('match_progress', (data) {
          if (data is! Map) return;
          final progress = MatchProgress.fromJson(Json.from(data));
          _progress.value = progress;
          _profile.value = progress.profile;
        });

  Future<void> _sendToken(void Function(Map auth) send) async {
    try {
      final token = await _accessToken(renew: _renewToken);
      send({'accessToken': token});
    } catch (error) {
      _failConnecting(
        error is GameServerException
            ? error
            : const GameServerException(
                'Could not confirm your sign-in. Check your connection, or sign '
                'out and in again.',
              ),
      );
    }
  }

  static Future<String> _supabaseToken({bool renew = false}) async {
    final auth = Supabase.instance.client.auth;
    final session = auth.currentSession;
    if (session == null) {
      throw const GameServerException('Sign in before joining an online game.');
    }
    final expiresAt = session.expiresAt;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final isFresh = expiresAt == null || expiresAt > now + 60;
    if (isFresh && !renew) return session.accessToken;
    return (await auth.refreshSession()).session?.accessToken ??
        session.accessToken;
  }

  void _onConnected() {
    _renewToken = false;
    _isConnected.value = true;
    GameClock.reset();
    _connecting?.complete();
    _connecting = null;
    unawaited(refreshProfile());
    unawaited(_returnAfterDrop());
  }

  void _onConnectError(dynamic error) {
    if (_socket?.active ?? true) {
      // No answer at all. The socket keeps trying in the background.
      _failConnecting(
        const GameServerException(
          'Could not reach the game server. Check your connection and try again.',
        ),
      );
      return;
    }
    // The server turned this token away for good, so knock once more with a new one.
    if (!_renewToken) {
      _renewToken = true;
      _socket?.connect();
      return;
    }
    _renewToken = false;
    final message = error is Map ? error['message'] : null;
    _failConnecting(
      GameServerException(
        message is String ? message : 'The game server refused the connection.',
        code: 'CONNECTION_REFUSED',
      ),
    );
  }

  void _failConnecting(GameServerException error) {
    _connecting?.completeError(error);
    _connecting = null;
  }

  /// Takes the player's seat again after the connection dropped in mid-game.
  Future<void> _returnAfterDrop() async {
    final code = _roomCode;
    if (code == null) return;
    try {
      await joinRoom(code);
    } on GameServerException catch (error) {
      if (error.wasRefused && _roomCode == code) {
        _loseTable('Your last table has closed.');
      }
    }
  }

  /// Connects in the background, and goes back to the table this phone was at when
  /// the app was last closed.
  Future<void> resume() async {
    final preferences = await SharedPreferences.getInstance();
    _roomCode ??= preferences.getString(_roomKey);
    try {
      await connect();
    } on GameServerException {
      // The connection keeps trying, and the home screen shows how it is going.
    }
  }

  Future<void> refreshProfile() async {
    try {
      final profile = (await _request('get_profile'))['profile'];
      if (profile is Map) {
        _profile.value = PlayerProfile.fromJson(Json.from(profile));
      }
    } on GameServerException {
      // Servers from before player records never answer. The app copes without.
    }
  }

  Future<Leaderboard> loadLeaderboard({required bool thisWeek}) async {
    await connect();
    final response = await _request('get_leaderboard', {
      'scope': thisWeek ? 'WEEK' : 'ALL_TIME',
    });
    return Leaderboard.fromJson(Json.from(response['leaderboard'] as Map));
  }

  Future<void> createRoom(
    int targetScore, {
    int maxPlayers = 2,
    String scoringMode = 'INDIVIDUAL',
    AceRule aces = AceRule.noSpade,
    int turnTimerSeconds = 12,
  }) => _sit('create_room', {
    'targetScore': targetScore,
    'maxPlayers': maxPlayers,
    'scoringMode': scoringMode,
    ...aces.toJson(),
    'turnTimerSeconds': turnTimerSeconds,
  });

  Future<void> joinRoom(String roomCode) =>
      _sit('join_room', {'roomCode': roomCode.trim().toUpperCase()});

  Future<void> quickMatchAgainstAi(
    int targetScore, {
    int playerCount = 2,
    String scoringMode = 'INDIVIDUAL',
    String aiDifficulty = 'STREET_PRO',
    AceRule aces = AceRule.noSpade,
  }) => _sit('quick_match_ai', {
    'targetScore': targetScore,
    'playerCount': playerCount,
    'scoringMode': scoringMode,
    'aiDifficulty': aiDifficulty,
    ...aces.toJson(),
  });

  Future<Json> previewRoom(String roomCode) async {
    await connect();
    final response = await _request('preview_room', {
      'roomCode': roomCode.trim().toUpperCase(),
    });
    final preview = response['preview'];
    if (preview is! Map) {
      throw const GameServerException(
        'The server returned an invalid table preview.',
      );
    }
    return Json.from(preview);
  }

  @override
  Future<void> chooseSeat(int seatIndex) =>
      _act('choose_seat', {'seatIndex': seatIndex});

  @override
  Future<void> choosePartner(String playerId) =>
      _act('choose_partner', {'partnerId': playerId});

  @override
  Future<void> setScoringMode(String scoringMode) =>
      _act('set_scoring_mode', {'scoringMode': scoringMode});

  @override
  Future<void> startRoom() => _act('start_room');

  @override
  Future<void> playCard(String cardId, {String? boardId}) =>
      _act('play_card', {'cardId': cardId, 'boardId': ?boardId});

  @override
  Future<void> cutDeck(int? cutCount) =>
      _act('cut_deck', {'cutCount': cutCount});

  @override
  Future<void> reassembleDeck() => _act('reassemble_deck');

  @override
  Future<void> startNextRound() => _act('start_next_round');

  @override
  Future<void> rematch() => _act('rematch');

  @override
  Future<void> closeRoom() async {
    final code = _roomCode;
    // Cleared first: the server tells everybody the table closed, its host included.
    _roomCode = null;
    try {
      await _request('close_room', {'roomCode': code});
    } on GameServerException {
      _roomCode = code;
      rethrow;
    }
    forgetTable();
  }

  @override
  Future<void> leaveRoom() async {
    if (_room.value?.phase == RoomPhase.waiting) {
      await _act('leave_room');
      forgetTable();
      return;
    }
    // A match closes on this phone at once, even without a connection.
    final code = _roomCode;
    if (code == null) return;
    forgetTable();
    try {
      await _request('leave_room', {'roomCode': code});
      await refreshProfile();
    } on GameServerException catch (error) {
      // Older servers refuse this in mid-match. Dropping the connection for a
      // moment at least shows the others an empty chair.
      if (error.wasRefused) {
        _socket
          ?..disconnect()
          ..connect();
      }
    }
  }

  /// Any request that ends with this player at a table.
  Future<void> _sit(String event, Json payload) async {
    await connect();
    final state = (await _request(event, payload))['state'];
    if (state is! Map) {
      throw const GameServerException('The server returned an invalid table.');
    }
    _roomCode = state['roomCode'] as String?;
    _show(state);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_roomKey, _roomCode ?? '');
  }

  void _show(Map<dynamic, dynamic> state) {
    final room = Room.fromJson(Json.from(state));
    GameClock.sync(room.serverTime);
    if (room.phase != RoomPhase.matchOver) _progress.value = null;
    _room.value = room;
  }

  void _loseTable(String reason) {
    forgetTable();
    _closures.add(reason);
  }

  /// Also for signing out: the next player on this phone must not take this seat.
  void forgetTable() {
    _roomCode = null;
    _room.value = null;
    _progress.value = null;
    unawaited(
      SharedPreferences.getInstance().then(
        (preferences) => preferences.remove(_roomKey),
      ),
    );
  }

  /// A move at the current table.
  Future<void> _act(String event, [Json details = const {}]) {
    final code = _roomCode;
    if (code == null) {
      throw const GameServerException('You are not at a table.');
    }
    return _request(event, {'roomCode': code, ...details});
  }

  Future<Json> _request(String event, [Json payload = const {}]) async {
    final socket = _socket;
    if (socket == null || !socket.connected) {
      throw const GameServerException(
        'You are disconnected from the game server.',
      );
    }
    final answer = Completer<Json>();
    socket.emitWithAck(
      event,
      payload,
      ack: (dynamic response) {
        if (answer.isCompleted) return;
        if (response is Map && response['ok'] == true) {
          final data = response['data'];
          answer.complete(data is Map ? Json.from(data) : {});
          return;
        }
        final error = response is Map ? response['error'] : null;
        final message = error is Map ? error['message'] : null;
        final code = error is Map ? error['code'] : null;
        answer.completeError(
          GameServerException(
            message is String
                ? message
                : 'That game action could not be completed.',
            code: code is String ? code : 'UNKNOWN',
          ),
        );
      },
    );
    return answer.future.timeout(
      _answerLimit,
      onTimeout: () => throw const GameServerException(
        'The server is taking too long to respond. Try again.',
      ),
    );
  }

  void dispose() {
    _socket?.dispose();
    _socket = null;
    unawaited(_closures.close());
    _room.dispose();
    _isConnected.dispose();
    _progress.dispose();
    _profile.dispose();
  }
}
