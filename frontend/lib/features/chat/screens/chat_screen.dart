import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/session/user_session.dart';
import '../../../data/models/chat_message.dart';
import '../../../data/services/api_service_helper.dart';
import '../../../data/services/chat_service.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.friendId, required this.friendName});

  final int friendId;
  final String friendName;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final _service = ChatService();
  final _draft = TextEditingController();
  final _messages = <int, ChatMessage>{};
  late final (int?, String?) _owner;
  Timer? _poll;
  bool _routeCurrent = false;
  bool _reading = false;
  bool _reloadOnReturn = false;
  bool _initialized = false;
  bool _sending = false;
  bool _denied = false;
  int? _olderCursor;
  String? _retryId;
  String? _readError;
  String? _sendError;

  (int?, String?) get _session => (UserSession.userId, UserSession.accessToken);
  bool get _ownsSession => _owner == _session;

  bool get _active {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return mounted &&
        _ownsSession &&
        !_denied &&
        _routeCurrent &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed);
  }

  @override
  void initState() {
    super.initState();
    _owner = _session;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (_routeCurrent == current) return;
    _routeCurrent = current;
    _syncPolling();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _syncPolling();

  void _syncPolling() {
    if (!_active) {
      _poll?.cancel();
      _poll = null;
      return;
    }
    if (_poll != null) return;

    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _load());
    if (_reading) {
      _reloadOnReturn = true;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _draft.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load({int? beforeId}) async {
    if (!_active || _reading) return;
    _reading = true;
    final previousLatest = beforeId == null && _initialized && _messages.isNotEmpty
        ? _messages.keys.reduce(max)
        : null;

    try {
      var page = await _service.getMessages(widget.friendId, beforeId: beforeId);
      if (!_active) return;
      final fetched = [...page.messages];

      // Catch up if a burst of messages has filled one page since the last read.
      while (previousLatest != null &&
          page.nextBeforeId != null &&
          page.messages.isNotEmpty &&
          page.messages.every((message) => message.id > previousLatest)) {
        page = await _service.getMessages(widget.friendId, beforeId: page.nextBeforeId);
        if (!_active) return;
        fetched.addAll(page.messages);
      }

      setState(() {
        for (final message in fetched) {
          _messages[message.id] = message;
        }
        if (beforeId != null || previousLatest == null) {
          _olderCursor = page.nextBeforeId;
        }
        _initialized = true;
        _readError = null;
      });
    } catch (error) {
      if (!_active || _handleDenied(error)) return;
      setState(() {
        _readError = 'Não foi possível atualizar a conversa.';
      });
    } finally {
      _reading = false;
      if (_reloadOnReturn) {
        _reloadOnReturn = false;
        _load();
      }
    }
  }

  bool _handleDenied(Object error) {
    if (error is! ApiRequestException ||
        (error.statusCode != 403 && error.statusCode != 401)) {
      return false;
    }
    _poll?.cancel();
    _poll = null;
    setState(() {
      _denied = true;
      _messages.clear();
      _draft.clear();
      _retryId = null;
      _olderCursor = null;
    });
    return true;
  }

  Future<void> _send() async {
    if (!_active || _sending) return;
    final text = _draft.text.trim();
    if (text.isEmpty) return;
    if (text.runes.length > 2000 || text.contains('\u0000')) {
      setState(() => _sendError = 'Use até 2.000 caracteres de texto válido.');
      return;
    }

    final id = _retryId ??= _newMessageId();
    setState(() {
      _sending = true;
      _sendError = null;
    });

    try {
      final message = await _service.sendMessage(
        widget.friendId,
        clientMessageId: id,
        text: text,
      );
      if (!mounted || !_ownsSession || _denied) return;
      setState(() {
        _messages[message.id] = message;
        _draft.clear();
        _retryId = null;
      });
    } catch (error) {
      if (!mounted || !_ownsSession || _denied || _handleDenied(error)) return;
      setState(() {
        _sendError = 'Não foi possível enviar. Tente novamente.';
      });
    } finally {
      if (mounted && _ownsSession && !_denied) {
        setState(() => _sending = false);
      }
    }
  }

  String _newMessageId() {
    final random = Random.secure();
    String hex(int size) => List.generate(
      size,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
    final variant = (8 + random.nextInt(4)).toRadixString(16);
    return '${hex(8)}-${hex(4)}-4${hex(3)}-$variant${hex(3)}-${hex(12)}';
  }

  @override
  Widget build(BuildContext context) {
    final canAccess = _ownsSession && !_denied;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.friendName),
        actions: [
          if (canAccess)
            IconButton(
              tooltip: 'Atualizar conversa',
              onPressed: _load,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: canAccess
          ? Column(
              children: [
                Expanded(child: _history()),
                if (_sendError case final error?)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(error),
                  ),
                _composer(),
              ],
            )
          : const Center(child: Text('Você não tem mais acesso a esta conversa.')),
    );
  }

  Widget _history() {
    final messages = _messages.values.toList()
      ..sort((a, b) => b.id.compareTo(a.id));
    final cursor = _olderCursor;

    if (messages.isEmpty) {
      if (_readError case final error?) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(error),
              TextButton(onPressed: _load, child: const Text('Tentar novamente')),
            ],
          ),
        );
      }
      return Center(
        child: _initialized
            ? const Text('Ainda não há mensagens.')
            : const CircularProgressIndicator(),
      );
    }

    return Column(
      children: [
        if (_readError case final error?)
          Padding(padding: const EdgeInsets.all(8), child: Text(error)),
        Expanded(
          child: ListView.builder(
            reverse: true,
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: messages.length + (cursor == null ? 0 : 1),
            itemBuilder: (context, index) {
              if (index == messages.length) {
                return TextButton(
                  onPressed: () => _load(beforeId: cursor),
                  child: const Text('Mensagens anteriores'),
                );
              }
              final message = messages[index];
              final sent = message.senderId == _owner.$1;
              final colors = Theme.of(context).colorScheme;
              return Align(
                key: ValueKey(message.id),
                alignment: sent ? Alignment.centerRight : Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * .82,
                  ),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: sent ? colors.primaryContainer : colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      message.text,
                      style: TextStyle(
                        color: sent ? colors.onPrimaryContainer : colors.onSurface,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _composer() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _draft,
                enabled: !_sending,
                maxLength: 2000,
                minLines: 1,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Mensagem',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) {
                  _retryId = null;
                  if (_sendError != null) setState(() => _sendError = null);
                },
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _sending ? null : _send,
              child: _sending
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: 'Enviando mensagem',
                      ),
                    )
                  : const Text('Enviar'),
            ),
          ],
        ),
      ),
    );
  }
}
