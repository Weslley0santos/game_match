import 'package:flutter/material.dart';

import '../../../core/session/user_session.dart';
import '../../../data/services/api_service_helper.dart';
import '../../../data/services/play_invite_service.dart';
import '../invite_order.dart';

class InvitesScreen extends StatelessWidget {
  const InvitesScreen({super.key, this.onInviteChanged});

  final VoidCallback? onInviteChanged;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(tabs: [Tab(text: 'Recebidos'), Tab(text: 'Enviados')]),
          Expanded(
            child: TabBarView(
              children: [
                _InviteList(received: true, onInviteChanged: onInviteChanged),
                const _InviteList(received: false),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InviteList extends StatefulWidget {
  const _InviteList({required this.received, this.onInviteChanged});

  final bool received;
  final VoidCallback? onInviteChanged;

  @override
  State<_InviteList> createState() => _InviteListState();
}

class _InviteListState extends State<_InviteList>
    with AutomaticKeepAliveClientMixin {
  final _service = PlayInviteService();
  final _responding = <int>{};
  List<Map<String, dynamic>> _invites = [];
  bool _loading = false;
  bool _failed = false;
  bool _refreshAfterResponses = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading || _responding.isNotEmpty) return;
    final userId = UserSession.userId;
    if (userId == null) {
      setState(() => _failed = true);
      return;
    }
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final results = widget.received
          ? await _service.getReceivedInvites(userId)
          : await _service.getSentInvites(userId);
      final invites = results.cast<Map<String, dynamic>>();
      if (mounted) setState(() => _invites = invites);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _respond(
    Map<String, dynamic> invite, {
    required bool accept,
  }) async {
    final id = invite['id'] as int;
    if (_loading || _responding.contains(id)) return;
    final onInviteChanged = widget.onInviteChanged;
    setState(() => _responding.add(id));
    try {
      final updated = accept
          ? await _service.acceptInvite(id)
          : await _service.rejectInvite(id);
      onInviteChanged?.call();
      if (!mounted) return;
      setState(() {
        _invites = [
          for (final item in _invites)
            if (item['id'] == id) {...item, ...updated} else item,
        ];
      });
      _message(
        accept ? 'Convite para jogar aceito.' : 'Convite para jogar recusado.',
      );
    } catch (error) {
      final hasConflict = error is ApiRequestException && error.statusCode == 409;
      if (hasConflict) onInviteChanged?.call();
      if (!mounted) return;
      if (hasConflict) {
        _refreshAfterResponses = true;
        _message('Este convite já foi respondido. Atualizando a lista.');
      } else {
        _message(
          accept
              ? 'Não foi possível aceitar o convite.'
              : 'Não foi possível recusar o convite.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _responding.remove(id));
        if (_refreshAfterResponses && _responding.isEmpty) {
          _refreshAfterResponses = false;
          await _load();
        }
      }
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    final direction = widget.received ? 'recebidos' : 'enviados';
    if (_failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Não foi possível carregar os convites $direction.'),
            TextButton(onPressed: _load, child: const Text('Tentar novamente')),
          ],
        ),
      );
    }

    final invites = [..._invites]
      ..sort((a, b) => comparePlayInviteStatuses(a['status'], b['status']));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: invites.isEmpty ? 1 : invites.length,
        itemBuilder: (context, index) {
          if (invites.isNotEmpty) return _tile(invites[index]);
          return Text(
            widget.received
                ? 'Nenhum convite recebido no momento.'
                : 'Nenhum convite enviado ainda.',
          );
        },
      ),
    );
  }

  Widget _tile(Map<String, dynamic> invite) {
    final id = invite['id'];
    final status = switch (invite['status']) {
      'ACCEPTED' => 'Aceito',
      'REJECTED' => 'Recusado',
      'PENDING' => 'Pendente',
      _ => 'Desconhecido',
    };
    final prefix = widget.received ? 'De' : 'Para';
    final personKey = widget.received ? 'senderName' : 'receiverName';
    final person = invite[personKey] ?? 'Amigo';
    final imageUrl = invite['gameImageUrl'] as String?;
    const fallback = Center(child: Icon(Icons.games));
    return Card(
      key: ValueKey(id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          ListTile(
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 44,
                height: 44,
                child: imageUrl == null || imageUrl.isEmpty
                    ? fallback
                    : Image.network(
                        imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => fallback,
                      ),
              ),
            ),
            title: Text(invite['gameTitle'] as String? ?? 'Jogo'),
            subtitle: Text('$prefix: $person\nStatus: $status'),
          ),
          if (widget.received && invite['status'] == 'PENDING' && id is int)
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 4),
              child: Wrap(
                children: [
                  TextButton(
                    onPressed: _responding.contains(id)
                        ? null
                        : () => _respond(invite, accept: false),
                    child: const Text('Recusar'),
                  ),
                  TextButton(
                    onPressed: _responding.contains(id)
                        ? null
                        : () => _respond(invite, accept: true),
                    child: const Text('Aceitar'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
