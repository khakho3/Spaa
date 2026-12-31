import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/room.dart' show AceRule;
import '../game/social.dart';
import '../services/game_server_service.dart';
import '../services/spa_auth_service.dart';
import '../widgets/room_preview_card.dart';
import '../theme/spa_theme.dart';
import '../widgets/spa_setup_widgets.dart';

const _localTablePreview = bool.fromEnvironment(
  'SPAA_LOCAL_TABLE_PREVIEW',
  defaultValue: false,
);

class JoinRoomScreen extends StatefulWidget {
  const JoinRoomScreen({required this.server, super.key});

  final GameServerService server;

  @override
  State<JoinRoomScreen> createState() => _JoinRoomScreenState();
}

class _JoinRoomScreenState extends State<JoinRoomScreen> {
  final _codeController = TextEditingController();
  final _codeFocus = FocusNode();
  bool _isJoining = false;
  bool _tableNotFound = false;
  Map<String, dynamic>? _roomPreview;

  /// Set instead when the code belongs to a tournament.
  TournamentPreview? _tournament;

  @override
  void dispose() {
    _codeController.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  /// Someone who left a match still owns a seat there, and may take it back from
  /// the AI.
  bool get _hasSeat => _previewPlayers.any(
    (player) => player is Map && player['id'] == SpaAuthService.userId,
  );
  List<dynamic> get _previewPlayers =>
      _roomPreview?['players'] as List? ?? const [];
  bool get _hasFound => _roomPreview != null || _tournament != null;
  bool get _canJoin =>
      (_tournament?.canJoin ?? false) ||
      _hasSeat ||
      (_roomPreview?['phase'] == 'WAITING_FOR_PLAYERS' &&
          _previewPlayers.length < (_roomPreview?['maxPlayers'] as num? ?? 0));

  String get _buttonLabel {
    if (!_hasFound) {
      return _isJoining ? 'Searching...' : 'Search for Table';
    }
    if (_isJoining) return 'Connecting...';
    if (_tournament case final tournament?) {
      if (tournament.canJoin) return 'Join Tournament';
      return tournament.isOpen
          ? 'This Tournament Is Full'
          : 'This Tournament Has Started';
    }
    if (_hasSeat) return 'Take Your Seat Back';
    if (_canJoin) return 'Connect to Table';
    return _roomPreview?['phase'] == 'WAITING_FOR_PLAYERS'
        ? 'This Table Is Full'
        : 'This Match Has Started';
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _dismissCodeKeyboard() async {
    _codeFocus.unfocus();
    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  }

  Future<void> _hideKeyboardAfterCompleteCode() async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted || _codeController.text.length != 5) return;
    await _dismissCodeKeyboard();
  }

  Future<void> _pasteCode() async {
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted || clipboard?.text == null) return;

    final cleaned = clipboard!.text!
        .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
        .toUpperCase();
    final code = cleaned.length > 5 ? cleaned.substring(0, 5) : cleaned;
    _codeController.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
    _roomPreview = null;
    _tournament = null;
    _tableNotFound = false;
    if (code.length == 5) await _dismissCodeKeyboard();
    setState(() {});
  }

  Future<void> _searchRoom() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.length != 5) {
      _showMessage('Enter the 5-character table code first.');
      _codeFocus.requestFocus();
      return;
    }
    await _dismissCodeKeyboard();
    setState(() => _tableNotFound = false);

    if (_localTablePreview) {
      _showMessage(
        'Searching for tables is preview-only until the game server is connected.',
      );
      return;
    }

    await _ask(() async {
      try {
        final preview = await widget.server.previewRoom(code);
        if (mounted) setState(() => _roomPreview = preview);
      } on GameServerException catch (error) {
        if (error.code != 'ROOM_NOT_FOUND') rethrow;
        final tournament = await _findTournament(code);
        if (tournament == null) rethrow;
        if (mounted) setState(() => _tournament = tournament);
      }
    });
  }

  Future<TournamentPreview?> _findTournament(String code) async {
    try {
      return await widget.server.previewTournament(code);
    } on GameServerException {
      return null;
    }
  }

  Future<void> _connectToTable() => _ask(() async {
    // The home screen opens the tournament, or the table, once this player is in.
    if (_tournament case final tournament?) {
      await widget.server.joinTournament(tournament.code);
      if (mounted) setState(() => _tournament = null);
      return;
    }
    await widget.server.joinRoom(_codeController.text);
    if (mounted) setState(() => _roomPreview = null);
  });

  Future<void> _ask(Future<void> Function() request) async {
    setState(() => _isJoining = true);
    try {
      await request();
    } on GameServerException catch (error) {
      if (!mounted) return;
      if (error.code == 'ROOM_NOT_FOUND') {
        setState(() {
          _tableNotFound = true;
          _roomPreview = null;
          _tournament = null;
        });
        _codeFocus.unfocus();
      } else {
        _showMessage(error.message);
      }
    } finally {
      if (mounted) setState(() => _isJoining = false);
    }
  }

  Future<void> _showHelp() => showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Join a table'),
      content: const Text(
        'Enter the five-character code shared by the host, or paste it from your clipboard.',
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Got it'),
        ),
      ],
    ),
  );

  Widget _tournamentPreview(TournamentPreview tournament, double scale) =>
      Container(
        width: double.infinity,
        margin: EdgeInsets.symmetric(horizontal: 14 * scale),
        padding: EdgeInsets.all(15 * scale),
        decoration: BoxDecoration(
          color: context.spa.panel,
          borderRadius: BorderRadius.circular(16 * scale),
          border: Border.all(color: context.spa.accentLine),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${tournament.hostName}’s 2v2 Tournament',
              style: TextStyle(
                color: context.spa.text,
                fontSize: 14 * scale,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: 5 * scale),
            Text(
              '${tournament.playerCount} of ${tournament.maxPlayers} players · '
              '${tournament.aces == AceRule.none ? 'No aces · ' : ''}'
              '${tournament.targetScore} Pts a match\n'
              '${tournament.isOpen
                  ? 'You choose your partner in the lobby.'
                  : tournament.isMember
                  ? 'It has started, and your place is still yours.'
                  : 'It has already started.'}',
              style: TextStyle(
                color: context.spa.muted,
                fontSize: 11 * scale,
                height: 1.45,
              ),
            ),
          ],
        ),
      );

  Widget _tablePreview(double scale) {
    final preview = _roomPreview;
    if (preview == null) return const SizedBox.shrink();
    return RoomPreviewCard(preview: preview, scale: scale);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.spa.page,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            final scale = (viewport.maxWidth / 360).clamp(0.88, 1.2).toDouble();

            return Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    12 * scale,
                    4 * scale,
                    12 * scale,
                    5 * scale,
                  ),
                  child: SizedBox(
                    height: 38 * scale,
                    child: Row(
                      children: [
                        SpaRoundButton(
                          icon: Icons.arrow_back_rounded,
                          label: 'Back',
                          onTap: () => Navigator.of(context).maybePop(),
                        ),
                        Expanded(
                          child: Text(
                            'Join Table',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: context.spa.text,
                              fontSize: 17 * scale,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.25,
                            ),
                          ),
                        ),
                        SpaRoundButton(
                          icon: Icons.help_outline_rounded,
                          label: 'Help',
                          onTap: _showHelp,
                        ),
                      ],
                    ),
                  ),
                ),
                Container(
                  margin: EdgeInsets.only(top: 1 * scale),
                  padding: EdgeInsets.symmetric(
                    horizontal: 12 * scale,
                    vertical: 5 * scale,
                  ),
                  decoration: BoxDecoration(
                    color: context.spa.panel,
                    borderRadius: BorderRadius.circular(16 * scale),
                    border: Border.all(
                      color: context.spa.accent.withValues(alpha: 0.42),
                    ),
                  ),
                  child: Text(
                    'Enter a 5-letter code or open a WhatsApp invite',
                    style: TextStyle(
                      color: context.spa.accent,
                      fontSize: 9 * scale,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    14 * scale,
                    18 * scale,
                    14 * scale,
                    0,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'ROOM CODE',
                          style: TextStyle(
                            color: context.spa.muted,
                            fontSize: 9.5 * scale,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      Material(
                        color: context.spa.panel,
                        borderRadius: BorderRadius.circular(16 * scale),
                        child: InkWell(
                          onTap: _pasteCode,
                          borderRadius: BorderRadius.circular(16 * scale),
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 10 * scale,
                              vertical: 5 * scale,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16 * scale),
                              border: Border.all(
                                color: context.spa.accent.withValues(
                                  alpha: 0.45,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.content_paste_rounded,
                                  size: 12 * scale,
                                  color: context.spa.accent,
                                ),
                                SizedBox(width: 4 * scale),
                                Text(
                                  'Paste',
                                  style: TextStyle(
                                    color: context.spa.accent,
                                    fontSize: 9 * scale,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    14 * scale,
                    7 * scale,
                    14 * scale,
                    0,
                  ),
                  child: SizedBox(
                    height: 60 * scale,
                    child: Stack(
                      children: [
                        Row(
                          children: List.generate(5, (index) {
                            final code = _codeController.text;
                            final letter = index < code.length
                                ? code[index]
                                : '';
                            return Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right: index == 4 ? 0 : 5 * scale,
                                ),
                                child: Container(
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                      10 * scale,
                                    ),
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Color(0xFF683B22),
                                        Color(0xFF351D17),
                                        Color(0xFF542B1C),
                                      ],
                                    ),
                                    border: Border.all(
                                      color: const Color(0xFFB98234),
                                      width: 1.2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.22,
                                        ),
                                        blurRadius: 4 * scale,
                                        offset: Offset(0, 2 * scale),
                                      ),
                                    ],
                                  ),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Positioned(
                                        top: 3 * scale,
                                        left: 3 * scale,
                                        child: Container(
                                          width: 4 * scale,
                                          height: 4 * scale,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: TableColors.gold.withValues(
                                              alpha: 0.65,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Text(
                                        letter,
                                        style: TextStyle(
                                          color: const Color(0xFFFFD36E),
                                          fontSize: 21 * scale,
                                          fontWeight: FontWeight.w800,
                                          height: 1,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                        Positioned.fill(
                          child: Semantics(
                            label: 'Room code',
                            child: TextField(
                              controller: _codeController,
                              focusNode: _codeFocus,
                              textCapitalization: TextCapitalization.characters,
                              keyboardType: TextInputType.text,
                              textInputAction: TextInputAction.done,
                              showCursor: false,
                              cursorColor: Colors.transparent,
                              style: const TextStyle(
                                color: Colors.transparent,
                                fontSize: 1,
                              ),
                              textAlign: TextAlign.center,
                              maxLength: 5,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp('[a-zA-Z0-9]'),
                                ),
                                LengthLimitingTextInputFormatter(5),
                                _UpperCaseTextFormatter(),
                              ],
                              decoration: const InputDecoration(
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                counterText: '',
                                contentPadding: EdgeInsets.zero,
                                isCollapsed: true,
                              ),
                              onChanged: (_) {
                                setState(() {
                                  _roomPreview = null;
                                  _tournament = null;
                                  _tableNotFound = false;
                                });
                                if (_codeController.text.length == 5) {
                                  unawaited(_hideKeyboardAfterCompleteCode());
                                }
                              },
                              onSubmitted: (_) => !_hasFound
                                  ? _searchRoom()
                                  : _connectToTable(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: 6 * scale),
                if (_tableNotFound) ...[
                  Text(
                    'Table not found',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: context.spa.negative,
                      fontSize: 11 * scale,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 3 * scale),
                  Text(
                    'Check the code, paste another one, and search again.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: context.spa.muted,
                      fontSize: 8.5 * scale,
                    ),
                  ),
                ] else
                  Text(
                    'Type the code shared by the host',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: context.spa.muted,
                      fontSize: 9 * scale,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                if (_tournament case final tournament?) ...[
                  SizedBox(height: 15 * scale),
                  _tournamentPreview(tournament, scale),
                ],
                if (_roomPreview != null && !_tableNotFound) ...[
                  SizedBox(height: 15 * scale),
                  _tablePreview(scale),
                ],
                const Spacer(),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    14 * scale,
                    6 * scale,
                    14 * scale,
                    8 * scale,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 44 * scale,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: TableColors.gold,
                        foregroundColor: TableColors.green,
                        disabledBackgroundColor: TableColors.gold,
                        disabledForegroundColor: TableColors.green,
                        padding: EdgeInsets.symmetric(horizontal: 10 * scale),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12 * scale),
                        ),
                      ),
                      onPressed: _isJoining
                          ? null
                          : !_hasFound
                          ? _searchRoom
                          : _canJoin
                          ? _connectToTable
                          : null,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _buttonLabel,
                            style: TextStyle(
                              color: TableColors.green,
                              fontSize: 11.5 * scale,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(width: 6 * scale),
                          _isJoining
                              ? SizedBox(
                                  width: 14 * scale,
                                  height: 14 * scale,
                                  child: const CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: TableColors.green,
                                  ),
                                )
                              : Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 14 * scale,
                                  color: TableColors.green,
                                ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}
