import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../l10n/strings.dart';
import '../state/session.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';

/// The chat of a match, for its players: one room for everyone, and one for the player's own team
/// that the other team can't read. New messages are fetched every few seconds while the page is open.
class MatchChatScreen extends StatefulWidget {
  const MatchChatScreen({super.key, required this.id});
  final String id;

  /// How often to ask for new messages.
  static const pollEvery = Duration(seconds: 4);

  @override
  State<MatchChatScreen> createState() => _MatchChatScreenState();
}

class _MatchChatScreenState extends State<MatchChatScreen> {
  late final ApiClient _api = context.read<Session>().api;
  final _rooms = <String, List<ChatMessage>>{'all': [], 'team': []};
  final _loaded = <String>{};
  final _text = TextEditingController();
  final _focus = FocusNode();

  Match? _match;
  Object? _error;
  String _room = 'all';
  String? _team;
  bool _canPost = true;
  bool _polling = false;
  bool _sending = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _error = null);
    try {
      final match = await _api.match(widget.id);
      if (!mounted) return;
      setState(() => _match = match);
      await _poll();
      _timer?.cancel();
      _timer = Timer.periodic(MatchChatScreen.pollEvery, (_) => _poll());
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Fetch what is new in the room on screen.
  Future<void> _poll() async {
    if (_polling || _error != null) return;
    _polling = true;
    final room = _room;
    try {
      final page = await _api.chat(widget.id, room, after: _loaded.contains(room) ? _rooms[room]!.lastOrNull?.id : null);
      if (!mounted) return;
      setState(() {
        _team = page.team;
        _canPost = page.canPost;
        _loaded.add(room);
        _add(room, page.messages);
      });
    } on ApiException catch (e) {
      // A lost connection is retried at the next poll; anything else (for example: left the match) ends the chat
      if (e.code != 'NETWORK' && mounted) {
        _timer?.cancel();
        setState(() => _error = e);
      }
    } finally {
      _polling = false;
    }
  }

  void _add(String room, Iterable<ChatMessage> messages) {
    final list = _rooms[room]!;
    final known = {for (final m in list) m.id};
    list
      ..addAll(messages.where((m) => !known.contains(m.id)))
      ..sort((a, b) => a.id.compareTo(b.id));
  }

  void _switchRoom(String room) {
    setState(() => _room = room);
    _poll();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    final room = _room;
    setState(() => _sending = true);
    try {
      final message = await _api.sendChat(widget.id, room, text);
      if (!mounted) return;
      _text.clear();
      setState(() => _add(room, [message]));
    } on ApiException catch (e) {
      if (mounted) showMessage(context, context.errorText(e));
      if (e.code == 'CHAT_CLOSED' && mounted) setState(() => _canPost = false);
    } finally {
      if (mounted) setState(() => _sending = false);
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final match = _match;
    final Widget body;
    if (_error != null) {
      final notIn = _error is ApiException && (_error as ApiException).code == 'NOT_IN_MATCH';
      body = EmptyState(
        notIn ? context.t('chat_only_players') : context.errorText(_error!),
        icon: notIn ? Icons.lock_outline : Icons.error_outline,
        action: notIn
            ? FilledButton(onPressed: () => context.go('/matches/${widget.id}'), child: Text(context.t('back_to_match')))
            : OutlinedButton(onPressed: _start, child: Text(context.t('retry'))),
      );
    } else if (match == null || !_loaded.contains('all')) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = _chat(match);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const ColoredBox(color: AppColors.night, child: SiteHeader()),
      Expanded(child: Content(maxWidth: 760, child: body)),
    ]);
  }

  Widget _chat(Match match) {
    final phone = isPhone(context);
    final team = _team ?? 'A';
    final messages = _rooms[_room]!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: phone ? 8 : 20),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => context.go('/matches/${match.id}'),
          icon: const Icon(Icons.arrow_back),
          label: Text(context.t('back_to_match')),
        ),
      ),
      Semantics(header: true, child: Text(context.t('chat_title'), style: display(phone ? 36 : 48))),
      Text('${match.venueName}, ${context.day(match.start)}, ${context.time(match.start)}',
          style: const TextStyle(color: AppColors.inkSoft)),
      const SizedBox(height: 14),
      SegmentedButton<String>(
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: 'all', label: Text(context.t('chat_all')), icon: const Icon(Icons.groups_outlined)),
          ButtonSegment(
            value: 'team',
            label: Text(context.t('chat_team', {'team': team})),
            icon: const Icon(Icons.shield_outlined),
          ),
        ],
        selected: {_room},
        onSelectionChanged: (s) => _switchRoom(s.first),
      ),
      const SizedBox(height: 8),
      Text(
        context.t(_room == 'all' ? 'chat_all_hint' : 'chat_team_hint', {'team': team}),
        style: const TextStyle(fontSize: 15, color: AppColors.inkSoft),
      ),
      const SizedBox(height: 8),
      Expanded(
        child: !_loaded.contains(_room)
            ? const Center(child: CircularProgressIndicator())
            : messages.isEmpty
                ? EmptyState(context.t('chat_empty'), icon: Icons.chat_bubble_outline)
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: messages.length,
                    itemBuilder: (context, i) {
                      final m = messages[messages.length - 1 - i];
                      final previous = i + 1 < messages.length ? messages[messages.length - 2 - i] : null;
                      return _Bubble(m, showName: !m.isMine && previous?.userId != m.userId);
                    },
                  ),
      ),
      if (_canPost)
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, spacing: 10, children: [
            Expanded(
              child: TextField(
                controller: _text,
                focusNode: _focus,
                maxLength: 500,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(hintText: context.t('chat_placeholder'), counterText: ''),
              ),
            ),
            IconButton.filled(
              onPressed: _sending ? null : _send,
              tooltip: context.t('chat_send'),
              icon: const Icon(Icons.send),
            ),
          ]),
        )
      else
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Text(context.t('chat_closed'), style: const TextStyle(color: AppColors.inkSoft)),
        ),
    ]);
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.message, {required this.showName});
  final ChatMessage message;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final mine = message.isMine;
    final time = context.time(message.createdAt);
    return Semantics(
      label: '${mine ? context.t('you') : context.playerName(message.userName)}, $time: ${message.body}',
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(top: showName ? 10 : 3),
        child: Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              decoration: BoxDecoration(
                color: mine ? AppColors.bib : AppColors.turfLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (showName)
                  Text(context.playerName(message.userName),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.inkSoft)),
                Text(message.body, style: TextStyle(color: mine ? AppColors.onBib : AppColors.ink)),
                Text(time, style: TextStyle(fontSize: 13, color: mine ? AppColors.onBib : AppColors.inkSoft)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
