import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/social.dart';
import '../match/pieces.dart' show matchButtonStyle;
import '../services/game_server_service.dart';
import '../theme/spa_theme.dart';

/// The player's own friend code, their friends, and requests both ways.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({required this.server, super.key});

  final GameServerService server;

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _code = TextEditingController();
  bool _isBusy = false;

  GameServerService get _server => widget.server;

  @override
  void initState() {
    super.initState();
    // Who is online changes without a message.
    _server.refreshFriends();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _act(Future<void> Function() request, [String? done]) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await request();
      if (mounted && done != null) _say(done);
    } on GameServerException catch (error) {
      if (mounted) _say(error.message);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _send() => _act(() async {
    await _server.sendFriendRequest(_code.text);
    _code.clear();
  }, 'Request sent.');

  Future<void> _remove(Person friend) async {
    final isSure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${friend.name}?'),
        content: const Text('You will no longer be on each other’s list.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (isSure == true) await _act(() => _server.removeFriend(friend.id));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.spa.page,
    appBar: AppBar(
      backgroundColor: context.spa.page,
      title: const Text('Friends'),
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: Listenable.merge([_server.friends, _server.isConnected]),
        builder: (context, _) {
          final friends = _server.friends.value;
          return RefreshIndicator(
            onRefresh: _server.refreshFriends,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: friends == null
                  ? [
                      const SizedBox(height: 60),
                      Text(
                        _server.isConnected.value
                            ? 'Friends are not available right now.'
                            : 'Connecting to the game server…',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.spa.muted),
                      ),
                    ]
                  : _lists(friends),
            ),
          );
        },
      ),
    ),
  );

  List<Widget> _lists(Friends friends) => [
    _myCode(friends.code),
    const SizedBox(height: 10),
    _codeForm(),
    if (friends.incoming.isNotEmpty) ...[
      const _Heading('REQUESTS FOR YOU'),
      for (final person in friends.incoming)
        _PersonRow(
          person: person,
          actions: [
            TextButton(
              onPressed: _isBusy
                  ? null
                  : () => _act(
                      () => _server.answerFriendRequest(person.id, false),
                    ),
              child: const Text('Decline'),
            ),
            FilledButton(
              onPressed: _isBusy
                  ? null
                  : () => _act(
                      () => _server.answerFriendRequest(person.id, true),
                    ),
              style: _smallButton(),
              child: const Text('Accept'),
            ),
          ],
        ),
    ],
    _Heading('YOUR FRIENDS · ${friends.friends.length}'),
    if (friends.friends.isEmpty)
      Text(
        'Nobody yet. Share your code, or add the people you play with from the '
        'table.',
        style: TextStyle(color: context.spa.muted, fontSize: 13, height: 1.4),
      ),
    for (final person in friends.friends)
      _PersonRow(
        person: person,
        status: person.isOnline ? 'Online' : 'Offline',
        actions: [
          IconButton(
            onPressed: _isBusy ? null : () => _remove(person),
            tooltip: 'Remove ${person.name}',
            icon: Icon(
              Icons.person_remove_alt_1_rounded,
              size: 20,
              color: context.spa.muted,
            ),
          ),
        ],
      ),
    if (friends.outgoing.isNotEmpty) ...[
      const _Heading('WAITING FOR AN ANSWER'),
      for (final person in friends.outgoing)
        _PersonRow(
          person: person,
          actions: [
            TextButton(
              onPressed: _isBusy
                  ? null
                  : () => _act(() => _server.removeFriend(person.id)),
              child: const Text('Cancel'),
            ),
          ],
        ),
    ],
  ];

  ButtonStyle _smallButton() => matchButtonStyle(
    context,
  ).copyWith(minimumSize: const WidgetStatePropertyAll(Size(0, 38)));

  Widget _myCode(String code) => Container(
    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
    decoration: BoxDecoration(
      color: context.spa.panel,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: context.spa.accentLine),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'YOUR FRIEND CODE',
                style: TextStyle(
                  color: context.spa.muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                code,
                style: TextStyle(
                  color: context.spa.accent,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 4,
                ),
              ),
            ],
          ),
        ),
        FilledButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: code));
            if (mounted) _say('Friend code copied.');
          },
          style: _smallButton(),
          child: const Text('Copy'),
        ),
      ],
    ),
  );

  Widget _codeForm() => ValueListenableBuilder(
    valueListenable: _code,
    builder: (context, value, _) {
      final isReady = value.text.length == Friends.codeLength && !_isBusy;
      return Row(
        children: [
          Expanded(
            child: TextField(
              controller: _code,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9]')),
                TextInputFormatter.withFunction(
                  (_, next) => next.copyWith(text: next.text.toUpperCase()),
                ),
                LengthLimitingTextInputFormatter(Friends.codeLength),
              ],
              decoration: InputDecoration(
                hintText: 'Their friend code',
                filled: true,
                fillColor: context.spa.well,
              ),
              onSubmitted: (_) => isReady ? _send() : null,
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: isReady ? _send : null,
            style: _smallButton().copyWith(
              minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
            ),
            child: const Text('Send request'),
          ),
        ],
      );
    },
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 20, 2, 8),
    child: Text(
      text,
      style: TextStyle(
        color: context.spa.muted,
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.7,
      ),
    ),
  );
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.person, required this.actions, this.status});

  final Person person;
  final String? status;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 7),
    padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
    decoration: BoxDecoration(
      color: context.spa.card,
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: context.spa.line),
    ),
    child: Row(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: SpaColors.forest,
          child: Text(
            person.name.characters.firstOrNull?.toUpperCase() ?? '?',
            style: const TextStyle(
              color: TableColors.gold,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                person.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: context.spa.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (status case final status?)
                Text(
                  status,
                  style: TextStyle(
                    color: person.isOnline
                        ? context.spa.positive
                        : context.spa.muted,
                    fontSize: 11.5,
                  ),
                ),
            ],
          ),
        ),
        ...actions,
      ],
    ),
  );
}
