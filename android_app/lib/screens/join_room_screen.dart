import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/game_server_service.dart';
import '../widgets/room_preview_card.dart';
import 'match_room_screen.dart';

const _joinGreen = Color(0xFF063D31);
const _joinGold = Color(0xFFFFC21C);
const _joinMuted = Color(0xFF9BC8B5);
const _localTablePreview = bool.fromEnvironment(
  'SPAA_LOCAL_TABLE_PREVIEW',
  defaultValue: false,
);

class JoinRoomScreen extends StatefulWidget {
  const JoinRoomScreen({super.key});

  @override
  State<JoinRoomScreen> createState() => _JoinRoomScreenState();
}

class _JoinRoomScreenState extends State<JoinRoomScreen> {
  final _codeController = TextEditingController();
  final _codeFocus = FocusNode();
  bool _isJoining = false;
  bool _tableNotFound = false;
  Map<String, dynamic>? _roomPreview;
  GameServerService? _previewService;

  @override
  void dispose() {
    _codeController.dispose();
    _codeFocus.dispose();
    final previewService = _previewService;
    if (previewService != null) unawaited(previewService.dispose());
    super.dispose();
  }

  void _clearPreview() {
    final previewService = _previewService;
    _previewService = null;
    _roomPreview = null;
    if (previewService != null) unawaited(previewService.dispose());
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
    _clearPreview();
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

    setState(() => _isJoining = true);
    final service = GameServerService();
    try {
      await service.connect();
      final preview = await service.previewRoom(code);
      if (!mounted) {
        await service.dispose();
        return;
      }
      _clearPreview();
      _previewService = service;
      setState(() {
        _roomPreview = preview;
        _tableNotFound = false;
      });
    } catch (error) {
      await service.dispose();
      if (!mounted) return;
      final message = error.toString().toLowerCase();
      final noMatch =
          (message.contains('room') || message.contains('table')) &&
          (message.contains('not found') || message.contains('does not exist'));
      if (noMatch) {
        setState(() => _tableNotFound = true);
        _codeFocus.unfocus();
      } else {
        _showMessage(error.toString());
      }
    } finally {
      if (mounted) setState(() => _isJoining = false);
    }
  }

  Future<void> _connectToTable() async {
    final code = _codeController.text.trim().toUpperCase();
    final service = _previewService ?? GameServerService();
    setState(() => _isJoining = true);
    try {
      if (!identical(service, _previewService)) await service.connect();
      final response = await service.joinRoom(code);
      if (!mounted) {
        await service.dispose();
        return;
      }
      _previewService = null;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MatchRoomScreen(
            gameServer: service,
            initialState: Map<String, dynamic>.from(response['state'] as Map),
          ),
        ),
      );
    } catch (error) {
      await service.dispose();
      if (identical(_previewService, service)) _previewService = null;
      if (!mounted) return;
      final message = error.toString().toLowerCase();
      final noMatch =
          (message.contains('room') || message.contains('table')) &&
          (message.contains('not found') || message.contains('does not exist'));
      if (noMatch) {
        setState(() {
          _tableNotFound = true;
          _roomPreview = null;
        });
        _codeFocus.unfocus();
      } else {
        _showMessage(error.toString());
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

  Widget _headerButton(IconData icon, VoidCallback onTap) => InkWell(
    onTap: onTap,
    customBorder: const CircleBorder(),
    child: Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFF3C705B)),
      ),
      child: Icon(icon, color: _joinGold, size: 18),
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
      backgroundColor: _joinGreen,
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
                        _headerButton(
                          Icons.arrow_back_rounded,
                          () => Navigator.of(context).maybePop(),
                        ),
                        Expanded(
                          child: Text(
                            'Join Table',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17 * scale,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.25,
                            ),
                          ),
                        ),
                        _headerButton(Icons.help_outline_rounded, _showHelp),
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
                    color: const Color(0xFF073426),
                    borderRadius: BorderRadius.circular(16 * scale),
                    border: Border.all(
                      color: _joinGold.withValues(alpha: 0.42),
                    ),
                  ),
                  child: Text(
                    'Enter a 5-letter code or open a WhatsApp invite',
                    style: TextStyle(
                      color: _joinGold,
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
                            color: _joinMuted,
                            fontSize: 9.5 * scale,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      Material(
                        color: const Color(0xFF073426),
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
                                color: _joinGold.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.content_paste_rounded,
                                  size: 12 * scale,
                                  color: _joinGold,
                                ),
                                SizedBox(width: 4 * scale),
                                Text(
                                  'Paste',
                                  style: TextStyle(
                                    color: _joinGold,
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
                                            color: _joinGold.withValues(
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
                              _clearPreview();
                              if (_tableNotFound) _tableNotFound = false;
                              setState(() {});
                              if (_codeController.text.length == 5) {
                                unawaited(_hideKeyboardAfterCompleteCode());
                              }
                            },
                            onSubmitted: (_) => _roomPreview == null
                                ? _searchRoom()
                                : _connectToTable(),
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
                      color: const Color(0xFFFF7777),
                      fontSize: 11 * scale,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 3 * scale),
                  Text(
                    'Check the code, paste another one, and search again.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _joinMuted, fontSize: 8.5 * scale),
                  ),
                ] else
                  Text(
                    'Type the code shared by the host',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _joinMuted,
                      fontSize: 9 * scale,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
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
                        backgroundColor: _joinGold,
                        foregroundColor: _joinGreen,
                        disabledBackgroundColor: _joinGold,
                        disabledForegroundColor: _joinGreen,
                        padding: EdgeInsets.symmetric(horizontal: 10 * scale),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12 * scale),
                        ),
                      ),
                      onPressed: _isJoining
                          ? null
                          : _roomPreview == null
                          ? _searchRoom
                          : _connectToTable,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _isJoining
                                ? _roomPreview == null
                                      ? 'Searching...'
                                      : 'Connecting...'
                                : _roomPreview == null
                                ? 'Search for Table'
                                : 'Connect to Table',
                            style: TextStyle(
                              color: _joinGreen,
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
                                    color: _joinGreen,
                                  ),
                                )
                              : Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 14 * scale,
                                  color: _joinGreen,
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
