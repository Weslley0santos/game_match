import 'package:flutter/material.dart';

import '../../../core/session/user_session.dart';
import '../../../data/models/chat_message.dart';
import '../../../data/services/chat_service.dart';
import 'chat_screen.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({
    super.key,
    required this.onShowFriends,
  });

  final Future<void> Function() onShowFriends;

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  final _service = ChatService();
  List<ChatConversation> _items = [];
  bool _loading = true;
  int _loadGeneration = 0;
  String? _error;
  bool _wasCurrent = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    if (current && !_wasCurrent) _load();
    _wasCurrent = current;
  }

  Future<void> _load() async {
    if (!mounted) return;
    final generation = ++_loadGeneration;
    final userId = UserSession.userId;
    final token = UserSession.accessToken;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final items = await _service.getConversations();
      final isCurrent = ModalRoute.of(context)?.isCurrent ?? true;
      if (!mounted ||
          generation != _loadGeneration ||
          userId != UserSession.userId ||
          token != UserSession.accessToken ||
          !isCurrent) {
        return;
      }
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (_) {
      if (!mounted ||
          generation != _loadGeneration ||
          userId != UserSession.userId ||
          token != UserSession.accessToken) {
        return;
      }
      setState(() {
        _loading = false;
        _error = 'Não foi possível carregar as conversas.';
      });
    }
  }

  String _time(DateTime sentAt) {
    final local = sentAt.toLocal();
    final now = DateTime.now();
    if (local.year == now.year &&
        local.month == now.month &&
        local.day == now.day) {
      final hour = local.hour.toString().padLeft(2, '0');
      final minute = local.minute.toString().padLeft(2, '0');
      return '$hour:$minute';
    }
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return '$day/$month/${local.year}';
  }

  Widget _centered(Widget child) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 260,
            child: Center(child: child),
          ),
        ],
      );

  Widget _emptyState() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Você ainda não tem conversas.'),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: widget.onShowFriends,
            child: const Text('Ver amigos'),
          ),
        ],
      );

  Widget _errorState() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_error!),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _load,
            child: const Text('Tentar novamente'),
          ),
        ],
      );

  Future<void> _openConversation(ChatConversation item) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          friendId: item.friendId,
          friendName: item.friendName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget content;
    if (_loading) {
      content = _centered(const CircularProgressIndicator());
    } else if (_error != null) {
      content = _centered(_errorState());
    } else if (_items.isEmpty) {
      content = _centered(_emptyState());
    } else {
      content = ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _items.length,
        itemBuilder: (context, index) {
          final item = _items[index];
          return ListTile(
            title: Text(item.friendName),
            subtitle: Text(
              item.lastMessage.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Text(_time(item.lastMessage.sentAt)),
            onTap: () => _openConversation(item),
          );
        },
      );
    }

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: content,
      ),
    );
  }
}
