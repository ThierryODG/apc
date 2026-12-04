import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/state/auth_state.dart';
import '../data/local_communications_service.dart';

class CommunicationsScreen extends StatefulWidget {
  const CommunicationsScreen({super.key});

  @override
  State<CommunicationsScreen> createState() => _CommunicationsScreenState();
}

class _CommunicationsScreenState extends State<CommunicationsScreen> {
  final _service = LocalCommunicationsService.instance;
  final _hostController = TextEditingController();
  final _codeController = TextEditingController();
  final _messageController = TextEditingController();
  final _messageFocus = FocusNode();
  Timer? _syncTimer;
  Future<void>? _initialization;
  List<String> _relayAddresses = const [];
  String? _selectedConversationId;
  bool _working = false;
  String? _pageError;

  int get _userId => AuthState().currentUser!.id;

  @override
  void initState() {
    super.initState();
    _initialization = _initialize();
  }

  Future<void> _initialize() async {
    final user = AuthState().currentUser;
    if (user == null) {
      _pageError = 'Connectez-vous pour utiliser la messagerie.';
      return;
    }
    try {
      await _service.initialize(
        ChatIdentity(id: user.id, name: user.name, role: user.role),
      );
      if (_service.isConnected) await _service.sync();
      _syncTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (_service.isConnected) unawaited(_service.sync());
      });
    } on Object catch (error) {
      _pageError = 'Impossible d’ouvrir la messagerie locale : $error';
    }
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _hostController.dispose();
    _codeController.dispose();
    _messageController.dispose();
    _messageFocus.dispose();
    super.dispose();
  }

  Future<void> _startRelay() async {
    await _runAction(() async {
      await _service.startRelay();
      _relayAddresses = await _service.localAddresses();
    });
  }

  Future<void> _connect() async {
    await _runAction(
      () => _service.connectToRelay(
        host: _hostController.text,
        pairingCode: _codeController.text,
      ),
    );
  }

  Future<void> _runAction(Future<void> Function() action) async {
    setState(() {
      _working = true;
      _pageError = null;
    });
    try {
      await action();
    } on Object catch (error) {
      if (mounted) setState(() => _pageError = error.toString());
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _createConversation() async {
    final candidates = _service.participants
        .where((participant) => participant.id != _userId)
        .toList();
    if (candidates.isEmpty) {
      setState(() {
        _pageError = 'Aucun autre poste n’est encore connecté au relais.';
      });
      return;
    }
    final selection = await showDialog<_NewConversationSelection>(
      context: context,
      builder: (context) => _NewConversationDialog(participants: candidates),
    );
    if (selection == null || !mounted) return;
    await _runAction(() async {
      final conversation = await _service.createConversation(
        memberIds: selection.memberIds,
        name: selection.name,
      );
      if (mounted) setState(() => _selectedConversationId = conversation.id);
    });
  }

  Future<void> _selectConversation(ChatConversation conversation) async {
    setState(() => _selectedConversationId = conversation.id);
    try {
      await _service.markRead(conversation.id);
    } on Object catch (error) {
      if (mounted) {
        setState(() => _pageError = 'Lecture non synchronisée : $error');
      }
    }
  }

  Future<void> _sendMessage() async {
    final conversationId = _selectedConversationId;
    if (conversationId == null || _messageController.text.trim().isEmpty) {
      return;
    }
    final text = _messageController.text;
    _messageController.clear();
    try {
      final message = await _service.sendMessage(
        conversationId: conversationId,
        text: text,
      );
      if (message.pending && mounted) {
        setState(() {
          _pageError = 'Message conservé sur ce poste ; il sera envoyé au retour du relais.';
        });
      }
    } on Object catch (error) {
      if (mounted) setState(() => _pageError = 'Envoi impossible : $error');
      _messageController.text = text;
    }
    _messageFocus.requestFocus();
  }

  Future<void> _deleteMessage(ChatMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer ce message ?'),
        content: const Text(
          'Le message sera masqué pour tous les participants.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _runAction(() {
      return _service.deleteMessage(message.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthState().currentUser;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0B3C6E),
        titleSpacing: 20,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Communication locale',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            Text(
              'Réseau Wi‑Fi du bureau · messages texte',
              style: TextStyle(fontSize: 11, color: Color(0xFF68778A)),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Fermer',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: FutureBuilder<void>(
        future: _initialization,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (user == null || _pageError != null && !_service.isConnected) {
            return _buildSetupError();
          }
          return AnimatedBuilder(
            animation: _service,
            builder: (context, _) => _buildWorkspace(),
          );
        },
      ),
    );
  }

  Widget _buildSetupError() => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.forum_outlined,
                size: 38,
                color: Color(0xFF0B3C6E),
              ),
              const SizedBox(height: 12),
              Text(
                _pageError ?? 'Préparation de la messagerie…',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Fermer'),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _buildWorkspace() {
    final theme = Theme.of(context);
    return Column(
      children: [
        _buildRelayPanel(theme),
        if (_pageError != null || _service.lastError != null)
          Container(
            width: double.infinity,
            color: const Color(0xFFFFF2E5),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
            child: Text(
              _pageError ?? _service.lastError!,
              style: const TextStyle(color: Color(0xFF8A4B08), fontSize: 12),
            ),
          ),
        Expanded(
          child: _service.isConnected || _service.conversations.isNotEmpty
              ? _buildChatArea(theme)
              : const Center(
                  child: Text(
                    'Connectez ce poste au relais pour afficher les conversations.',
                    style: TextStyle(color: Color(0xFF68778A)),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildRelayPanel(ThemeData theme) {
    if (_service.isRelayHost) {
      final addresses = _relayAddresses.isEmpty
          ? 'Adresse locale non détectée'
          : _relayAddresses.join('  ·  ');
      return Container(
        width: double.infinity,
        color: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        child: Row(
          children: [
            const Icon(Icons.router_outlined, color: Color(0xFF16835D)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Relais actif sur ce poste',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '$addresses  ·  port ${_service.relayPort}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF68778A),
                    ),
                  ),
                  Text(
                    'Code de connexion : ${_service.pairingCode}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                      color: Color(0xFF0B3C6E),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Copier le code',
              onPressed: _service.pairingCode == null
                  ? null
                  : () => Clipboard.setData(
                      ClipboardData(text: _service.pairingCode!),
                    ),
              icon: const Icon(Icons.copy_outlined),
            ),
            OutlinedButton(
              onPressed: _working ? null : () => _runAction(_service.stopRelay),
              child: const Text('Arrêter'),
            ),
          ],
        ),
      );
    }
    if (_service.ownsRelayData) {
      return Container(
        width: double.infinity,
        color: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            const Icon(Icons.router_outlined, color: Color(0xFF68778A)),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Relais local arrêté sur ce poste',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            FilledButton.icon(
              onPressed: _working ? null : _startRelay,
              icon: const Icon(Icons.play_arrow, size: 17),
              label: const Text('Redémarrer le relais'),
            ),
          ],
        ),
      );
    }
    if (_service.isConnected) {
      return Container(
        width: double.infinity,
        color: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            const Icon(Icons.wifi, color: Color(0xFF16835D)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Relais configuré : ${_service.relayHost}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            TextButton(
              onPressed: () => _runAction(_service.disconnect),
              child: const Text('Se déconnecter'),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 8,
        children: [
          SizedBox(
            width: 170,
            child: TextField(
              controller: _hostController,
              decoration: const InputDecoration(
                labelText: 'Adresse du relais',
                hintText: '192.168.1.20',
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.zero),
              ),
            ),
          ),
          SizedBox(
            width: 150,
            child: TextField(
              controller: _codeController,
              decoration: const InputDecoration(
                labelText: 'Code du relais',
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.zero),
              ),
            ),
          ),
          FilledButton.icon(
            onPressed: _working ? null : _connect,
            icon: const Icon(Icons.link, size: 17),
            label: const Text('Se connecter'),
          ),
          const Text('ou', style: TextStyle(color: Color(0xFF68778A))),
          OutlinedButton.icon(
            onPressed: _working ? null : _startRelay,
            icon: const Icon(Icons.router_outlined, size: 17),
            label: const Text('Activer le relais ici'),
          ),
          if (_working)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
        ],
      ),
    );
  }

  Widget _buildChatArea(ThemeData theme) {
    final selected = _service.conversations
        .where((conversation) => conversation.id == _selectedConversationId)
        .firstOrNull;
    return Row(
      children: [
        SizedBox(
          width: 300,
          child: Container(
            color: Colors.white,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 10, 10),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Conversations',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Nouvelle conversation ou groupe',
                        onPressed: _createConversation,
                        icon: const Icon(Icons.add_comment_outlined),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: _service.conversations.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(18),
                            child: Text(
                              'Aucune conversation. Utilisez + pour en créer une.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Color(0xFF68778A)),
                            ),
                          ),
                        )
                      : ListView(
                          children: _sortedConversations().map((conversation) {
                            final last = _lastMessage(conversation.id);
                            final unread = _unreadCount(conversation);
                            return ListTile(
                              selected:
                                  conversation.id == _selectedConversationId,
                              selectedTileColor: const Color(0xFFEAF2FA),
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFFE8EEF5),
                                child: Icon(
                                  conversation.isGroup
                                      ? Icons.groups_outlined
                                      : Icons.person_outline,
                                  color: const Color(0xFF0B3C6E),
                                  size: 19,
                                ),
                              ),
                              title: Text(
                                conversation.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                last == null
                                    ? 'Aucun message'
                                    : last.deleted
                                    ? 'Message supprimé'
                                    : last.text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: unread == 0
                                  ? null
                                  : CircleAvatar(
                                      radius: 11,
                                      backgroundColor:
                                          theme.colorScheme.primary,
                                      child: Text(
                                        '$unread',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                        ),
                                      ),
                                    ),
                              onTap: () => _selectConversation(conversation),
                            );
                          }).toList(),
                        ),
                ),
              ],
            ),
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: selected == null
              ? const Center(
                  child: Text(
                    'Sélectionnez une conversation ou créez-en une.',
                    style: TextStyle(color: Color(0xFF68778A)),
                  ),
                )
              : _buildThread(selected),
        ),
      ],
    );
  }

  Widget _buildThread(ChatConversation conversation) {
    final messages =
        _service.messages
            .where((message) => message.conversationId == conversation.id)
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return Column(
      children: [
        Container(
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          color: Colors.white,
          alignment: Alignment.centerLeft,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  conversation.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              Text(
                conversation.isGroup
                    ? '${conversation.memberIds.length} participants'
                    : 'Conversation privée',
                style: const TextStyle(color: Color(0xFF68778A), fontSize: 11),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: messages.isEmpty
              ? const Center(
                  child: Text(
                    'Démarrez la conversation avec un message.',
                    style: TextStyle(color: Color(0xFF68778A)),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 18,
                  ),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    final own = message.senderId == _userId;
                    return Align(
                      alignment: own
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 560),
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.fromLTRB(12, 9, 8, 6),
                        decoration: BoxDecoration(
                          color: own ? const Color(0xFFDCEBFA) : Colors.white,
                          border: Border.all(color: const Color(0xFFDDE3EA)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!own)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Text(
                                  message.senderName,
                                  style: const TextStyle(
                                    color: Color(0xFF0B3C6E),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            Text(
                              message.deleted
                                  ? 'Message supprimé'
                                  : message.text,
                              style: TextStyle(
                                color: message.deleted
                                    ? const Color(0xFF68778A)
                                    : const Color(0xFF243247),
                                fontStyle: message.deleted
                                    ? FontStyle.italic
                                    : null,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  DateFormat('HH:mm')
                                      .format(message.createdAt.toLocal()),
                                  style: const TextStyle(
                                    color: Color(0xFF68778A),
                                    fontSize: 10,
                                  ),
                                ),
                                if (own && message.pending) ...[
                                  const SizedBox(width: 5),
                                  const Icon(Icons.schedule, size: 12),
                                ] else if (own && !message.deleted) ...[
                                  const SizedBox(width: 5),
                                  Text(
                                    _readLabel(message, conversation),
                                    style: const TextStyle(
                                      color: Color(0xFF68778A),
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                                if (own && !message.deleted)
                                  SizedBox(
                                    width: 28,
                                    height: 24,
                                    child: IconButton(
                                      padding: EdgeInsets.zero,
                                      tooltip: 'Supprimer le message',
                                      onPressed: () => _deleteMessage(message),
                                      icon: const Icon(Icons.close, size: 14),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        Container(
          color: Colors.white,
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _messageController,
                  focusNode: _messageFocus,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 4000,
                  onSubmitted: (_) => _sendMessage(),
                  decoration: const InputDecoration(
                    hintText: 'Écrire un message…',
                    counterText: '',
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'Envoyer',
                onPressed: _sendMessage,
                icon: const Icon(Icons.send_rounded, size: 18),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<ChatConversation> _sortedConversations() {
    final result = [..._service.conversations];
    result.sort((left, right) {
      final leftMessage = _lastMessage(left.id)?.createdAt ?? left.createdAt;
      final rightMessage = _lastMessage(right.id)?.createdAt ?? right.createdAt;
      return rightMessage.compareTo(leftMessage);
    });
    if (_selectedConversationId == null && result.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedConversationId == null) {
          _selectConversation(result.first);
        }
      });
    }
    return result;
  }

  ChatMessage? _lastMessage(String conversationId) {
    final messages =
        _service.messages
            .where((message) => message.conversationId == conversationId)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return messages.firstOrNull;
  }

  int _unreadCount(ChatConversation conversation) {
    final lastRead = conversation.lastReadAt[_userId];
    return _service.messages
        .where(
          (message) =>
              message.conversationId == conversation.id &&
              message.senderId != _userId &&
              !message.deleted &&
              (lastRead == null || message.createdAt.isAfter(lastRead)),
        )
        .length;
  }

  String _readLabel(ChatMessage message, ChatConversation conversation) {
    final recipients = conversation.memberIds
        .where((memberId) => memberId != message.senderId)
        .toList();
    if (recipients.isEmpty) return 'Envoyé';
    final readCount = recipients.where((memberId) {
      final lastRead = conversation.lastReadAt[memberId];
      return lastRead != null && !lastRead.isBefore(message.createdAt);
    }).length;
    if (!conversation.isGroup) return readCount > 0 ? 'Lu' : 'Envoyé';
    return readCount == 0 ? 'Envoyé' : 'Lu par $readCount';
  }
}

class _NewConversationSelection {
  const _NewConversationSelection({
    required this.memberIds,
    required this.name,
  });

  final List<int> memberIds;
  final String name;
}

class _NewConversationDialog extends StatefulWidget {
  const _NewConversationDialog({required this.participants});

  final List<ChatParticipant> participants;

  @override
  State<_NewConversationDialog> createState() => _NewConversationDialogState();
}

class _NewConversationDialogState extends State<_NewConversationDialog> {
  final _nameController = TextEditingController();
  final Set<int> _selected = {};

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final group = _selected.length > 1;
    return AlertDialog(
      title: const Text('Nouvelle conversation'),
      content: SizedBox(
        width: 380,
        height: 380,
        child: Column(
          children: [
            if (group)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  controller: _nameController,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Nom du groupe',
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  ),
                ),
              ),
            Expanded(
              child: ListView(
                shrinkWrap: true,
                children: widget.participants
                    .map(
                      (participant) => CheckboxListTile(
                        value: _selected.contains(participant.id),
                        title: Text(participant.name),
                        subtitle: Text(participant.role),
                        onChanged: (selected) => setState(() {
                          if (selected == true) {
                            _selected.add(participant.id);
                          } else {
                            _selected.remove(participant.id);
                          }
                        }),
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed:
              _selected.isEmpty || group && _nameController.text.trim().isEmpty
              ? null
              : () => Navigator.pop(
                  context,
                  _NewConversationSelection(
                    memberIds: _selected.toList(),
                    name: _nameController.text.trim(),
                  ),
                ),
          child: const Text('Créer'),
        ),
      ],
    );
  }
}
